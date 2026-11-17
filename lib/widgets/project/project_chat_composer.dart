import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:file_picker/file_picker.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import '../../models/project_message_model.dart';
import '../../models/project_model.dart';
import '../../theme/app_colors.dart';

class ProjectChatComposer extends StatefulWidget {
  final bool isDark;
  final bool isArchived;
  final bool isSending;
  final ProjectMessageModel? replyingTo;
  final List<ProjectMemberModel> projectMembers;
  final VoidCallback onCancelReply;
  final VoidCallback? onCreateTask;
  final Function({
    required String text,
    String? attachmentPath,
    String? attachmentName,
  }) onSend;
  final Function(bool isTyping)? onTyping;

  const ProjectChatComposer({
    super.key,
    required this.isDark,
    this.isArchived = false,
    this.isSending = false,
    this.replyingTo,
    this.projectMembers = const [],
    required this.onCancelReply,
    this.onCreateTask,
    required this.onSend,
    this.onTyping,
  });

  @override
  State<ProjectChatComposer> createState() => _ProjectChatComposerState();
}

class _ProjectChatComposerState extends State<ProjectChatComposer> {
  final TextEditingController _textCtrl = TextEditingController();
  final FocusNode _focusNode = FocusNode();
  String? _selectedFilePath;
  String? _selectedFileName;
  bool _wasTyping = false;

  // Mention state
  bool _showMentionList = false;
  int _mentionStartIdx = -1;
  List<ProjectMemberModel> _filteredMembers = [];

  @override
  void initState() {
    super.initState();
    _focusNode.addListener(_onFocusChanged);
    _textCtrl.addListener(_onTextChanged);
  }

  void _onFocusChanged() {
    setState(() {});
  }

  void _onTextChanged() {
    final hasText = _textCtrl.text.trim().isNotEmpty;
    if (hasText != _wasTyping) {
      _wasTyping = hasText;
      widget.onTyping?.call(hasText);
    }
    _checkMentionTrigger();
  }

  void _checkMentionTrigger() {
    final text = _textCtrl.text;
    final selection = _textCtrl.selection;
    if (selection.baseOffset <= 0 || widget.projectMembers.isEmpty) {
      if (_showMentionList) setState(() => _showMentionList = false);
      return;
    }

    final textUpToCursor = text.substring(0, selection.baseOffset);
    final lastAt = textUpToCursor.lastIndexOf('@');
    if (lastAt >= 0) {
      final query = textUpToCursor.substring(lastAt + 1);
      // Valid mention query if no newline and max 25 chars
      if (!query.contains('\n') && !query.contains(' ') && query.length < 25) {
        final q = query.toLowerCase().trim();
        final matches = widget.projectMembers.where((m) {
          if (q.isEmpty) return true; // Show all when just '@'
          final name = m.employeeName.toLowerCase();
          final id = m.employeeId.toLowerCase();
          return name.contains(q) || id.contains(q);
        }).toList();

        setState(() {
          _showMentionList = matches.isNotEmpty;
          _mentionStartIdx = lastAt;
          _filteredMembers = matches;
        });
        return;
      }
    }

    if (_showMentionList) {
      setState(() => _showMentionList = false);
    }
  }

  void _triggerMentionFromButton() {
    final text = _textCtrl.text;
    final selection = _textCtrl.selection;
    final offset = selection.baseOffset >= 0 ? selection.baseOffset : text.length;
    final newText = '${text.substring(0, offset)}@${text.substring(offset)}';
    _textCtrl.value = TextEditingValue(
      text: newText,
      selection: TextSelection.collapsed(offset: offset + 1),
    );
    _focusNode.requestFocus();
    _checkMentionTrigger();
  }

  void _selectMember(ProjectMemberModel member) {
    final text = _textCtrl.text;
    final prefix = text.substring(0, _mentionStartIdx);
    final suffix = _textCtrl.selection.baseOffset <= text.length
        ? text.substring(_textCtrl.selection.baseOffset)
        : '';
    final newText = '$prefix@${member.employeeName} $suffix';
    _textCtrl.value = TextEditingValue(
      text: newText,
      selection: TextSelection.collapsed(
        offset: _mentionStartIdx + member.employeeName.length + 2,
      ),
    );
    setState(() {
      _showMentionList = false;
    });
    _focusNode.requestFocus();
  }

