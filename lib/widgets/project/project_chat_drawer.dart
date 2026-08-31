import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import '../../models/project_model.dart';
import '../../providers/project_chat_provider.dart';
import '../../providers/profile_provider.dart';
import '../../providers/auth_provider.dart';
import '../../theme/app_colors.dart';
import 'project_chat_bubble.dart';
import 'project_chat_composer.dart';

Future<void> showProjectChatDrawer(
  BuildContext context,
  ProjectModel project,
) async {
  final int projectId = int.tryParse(project.id) ?? 0;
  if (projectId == 0) return;

  await showGeneralDialog(
    context: context,
    barrierDismissible: true,
    barrierLabel: 'Dismiss',
    barrierColor: Colors.black.withValues(alpha: 0.45),
    transitionDuration: const Duration(milliseconds: 280),
    pageBuilder: (context, animation, secondaryAnimation) {
      return Align(
        alignment: Alignment.centerRight,
        child: ProjectChatDrawer(
          project: project,
          projectId: projectId,
        ),
      );
    },
    transitionBuilder: (context, animation, secondaryAnimation, child) {
      final curved = CurvedAnimation(
        parent: animation,
        curve: Curves.easeOutCubic,
      );
      return SlideTransition(
        position: Tween<Offset>(
          begin: const Offset(1, 0),
          end: Offset.zero,
        ).animate(curved),
        child: child,
      );
    },
  );
}

class ProjectChatDrawer extends ConsumerStatefulWidget {
  final ProjectModel project;
  final int projectId;

  const ProjectChatDrawer({
    super.key,
    required this.project,
    required this.projectId,
  });

  @override
  ConsumerState<ProjectChatDrawer> createState() => _ProjectChatDrawerState();
}

class _ProjectChatDrawerState extends ConsumerState<ProjectChatDrawer> {
  final ScrollController _scrollCtrl = ScrollController();
  bool _isNearBottom = true;
  int _unreadIncomingWhileScrolled = 0;

  @override
  void initState() {
    super.initState();
    _scrollCtrl.addListener(_scrollListener);
  }

  @override
  void dispose() {
    _scrollCtrl.removeListener(_scrollListener);
    _scrollCtrl.dispose();
    super.dispose();
  }

  void _scrollListener() {
    if (!_scrollCtrl.hasClients) return;
    final maxScroll = _scrollCtrl.position.maxScrollExtent;
    final currentScroll = _scrollCtrl.position.pixels;

    // In reverse: true ListView, pixels == 0 is bottom
    final isBottom = currentScroll <= 60;
    if (isBottom != _isNearBottom) {
      setState(() {
        _isNearBottom = isBottom;
        if (isBottom) _unreadIncomingWhileScrolled = 0;
      });
    }

    // If reached top of reverse list (older messages), load more
    if (currentScroll >= maxScroll - 80) {
      ref.read(projectChatProvider(widget.projectId).notifier).loadMoreOlderMessages();
    }
  }

