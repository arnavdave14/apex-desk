import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import '../../models/project_model.dart';
import '../../models/project_message_model.dart';
import '../../models/task_model.dart';
import '../../providers/employees_provider.dart';
import '../../providers/project_chat_provider.dart';
import '../../providers/project_task_provider.dart';
import '../../providers/projects_provider.dart';
import '../../providers/profile_provider.dart';
import '../../providers/auth_provider.dart';
import '../../services/project_service.dart';
import '../../services/task_service.dart';
import '../../widgets/premium/toast_service.dart';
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
    List<ProjectMemberModel> members = [];
    if (widget.project.members.isNotEmpty) {
      members = List.from(widget.project.members);
    } else {
      try {
        final service = ProjectService();
        members = await service.fetchProjectMembers(widget.project.id);
      } catch (_) {}
    }

    if (members.isEmpty) {
      // Fallback to employees list so @ mention suggestions work even if no members added yet
      final employees = ref.read(employeesProvider);
      if (employees.isNotEmpty) {
        members = employees.map((e) => ProjectMemberModel(
          id: int.tryParse(e.id) ?? 0,
          projectId: widget.projectId,
          employeeId: e.id,
          employeeName: e.name,
          role: e.designation.isNotEmpty ? e.designation : e.role,
          createdAt: DateTime.now(),
        )).toList();
      }
    }

    if (mounted) {
      setState(() => _projectMembers = members);
    }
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

    final screenWidth = MediaQuery.of(context).size.width;
    final drawerWidth = screenWidth < 500 ? screenWidth : 480.0;

    return Material(
      color: Colors.transparent,
      child: Container(
        width: drawerWidth,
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
                onCreateTask: () => _showCreateTaskDialog(context, isDark, chatNotifier),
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
      padding: const EdgeInsets.fromLTRB(14, 14, 10, 14),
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
            padding: const EdgeInsets.all(7),
            decoration: BoxDecoration(
              color: AppColors.primary.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(8),
            ),
            child: const Icon(
              LucideIcons.messageSquare,
              color: AppColors.primary,
              size: 17,
            ),
          ),
          const SizedBox(width: 8),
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
                    fontSize: 15,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 2),
                InkWell(
                  onTap: () => _showMembersDialog(context, isDark, chatNotifier),
                  borderRadius: BorderRadius.circular(4),
                  child: Row(
                    children: [
                      Container(
                        width: 6,
                        height: 6,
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
                      Flexible(
                        child: Text(
                          '${chatState.accessRevoked ? "Revoked" : (chatState.isConnected ? "Live" : (chatState.isPollingFallback ? "Sync" : "Connecting"))} • $status • $memberLabel',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 11.5,
                            color: isDark ? Colors.white54 : Colors.grey.shade600,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 4),
          // Team Members & Add Member button
          _headerIconButton(
            icon: Icon(
              LucideIcons.users,
              size: 16,
              color: isDark ? Colors.white70 : Colors.black87,
            ),
            tooltip: 'Team Members ($memberCount)',
            onPressed: () => _showMembersDialog(context, isDark, chatNotifier),
          ),
          const SizedBox(width: 2),
          // Jira Tasks button
          _headerIconButton(
            icon: const Icon(
              LucideIcons.kanbanSquare,
              size: 16,
              color: Color(0xFF38BDF8),
            ),
            tooltip: 'Jira Tasks & Create Issue',
            onPressed: () => _showTasksSheet(context, isDark, chatNotifier),
          ),
          const SizedBox(width: 2),
          // Search button
          _headerIconButton(
            icon: Icon(
              LucideIcons.search,
              size: 16,
              color: _isSearchOpen ? AppColors.primary : (isDark ? Colors.white70 : Colors.black87),
            ),
            tooltip: 'Search messages',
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
          const SizedBox(width: 2),
          // Pinned messages button
          Stack(
            clipBehavior: Clip.none,
            children: [
              _headerIconButton(
                icon: Icon(
                  LucideIcons.pin,
                  size: 16,
                  color: _isPinnedPanelOpen ? Colors.amber : (isDark ? Colors.white70 : Colors.black87),
                ),
                tooltip: 'Pinned messages',
                onPressed: () {
                  setState(() {
                    _isPinnedPanelOpen = !_isPinnedPanelOpen;
                  });
                },
              ),
              if (chatState.pinnedMessages.isNotEmpty)
                Positioned(
                  top: 2,
                  right: 2,
                  child: Container(
                    width: 6,
                    height: 6,
                    decoration: const BoxDecoration(
                      color: Colors.amber,
                      shape: BoxShape.circle,
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(width: 2),
          // Close button
          _headerIconButton(
            icon: const Icon(LucideIcons.x, size: 17),
            tooltip: 'Close Chat',
            onPressed: () => Navigator.of(context).pop(),
          ),
        ],
      ),
    );
  }

  Widget _headerIconButton({
    required Widget icon,
    required String tooltip,
    required VoidCallback onPressed,
  }) {
    return Tooltip(
      message: tooltip,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onPressed,
          borderRadius: BorderRadius.circular(6),
          child: SizedBox(
            width: 28,
            height: 28,
            child: Center(child: icon),
          ),
        ),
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

  void _showMembersDialog(BuildContext context, bool isDark, ProjectChatNotifier chatNotifier) {
    final currentUser = ref.read(currentUserProvider).asData?.value;
    final isAdmin = (currentUser?.role ?? '').toUpperCase() == 'ADMIN';

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setS) => AlertDialog(
          backgroundColor: isDark ? const Color(0xFF0F172A) : Colors.white,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
            side: BorderSide(color: isDark ? const Color(0xFF334155) : const Color(0xFFE2E8F0)),
          ),
          title: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: AppColors.primary.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: const Icon(LucideIcons.users, color: AppColors.primary, size: 20),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('Project Team Members', style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold)),
                    Text(
                      '${_projectMembers.length} active in this chat group',
                      style: TextStyle(fontSize: 12, color: isDark ? Colors.white54 : Colors.black54),
                    ),
                  ],
                ),
              ),
              if (isAdmin)
                FilledButton.icon(
                  onPressed: () {
                    Navigator.pop(ctx);
                    _showAddMemberDialog(context, isDark, chatNotifier);
                  },
                  icon: const Icon(LucideIcons.userPlus, size: 14, color: Colors.white),
                  label: const Text(
                    'Add Member',
                    style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: Colors.white),
                  ),
                  style: FilledButton.styleFrom(
                    backgroundColor: const Color(0xFF2563EB),
                    foregroundColor: Colors.white,
                    elevation: 1,
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                  ),
                ),
            ],
          ),
          content: SizedBox(
            width: 440,
            height: 320,
            child: _projectMembers.isEmpty
                ? Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(LucideIcons.users, size: 40, color: isDark ? Colors.white24 : Colors.grey.shade300),
                        const SizedBox(height: 10),
                        Text(
                          'No members added yet',
                          style: TextStyle(color: isDark ? Colors.white60 : Colors.black54, fontSize: 13),
                        ),
                        if (isAdmin) ...[
                          const SizedBox(height: 12),
                          OutlinedButton.icon(
                            onPressed: () {
                              Navigator.pop(ctx);
                              _showAddMemberDialog(context, isDark, chatNotifier);
                            },
                            icon: const Icon(LucideIcons.userPlus, size: 14),
                            label: const Text('Add First Member'),
                          ),
                        ],
                      ],
                    ),
                  )
                : ListView.separated(
                    itemCount: _projectMembers.length,
                    separatorBuilder: (_, __) => Divider(
                      height: 1,
                      color: isDark ? const Color(0xFF1E293B) : const Color(0xFFF1F5F9),
                    ),
                    itemBuilder: (context, i) {
                      final m = _projectMembers[i];
                      final initial = m.employeeName.isNotEmpty ? m.employeeName[0].toUpperCase() : '?';
                      return ListTile(
                        contentPadding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
                        leading: CircleAvatar(
                          radius: 16,
                          backgroundColor: const Color(0xFF2563EB).withValues(alpha: 0.15),
                          child: Text(
                            initial,
                            style: const TextStyle(fontWeight: FontWeight.bold, color: Color(0xFF2563EB), fontSize: 13),
                          ),
                        ),
                        title: Text(
                          m.employeeName,
                          style: TextStyle(
                            fontWeight: FontWeight.w600,
                            fontSize: 13.5,
                            color: isDark ? Colors.white : Colors.black87,
                          ),
                        ),
                        subtitle: Text(
                          '${m.role} • ID: ${m.employeeId}',
                          style: TextStyle(fontSize: 11, color: isDark ? Colors.white38 : Colors.grey.shade500),
                        ),
                        trailing: isAdmin
                            ? IconButton(
                                icon: const Icon(LucideIcons.trash2, size: 16, color: Colors.redAccent),
                                tooltip: 'Remove from group',
                                onPressed: () async {
                                  await ref.read(projectsProvider.notifier).removeMember(widget.project.id, m.employeeId);
                                  await _loadProjectMembers();
                                  setS(() {});
                                  if (context.mounted) {
                                    ToastService.success(context, 'Removed ${m.employeeName} from project');
                                  }
                                },
                              )
                            : null,
                      );
                    },
                  ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Done'),
            ),
          ],
        ),
      ),
    );
  }

  void _showAddMemberDialog(BuildContext context, bool isDark, ProjectChatNotifier chatNotifier) {
    final employees = ref.read(employeesProvider);
    String? selectedEmpId;
    String? selectedEmpName;
    String role = 'Member';
    bool isSaving = false;

    // Filter out employees who are already members
    final existingEmpIds = _projectMembers.map((m) => m.employeeId.toLowerCase().trim()).toSet();
    final availableEmps = employees.where((e) => !existingEmpIds.contains(e.id.toLowerCase().trim())).toList();

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setS) => AlertDialog(
          backgroundColor: isDark ? const Color(0xFF0F172A) : Colors.white,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
            side: BorderSide(color: isDark ? const Color(0xFF334155) : const Color(0xFFE2E8F0)),
          ),
          title: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: const Color(0xFF2563EB).withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: const Icon(LucideIcons.userPlus, color: Color(0xFF2563EB), size: 18),
              ),
              const SizedBox(width: 10),
              const Text('Add Member to Project', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
            ],
          ),
          content: SizedBox(
            width: 400,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Select an employee to add to this project. They will gain access to this chat channel and project tasks.',
                  style: TextStyle(fontSize: 12.5, color: isDark ? Colors.white60 : Colors.black54),
                ),
                const SizedBox(height: 16),
                DropdownButtonFormField<String>(
                  initialValue: selectedEmpId,
                  dropdownColor: isDark ? const Color(0xFF1E293B) : Colors.white,
                  decoration: const InputDecoration(
                    labelText: 'Select Employee *',
                    border: OutlineInputBorder(),
                    isDense: true,
                    prefixIcon: Icon(LucideIcons.user, size: 16),
                  ),
                  items: availableEmps.map((emp) {
                    return DropdownMenuItem(
                      value: emp.id,
                      child: Text('${emp.name} (${emp.designation.isNotEmpty ? emp.designation : emp.role})', style: const TextStyle(fontSize: 13)),
                    );
                  }).toList(),
                  onChanged: (val) {
                    if (val != null) {
                      final found = availableEmps.firstWhere((e) => e.id == val);
                      setS(() {
                        selectedEmpId = val;
                        selectedEmpName = found.name;
                      });
                    }
                  },
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<String>(
                  initialValue: role,
                  dropdownColor: isDark ? const Color(0xFF1E293B) : Colors.white,
                  decoration: const InputDecoration(
                    labelText: 'Project Role',
                    border: OutlineInputBorder(),
                    isDense: true,
                    prefixIcon: Icon(LucideIcons.briefcase, size: 16),
                  ),
                  items: const [
                    DropdownMenuItem(value: 'Member', child: Text('Member')),
                    DropdownMenuItem(value: 'Developer', child: Text('Developer')),
                    DropdownMenuItem(value: 'Designer', child: Text('Designer')),
                    DropdownMenuItem(value: 'QA Engineer', child: Text('QA Engineer')),
                    DropdownMenuItem(value: 'Team Lead', child: Text('Team Lead')),
                    DropdownMenuItem(value: 'Project Manager', child: Text('Project Manager')),
                  ],
                  onChanged: (val) {
                    if (val != null) setS(() => role = val);
                  },
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: (selectedEmpId == null || isSaving)
                  ? null
                  : () async {
                      setS(() => isSaving = true);
                      try {
                        await ref.read(projectsProvider.notifier).addMember(
                              widget.project.id,
                              selectedEmpId!,
                              selectedEmpName ?? '',
                              role: role,
                            );
                        await _loadProjectMembers();

                        // Slack-like message broadcast
                        await chatNotifier.sendMessage(
                          text: '👋 Welcome @$selectedEmpName to the project team ($role)!',
                        );

                        if (ctx.mounted) {
                          Navigator.pop(ctx);
                          ToastService.success(context, 'Added $selectedEmpName to project team');
                        }
                      } catch (e) {
                        if (ctx.mounted) {
                          setS(() => isSaving = false);
                          ToastService.error(context, e.toString().replaceAll('Exception: ', ''));
                        }
                      }
                    },
              style: FilledButton.styleFrom(
                backgroundColor: const Color(0xFF2563EB),
                foregroundColor: Colors.white,
                disabledBackgroundColor: const Color(0xFF93C5FD),
                disabledForegroundColor: Colors.white70,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
              ),
              child: Text(
                isSaving ? 'Adding...' : 'Add Member',
                style: const TextStyle(fontWeight: FontWeight.w600, color: Colors.white),
              ),
            ),
          ],
        ),
      ),
    );
  }

  void _showCreateTaskDialog(BuildContext context, bool isDark, ProjectChatNotifier chatNotifier) {
    final titleCtrl = TextEditingController();
    final descCtrl = TextEditingController();
    String priority = 'Medium';
    DateTime? dueDate;
    String? assignedTo;
    String? assignedToName;
    bool isSaving = false;

    final employees = ref.read(employeesProvider);

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setS) => AlertDialog(
          backgroundColor: isDark ? const Color(0xFF0F172A) : Colors.white,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
            side: BorderSide(color: isDark ? const Color(0xFF334155) : const Color(0xFFE2E8F0)),
          ),
          title: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: const Color(0xFF38BDF8).withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: const Icon(LucideIcons.checkSquare, color: Color(0xFF38BDF8), size: 18),
              ),
              const SizedBox(width: 10),
              const Text('Create Jira Task & Share', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
            ],
          ),
          content: SizedBox(
            width: 440,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Creates an issue on the Jira board for this project and broadcasts a card to this chat channel.',
                    style: TextStyle(fontSize: 12.5, color: isDark ? Colors.white60 : Colors.black54),
                  ),
                  const SizedBox(height: 14),
                  TextField(
                    controller: titleCtrl,
                    decoration: const InputDecoration(
                      labelText: 'Task Title *',
                      hintText: 'e.g. Implement authentication flow',
                      border: OutlineInputBorder(),
                      isDense: true,
                    ),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: descCtrl,
                    maxLines: 2,
                    decoration: const InputDecoration(
                      labelText: 'Description',
                      hintText: 'Detailed requirements or acceptance criteria...',
                      border: OutlineInputBorder(),
                      isDense: true,
                    ),
                  ),
                  const SizedBox(height: 10),
                  DropdownButtonFormField<String>(
                    initialValue: assignedTo,
                    dropdownColor: isDark ? const Color(0xFF1E293B) : Colors.white,
                    decoration: const InputDecoration(
                      labelText: 'Assignee *',
                      border: OutlineInputBorder(),
                      isDense: true,
                      prefixIcon: Icon(LucideIcons.userCheck, size: 16),
                    ),
                    items: employees.map((emp) {
                      return DropdownMenuItem(
                        value: emp.id,
                        child: Text('${emp.name} (${emp.designation})', style: const TextStyle(fontSize: 13)),
                      );
                    }).toList(),
                    onChanged: (val) {
                      if (val != null) {
                        final found = employees.firstWhere((e) => e.id == val);
                        setS(() {
                          assignedTo = val;
                          assignedToName = found.name;
                        });
                      }
                    },
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: DropdownButtonFormField<String>(
                          initialValue: priority,
                          dropdownColor: isDark ? const Color(0xFF1E293B) : Colors.white,
                          decoration: const InputDecoration(
                            labelText: 'Priority',
                            border: OutlineInputBorder(),
                            isDense: true,
                          ),
                          items: const [
                            DropdownMenuItem(value: 'Low', child: Text('Low')),
                            DropdownMenuItem(value: 'Medium', child: Text('Medium')),
                            DropdownMenuItem(value: 'High', child: Text('High')),
                            DropdownMenuItem(value: 'Urgent', child: Text('Urgent')),
                          ],
                          onChanged: (val) {
                            if (val != null) setS(() => priority = val);
                          },
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: () async {
                            final picked = await showDatePicker(
                              context: ctx,
                              initialDate: dueDate ?? DateTime.now(),
                              firstDate: DateTime.now().subtract(const Duration(days: 7)),
                              lastDate: DateTime.now().add(const Duration(days: 365)),
                            );
                            if (picked != null) setS(() => dueDate = picked);
                          },
                          icon: const Icon(LucideIcons.calendar, size: 14),
                          label: Text(
                            dueDate != null ? '${dueDate!.day}/${dueDate!.month}' : 'Due Date',
                            style: const TextStyle(fontSize: 12),
                          ),
                        ),
                      ),
                    ],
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
              onPressed: (titleCtrl.text.trim().isEmpty || assignedTo == null || isSaving)
                  ? null
                  : () async {
                      setS(() => isSaving = true);
                      try {
                        final title = titleCtrl.text.trim();
                        final desc = descCtrl.text.trim();

                        // 1. Create task in backend
                        await TaskService().createTask(
                          TaskModel(
                            id: '',
                            title: title,
                            description: desc,
                            assignedTo: assignedTo!,
                            assignedToName: assignedToName ?? '',
                            assignedBy: widget.project.id,
                            status: 'Pending',
                            priority: priority,
                            createdAt: DateTime.now(),
                            updatedAt: DateTime.now(),
                            dueDate: dueDate,
                          ),
                        );
                        await ref.read(projectTasksProvider.notifier).refresh();

                        // 2. Broadcast Jira card in Slack-style chat
                        final jiraMessage = '📋 [JIRA TASK CREATED] **$title**\n'
                            '👤 Assigned to: @${assignedToName ?? assignedTo}\n'
                            '⚡ Priority: $priority • 📌 Status: Pending'
                            '${desc.isNotEmpty ? '\n📝 $desc' : ''}';

                        await chatNotifier.sendMessage(text: jiraMessage);

                        if (ctx.mounted) {
                          Navigator.pop(ctx);
                          ToastService.success(context, 'Task created and posted to chat', title: 'Jira Task');
                        }
                      } catch (e) {
                        if (ctx.mounted) {
                          setS(() => isSaving = false);
                          ToastService.error(context, e.toString().replaceAll('Exception: ', ''));
                        }
                      }
                    },
              icon: const Icon(LucideIcons.checkSquare, size: 15, color: Colors.white),
              label: Text(
                isSaving ? 'Creating...' : 'Create & Share',
                style: const TextStyle(fontWeight: FontWeight.w600, color: Colors.white),
              ),
              style: FilledButton.styleFrom(
                backgroundColor: const Color(0xFF2563EB),
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
              ),
            ),
          ],
        ),
      ),
    );
  }

  void _showTasksSheet(BuildContext context, bool isDark, ProjectChatNotifier chatNotifier) {
    final tasks = ref.watch(projectTasksProvider).where((t) => t.projectId == widget.project.id).toList();

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: isDark ? const Color(0xFF0F172A) : Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) {
        return Container(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
          constraints: BoxConstraints(
            maxHeight: MediaQuery.of(ctx).size.height * 0.7,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: isDark ? Colors.white24 : Colors.grey.shade300,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              const SizedBox(height: 16),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Row(
                    children: [
                      const Icon(LucideIcons.kanbanSquare, color: Color(0xFF38BDF8), size: 20),
                      const SizedBox(width: 10),
                      Text(
                        'Project Tasks & Jira Board (${tasks.length})',
                        style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                      ),
                    ],
                  ),
                  FilledButton.icon(
                    onPressed: () {
                      Navigator.pop(ctx);
                      _showCreateTaskDialog(context, isDark, chatNotifier);
                    },
                    icon: const Icon(LucideIcons.plus, size: 14, color: Colors.white),
                    label: const Text(
                      'New Task',
                      style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: Colors.white),
                    ),
                    style: FilledButton.styleFrom(
                      backgroundColor: const Color(0xFF2563EB),
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              Expanded(
                child: tasks.isEmpty
                    ? Center(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(LucideIcons.checkSquare, size: 40, color: isDark ? Colors.white24 : Colors.grey.shade300),
                            const SizedBox(height: 10),
                            Text(
                              'No tasks linked to this project yet',
                              style: TextStyle(color: isDark ? Colors.white60 : Colors.black54),
                            ),
                          ],
                        ),
                      )
                    : ListView.separated(
                        itemCount: tasks.length,
                        separatorBuilder: (_, __) => Divider(
                          height: 1,
                          color: isDark ? const Color(0xFF1E293B) : const Color(0xFFF1F5F9),
                        ),
                        itemBuilder: (context, i) {
                          final t = tasks[i];
                          return ListTile(
                            contentPadding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
                            leading: Container(
                              padding: const EdgeInsets.all(8),
                              decoration: BoxDecoration(
                                color: (t.status == 'Done' || t.status == 'Completed')
                                    ? const Color(0xFF22C55E).withValues(alpha: 0.15)
                                    : const Color(0xFF38BDF8).withValues(alpha: 0.15),
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: Icon(
                                (t.status == 'Done' || t.status == 'Completed')
                                    ? LucideIcons.checkCircle
                                    : LucideIcons.clock,
                                size: 16,
                                color: (t.status == 'Done' || t.status == 'Completed')
                                    ? const Color(0xFF22C55E)
                                    : const Color(0xFF38BDF8),
                              ),
                            ),
                            title: Text(
                              t.title,
                              style: TextStyle(
                                fontWeight: FontWeight.w600,
                                fontSize: 13.5,
                                color: isDark ? Colors.white : Colors.black87,
                              ),
                            ),
                            subtitle: Text(
                              'Assigned: ${t.assignedEmployeeName ?? t.assignedTo} • ${t.priority}',
                              style: TextStyle(fontSize: 11.5, color: isDark ? Colors.white38 : Colors.grey.shade500),
                            ),
                            trailing: Container(
                              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                              decoration: BoxDecoration(
                                color: isDark ? const Color(0xFF1E293B) : const Color(0xFFF1F5F9),
                                borderRadius: BorderRadius.circular(6),
                              ),
                              child: Text(
                                t.status,
                                style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold),
                              ),
                            ),
                          );
                        },
                      ),
              ),
            ],
          ),
        );
      },
    );
  }
}

