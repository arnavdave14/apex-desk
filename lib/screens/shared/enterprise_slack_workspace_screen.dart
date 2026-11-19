import 'dart:async';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:file_picker/file_picker.dart';

import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import '../../services/api_config.dart';
import '../../services/document_storage_service.dart';
import '../../models/project_message_model.dart';
import '../../models/project_model.dart';
import '../../models/today_task_model.dart';
import '../../providers/auth_provider.dart';
import '../../providers/employees_provider.dart';
import '../../providers/profile_provider.dart';
import '../../providers/project_chat_provider.dart';
import '../../providers/projects_provider.dart';
import '../../providers/today_tasks_provider.dart';
import '../../services/project_service.dart';
import '../../services/task_service.dart';
import '../../widgets/dashboard/dialogs/add_today_task_dialog.dart';
import '../../widgets/project/task_daily_update_dialog.dart';
import '../../widgets/premium/toast_service.dart';

class EnterpriseSlackWorkspaceScreen extends ConsumerStatefulWidget {
  final bool isAdmin;
  final int? initialProjectId;

  const EnterpriseSlackWorkspaceScreen({
    super.key,
    this.isAdmin = true,
    this.initialProjectId,
  });

  @override
  ConsumerState<EnterpriseSlackWorkspaceScreen> createState() =>
      _EnterpriseSlackWorkspaceScreenState();
}

class StagedAttachment {
  final String path;
  final String name;
  final int size;
  final bool isImage;

  StagedAttachment({
    required this.path,
    required this.name,
    required this.size,
    required this.isImage,
  });

  String get formattedSize {
    if (size < 1024) return '$size B';
    if (size < 1024 * 1024) return '${(size / 1024).toStringAsFixed(1)} KB';
    return '${(size / (1024 * 1024)).toStringAsFixed(1)} MB';
  }
}