  void _scrollToBottom() {
    if (!_scrollCtrl.hasClients) return;
    _scrollCtrl.animateTo(
      0,
      duration: const Duration(milliseconds: 250),
      curve: Curves.easeOut,
    );
    setState(() {
      _unreadIncomingWhileScrolled = 0;
      _isNearBottom = true;
    });
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final chatState = ref.watch(projectChatProvider(widget.projectId));
    final chatNotifier = ref.read(projectChatProvider(widget.projectId).notifier);
    final userProfile = ref.watch(profileProvider);
    final currentUser = ref.watch(currentUserProvider).asData?.value;

    final currentUserId = currentUser?.uid != null ? int.tryParse(currentUser!.uid) : null;
    final currentEmpId = currentUser?.employeeId ?? userProfile.employeeId;

    final isArchived = widget.project.isArchived;

    return Material(
      color: Colors.transparent,
      child: Container(
        width: 440,
        height: double.infinity,
        decoration: BoxDecoration(
          color: isDark ? const Color(0xFF0F172A) : const Color(0xFFF8FAFC),
          borderRadius: const BorderRadius.horizontal(left: Radius.circular(20)),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.35),
              blurRadius: 30,
              offset: const Offset(-5, 0),
            ),
          ],
        ),
        child: Column(
          children: [
            // ─── Header ───
            _buildHeader(context, isDark, chatState),

            // ─── Body (Messages) ───
            Expanded(
              child: Stack(
                children: [
                  if (chatState.isLoading)
                    const Center(
                      child: CircularProgressIndicator(),
                    )
                  else if (chatState.errorMessage != null && chatState.messages.isEmpty)
                    _buildErrorState(chatState.errorMessage!, chatNotifier)
                  else if (chatState.messages.isEmpty)
                    _buildEmptyState(isDark)
                  else
                    _buildMessageList(
                      chatState,
                      chatNotifier,
                      currentUserId,
                      currentEmpId,
                      isDark,
                    ),

                  // ─── Floating Scroll-to-Bottom Button ───
                  if (!_isNearBottom)
                    Positioned(
                      bottom: 12,
                      right: 16,
                      child: FloatingActionButton.small(
                        backgroundColor: AppColors.primary,
                        foregroundColor: Colors.white,
                        onPressed: _scrollToBottom,
                        child: _unreadIncomingWhileScrolled > 0
                            ? Text(
                                '+$_unreadIncomingWhileScrolled',
                                style: const TextStyle(
                                  fontWeight: FontWeight.bold,
                                  fontSize: 11,
                                ),
                              )
                            : const Icon(LucideIcons.arrowDown, size: 18),
                      ),
                    ),
                ],
              ),
            ),

            // ─── Live Typing Indicator Banner ───
            if (chatState.typingUsers.isNotEmpty)
              Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 5),
                color: isDark ? const Color(0xFF1E293B) : const Color(0xFFF1F5F9),
                child: Row(
                  children: [
                    const SizedBox(
                      width: 10,
                      height: 10,
                      child: CircularProgressIndicator(strokeWidth: 1.5, color: AppColors.primary),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        '${chatState.typingUsers.join(', ')} is typing...',
                        style: TextStyle(
                          fontSize: 11.5,
                          fontStyle: FontStyle.italic,
                          color: isDark ? AppColors.textSecondaryDark : AppColors.textSecondaryLight,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                ),
              ),

            // ─── Footer Composer ───
            ProjectChatComposer(
              isDark: isDark,
              isArchived: isArchived,
              isSending: chatState.isSending,
              replyingTo: chatState.replyingTo,
              onCancelReply: () => chatNotifier.setReplyingTo(null),
              onTyping: (isTyping) => chatNotifier.sendTyping(isTyping),
              onSend: ({
                required String text,
                String? attachmentPath,
                String? attachmentName,
              }) async {
                String? attachmentUrl;
                String? attachmentSize;

                if (attachmentPath != null && attachmentName != null) {
                  final service = ref.read(projectChatServiceProvider);
                  final uploadRes = await service.uploadAttachment(
                    widget.projectId,
                    attachmentPath,
                    attachmentName,
                  );
                  if (uploadRes != null) {
                    attachmentUrl = uploadRes['url'];
                    attachmentName = uploadRes['filename'];
                    attachmentSize = uploadRes['size'];
                  }
                }

                await chatNotifier.sendMessage(
                  text: text,
                  attachmentUrl: attachmentUrl,
                  attachmentName: attachmentName,
                  attachmentSize: attachmentSize,
                  messageType: attachmentUrl != null ? 'FILE' : 'TEXT',
                );

                _scrollToBottom();
              },
            ),

          ],
        ),
      ),
    );
  }

  Widget _buildHeader(
    BuildContext context,
    bool isDark,
    ProjectChatState chatState,
  ) {
    final status = widget.project.status;
    final memberCount = widget.project.memberCount > 0
        ? widget.project.memberCount
        : widget.project.teamMembers.length;

    return Container(
      padding: const EdgeInsets.fromLTRB(18, 16, 14, 14),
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
          Container(
            padding: const EdgeInsets.all(9),
            decoration: BoxDecoration(
              color: AppColors.primary.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(12),
            ),
            child: const Icon(
              LucideIcons.messageSquare,
              color: AppColors.primary,
              size: 20,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  widget.project.projectName,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 3),
                Row(
                  children: [
                    Container(
                      width: 7,
                      height: 7,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: chatState.isConnected
                            ? AppColors.success
                            : (chatState.isPollingFallback
                                ? const Color(0xFFF59E0B)
                                : Colors.grey),
                      ),
                    ),
                    const SizedBox(width: 5),
                    Text(
                      chatState.isConnected
                          ? 'Real-time'
                          : (chatState.isPollingFallback ? 'Live Sync' : 'Connecting'),
                      style: TextStyle(
                        fontSize: 11.5,
                        color: isDark ? Colors.white54 : Colors.grey.shade600,
                      ),
                    ),
                    Text(
                      ' • $status • $memberCount members',
                      style: TextStyle(
                        fontSize: 11.5,
                        color: isDark ? Colors.white38 : Colors.grey.shade500,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          IconButton(
            icon: const Icon(LucideIcons.x, size: 20),
            tooltip: 'Close Chat',
            onPressed: () => Navigator.of(context).pop(),
          ),
        ],
      ),
    );
  }

  Widget _buildMessageList(
    ProjectChatState chatState,
    ProjectChatNotifier chatNotifier,
    int? currentUserId,
    String? currentEmpId,
    bool isDark,
  ) {
    final messages = chatState.messages;
    final reversedMessages = messages.reversed.toList();

    return ListView.builder(
      controller: _scrollCtrl,
      reverse: true, // Newest messages at bottom
      padding: const EdgeInsets.symmetric(vertical: 12),
      itemCount: reversedMessages.length + (chatState.isLoadingMore ? 1 : 0),
      itemBuilder: (context, index) {
        if (index == reversedMessages.length && chatState.isLoadingMore) {
          return const Padding(
            padding: EdgeInsets.all(12),
            child: Center(
              child: SizedBox(
                width: 16,
                height: 16,
                child: CircularProgressIndicator(strokeWidth: 2),
              ),
            ),
          );
        }

        final msg = reversedMessages[index];
        final isMe = msg.isMe(currentUserId, currentEmpId);

        return ProjectChatBubble(
          key: ValueKey(msg.id),
          message: msg,
          isMe: isMe,
          isDark: isDark,
          onReply: (m) => chatNotifier.setReplyingTo(m),
          onEdit: (m, newText) => chatNotifier.editMessage(m.id, newText),
          onDelete: (m) => chatNotifier.deleteMessage(m.id),
        );
      },
    );
  }

  Widget _buildEmptyState(bool isDark) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              padding: const EdgeInsets.all(18),
              decoration: BoxDecoration(
                color: AppColors.primary.withValues(alpha: 0.1),
                shape: BoxShape.circle,
              ),
              child: const Icon(
                LucideIcons.messageCircle,
                size: 36,
                color: AppColors.primary,
              ),
            ),
            const SizedBox(height: 14),
            const Text(
              'No messages yet',
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 6),
            Text(
              'Start the project conversation with your team members.',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 12.5,
                color: isDark ? AppColors.textSecondaryDark : AppColors.textSecondaryLight,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildErrorState(String error, ProjectChatNotifier chatNotifier) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(LucideIcons.alertTriangle, size: 36, color: AppColors.error),
            const SizedBox(height: 12),
            Text(
              error,
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 13, color: AppColors.error),
            ),
            const SizedBox(height: 14),
            ElevatedButton.icon(
              onPressed: () => chatNotifier.init(),
              icon: const Icon(LucideIcons.refreshCw, size: 15),
              label: const Text('Retry'),
            ),
          ],
        ),
      ),
    );
  }
}
