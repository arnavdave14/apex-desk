import 'dart:async';
import 'package:file_picker/file_picker.dart';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import '../models/chat_message_model.dart';
import '../providers/chat_repository_provider.dart';
import '../providers/profile_provider.dart';
import '../theme/app_colors.dart';
import 'package:project_office/utils/workspace_utils.dart';

// ─── Color helpers ─────────────────────────────────────────────────────────

Color _avatarColor(String name) {
  final colors = [
    const Color(0xFF4F46E5),
    const Color(0xFF0EA5E9),
    const Color(0xFF8B5CF6),
    const Color(0xFF10B981),
    const Color(0xFFF59E0B),
    const Color(0xFFEF4444),
  ];
  if (name.isEmpty) return colors[0];
  return colors[name.codeUnitAt(0) % colors.length];
}

// ─────────────────────────────────────────────────────────────────────────────
// OfficeChatPanel — App-native chat widget with WhatsApp-like behaviour.
// Used for both AI Chatbot and Project Team conversations.
// ─────────────────────────────────────────────────────────────────────────────
class OfficeChatPanel extends ConsumerStatefulWidget {
  /// Conversation scope: pass 'chatbot' for AI bot, or a projectId for team chat.
  final String conversationId;

  /// Header title shown in the AppBar / panel header.
  final String title;

  /// Optional subtitle (online status, member count, etc.)
  final String? subtitle;

  /// Whether to render as a full Scaffold screen (true) or
  /// a bare Column that you can embed in a card (false).
  final bool asScreen;

  /// Optional list of UIDs allowed to participate (project member access control).
  /// If null, no restriction is applied.
  final List<String>? allowedMemberIds;

  const OfficeChatPanel({
    super.key,
    required this.conversationId,
    this.title = 'DeskFlow AI Assistant',
    this.subtitle,
    this.asScreen = true,
    this.allowedMemberIds,
  });

  @override
  ConsumerState<OfficeChatPanel> createState() => _OfficeChatPanelState();
}

