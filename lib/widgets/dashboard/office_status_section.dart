import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../providers/activity_log_provider.dart';
import 'package:intl/intl.dart';

class OfficeStatusSection extends ConsumerStatefulWidget {
  const OfficeStatusSection({super.key});

  @override
  ConsumerState<OfficeStatusSection> createState() =>
      _OfficeStatusSectionState();
}

class _OfficeStatusSectionState extends ConsumerState<OfficeStatusSection> {
  bool _isHovered = false;

  String _getTimeAgo(DateTime date) {
    final diff = DateTime.now().difference(date);
    if (diff.inMinutes < 1) return 'Just now';
    if (diff.inMinutes < 60) return '${diff.inMinutes} mins ago';
    if (diff.inHours < 24) return '${diff.inHours} hours ago';
    return DateFormat('MMM d').format(date);
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final isDesktop = MediaQuery.of(context).size.width > 1000;
    final logs = ref.watch(activityLogProvider);

    String lastSync = 'Never';
    if (logs.isNotEmpty) {
      lastSync = _getTimeAgo(logs.first.timestamp);
    }

    return MouseRegion(
      onEnter: (_) { WidgetsBinding.instance.addPostFrameCallback((_) { if (mounted) setState(() => _isHovered = true); }); },
      onExit: (_) { WidgetsBinding.instance.addPostFrameCallback((_) { if (mounted) setState(() => _isHovered = false); }); },
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 250),
        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
        decoration: BoxDecoration(
          color: isDark ? const Color(0xFF1E293B) : Colors.white,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: _isHovered
                ? (isDark
                      ? Colors.white.withValues(alpha: 0.15)
                      : Colors.black.withValues(alpha: 0.15))
                : (isDark
                      ? Colors.white.withValues(alpha: 0.05)
                      : Colors.black.withValues(alpha: 0.05)),
          ),
          boxShadow: [
            if (_isHovered)
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.04),
                blurRadius: 12,
                offset: const Offset(0, 4),
              ),
          ],
        ),
        child: isDesktop
            ? Row(
                children: [
                  Expanded(
                    child: _buildStatusItem(
                      "Database",
                      "Online (SQLite)",
                      LucideIcons.database,
                      const Color(0xFF10B981),
                      isDark,
                    ),
                  ),
                  Expanded(
                    child: _buildStatusItem(
                      "Backup",
                      "Last night",
                      LucideIcons.cloudLightning,
                      const Color(0xFF3B82F6),
                      isDark,
                    ),
                  ),
                  Expanded(
                    child: _buildStatusItem(
                      "Version",
                      "v2.1.4 (Stable)",
                      LucideIcons.code2,
                      const Color(0xFF8B5CF6),
                      isDark,
                    ),
                  ),
                  Expanded(
                    child: _buildStatusItem(
                      "Last Sync",
                      lastSync,
                      LucideIcons.refreshCw,
                      const Color(0xFF10B981),
                      isDark,
                    ),
                  ),
                  Expanded(
                    child: _buildStatusItem(
                      "Storage",
                      "Healthy (42%)",
                      LucideIcons.hardDrive,
                      const Color(0xFF10B981),
                      isDark,
                    ),
                  ),
                ],
              )
            : Wrap(
                spacing: 24,
                runSpacing: 16,
                alignment: WrapAlignment.spaceBetween,
                children: [
                  _buildStatusItem(
                    "Database",
                    "Online (SQLite)",
                    LucideIcons.database,
                    const Color(0xFF10B981),
                    isDark,
                  ),
                  _buildStatusItem(
                    "Backup",
                    "Last night",
                    LucideIcons.cloudLightning,
                    const Color(0xFF3B82F6),
                    isDark,
                  ),
                  _buildStatusItem(
                    "Version",
                    "v2.1.4 (Stable)",
                    LucideIcons.code2,
                    const Color(0xFF8B5CF6),
                    isDark,
                  ),
                  _buildStatusItem(
                    "Last Sync",
                    lastSync,
                    LucideIcons.refreshCw,
                    const Color(0xFF10B981),
                    isDark,
                  ),
                  _buildStatusItem(
                    "Storage",
                    "Healthy (42%)",
                    LucideIcons.hardDrive,
                    const Color(0xFF10B981),
                    isDark,
                  ),
                ],
              ),
      ),
    );
  }

  Widget _buildStatusItem(
    String label,
    String value,
    IconData icon,
    Color color,
    bool isDark,
  ) {
    return Tooltip(
      message: "$label Status: $value",
      waitDuration: const Duration(milliseconds: 300),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 14, color: color),
          const SizedBox(width: 8),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                label,
                style: TextStyle(
                  fontSize: 10,
                  fontWeight: FontWeight.w600,
                  color: isDark ? Colors.white54 : const Color(0xFF64748B),
                ),
              ),
              Text(
                value,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: isDark ? Colors.white : const Color(0xFF1E293B),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