  @override
  void dispose() {
    _textCtrl.removeListener(_onTextChanged);
    _focusNode.removeListener(_onFocusChanged);
    _textCtrl.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  void _handleSend() {
    final text = _textCtrl.text.trim();
    if (text.isEmpty && _selectedFilePath == null) return;

    widget.onTyping?.call(false);
    _wasTyping = false;

    widget.onSend(
      text: text,
      attachmentPath: _selectedFilePath,
      attachmentName: _selectedFileName,
    );

    _textCtrl.clear();
    setState(() {
      _selectedFilePath = null;
      _selectedFileName = null;
      _showMentionList = false;
    });
    _focusNode.requestFocus();
  }

  Future<void> _pickAttachment() async {
    try {
      final result = await FilePicker.pickFiles(
        type: FileType.custom,
        allowedExtensions: [
          'jpg',
          'jpeg',
          'png',
          'gif',
          'webp',
          'pdf',
          'doc',
          'docx',
          'txt',
          'zip',
        ],
      );

      if (result.isNotEmpty) {
        final file = result.first;
        if (file.path != null) {
          setState(() {
            _selectedFilePath = file.path;
            _selectedFileName = file.name;
          });
        }
      }
    } catch (e) {
      debugPrint('FilePicker error: $e');
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = widget.isDark;

    if (widget.isArchived) {
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        decoration: BoxDecoration(
          color: isDark ? const Color(0xFF0F172A) : const Color(0xFFF1F5F9),
          border: Border(
            top: BorderSide(
              color: isDark ? const Color(0xFF334155) : const Color(0xFFE2E8F0),
            ),
          ),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(LucideIcons.archive, size: 15, color: Colors.grey),
            const SizedBox(width: 8),
            Text(
              'This project is archived. Chat is read-only.',
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
                color: isDark ? Colors.white54 : Colors.grey.shade600,
              ),
            ),
          ],
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.fromLTRB(10, 8, 10, 10),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF1E293B) : Colors.white,
        border: Border(
          top: BorderSide(
            color: isDark ? const Color(0xFF334155) : const Color(0xFFE2E8F0),
          ),
        ),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          // ── Mention Suggestions Popup ──
          if (_showMentionList && _filteredMembers.isNotEmpty)
            Container(
              margin: const EdgeInsets.only(bottom: 6),
              constraints: const BoxConstraints(maxHeight: 140),
              decoration: BoxDecoration(
                color: isDark ? const Color(0xFF0F172A) : Colors.white,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(
                  color: isDark ? const Color(0xFF334155) : const Color(0xFFCBD5E1),
                ),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: isDark ? 0.3 : 0.08),
                    blurRadius: 8,
                    offset: const Offset(0, -2),
                  ),
                ],
              ),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(10),
                child: ListView.separated(
                  shrinkWrap: true,
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  itemCount: _filteredMembers.length,
                  separatorBuilder: (_, __) => Divider(
                    height: 1,
                    thickness: 0.5,
                    color: isDark ? const Color(0xFF1E293B) : const Color(0xFFF1F5F9),
                  ),
                  itemBuilder: (context, index) {
                    final member = _filteredMembers[index];
                    final initial = member.employeeName.isNotEmpty
                        ? member.employeeName[0].toUpperCase()
                        : '?';
                    return InkWell(
                      onTap: () => _selectMember(member),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                        child: Row(
                          children: [
                            CircleAvatar(
                              radius: 12,
                              backgroundColor: AppColors.primary.withValues(alpha: 0.15),
                              child: Text(
                                initial,
                                style: const TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.bold,
                                  color: AppColors.primary,
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                member.employeeName,
                                style: TextStyle(
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w600,
                                  color: isDark ? Colors.white : Colors.black87,
                                ),
                              ),
                            ),
                            Text(
                              member.role,
                              style: TextStyle(
                                fontSize: 11,
                                color: isDark ? Colors.white38 : Colors.grey.shade500,
                              ),
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
              ),
            ),

          // ── Reply Banner ──
          if (widget.replyingTo != null)
            Container(
              margin: const EdgeInsets.only(bottom: 6),
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
              decoration: BoxDecoration(
                color: AppColors.primary.withValues(alpha: 0.08),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(
                  color: AppColors.primary.withValues(alpha: 0.2),
                ),
              ),
              child: Row(
                children: [
                  const Icon(LucideIcons.reply, size: 14, color: AppColors.primary),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Replying to ${widget.replyingTo!.senderName}',
                          style: const TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.bold,
                            color: AppColors.primary,
                          ),
                        ),
                        Text(
                          widget.replyingTo!.message,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 11,
                            color: isDark ? Colors.white70 : Colors.black54,
                          ),
                        ),
                      ],
                    ),
                  ),
                  InkWell(
                    onTap: widget.onCancelReply,
                    borderRadius: BorderRadius.circular(12),
                    child: Padding(
                      padding: const EdgeInsets.all(3),
                      child: Icon(
                        LucideIcons.x,
                        size: 14,
                        color: isDark ? Colors.white60 : Colors.black45,
                      ),
                    ),
                  ),
                ],
              ),
            ),

          // ── Attachment Preview Banner ──
          if (_selectedFileName != null)
            Container(
              margin: const EdgeInsets.only(bottom: 6),
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
              decoration: BoxDecoration(
                color: isDark ? const Color(0xFF0F172A) : const Color(0xFFF8FAFC),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(
                  color: isDark ? const Color(0xFF334155) : const Color(0xFFE2E8F0),
                ),
              ),
              child: Row(
                children: [
                  const Icon(LucideIcons.paperclip, size: 14, color: AppColors.primary),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      _selectedFileName!,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600),
                    ),
                  ),
                  InkWell(
                    onTap: () {
                      setState(() {
                        _selectedFilePath = null;
                        _selectedFileName = null;
                      });
                    },
                    borderRadius: BorderRadius.circular(12),
                    child: Padding(
                      padding: const EdgeInsets.all(3),
                      child: const Icon(LucideIcons.x, size: 14, color: Colors.grey),
                    ),
                  ),
                ],
              ),
            ),

          // ── Input Bar ─ wrapped in local Theme to kill hover grey ──
          Theme(
            data: Theme.of(context).copyWith(
              hoverColor: Colors.transparent,
              splashColor: Colors.transparent,
              highlightColor: Colors.transparent,
              inputDecorationTheme: const InputDecorationTheme(
                fillColor: Colors.transparent,
                filled: true,
                border: InputBorder.none,
              ),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                // ── Unified pill: attachment + text field ──
                Expanded(
                  child: Container(
                    constraints: const BoxConstraints(maxHeight: 120),
                    decoration: BoxDecoration(
                      color: isDark ? const Color(0xFF1E293B) : Colors.white,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(
                        color: isDark
                            ? const Color(0xFF334155)
                            : const Color(0xFFE5E7EB),
                        width: 1,
                      ),
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        // Slack Quick Actions '+' button
                        SizedBox(
                          width: 34,
                          height: 44,
                          child: PopupMenuButton<String>(
                            icon: Icon(
                              LucideIcons.plusCircle,
                              size: 18,
                              color: isDark ? const Color(0xFF38BDF8) : const Color(0xFF2563EB),
                            ),
                            tooltip: 'Slack Actions & Jira Tasks',
                            padding: EdgeInsets.zero,
                            color: isDark ? const Color(0xFF1E293B) : Colors.white,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                              side: BorderSide(
                                color: isDark ? const Color(0xFF334155) : const Color(0xFFE2E8F0),
                              ),
                            ),
                            onSelected: (val) {
                              if (val == 'task') {
                                widget.onCreateTask?.call();
                              } else if (val == 'mention') {
                                _triggerMentionFromButton();
                              } else if (val == 'file') {
                                _pickAttachment();
                              }
                            },
                            itemBuilder: (ctx) => [
                              const PopupMenuItem(
                                value: 'task',
                                child: Row(
                                  children: [
                                    Icon(LucideIcons.checkSquare, size: 16, color: Color(0xFF38BDF8)),
                                    SizedBox(width: 10),
                                    Text('Create Jira Task', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
                                  ],
                                ),
                              ),
                              const PopupMenuItem(
                                value: 'mention',
                                child: Row(
                                  children: [
                                    Icon(LucideIcons.atSign, size: 16, color: Color(0xFF10B981)),
                                    SizedBox(width: 10),
                                    Text('Mention Team Member', style: TextStyle(fontSize: 13)),
                                  ],
                                ),
                              ),
                              const PopupMenuItem(
                                value: 'file',
                                child: Row(
                                  children: [
                                    Icon(LucideIcons.paperclip, size: 16, color: Color(0xFFF59E0B)),
                                    SizedBox(width: 10),
                                    Text('Attach File or Image', style: TextStyle(fontSize: 13)),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),

                        // Attachment icon – no hover overlay
                        SizedBox(
                          width: 34,
                          height: 44,
                          child: IconButton(
                            icon: Icon(
                              LucideIcons.paperclip,
                              size: 18,
                              color: isDark
                                  ? Colors.white38
                                  : const Color(0xFFB0B7C3),
                            ),
                            tooltip: 'Attach File or Image',
                            padding: EdgeInsets.zero,
                            style: IconButton.styleFrom(
                              backgroundColor: Colors.transparent,
                              hoverColor: Colors.transparent,
                              splashFactory: NoSplash.splashFactory,
                              highlightColor: Colors.transparent,
                            ),
                            onPressed: _pickAttachment,
                          ),
                        ),

                        // Mention @ button
                        SizedBox(
                          width: 34,
                          height: 44,
                          child: IconButton(
                            icon: Icon(
                              LucideIcons.atSign,
                              size: 17,
                              color: isDark
                                  ? Colors.white54
                                  : const Color(0xFF64748B),
                            ),
                            tooltip: 'Mention member (@)',
                            padding: EdgeInsets.zero,
                            style: IconButton.styleFrom(
                              backgroundColor: Colors.transparent,
                              hoverColor: Colors.transparent,
                              splashFactory: NoSplash.splashFactory,
                              highlightColor: Colors.transparent,
                            ),
                            onPressed: _triggerMentionFromButton,
                          ),
                        ),

                        // Thin vertical divider
                        Container(
                          width: 1,
                          height: 20,
                          color: isDark
                              ? const Color(0xFF334155)
                              : const Color(0xFFE5E7EB),
                        ),

                        // Text field – transparent fill, no hover grey
                        Expanded(
                          child: Focus(
                            onKeyEvent: (node, event) {
                              if (event is KeyDownEvent &&
                                  event.logicalKey ==
                                      LogicalKeyboardKey.enter &&
                                  !HardwareKeyboard.instance.isShiftPressed) {
                                if (_showMentionList &&
                                    _filteredMembers.isNotEmpty) {
                                  _selectMember(_filteredMembers.first);
                                  return KeyEventResult.handled;
                                }
                                _handleSend();
                                return KeyEventResult.handled;
                              }
                              return KeyEventResult.ignored;
                            },
                            child: TextField(
                              controller: _textCtrl,
                              focusNode: _focusNode,
                              maxLines: null,
                              textInputAction: TextInputAction.send,
                              onSubmitted: (_) => _handleSend(),
                              style: TextStyle(
                                fontSize: 14,
                                color: isDark
                                    ? Colors.white
                                    : const Color(0xFF111827),
                              ),
                              decoration: InputDecoration(
                                isDense: true,
                                hintText: 'Type a message...',
                                hintStyle: TextStyle(
                                  fontSize: 14,
                                  color: isDark
                                      ? Colors.white30
                                      : const Color(0xFFB0B7C3),
                                ),
                                contentPadding:
                                    const EdgeInsets.symmetric(
                                  horizontal: 12,
                                  vertical: 12,
                                ),
                                border: InputBorder.none,
                                focusedBorder: InputBorder.none,
                                enabledBorder: InputBorder.none,
                                disabledBorder: InputBorder.none,
                                errorBorder: InputBorder.none,
                                focusedErrorBorder: InputBorder.none,
                                fillColor: Colors.transparent,
                                filled: true,
                              ),
                              onChanged: (_) => setState(() {}),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),

                const SizedBox(width: 8),

                // Send button – no hover overlay
                ValueListenableBuilder<TextEditingValue>(
                  valueListenable: _textCtrl,
                  builder: (context, value, _) {
                    final canSend = value.text.trim().isNotEmpty ||
                        _selectedFilePath != null;
                    return AnimatedContainer(
                      duration: const Duration(milliseconds: 150),
                      width: 40,
                      height: 40,
                      decoration: BoxDecoration(
                        color: canSend
                            ? const Color(0xFF4F46E5)
                            : (isDark
                                ? const Color(0xFF334155)
                                : const Color(0xFFF1F5F9)),
                        shape: BoxShape.circle,
                      ),
                      child: IconButton(
                        padding: EdgeInsets.zero,
                        style: IconButton.styleFrom(
                          hoverColor: Colors.transparent,
                          splashFactory: NoSplash.splashFactory,
                          highlightColor: Colors.transparent,
                        ),
                        icon: widget.isSending
                            ? const SizedBox(
                                width: 16,
                                height: 16,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: Colors.white,
                                ),
                              )
                            : Icon(
                                LucideIcons.send,
                                size: 17,
                                color: canSend
                                    ? Colors.white
                                    : (isDark
                                        ? Colors.white38
                                        : const Color(0xFFB0B7C3)),
                              ),
                        onPressed:
                            canSend && !widget.isSending ? _handleSend : null,
                      ),
                    );
                  },
                ),
              ],
            ),
          ),


        ],
      ),
    );
  }
}
