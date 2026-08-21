import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:intl/intl.dart';
import 'dart:async';
import '../../utils/firebase_stub.dart';
import '../../theme/app_colors.dart';
import '../../providers/chat_provider.dart';

// ─────────────────────────────────────────────────────────────────────────────
// SupportScreen — WhatsApp-like two-way real-time chat
// ─────────────────────────────────────────────────────────────────────────────

class SupportScreen extends ConsumerStatefulWidget {
  final String? initialChatUserId;

  const SupportScreen({super.key, this.initialChatUserId});

  @override
  ConsumerState<SupportScreen> createState() => _SupportScreenState();
}

class _SupportScreenState extends ConsumerState<SupportScreen>
    with SingleTickerProviderStateMixin {
  bool get isDark => Theme.of(context).brightness == Brightness.dark;
  Color get _kBg =>
      isDark ? const Color(0xFF111827) : AppColors.backgroundLight;
  Color get _kCard => isDark ? const Color(0xFF1E293B) : AppColors.cardLight;
  Color get _kTextPrimary => isDark ? Colors.white : AppColors.textPrimaryLight;
  Color get _kTextSecondary =>
      isDark ? Colors.white54 : AppColors.textSecondaryLight;

  late TabController _tabController;
  String _searchQuery = '';
  String? _selectedUserId;
  String? _selectedConversationId;
  final TextEditingController _messageController = TextEditingController();
  final ScrollController _scrollController = ScrollController();

  // Cache of ChatUser info keyed by Firestore UID so we can look up names
  // from the allUsersStreamProvider without re-querying each frame.
  Map<String, ChatUser> _userCache = {};
  bool _hasAutoSelected = false;
  StreamSubscription<User?>? _authSubscription;

  /// Always pull the current UID from FirebaseAuth — never from a constructor.
  String get currentUserId => FirebaseAuth.instance.currentUser.uid;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this);
    if (widget.initialChatUserId != null) {
      _openChat(widget.initialChatUserId!);
      _hasAutoSelected = true;
    }

    _authSubscription = FirebaseAuth.instance.authStateChanges().listen((user) {
      if (mounted) {
        setState(() {
          _selectedUserId = null;
          _selectedConversationId = null;
          _hasAutoSelected = false;
        });
      }
    });
  }

  @override
  void dispose() {
    _authSubscription?.cancel();
    _tabController.dispose();
    _messageController.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  // ─── Deterministic chat-room ID (alphabetically sorted UIDs) ───────────────

  String _getChatRoomId(String uid1, String uid2) {
    final ids = [uid1, uid2]..sort();
    return '${ids[0]}_${ids[1]}';
  }

  // ─── Chat helpers ──────────────────────────────────────────────────────────

  void _openChat(String otherUserId) {
    final roomId = _getChatRoomId(currentUserId, otherUserId);
    setState(() {
      _selectedUserId = otherUserId;
      _selectedConversationId = roomId;
    });
    // Mark conversation as read for the current user
    ref
        .read(chatServiceProvider)
        .markAsRead(conversationId: roomId, currentUserId: currentUserId);
  }

  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scrollController.hasClients) {
        _scrollController.animateTo(
          _scrollController.position.maxScrollExtent + 200,
          duration: const Duration(milliseconds: 300),
          curve: Curves.easeOut,
        );
      }
    });
  }

  Future<void> _sendMessage() async {
    final text = _messageController.text.trim();
    if (text.isEmpty || _selectedUserId == null) return;

    // Sender is ALWAYS the currently authenticated user
    final currentUid = FirebaseAuth.instance.currentUser.uid;
    // Sanity: never send a message to yourself
    if (currentUid == _selectedUserId) return;

    _messageController.clear();
    await ref
        .read(chatServiceProvider)
        .sendMessage(
          senderId: currentUid,
          receiverId: _selectedUserId!,
          text: text,
        );
    _scrollToBottom();
  }

  // ─── New-chat bottom sheet ─────────────────────────────────────────────────

  void _showNewChatModal() {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: const Color(0xFF111827),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) {
        String search = '';
        return StatefulBuilder(
          builder: (ctx, setModal) {
            final users = ref.watch(allUsersProvider).value ?? [];
            return Padding(
              padding: EdgeInsets.only(
                bottom: MediaQuery.of(ctx).viewInsets.bottom,
                top: 8,
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  // Handle
                  Container(
                    width: 40,
                    height: 4,
                    margin: const EdgeInsets.only(bottom: 16),
                    decoration: BoxDecoration(
                      color: Colors.white24,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 20),
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: Text(
                        'Start New Chat',
                        style: TextStyle(
                          color: _kTextPrimary,
                          fontSize: 18,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  // Search bar
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    child: TextField(
                      autofocus: true,
                      style: TextStyle(color: _kTextPrimary),
                      decoration: InputDecoration(
                        hintText: 'Search by name, role, or ID...',
                        hintStyle: TextStyle(
                          color: _kTextSecondary.withValues(alpha: 0.5),
                        ),
                        prefixIcon: Icon(
                          LucideIcons.search,
                          color: _kTextSecondary.withValues(alpha: 0.5),
                        ),
                        filled: true,
                        fillColor: _kCard,
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                          borderSide: BorderSide(
                            color: _kTextSecondary.withValues(alpha: 0.2),
                          ),
                        ),
                        enabledBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                          borderSide: BorderSide(
                            color: _kTextSecondary.withValues(alpha: 0.2),
                          ),
                        ),
                        focusedBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                          borderSide: const BorderSide(
                            color: AppColors.primary,
                            width: 1.5,
                          ),
                        ),
                        contentPadding: const EdgeInsets.symmetric(vertical: 0),
                      ),
                      onChanged: (v) =>
                          setModal(() => search = v.toLowerCase()),
                    ),
                  ),
                  const SizedBox(height: 8),
                  // User list — exclude the logged-in user
                  SizedBox(
                    height: 340,
                    child: Builder(
                      builder: (context) {
                        final filtered = users
                            .where(
                              (u) =>
                                  u.id != currentUserId &&
                                  (u.name.toLowerCase().contains(search) ||
                                      u.role.toLowerCase().contains(search) ||
                                      u.department.toLowerCase().contains(
                                        search,
                                      ) ||
                                      u.empId.toLowerCase().contains(search)),
                            )
                            .toList();
                        if (filtered.isEmpty) {
                          return Center(
                            child: Text(
                              'No users found',
                              style: TextStyle(
                                color: _kTextSecondary.withValues(alpha: 0.5),
                              ),
                            ),
                          );
                        }
                        return ListView.builder(
                          padding: const EdgeInsets.symmetric(horizontal: 12),
                          itemCount: filtered.length,
                          itemBuilder: (context, idx) {
                            final user = filtered[idx];
                            return Material(
                              color: Colors.transparent,
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(12),
                              ),
                              child: ListTile(
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(12),
                                ),
                                leading: CircleAvatar(
                                  radius: 22,
                                  backgroundColor: AppColors.primary.withValues(
                                    alpha: 0.2,
                                  ),
                                  child: Text(
                                    user.avatarInitials,
                                    style: const TextStyle(
                                      color: AppColors.primary,
                                    ),
                                  ),
                                ),
                                title: Text(
                                  user.name,
                                  style: TextStyle(color: _kTextPrimary),
                                ),
                                subtitle: Text(
                                  '${user.department} / ${user.role} · ${user.empId}',
                                  style: TextStyle(color: _kTextSecondary),
                                ),
                                onTap: () {
                                  Navigator.of(ctx).pop();
                                  _openChat(user.id);
                                },
                              ),
                            );
                          },
                        );
                      },
                    ),
                  ),
                  const SizedBox(height: 8),
                ],
              ),
            );
          },
        );
      },
    );
  }

  // ─── Build ─────────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    // Keep user cache up-to-date
    final users = ref.watch(allUsersProvider).value ?? [];
    _userCache = {for (final u in users) u.id: u};

    return Scaffold(
      backgroundColor: const Color(0xFF111827),
      body: Row(
        children: [
          _buildLeftPanel(),
          Container(width: 1, color: Colors.white10),
          Expanded(child: _buildRightPanel()),
        ],
      ),
    );
  }

  // ─── Left Panel ─────────────────────────────────────────────────────────────

  Widget _buildLeftPanel() {
    return Container(
      width: 360,
      color: _kBg,
      child: Stack(
        children: [
          Column(
            children: [
              // Header + tabs
              Container(
                color: _kCard,
                padding: const EdgeInsets.only(
                  top: 24,
                  left: 24,
                  right: 24,
                  bottom: 0,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Messages',
                      style: TextStyle(
                        color: _kTextPrimary,
                        fontSize: 24,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 20),
                    TabBar(
                      controller: _tabController,
                      indicatorColor: const Color(0xFF6366F1),
                      labelColor: const Color(0xFF6366F1),
                      unselectedLabelColor: Colors.white54,
                      indicatorWeight: 3,
                      dividerColor: Colors.transparent,
                      onTap: (_) => setState(() => _searchQuery = ''),
                      tabs: const [
                        Tab(text: 'Admin & Support'),
                        Tab(text: 'Employees'),
                      ],
                    ),
                  ],
                ),
              ),

              // Search bar
              Padding(
                padding: const EdgeInsets.all(16),
                child: TextField(
                  onChanged: (v) => setState(() => _searchQuery = v),
                  style: TextStyle(color: _kTextPrimary),
                  decoration: InputDecoration(
                    hintText: 'Search chats...',
                    hintStyle: TextStyle(
                      color: _kTextSecondary.withValues(alpha: 0.5),
                    ),
                    prefixIcon: Icon(
                      LucideIcons.search,
                      color: _kTextSecondary.withValues(alpha: 0.5),
                    ),
                    filled: true,
                    fillColor: _kCard,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: BorderSide.none,
                    ),
                    contentPadding: const EdgeInsets.symmetric(vertical: 0),
                  ),
                ),
              ),

              // Unified contact + recent-chat list
              Expanded(
                child: StreamBuilder<List<RecentChat>>(
                  stream: getRecentChatsStream(currentUserId),
                  builder: (context, snapshot) {
                    if (snapshot.connectionState == ConnectionState.waiting &&
                        !snapshot.hasData) {
                      return const Center(
                        child: CircularProgressIndicator(
                          color: Color(0xFF6366F1),
                        ),
                      );
                    }
                    if (snapshot.hasError) {
                      return Center(
                        child: Text(
                          'Error: ${snapshot.error}',
                          style: TextStyle(color: _kTextSecondary),
                        ),
                      );
                    }

                    final recentChats = snapshot.data ?? [];
                    final recentChatsMap = {
                      for (final rc in recentChats) rc.otherUserId: rc,
                    };

                    // ── CRITICAL: exclude self from the contact list ──
                    final allUsers = _userCache.values
                        .where((u) => u.id != currentUserId)
                        .toList();

                    // ── Tab filtering logic ──
                    // Tab 0 = "Admin & Support" → show admin/support users
                    // Tab 1 = "Employees" → show non-admin users
                    final filteredUsers = allUsers.where((user) {
                      final isAdmin = user.isAdminSupport;
                      final matchesTab = _tabController.index == 0
                          ? isAdmin
                          : !isAdmin;
                      final matchesSearch =
                          _searchQuery.isEmpty ||
                          user.name.toLowerCase().contains(
                            _searchQuery.toLowerCase(),
                          ) ||
                          user.role.toLowerCase().contains(
                            _searchQuery.toLowerCase(),
                          );
                      return matchesTab && matchesSearch;
                    }).toList();

                    // Sort: users with recent messages first, then alphabetically
                    filteredUsers.sort((a, b) {
                      final rcA = recentChatsMap[a.id];
                      final rcB = recentChatsMap[b.id];
                      if (rcA != null && rcB != null) {
                        return rcB.lastMessageAt.compareTo(rcA.lastMessageAt);
                      } else if (rcA != null) {
                        return -1;
                      } else if (rcB != null) {
                        return 1;
                      } else {
                        return a.name.compareTo(b.name);
                      }
                    });

                    // Auto-select first user on initial load
                    if (!_hasAutoSelected && filteredUsers.isNotEmpty) {
                      _hasAutoSelected = true;
                      WidgetsBinding.instance.addPostFrameCallback((_) {
                        if (mounted && _selectedUserId == null) {
                          _openChat(filteredUsers.first.id);
                        }
                      });
                    }

                    if (filteredUsers.isEmpty) {
                      return Center(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              LucideIcons.users,
                              size: 48,
                              color: _kTextSecondary.withValues(alpha: 0.2),
                            ),
                            const SizedBox(height: 12),
                            Text(
                              'No users found.',
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                color: _kTextSecondary.withValues(alpha: 0.5),
                              ),
                            ),
                          ],
                        ),
                      );
                    }

                    return ListView.separated(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 8,
                      ),
                      itemCount: filteredUsers.length,
                      separatorBuilder: (context, index) =>
                          const SizedBox(height: 4),
                      itemBuilder: (context, index) {
                        final user = filteredUsers[index];
                        final rc = recentChatsMap[user.id];
                        final isSelected = _selectedUserId == user.id;

                        return Material(
                          color: isSelected
                              ? const Color(0xFF1E293B)
                              : Colors.transparent,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: ListTile(
                            contentPadding: const EdgeInsets.symmetric(
                              horizontal: 16,
                              vertical: 8,
                            ),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                            onTap: () => _openChat(user.id),
                            leading: CircleAvatar(
                              radius: 22,
                              backgroundColor: AppColors.primary.withValues(
                                alpha: 0.2,
                              ),
                              child: Text(
                                user.avatarInitials,
                                style: const TextStyle(
                                  color: AppColors.primary,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ),
                            title: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    Expanded(
                                      child: Text(
                                        user.name,
                                        style: TextStyle(
                                          color: _kTextPrimary,
                                          fontWeight: FontWeight.w600,
                                          fontSize: 15,
                                        ),
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                    ),
                                    if (rc != null && rc.unreadCount > 0)
                                      Container(
                                        padding: const EdgeInsets.all(6),
                                        decoration: const BoxDecoration(
                                          color: Color(0xFF6366F1),
                                          shape: BoxShape.circle,
                                        ),
                                        child: Text(
                                          '${rc.unreadCount}',
                                          style: const TextStyle(
                                            color: Colors.white,
                                            fontSize: 10,
                                            fontWeight: FontWeight.bold,
                                          ),
                                        ),
                                      ),
                                  ],
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  '${user.department} / ${user.role}',
                                  style: const TextStyle(
                                    color: Color(0xFF6366F1),
                                    fontSize: 11,
                                    fontWeight: FontWeight.w500,
                                  ),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ],
                            ),
                            subtitle: Padding(
                              padding: const EdgeInsets.only(top: 4),
                              child: Text(
                                rc != null && rc.lastMessageText.isNotEmpty
                                    ? rc.lastMessageText
                                    : 'Tap to start a conversation',
                                style: TextStyle(
                                  color:
                                      rc != null &&
                                          rc.lastMessageText.isNotEmpty
                                      ? Colors.white54
                                      : Colors.white38,
                                  fontSize: 13,
                                  fontStyle:
                                      rc != null &&
                                          rc.lastMessageText.isNotEmpty
                                      ? FontStyle.normal
                                      : FontStyle.italic,
                                ),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          ),
                        );
                      },
                    );
                  },
                ),
              ),
            ],
          ),
          // FAB – New Chat
          Positioned(
            bottom: 16,
            right: 16,
            child: FloatingActionButton(
              backgroundColor: const Color(0xFF6366F1),
              onPressed: _showNewChatModal,
              heroTag: 'newChatFab_$currentUserId',
              child: const Icon(Icons.add, color: Colors.white),
            ),
          ),
        ],
      ),
    );
  }

  // ─── Right Panel ─────────────────────────────────────────────────────────────

  Widget _buildRightPanel() {
    if (_selectedUserId == null || _selectedConversationId == null) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              LucideIcons.messageSquare,
              size: 64,
              color: _kTextSecondary.withValues(alpha: 0.2),
            ),
            const SizedBox(height: 16),
            Text(
              'Select a chat to start messaging',
              style: TextStyle(
                color: _kTextSecondary.withValues(alpha: 0.5),
                fontSize: 16,
              ),
            ),
          ],
        ),
      );
    }

    final otherUser = _userCache[_selectedUserId];

    return Container(
      color: _kBg,
      child: Column(
        children: [
          // Chat header
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
            color: _kCard,
            child: Row(
              children: [
                CircleAvatar(
                  radius: 20,
                  backgroundColor: AppColors.primary.withValues(alpha: 0.2),
                  child: Text(
                    otherUser?.avatarInitials ?? '?',
                    style: const TextStyle(
                      color: AppColors.primary,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        otherUser?.name ?? 'Loading...',
                        style: TextStyle(
                          color: _kTextPrimary,
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      const SizedBox(height: 2),
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              '${otherUser?.department ?? ''} / ${otherUser?.role ?? ''}',
                              style: TextStyle(
                                color: _kTextSecondary,
                                fontSize: 13,
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          if (otherUser?.isOnline == true) ...[
                            Container(
                              width: 6,
                              height: 6,
                              decoration: const BoxDecoration(
                                color: Colors.greenAccent,
                                shape: BoxShape.circle,
                              ),
                            ),
                            const SizedBox(width: 4),
                            const Text(
                              'Online',
                              style: TextStyle(
                                color: Colors.greenAccent,
                                fontSize: 12,
                              ),
                            ),
                          ],
                        ],
                      ),
                    ],
                  ),
                ),
                IconButton(
                  icon: Icon(LucideIcons.moreVertical, color: _kTextSecondary),
                  onPressed: () {},
                ),
              ],
            ),
          ),

          // Messages — real-time stream
          Expanded(
            child: StreamBuilder<List<ChatMessage>>(
              stream: getMessagesStream(_selectedConversationId!),
              builder: (context, snapshot) {
                if (snapshot.connectionState == ConnectionState.waiting) {
                  return const Center(
                    child: CircularProgressIndicator(color: Color(0xFF6366F1)),
                  );
                }
                if (snapshot.hasError) {
                  return Center(
                    child: Text(
                      'Error: ${snapshot.error}',
                      style: TextStyle(color: _kTextSecondary),
                    ),
                  );
                }

                final messages = snapshot.data ?? [];

                if (messages.isNotEmpty) {
                  _scrollToBottom();
                }
                if (messages.isEmpty) {
                  return Center(
                    child: Text(
                      'No messages yet. Say hello! 👋',
                      style: TextStyle(
                        color: _kTextSecondary.withValues(alpha: 0.5),
                      ),
                    ),
                  );
                }
                return ListView.builder(
                  controller: _scrollController,
                  padding: const EdgeInsets.all(24),
                  itemCount: messages.length,
                  itemBuilder: (context, index) {
                    final msg = messages[index];
                    final bool isMe = msg.senderId != _selectedUserId;
                    return _buildBubble(msg, isMe, otherUser);
                  },
                );
              },
            ),
          ),

          // Input bar
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
            color: _kCard,
            child: SafeArea(
              child: Row(
                children: [
                  IconButton(
                    icon: Icon(LucideIcons.paperclip, color: _kTextSecondary),
                    onPressed: () => _showAttachmentOptions(context),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: TextField(
                      controller: _messageController,
                      style: TextStyle(color: _kTextPrimary),
                      onSubmitted: (_) => _sendMessage(),
                      decoration: InputDecoration(
                        hintText: 'Type a message...',
                        hintStyle: TextStyle(
                          color: _kTextSecondary.withValues(alpha: 0.5),
                        ),
                        filled: true,
                        fillColor: _kBg,
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(24),
                          borderSide: BorderSide.none,
                        ),
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 20,
                          vertical: 14,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Material(
                    color: const Color(0xFF6366F1),
                    shape: const CircleBorder(),
                    child: InkWell(
                      onTap: _sendMessage,
                      customBorder: const CircleBorder(),
                      child: Padding(
                        padding: const EdgeInsets.all(12),
                        child: Icon(
                          LucideIcons.send,
                          color: _kTextPrimary,
                          size: 20,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  void _showAttachmentOptions(BuildContext context) {
    showModalBottomSheet(
      context: context,
      backgroundColor: const Color(0xFF1E293B),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) {
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 20, horizontal: 16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 40,
                  height: 4,
                  margin: const EdgeInsets.only(bottom: 16),
                  decoration: BoxDecoration(
                    color: Colors.white24,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
                Text(
                  'Share Attachment',
                  style: TextStyle(
                    color: _kTextPrimary,
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 20),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceAround,
                  children: [
                    _attachmentOptionItem(
                      icon: LucideIcons.image,
                      label: 'Gallery',
                      color: const Color(0xFF6366F1),
                      onTap: () {
                        Navigator.pop(ctx);
                        _handleAttachmentSelected('Image');
                      },
                    ),
                    _attachmentOptionItem(
                      icon: LucideIcons.camera,
                      label: 'Camera',
                      color: const Color(0xFFEC4899),
                      onTap: () {
                        Navigator.pop(ctx);
                        _handleAttachmentSelected('Photo');
                      },
                    ),
                    _attachmentOptionItem(
                      icon: LucideIcons.fileText,
                      label: 'Document',
                      color: const Color(0xFF3B82F6),
                      onTap: () {
                        Navigator.pop(ctx);
                        _handleAttachmentSelected('Document');
                      },
                    ),
                    _attachmentOptionItem(
                      icon: LucideIcons.mic,
                      label: 'Audio',
                      color: const Color(0xFF10B981),
                      onTap: () {
                        Navigator.pop(ctx);
                        _handleAttachmentSelected('Audio Note');
                      },
                    ),
                  ],
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _attachmentOptionItem({
    required IconData icon,
    required String label,
    required Color color,
    required VoidCallback onTap,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.15),
              shape: BoxShape.circle,
              border: Border.all(color: color.withValues(alpha: 0.3)),
            ),
            child: Icon(icon, color: color, size: 24),
          ),
          const SizedBox(height: 8),
          Text(
            label,
            style: const TextStyle(color: Colors.white70, fontSize: 12),
          ),
        ],
      ),
    );
  }

  Future<void> _handleAttachmentSelected(String type) async {
    if (_selectedUserId == null) return;
    final currentUid = FirebaseAuth.instance.currentUser.uid;

    await ref
        .read(chatServiceProvider)
        .sendMessage(
          senderId: currentUid,
          receiverId: _selectedUserId!,
          text: '📎 [$type Attachment]',
        );
    _scrollToBottom();
  }

  // ─── Message Bubble ────────────────────────────────────────────────────────

  Widget _buildBubble(ChatMessage msg, bool isMe, ChatUser? otherUser) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Align(
        // ── RIGHT for sender, LEFT for receiver ──
        alignment: isMe ? Alignment.centerRight : Alignment.centerLeft,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            if (!isMe) ...[
              CircleAvatar(
                radius: 14,
                backgroundColor: AppColors.primary.withValues(alpha: 0.2),
                child: Text(
                  otherUser?.avatarInitials ?? '?',
                  style: const TextStyle(
                    fontSize: 10,
                    color: AppColors.primary,
                  ),
                ),
              ),
              const SizedBox(width: 8),
            ],
            Container(
              constraints: BoxConstraints(
                maxWidth: MediaQuery.of(context).size.width * 0.65,
              ),
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
              decoration: BoxDecoration(
                // Accent Purple for sender, Dark Grey for receiver
                color: isMe ? const Color(0xFF6366F1) : const Color(0xFF1E293B),
                borderRadius: BorderRadius.only(
                  topLeft: const Radius.circular(16),
                  topRight: const Radius.circular(16),
                  bottomLeft: Radius.circular(isMe ? 16 : 0),
                  bottomRight: Radius.circular(isMe ? 0 : 16),
                ),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: isMe
                    ? CrossAxisAlignment.end
                    : CrossAxisAlignment.start,
                children: [
                  Text(
                    msg.text,
                    style: TextStyle(
                      color: _kTextPrimary,
                      fontSize: 15,
                      height: 1.4,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    DateFormat('hh:mm a').format(msg.timestamp),
                    style: TextStyle(
                      color: Colors.white.withValues(alpha: 0.6),
                      fontSize: 11,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