class _OfficeChatPanelState extends ConsumerState<OfficeChatPanel>
    with TickerProviderStateMixin {
  final TextEditingController _inputCtrl = TextEditingController();
  final ScrollController _scrollCtrl = ScrollController();
  final FocusNode _focusNode = FocusNode();

  ChatMessageModel? _replyingTo;
  bool _isUploading = false;
  String _uploadLabel = '';
  late AnimationController _sendBtnAnimCtrl;

  String get _currentUid =>
      ref.read(profileProvider).employeeId.isNotEmpty ? ref.read(profileProvider).employeeId : 'EMP001';

  bool _isMe(ChatMessageModel msg) => msg.senderId == _currentUid;

  bool _isBotChat() =>
      widget.conversationId == 'chatbot' ||
      widget.conversationId.contains('bot');

  @override
  void initState() {
    super.initState();
    _sendBtnAnimCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 150),
    );
    _inputCtrl.addListener(() {
      if (_inputCtrl.text.isNotEmpty) {
        _sendBtnAnimCtrl.forward();
      } else {
        _sendBtnAnimCtrl.reverse();
      }
    });
  }

  @override
  void dispose() {
    _inputCtrl.dispose();
    _scrollCtrl.dispose();
    _focusNode.dispose();
    _sendBtnAnimCtrl.dispose();
    super.dispose();
  }

  // ─── Access Control ────────────────────────────────────────────────────────

  bool get _hasAccess {
    final allowed = widget.allowedMemberIds;
    if (allowed == null) return true;
    return allowed.contains(_currentUid);
  }

  // ─── Scroll ────────────────────────────────────────────────────────────────

  void _scrollToBottom({bool animated = true}) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_scrollCtrl.hasClients) return;
      if (animated) {
        _scrollCtrl.animateTo(
          _scrollCtrl.position.maxScrollExtent,
          duration: const Duration(milliseconds: 280),
          curve: Curves.easeOut,
        );
      } else {
        _scrollCtrl.jumpTo(_scrollCtrl.position.maxScrollExtent);
      }
    });
  }

  // ─── Send Text Message ─────────────────────────────────────────────────────

  Future<void> _sendMessage() async {
    final text = _inputCtrl.text.trim();
    if (text.isEmpty || !_hasAccess) return;

    final profile = ref.read(profileProvider);
    final senderName = profile.name.isNotEmpty ? profile.name : 'Team Member';

    final msg = ChatMessageModel(
      id: 'msg_${DateTime.now().millisecondsSinceEpoch}',
      senderId: _currentUid,
      senderName: senderName,
      receiverId: widget.conversationId,
      text: text,
      timestamp: DateTime.now(),
      messageType: MessageType.text,
      deliveryStatus: DeliveryStatus.sent,
      replyToId: _replyingTo?.id,
      replyToText: _replyingTo?.text,
      replyToSenderName: _replyingTo?.senderName,
    );

    _inputCtrl.clear();
    setState(() => _replyingTo = null);

    await ref.read(chatRepositoryProvider).sendMessage(msg);
    _scrollToBottom();
  }

  // ─── Attachment Picker ─────────────────────────────────────────────────────

  void _showAttachmentSheet() {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (_) => _AttachmentSheet(
        isDark: isDark,
        onPickDocument: () => _pickFile(
          FileType.custom,
          allowed: ['pdf', 'doc', 'docx', 'xlsx', 'txt'],
          msgType: MessageType.document,
        ),
        onPickImage: () =>
            _pickFile(FileType.image, msgType: MessageType.image),
        onPickFile: () => _pickFile(FileType.any, msgType: MessageType.file),
      ),
    );
  }

  Future<void> _pickFile(
    FileType type, {
    List<String>? allowed,
    required MessageType msgType,
  }) async {
    try {
      final result = await FilePicker.pickFiles(
        type: type,
        allowedExtensions: allowed,
      );
      if (result.isEmpty) return;

      final file = result.first;
      final profile = ref.read(profileProvider);
      final senderName = profile.name.isNotEmpty ? profile.name : 'Team Member';

      setState(() {
        _isUploading = true;
        _uploadLabel = 'Uploading ${file.name}…';
      });

      final fileLength = await file.length();

      await ref
          .read(chatRepositoryProvider)
          .uploadAttachment(
            conversationId: widget.conversationId,
            senderId: _currentUid,
            senderName: senderName,
            fileName: file.name,
            fileSize: _humanSize(fileLength),
            type: msgType,
            localPath: file.path,
          );

      setState(() => _isUploading = false);
      _scrollToBottom();
    } catch (e) {
      setState(() => _isUploading = false);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Could not pick file: $e'),
            backgroundColor: AppColors.error,
          ),
        );
      }
    }
  }

  String _humanSize(int? bytes) {
    if (bytes == null || bytes <= 0) return '0 B';
    if (bytes < 1024) return '$bytes B';
    if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(1)} KB';
    return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
  }

  // ─── Message Action Sheet ──────────────────────────────────────────────────

  void _showMessageActions(ChatMessageModel msg) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (_) => _MessageActionSheet(
        msg: msg,
        isMe: _isMe(msg),
        isDark: isDark,
        onReply: () {
          setState(() => _replyingTo = msg);
          _focusNode.requestFocus();
        },
        onCopy: () {
          Clipboard.setData(ClipboardData(text: msg.text));
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Copied to clipboard'),
              duration: Duration(seconds: 1),
            ),
          );
        },
        onEdit: () => _showEditDialog(msg),
        onDelete: () => ref
            .read(chatRepositoryProvider)
            .deleteMessage(widget.conversationId, msg.id),
      ),
    );
  }

  void _showEditDialog(ChatMessageModel msg) {
    final ctrl = TextEditingController(text: msg.text);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    showWorkspaceDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: isDark ? AppColors.cardDark : AppColors.surfaceLight,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: const Text(
          'Edit Message',
          style: TextStyle(fontWeight: FontWeight.bold),
        ),
        content: TextField(
          controller: ctrl,
          autofocus: true,
          maxLines: null,
          decoration: InputDecoration(
            filled: true,
            fillColor: isDark
                ? AppColors.backgroundDark
                : AppColors.backgroundLight,
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: BorderSide.none,
            ),
            hintText: 'Edit your message…',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: isDark
                  ? const Color(0xFF0F172A)
                  : const Color(0xFFF1F5F9),
              foregroundColor:
                  isDark ? AppColors.primaryLight : AppColors.primary,
              side: BorderSide(
                color: isDark
                    ? const Color(0xFF334155)
                    : const Color(0xFFE2E8F0),
              ),
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(999)),
              elevation: 0,
            ),
            onPressed: () {
              final t = ctrl.text.trim();
              if (t.isNotEmpty) {
                ref
                    .read(chatRepositoryProvider)
                    .editMessage(widget.conversationId, msg.id, t);
              }
              Navigator.pop(ctx);
            },
            child: Text(
              'Save',
              style: TextStyle(
                fontWeight: FontWeight.bold,
                color: isDark ? AppColors.primaryLight : AppColors.primary,
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ─── Build ─────────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final messagesAsync = ref.watch(
      chatMessagesStreamProvider(widget.conversationId),
    );

    final chatBody = Column(
      children: [
        // ── Message list ──────────────────────────────────────────────────
        Expanded(
          child: messagesAsync.when(
            data: (messages) {
              if (!_hasAccess) {
                return _AccessDeniedWidget(isDark: isDark);
              }
              scheduleMicrotask(_scrollToBottom);
              if (messages.isEmpty) {
                return _EmptyState(isDark: isDark, isBot: _isBotChat());
              }
              return ListView.builder(
                controller: _scrollCtrl,
                padding: const EdgeInsets.fromLTRB(12, 8, 12, 4),
                itemCount: messages.length,
                itemBuilder: (ctx, i) {
                  final msg = messages[i];
                  final isMe = _isMe(msg);
                  final showDateSep =
                      i == 0 ||
                      !_sameDay(messages[i - 1].timestamp, msg.timestamp);
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (showDateSep) _DateDivider(date: msg.timestamp),
                      _MessageTile(
                        msg: msg,
                        isMe: isMe,
                        isDark: isDark,
                        isBotChat: _isBotChat(),
                        onLongPress: () => _showMessageActions(msg),
                        onDoubleTap: () => _showMessageActions(msg),
                      ),
                    ],
                  );
                },
              );
            },
            loading: () => const Center(child: CircularProgressIndicator()),
            error: (e, _) => Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(
                    LucideIcons.wifiOff,
                    size: 40,
                    color: AppColors.textSecondaryLight,
                  ),
                  const SizedBox(height: 12),
                  Text(
                    'Could not load messages',
                    style: TextStyle(
                      color: isDark
                          ? AppColors.textSecondaryDark
                          : AppColors.textSecondaryLight,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),

        // ── Upload progress ────────────────────────────────────────────────
        if (_isUploading) _UploadIndicator(label: _uploadLabel, isDark: isDark),

        // ── Reply preview ──────────────────────────────────────────────────
        if (_replyingTo != null)
          _ReplyPreview(
            msg: _replyingTo!,
            isDark: isDark,
            onDismiss: () => setState(() => _replyingTo = null),
          ),

        // ── Input bar ─────────────────────────────────────────────────────
        _InputBar(
          controller: _inputCtrl,
          focusNode: _focusNode,
          isDark: isDark,
          hasAccess: _hasAccess,
          sendBtnAnimCtrl: _sendBtnAnimCtrl,
          onSend: _sendMessage,
          onAttach: _showAttachmentSheet,
        ),
      ],
    );

    if (!widget.asScreen) return chatBody;

    return Scaffold(
      resizeToAvoidBottomInset: true,
      backgroundColor: isDark
          ? AppColors.backgroundDark
          : AppColors.backgroundLight,
      appBar: _ChatAppBar(
        title: widget.title,
        subtitle: widget.subtitle,
        isDark: isDark,
        isBot: _isBotChat(),
      ),
      body: chatBody,
    );
  }

  // ─── Helpers ───────────────────────────────────────────────────────────────

  bool _sameDay(DateTime a, DateTime b) =>
      a.year == b.year && a.month == b.month && a.day == b.day;
}

// ─────────────────────────────────────────────────────────────────────────────
// Sub-widgets (kept private in this file)
// ─────────────────────────────────────────────────────────────────────────────

// ── AppBar ──────────────────────────────────────────────────────────────────

class _ChatAppBar extends StatelessWidget implements PreferredSizeWidget {
  final String title;
  final String? subtitle;
  final bool isDark;
  final bool isBot;

  const _ChatAppBar({
    required this.title,
    this.subtitle,
    required this.isDark,
    required this.isBot,
  });

  @override
  Size get preferredSize => const Size.fromHeight(64);

  @override
  Widget build(BuildContext context) {
    return AppBar(
      elevation: 0,
      backgroundColor: isDark ? AppColors.surfaceDark : AppColors.surfaceLight,
      titleSpacing: 0,
      leading: Navigator.of(context).canPop()
          ? IconButton(
              icon: const Icon(LucideIcons.chevronLeft),
              onPressed: () => Navigator.of(context).pop(),
            )
          : null,
      title: Row(
        children: [
          // Avatar
          CircleAvatar(
            radius: 20,
            backgroundColor: AppColors.primary.withValues(alpha: 0.12),
            child: Icon(
              isBot ? LucideIcons.bot : LucideIcons.users,
              color: AppColors.primary,
              size: 18,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                    color: isDark
                        ? AppColors.textPrimaryDark
                        : AppColors.textPrimaryLight,
                  ),
                  overflow: TextOverflow.ellipsis,
                ),
                if (subtitle != null)
                  Row(
                    children: [
                      Container(
                        width: 6,
                        height: 6,
                        margin: const EdgeInsets.only(right: 4),
                        decoration: const BoxDecoration(
                          color: AppColors.success,
                          shape: BoxShape.circle,
                        ),
                      ),
                      Text(
                        subtitle!,
                        style: const TextStyle(
                          fontSize: 11,
                          color: AppColors.success,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ],
                  ),
              ],
            ),
          ),
        ],
      ),
      bottom: PreferredSize(
        preferredSize: const Size.fromHeight(1),
        child: Container(
          height: 1,
          color: isDark
              ? Colors.white.withValues(alpha: 0.06)
              : Colors.black.withValues(alpha: 0.06),
        ),
      ),
    );
  }
}