class _EnterpriseSlackWorkspaceScreenState
    extends ConsumerState<EnterpriseSlackWorkspaceScreen> {
  int? _activeProjectId;
  String _activeTitle = 'Select a Channel';
  String _activeSubtitle = '';
  bool _isDm = false;
  String? _dmTargetEmployeeName;
  String? _dmTargetEmployeeId;

  final TextEditingController _messageInputCtrl = TextEditingController();
  final ScrollController _messagesScrollCtrl = ScrollController();
  final TextEditingController _channelSearchCtrl = TextEditingController();
  final FocusNode _inputFocusNode = FocusNode();

  bool _isJiraPanelOpen = true;
  String _jiraStatusFilter = 'ALL'; // ALL, Pending, In Progress, Completed
  String _searchFilterText = '';

  // Mentions
  bool _showMentionSuggestions = false;
  String _mentionQuery = '';
  ProjectMessageModel? _replyingTo;

  // Staged attachments (Antigravity-style file staging & live preview)
  final List<StagedAttachment> _stagedFiles = [];
  bool _isUploadingFiles = false;

  // Slash commands (/update, /jira)
  bool _showSlashSuggestions = false;
  String _slashQuery = '';

  @override
  void initState() {
    super.initState();
    _messageInputCtrl.addListener(_handleInputChanged);
    Future.microtask(() {
      try {
        ref.read(allWorkspaceTasksProvider.notifier).refresh();
      } catch (_) {}
    });
  }

  @override
  void dispose() {
    _messageInputCtrl.removeListener(_handleInputChanged);
    _messageInputCtrl.dispose();
    _messagesScrollCtrl.dispose();
    _channelSearchCtrl.dispose();
    _inputFocusNode.dispose();
    super.dispose();
  }

  void _handleInputChanged() {
    final text = _messageInputCtrl.text;
    final sel = _messageInputCtrl.selection;
    final offset = (sel.baseOffset >= 0 && sel.baseOffset <= text.length)
        ? sel.baseOffset
        : text.length;

    // 1. Slash commands (/update, /jira)
    if (text.startsWith('/')) {
      final query = text.substring(1).split(' ').first.toLowerCase();
      setState(() {
        _showSlashSuggestions = true;
        _slashQuery = query;
        _showMentionSuggestions = false;
      });
      return;
    } else if (_showSlashSuggestions) {
      setState(() => _showSlashSuggestions = false);
    }

    // 2. Mentions (@...)
    if (offset > 0) {
      final textBeforeCursor = text.substring(0, offset);
      final atIndex = textBeforeCursor.lastIndexOf('@');
      if (atIndex != -1) {
        final query = textBeforeCursor.substring(atIndex + 1);
        if (!query.contains(' ')) {
          setState(() {
            _showMentionSuggestions = true;
            _mentionQuery = query.toLowerCase();
          });
          return;
        }
      }
    }
    if (_showMentionSuggestions) {
      setState(() => _showMentionSuggestions = false);
    }
  }

  void _triggerMentionFromButton() {
    final text = _messageInputCtrl.text;
    final sel = _messageInputCtrl.selection;
    final baseOffset = (sel.baseOffset >= 0 && sel.baseOffset <= text.length)
        ? sel.baseOffset
        : text.length;
    final textBefore = text.substring(0, baseOffset);
    final textAfter = text.substring(baseOffset);
    final spacePrefix = (textBefore.isNotEmpty && !textBefore.endsWith(' ')) ? ' ' : '';
    final newText = '$textBefore$spacePrefix@$textAfter';
    final newOffset = baseOffset + spacePrefix.length + 1;
    _messageInputCtrl.value = TextEditingValue(
      text: newText,
      selection: TextSelection.collapsed(offset: newOffset),
    );
    setState(() {
      _showMentionSuggestions = true;
      _mentionQuery = '';
      _showSlashSuggestions = false;
    });
    _inputFocusNode.requestFocus();
  }

  void _insertMention(String name) {
    final text = _messageInputCtrl.text;
    final sel = _messageInputCtrl.selection;
    final offset = (sel.baseOffset >= 0 && sel.baseOffset <= text.length)
        ? sel.baseOffset
        : text.length;
    final textBeforeCursor = text.substring(0, offset);
    final textAfterCursor = text.substring(offset);
    final atIndex = textBeforeCursor.lastIndexOf('@');
    final String newText;
    final int newOffset;
    if (atIndex != -1) {
      newText = '${textBeforeCursor.substring(0, atIndex)}@$name $textAfterCursor';
      newOffset = atIndex + name.length + 2;
    } else {
      final prefix = (text.isNotEmpty && !text.endsWith(' ')) ? ' ' : '';
      newText = '$text$prefix@$name ';
      newOffset = newText.length;
    }
    _messageInputCtrl.value = TextEditingValue(
      text: newText,
      selection: TextSelection.collapsed(offset: newOffset),
    );
    setState(() => _showMentionSuggestions = false);
    _inputFocusNode.requestFocus();
  }

  void _insertSlashCommand(String template) {
    _messageInputCtrl.value = TextEditingValue(
      text: template,
      selection: TextSelection.collapsed(offset: template.length),
    );
    setState(() => _showSlashSuggestions = false);
    _inputFocusNode.requestFocus();
  }

  void _scrollToBottom() {
    if (_messagesScrollCtrl.hasClients) {
      _messagesScrollCtrl.animateTo(
        0,
        duration: const Duration(milliseconds: 240),
        curve: Curves.easeOut,
      );
    }
  }

  Future<void> _pickFilesForStaging() async {
    try {
      final result = await FilePicker.pickFiles(
        type: FileType.custom,
        allowedExtensions: ['pdf', 'png', 'jpg', 'jpeg', 'webp', 'gif', 'zip', 'docx', 'xlsx', 'txt', 'csv'],
      );
      if (result.isEmpty) return;
      final newStaged = <StagedAttachment>[];
      for (final f in result) {
        if (f.path == null) continue;
        final ext = f.extension?.toLowerCase() ?? '';
        final isImg = ['png', 'jpg', 'jpeg', 'webp', 'gif'].contains(ext);
        newStaged.add(StagedAttachment(
          path: f.path!,
          name: f.name,
          size: File(f.path!).lengthSync(),
          isImage: isImg,
        ));
      }
      setState(() {
        _stagedFiles.addAll(newStaged);
      });
      _inputFocusNode.requestFocus();
    } catch (e) {
      debugPrint("File staging error: $e");
    }
  }

  // ─── Attachment URL Resolution & Download Helpers ───────────────────────────
  String _resolveAttachmentUrl(String? rawUrl) {
    if (rawUrl == null || rawUrl.isEmpty) return '';
    final base = ApiConfig.baseUrl.replaceAll(RegExp(r'/+$'), '');
    String path = rawUrl.trim();
    if (path.startsWith('http://127.0.0.1:8000')) {
      path = path.substring('http://127.0.0.1:8000'.length);
    } else if (path.startsWith('http://localhost:8000')) {
      path = path.substring('http://localhost:8000'.length);
    } else if (path.startsWith('http://') || path.startsWith('https://')) {
      return Uri.encodeFull(path);
    }
    if (!path.startsWith('/')) {
      path = '/$path';
    }
    return Uri.encodeFull('$base$path');
  }

  bool _isImageAttachment(String? name, String? url) {
    final target = (name ?? url ?? '').toLowerCase();
    return target.endsWith('.png') ||
        target.endsWith('.jpg') ||
        target.endsWith('.jpeg') ||
        target.endsWith('.webp') ||
        target.endsWith('.gif');
  }

  Future<void> _downloadAndOpenAttachment(
    BuildContext context, {
    required String url,
    required String fileName,
  }) async {
    try {
      final resolved = _resolveAttachmentUrl(url);
      if (resolved.isEmpty) {
        ToastService.error(context, 'Invalid attachment URL', title: 'Download Failed');
        return;
      }
      ToastService.info(context, 'Downloading $fileName...', title: 'Downloading');

      final prefs = await SharedPreferences.getInstance();
      final token = prefs.getString('jwt_token');

      final uri = Uri.parse(resolved);
      final response = await http.get(
        uri,
        headers: token != null ? {'Authorization': 'Bearer $token'} : {},
      );

      if (response.statusCode != 200) {
        throw Exception('Server returned ${response.statusCode}');
      }

      final savedFile = await DocumentStorageService.instance.saveDownloadFile(
        fileName,
        response.bodyBytes,
      );

      if (context.mounted) {
        ToastService.success(
          context,
          'Saved to Downloads: ${savedFile.path}',
          title: 'Download Complete',
        );
      }

      if (Platform.isWindows) {
        try {
          await Process.run('cmd', ['/c', 'start', '', savedFile.path]);
        } catch (_) {
          await DocumentStorageService.instance.openFileInExplorer(savedFile.path);
        }
      }
    } catch (e) {
      if (context.mounted) {
        ToastService.error(context, 'Failed to download file: $e', title: 'Download Error');
      }
    }
  }

  void _showImagePreviewDialog(
    BuildContext context, {
    required String url,
    required String fileName,
    required bool isDark,
  }) {
    final resolved = _resolveAttachmentUrl(url);
    showDialog(
      context: context,
      builder: (ctx) {
        return Dialog(
          backgroundColor: Colors.transparent,
          insetPadding: const EdgeInsets.all(24),
          child: Container(
            constraints: const BoxConstraints(maxWidth: 820, maxHeight: 680),
            decoration: BoxDecoration(
              color: isDark ? const Color(0xFF1E293B) : Colors.white,
              borderRadius: BorderRadius.circular(12),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.35),
                  blurRadius: 20,
                  offset: const Offset(0, 10),
                ),
              ],
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                  decoration: BoxDecoration(
                    border: Border(
                      bottom: BorderSide(
                        color: isDark ? const Color(0xFF334155) : const Color(0xFFE2E8F0),
                      ),
                    ),
                  ),
                  child: Row(
                    children: [
                      const Icon(LucideIcons.image, size: 16, color: Color(0xFF2563EB)),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          fileName,
                          style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      IconButton(
                        icon: const Icon(LucideIcons.download, size: 18, color: Color(0xFF2563EB)),
                        tooltip: 'Download Image to PC',
                        onPressed: () {
                          _downloadAndOpenAttachment(context, url: url, fileName: fileName);
                        },
                      ),
                      IconButton(
                        icon: const Icon(LucideIcons.x, size: 18),
                        onPressed: () => Navigator.pop(ctx),
                      ),
                    ],
                  ),
                ),
                Flexible(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(8),
                      child: InteractiveViewer(
                        panEnabled: true,
                        minScale: 0.5,
                        maxScale: 4.0,
                        child: Image.network(
                          resolved,
                          fit: BoxFit.contain,
                          loadingBuilder: (ctx, child, progress) {
                            if (progress == null) return child;
                            return const Center(child: CircularProgressIndicator());
                          },
                          errorBuilder: (ctx, err, stack) {
                            return Center(
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  const Icon(LucideIcons.imageOff, size: 40, color: Colors.grey),
                                  const SizedBox(height: 8),
                                  Text('Unable to display image: $fileName', style: const TextStyle(fontSize: 12, color: Colors.grey)),
                                  const SizedBox(height: 8),
                                  FilledButton.icon(
                                    onPressed: () => _downloadAndOpenAttachment(context, url: url, fileName: fileName),
                                    icon: const Icon(LucideIcons.download, size: 14),
                                    label: const Text('Download File'),
                                  ),
                                ],
                              ),
                            );
                          },
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  // ─── Quick Task Progress & Hours Interactive Dialog ────────────────────────
  void _openQuickTaskProgressDialog(
    BuildContext context, {
    TodayTask? preselectedTask,
    String? initialSummary,
    required ProjectChatNotifier chatNotifier,
  }) {
    final allTasks = ref.read(allWorkspaceTasksProvider);
    if (allTasks.isEmpty) {
      ToastService.warning(context, 'No Jira tasks available to log progress for.', title: 'No Tasks');
      return;
    }

    final isDark = Theme.of(context).brightness == Brightness.dark;
    TodayTask selectedTask = preselectedTask ?? allTasks.first;
    double progressPercent = 75;
    if (selectedTask.isCompleted) {
      progressPercent = 100;
    } else if (selectedTask.isPending) {
      progressPercent = 25;
    }
    double hoursSpent = 2.0;
    String selectedStatus = selectedTask.status.toUpperCase();
    if (!['PENDING', 'IN_PROGRESS', 'COMPLETED', 'BLOCKED'].contains(selectedStatus)) {
      selectedStatus = 'IN_PROGRESS';
    }
    final summaryCtrl = TextEditingController(text: initialSummary ?? '');

    showDialog(
      context: context,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (dialogCtx, setDialogState) {
            return AlertDialog(
              backgroundColor: isDark ? const Color(0xFF1E293B) : Colors.white,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
              title: Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(7),
                    decoration: BoxDecoration(
                      color: const Color(0xFF10B981).withValues(alpha: 0.15),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: const Icon(LucideIcons.gauge, size: 18, color: Color(0xFF10B981)),
                  ),
                  const SizedBox(width: 10),
                  const Expanded(
                    child: Text(
                      'Log Task Progress & Hours',
                      style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                    ),
                  ),
                ],
              ),
              content: SingleChildScrollView(
                child: SizedBox(
                  width: 480,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // Task selection
                      const Text(
                        'SELECT JIRA TASK',
                        style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, letterSpacing: 0.5, color: Colors.grey),
                      ),
                      const SizedBox(height: 6),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 12),
                        decoration: BoxDecoration(
                          color: isDark ? const Color(0xFF0F172A) : const Color(0xFFF8FAFC),
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(color: isDark ? const Color(0xFF334155) : const Color(0xFFCBD5E1)),
                        ),
                        child: DropdownButtonHideUnderline(
                          child: DropdownButton<int>(
                            isExpanded: true,
                            value: selectedTask.id,
                            items: allTasks.map((t) {
                              return DropdownMenuItem<int>(
                                value: t.id,
                                child: Text(
                                  '#${t.id} - ${t.title} (${t.status})',
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(fontSize: 12.5),
                                ),
                              );
                            }).toList(),
                            onChanged: (id) {
                              if (id != null) {
                                final found = allTasks.firstWhere((t) => t.id == id);
                                setDialogState(() {
                                  selectedTask = found;
                                });
                              }
                            },
                          ),
                        ),
                      ),

                      const SizedBox(height: 16),

                      // Progress Bar & Slider
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          const Text(
                            'TASK PROGRESS (SLIDER)',
                            style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, letterSpacing: 0.5, color: Colors.grey),
                          ),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                            decoration: BoxDecoration(
                              color: const Color(0xFF2563EB).withValues(alpha: 0.15),
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: Text(
                              '${progressPercent.toInt()}%',
                              style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: Color(0xFF2563EB)),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      // Visual Linear Progress Bar
                      ClipRRect(
                        borderRadius: BorderRadius.circular(6),
                        child: LinearProgressIndicator(
                          value: progressPercent / 100.0,
                          minHeight: 8,
                          backgroundColor: isDark ? const Color(0xFF334155) : const Color(0xFFE2E8F0),
                          valueColor: AlwaysStoppedAnimation<Color>(
                            progressPercent == 100
                                ? const Color(0xFF10B981)
                                : const Color(0xFF2563EB),
                          ),
                        ),
                      ),
                      Slider(
                        value: progressPercent,
                        min: 0,
                        max: 100,
                        divisions: 20,
                        label: '${progressPercent.toInt()}%',
                        onChanged: (val) => setDialogState(() => progressPercent = val),
                      ),

                      // Hours Spent
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          const Text(
                            'HOURS SPENT TODAY',
                            style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, letterSpacing: 0.5, color: Colors.grey),
                          ),
                          Text(
                            '${hoursSpent.toStringAsFixed(1)} hrs',
                            style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: Color(0xFF10B981)),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      Row(
                        children: [
                          for (final h in [0.5, 1.0, 2.0, 4.0, 6.0])
                            Padding(
                              padding: const EdgeInsets.only(right: 6),
                              child: ActionChip(
                                label: Text('+$h h', style: const TextStyle(fontSize: 11)),
                                visualDensity: VisualDensity.compact,
                                onPressed: () {
                                  setDialogState(() {
                                    hoursSpent = (hoursSpent + h).clamp(0.5, 24.0);
                                  });
                                },
                              ),
                            ),
                        ],
                      ),

                      const SizedBox(height: 16),

                      // Status Dropdown
                      const Text(
                        'TASK STATUS',
                        style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, letterSpacing: 0.5, color: Colors.grey),
                      ),
                      const SizedBox(height: 6),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 12),
                        decoration: BoxDecoration(
                          color: isDark ? const Color(0xFF0F172A) : const Color(0xFFF8FAFC),
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(color: isDark ? const Color(0xFF334155) : const Color(0xFFCBD5E1)),
                        ),
                        child: DropdownButtonHideUnderline(
                          child: DropdownButton<String>(
                            isExpanded: true,
                            value: selectedStatus,
                            items: const [
                              DropdownMenuItem(value: 'PENDING', child: Text('Pending')),
                              DropdownMenuItem(value: 'IN_PROGRESS', child: Text('In Progress')),
                              DropdownMenuItem(value: 'COMPLETED', child: Text('Completed')),
                              DropdownMenuItem(value: 'BLOCKED', child: Text('Blocked')),
                            ],
                            onChanged: (val) {
                              if (val != null) {
                                setDialogState(() {
                                  selectedStatus = val;
                                  if (val == 'COMPLETED') progressPercent = 100;
                                });
                              }
                            },
                          ),
                        ),
                      ),

                      const SizedBox(height: 16),

                      // Work Summary Input
                      const Text(
                        'DAILY WORK SUMMARY / NOTES',
                        style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, letterSpacing: 0.5, color: Colors.grey),
                      ),
                      const SizedBox(height: 6),
                      TextField(
                        controller: summaryCtrl,
                        maxLines: 3,
                        decoration: InputDecoration(
                          hintText: 'What did you complete or work on today?',
                          hintStyle: TextStyle(fontSize: 12, color: isDark ? Colors.white38 : Colors.grey),
                          filled: true,
                          fillColor: isDark ? const Color(0xFF0F172A) : const Color(0xFFF8FAFC),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(8),
                            borderSide: BorderSide(color: isDark ? const Color(0xFF334155) : const Color(0xFFCBD5E1)),
                          ),
                          contentPadding: const EdgeInsets.all(10),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(ctx),
                  child: const Text('Cancel'),
                ),
                FilledButton.icon(
                  onPressed: () async {
                    final summary = summaryCtrl.text.trim().isEmpty
                        ? 'Task progress updated to ${progressPercent.toInt()}% (${hoursSpent.toStringAsFixed(1)} hrs)'
                        : summaryCtrl.text.trim();
                    Navigator.pop(ctx);

                    try {
                      await TaskService().postTaskDailyUpdate(
                        taskId: selectedTask.id,
                        summary: summary,
                        hoursSpent: hoursSpent,
                        progressPercent: progressPercent.toInt(),
                        statusAfter: selectedStatus,
                      );
                      ref.read(allWorkspaceTasksProvider.notifier).refresh();
                      ref.read(todayTasksProvider.notifier).refresh();

                      await chatNotifier.sendMessage(
                        text: '[JIRA_UPDATE] 🚀 *Jira Task Update Logged for "${selectedTask.title}"*\nSummary: $summary\nProgress: ${progressPercent.toInt()}% • ${hoursSpent.toStringAsFixed(1)} hrs logged • $selectedStatus',
                        messageType: 'SYSTEM_UPDATE',
                      );

                      if (context.mounted) {
                        ToastService.success(
                          context,
                          'Logged ${progressPercent.toInt()}% progress & ${hoursSpent.toStringAsFixed(1)}h to "${selectedTask.title}"!',
                          title: 'Progress Saved',
                        );
                      }
                    } catch (e) {
                      if (context.mounted) {
                        ToastService.error(context, 'Failed to log progress: $e', title: 'Update Error');
                      }
                    }
                  },
                  icon: const Icon(LucideIcons.send, size: 14, color: Colors.white),
                  label: const Text('Post Update & Share to Chat', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
                  style: FilledButton.styleFrom(
                    backgroundColor: const Color(0xFF2563EB),
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                  ),
                ),
              ],
            );
          },
        );
      },
    );
  }

  Future<bool> _handleSlashCommand(String input, ProjectChatNotifier chatNotifier) async {
    final allTasks = ref.read(allWorkspaceTasksProvider);
    final raw = input.trim();

    // If user enters /update or /jira without parameters, open the interactive dialog
    if (raw == '/update' || raw == '/jira') {
      _openQuickTaskProgressDialog(context, chatNotifier: chatNotifier);
      return true;
    }

    // 1. /update/jira/<task_name> <work_summary> OR /jira <task_name> <work_summary>
    if (raw.startsWith('/update/jira/') || raw.startsWith('/jira ')) {
      String targetQuery = '';
      String summary = '';

      if (raw.startsWith('/update/jira/')) {
        final rest = raw.substring('/update/jira/'.length).trim();
        final spaceIdx = rest.indexOf(' ');
        if (spaceIdx != -1) {
          targetQuery = rest.substring(0, spaceIdx).trim();
          summary = rest.substring(spaceIdx + 1).trim();
        } else {
          targetQuery = rest;
        }
      } else {
        final rest = raw.substring('/jira '.length).trim();
        final spaceIdx = rest.indexOf(' ');
        if (spaceIdx != -1) {
          targetQuery = rest.substring(0, spaceIdx).trim();
          summary = rest.substring(spaceIdx + 1).trim();
        } else {
          targetQuery = rest;
        }
      }

      final match = allTasks.cast<TodayTask?>().firstWhere(
        (t) =>
            t != null &&
            (t.title.toLowerCase().contains(targetQuery.toLowerCase()) ||
                t.id.toString() == targetQuery),
        orElse: () => null,
      );

      if (match != null) {
        // Open the interactive dialog with preselected task & prefilled summary
        _openQuickTaskProgressDialog(
          context,
          preselectedTask: match,
          initialSummary: summary.isNotEmpty ? summary : null,
          chatNotifier: chatNotifier,
        );
        return true;
      } else {
        if (mounted) {
          ToastService.warning(
            context,
            'No Jira task found matching "$targetQuery". Available tasks: ${allTasks.take(3).map((t) => t.title).join(", ")}',
            title: 'Task Not Found',
          );
        }
        return false;
      }
    } else if (raw.startsWith('/update ')) {
      final summary = raw.substring('/update '.length).trim();

      final currentUser = ref.read(currentUserProvider).value;
      final profile = ref.read(profileProvider);
      final myEmpId = currentUser?.employeeId ?? profile.employeeId;

      final myTask = allTasks.cast<TodayTask?>().firstWhere(
        (t) =>
            t != null &&
            (t.assignedTo == myEmpId ||
                t.assignedEmployeeName.toLowerCase() == (currentUser?.name ?? '').toLowerCase() ||
                (_activeProjectId != null && t.projectId == _activeProjectId)),
        orElse: () => allTasks.isNotEmpty ? allTasks.first : null,
      );

      _openQuickTaskProgressDialog(
        context,
        preselectedTask: myTask,
        initialSummary: summary.isNotEmpty ? summary : null,
        chatNotifier: chatNotifier,
      );
      return true;
    }
    return false;
  }

  Future<void> _sendMessage(ProjectChatNotifier chatNotifier) async {
    final text = _messageInputCtrl.text.trim();
    if (text.isEmpty && _stagedFiles.isEmpty) return;
    if (_activeProjectId == null) return;

    _messageInputCtrl.clear();
    setState(() {
      _showMentionSuggestions = false;
      _showSlashSuggestions = false;
    });

    // Check if message is a slash command
    if (text.startsWith('/')) {
      final handled = await _handleSlashCommand(text, chatNotifier);
      if (handled) {
        _scrollToBottom();
        return;
      }
    }

    if (_replyingTo != null) {
      chatNotifier.setReplyingTo(_replyingTo);
    }

    // If there are staged files, upload each and send alongside the text caption
    if (_stagedFiles.isNotEmpty) {
      setState(() => _isUploadingFiles = true);
      try {
        final service = ref.read(projectChatServiceProvider);
        for (int i = 0; i < _stagedFiles.length; i++) {
          final file = _stagedFiles[i];
          final uploadRes = await service.uploadAttachment(
            _activeProjectId!,
            file.path,
            file.name,
          );
          if (uploadRes != null) {
            final caption = (i == 0 && text.isNotEmpty) ? text : 'Shared file: ${file.name}';
            await chatNotifier.sendMessage(
              text: caption,
              attachmentUrl: uploadRes['url'],
              attachmentName: uploadRes['filename'],
              attachmentSize: uploadRes['size'],
              messageType: 'FILE',
            );
          }
        }
        setState(() => _stagedFiles.clear());
      } catch (e) {
        debugPrint("Error uploading staged files: $e");
      } finally {
        setState(() => _isUploadingFiles = false);
      }
    } else {
      await chatNotifier.sendMessage(
        text: text,
        messageType: 'TEXT',
      );
    }

    if (_replyingTo != null) {
      chatNotifier.setReplyingTo(null);
      setState(() => _replyingTo = null);
    }
    _scrollToBottom();
  }

  Future<void> _openTaskCreationDialog(BuildContext context, {String? targetEmployeeName, String? targetEmployeeId}) async {
    final createdTask = await showAddTodayTaskDialog(
      context,
      preselectedEmployeeId: targetEmployeeId,
      preselectedEmployeeName: targetEmployeeName,
      preselectedProjectId: _isDm ? null : _activeProjectId,
    );
    
    // Only broadcast to chat if a task was ACTUALLY created and saved
    if (createdTask == null) return;

    if (_activeProjectId != null) {
      final chatNotifier = ref.read(projectChatProvider(_activeProjectId!).notifier);
      final assigneeStr = createdTask.assignedEmployeeName.isNotEmpty
          ? '@${createdTask.assignedEmployeeName}'
          : (targetEmployeeName != null && targetEmployeeName.isNotEmpty
              ? '@$targetEmployeeName'
              : 'Team');
      await chatNotifier.sendMessage(
        text: '[JIRA_TASK] New Jira task "${createdTask.title}" assigned to $assigneeStr. Check the Jira Tasks panel to view requirements and log updates.',
        messageType: 'SYSTEM_UPDATE',
      );
    }
    try {
      ref.read(allWorkspaceTasksProvider.notifier).refresh();
    } catch (_) {}
  }

  Future<void> _showCreateGroupDialog(BuildContext context, bool isDark) async {
    final employees = ref.read(employeesProvider);
    final availableProjects = ref.read(projectsProvider).where((p) => p.isRealProject).toList();
    final groupNameCtrl = TextEditingController();
    final groupTopicCtrl = TextEditingController();
    final Set<String> selectedEmployeeIds = {};
    ProjectModel? selectedProject;
    bool isSubmitting = false;

    await showDialog(
      context: context,
      barrierDismissible: false,
      builder: (dialogCtx) {
        return StatefulBuilder(
          builder: (ctx, setDialogState) {
            return AlertDialog(
              backgroundColor: isDark ? const Color(0xFF1E293B) : Colors.white,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
              title: Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: const Color(0xFF6366F1).withValues(alpha: 0.15),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: const Icon(LucideIcons.users, color: Color(0xFF6366F1), size: 20),
                  ),
                  const SizedBox(width: 12),
                  const Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Create New Group / Channel',
                          style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                        ),
                        Text(
                          'Only added employees will see and access this group',
                          style: TextStyle(fontSize: 11.5, color: Colors.grey),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              content: SizedBox(
                width: 480,
                child: SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // ── Assign / Link to Project (Optional) ───────────
                      const Text(
                        'Assign to Project (Optional)',
                        style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.bold),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        'Optionally link this channel to a project to sync team members and Jira tasks',
                        style: TextStyle(fontSize: 11, color: isDark ? Colors.white54 : Colors.grey.shade600),
                      ),
                      const SizedBox(height: 6),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 12),
                        decoration: BoxDecoration(
                          color: isDark ? const Color(0xFF0F172A) : const Color(0xFFF1F5F9),
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(
                            color: isDark ? const Color(0xFF334155) : const Color(0xFFCBD5E1),
                          ),
                        ),
                        child: DropdownButtonHideUnderline(
                          child: DropdownButton<ProjectModel?>(
                            isExpanded: true,
                            value: selectedProject,
                            hint: const Text('None (General Discussion Group)', style: TextStyle(fontSize: 12.5)),
                            items: [
                              const DropdownMenuItem<ProjectModel?>(
                                value: null,
                                child: Text('None (General Discussion Group)', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600)),
                              ),
                              ...availableProjects.map((p) => DropdownMenuItem<ProjectModel?>(
                                value: p,
                                child: Row(
                                  children: [
                                    const Icon(LucideIcons.folderGit2, size: 14, color: Color(0xFF6366F1)),
                                    const SizedBox(width: 8),
                                    Expanded(
                                      child: Text(
                                        '${p.projectName} (${p.clientName.isNotEmpty ? p.clientName : "Internal"})',
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(fontSize: 12.5),
                                      ),
                                    ),
                                  ],
                                ),
                              )),
                            ],
                            onChanged: (proj) {
                              setDialogState(() {
                                selectedProject = proj;
                                if (proj != null) {
                                  // Auto-suggest channel name
                                  final slug = proj.projectName.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]+'), '-').replaceAll(RegExp(r'^-|-$'), '');
                                  groupNameCtrl.text = slug;
                                  if (groupTopicCtrl.text.isEmpty) {
                                    groupTopicCtrl.text = 'Project channel for ${proj.projectName}';
                                  }
                                  // Auto-select team members of that project
                                  for (final m in proj.members) {
                                    final emp = employees.where(
                                      (e) => e.employeeId == m.employeeId || e.id == m.employeeId || e.name.toLowerCase() == m.employeeName.toLowerCase(),
                                    ).firstOrNull;
                                    if (emp != null && emp.id.isNotEmpty) {
                                      selectedEmployeeIds.add(emp.id);
                                    }
                                  }
                                }
                              });
                            },
                          ),
                        ),
                      ),
                      const SizedBox(height: 14),

                      const Text(
                        'Group Name *',
                        style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.bold),
                      ),
                      const SizedBox(height: 6),
                      TextField(
                        controller: groupNameCtrl,
                        decoration: InputDecoration(
                          prefixText: '# ',
                          prefixStyle: const TextStyle(fontWeight: FontWeight.bold, color: Color(0xFF6366F1)),
                          hintText: 'e.g. mobile-engineering, qa-sprint, design',
                          filled: true,
                          fillColor: isDark ? const Color(0xFF0F172A) : const Color(0xFFF1F5F9),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(8),
                            borderSide: BorderSide(
                              color: isDark ? const Color(0xFF334155) : const Color(0xFFE2E8F0),
                            ),
                          ),
                          contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                        ),
                      ),
                      const SizedBox(height: 14),

                      const Text(
                        'Topic / Description (Optional)',
                        style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.bold),
                      ),
                      const SizedBox(height: 6),
                      TextField(
                        controller: groupTopicCtrl,
                        maxLines: 2,
                        decoration: InputDecoration(
                          hintText: 'What is this channel about?',
                          filled: true,
                          fillColor: isDark ? const Color(0xFF0F172A) : const Color(0xFFF1F5F9),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(8),
                            borderSide: BorderSide(
                              color: isDark ? const Color(0xFF334155) : const Color(0xFFE2E8F0),
                            ),
                          ),
                          contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                        ),
                      ),
                      const SizedBox(height: 16),

                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(
                            'Add Members (${selectedEmployeeIds.length} selected)',
                            style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.bold),
                          ),
                          TextButton(
                            onPressed: () {
                              setDialogState(() {
                                if (selectedEmployeeIds.length == employees.length) {
                                  selectedEmployeeIds.clear();
                                } else {
                                  selectedEmployeeIds.addAll(employees.map((e) => e.id));
                                }
                              });
                            },
                            child: Text(
                              selectedEmployeeIds.length == employees.length ? 'Deselect All' : 'Select All',
                              style: const TextStyle(fontSize: 11.5, color: Color(0xFF2563EB)),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),

                      Container(
                        height: 180,
                        decoration: BoxDecoration(
                          color: isDark ? const Color(0xFF0F172A) : const Color(0xFFF8FAFC),
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(
                            color: isDark ? const Color(0xFF334155) : const Color(0xFFE2E8F0),
                          ),
                        ),
                        child: employees.isEmpty
                            ? const Center(child: Text('No employees found', style: TextStyle(fontSize: 12)))
                            : ListView.separated(
                                itemCount: employees.length,
                                separatorBuilder: (_, __) => Divider(
                                  height: 1,
                                  color: isDark ? const Color(0xFF1E293B) : const Color(0xFFE2E8F0),
                                ),
                                itemBuilder: (ctx, idx) {
                                  final emp = employees[idx];
                                  final isChecked = selectedEmployeeIds.contains(emp.id);
                                  return CheckboxListTile(
                                    value: isChecked,
                                    dense: true,
                                    activeColor: const Color(0xFF2563EB),
                                    title: Text(
                                      emp.name,
                                      style: const TextStyle(fontSize: 13, fontWeight: FontWeight.bold),
                                    ),
                                    subtitle: Text(
                                      emp.designation.isNotEmpty ? emp.designation : emp.role,
                                      style: TextStyle(
                                        fontSize: 11,
                                        color: isDark ? Colors.white54 : Colors.grey.shade600,
                                      ),
                                    ),
                                    secondary: CircleAvatar(
                                      radius: 13,
                                      backgroundColor: const Color(0xFF6366F1).withValues(alpha: 0.2),
                                      child: Text(
                                        emp.name.isNotEmpty ? emp.name[0].toUpperCase() : '?',
                                        style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: Color(0xFF6366F1)),
                                      ),
                                    ),
                                    onChanged: (val) {
                                      setDialogState(() {
                                        if (val == true) {
                                          selectedEmployeeIds.add(emp.id);
                                        } else {
                                          selectedEmployeeIds.remove(emp.id);
                                        }
                                      });
                                    },
                                  );
                                },
                              ),
                      ),
                    ],
                  ),
                ),
              ),
              actions: [
                TextButton(
                  onPressed: isSubmitting ? null : () => Navigator.pop(dialogCtx),
                  child: Text(
                    'Cancel',
                    style: TextStyle(color: isDark ? Colors.white60 : Colors.black54),
                  ),
                ),
                FilledButton.icon(
                  onPressed: isSubmitting
                      ? null
                      : () async {
                          final name = groupNameCtrl.text.trim();
                          if (name.isEmpty) return;
                          setDialogState(() => isSubmitting = true);
                          try {
                            final rawName = name.startsWith('#') ? name : '# $name';
                            final service = ProjectService();
                            final newProj = ProjectModel(
                              id: '0',
                              projectName: rawName,
                              clientName: selectedProject != null && selectedProject!.clientName.isNotEmpty ? selectedProject!.clientName : 'Internal Team',
                              companyName: selectedProject != null && selectedProject!.companyName.isNotEmpty ? selectedProject!.companyName : 'ApexDesk Workspace',
                              manager: selectedProject != null && selectedProject!.manager.isNotEmpty ? selectedProject!.manager : 'Admin',
                              budget: 0.0,
                              startDate: DateTime.now(),
                              deadline: DateTime.now().add(const Duration(days: 365)),
                              status: 'Running',
                              priority: 'Medium',
                              description: groupTopicCtrl.text.trim(),
                              progress: 0.0,
                              projectType: 'CHANNEL',
                              linkedProjectId: selectedProject?.numericId,
                              teamMembers: [],
                              memberCount: selectedEmployeeIds.length,
                              totalTasks: 0,
                              completedTasks: 0,
                              createdAt: DateTime.now(),
                            );

                            final created = await service.createProject(newProj);
                            if (created != null) {
                              // Add all selected members
                              for (final empId in selectedEmployeeIds) {
                                final emp = employees.where((e) => e.id == empId).firstOrNull;
                                if (emp != null) {
                                  await service.addProjectMember(
                                    created.id,
                                    emp.employeeId.isNotEmpty ? emp.employeeId : emp.id,
                                    emp.name,
                                    role: 'Member',
                                  );
                                }
                              }

                              // Refresh projects in Riverpod
                              ref.read(projectsProvider.notifier).load();

                              // Switch to newly created group
                              if (mounted) {
                                setState(() {
                                  _activeProjectId = created.numericId;
                                  _activeTitle = created.projectName;
                                  _activeSubtitle = created.description.isNotEmpty
                                      ? created.description
                                      : 'Group Channel • ${selectedEmployeeIds.length} members';
                                  _isDm = false;
                                  _dmTargetEmployeeName = null;
                                  _dmTargetEmployeeId = null;
                                });
                              }

                              if (dialogCtx.mounted) {
                                Navigator.pop(dialogCtx);
                              }

                              if (context.mounted) {
                                ScaffoldMessenger.of(context).showSnackBar(
                                  SnackBar(
                                    backgroundColor: const Color(0xFF10B981),
                                    content: Text('Group "$rawName" created with ${selectedEmployeeIds.length} members!'),
                                  ),
                                );
                              }
                            }
                          } catch (e) {
                            setDialogState(() => isSubmitting = false);
                            if (context.mounted) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(
                                  backgroundColor: const Color(0xFFEF4444),
                                  content: Text('Failed to create group: $e'),
                                ),
                              );
                            }
                          }
                        },
                  icon: isSubmitting
                      ? const SizedBox(
                          width: 14,
                          height: 14,
                          child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                        )
                      : const Icon(LucideIcons.check, size: 14, color: Colors.white),
                  label: Text(
                    isSubmitting ? 'Creating...' : 'Create Group',
                    style: const TextStyle(fontWeight: FontWeight.bold, color: Colors.white),
                  ),
                  style: FilledButton.styleFrom(
                    backgroundColor: const Color(0xFF2563EB),
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                  ),
                ),
              ],
            );
          },
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final allProjects = widget.isAdmin
        ? ref.watch(projectsProvider)
        : ref.watch(employeeProjectsProvider);
    final allEmployees = ref.watch(employeesProvider);
    final allTasks = ref.watch(allWorkspaceTasksProvider);
    final currentUser = ref.watch(currentUserProvider).asData?.value;
    final profile = ref.watch(profileProvider);

    final currentUserId = currentUser?.uid != null ? int.tryParse(currentUser!.uid) : null;
    final currentEmpId = currentUser?.employeeId ?? profile.employeeId;
    final currentUserName = (currentUser?.name != null && currentUser!.name.isNotEmpty)
        ? currentUser.name
        : profile.name;

    final userRole = (currentUser?.role ?? '').toUpperCase();
    final userDesig = ((currentUser?.designation != null && currentUser!.designation!.isNotEmpty)
        ? currentUser.designation!
        : profile.position).toLowerCase();
    final isTeamLeadOrHOD = widget.isAdmin ||
        userRole == 'ADMIN' ||
        userRole == 'DEPARTMENT_HEAD' ||
        userRole == 'TEAM_LEAD' ||
        userDesig.contains('head') ||
        userDesig.contains('lead') ||
        userDesig.contains('manager') ||
        userDesig.contains('hod');

    // Filter projects into channels and direct messages
    final channelProjects = allProjects.where((p) => !p.isDirectMessage).toList();
    final dmProjects = allProjects.where((p) => p.isDirectMessage).toList();

    // Auto-select initial channel if none selected
    if (_activeProjectId == null && (channelProjects.isNotEmpty || dmProjects.isNotEmpty)) {
      if (channelProjects.isNotEmpty) {
        final general = channelProjects.firstWhere(
          (p) => p.projectName.contains('general'),
          orElse: () => channelProjects.first,
        );
        _activeProjectId = general.numericId;
        _activeTitle = general.projectName;
        _activeSubtitle = general.description.isNotEmpty ? general.description : 'Team Channel';
        _isDm = false;
      } else if (dmProjects.isNotEmpty) {
        final firstDm = dmProjects.first;
        _activeProjectId = firstDm.numericId;
        _activeTitle = firstDm.projectName.replaceFirst('DM: Admin & ', '@ ');
        _activeSubtitle = 'Direct Message';
        _isDm = true;
      }
    }

    // Chat state for the active project
    final chatState = _activeProjectId != null
        ? ref.watch(projectChatProvider(_activeProjectId!))
        : null;
    final chatNotifier = _activeProjectId != null
        ? ref.read(projectChatProvider(_activeProjectId!).notifier)
        : null;

    // Filter tasks for the right Jira Inspector panel
    List<TodayTask> activeContextTasks = [];
    if (_isDm && _dmTargetEmployeeName != null) {
      activeContextTasks = allTasks.where((t) {
        final matchName = _dmTargetEmployeeName!.isNotEmpty &&
            t.assignedEmployeeName.toLowerCase() == _dmTargetEmployeeName!.toLowerCase();
        final matchId = _dmTargetEmployeeId != null &&
            _dmTargetEmployeeId!.isNotEmpty &&
            t.assignedTo == _dmTargetEmployeeId;
        return matchName || matchId;
      }).toList();
    } else if (_activeProjectId != null) {
      final activeProj = allProjects.where((p) => p.numericId == _activeProjectId).firstOrNull;
      final targetProjId = activeProj?.linkedProjectId ?? _activeProjectId;
      activeContextTasks = allTasks.where((t) => t.projectId == targetProjId).toList();
      if (activeContextTasks.isEmpty && activeProj?.linkedProjectId == null) {
        // Fallback for general channels with no linked project: show workspace tasks
        activeContextTasks = List.from(allTasks);
      }
    } else {
      activeContextTasks = List.from(allTasks);
    }

    if (_jiraStatusFilter != 'ALL') {
      activeContextTasks = activeContextTasks.where((t) {
        if (_jiraStatusFilter == 'Pending') return t.isPending;
        if (_jiraStatusFilter == 'In Progress') return t.isInProgress;
        if (_jiraStatusFilter == 'Completed') return t.isCompleted;
        return t.status.toLowerCase() == _jiraStatusFilter.toLowerCase();
      }).toList();
    }

    return Scaffold(
      backgroundColor: isDark ? const Color(0xFF0F172A) : const Color(0xFFF8FAFC),
      body: Row(
        children: [
          // ═══════════════════════════════════════════════════════════════════
          // 1. LEFT WORKSPACE NAVIGATION DRAWER (Slack Channels & DMs)
          // ═══════════════════════════════════════════════════════════════════
          Container(
            width: 270,
            decoration: BoxDecoration(
              color: isDark ? const Color(0xFF1E293B) : Colors.white,
              border: Border(
                right: BorderSide(
                  color: isDark ? const Color(0xFF334155) : const Color(0xFFE2E8F0),
                ),
              ),
            ),
            child: Column(
              children: [
                // Workspace Header
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                  decoration: BoxDecoration(
                    border: Border(
                      bottom: BorderSide(
                        color: isDark ? const Color(0xFF334155) : const Color(0xFFE2E8F0),
                      ),
                    ),
                  ),
                  child: Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(7),
                        decoration: BoxDecoration(
                          color: const Color(0xFF6366F1).withValues(alpha: 0.15),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: const Icon(LucideIcons.messagesSquare, size: 18, color: Color(0xFF6366F1)),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text(
                              'ApexDesk Workspace',
                              style: TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.bold,
                              ),
                              overflow: TextOverflow.ellipsis,
                            ),
                            Row(
                              children: [
                                Container(
                                  width: 6,
                                  height: 6,
                                  decoration: const BoxDecoration(
                                    color: Color(0xFF10B981),
                                    shape: BoxShape.circle,
                                  ),
                                ),
                                const SizedBox(width: 5),
                                Text(
                                  widget.isAdmin ? 'Admin Workspace' : 'Team Workspace',
                                  style: TextStyle(
                                    fontSize: 11,
                                    color: isDark ? Colors.white54 : const Color(0xFF64748B),
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),

                // Channel/DM Quick Search
                Padding(
                  padding: const EdgeInsets.fromLTRB(12, 10, 12, 6),
                  child: TextField(
                    controller: _channelSearchCtrl,
                    onChanged: (val) => setState(() => _searchFilterText = val.toLowerCase().trim()),
                    decoration: InputDecoration(
                      isDense: true,
                      hintText: 'Jump to channel or @person...',
                      hintStyle: TextStyle(
                        fontSize: 12,
                        color: isDark ? Colors.white38 : Colors.grey.shade400,
                      ),
                      prefixIcon: const Icon(LucideIcons.search, size: 14),
                      filled: true,
                      fillColor: isDark ? const Color(0xFF0F172A) : const Color(0xFFF1F5F9),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(8),
                        borderSide: BorderSide.none,
                      ),
                      contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                    ),
                  ),
                ),

                // Channels & DMs Scrollable List
                Expanded(
                  child: ListView(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                    children: [
                      // ── CHANNELS SECTION ───────────────────────────────────
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          _buildSectionHeader(
                            title: 'CHANNELS',
                            count: channelProjects.length,
                            isDark: isDark,
                            onAdd: isTeamLeadOrHOD
                                ? () => _showCreateGroupDialog(context, isDark)
                                : null,
                          ),
                          if (isTeamLeadOrHOD)
                            Padding(
                              padding: const EdgeInsets.only(right: 6),
                              child: InkWell(
                                onTap: () => _showCreateGroupDialog(context, isDark),
                                borderRadius: BorderRadius.circular(6),
                                child: Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                  decoration: BoxDecoration(
                                    color: const Color(0xFF2563EB).withValues(alpha: 0.12),
                                    borderRadius: BorderRadius.circular(6),
                                    border: Border.all(
                                      color: const Color(0xFF2563EB).withValues(alpha: 0.3),
                                    ),
                                  ),
                                  child: const Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Icon(LucideIcons.plus, size: 11, color: Color(0xFF2563EB)),
                                      SizedBox(width: 4),
                                      Text(
                                        'New Group',
                                        style: TextStyle(
                                          fontSize: 10.5,
                                          fontWeight: FontWeight.bold,
                                          color: Color(0xFF2563EB),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                        ],
                      ),
                      const SizedBox(height: 4),
                      ...channelProjects
                          .where((p) => p.projectName.toLowerCase().contains(_searchFilterText))
                          .map((project) {
                        final isSelected = _activeProjectId == project.numericId && !_isDm;
                        return _buildChannelItem(
                          projectId: project.numericId,
                          title: project.projectName.startsWith('#')
                              ? project.projectName
                              : '# ${project.projectName.toLowerCase().replaceAll(' ', '-')}',
                          isSelected: isSelected,
                          isDark: isDark,
                          onTap: () {
                            setState(() {
                              _activeProjectId = project.numericId;
                              _activeTitle = project.projectName;
                              _activeSubtitle = project.description.isNotEmpty
                                  ? project.description
                                  : 'Project Channel';
                              _isDm = false;
                              _dmTargetEmployeeName = null;
                              _dmTargetEmployeeId = null;
                            });
                          },
                        );
                      }),

                      const SizedBox(height: 16),

                      // ── DIRECT MESSAGES SECTION ────────────────────────────
                      _buildSectionHeader(
                        title: 'DIRECT MESSAGES',
                        count: allEmployees.length,
                        isDark: isDark,
                      ),
                      const SizedBox(height: 4),

                      // List all employees for 1-on-1 DMs
                      ...allEmployees
                          .where((emp) =>
                              emp.name.toLowerCase().contains(_searchFilterText) ||
                              emp.designation.toLowerCase().contains(_searchFilterText))
                          .map((emp) {
                        // Find or match DM project for this employee safely
                        final dmProj = dmProjects.where(
                          (p) => p.projectName.toLowerCase().contains(emp.name.toLowerCase()),
                        ).firstOrNull;
                        final isSelected = _isDm && _dmTargetEmployeeName == emp.name;

                        return _buildDmItem(
                          projectId: dmProj?.numericId ?? 0,
                          name: emp.name,
                          role: emp.designation.isNotEmpty ? emp.designation : emp.role,
                          isSelected: isSelected,
                          isDark: isDark,
                          onTap: () async {
                            ProjectModel? targetDm = dmProj;
                            if (targetDm == null) {
                              final service = ProjectService();
                              final created = await service.createProject(ProjectModel(
                                id: '0',
                                projectName: 'DM: $currentUserName & ${emp.name}',
                                clientName: 'Internal Team',
                                companyName: 'ApexDesk Workspace',
                                manager: currentUserName,
                                budget: 0.0,
                                startDate: DateTime.now(),
                                deadline: DateTime.now().add(const Duration(days: 365)),
                                status: 'Running',
                                priority: 'Low',
                                description: 'Direct message between $currentUserName and ${emp.name}',
                                progress: 0.0,
                                projectType: 'DM',
                                teamMembers: [currentUserName, emp.name],
                                memberCount: 2,
                                totalTasks: 0,
                                completedTasks: 0,
                                createdAt: DateTime.now(),
                              ));
                              if (created != null) {
                                targetDm = created;
                                if (currentEmpId.isNotEmpty) {
                                  await service.addProjectMember(created.id, currentEmpId, currentUserName, role: 'Member');
                                }
                                await service.addProjectMember(created.id, emp.employeeId.isNotEmpty ? emp.employeeId : emp.id, emp.name, role: 'Member');
                                ref.read(projectsProvider.notifier).load();
                              }
                            }

                            if (mounted && targetDm != null) {
                              setState(() {
                                _activeProjectId = targetDm!.numericId;
                                _activeTitle = '@ ${emp.name}';
                                _activeSubtitle = emp.designation.isNotEmpty
                                    ? '${emp.designation} • Direct Message'
                                    : 'Direct Message';
                                _isDm = true;
                                _dmTargetEmployeeName = emp.name;
                                _dmTargetEmployeeId = emp.id;
                              });
                            }
                          },
                        );
                      }),
                    ],
                  ),
                ),
              ],
            ),
          ),

          // ═══════════════════════════════════════════════════════════════════
          // 2. CENTER PANEL (Slack Message Stream & Composer)
          // ═══════════════════════════════════════════════════════════════════
          Expanded(
            child: Column(
              children: [
                // Chat Header Bar
                _buildChatHeader(
                  context,
                  isDark: isDark,
                  title: _activeTitle,
                  subtitle: _activeSubtitle,
                  isDm: _isDm,
                  chatState: chatState,
                  isTeamLeadOrHOD: isTeamLeadOrHOD,
                ),

                // Main Chat Stream
                Expanded(
                  child: Stack(
                    children: [
                      if (_activeProjectId == null)
                        Center(
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(LucideIcons.messageSquare, size: 48, color: isDark ? Colors.white30 : Colors.grey.shade400),
                              const SizedBox(height: 12),
                              Text(
                                'Select a channel or direct message to start chatting',
                                style: TextStyle(
                                  color: isDark ? Colors.white60 : const Color(0xFF64748B),
                                  fontSize: 14,
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                            ],
                          ),
                        )
                      else if (chatState == null || chatState.isLoading)
                        const Center(child: CircularProgressIndicator())
                      else if (chatState.messages.isEmpty)
                        _buildEmptyConversationView(isDark)
                      else
                        ListView.builder(
                          controller: _messagesScrollCtrl,
                          reverse: true,
                          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
                          itemCount: chatState.messages.length,
                          itemBuilder: (ctx, idx) {
                            // With reverse: true, idx 0 is at the bottom (newest message)
                            final msg = chatState.messages[chatState.messages.length - 1 - idx];
                            return _buildSlackMessageRow(
                              context,
                              msg: msg,
                              isDark: isDark,
                              currentUserId: currentUserId,
                              currentEmpId: currentEmpId,
                              currentUserName: currentUserName,
                              chatNotifier: chatNotifier!,
                            );
                          },
                        ),

                      // Mention suggestion autocomplete popup
                      if (_showMentionSuggestions)
                        Positioned(
                          bottom: 0,
                          left: 16,
                          right: 16,
                          child: _buildMentionAutocompleteCard(
                            isDark: isDark,
                            employees: allEmployees,
                            query: _mentionQuery,
                          ),
                        ),

                      // Slash command autocomplete popup
                      if (_showSlashSuggestions)
                        Positioned(
                          bottom: 0,
                          left: 16,
                          right: 16,
                          child: _buildSlashCommandAutocompleteCard(
                            isDark: isDark,
                            tasks: allTasks,
                            query: _slashQuery,
                          ),
                        ),
                    ],
                  ),
                ),

                // Replying to banner
                if (_replyingTo != null)
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                    color: isDark ? const Color(0xFF1E293B) : const Color(0xFFF1F5F9),
                    child: Row(
                      children: [
                        const Icon(LucideIcons.reply, size: 14, color: Color(0xFF6366F1)),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            'Replying to ${_replyingTo!.senderName}: "${_replyingTo!.message}"',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontSize: 12),
                          ),
                        ),
                        IconButton(
                          icon: const Icon(LucideIcons.x, size: 14),
                          onPressed: () => setState(() => _replyingTo = null),
                        ),
                      ],
                    ),
                  ),

                // Chat Composer Bar
                if (chatNotifier != null)
                  _buildSlackComposer(
                    context,
                    isDark: isDark,
                    chatNotifier: chatNotifier,
                  ),
              ],
            ),
          ),

          // ═══════════════════════════════════════════════════════════════════
          // 3. RIGHT PANEL: JIRA TASK BOARD & WORKSPACE INSPECTOR (Collapsible)
          // ═══════════════════════════════════════════════════════════════════
          if (_isJiraPanelOpen)
            Container(
              width: 320,
              decoration: BoxDecoration(
                color: isDark ? const Color(0xFF1E293B) : Colors.white,
                border: Border(
                  left: BorderSide(
                    color: isDark ? const Color(0xFF334155) : const Color(0xFFE2E8F0),
                  ),
                ),
              ),
              child: Column(
                children: [
                  // Jira Header
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                    decoration: BoxDecoration(
                      border: Border(
                        bottom: BorderSide(
                          color: isDark ? const Color(0xFF334155) : const Color(0xFFE2E8F0),
                        ),
                      ),
                    ),
                    child: Row(
                      children: [
                        const Icon(LucideIcons.kanbanSquare, size: 18, color: Color(0xFF38BDF8)),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                _isDm ? 'Tasks: $_dmTargetEmployeeName' : 'Jira Project Tasks',
                                style: const TextStyle(
                                  fontSize: 13.5,
                                  fontWeight: FontWeight.bold,
                                ),
                                overflow: TextOverflow.ellipsis,
                              ),
                              Text(
                                '${activeContextTasks.length} active issues',
                                style: TextStyle(
                                  fontSize: 11,
                                  color: isDark ? Colors.white54 : const Color(0xFF64748B),
                                ),
                              ),
                            ],
                          ),
                        ),
                        if (widget.isAdmin)
                          IconButton(
                            icon: const Icon(LucideIcons.plusCircle, size: 18, color: Color(0xFF2563EB)),
                            tooltip: 'Assign New Task',
                            onPressed: () => _openTaskCreationDialog(
                              context,
                              targetEmployeeName: _dmTargetEmployeeName,
                              targetEmployeeId: _dmTargetEmployeeId,
                            ),
                          ),
                      ],
                    ),
                  ),

                  // Filter Chips (All, Pending, In Progress, Completed)
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                    child: Row(
                      children: [
                        _buildFilterPill('ALL', isDark),
                        const SizedBox(width: 4),
                        _buildFilterPill('Pending', isDark),
                        const SizedBox(width: 4),
                        _buildFilterPill('In Progress', isDark),
                        const SizedBox(width: 4),
                        _buildFilterPill('Completed', isDark),
                      ],
                    ),
                  ),

                  const Divider(height: 1, thickness: 0.8),

                  // Tasks List
                  Expanded(
                    child: activeContextTasks.isEmpty
                        ? Center(
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(LucideIcons.checkCheck, size: 36, color: isDark ? Colors.white24 : Colors.grey.shade300),
                                const SizedBox(height: 8),
                                Text(
                                  'No tasks found',
                                  style: TextStyle(
                                    fontSize: 12.5,
                                    color: isDark ? Colors.white54 : Colors.black54,
                                  ),
                                ),
                                if (widget.isAdmin) ...[
                                  const SizedBox(height: 10),
                                  FilledButton.icon(
                                    onPressed: () => _openTaskCreationDialog(
                                      context,
                                      targetEmployeeName: _dmTargetEmployeeName,
                                      targetEmployeeId: _dmTargetEmployeeId,
                                    ),
                                    icon: const Icon(LucideIcons.plus, size: 14, color: Colors.white),
                                    label: const Text(
                                      'Assign Task',
                                      style: TextStyle(
                                        fontSize: 12,
                                        fontWeight: FontWeight.bold,
                                        color: Colors.white,
                                      ),
                                    ),
                                    style: FilledButton.styleFrom(
                                      backgroundColor: const Color(0xFF2563EB),
                                      foregroundColor: Colors.white,
                                      elevation: 1,
                                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                                    ),
                                  ),
                                ],
                              ],
                            ),
                          )
                        : ListView.separated(
                            padding: const EdgeInsets.all(12),
                            itemCount: activeContextTasks.length,
                            separatorBuilder: (_, __) => const SizedBox(height: 10),
                            itemBuilder: (ctx, idx) {
                              final task = activeContextTasks[idx];
                              return _buildJiraTaskCard(context, task: task, isDark: isDark);
                            },
                          ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  // ═══════════════════════════════════════════════════════════════════════════
  //  UI BUILDERS & HELPERS
  // ═══════════════════════════════════════════════════════════════════════════

  Widget _buildSectionHeader({
    required String title,
    required int count,
    required bool isDark,
    VoidCallback? onAdd,
  }) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(
            '$title ($count)',
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.bold,
              letterSpacing: 0.5,
              color: isDark ? Colors.white54 : const Color(0xFF64748B),
            ),
          ),
          if (onAdd != null)
            InkWell(
              onTap: onAdd,
              borderRadius: BorderRadius.circular(4),
              child: const Icon(LucideIcons.plus, size: 14),
            ),
        ],
      ),
    );
  }

  Widget _buildChannelItem({
    required int projectId,
    required String title,
    required bool isSelected,
    required bool isDark,
    required VoidCallback onTap,
  }) {
    return Consumer(
      builder: (context, ref, _) {
        final unreadAsync = ref.watch(projectUnreadCountProvider(projectId));
        final unread = isSelected ? 0 : (unreadAsync.value ?? 0);

        return Container(
          margin: const EdgeInsets.only(bottom: 2),
          decoration: BoxDecoration(
            color: isSelected
                ? const Color(0xFF6366F1).withValues(alpha: 0.14)
                : Colors.transparent,
            borderRadius: BorderRadius.circular(6),
          ),
          child: ListTile(
            dense: true,
            visualDensity: const VisualDensity(horizontal: -2, vertical: -3),
            contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 0),
            leading: Icon(
              LucideIcons.hash,
              size: 15,
              color: isSelected
                  ? const Color(0xFF6366F1)
                  : (isDark ? Colors.white60 : const Color(0xFF64748B)),
            ),
            title: Text(
              title,
              style: TextStyle(
                fontSize: 13,
                fontWeight: isSelected || unread > 0 ? FontWeight.bold : FontWeight.w500,
                color: isSelected
                    ? const Color(0xFF6366F1)
                    : (isDark ? Colors.white : const Color(0xFF0F172A)),
              ),
              overflow: TextOverflow.ellipsis,
            ),
            trailing: unread > 0
                ? Container(
                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                    decoration: BoxDecoration(
                      color: const Color(0xFFEF4444),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Text(
                      '$unread',
                      style: const TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.bold,
                        color: Colors.white,
                      ),
                    ),
                  )
                : null,
            onTap: onTap,
          ),
        );
      },
    );
  }

  Widget _buildDmItem({
    required int projectId,
    required String name,
    required String role,
    required bool isSelected,
    required bool isDark,
    required VoidCallback onTap,
  }) {
    return Consumer(
      builder: (context, ref, _) {
        final unreadAsync = ref.watch(projectUnreadCountProvider(projectId));
        final unread = isSelected ? 0 : (unreadAsync.value ?? 0);

        return Container(
          margin: const EdgeInsets.only(bottom: 2),
          decoration: BoxDecoration(
            color: isSelected
                ? const Color(0xFF6366F1).withValues(alpha: 0.14)
                : Colors.transparent,
            borderRadius: BorderRadius.circular(6),
          ),
          child: ListTile(
            dense: true,
            visualDensity: const VisualDensity(horizontal: -2, vertical: -2),
            contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 2),
            leading: Stack(
              alignment: Alignment.bottomRight,
              children: [
                CircleAvatar(
                  radius: 13,
                  backgroundColor: const Color(0xFF6366F1).withValues(alpha: 0.2),
                  child: Text(
                    name.isNotEmpty ? name[0].toUpperCase() : '?',
                    style: const TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.bold,
                      color: Color(0xFF6366F1),
                    ),
                  ),
                ),
                Container(
                  width: 7,
                  height: 7,
                  decoration: BoxDecoration(
                    color: const Color(0xFF10B981),
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: isDark ? const Color(0xFF1E293B) : Colors.white,
                      width: 1.2,
                    ),
                  ),
                ),
              ],
            ),
            title: Text(
              name,
              style: TextStyle(
                fontSize: 13,
                fontWeight: isSelected || unread > 0 ? FontWeight.bold : FontWeight.w500,
                color: isSelected
                    ? const Color(0xFF6366F1)
                    : (isDark ? Colors.white : const Color(0xFF0F172A)),
              ),
              overflow: TextOverflow.ellipsis,
            ),
            subtitle: Text(
              role,
              style: TextStyle(
                fontSize: 10.5,
                color: isDark ? Colors.white38 : Colors.grey.shade500,
              ),
              overflow: TextOverflow.ellipsis,
            ),
            trailing: unread > 0
                ? Container(
                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                    decoration: BoxDecoration(
                      color: const Color(0xFFEF4444),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Text(
                      '$unread',
                      style: const TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.bold,
                        color: Colors.white,
                      ),
                    ),
                  )
                : null,
            onTap: onTap,
          ),
        );
      },
    );
  }

  Widget _buildChatHeader(
    BuildContext context, {
    required bool isDark,
    required String title,
    required String subtitle,
    required bool isDm,
    required ProjectChatState? chatState,
    required bool isTeamLeadOrHOD,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF1E293B) : Colors.white,
        border: Border(
          bottom: BorderSide(
            color: isDark ? const Color(0xFF334155) : const Color(0xFFE2E8F0),
          ),
        ),
      ),
      child: Row(
        children: [
          Icon(
            isDm ? LucideIcons.atSign : LucideIcons.hash,
            size: 20,
            color: const Color(0xFF6366F1),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                Text(
                  subtitle,
                  style: TextStyle(
                    fontSize: 11.5,
                    color: isDark ? Colors.white54 : const Color(0xFF64748B),
                  ),
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),

          // Header Actions
          Builder(
            builder: (ctx) {
              final allProjs = ref.watch(projectsProvider);
              final activeChan = allProjs.where((p) => p.numericId == _activeProjectId).firstOrNull;
              final linkedProj = activeChan?.linkedProjectId != null
                  ? allProjs.where((p) => p.numericId == activeChan!.linkedProjectId).firstOrNull
                  : null;
              if (linkedProj == null) return const SizedBox.shrink();
              return Padding(
                padding: const EdgeInsets.only(right: 10),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                  decoration: BoxDecoration(
                    color: const Color(0xFF6366F1).withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(6),
                    border: Border.all(
                      color: const Color(0xFF6366F1).withValues(alpha: 0.3),
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(LucideIcons.folderGit2, size: 12, color: Color(0xFF6366F1)),
                      const SizedBox(width: 5),
                      Text(
                        'Project: ${linkedProj.projectName}',
                        style: const TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.bold,
                          color: Color(0xFF6366F1),
                        ),
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
          if (isTeamLeadOrHOD) ...[
            FilledButton.icon(
              onPressed: () => _openTaskCreationDialog(
                context,
                targetEmployeeName: _dmTargetEmployeeName,
                targetEmployeeId: _dmTargetEmployeeId,
              ),
              icon: const Icon(LucideIcons.plusCircle, size: 14, color: Colors.white),
              label: const Text(
                'Assign Jira Task',
                style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: Colors.white),
              ),
              style: FilledButton.styleFrom(
                backgroundColor: const Color(0xFF2563EB),
                foregroundColor: Colors.white,
                elevation: 1,
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
              ),
            ),
            const SizedBox(width: 8),
          ],

          IconButton(
            icon: Icon(
              LucideIcons.kanbanSquare,
              size: 18,
              color: _isJiraPanelOpen ? const Color(0xFF38BDF8) : (isDark ? Colors.white70 : Colors.black87),
            ),
            tooltip: 'Toggle Jira Tasks & Sprints',
            onPressed: () => setState(() => _isJiraPanelOpen = !_isJiraPanelOpen),
          ),
        ],
      ),
    );
  }

  Widget _buildMessageText(String text, bool isMe, bool isDark) {
    if (text.isEmpty) return const SizedBox.shrink();
    final words = text.split(' ');
    final spans = <InlineSpan>[];
    for (int i = 0; i < words.length; i++) {
      final word = words[i];
      if (word.startsWith('@') && word.length > 1) {
        spans.add(
          WidgetSpan(
            alignment: PlaceholderAlignment.middle,
            child: Container(
              margin: const EdgeInsets.symmetric(horizontal: 2),
              padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
              decoration: BoxDecoration(
                color: const Color(0xFF2563EB).withValues(alpha: 0.15),
                borderRadius: BorderRadius.circular(4),
              ),
              child: Text(
                word,
                style: const TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.bold,
                  color: Color(0xFF2563EB),
                ),
              ),
            ),
          ),
        );
        spans.add(const TextSpan(text: ' '));
      } else {
        spans.add(
          TextSpan(
            text: i == words.length - 1 ? word : '$word ',
            style: TextStyle(
              fontSize: 13.5,
              height: 1.4,
              color: isDark ? Colors.white : const Color(0xFF0F172A),
            ),
          ),
        );
      }
    }
    return SelectableText.rich(
      TextSpan(children: spans),
    );
  }

  // ─── Rich Chat Attachment Widget (Thumbnails, Lightbox & Download) ─────────
  Widget _buildMessageAttachmentWidget(
    BuildContext context, {
    required ProjectMessageModel msg,
    required bool isMe,
    required bool isDark,
  }) {
    final rawUrl = msg.attachmentUrl ?? '';
    final fileName = msg.attachmentName ?? 'Attachment';
    final fileSize = msg.attachmentSize;
    final isImg = _isImageAttachment(fileName, rawUrl);
    final resolvedUrl = _resolveAttachmentUrl(rawUrl);

    return Column(
      crossAxisAlignment: isMe ? CrossAxisAlignment.end : CrossAxisAlignment.start,
      children: [
        // If image: show thumbnail preview that opens lightbox on click
        if (isImg && resolvedUrl.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(bottom: 6),
            child: GestureDetector(
              onTap: () => _showImagePreviewDialog(
                context,
                url: resolvedUrl,
                fileName: fileName,
                isDark: isDark,
              ),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(8),
                child: Container(
                  constraints: const BoxConstraints(
                    maxWidth: 320,
                    maxHeight: 220,
                  ),
                  decoration: BoxDecoration(
                    color: isDark ? Colors.black38 : Colors.grey.shade200,
                    border: Border.all(
                      color: isDark ? Colors.white24 : const Color(0xFFBAE6FD),
                    ),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Stack(
                    children: [
                      Image.network(
                        resolvedUrl,
                        fit: BoxFit.cover,
                        loadingBuilder: (ctx, child, progress) {
                          if (progress == null) return child;
                          return const SizedBox(
                            width: 200,
                            height: 140,
                            child: Center(child: CircularProgressIndicator(strokeWidth: 2)),
                          );
                        },
                        errorBuilder: (ctx, err, stack) {
                          return Container(
                            padding: const EdgeInsets.all(12),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const Icon(LucideIcons.imageOff, size: 20, color: Colors.grey),
                                const SizedBox(width: 8),
                                Flexible(
                                  child: Text(
                                    fileName,
                                    style: const TextStyle(fontSize: 11),
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                              ],
                            ),
                          );
                        },
                      ),
                      Positioned(
                        bottom: 6,
                        right: 6,
                        child: Container(
                          padding: const EdgeInsets.all(4),
                          decoration: BoxDecoration(
                            color: Colors.black.withValues(alpha: 0.6),
                            borderRadius: BorderRadius.circular(4),
                          ),
                          child: const Icon(LucideIcons.maximize2, size: 12, color: Colors.white),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),

        // Attachment Action Chip
        Material(
          color: Colors.transparent,
          child: InkWell(
            onTap: () {
              if (isImg) {
                _showImagePreviewDialog(
                  context,
                  url: resolvedUrl,
                  fileName: fileName,
                  isDark: isDark,
                );
              } else {
                _downloadAndOpenAttachment(
                  context,
                  url: resolvedUrl,
                  fileName: fileName,
                );
              }
            },
            borderRadius: BorderRadius.circular(8),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
              decoration: BoxDecoration(
                color: isDark ? Colors.black38 : Colors.white.withValues(alpha: 0.85),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(
                  color: isDark ? Colors.white24 : const Color(0xFFBAE6FD),
                  width: 1.2,
                ),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.04),
                    blurRadius: 4,
                    offset: const Offset(0, 1),
                  ),
                ],
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    isImg ? LucideIcons.image : LucideIcons.fileText,
                    size: 16,
                    color: isImg ? const Color(0xFF10B981) : const Color(0xFF0284C7),
                  ),
                  const SizedBox(width: 8),
                  ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 180),
                    child: Text(
                      fileName,
                      style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  if (fileSize != null && fileSize.isNotEmpty) ...[
                    const SizedBox(width: 6),
                    Text(
                      '($fileSize)',
                      style: TextStyle(
                        fontSize: 11,
                        color: isDark ? Colors.white54 : Colors.grey.shade600,
                      ),
                    ),
                  ],
                  const SizedBox(width: 8),
                  InkWell(
                    onTap: () => _downloadAndOpenAttachment(
                      context,
                      url: resolvedUrl,
                      fileName: fileName,
                    ),
                    borderRadius: BorderRadius.circular(4),
                    child: Container(
                      padding: const EdgeInsets.all(4),
                      decoration: BoxDecoration(
                        color: const Color(0xFF2563EB).withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(4),
                      ),
                      child: const Icon(LucideIcons.download, size: 13, color: Color(0xFF2563EB)),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildSlackMessageRow(
    BuildContext context, {
    required ProjectMessageModel msg,
    required bool isDark,
    required int? currentUserId,
    required String? currentEmpId,
    required String? currentUserName,
    required ProjectChatNotifier chatNotifier,
  }) {
    final isMe = msg.isMe(currentUserId, currentEmpId, currentUserName);
    final isJiraTaskMessage = msg.message.startsWith('[JIRA_TASK]') ||
        msg.message.startsWith('[JIRA_UPDATE]') ||
        msg.message.startsWith('[WORK_UPDATE]') ||
        msg.messageType == 'SYSTEM_UPDATE';
    final timeStr = DateFormat('h:mm a').format(msg.createdAt);

    // If it's a Jira task announcement card:
    // When isMe: align to the RIGHT with YOU badge!
    // When !isMe: align to the LEFT
    if (isJiraTaskMessage) {
      if (isMe) {
        return Padding(
          padding: const EdgeInsets.only(bottom: 16),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.end,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Flexible(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Padding(
                      padding: const EdgeInsets.only(bottom: 4, right: 2),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            timeStr,
                            style: TextStyle(
                              fontSize: 11,
                              color: isDark ? Colors.white38 : Colors.grey.shade500,
                            ),
                          ),
                          const SizedBox(width: 6),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                            decoration: BoxDecoration(
                              color: const Color(0xFF2563EB).withValues(alpha: 0.15),
                              borderRadius: BorderRadius.circular(4),
                            ),
                            child: const Text(
                              'YOU',
                              style: TextStyle(
                                fontSize: 9,
                                fontWeight: FontWeight.bold,
                                color: Color(0xFF2563EB),
                              ),
                            ),
                          ),
                          const SizedBox(width: 6),
                          Text(
                            msg.senderName,
                            style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.bold),
                          ),
                        ],
                      ),
                    ),
                    _buildInteractiveJiraCardInChat(
                      context,
                      msg: msg,
                      isDark: isDark,
                      isMe: true,
                      chatNotifier: chatNotifier,
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 10),
              CircleAvatar(
                radius: 16,
                backgroundColor: const Color(0xFF0284C7),
                child: Text(
                  msg.senderName.isNotEmpty ? msg.senderName[0].toUpperCase() : '?',
                  style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12.5, color: Colors.white),
                ),
              ),
            ],
          ),
        );
      }

      // If !isMe: Left side Jira card
      return Padding(
        padding: const EdgeInsets.only(bottom: 16),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.start,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            CircleAvatar(
              radius: 16,
              backgroundColor: const Color(0xFF38BDF8).withValues(alpha: 0.2),
              child: const Icon(LucideIcons.kanbanSquare, size: 16, color: Color(0xFF0284C7)),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Text(
                        msg.senderName,
                        style: const TextStyle(fontSize: 13, fontWeight: FontWeight.bold),
                      ),
                      const SizedBox(width: 6),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1.5),
                        decoration: BoxDecoration(
                          color: const Color(0xFF6366F1).withValues(alpha: 0.15),
                          borderRadius: BorderRadius.circular(4),
                        ),
                        child: Text(
                          msg.senderRole.toUpperCase() == 'ADMIN' ? 'ADMIN' : 'TEAM',
                          style: const TextStyle(
                            fontSize: 9.5,
                            fontWeight: FontWeight.bold,
                            color: Color(0xFF6366F1),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Text(
                        timeStr,
                        style: TextStyle(
                          fontSize: 11,
                          color: isDark ? Colors.white38 : Colors.grey.shade500,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  _buildInteractiveJiraCardInChat(
                    context,
                    msg: msg,
                    isDark: isDark,
                    isMe: false,
                    chatNotifier: chatNotifier,
                  ),
                ],
              ),
            ),
          ],
        ),
      );
    }

    // Normal chat message:
    // Sender (isMe): Align RIGHT with light blue bubble
    // Other users: Align LEFT with neutral bubble
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Row(
        mainAxisAlignment: isMe ? MainAxisAlignment.end : MainAxisAlignment.start,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // If other user: Avatar on the LEFT
          if (!isMe) ...[
            CircleAvatar(
              radius: 16,
              backgroundColor: msg.senderRole.toUpperCase() == 'ADMIN'
                  ? const Color(0xFF6366F1).withValues(alpha: 0.2)
                  : const Color(0xFF3B82F6).withValues(alpha: 0.2),
              child: Text(
                msg.senderName.isNotEmpty ? msg.senderName[0].toUpperCase() : '?',
                style: TextStyle(
                  fontWeight: FontWeight.bold,
                  fontSize: 12.5,
                  color: msg.senderRole.toUpperCase() == 'ADMIN'
                      ? const Color(0xFF6366F1)
                      : const Color(0xFF3B82F6),
                ),
              ),
            ),
            const SizedBox(width: 10),
          ],

          // Message bubble column with maximum width constraint
          Flexible(
            child: Column(
              crossAxisAlignment: isMe ? CrossAxisAlignment.end : CrossAxisAlignment.start,
              children: [
                // Header (Name + Badge + Time)
                Padding(
                  padding: const EdgeInsets.only(bottom: 4, left: 2, right: 2),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (isMe) ...[
                        Text(
                          timeStr,
                          style: TextStyle(
                            fontSize: 11,
                            color: isDark ? Colors.white38 : Colors.grey.shade500,
                          ),
                        ),
                        const SizedBox(width: 6),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                          decoration: BoxDecoration(
                            color: const Color(0xFF2563EB).withValues(alpha: 0.15),
                            borderRadius: BorderRadius.circular(4),
                          ),
                          child: const Text(
                            'YOU',
                            style: TextStyle(
                              fontSize: 9,
                              fontWeight: FontWeight.bold,
                              color: Color(0xFF2563EB),
                            ),
                          ),
                        ),
                        const SizedBox(width: 6),
                        Text(
                          msg.senderName,
                          style: const TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ] else ...[
                        Text(
                          msg.senderName,
                          style: const TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        const SizedBox(width: 6),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                          decoration: BoxDecoration(
                            color: msg.senderRole.toUpperCase() == 'ADMIN'
                                ? const Color(0xFF6366F1).withValues(alpha: 0.15)
                                : const Color(0xFF10B981).withValues(alpha: 0.15),
                            borderRadius: BorderRadius.circular(4),
                          ),
                          child: Text(
                            msg.senderRole.toUpperCase() == 'ADMIN' ? 'ADMIN' : 'TEAM',
                            style: TextStyle(
                              fontSize: 9,
                              fontWeight: FontWeight.bold,
                              color: msg.senderRole.toUpperCase() == 'ADMIN'
                                  ? const Color(0xFF6366F1)
                                  : const Color(0xFF10B981),
                            ),
                          ),
                        ),
                        const SizedBox(width: 6),
                        Text(
                          timeStr,
                          style: TextStyle(
                            fontSize: 11,
                            color: isDark ? Colors.white38 : Colors.grey.shade500,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),

                // Chat Bubble Container (Light Blue for sender!)
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                  decoration: BoxDecoration(
                    color: isMe
                        ? (isDark
                            ? const Color(0xFF1E3A8A).withValues(alpha: 0.45)
                            : const Color(0xFFE0F2FE)) // Light Blue for sender
                        : (isDark
                            ? const Color(0xFF1E293B)
                            : const Color(0xFFF1F5F9)),
                    borderRadius: BorderRadius.only(
                      topLeft: const Radius.circular(14),
                      topRight: const Radius.circular(14),
                      bottomLeft: Radius.circular(isMe ? 14 : 3),
                      bottomRight: Radius.circular(isMe ? 3 : 14),
                    ),
                    border: Border.all(
                      color: isMe
                          ? (isDark
                              ? const Color(0xFF3B82F6).withValues(alpha: 0.4)
                              : const Color(0xFFBAE6FD)) // Light blue border
                          : (isDark
                              ? const Color(0xFF334155)
                              : const Color(0xFFE2E8F0)),
                      width: 1,
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: isDark ? 0.2 : 0.03),
                        blurRadius: 4,
                        offset: const Offset(0, 1),
                      ),
                    ],
                  ),
                  child: Column(
                    crossAxisAlignment: isMe ? CrossAxisAlignment.end : CrossAxisAlignment.start,
                    children: [
                      _buildMessageText(msg.message, isMe, isDark),

                      // Rich Attachment preview (Images + Files with Download & Lightbox)
                      if (msg.attachmentUrl != null) ...[
                        const SizedBox(height: 8),
                        _buildMessageAttachmentWidget(
                          context,
                          msg: msg,
                          isMe: isMe,
                          isDark: isDark,
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ),
          ),

          // If me: Avatar on the RIGHT
          if (isMe) ...[
            const SizedBox(width: 10),
            CircleAvatar(
              radius: 16,
              backgroundColor: const Color(0xFF0284C7),
              child: Text(
                msg.senderName.isNotEmpty ? msg.senderName[0].toUpperCase() : '?',
                style: const TextStyle(
                  fontWeight: FontWeight.bold,
                  fontSize: 12.5,
                  color: Colors.white,
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildInteractiveJiraCardInChat(
    BuildContext context, {
    required ProjectMessageModel msg,
    required bool isDark,
    bool isMe = false,
    required ProjectChatNotifier chatNotifier,
  }) {
    final isJiraUpdate = msg.message.startsWith('[JIRA_UPDATE]');
    final isWorkUpdate = msg.message.startsWith('[WORK_UPDATE]');

    final cardTitle = isJiraUpdate
        ? 'JIRA TASK PROGRESS UPDATE'
        : (isWorkUpdate ? 'DAILY WORK LOG UPDATE' : 'JIRA TASK CARD');

    final cardIcon = isJiraUpdate
        ? LucideIcons.badgeCheck
        : (isWorkUpdate ? LucideIcons.calendarCheck2 : LucideIcons.kanbanSquare);

    final cardColor = isJiraUpdate
        ? const Color(0xFF6366F1)
        : (isWorkUpdate ? const Color(0xFF10B981) : const Color(0xFF38BDF8));

    final badgeLabel = isJiraUpdate
        ? 'PROGRESS LOGGED'
        : (isWorkUpdate ? 'TODAY\'S UPDATE' : 'HIGH PRIORITY');

    final cleanText = msg.message
        .replaceFirst('[JIRA_TASK]', '')
        .replaceFirst('[JIRA_UPDATE]', '')
        .replaceFirst('[WORK_UPDATE]', '')
        .trim();

    final allTasks = ref.read(allWorkspaceTasksProvider);
    // Find task mentioned in the card
    TodayTask? matchedTask;
    for (final t in allTasks) {
      if (cleanText.toLowerCase().contains(t.title.toLowerCase()) ||
          cleanText.toLowerCase().contains('task #${t.id}') ||
          cleanText.toLowerCase().contains('id: ${t.id}')) {
        matchedTask = t;
        break;
      }
    }

    // Extract progress % and hours spent from cleanText if present
    final progMatch = RegExp(r'(\d+)%').firstMatch(cleanText);
    final parsedProgress = progMatch != null
        ? int.tryParse(progMatch.group(1)!)
        : (matchedTask?.isCompleted == true ? 100 : (matchedTask?.isInProgress == true ? 50 : null));
    final hoursMatch = RegExp(r'([\d.]+)\s*hrs?').firstMatch(cleanText);
    final parsedHours = hoursMatch?.group(1);

    return Container(
      constraints: const BoxConstraints(maxWidth: 580),
      margin: const EdgeInsets.only(top: 4),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: isMe
            ? (isDark ? const Color(0xFF1E3A8A).withValues(alpha: 0.35) : const Color(0xFFF0F9FF))
            : (isDark ? const Color(0xFF0F172A) : Colors.white),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
          color: isMe
              ? (isDark ? const Color(0xFF3B82F6).withValues(alpha: 0.4) : const Color(0xFFBAE6FD))
              : cardColor.withValues(alpha: 0.4),
          width: 1.2,
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.04),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(5),
                decoration: BoxDecoration(
                  color: cardColor.withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Icon(cardIcon, size: 14, color: cardColor),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  cardTitle,
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.bold,
                    letterSpacing: 0.5,
                    color: cardColor,
                  ),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                decoration: BoxDecoration(
                  color: cardColor.withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(4),
                ),
                child: Text(
                  badgeLabel,
                  style: TextStyle(fontSize: 9.5, fontWeight: FontWeight.bold, color: cardColor),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            cleanText,
            style: const TextStyle(fontSize: 13, fontWeight: FontWeight.bold, height: 1.35),
          ),
          if (parsedProgress != null) ...[
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(6),
                    child: LinearProgressIndicator(
                      value: (parsedProgress / 100.0).clamp(0.0, 1.0),
                      minHeight: 7,
                      backgroundColor: isDark ? const Color(0xFF334155) : const Color(0xFFE2E8F0),
                      valueColor: AlwaysStoppedAnimation<Color>(
                        parsedProgress == 100
                            ? const Color(0xFF10B981)
                            : (parsedProgress > 50 ? const Color(0xFF2563EB) : const Color(0xFFF59E0B)),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                  decoration: BoxDecoration(
                    color: const Color(0xFF2563EB).withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(5),
                  ),
                  child: Text(
                    '$parsedProgress%',
                    style: const TextStyle(fontSize: 10.5, fontWeight: FontWeight.bold, color: Color(0xFF2563EB)),
                  ),
                ),
                if (parsedHours != null) ...[
                  const SizedBox(width: 6),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                    decoration: BoxDecoration(
                      color: const Color(0xFF10B981).withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(5),
                    ),
                    child: Text(
                      '⏱️ $parsedHours hrs',
                      style: const TextStyle(fontSize: 10.5, fontWeight: FontWeight.bold, color: Color(0xFF10B981)),
                    ),
                  ),
                ],
              ],
            ),
          ],
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              FilledButton.icon(
                onPressed: () {
                  // Open the right-side Jira Task panel and highlight the task
                  setState(() {
                    _isJiraPanelOpen = true;
                    _jiraStatusFilter = 'ALL';
                  });
                  if (matchedTask != null) {
                    // Show a toast indicating which task was opened
                    ToastService.info(
                      context,
                      'Showing "${matchedTask.title}" in Jira Task Board →',
                      title: 'Task Board',
                    );
                  } else {
                    ToastService.info(
                      context,
                      'Jira Task Board opened in the right panel.',
                      title: 'Task Board',
                    );
                  }
                },
                icon: const Icon(LucideIcons.externalLink, size: 12, color: Colors.white),
                label: const Text('View in Task Board', style: TextStyle(fontSize: 11, color: Colors.white, fontWeight: FontWeight.bold)),
                style: FilledButton.styleFrom(
                  backgroundColor: cardColor,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  visualDensity: VisualDensity.compact,
                ),
              ),
              OutlinedButton.icon(
                onPressed: () {
                  _openQuickTaskProgressDialog(
                    context,
                    preselectedTask: matchedTask,
                    chatNotifier: chatNotifier,
                  );
                },
                icon: const Icon(LucideIcons.gauge, size: 12),
                label: const Text('Log Hours & %', style: TextStyle(fontSize: 11)),
                style: OutlinedButton.styleFrom(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  visualDensity: VisualDensity.compact,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildSlashCommandAutocompleteCard({
    required bool isDark,
    required List<TodayTask> tasks,
    required String query,
  }) {
    final commands = <Map<String, String>>[
      {
        'cmd': '/update <work summary>',
        'desc': 'Log daily work update to Today\'s Tasks',
        'template': '/update ',
      },
      {
        'cmd': '/update/jira/<task_name> <work_summary>',
        'desc': 'Log daily update & 75% progress directly to a Jira task',
        'template': '/update/jira/',
      },
      {
        'cmd': '/jira <task_name> <work_summary>',
        'desc': 'Shortcut to log progress & note to a Jira task',
        'template': '/jira ',
      },
    ];

    final cleanQuery = query.toLowerCase().trim();
    final matchedCmds = commands.where((c) {
      return c['cmd']!.toLowerCase().contains(cleanQuery) ||
          c['desc']!.toLowerCase().contains(cleanQuery);
    }).toList();

    return Material(
      elevation: 8,
      borderRadius: BorderRadius.circular(10),
      color: isDark ? const Color(0xFF1E293B) : Colors.white,
      child: Container(
        constraints: const BoxConstraints(maxHeight: 250),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
            color: isDark ? const Color(0xFF334155) : const Color(0xFFCBD5E1),
          ),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.08),
              blurRadius: 10,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: ListView(
          shrinkWrap: true,
          padding: const EdgeInsets.symmetric(vertical: 4),
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              child: Row(
                children: [
                  const Icon(LucideIcons.terminal, size: 13, color: Color(0xFF2563EB)),
                  const SizedBox(width: 6),
                  Text(
                    'SLASH COMMANDS (CHAT & JIRA INTEGRATION)',
                    style: TextStyle(
                      fontSize: 10.5,
                      fontWeight: FontWeight.bold,
                      letterSpacing: 0.5,
                      color: isDark ? Colors.white54 : const Color(0xFF64748B),
                    ),
                  ),
                ],
              ),
            ),
            const Divider(height: 1),
            ...matchedCmds.map((c) {
              return ListTile(
                dense: true,
                leading: Container(
                  padding: const EdgeInsets.all(6),
                  decoration: BoxDecoration(
                    color: const Color(0xFF2563EB).withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: const Icon(LucideIcons.slash, size: 14, color: Color(0xFF2563EB)),
                ),
                title: Text(
                  c['cmd']!,
                  style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.bold, fontFamily: 'monospace'),
                ),
                subtitle: Text(
                  c['desc']!,
                  style: TextStyle(fontSize: 11, color: isDark ? Colors.white60 : Colors.black54),
                ),
                onTap: () => _insertSlashCommand(c['template']!),
              );
            }),
            if (tasks.isNotEmpty) ...[
              const Divider(height: 1),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                child: Text(
                  'TAP JIRA TASK TO AUTOFILL /update/jira/...',
                  style: TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.bold,
                    color: isDark ? Colors.white38 : Colors.grey.shade600,
                  ),
                ),
              ),
              ...tasks.take(4).map((t) {
                return ListTile(
                  dense: true,
                  visualDensity: VisualDensity.compact,
                  leading: const Icon(LucideIcons.kanbanSquare, size: 14, color: Color(0xFF0284C7)),
                  title: Text(
                    t.title,
                    style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
                    overflow: TextOverflow.ellipsis,
                  ),
                  trailing: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                    decoration: BoxDecoration(
                      color: const Color(0xFF2563EB).withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(4),
                    ),
                    child: const Text(
                      'Log Progress',
                      style: TextStyle(fontSize: 10, color: Color(0xFF2563EB), fontWeight: FontWeight.bold),
                    ),
                  ),
                  onTap: () {
                    setState(() => _showSlashSuggestions = false);
                    if (_activeProjectId != null) {
                      _openQuickTaskProgressDialog(
                        context,
                        preselectedTask: t,
                        chatNotifier: ref.read(projectChatProvider(_activeProjectId!).notifier),
                      );
                    }
                  },
                );
              }),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildSlackComposer(
    BuildContext context, {
    required bool isDark,
    required ProjectChatNotifier chatNotifier,
  }) {
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 6, 16, 12),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF1E293B) : Colors.white,
        border: Border(
          top: BorderSide(
            color: isDark ? const Color(0xFF334155) : const Color(0xFFE2E8F0),
          ),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // ── Antigravity-Style Staged Attachments Preview Strip ─────────────
          if (_stagedFiles.isNotEmpty)
            Container(
              margin: const EdgeInsets.only(bottom: 8),
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
              decoration: BoxDecoration(
                color: isDark ? const Color(0xFF0F172A) : const Color(0xFFF1F5F9),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(
                  color: isDark ? const Color(0xFF334155) : const Color(0xFFCBD5E1),
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const Icon(LucideIcons.paperclip, size: 13, color: Color(0xFF2563EB)),
                      const SizedBox(width: 6),
                      Text(
                        'Attached Files (${_stagedFiles.length}) • Will be sent with your message',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.bold,
                          color: isDark ? Colors.white70 : const Color(0xFF334155),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: _stagedFiles.map((file) {
                        return Container(
                          margin: const EdgeInsets.only(right: 8),
                          padding: const EdgeInsets.all(6),
                          decoration: BoxDecoration(
                            color: isDark ? const Color(0xFF1E293B) : Colors.white,
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(
                              color: const Color(0xFF2563EB).withValues(alpha: 0.35),
                            ),
                            boxShadow: [
                              BoxShadow(
                                color: Colors.black.withValues(alpha: 0.04),
                                blurRadius: 4,
                                offset: const Offset(0, 1),
                              ),
                            ],
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              if (file.isImage)
                                ClipRRect(
                                  borderRadius: BorderRadius.circular(4),
                                  child: Image.file(
                                    File(file.path),
                                    width: 36,
                                    height: 36,
                                    fit: BoxFit.cover,
                                    errorBuilder: (_, __, ___) => const Icon(LucideIcons.image, size: 24),
                                  ),
                                )
                              else
                                Container(
                                  padding: const EdgeInsets.all(6),
                                  decoration: BoxDecoration(
                                    color: const Color(0xFF2563EB).withValues(alpha: 0.12),
                                    borderRadius: BorderRadius.circular(6),
                                  ),
                                  child: const Icon(LucideIcons.fileText, size: 20, color: Color(0xFF2563EB)),
                                ),
                              const SizedBox(width: 8),
                              Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  ConstrainedBox(
                                    constraints: const BoxConstraints(maxWidth: 160),
                                    child: Text(
                                      file.name,
                                      style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold),
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ),
                                  Text(
                                    file.formattedSize,
                                    style: TextStyle(
                                      fontSize: 10.5,
                                      color: isDark ? Colors.white54 : Colors.grey.shade600,
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(width: 8),
                              InkWell(
                                onTap: () {
                                  setState(() {
                                    _stagedFiles.remove(file);
                                  });
                                },
                                borderRadius: BorderRadius.circular(12),
                                child: Padding(
                                  padding: const EdgeInsets.all(4),
                                  child: Icon(
                                    LucideIcons.x,
                                    size: 14,
                                    color: isDark ? Colors.white60 : Colors.black54,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        );
                      }).toList(),
                    ),
                  ),
                ],
              ),
            ),

          if (_isUploadingFiles)
            const Padding(
              padding: EdgeInsets.only(bottom: 6),
              child: LinearProgressIndicator(),
            ),

          // ── Composer Toolbar ──────────────────────────────────────────────
          Row(
            children: [
              IconButton(
                icon: const Icon(LucideIcons.paperclip, size: 18),
                tooltip: 'Attach file (Stage & Preview)',
                onPressed: _pickFilesForStaging,
              ),
              IconButton(
                icon: const Icon(LucideIcons.atSign, size: 18, color: Color(0xFF6366F1)),
                tooltip: 'Mention someone (@)',
                onPressed: _triggerMentionFromButton,
              ),
              IconButton(
                icon: const Icon(LucideIcons.slash, size: 18, color: Color(0xFF2563EB)),
                tooltip: 'Slash commands (/update, /jira)',
                onPressed: () => _insertSlashCommand('/'),
              ),
              InkWell(
                onTap: () => _openQuickTaskProgressDialog(context, chatNotifier: chatNotifier),
                borderRadius: BorderRadius.circular(6),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  margin: const EdgeInsets.only(left: 4),
                  decoration: BoxDecoration(
                    color: const Color(0xFF10B981).withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(6),
                    border: Border.all(color: const Color(0xFF10B981).withValues(alpha: 0.3)),
                  ),
                  child: const Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(LucideIcons.gauge, size: 13, color: Color(0xFF10B981)),
                      SizedBox(width: 4),
                      Text(
                        'Log Progress & Hours',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.bold,
                          color: Color(0xFF10B981),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              if (widget.isAdmin)
                IconButton(
                  icon: const Icon(LucideIcons.listPlus, size: 18, color: Color(0xFF2563EB)),
                  tooltip: 'Assign Jira Task directly from chat',
                  onPressed: () => _openTaskCreationDialog(
                    context,
                    targetEmployeeName: _dmTargetEmployeeName,
                    targetEmployeeId: _dmTargetEmployeeId,
                  ),
                ),
              const Spacer(),
            ],
          ),

          // ── Input Field & Send Button ─────────────────────────────────────
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _messageInputCtrl,
                  focusNode: _inputFocusNode,
                  maxLines: 4,
                  minLines: 1,
                  textInputAction: TextInputAction.send,
                  onSubmitted: (_) => _sendMessage(chatNotifier),
                  decoration: InputDecoration(
                    hintText: _isDm
                        ? 'Message $_dmTargetEmployeeName... Type @ to tag, / for commands'
                        : 'Message $_activeTitle... Type @ to tag, / for commands',
                    hintStyle: TextStyle(
                      fontSize: 13,
                      color: isDark ? Colors.white38 : Colors.grey.shade400,
                    ),
                    border: InputBorder.none,
                    isDense: true,
                    contentPadding: const EdgeInsets.symmetric(vertical: 8),
                  ),
                ),
              ),
              IconButton(
                icon: const Icon(LucideIcons.send, size: 18, color: Color(0xFF6366F1)),
                onPressed: () => _sendMessage(chatNotifier),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildMentionAutocompleteCard({
    required bool isDark,
    required List<EmployeeModel> employees,
    required String query,
  }) {
    final cleanQuery = query.toLowerCase().trim();

    // 1. Build list of all taggable targets, explicitly including Admin!
    final targets = <Map<String, dynamic>>[];

    // Add Admin (System Administrator)
    targets.add({
      'name': 'Admin',
      'role': 'Super Administrator',
      'badge': 'ADMIN',
      'avatar': 'A',
      'color': const Color(0xFF6366F1),
    });

    // Add Channel / Everyone broadcast
    targets.add({
      'name': 'channel',
      'role': 'Notify all members in this channel',
      'badge': 'ALL',
      'avatar': '#',
      'color': const Color(0xFFF59E0B),
    });

    // Add Employees / Teammates
    for (final emp in employees) {
      targets.add({
        'name': emp.name,
        'role': emp.designation.isNotEmpty ? emp.designation : emp.role,
        'badge': 'TEAM',
        'avatar': emp.name.isNotEmpty ? emp.name[0].toUpperCase() : '?',
        'color': const Color(0xFF10B981),
      });
    }

    final matches = targets.where((t) {
      final name = (t['name'] as String).toLowerCase();
      final role = (t['role'] as String).toLowerCase();
      return name.contains(cleanQuery) || role.contains(cleanQuery);
    }).toList();

    if (matches.isEmpty) return const SizedBox.shrink();

    return Material(
      elevation: 8,
      borderRadius: BorderRadius.circular(10),
      color: isDark ? const Color(0xFF1E293B) : Colors.white,
      child: Container(
        constraints: const BoxConstraints(maxHeight: 220),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
            color: isDark ? const Color(0xFF334155) : const Color(0xFFCBD5E1),
          ),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.08),
              blurRadius: 10,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: ListView.separated(
          shrinkWrap: true,
          padding: const EdgeInsets.symmetric(vertical: 4),
          itemCount: matches.length,
          separatorBuilder: (_, __) => Divider(
            height: 1,
            color: isDark ? const Color(0xFF334155) : const Color(0xFFF1F5F9),
          ),
          itemBuilder: (ctx, idx) {
            final target = matches[idx];
            final name = target['name'] as String;
            final role = target['role'] as String;
            final badge = target['badge'] as String;
            final avatar = target['avatar'] as String;
            final color = target['color'] as Color;

            return ListTile(
              dense: true,
              leading: CircleAvatar(
                radius: 14,
                backgroundColor: color.withValues(alpha: 0.15),
                child: Text(
                  avatar,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.bold,
                    color: color,
                  ),
                ),
              ),
              title: Row(
                children: [
                  Text(
                    name,
                    style: const TextStyle(fontSize: 13, fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(width: 8),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                    decoration: BoxDecoration(
                      color: color.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(4),
                    ),
                    child: Text(
                      badge,
                      style: TextStyle(
                        fontSize: 9,
                        fontWeight: FontWeight.bold,
                        color: color,
                      ),
                    ),
                  ),
                ],
              ),
              subtitle: Text(
                role,
                style: TextStyle(
                  fontSize: 11,
                  color: isDark ? Colors.white60 : const Color(0xFF64748B),
                ),
              ),
              onTap: () => _insertMention(name),
            );
          },
        ),
      ),
    );
  }

  Widget _buildEmptyConversationView(bool isDark) {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(LucideIcons.messagesSquare, size: 48, color: isDark ? Colors.white24 : Colors.grey.shade300),
          const SizedBox(height: 12),
          Text(
            'Welcome to $_activeTitle!',
            style: const TextStyle(fontSize: 15, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 4),
          Text(
            'This is the start of the conversation. Assign tasks or send a message below.',
            style: TextStyle(fontSize: 12, color: isDark ? Colors.white54 : Colors.grey.shade600),
          ),
        ],
      ),
    );
  }

  Widget _buildFilterPill(String filter, bool isDark) {
    final isSelected = _jiraStatusFilter == filter;
    return InkWell(
      onTap: () => setState(() => _jiraStatusFilter = filter),
      borderRadius: BorderRadius.circular(6),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        decoration: BoxDecoration(
          color: isSelected
              ? const Color(0xFF2563EB)
              : (isDark ? const Color(0xFF0F172A) : const Color(0xFFF1F5F9)),
          borderRadius: BorderRadius.circular(6),
        ),
        child: Text(
          filter,
          style: TextStyle(
            fontSize: 11,
            fontWeight: isSelected ? FontWeight.bold : FontWeight.w500,
            color: isSelected ? Colors.white : (isDark ? Colors.white70 : Colors.black87),
          ),
        ),
      ),
    );
  }

  Widget _buildJiraTaskCard(BuildContext context, {required TodayTask task, required bool isDark}) {
    final isDone = task.isCompleted;
    final isInProgress = task.isInProgress;

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF0F172A) : const Color(0xFFF8FAFC),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
          color: isDark ? const Color(0xFF334155) : const Color(0xFFE2E8F0),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                decoration: BoxDecoration(
                  color: (isDone
                          ? const Color(0xFF10B981)
                          : (isInProgress ? const Color(0xFF2563EB) : const Color(0xFFF59E0B)))
                      .withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(4),
                ),
                child: Text(
                  task.status.toUpperCase(),
                  style: TextStyle(
                    fontSize: 9.5,
                    fontWeight: FontWeight.bold,
                    color: isDone
                        ? const Color(0xFF10B981)
                        : (isInProgress ? const Color(0xFF2563EB) : const Color(0xFFF59E0B)),
                  ),
                ),
              ),
              const Spacer(),
              Text(
                task.priority,
                style: TextStyle(
                  fontSize: 10.5,
                  fontWeight: FontWeight.bold,
                  color: task.priority.toLowerCase() == 'high'
                      ? const Color(0xFFEF4444)
                      : const Color(0xFF64748B),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            task.title,
            style: TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.bold,
              decoration: isDone ? TextDecoration.lineThrough : null,
            ),
          ),
          if (task.assignedEmployeeName.isNotEmpty) ...[
            const SizedBox(height: 4),
            Row(
              children: [
                const Icon(LucideIcons.user, size: 12, color: Color(0xFF64748B)),
                const SizedBox(width: 4),
                Text(
                  task.assignedEmployeeName,
                  style: TextStyle(fontSize: 11, color: isDark ? Colors.white60 : Colors.black54),
                ),
              ],
            ),
          ],
          const SizedBox(height: 8),
          Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              InkWell(
                onTap: () => TaskDailyUpdateDialog.show(
                  context,
                  taskId: task.id,
                  taskTitle: task.title,
                  initialStatus: task.status,
                ),
                borderRadius: BorderRadius.circular(4),
                child: const Padding(
                  padding: EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                  child: Row(
                    children: [
                      Icon(LucideIcons.messageSquareQuote, size: 12, color: Color(0xFF2563EB)),
                      SizedBox(width: 4),
                      Text('Log Update', style: TextStyle(fontSize: 11, color: Color(0xFF2563EB), fontWeight: FontWeight.bold)),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
