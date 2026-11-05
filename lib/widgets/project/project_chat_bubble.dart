import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../models/project_message_model.dart';
import '../../theme/app_colors.dart';
import '../common/apex_action_menu.dart';

class ProjectChatBubble extends StatelessWidget {
  final ProjectMessageModel message;
  final bool isMe;
  final bool isDark;
  final bool showAvatarAndName;
  final bool isFirstInGroup;
  final bool isLastInGroup;
  final Function(ProjectMessageModel) onReply;
  final Function(ProjectMessageModel, String) onEdit;
  final Function(ProjectMessageModel) onDelete;
  final Function(ProjectMessageModel, String)? onReaction;
  final Function(ProjectMessageModel, bool)? onTogglePin;

  const ProjectChatBubble({
    super.key,
    required this.message,
    required this.isMe,
    required this.isDark,
    this.showAvatarAndName = true,
    this.isFirstInGroup = true,
    this.isLastInGroup = true,
    required this.onReply,
    required this.onEdit,
    required this.onDelete,
    this.onReaction,
    this.onTogglePin,
  });

  @override
  Widget build(BuildContext context) {
    if (message.isSystem) {
      return _buildSystemPill(context);
    }

    final verticalPadding = showAvatarAndName ? 3.0 : 1.5;

    return Padding(
      padding: EdgeInsets.symmetric(horizontal: 14, vertical: verticalPadding),
      child: Row(
        mainAxisAlignment:
            isMe ? MainAxisAlignment.end : MainAxisAlignment.start,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (!isMe) ...[
            if (showAvatarAndName)
              _buildAvatar()
            else
              const SizedBox(width: 34),
            const SizedBox(width: 8),
          ],
          Flexible(
            child: Column(
              crossAxisAlignment:
                  isMe ? CrossAxisAlignment.end : CrossAxisAlignment.start,
              children: [
                if (!isMe && showAvatarAndName) _buildSenderHeader(),
                _buildMessageBubble(context),
                if (message.reactions.isNotEmpty) _buildReactionChips(),
              ],
            ),
          ),
          if (isMe) const SizedBox(width: 4),
        ],
      ),
    );
  }

  Widget _buildAvatar() {
    final name = message.senderName.trim();
    final initials = name.isNotEmpty ? name[0].toUpperCase() : '?';
    final isAdmin = message.isAdmin;

    return Container(
      width: 34,
      height: 34,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: isAdmin
            ? const Color(0xFF818CF8)   // indigo-400
            : const Color(0xFF60A5FA),  // blue-400
      ),
      child: Center(
        child: Text(
          initials,
          style: const TextStyle(
            color: Colors.white,
            fontWeight: FontWeight.w700,
            fontSize: 13,
          ),
        ),
      ),
    );
  }

  Widget _buildSenderHeader() {
    final isAdmin = message.isAdmin;
    return Padding(
      padding: const EdgeInsets.only(left: 4, bottom: 2),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            message.senderName,
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w700,
              color: isDark ? Colors.white70 : Colors.black87,
            ),
          ),
          if (isAdmin) ...[
            const SizedBox(width: 5),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
              decoration: BoxDecoration(
                color: const Color(0xFFEEF2FF),
                borderRadius: BorderRadius.circular(4),
              ),
              child: const Text(
                'Admin',
                style: TextStyle(
                  fontSize: 9,
                  fontWeight: FontWeight.w700,
                  color: Color(0xFF4F46E5),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildMessageBubble(BuildContext context) {
    if (message.isDeleted) {
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(
          color: isDark
              ? Colors.white.withValues(alpha: 0.04)
              : Colors.grey.withValues(alpha: 0.08),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: isDark ? Colors.white10 : Colors.black12,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(LucideIcons.ban, size: 13, color: Colors.grey),
            const SizedBox(width: 6),
            Text(
              'This message was deleted',
              style: TextStyle(
                fontSize: 12,
                fontStyle: FontStyle.italic,
                color: isDark ? Colors.white38 : Colors.grey.shade600,
              ),
            ),
          ],
        ),
      );
    }

    // ── Colour scheme: soft lavender outgoing, neutral grey incoming ──
    final Color bubbleBg;
    final Color textColor;
    final Color timestampColor;



    if (isMe) {
      bubbleBg = isDark ? const Color(0xFF312E81) : const Color(0xFFEEF2FF);
      textColor = isDark ? Colors.white : const Color(0xFF1E1B4B);
      timestampColor = isDark ? Colors.white54 : const Color(0xFF6366F1);
    } else {
      bubbleBg = isDark ? const Color(0xFF1E293B) : const Color(0xFFF4F5F7);
      textColor = isDark ? Colors.white : const Color(0xFF111827);
      timestampColor = isDark ? Colors.white38 : const Color(0xFF9CA3AF);
    }


    return GestureDetector(
      onSecondaryTapDown: (details) => _showContextMenu(context, details.globalPosition),
      onDoubleTap: () => onReply(message),
      onLongPress: () => _showContextMenu(context, null),
      child: Container(
        constraints: const BoxConstraints(maxWidth: 370),
        decoration: BoxDecoration(
          color: bubbleBg,
          borderRadius: BorderRadius.only(
            topLeft: isMe
                ? const Radius.circular(14)
                : (isFirstInGroup ? const Radius.circular(14) : const Radius.circular(4)),
            topRight: isMe
                ? (isFirstInGroup ? const Radius.circular(14) : const Radius.circular(4))
                : const Radius.circular(14),
            bottomLeft: isMe
                ? const Radius.circular(14)
                : (isLastInGroup ? const Radius.circular(14) : const Radius.circular(4)),
            bottomRight: isMe
                ? (isLastInGroup ? const Radius.circular(14) : const Radius.circular(4))
                : const Radius.circular(14),
          ),
          border: (!isMe && !isDark)
              ? Border.all(
                  color: const Color(0xFFE5E7EB),
                  width: 0.8,
                )
              : null,
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: isDark ? 0.15 : 0.03),
              blurRadius: 3,
              offset: const Offset(0, 1),
            ),
          ],
        ),
        child: Material(
          color: Colors.transparent,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 9),
            child: Column(
              crossAxisAlignment:
                  isMe ? CrossAxisAlignment.end : CrossAxisAlignment.start,
              children: [
                // ── Pinned Indicator ──
                if (message.isPinned)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 4),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          LucideIcons.pin,
                          size: 11,
                          color: timestampColor,
                        ),
                        const SizedBox(width: 4),
                        Text(
                          'Pinned',
                          style: TextStyle(
                            fontSize: 10,
                            fontWeight: FontWeight.w600,
                            color: timestampColor,
                          ),
                        ),
                      ],
                    ),
                  ),

                // ── Reply Banner ──
                if (message.replyToText != null) _buildReplyQuote(context),

                // ── Attachment Preview ──
                if (message.attachmentUrl != null) _buildAttachmentCard(context),

                // ── Message Text with @Mentions ──
                if (message.message.isNotEmpty &&
                    (!message.message.startsWith('Attachment:') ||
                        message.attachmentUrl == null))
                  _buildMessageTextWithMentions(textColor),

                const SizedBox(height: 3),

                // ── Footer: Time + Edited + Status ──
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (message.isEdited)
                      Text(
                        'edited  ',
                        style: TextStyle(
                          fontSize: 9.5,
                          fontStyle: FontStyle.italic,
                          color: timestampColor,
                        ),
                      ),
                    Text(
                      message.formattedTime,
                      style: TextStyle(
                        fontSize: 11,
                        color: timestampColor,
                      ),
                    ),
                    if (isMe) ...[
                      const SizedBox(width: 4),
                      if (message.isSending)
                        SizedBox(
                          width: 9,
                          height: 9,
                          child: CircularProgressIndicator(
                            strokeWidth: 1.5,
                            color: timestampColor,
                          ),
                        )
                      else if (message.sendFailed)
                        const Icon(LucideIcons.alertCircle, size: 11, color: AppColors.error)
                      else if (message.isRead)
                        const Icon(LucideIcons.checkCheck, size: 13, color: Color(0xFF4F46E5))
                      else
                        Icon(LucideIcons.checkCheck, size: 13, color: timestampColor),
                    ],
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildMessageTextWithMentions(Color textColor) {
    final text = message.message;
    final mentionRegex = RegExp(r'(@[A-Za-z0-9_.\-\s]+?)(?=\s|$|[.,!?])');
    final spans = <InlineSpan>[];

    int lastMatchEnd = 0;
    for (final match in mentionRegex.allMatches(text)) {
      if (match.start > lastMatchEnd) {
        spans.add(TextSpan(
          text: text.substring(lastMatchEnd, match.start),
          style: TextStyle(fontSize: 14, color: textColor, height: 1.4),
        ));
      }
      final mentionText = match.group(0)!;
      // Mention colour: muted inside outgoing, accent inside incoming
      final mentionColor = isMe
          ? (isDark ? Colors.white70 : const Color(0xFF4338CA))
          : (isDark ? const Color(0xFF93C5FD) : const Color(0xFF4F46E5));
      spans.add(TextSpan(
        text: mentionText,
        style: TextStyle(
          fontSize: 14,
          fontWeight: FontWeight.w600,
          color: mentionColor,
          height: 1.45,
        ),
      ));
      lastMatchEnd = match.end;
    }

    if (lastMatchEnd < text.length) {
      spans.add(TextSpan(
        text: text.substring(lastMatchEnd),
        style: TextStyle(fontSize: 14, color: textColor, height: 1.45),
      ));
    }

    return SelectableText.rich(
      TextSpan(children: spans),
    );
  }

  Widget _buildReactionChips() {
    return Padding(
      padding: const EdgeInsets.only(top: 2),
      child: Wrap(
        spacing: 3,
        runSpacing: 3,
        children: message.reactions.entries.map((entry) {
          final emoji = entry.key;
          final count = entry.value.length;
          final isMine = message.userReactions.contains(emoji);
          if (count <= 0 || emoji.isEmpty) return const SizedBox.shrink();

          return InkWell(
            onTap: () => onReaction?.call(message, emoji),
            borderRadius: BorderRadius.circular(8),
            child: Container(
              padding:
                  const EdgeInsets.symmetric(horizontal: 6, vertical: 2.5),
              decoration: BoxDecoration(
                color: isMine
                    ? const Color(0xFFEEF2FF)
                    : (isDark ? const Color(0xFF1E293B) : Colors.white),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(
                  color: isMine
                      ? const Color(0xFFA5B4FC)
                      : (isDark
                          ? const Color(0xFF334155)
                          : const Color(0xFFE5E7EB)),
                  width: 0.8,
                ),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(emoji, style: const TextStyle(fontSize: 12)),
                  const SizedBox(width: 3),
                  Text(
                    count.toString(),
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: isMine ? FontWeight.w700 : FontWeight.w500,
                      color: isMine
                          ? const Color(0xFF4F46E5)
                          : (isDark
                              ? Colors.white60
                              : const Color(0xFF6B7280)),
                    ),
                  ),
                ],
              ),
            ),
          );
        }).toList(),
      ),
    );
  }

  Widget _buildReplyQuote(BuildContext context) {
    final replyAccent = isMe
        ? (isDark ? Colors.white54 : const Color(0xFF6366F1))
        : (isDark ? Colors.white38 : const Color(0xFF9CA3AF));
    return Container(
      margin: const EdgeInsets.only(bottom: 6),
      padding: const EdgeInsets.fromLTRB(8, 5, 8, 5),
      decoration: BoxDecoration(
        color: Colors.black.withValues(
            alpha: isMe ? (isDark ? 0.2 : 0.06) : (isDark ? 0.15 : 0.04)),
        borderRadius: BorderRadius.circular(7),
        border: Border(
          left: BorderSide(color: replyAccent, width: 2.5),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            message.replyToSender ?? 'User',
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w700,
              color: replyAccent,
            ),
          ),
          const SizedBox(height: 1),
          Text(
            message.replyToText ?? '',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 11.5,
              color: isMe
                  ? (isDark ? Colors.white60 : const Color(0xFF1E1B4B).withValues(alpha: 0.6))
                  : (isDark ? Colors.white54 : const Color(0xFF6B7280)),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildAttachmentCard(BuildContext context) {
    final url = message.attachmentUrl!;
    final name = message.attachmentName ?? 'Attachment';
    final size = message.attachmentSize ?? '';
    final isImage = name.toLowerCase().endsWith('.png') ||
        name.toLowerCase().endsWith('.jpg') ||
        name.toLowerCase().endsWith('.jpeg') ||
        name.toLowerCase().endsWith('.webp') ||
        name.toLowerCase().endsWith('.gif');

    if (isImage) {
      // Image is the visual focus — minimal chrome, no heavy border
      return Container(
        margin: const EdgeInsets.only(bottom: 4),
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(10),
        ),
        child: InkWell(
          onTap: () => _showImageLightbox(context, url, name),
          child: Image.network(
            url,
            fit: BoxFit.cover,
            height: 180,
            width: double.infinity,
            errorBuilder: (_, __, ___) => Padding(
              padding: const EdgeInsets.all(10),
              child: Row(
                children: [
                  const Icon(LucideIcons.image, size: 18, color: Colors.grey),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(name,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 12.5)),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    }

    return Container(
      margin: const EdgeInsets.only(bottom: 6),
      padding: const EdgeInsets.all(9),
      decoration: BoxDecoration(
        color: isMe
            ? Colors.black.withValues(alpha: isDark ? 0.2 : 0.07)
            : (isDark ? Colors.black26 : const Color(0xFFF9FAFB)),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(
          color: isMe
              ? Colors.black.withValues(alpha: 0.1)
              : (isDark ? Colors.white10 : const Color(0xFFE5E7EB)),
        ),
      ),
      child: InkWell(
        onTap: () => launchUrl(Uri.parse(url)),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              padding: const EdgeInsets.all(6),
              decoration: BoxDecoration(
                color: const Color(0xFF4F46E5).withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(6),
              ),
              child: const Icon(LucideIcons.fileText,
                  color: Color(0xFF4F46E5), size: 17),
            ),
            const SizedBox(width: 8),
            Flexible(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                      color: isMe
                          ? (isDark ? Colors.white : const Color(0xFF1E1B4B))
                          : (isDark ? Colors.white : const Color(0xFF111827)),
                    ),
                  ),
                  if (size.isNotEmpty)
                    Text(
                      size,
                      style: TextStyle(
                        fontSize: 10.5,
                        color: isDark ? Colors.white38 : const Color(0xFF9CA3AF),
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            const Icon(LucideIcons.download,
                size: 15, color: Color(0xFF4F46E5)),
          ],
        ),
      ),
    );
  }


  Widget _buildSystemPill(BuildContext context) {
    return Center(
      child: Container(
        margin: const EdgeInsets.symmetric(vertical: 6),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
        decoration: BoxDecoration(
          color: isDark
              ? Colors.white.withValues(alpha: 0.05)
              : Colors.black.withValues(alpha: 0.04),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: isDark ? Colors.white10 : Colors.black12,
          ),
        ),
        child: Text(
          message.message,
          style: TextStyle(
            fontSize: 11,
            color: isDark ? AppColors.textSecondaryDark : AppColors.textSecondaryLight,
          ),
        ),
      ),
    );
  }

  // ─── Modern Action Menu ─────────────────────────────────────
  void _showContextMenu(BuildContext context, Offset? position) async {
    if (message.isDeleted) return;

    final RenderBox? overlay = Overlay.of(context).context.findRenderObject() as RenderBox?;
    if (overlay == null) return;

    final targetPosition = position ??
        Offset(
          MediaQuery.of(context).size.width / 2,
          MediaQuery.of(context).size.height / 2,
        );

    final canEdit = isMe && !message.isDeleted && message.attachmentUrl == null;
    final canDelete = isMe || message.isAdmin;

    final selected = await showMenu<String>(
      context: context,
      position: RelativeRect.fromRect(
        targetPosition & const Size(40, 40),
        Offset.zero & overlay.size,
      ),
      color: isDark ? const Color(0xFF1E293B) : Colors.white,
      shape: apexPopupMenuShape(isDark),
      elevation: 8,
      items: [
        // Quick reaction bar
        PopupMenuItem<String>(
          enabled: false,
          height: 38,
          padding: const EdgeInsets.symmetric(horizontal: 8),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceAround,
            children: ['👍', '❤️', '😂', '😮', '😢', '🎉'].map((emoji) {
              final hasReacted = message.userReactions.contains(emoji);
              return InkWell(
                onTap: () {
                  Navigator.pop(context);
                  onReaction?.call(message, emoji);
                },
                borderRadius: BorderRadius.circular(12),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
                  decoration: BoxDecoration(
                    color: hasReacted
                        ? AppColors.primary.withValues(alpha: 0.2)
                        : Colors.transparent,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(emoji, style: const TextStyle(fontSize: 16)),
                ),
              );
            }).toList(),
          ),
        ),
        const PopupMenuDivider(height: 1),
        // Reply
        PopupMenuItem<String>(
          value: 'reply',
          height: 36,
          padding: EdgeInsets.zero,
          child: ApexMenuHoverTile(
            label: 'Reply',
            icon: LucideIcons.reply,
            iconColor: AppColors.primary,
            isDark: isDark,
          ),
        ),
        // Copy
        PopupMenuItem<String>(
          value: 'copy',
          height: 36,
          padding: EdgeInsets.zero,
          child: ApexMenuHoverTile(
            label: 'Copy Text',
            icon: LucideIcons.copy,
            isDark: isDark,
          ),
        ),
        // Pin / Unpin
        PopupMenuItem<String>(
          value: 'pin',
          height: 36,
          padding: EdgeInsets.zero,
          child: ApexMenuHoverTile(
            label: message.isPinned ? 'Unpin Message' : 'Pin Message',
            icon: LucideIcons.pin,
            iconColor: message.isPinned ? Colors.amber : null,
            isDark: isDark,
          ),
        ),
        // Edit (if owner)
        if (canEdit)
          PopupMenuItem<String>(
            value: 'edit',
            height: 36,
            padding: EdgeInsets.zero,
            child: ApexMenuHoverTile(
              label: 'Edit Message',
              icon: LucideIcons.pencil,
              isDark: isDark,
            ),
          ),
        // Delete (Red)
        if (canDelete) ...[
          const PopupMenuDivider(height: 1),
          PopupMenuItem<String>(
            value: 'delete',
            height: 36,
            padding: EdgeInsets.zero,
            child: ApexMenuHoverTile(
              label: 'Delete Message',
              icon: LucideIcons.trash2,
              isDestructive: true,
              isDark: isDark,
            ),
          ),
        ],
      ],
    );

    if (selected == null) return;

    if (selected == 'reply') {
      onReply(message);
    } else if (selected == 'copy') {
      Clipboard.setData(ClipboardData(text: message.message));
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: const Row(
              children: [
                Icon(LucideIcons.check, size: 16, color: Colors.white),
                SizedBox(width: 8),
                Text('Message copied to clipboard'),
              ],
            ),
            duration: const Duration(seconds: 2),
            behavior: SnackBarBehavior.floating,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
          ),
        );
      }
    } else if (selected == 'pin') {
      onTogglePin?.call(message, !message.isPinned);
    } else if (selected == 'edit') {
      if (context.mounted) _showEditDialog(context);
    } else if (selected == 'delete') {
      if (context.mounted) _showDeleteConfirmDialog(context);
    }
  }

  // ─── Delete Confirmation Modal ──────────────────────────────
  void _showDeleteConfirmDialog(BuildContext context) {
    showDialog(
      context: context,
      builder: (ctx) {
        return AlertDialog(
          backgroundColor: isDark ? const Color(0xFF1E293B) : Colors.white,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          title: const Row(
            children: [
              Icon(LucideIcons.trash2, size: 18, color: AppColors.error),
              SizedBox(width: 10),
              Text('Delete Message?', style: TextStyle(fontSize: 16)),
            ],
          ),
          content: const Text(
            'Are you sure you want to delete this message for everyone in this project room?',
            style: TextStyle(fontSize: 13),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Cancel'),
            ),
            ElevatedButton(
              onPressed: () {
                Navigator.pop(ctx);
                onDelete(message);
              },
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.error,
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
              ),
              child: const Text('Delete for Everyone'),
            ),
          ],
        );
      },
    );
  }

  // ─── Edit Dialog ────────────────────────────────────────────
  void _showEditDialog(BuildContext context) {
    final controller = TextEditingController(text: message.message);
    showDialog(
      context: context,
      builder: (ctx) {
        return AlertDialog(
          backgroundColor: isDark ? const Color(0xFF1E293B) : Colors.white,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          title: const Row(
            children: [
              Icon(LucideIcons.pencil, size: 18, color: AppColors.primary),
              SizedBox(width: 10),
              Text('Edit Message', style: TextStyle(fontSize: 16)),
            ],
          ),
          content: SizedBox(
            width: 360,
            child: TextField(
              controller: controller,
              maxLines: 3,
              autofocus: true,
              style: const TextStyle(fontSize: 13),
              decoration: InputDecoration(
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
                hintText: 'Edit your message...',
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Cancel'),
            ),
            ElevatedButton(
              onPressed: () {
                final newText = controller.text.trim();
                if (newText.isNotEmpty && newText != message.message) {
                  onEdit(message, newText);
                }
                Navigator.pop(ctx);
              },
              style: ElevatedButton.styleFrom(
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
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(999)),
                elevation: 0,
              ),
              child: Text(
                'Save Changes',
                style: TextStyle(
                  fontWeight: FontWeight.bold,
                  color: isDark ? AppColors.primaryLight : AppColors.primary,
                ),
              ),
            ),
          ],
        );
      },
    );
  }

  // ─── Full-Screen Image Lightbox Viewer ───────────────────────
  void _showImageLightbox(BuildContext context, String url, String name) {
    showDialog(
      context: context,
      builder: (ctx) {
        return Dialog(
          backgroundColor: Colors.black.withValues(alpha: 0.9),
          insetPadding: EdgeInsets.zero,
          child: Stack(
            fit: StackFit.expand,
            children: [
              // Zoomable Image
              Center(
                child: InteractiveViewer(
                  panEnabled: true,
                  minScale: 0.8,
                  maxScale: 4.0,
                  child: Image.network(
                    url,
                    fit: BoxFit.contain,
                  ),
                ),
              ),

              // Top Bar (Name + Actions)
              Positioned(
                top: 24,
                left: 20,
                right: 20,
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        name,
                        style: const TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.bold,
                          fontSize: 14,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    IconButton(
                      icon: const Icon(LucideIcons.externalLink, color: Colors.white),
                      tooltip: 'Open original in browser',
                      onPressed: () => launchUrl(Uri.parse(url)),
                    ),
                    const SizedBox(width: 8),
                    IconButton(
                      icon: const Icon(LucideIcons.x, color: Colors.white),
                      onPressed: () => Navigator.pop(ctx),
                    ),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