// ── Message Tile ─────────────────────────────────────────────────────────────

class _MessageTile extends StatelessWidget {
  final ChatMessageModel msg;
  final bool isMe;
  final bool isDark;
  final bool isBotChat;
  final VoidCallback onLongPress;
  final VoidCallback onDoubleTap;

  const _MessageTile({
    required this.msg,
    required this.isMe,
    required this.isDark,
    required this.isBotChat,
    required this.onLongPress,
    required this.onDoubleTap,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(
        top: 3,
        bottom: 3,
        left: isMe ? 48 : 0,
        right: isMe ? 0 : 48,
      ),
      child: Row(
        mainAxisAlignment: isMe
            ? MainAxisAlignment.end
            : MainAxisAlignment.start,
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          // ── Left Avatar (others only) ──
          if (!isMe) ...[
            _SenderAvatar(name: msg.senderName, isBot: isBotChat),
            const SizedBox(width: 8),
          ],

          // ── Bubble ──
          Flexible(
            child: GestureDetector(
              onLongPress: onLongPress,
              onDoubleTap: onDoubleTap,
              child: _BubbleContainer(msg: msg, isMe: isMe, isDark: isDark),
            ),
          ),

          // ── Right spacer for others ──
          if (isMe) const SizedBox(width: 4),
        ],
      ),
    );
  }
}

