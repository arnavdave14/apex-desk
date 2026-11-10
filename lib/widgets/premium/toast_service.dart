import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:toastification/toastification.dart';

enum ToastType { success, error, warning, info }

class ToastService {
  static String _formatMessage(String raw) {
    var clean = raw
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
    for (final prefix in ['Exception: ', 'Error: ', 'ClientException: ']) {
      if (clean.startsWith(prefix)) {
        clean = clean.substring(prefix.length).trim();
      }
    }
    if (clean.length > 180) {
      clean = '${clean.substring(0, 177).trimRight()}...';
    }
    return clean;
  }

  static void show(
    BuildContext context, {
    required String message,
    String? title,
    String? source,
    String? actionLabel,
    VoidCallback? onAction,
    ToastType type = ToastType.info,
    Duration duration = const Duration(seconds: 4),
  }) {
    if (!context.mounted) return;

    final isDark = Theme.of(context).brightness == Brightness.dark;
    final ToastificationType toastType;
    final Color accentColor;
    final IconData icon;
    final String defaultTitle;

    switch (type) {
      case ToastType.success:
        toastType = ToastificationType.success;
        accentColor = const Color(0xFF10B981);
        icon = LucideIcons.checkCircle2;
        defaultTitle = 'Success';
        break;
      case ToastType.error:
        toastType = ToastificationType.error;
        accentColor = const Color(0xFFEF4444);
        icon = LucideIcons.alertCircle;
        defaultTitle = 'Error';
        break;
      case ToastType.warning:
        toastType = ToastificationType.warning;
        accentColor = const Color(0xFFF59E0B);
        icon = LucideIcons.alertTriangle;
        defaultTitle = 'Warning';
        break;
      case ToastType.info:
        toastType = ToastificationType.info;
        accentColor = const Color(0xFF3B82F6);
        icon = LucideIcons.info;
        defaultTitle = 'Notice';
        break;
    }

    final resolvedTitle = (source != null && source.trim().isNotEmpty)
        ? '${source.trim()} • ${title ?? defaultTitle}'
        : (title ?? defaultTitle);
    final cleanMessage = _formatMessage(message);

    toastification.show(
      context: context,
      type: toastType,
      style: ToastificationStyle.flatColored,
      autoCloseDuration: duration,
      alignment: Alignment.topRight,
      sizeConstraints: const BoxConstraints(minHeight: 52, maxWidth: 360),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      margin: const EdgeInsets.only(bottom: 8),
      title: Text(
        resolvedTitle,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(
          fontWeight: FontWeight.w700,
          fontSize: 13,
          color: isDark ? Colors.white : const Color(0xFF0F172A),
        ),
      ),
      description: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            cleanMessage,
            maxLines: 3,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontWeight: FontWeight.w500,
              fontSize: 12,
              height: 1.35,
              color: isDark ? Colors.white70 : const Color(0xFF475569),
            ),
          ),
          if (actionLabel != null && onAction != null) ...[
            const SizedBox(height: 6),
            InkWell(
              onTap: () {
                toastification.dismissAll(delayForAnimation: false);
                onAction();
              },
              borderRadius: BorderRadius.circular(6),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 2, horizontal: 4),
                child: Text(
                  actionLabel,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: accentColor,
                  ),
                ),
              ),
            ),
          ],
        ],
      ),
      icon: Icon(icon, color: accentColor, size: 19),
      primaryColor: accentColor,
      backgroundColor: isDark ? const Color(0xFF1E293B) : Colors.white,
      foregroundColor: isDark ? Colors.white : const Color(0xFF0F172A),
      borderRadius: BorderRadius.circular(12),
      borderSide: BorderSide(
        color: accentColor.withValues(alpha: isDark ? 0.35 : 0.25),
      ),
      boxShadow: [
        BoxShadow(
          color: Colors.black.withValues(alpha: isDark ? 0.35 : 0.08),
          blurRadius: 16,
          offset: const Offset(0, 6),
        ),
      ],
      showProgressBar: true,
      progressBarTheme: ProgressIndicatorThemeData(
        color: accentColor,
        linearTrackColor: accentColor.withValues(alpha: 0.12),
      ),
      closeButton: const ToastCloseButton(
        showType: CloseButtonShowType.onHover,
      ),
      pauseOnHover: true,
      dragToClose: true,
    );
  }

  static void success(
    BuildContext context,
    String message, {
    String? title,
    String? source,
    String? actionLabel,
    VoidCallback? onAction,
  }) =>
      show(
        context,
        message: message,
        title: title,
        source: source,
        actionLabel: actionLabel,
        onAction: onAction,
        type: ToastType.success,
      );

  static void error(
    BuildContext context,
    String message, {
    String? title,
    String? source,
  }) =>
      show(
        context,
        message: message,
        title: title,
        source: source,
        type: ToastType.error,
      );

  static void warning(
    BuildContext context,
    String message, {
    String? title,
    String? source,
  }) =>
      show(
        context,
        message: message,
        title: title,
        source: source,
        type: ToastType.warning,
      );

  static void info(
    BuildContext context,
    String message, {
    String? title,
    String? source,
    String? actionLabel,
    VoidCallback? onAction,
  }) =>
      show(
        context,
        message: message,
        title: title,
        source: source,
        actionLabel: actionLabel,
        onAction: onAction,
        type: ToastType.info,
      );
}
