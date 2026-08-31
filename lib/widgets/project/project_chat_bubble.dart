import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../models/project_message_model.dart';
import '../../theme/app_colors.dart';

class ProjectChatBubble extends StatelessWidget {
  final ProjectMessageModel message;
  final bool isMe;
  final bool isDark;
  final Function(ProjectMessageModel) onReply;
  final Function(ProjectMessageModel, String) onEdit;
  final Function(ProjectMessageModel) onDelete;

  const ProjectChatBubble({
    super.key,
    required this.message,
    required this.isMe,
    required this.isDark,
    required this.onReply,
    required this.onEdit,
    required this.onDelete,
  });

  @override
  Widget build(BuildContext context) {
    if (message.isSystem) {
      return _buildSystemPill(context);
    }

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
      child: Row(
        mainAxisAlignment:
            isMe ? MainAxisAlignment.end : MainAxisAlignment.start,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (!isMe) ...[
            _buildAvatar(),
            const SizedBox(width: 8),
          ],
          Flexible(
            child: Column(
              crossAxisAlignment:
                  isMe ? CrossAxisAlignment.end : CrossAxisAlignment.start,
              children: [
                if (!isMe) _buildSenderHeader(),
                _buildMessageBubble(context),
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
      width: 32,
      height: 32,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: LinearGradient(
          colors: isAdmin
              ? [const Color(0xFF6366F1), const Color(0xFF8B5CF6)]
              : [const Color(0xFF0EA5E9), const Color(0xFF3B82F6)],
        ),
      ),
      child: Center(
        child: Text(
          initials,
          style: const TextStyle(
            color: Colors.white,
            fontWeight: FontWeight.bold,
            fontSize: 12.5,
          ),
        ),
      ),
    );
  }

  Widget _buildSenderHeader() {
    final isAdmin = message.isAdmin;
    return Padding(
      padding: const EdgeInsets.only(left: 4, bottom: 3),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            message.senderName,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w700,
              color: isDark ? Colors.white70 : Colors.black87,
            ),
          ),
          if (isAdmin) ...[
            const SizedBox(width: 6),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1.5),
              decoration: BoxDecoration(
                color: AppColors.primary.withValues(alpha: 0.15),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: AppColors.primary.withValues(alpha: 0.3)),
              ),
              child: const Text(
                'Admin',
                style: TextStyle(
                  fontSize: 9.5,
                  fontWeight: FontWeight.w800,
                  color: AppColors.primary,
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
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        decoration: BoxDecoration(
          color: isDark
              ? Colors.white.withValues(alpha: 0.04)
              : Colors.grey.withValues(alpha: 0.08),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: isDark ? Colors.white10 : Colors.black12,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(LucideIcons.ban, size: 14, color: Colors.grey),
            const SizedBox(width: 6),
            Text(
              'This message was deleted',
              style: TextStyle(
                fontSize: 12.5,
                fontStyle: FontStyle.italic,
                color: isDark ? Colors.white38 : Colors.grey.shade600,
              ),
            ),
          ],
        ),
      );
    }

    final bubbleColor = isMe
        ? AppColors.primary
        : (isDark ? const Color(0xFF1E293B) : Colors.white);

    final textColor = isMe
        ? Colors.white
        : (isDark ? Colors.white : const Color(0xFF0F172A));