// ── Sender Avatar ────────────────────────────────────────────────────────────

class _SenderAvatar extends StatelessWidget {
  final String name;
  final bool isBot;

  const _SenderAvatar({required this.name, required this.isBot});

  @override
  Widget build(BuildContext context) {
    return CircleAvatar(
      radius: 15,
      backgroundColor: isBot
          ? AppColors.primary.withValues(alpha: 0.15)
          : _avatarColor(name).withValues(alpha: 0.2),
      child: isBot
          ? const Icon(LucideIcons.bot, size: 14, color: AppColors.primary)
          : Text(
              name.isNotEmpty ? name[0].toUpperCase() : '?',
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.bold,
                color: _avatarColor(name),
              ),
            ),
    );
  }
}

// ── Bubble Container ─────────────────────────────────────────────────────────

class _BubbleContainer extends StatelessWidget {
  final ChatMessageModel msg;
  final bool isMe;
  final bool isDark;

  const _BubbleContainer({
    required this.msg,
    required this.isMe,
    required this.isDark,
  });

  Color get _bgColor {
    if (isMe) return AppColors.primary;
    return isDark ? AppColors.cardDark : Colors.white;
  }

  Color get _textColor => isMe
      ? Colors.white
      : (isDark ? AppColors.textPrimaryDark : AppColors.textPrimaryLight);

