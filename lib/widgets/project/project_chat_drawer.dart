import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import '../../models/project_model.dart';
import '../../models/project_message_model.dart';
import '../../providers/project_chat_provider.dart';
import '../../providers/profile_provider.dart';
import '../../providers/auth_provider.dart';
import '../../services/project_service.dart';
import '../../theme/app_colors.dart';
import 'project_chat_bubble.dart';
import 'project_chat_composer.dart';

Future<void> showProjectChatDrawer(
  BuildContext context,
  ProjectModel project, {
  WidgetRef? ref,
}) async {
  final int projectId = project.numericId;

  // WhatsApp-like optimistic instant reset: clear badge on click
  ref?.read(projectUnreadOverrideProvider(projectId).notifier).state = 0;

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

  // Clear override and ensure fresh server state when drawer is closed
  ref?.read(projectUnreadOverrideProvider(projectId).notifier).state = null;
  ref?.invalidate(projectUnreadCountProvider(projectId));
}

// ─── List Item Classes for Grouping, Dates & Unread Divider ────
sealed class _ChatListItem {}

class _MessageItem extends _ChatListItem {
  final ProjectMessageModel message;
  final bool isMe;
  final bool showAvatarAndName;
  final bool isFirstInGroup;
  final bool isLastInGroup;

  _MessageItem({
    required this.message,
    required this.isMe,
    required this.showAvatarAndName,
    required this.isFirstInGroup,
    required this.isLastInGroup,
  });
}

class _DateSeparatorItem extends _ChatListItem {
  final DateTime date;
  _DateSeparatorItem(this.date);
}

class _UnreadDividerItem extends _ChatListItem {
  _UnreadDividerItem();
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
  final TextEditingController _searchCtrl = TextEditingController();
  bool _isNearBottom = true;
  int _unreadIncomingWhileScrolled = 0;
  bool _isSearchOpen = false;
  bool _isPinnedPanelOpen = false;
  List<ProjectMemberModel> _projectMembers = [];

  @override
  void initState() {
    super.initState();
    _scrollCtrl.addListener(_scrollListener);
    _loadProjectMembers();
  }

  Future<void> _loadProjectMembers() async {
    if (widget.project.members.isNotEmpty) {
      setState(() => _projectMembers = widget.project.members);
      return;
    }
    try {
      final service = ProjectService();
      final list = await service.fetchProjectMembers(widget.project.id);
      if (mounted) {
        setState(() => _projectMembers = list);
      }
    } catch (_) {}
  }