    return GestureDetector(
      onSecondaryTapDown: (details) => _showContextMenu(context, details.globalPosition),
      onDoubleTap: () => onReply(message),
      onLongPress: () => _showContextMenu(context, null),
      child: Container(
        constraints: const BoxConstraints(maxWidth: 340),
        decoration: BoxDecoration(
          color: bubbleColor,
          borderRadius: BorderRadius.only(
            topLeft: const Radius.circular(16),
            topRight: const Radius.circular(16),
            bottomLeft: isMe ? const Radius.circular(16) : const Radius.circular(4),
            bottomRight: isMe ? const Radius.circular(4) : const Radius.circular(16),
          ),
          border: !isMe
              ? Border.all(
                  color: isDark ? const Color(0xFF334155) : const Color(0xFFE2E8F0),
                )
              : null,
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: isDark ? 0.25 : 0.04),
              blurRadius: 6,
              offset: const Offset(0, 2),
            ),
          ],
        ),
        child: Material(
          color: Colors.transparent,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            child: Column(
              crossAxisAlignment:
                  isMe ? CrossAxisAlignment.end : CrossAxisAlignment.start,
              children: [
                // ── Reply Banner ──
                if (message.replyToText != null) _buildReplyQuote(context),

                // ── Attachment Preview ──
                if (message.attachmentUrl != null) _buildAttachmentCard(context),

                // ── Message Text ──
                if (message.message.isNotEmpty &&
                    (!message.message.startsWith('Attachment:') ||
                        message.attachmentUrl == null))
                  SelectableText(
                    message.message,
                    style: TextStyle(
                      fontSize: 13.5,
                      color: textColor,
                      height: 1.35,
                    ),
                  ),

                const SizedBox(height: 4),

                // ── Footer: Time + Edited + Status ──
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (message.isEdited) ...[
                      Text(
                        'edited ',
                        style: TextStyle(
                          fontSize: 10,
                          fontStyle: FontStyle.italic,
                          color: isMe
                              ? Colors.white.withValues(alpha: 0.65)
                              : (isDark ? Colors.white38 : Colors.grey.shade500),
                        ),
                      ),
                    ],
                    Text(
                      message.formattedTime,
                      style: TextStyle(
                        fontSize: 10.5,
                        color: isMe
                            ? Colors.white.withValues(alpha: 0.75)
                            : (isDark ? Colors.white38 : Colors.grey.shade500),
                      ),
                    ),
                    if (isMe) ...[
                      const SizedBox(width: 4),
                      if (message.isSending)
                        const SizedBox(
                          width: 10,
                          height: 10,
                          child: CircularProgressIndicator(
                            strokeWidth: 1.5,
                            color: Colors.white70,
                          ),
                        )
                      else if (message.sendFailed)
                        const Icon(LucideIcons.alertCircle, size: 12, color: AppColors.error)
                      else if (message.isRead)
                        const Icon(LucideIcons.checkCheck, size: 13.5, color: Color(0xFF38BDF8))
                      else
                        const Icon(LucideIcons.checkCheck, size: 13.5, color: Colors.white70),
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

  Widget _buildReplyQuote(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(8),
      decoration: BoxDecoration(
        color: isMe
            ? Colors.white.withValues(alpha: 0.15)
            : (isDark ? Colors.white.withValues(alpha: 0.05) : Colors.black.withValues(alpha: 0.04)),
        borderRadius: BorderRadius.circular(8),
        border: Border(
          left: BorderSide(
            color: isMe ? Colors.white : AppColors.primary,
            width: 3,
          ),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            message.replyToSender ?? 'User',
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.bold,
              color: isMe ? Colors.white : AppColors.primary,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            message.replyToText ?? '',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 11.5,
              color: isMe ? Colors.white70 : (isDark ? Colors.white60 : Colors.black54),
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
      return Container(
        margin: const EdgeInsets.only(bottom: 8),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: isDark ? Colors.white10 : Colors.black12),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () => _showImageLightbox(context, url, name),
          child: Image.network(
            url,
            fit: BoxFit.cover,
            height: 150,
            width: double.infinity,
            errorBuilder: (_, __, ___) => Padding(
              padding: const EdgeInsets.all(12),
              child: Row(
                children: [
                  const Icon(LucideIcons.image, size: 20),
                  const SizedBox(width: 8),
                  Expanded(child: Text(name, overflow: TextOverflow.ellipsis)),
                ],
              ),
            ),
          ),
        ),
      );
    }

    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: isMe ? Colors.white.withValues(alpha: 0.12) : (isDark ? Colors.black26 : Colors.grey.shade100),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
          color: isMe ? Colors.white24 : (isDark ? Colors.white10 : Colors.black12),
        ),
      ),
      child: InkWell(
        onTap: () => launchUrl(Uri.parse(url)),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: AppColors.primary.withValues(alpha: 0.15),
                borderRadius: BorderRadius.circular(8),
              ),
              child: const Icon(LucideIcons.fileText, color: AppColors.primary, size: 20),
            ),
            const SizedBox(width: 10),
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
                      color: isMe ? Colors.white : (isDark ? Colors.white : Colors.black87),
                    ),
                  ),
                  if (size.isNotEmpty)
                    Text(
                      size,
                      style: TextStyle(
                        fontSize: 10.5,
                        color: isMe ? Colors.white70 : (isDark ? Colors.white38 : Colors.grey.shade600),
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Icon(
              LucideIcons.download,
              size: 16,
              color: isMe ? Colors.white70 : AppColors.primary,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSystemPill(BuildContext context) {
    return Center(
      child: Container(
        margin: const EdgeInsets.symmetric(vertical: 8),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 5),
        decoration: BoxDecoration(
          color: isDark
              ? Colors.white.withValues(alpha: 0.05)
              : Colors.black.withValues(alpha: 0.04),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: isDark ? Colors.white10 : Colors.black12,
          ),
        ),
        child: Text(
          message.message,
          style: TextStyle(
            fontSize: 11.5,
            color: isDark ? AppColors.textSecondaryDark : AppColors.textSecondaryLight,
          ),
        ),
      ),
    );
  }

  // ─── Modern Right-Click Context Menu ────────────────────────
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
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(
          color: isDark ? const Color(0xFF334155) : const Color(0xFFE2E8F0),
        ),
      ),
      elevation: 8,
      items: [
        // Reply
        PopupMenuItem<String>(
          value: 'reply',
          height: 38,
          child: Row(
            children: [
              const Icon(LucideIcons.reply, size: 16, color: AppColors.primary),
              const SizedBox(width: 10),
              Text(
                'Reply',
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w500,
                  color: isDark ? Colors.white : AppColors.textPrimaryLight,
                ),
              ),
            ],
          ),
        ),
        // Copy
        PopupMenuItem<String>(
          value: 'copy',
          height: 38,
          child: Row(
            children: [
              Icon(LucideIcons.copy, size: 16, color: isDark ? Colors.white70 : Colors.black87),
              const SizedBox(width: 10),
              Text(
                'Copy Text',
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w500,
                  color: isDark ? Colors.white : AppColors.textPrimaryLight,
                ),
              ),
            ],
          ),
        ),
        // Edit (if owner)
        if (canEdit)
          PopupMenuItem<String>(
            value: 'edit',
            height: 38,
            child: Row(
              children: [
                Icon(LucideIcons.pencil, size: 16, color: isDark ? Colors.white70 : Colors.black87),
                const SizedBox(width: 10),
                Text(
                  'Edit Message',
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w500,
                    color: isDark ? Colors.white : AppColors.textPrimaryLight,
                  ),
                ),
              ],
            ),
          ),
        // Delete (Red)
        if (canDelete) ...[
          const PopupMenuDivider(height: 1),
          PopupMenuItem<String>(
            value: 'delete',
            height: 38,
            child: const Row(
              children: [
                Icon(LucideIcons.trash2, size: 16, color: AppColors.error),
                SizedBox(width: 10),
                Text(
                  'Delete Message',
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: AppColors.error,
                  ),
                ),
              ],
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
              Icon(LucideIcons.trash2, size: 20, color: AppColors.error),
              SizedBox(width: 10),
              Text('Delete Message?'),
            ],
          ),
          content: const Text(
            'Are you sure you want to delete this message for everyone in this project room?',
            style: TextStyle(fontSize: 13.5),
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
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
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
              Icon(LucideIcons.pencil, size: 20, color: AppColors.primary),
              SizedBox(width: 10),
              Text('Edit Message'),
            ],
          ),
          content: SizedBox(
            width: 380,
            child: TextField(
              controller: controller,
              maxLines: 4,
              autofocus: true,
              decoration: InputDecoration(
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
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
                backgroundColor: AppColors.primary,
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
              ),
              child: const Text('Save Changes'),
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