  Color get _subTextColor => isMe
      ? Colors.white70
      : (isDark ? AppColors.textSecondaryDark : AppColors.textSecondaryLight);

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 9),
      decoration: BoxDecoration(
        color: _bgColor,
        borderRadius: BorderRadius.only(
          topLeft: const Radius.circular(16),
          topRight: const Radius.circular(16),
          bottomLeft: Radius.circular(isMe ? 16 : 4),
          bottomRight: Radius.circular(isMe ? 4 : 16),
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: isDark ? 0.2 : 0.06),
            blurRadius: 6,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          // Sender name (only for group/team chat messages from others)
          if (!isMe)
            Padding(
              padding: const EdgeInsets.only(bottom: 3),
              child: Text(
                msg.senderName,
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                  color: _avatarColor(msg.senderName),
                ),
              ),
            ),

          // ── Reply quote ──
          if (msg.replyToId != null)
            _ReplyQuote(
              senderName: msg.replyToSenderName ?? 'Reply',
              text: msg.replyToText ?? '',
              isMe: isMe,
            ),

          // ── File/Doc attachment ──
          if (msg.messageType == MessageType.file ||
              msg.messageType == MessageType.document)
            _FileCard(msg: msg, isMe: isMe, subTextColor: _subTextColor),

          // ── Image attachment ──
          if (msg.messageType == MessageType.image && msg.mediaUrl != null)
            _ImageCard(url: msg.mediaUrl!, name: msg.fileName ?? 'image'),

          // ── Text content ──
          if (msg.text.isNotEmpty)
            Text(msg.text, style: TextStyle(fontSize: 14, color: _textColor)),

          // ── Footer (time + ticks + edited) ──
          const SizedBox(height: 3),
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (msg.isEdited)
                Text(
                  'edited • ',
                  style: TextStyle(
                    fontSize: 9,
                    fontStyle: FontStyle.italic,
                    color: _subTextColor,
                  ),
                ),
              Text(
                DateFormat('hh:mm a').format(msg.timestamp),
                style: TextStyle(fontSize: 9, color: _subTextColor),
              ),
              if (isMe) ...[
                const SizedBox(width: 3),
                Icon(
                  msg.deliveryStatus == DeliveryStatus.read
                      ? LucideIcons.checkCheck
                      : LucideIcons.check,
                  size: 12,
                  color: msg.deliveryStatus == DeliveryStatus.read
                      ? const Color(0xFF93C5FD) // light blue ticks
                      : Colors.white60,
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }
}

// ── Reply quote inside bubble ─────────────────────────────────────────────────

class _ReplyQuote extends StatelessWidget {
  final String senderName;
  final String text;
  final bool isMe;

  const _ReplyQuote({
    required this.senderName,
    required this.text,
    required this.isMe,
  });

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(8),
      child: Container(
        margin: const EdgeInsets.only(bottom: 6),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(
          color: Colors.black.withValues(alpha: isMe ? 0.15 : 0.05),
          border: Border(
            left: BorderSide(
              color: isMe ? Colors.white60 : AppColors.primary,
              width: 3,
            ),
          ),
        ),
        child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            senderName,
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w700,
              color: isMe ? Colors.white70 : AppColors.primary,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            text,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 11,
              color: isMe ? Colors.white60 : AppColors.textSecondaryLight,
            ),
          ),
        ],
      ),
    ),
    );
  }
}

// ── File card ────────────────────────────────────────────────────────────────

class _FileCard extends StatelessWidget {
  final ChatMessageModel msg;
  final bool isMe;
  final Color subTextColor;

  const _FileCard({
    required this.msg,
    required this.isMe,
    required this.subTextColor,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 6),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: isMe
            ? Colors.white.withValues(alpha: 0.15)
            : AppColors.primary.withValues(alpha: 0.07),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: isMe
                  ? Colors.white.withValues(alpha: 0.2)
                  : AppColors.primary.withValues(alpha: 0.12),
              shape: BoxShape.circle,
            ),
            child: Icon(
              msg.messageType == MessageType.document
                  ? LucideIcons.fileText
                  : LucideIcons.file,
              size: 16,
              color: isMe ? Colors.white : AppColors.primary,
            ),
          ),
          const SizedBox(width: 10),
          Flexible(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  msg.fileName ?? 'file',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: isMe ? Colors.white : AppColors.textPrimaryLight,
                  ),
                  overflow: TextOverflow.ellipsis,
                ),
                if (msg.fileSize != null)
                  Text(
                    msg.fileSize!,
                    style: TextStyle(fontSize: 10, color: subTextColor),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

// ── Image card ───────────────────────────────────────────────────────────────

class _ImageCard extends StatelessWidget {
  final String url;
  final String name;

  const _ImageCard({required this.url, required this.name});

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(10),
      child: Image.network(
        url,
        width: 200,
        height: 150,
        fit: BoxFit.cover,
        loadingBuilder: (_, child, prog) => prog == null
            ? child
            : Container(
                width: 200,
                height: 150,
                alignment: Alignment.center,
                child: const CircularProgressIndicator(strokeWidth: 2),
              ),
        errorBuilder: (context, error, stackTrace) => Container(
          width: 200,
          height: 80,
          color: AppColors.primary.withValues(alpha: 0.1),
          alignment: Alignment.center,
          child: const Icon(LucideIcons.imageOff, color: AppColors.primary),
        ),
      ),
    );
  }
}