  @override
  void dispose() {
    _scrollCtrl.removeListener(_scrollListener);
    _scrollCtrl.dispose();
    _searchCtrl.dispose();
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

  String _formatTypingUsers(Set<String> users) {
    final list = users.toList();
    if (list.isEmpty) return '';
    if (list.length == 1) return '${list[0]} is typing...';
    if (list.length == 2) return '${list[0]} and ${list[1]} are typing...';
    return '${list[0]}, ${list[1]} and ${list.length - 2} others are typing...';
  }

  String _formatDateSeparator(DateTime dt) {
    // ALWAYS convert to local time before comparing calendar dates
    final local = dt.toLocal();
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final yesterday = today.subtract(const Duration(days: 1));
    final msgDate = DateTime(local.year, local.month, local.day);

    if (msgDate == today) return 'Today';
    if (msgDate == yesterday) return 'Yesterday';

    const months = [
      'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
      'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
    ];
    return '${local.day} ${months[local.month - 1]} ${local.year}';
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
        width: 480,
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
            _buildHeader(context, isDark, chatState, chatNotifier),

            // ─── Search Bar (when toggled) ───
            if (_isSearchOpen) _buildSearchBar(isDark, chatNotifier),

            // ─── Pinned Messages Panel (when toggled) ───
            if (_isPinnedPanelOpen) _buildPinnedPanel(chatState, chatNotifier, isDark),

            // ─── Body (Messages / Search Results) ───
            Expanded(
              child: Stack(
                children: [
                  if (_isSearchOpen && _searchCtrl.text.trim().isNotEmpty)
                    _buildSearchResults(chatState, chatNotifier, currentUserId, currentEmpId, isDark)
                  else if (chatState.isLoading)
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
                  if (!_isNearBottom && !_isSearchOpen)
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
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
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
                        _formatTypingUsers(chatState.typingUsers),
                        style: TextStyle(
                          fontSize: 12.5,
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

            // ─── Footer Composer OR Access Revoked Banner ───
            if (chatState.accessRevoked)
              Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                decoration: BoxDecoration(
                  color: isDark ? const Color(0xFF1E1B2E) : const Color(0xFFFEF2F2),
                  border: Border(
                    top: BorderSide(
                      color: isDark ? const Color(0xFF451A20) : const Color(0xFFFECACA),
                    ),
                  ),
                ),
                child: const Row(
                  children: [
                    Icon(LucideIcons.shieldAlert, size: 18, color: AppColors.error),
                    SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        'Your access to this project chat has been revoked.',
                        style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                          color: AppColors.error,
                        ),
                      ),
                    ),
                  ],
                ),
              )
            else
              ProjectChatComposer(
                isDark: isDark,
                isArchived: isArchived,
                isSending: chatState.isSending,
                replyingTo: chatState.replyingTo,
                projectMembers: _projectMembers,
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
    ProjectChatNotifier chatNotifier,
  ) {
    final status = widget.project.status;
    final memberCount = widget.project.memberCount > 0
        ? widget.project.memberCount
        : widget.project.teamMembers.length;
    // Grammar: 1 member vs N members
    final memberLabel = memberCount == 1 ? '1 member' : '$memberCount members';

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
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: AppColors.primary.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(10),
            ),
            child: const Icon(
              LucideIcons.messageSquare,
              color: AppColors.primary,
              size: 18,
            ),
          ),
          const SizedBox(width: 10),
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
                const SizedBox(height: 2),
                Row(
                  children: [
                    Container(
                      width: 6.5,
                      height: 6.5,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: chatState.accessRevoked
                            ? AppColors.error
                            : (chatState.isConnected
                                ? AppColors.success
                                : (chatState.isPollingFallback
                                    ? const Color(0xFFF59E0B)
                                    : Colors.grey)),
                      ),
                    ),
                    const SizedBox(width: 5),
                    Text(
                      chatState.accessRevoked
                          ? 'Access Revoked'
                          : (chatState.isConnected
                              ? 'Real-time'
                              : (chatState.isPollingFallback ? 'Live Sync' : 'Connecting')),
                      style: TextStyle(
                        fontSize: 12,
                        color: isDark ? Colors.white54 : Colors.grey.shade600,
                      ),
                    ),
                    Text(
                      ' • $status • $memberLabel',
                      style: TextStyle(
                        fontSize: 12,
                        color: isDark ? Colors.white38 : Colors.grey.shade500,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          // Search button
          IconButton(
            icon: Icon(
              LucideIcons.search,
              size: 18,
              color: _isSearchOpen ? AppColors.primary : (isDark ? Colors.white70 : Colors.black87),
            ),
            tooltip: 'Search messages',
            padding: const EdgeInsets.all(6),
            constraints: const BoxConstraints(),
            onPressed: () {
              setState(() {
                _isSearchOpen = !_isSearchOpen;
                if (!_isSearchOpen) {
                  _searchCtrl.clear();
                  chatNotifier.clearSearch();
                }
              });
            },
          ),
          const SizedBox(width: 4),
          // Pinned messages button
          Stack(
            clipBehavior: Clip.none,
            children: [
              IconButton(
                icon: Icon(
                  LucideIcons.pin,
                  size: 18,
                  color: _isPinnedPanelOpen ? Colors.amber : (isDark ? Colors.white70 : Colors.black87),
                ),
                tooltip: 'Pinned messages',
                padding: const EdgeInsets.all(6),
                constraints: const BoxConstraints(),
                onPressed: () {
                  setState(() {
                    _isPinnedPanelOpen = !_isPinnedPanelOpen;
                  });
                },
              ),
              if (chatState.pinnedMessages.isNotEmpty)
                Positioned(
                  top: 4,
                  right: 4,
                  child: Container(
                    width: 7,
                    height: 7,
                    decoration: const BoxDecoration(
                      color: Colors.amber,
                      shape: BoxShape.circle,
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(width: 4),
          // Close button
          IconButton(
            icon: const Icon(LucideIcons.x, size: 19),
            tooltip: 'Close Chat',
            padding: const EdgeInsets.all(6),
            constraints: const BoxConstraints(),
            onPressed: () => Navigator.of(context).pop(),
          ),
        ],
      ),
    );
  }

  Widget _buildSearchBar(bool isDark, ProjectChatNotifier chatNotifier) {
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 9, 16, 9),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF1E293B) : Colors.white,
        border: Border(
          bottom: BorderSide(
            color: isDark ? const Color(0xFF334155) : const Color(0xFFE5E7EB),
            width: 0.8,
          ),
        ),
      ),
      child: Row(
        children: [
          const Icon(LucideIcons.search, size: 15, color: Color(0xFFB0B7C3)),
          const SizedBox(width: 8),
          Expanded(
            // ── Local Theme: zero out hover and fill ──
            child: Theme(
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
              child: TextField(
                controller: _searchCtrl,
                autofocus: true,
                style: TextStyle(
                  fontSize: 13.5,
                  color: isDark ? Colors.white : const Color(0xFF111827),
                ),
                decoration: InputDecoration(
                  isDense: true,
                  hintText: 'Search in this project...',
                  hintStyle: TextStyle(
                    fontSize: 13.5,
                    color: isDark ? Colors.white38 : const Color(0xFFB0B7C3),
                  ),
                  contentPadding: EdgeInsets.zero,
                  border: InputBorder.none,
                  enabledBorder: InputBorder.none,
                  focusedBorder: InputBorder.none,
                  disabledBorder: InputBorder.none,
                  errorBorder: InputBorder.none,
                  focusedErrorBorder: InputBorder.none,
                  fillColor: Colors.transparent,
                  filled: true,
                ),
                onChanged: (val) => chatNotifier.searchMessages(val),
              ),
            ),
          ),
          if (_searchCtrl.text.isNotEmpty)
            InkWell(
              onTap: () {
                _searchCtrl.clear();
                chatNotifier.clearSearch();
              },
              hoverColor: Colors.transparent,
              splashColor: Colors.transparent,
              highlightColor: Colors.transparent,
              borderRadius: BorderRadius.circular(10),
              child: Padding(
                padding: const EdgeInsets.all(4),
                child: const Icon(LucideIcons.x,
                    size: 14, color: Color(0xFFB0B7C3)),
              ),
            ),
        ],
      ),
    );
  }


  Widget _buildPinnedPanel(
    ProjectChatState chatState,
    ProjectChatNotifier chatNotifier,
    bool isDark,
  ) {
    final pinned = chatState.pinnedMessages;

    return Container(
      constraints: const BoxConstraints(maxHeight: 180),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF1E293B) : Colors.white,
        border: Border(
          bottom: BorderSide(
            color: isDark ? const Color(0xFF334155) : const Color(0xFFE2E8F0),
          ),
        ),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
            child: Row(
              children: [
                const Icon(LucideIcons.pin, size: 14, color: Colors.amber),
                const SizedBox(width: 6),
                Text(
                  'Pinned Messages (${pinned.length})',
                  style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold),
                ),
                const Spacer(),
                InkWell(
                  onTap: () => setState(() => _isPinnedPanelOpen = false),
                  child: const Icon(LucideIcons.x, size: 14, color: Colors.grey),
                ),
              ],
            ),
          ),
          const Divider(height: 1, thickness: 0.5),
          if (pinned.isEmpty)
            Padding(
              padding: const EdgeInsets.all(14),
              child: Text(
                'No pinned messages yet. Use the message menu to pin important messages.',
                style: TextStyle(
                  fontSize: 11.5,
                  color: isDark ? Colors.white38 : Colors.grey.shade500,
                ),
              ),
            )
          else
            Flexible(
              child: ListView.separated(
                shrinkWrap: true,
                padding: const EdgeInsets.symmetric(vertical: 4),
                itemCount: pinned.length,
                separatorBuilder: (_, __) => Divider(
                  height: 1,
                  thickness: 0.5,
                  color: isDark ? const Color(0xFF334155) : const Color(0xFFF1F5F9),
                ),
                itemBuilder: (context, index) {
                  final msg = pinned[index];
                  return InkWell(
                    onTap: () {
                      setState(() => _isPinnedPanelOpen = false);
                      // Scroll to bottom where new messages are, or animate to top
                      _scrollToBottom();
                    },
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                      child: Row(
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    Text(
                                      msg.senderName,
                                      style: TextStyle(
                                        fontSize: 11,
                                        fontWeight: FontWeight.bold,
                                        color: isDark ? Colors.white70 : Colors.black87,
                                      ),
                                    ),
                                    const SizedBox(width: 6),
                                    Text(
                                      msg.formattedTime,
                                      style: TextStyle(
                                        fontSize: 10,
                                        color: isDark ? Colors.white38 : Colors.grey.shade500,
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  msg.message,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 11.5,
                                    color: isDark ? Colors.white60 : Colors.black54,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          IconButton(
                            icon: const Icon(LucideIcons.pinOff, size: 14, color: Colors.grey),
                            tooltip: 'Unpin',
                            padding: EdgeInsets.zero,
                            constraints: const BoxConstraints(),
                            onPressed: () => chatNotifier.togglePin(msg.id, false),
                          ),
                        ],
                      ),
                    ),
                  );
                },
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildSearchResults(
    ProjectChatState chatState,
    ProjectChatNotifier chatNotifier,
    int? currentUserId,
    String? currentEmpId,
    bool isDark,
  ) {
    final results = chatState.searchResults;
    if (chatState.isSearching) {
      return const Center(child: CircularProgressIndicator());
    }

    if (results.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(LucideIcons.searchX, size: 32, color: Colors.grey),
              const SizedBox(height: 10),
              Text(
                'No messages found matching "${_searchCtrl.text}"',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 12.5,
                  color: isDark ? Colors.white60 : Colors.grey.shade600,
                ),
              ),
            ],
          ),
        ),
      );
    }

    return ListView.separated(
      padding: const EdgeInsets.symmetric(vertical: 8),
      itemCount: results.length,
      separatorBuilder: (_, __) => Divider(
        height: 1,
        color: isDark ? const Color(0xFF1E293B) : const Color(0xFFF1F5F9),
      ),
      itemBuilder: (context, index) {
        final msg = results[index];
        return InkWell(
          onTap: () {
            setState(() {
              _isSearchOpen = false;
              _searchCtrl.clear();
              chatNotifier.clearSearch();
            });
            _scrollToBottom();
          },
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      msg.senderName,
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.bold,
                        color: isDark ? Colors.white : Colors.black87,
                      ),
                    ),
                    Text(
                      msg.formattedTime,
                      style: TextStyle(
                        fontSize: 10.5,
                        color: isDark ? Colors.white38 : Colors.grey.shade500,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 3),
                Text(
                  msg.message,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 12.5,
                    color: isDark ? Colors.white70 : Colors.black87,
                  ),
                ),
              ],
            ),
          ),
        );
      },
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

    // Build structured list with date separators, unread divider, and message grouping
    final List<_ChatListItem> structuredItems = [];
    DateTime? lastDate;
    bool unreadDividerAdded = false;

    for (int i = 0; i < messages.length; i++) {
      final msg = messages[i];
      final isMe = msg.isMe(currentUserId, currentEmpId);

      // Date separator — compare LOCAL calendar dates
      final localCreatedAt = msg.createdAt.toLocal();
      final msgDate = DateTime(
          localCreatedAt.year, localCreatedAt.month, localCreatedAt.day);
      if (lastDate == null || msgDate != lastDate) {
        structuredItems.add(_DateSeparatorItem(msg.createdAt));
        lastDate = msgDate;
      }

      // Unread messages divider (only before incoming unread messages)
      if (!isMe && !msg.isRead && !unreadDividerAdded) {
        structuredItems.add(_UnreadDividerItem());
        unreadDividerAdded = true;
      }

      // Message Grouping: check previous and next messages
      bool isFirstInGroup = true;
      bool isLastInGroup = true;
      bool showAvatarAndName = true;

      if (i > 0) {
        final prev = messages[i - 1];
        final prevIsMe = prev.isMe(currentUserId, currentEmpId);
        final sameSender = prevIsMe == isMe && prev.senderName == msg.senderName;
        final closeInTime = msg.createdAt.difference(prev.createdAt).inMinutes < 5;

        if (sameSender && closeInTime && !prev.isSystem && !msg.isSystem) {
          isFirstInGroup = false;
          showAvatarAndName = false;
        }
      }

      if (i < messages.length - 1) {
        final next = messages[i + 1];
        final nextIsMe = next.isMe(currentUserId, currentEmpId);
        final sameSender = nextIsMe == isMe && next.senderName == msg.senderName;
        final closeInTime = next.createdAt.difference(msg.createdAt).inMinutes < 5;

        if (sameSender && closeInTime && !next.isSystem && !msg.isSystem) {
          isLastInGroup = false;
        }
      }

      structuredItems.add(_MessageItem(
        message: msg,
        isMe: isMe,
        showAvatarAndName: showAvatarAndName,
        isFirstInGroup: isFirstInGroup,
        isLastInGroup: isLastInGroup,
      ));
    }

    // Reverse for reverse: true ListView
    final reversedItems = structuredItems.reversed.toList();

    return ListView.builder(
      controller: _scrollCtrl,
      reverse: true, // Newest messages at bottom
      padding: const EdgeInsets.symmetric(vertical: 8),
      itemCount: reversedItems.length + (chatState.isLoadingMore ? 1 : 0),
      itemBuilder: (context, index) {
        if (index == reversedItems.length && chatState.isLoadingMore) {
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

        final item = reversedItems[index];

        if (item is _DateSeparatorItem) {
          return _buildDateSeparatorWidget(item.date, isDark);
        }

        if (item is _UnreadDividerItem) {
          return _buildUnreadDividerWidget(isDark);
        }

        if (item is _MessageItem) {
          return ProjectChatBubble(
            key: ValueKey(item.message.id),
            message: item.message,
            isMe: item.isMe,
            isDark: isDark,
            showAvatarAndName: item.showAvatarAndName,
            isFirstInGroup: item.isFirstInGroup,
            isLastInGroup: item.isLastInGroup,
            onReply: (m) => chatNotifier.setReplyingTo(m),
            onEdit: (m, newText) => chatNotifier.editMessage(m.id, newText),
            onDelete: (m) => chatNotifier.deleteMessage(m.id),
            onReaction: (m, emoji) => chatNotifier.toggleReaction(m.id, emoji),
            onTogglePin: (m, isPinned) => chatNotifier.togglePin(m.id, isPinned),
          );
        }

        return const SizedBox.shrink();
      },
    );
  }

  Widget _buildDateSeparatorWidget(DateTime date, bool isDark) {
    final label = _formatDateSeparator(date);
    final lineColor = isDark ? const Color(0xFF334155) : const Color(0xFFE5E7EB);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 16),
      child: Row(
        children: [
          Expanded(child: Divider(color: lineColor, thickness: 0.7)),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10),
            child: Text(
              label,
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w500,
                color: isDark ? Colors.white38 : const Color(0xFFB0B7C3),
              ),
            ),
          ),
          Expanded(child: Divider(color: lineColor, thickness: 0.7)),
        ],
      ),
    );
  }

  Widget _buildUnreadDividerWidget(bool isDark) {
    final lineColor = isDark
        ? const Color(0xFF334155)
        : const Color(0xFFE5E7EB);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 16),
      child: Row(
        children: [
          Expanded(child: Divider(color: lineColor, thickness: 0.7)),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10),
            child: Text(
              'New messages',
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w500,
                color: isDark ? Colors.white38 : const Color(0xFFB0B7C3),
              ),
            ),
          ),
          Expanded(child: Divider(color: lineColor, thickness: 0.7)),
        ],
      ),
    );
  }

  Widget _buildEmptyState(bool isDark) {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            LucideIcons.messageSquare,
            size: 36,
            color: isDark ? Colors.white24 : const Color(0xFFD1D5DB),
          ),
          const SizedBox(height: 12),
          Text(
            'No messages yet',
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w600,
              color: isDark ? Colors.white54 : const Color(0xFF6B7280),
            ),
          ),
          const SizedBox(height: 4),
          Text(
            'Start the conversation with your team.',
            style: TextStyle(
              fontSize: 12,
              color: isDark ? Colors.white38 : const Color(0xFF9CA3AF),
            ),
          ),
        ],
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
            const Icon(LucideIcons.alertTriangle, size: 32, color: AppColors.error),
            const SizedBox(height: 10),
            Text(
              error,
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 12.5, color: AppColors.error),
            ),
            const SizedBox(height: 12),
            ElevatedButton.icon(
              onPressed: () => chatNotifier.init(),
              icon: const Icon(LucideIcons.refreshCw, size: 14),
              label: const Text('Retry'),
            ),
          ],
        ),
      ),
    );
  }
}