// ── Date divider ──────────────────────────────────────────────────────────────

class _DateDivider extends StatelessWidget {
  final DateTime date;
  const _DateDivider({required this.date});

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    String label;
    if (date.year == now.year &&
        date.month == now.month &&
        date.day == now.day) {
      label = 'Today';
    } else if (date.year == now.year &&
        date.month == now.month &&
        date.day == now.day - 1) {
      label = 'Yesterday';
    } else {
      label = DateFormat('d MMM yyyy').format(date);
    }

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 12),
      child: Row(
        children: [
          const Expanded(child: Divider()),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10),
            child: Text(
              label,
              style: const TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w600,
                color: AppColors.textSecondaryLight,
              ),
            ),
          ),
          const Expanded(child: Divider()),
        ],
      ),
    );
  }
}

// ── Reply preview bar (above input) ──────────────────────────────────────────

class _ReplyPreview extends StatelessWidget {
  final ChatMessageModel msg;
  final bool isDark;
  final VoidCallback onDismiss;

  const _ReplyPreview({
    required this.msg,
    required this.isDark,
    required this.onDismiss,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      decoration: BoxDecoration(
        color: isDark ? AppColors.surfaceDark : AppColors.backgroundLight,
        border: Border(
          top: BorderSide(
            color: isDark
                ? Colors.white.withValues(alpha: 0.06)
                : Colors.black.withValues(alpha: 0.06),
          ),
        ),
      ),
      child: Row(
        children: [
          Container(
            width: 3,
            height: 36,
            decoration: BoxDecoration(
              color: AppColors.primary,
              borderRadius: BorderRadius.circular(2),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  'Replying to ${msg.senderName}',
                  style: const TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: AppColors.primary,
                  ),
                ),
                const SizedBox(height: 1),
                Text(
                  msg.text,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 12,
                    color: isDark
                        ? AppColors.textSecondaryDark
                        : AppColors.textSecondaryLight,
                  ),
                ),
              ],
            ),
          ),
          IconButton(
            icon: const Icon(LucideIcons.x, size: 16),
            onPressed: onDismiss,
            color: isDark
                ? AppColors.textSecondaryDark
                : AppColors.textSecondaryLight,
          ),
        ],
      ),
    );
  }
}

// ── Upload indicator ──────────────────────────────────────────────────────────

class _UploadIndicator extends StatelessWidget {
  final String label;
  final bool isDark;

  const _UploadIndicator({required this.label, required this.isDark});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      color: AppColors.primary.withValues(alpha: 0.08),
      child: Row(
        children: [
          const SizedBox(
            width: 14,
            height: 14,
            child: CircularProgressIndicator(
              strokeWidth: 2,
              color: AppColors.primary,
            ),
          ),
          const SizedBox(width: 10),
          Text(
            label,
            style: const TextStyle(fontSize: 12, color: AppColors.primary),
          ),
        ],
      ),
    );
  }
}

// ── Input bar ─────────────────────────────────────────────────────────────────

class _InputBar extends StatelessWidget {
  final TextEditingController controller;
  final FocusNode focusNode;
  final bool isDark;
  final bool hasAccess;
  final AnimationController sendBtnAnimCtrl;
  final VoidCallback onSend;
  final VoidCallback onAttach;

  const _InputBar({
    required this.controller,
    required this.focusNode,
    required this.isDark,
    required this.hasAccess,
    required this.sendBtnAnimCtrl,
    required this.onSend,
    required this.onAttach,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: isDark ? AppColors.surfaceDark : AppColors.surfaceLight,
        border: Border(
          top: BorderSide(
            color: isDark
                ? Colors.white.withValues(alpha: 0.06)
                : Colors.black.withValues(alpha: 0.06),
          ),
        ),
      ),
      child: SafeArea(
        top: false,
        child: Row(
          children: [
            // Attachment
            if (hasAccess)
              IconButton(
                icon: const Icon(LucideIcons.paperclip, size: 20),
                color: isDark
                    ? AppColors.textSecondaryDark
                    : AppColors.textSecondaryLight,
                onPressed: onAttach,
                tooltip: 'Attach file',
              ),

            // Text field
            Expanded(
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 4,
                ),
                decoration: BoxDecoration(
                  color: isDark
                      ? AppColors.backgroundDark
                      : AppColors.backgroundLight,
                  borderRadius: BorderRadius.circular(24),
                  border: Border.all(
                    color: isDark
                        ? Colors.white.withValues(alpha: 0.08)
                        : Colors.black.withValues(alpha: 0.08),
                  ),
                ),
                child: TextField(
                  controller: controller,
                  focusNode: focusNode,
                  enabled: hasAccess,
                  textInputAction: TextInputAction.send,
                  maxLines: 4,
                  minLines: 1,
                  onSubmitted: (_) => onSend(),
                  style: TextStyle(
                    fontSize: 14,
                    color: isDark
                        ? AppColors.textPrimaryDark
                        : AppColors.textPrimaryLight,
                  ),
                  decoration: InputDecoration(
                    border: InputBorder.none,
                    hintText: hasAccess
                        ? 'Type a message…'
                        : 'You are not a member of this chat',
                    hintStyle: TextStyle(
                      fontSize: 13,
                      color: isDark
                          ? AppColors.textSecondaryDark
                          : AppColors.textSecondaryLight,
                    ),
                    contentPadding: const EdgeInsets.symmetric(vertical: 8),
                  ),
                ),
              ),
            ),

            const SizedBox(width: 8),

            // Send button
            ScaleTransition(
              scale: Tween<double>(begin: 0.8, end: 1.0).animate(
                CurvedAnimation(parent: sendBtnAnimCtrl, curve: Curves.easeOut),
              ),
              child: GestureDetector(
                onTap: hasAccess ? onSend : null,
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 200),
                  width: 42,
                  height: 42,
                  decoration: BoxDecoration(
                    color: hasAccess ? AppColors.primary : Colors.grey,
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(
                    LucideIcons.send,
                    color: Colors.white,
                    size: 17,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ── Attachment bottom sheet ───────────────────────────────────────────────────

class _AttachmentSheet extends StatelessWidget {
  final bool isDark;
  final VoidCallback onPickDocument;
  final VoidCallback onPickImage;
  final VoidCallback onPickFile;

  const _AttachmentSheet({
    required this.isDark,
    required this.onPickDocument,
    required this.onPickImage,
    required this.onPickFile,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: Container(
        margin: const EdgeInsets.fromLTRB(12, 0, 12, 12),
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 20),
        decoration: BoxDecoration(
          color: isDark ? AppColors.cardDark : AppColors.surfaceLight,
          borderRadius: BorderRadius.circular(24),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.18),
              blurRadius: 24,
            ),
          ],
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Text(
                  'Share',
                  style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold),
                ),
                IconButton(
                  icon: const Icon(LucideIcons.x, size: 18),
                  onPressed: () => Navigator.pop(context),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceEvenly,
              children: [
                _AttachOption(
                  icon: LucideIcons.fileText,
                  label: 'Document',
                  color: AppColors.info,
                  onTap: () {
                    Navigator.pop(context);
                    onPickDocument();
                  },
                ),
                _AttachOption(
                  icon: LucideIcons.image,
                  label: 'Image',
                  color: AppColors.accent,
                  onTap: () {
                    Navigator.pop(context);
                    onPickImage();
                  },
                ),
                _AttachOption(
                  icon: LucideIcons.paperclip,
                  label: 'File',
                  color: AppColors.warning,
                  onTap: () {
                    Navigator.pop(context);
                    onPickFile();
                  },
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _AttachOption extends StatelessWidget {
  final IconData icon;
  final String label;
  final Color color;
  final VoidCallback onTap;

  const _AttachOption({
    required this.icon,
    required this.label,
    required this.color,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 12),
        child: Column(
          children: [
            Container(
              width: 52,
              height: 52,
              decoration: BoxDecoration(
                color: color.withValues(alpha: 0.12),
                shape: BoxShape.circle,
              ),
              child: Icon(icon, color: color, size: 24),
            ),
            const SizedBox(height: 6),
            Text(
              label,
              style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w500),
            ),
          ],
        ),
      ),
    );
  }
}

// ── Message action sheet ──────────────────────────────────────────────────────

class _MessageActionSheet extends StatelessWidget {
  final ChatMessageModel msg;
  final bool isMe;
  final bool isDark;
  final VoidCallback onReply;
  final VoidCallback onCopy;
  final VoidCallback onEdit;
  final VoidCallback onDelete;

  const _MessageActionSheet({
    required this.msg,
    required this.isMe,
    required this.isDark,
    required this.onReply,
    required this.onCopy,
    required this.onEdit,
    required this.onDelete,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: Container(
        margin: const EdgeInsets.fromLTRB(12, 0, 12, 12),
        decoration: BoxDecoration(
          color: isDark ? AppColors.cardDark : AppColors.surfaceLight,
          borderRadius: BorderRadius.circular(20),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.16),
              blurRadius: 20,
            ),
          ],
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              // Quoted message preview
              Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 12,
                ),
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 8,
                  ),
                  decoration: BoxDecoration(
                    color: isDark
                        ? AppColors.backgroundDark
                        : AppColors.backgroundLight,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Text(
                    msg.text.isEmpty
                        ? (msg.fileName ?? 'Attachment')
                        : msg.text,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 12,
                      color: isDark
                          ? AppColors.textSecondaryDark
                          : AppColors.textSecondaryLight,
                    ),
                  ),
                ),
              ),
              const Divider(height: 1),
              _ActionTile(
                icon: LucideIcons.reply,
                label: 'Reply',
                color: AppColors.info,
                onTap: () {
                  Navigator.pop(context);
                  onReply();
                },
              ),
              _ActionTile(
                icon: LucideIcons.copy,
                label: 'Copy Text',
                color: AppColors.success,
                onTap: () {
                  Navigator.pop(context);
                  onCopy();
                },
              ),
              if (isMe) ...[
                _ActionTile(
                  icon: LucideIcons.edit,
                  label: 'Edit Message',
                  color: AppColors.warning,
                  onTap: () {
                    Navigator.pop(context);
                    onEdit();
                  },
                ),
                _ActionTile(
                  icon: LucideIcons.trash2,
                  label: 'Delete Message',
                  color: AppColors.error,
                  onTap: () {
                    Navigator.pop(context);
                    onDelete();
                  },
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _ActionTile extends StatelessWidget {
  final IconData icon;
  final String label;
  final Color color;
  final VoidCallback onTap;

  const _ActionTile({
    required this.icon,
    required this.label,
    required this.color,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        child: Row(
          children: [
            Container(
              width: 34,
              height: 34,
              decoration: BoxDecoration(
                color: color.withValues(alpha: 0.10),
                shape: BoxShape.circle,
              ),
              child: Icon(icon, size: 16, color: color),
            ),
            const SizedBox(width: 14),
            Text(label, style: const TextStyle(fontSize: 14)),
          ],
        ),
      ),
    );
  }
}

// ── Empty state ───────────────────────────────────────────────────────────────

class _EmptyState extends StatelessWidget {
  final bool isDark;
  final bool isBot;

  const _EmptyState({required this.isDark, required this.isBot});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 64,
            height: 64,
            decoration: BoxDecoration(
              color: AppColors.primary.withValues(alpha: 0.1),
              shape: BoxShape.circle,
            ),
            child: Icon(
              isBot ? LucideIcons.bot : LucideIcons.messageSquare,
              size: 28,
              color: AppColors.primary,
            ),
          ),
          const SizedBox(height: 16),
          Text(
            isBot
                ? 'Ask me anything!'
                : 'No messages yet.\nStart the conversation.',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 14,
              color: isDark
                  ? AppColors.textSecondaryDark
                  : AppColors.textSecondaryLight,
            ),
          ),
        ],
      ),
    );
  }
}

// ── Access denied ─────────────────────────────────────────────────────────────

class _AccessDeniedWidget extends StatelessWidget {
  final bool isDark;

  const _AccessDeniedWidget({required this.isDark});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(LucideIcons.lock, size: 40, color: AppColors.error),
          const SizedBox(height: 12),
          Text(
            'Access Restricted',
            style: TextStyle(
              fontWeight: FontWeight.bold,
              color: isDark
                  ? AppColors.textPrimaryDark
                  : AppColors.textPrimaryLight,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            'You are not a member of this project chat.',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 12,
              color: isDark
                  ? AppColors.textSecondaryDark
                  : AppColors.textSecondaryLight,
            ),
          ),
        ],
      ),
    );
  }
}
