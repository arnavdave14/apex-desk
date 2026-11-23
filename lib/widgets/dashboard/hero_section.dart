import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:intl/intl.dart';
import 'package:go_router/go_router.dart';
import '../../theme/app_colors.dart';
import '../../providers/profile_provider.dart';
import '../../providers/auth_provider.dart';
import '../../providers/attendance_provider.dart';
import '../../providers/impersonation_provider.dart';
import '../../services/api_config.dart';
import '../dashboard/dialogs/add_today_task_dialog.dart';
import 'quick_search_bar.dart';

/// Enterprise Employee Hero Section — Card #1 Redesign
///
/// Communicates:
/// 1. Who is logged in (Avatar, Name, Employee ID, Designation/Department)
/// 2. Contextual time-aware greeting (Good Morning/Afternoon/Evening ☀️/🌤️/🌙)
/// 3. Current formatted date & live work status pill (Working 🟢, On Break 🟡, Clocked Out 🔵)
/// 4. Global Command Search Palette (QuickSearchBar with Ctrl + K)
/// 5. Quick Action Chips (Add Task, Apply Leave, Attendance, My Projects)
class HeroSection extends ConsumerStatefulWidget {
  final TextEditingController searchController;
  final FocusNode searchFocusNode;
  final String searchQuery;
  final ValueChanged<String> onSearchChanged;
  final VoidCallback onSearchClear;
  final List<Map<String, dynamic>> searchItems;

  const HeroSection({
    super.key,
    required this.searchController,
    required this.searchFocusNode,
    required this.searchQuery,
    required this.onSearchChanged,
    required this.onSearchClear,
    required this.searchItems,
  });

  @override
  ConsumerState<HeroSection> createState() => _HeroSectionState();
}

class _HeroSectionState extends ConsumerState<HeroSection>
    with TickerProviderStateMixin {
  late final AnimationController _entranceCtrl;
  late final Animation<double> _entranceFade;
  late final Animation<Offset> _entranceSlide;

  late final AnimationController _avatarCtrl;
  late final Animation<double> _avatarFade;
  late final Animation<double> _avatarScale;

  @override
  void initState() {
    super.initState();

    // ── Entrance Animation (400ms easeOutCubic) ─────────────────────────────
    _entranceCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 400),
    );
    _entranceFade = CurvedAnimation(
      parent: _entranceCtrl,
      curve: Curves.easeOutCubic,
    );
    _entranceSlide = Tween<Offset>(
      begin: const Offset(0, -0.04),
      end: Offset.zero,
    ).animate(_entranceFade);

    // ── Avatar & Greeting Animation (500ms easeOutQuad) ─────────────────────
    _avatarCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 500),
    );
    _avatarFade = CurvedAnimation(
      parent: _avatarCtrl,
      curve: Curves.easeOutQuad,
    );
    _avatarScale = Tween<double>(begin: 0.95, end: 1.0).animate(_avatarFade);

    _entranceCtrl.forward();
    _avatarCtrl.forward();
  }

  @override
  void dispose() {
    _entranceCtrl.dispose();
    _avatarCtrl.dispose();
    super.dispose();
  }

  String _getGreeting() {
    final hour = DateTime.now().hour;
    if (hour < 12) return 'Good Morning';
    if (hour < 17) return 'Good Afternoon';
    return 'Good Evening';
  }

  String _getGreetingEmoji() {
    final hour = DateTime.now().hour;
    if (hour < 12) return '☀️';
    if (hour < 17) return '🌤️';
    return '🌙';
  }

  String _getInitials(String name) {
    if (name.trim().isEmpty) return 'EM';
    final parts = name.trim().split(RegExp(r'\s+'));
    if (parts.length == 1) {
      return parts[0].substring(0, parts[0].length.clamp(1, 2)).toUpperCase();
    }
    return '${parts[0][0]}${parts[1][0]}'.toUpperCase();
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final impersonation = ref.watch(impersonationProvider);
    final userModel = ref.watch(currentUserProvider).value;
    final profile = ref.watch(profileProvider);
    final attendance = ref.watch(attendanceProvider);

    // 1. Resolve Name (Impersonated > currentUserProvider > profileProvider > 'Employee')
    final empName = impersonation.isImpersonating
        ? (impersonation.impersonatedEmployeeName ?? 'Employee')
        : ((userModel != null && userModel.name.trim().isNotEmpty)
            ? userModel.name.trim()
            : (profile.name.trim().isNotEmpty
                ? profile.name.trim()
                : 'Employee'));

    // 2. Resolve Role / Designation
    final empRole = (userModel != null &&
            userModel.designation != null &&
            userModel.designation!.trim().isNotEmpty)
        ? userModel.designation!.trim()
        : ((userModel != null && userModel.role.trim().isNotEmpty)
            ? userModel.role.trim()
            : (profile.position.trim().isNotEmpty
                ? profile.position.trim()
                : 'Staff'));

    // 3. Resolve Department
    final empDept = (userModel != null &&
            userModel.department != null &&
            userModel.department!.trim().isNotEmpty)
        ? userModel.department!.trim()
        : (profile.department.trim().isNotEmpty
            ? profile.department.trim()
            : 'General');

    // 4. Resolve Employee ID
    final empId = impersonation.isImpersonating
        ? (impersonation.impersonatedEmployeeId ?? '')
        : ((userModel != null &&
                userModel.employeeId != null &&
                userModel.employeeId!.trim().isNotEmpty)
            ? userModel.employeeId!.trim()
            : (profile.employeeId.trim().isNotEmpty
                ? profile.employeeId.trim()
                : ''));

    // 5. Resolve Avatar URL
    final avatarUrl = (userModel != null &&
            userModel.profileImageUrl != null &&
            userModel.profileImageUrl!.trim().isNotEmpty)
        ? userModel.profileImageUrl!.trim()
        : ((profile.imagePath != null && profile.imagePath!.trim().isNotEmpty)
            ? profile.imagePath!.trim()
            : null);

    // Date
    final formattedDate =
        DateFormat('EEEE, MMMM d, yyyy').format(DateTime.now());

    // Work Status Determination
    String statusLabel = 'Not Started';
    Color statusColor = const Color(0xFF94A3B8);
    String statusEmoji = '⚪';

    if (attendance.clockOutTime != null) {
      statusLabel = 'Clocked Out';
      statusColor = const Color(0xFF6366F1);
      statusEmoji = '🔵';
    } else if (attendance.isOnBreak) {
      statusLabel = 'On Break';
      statusColor = const Color(0xFFF59E0B);
      statusEmoji = '🟡';
    } else if (attendance.clockInTime != null) {
      statusLabel = 'Working';
      statusColor = const Color(0xFF10B981);
      statusEmoji = '🟢';
    }

    return FadeTransition(
      opacity: _entranceFade,
      child: SlideTransition(
        position: _entranceSlide,
        child: LayoutBuilder(
          builder: (context, constraints) {
            final isDesktop = constraints.maxWidth > 900;

            return ClipRRect(
              borderRadius: BorderRadius.circular(24),
              child: BackdropFilter(
                filter: ImageFilter.blur(sigmaX: 18, sigmaY: 18),
                child: Container(
                  width: double.infinity,
                  decoration: BoxDecoration(
                    color: isDark
                        ? const Color(0xFF10172A).withValues(alpha: 0.80)
                        : Colors.white.withValues(alpha: 0.88),
                    borderRadius: BorderRadius.circular(24),
                    border: Border.all(
                      color: isDark
                          ? Colors.white.withValues(alpha: 0.12)
                          : const Color(0xFFCBD5E1).withValues(alpha: 0.65),
                      width: 1.2,
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: (isDark ? Colors.black : const Color(0xFF64748B))
                            .withValues(alpha: isDark ? 0.35 : 0.08),
                        blurRadius: 28,
                        offset: const Offset(0, 10),
                      ),
                      BoxShadow(
                        color: const Color(0xFF6366F1).withValues(alpha: isDark ? 0.08 : 0.04),
                        blurRadius: 40,
                        offset: const Offset(0, 16),
                      ),
                    ],
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // Google Aurora 5-Color Gradient Top Accent Ribbon
                      Container(
                        height: 3.5,
                        width: double.infinity,
                        decoration: const BoxDecoration(
                          gradient: LinearGradient(
                            colors: [
                              Color(0xFF3B82F6),
                              Color(0xFF6366F1),
                              Color(0xFF8B5CF6),
                              Color(0xFFEC4899),
                              Color(0xFF10B981),
                            ],
                          ),
                        ),
                      ),
                      Padding(
                        padding: EdgeInsets.all(isDesktop ? 26.0 : 18.0),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                  // ── Top Header Tier: Identity + Status Pill ───────────────
                  if (isDesktop)
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: [
                        // Left: Avatar + Greeting + Role
                        Expanded(
                          child: ScaleTransition(
                            scale: _avatarScale,
                            child: FadeTransition(
                              opacity: _avatarFade,
                              child: Row(
                                children: [
                                  _buildAvatar(avatarUrl, empName, isDark),
                                  const SizedBox(width: 16),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Row(
                                          children: [
                                            Text(
                                              '${_getGreeting()}, $empName',
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: TextStyle(
                                                fontSize: 22,
                                                fontWeight: FontWeight.w800,
                                                color: isDark
                                                    ? Colors.white
                                                    : const Color(0xFF1E293B),
                                                letterSpacing: -0.4,
                                              ),
                                            ),
                                            const SizedBox(width: 8),
                                            Text(
                                              _getGreetingEmoji(),
                                              style: const TextStyle(
                                                fontSize: 20,
                                              ),
                                            ),
                                          ],
                                        ),
                                        const SizedBox(height: 4),
                                        Text(
                                          '$empRole • $empDept${empId.isNotEmpty ? " • ID: $empId" : ""}',
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: TextStyle(
                                            fontSize: 13,
                                            fontWeight: FontWeight.w500,
                                            color: isDark
                                                ? AppColors.textSecondaryDark
                                                : AppColors.textSecondaryLight,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 16),

                        // Right: Formatted Date & Status Pill
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: [
                            _buildStatusPill(
                              statusLabel,
                              statusColor,
                              statusEmoji,
                              isDark,
                            ),
                            const SizedBox(height: 6),
                            Text(
                              formattedDate,
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                                color: isDark
                                    ? AppColors.textSecondaryDark
                                    : AppColors.textSecondaryLight,
                              ),
                            ),
                          ],
                        ),
                      ],
                    )
                  else
                    // Mobile / Narrow Viewport Staggered Layout
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            _buildAvatar(avatarUrl, empName, isDark),
                            const SizedBox(width: 14),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    '${_getGreeting()}, $empName ${_getGreetingEmoji()}',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontSize: 18,
                                      fontWeight: FontWeight.w800,
                                      color: isDark
                                          ? Colors.white
                                          : const Color(0xFF1E293B),
                                    ),
                                  ),
                                  const SizedBox(height: 3),
                                  Text(
                                    '$empRole • $empDept',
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
                          ],
                        ),
                        const SizedBox(height: 14),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(
                              formattedDate,
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                                color: isDark
                                    ? AppColors.textSecondaryDark
                                    : AppColors.textSecondaryLight,
                              ),
                            ),
                            _buildStatusPill(
                              statusLabel,
                              statusColor,
                              statusEmoji,
                              isDark,
                            ),
                          ],
                        ),
                      ],
                    ),

                  const SizedBox(height: 22),

                  // ── Middle Tier: Command Palette Search Bar ─────────────────
                  Center(
                    child: QuickSearchBar(
                      searchController: widget.searchController,
                      searchFocusNode: widget.searchFocusNode,
                      searchQuery: widget.searchQuery,
                      onChanged: widget.onSearchChanged,
                      onClear: widget.onSearchClear,
                      searchItems: widget.searchItems,
                      dropdownOutsideBanner: true,
                    ),
                  ),

                  const SizedBox(height: 20),

                  // ── Bottom Tier: Quick Action Chips ─────────────────────────
                  if (isDesktop)
                    Row(
                      children: [
                        Expanded(
                          child: _HeroActionChip(
                            icon: LucideIcons.checkSquare,
                            label: 'Add Rock',
                            color: const Color(0xFF6366F1),
                            isDark: isDark,
                            onTap: () {
                              final isEmployee =
                                  impersonation.isImpersonating ||
                                      (userModel?.role ?? '').toUpperCase() !=
                                          'ADMIN';
                              showAddTodayTaskDialog(context,
                                  isEmployeeMode: isEmployee);
                            },
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: _HeroActionChip(
                            icon: LucideIcons.calendarOff,
                            label: 'Apply Leave',
                            color: const Color(0xFFF59E0B),
                            isDark: isDark,
                            onTap: () => context.go('/employee/leave'),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: _HeroActionChip(
                            icon: LucideIcons.clock,
                            label: 'Attendance',
                            color: const Color(0xFF10B981),
                            isDark: isDark,
                            onTap: () => context.go('/employee/attendance'),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: _HeroActionChip(
                            icon: LucideIcons.briefcase,
                            label: 'My Projects',
                            color: const Color(0xFF8B5CF6),
                            isDark: isDark,
                            onTap: () => context.go('/employee/projects'),
                          ),
                        ),
                      ],
                    )
                  else
                    Wrap(
                      spacing: 10,
                      runSpacing: 10,
                      children: [
                        _HeroActionChip(
                          icon: LucideIcons.checkSquare,
                          label: 'Add Rock',
                          color: const Color(0xFF6366F1),
                          isDark: isDark,
                          onTap: () {
                            final isEmployee = impersonation.isImpersonating ||
                                (userModel?.role ?? '').toUpperCase() !=
                                    'ADMIN';
                            showAddTodayTaskDialog(context,
                                isEmployeeMode: isEmployee);
                          },
                        ),
                        _HeroActionChip(
                          icon: LucideIcons.calendarOff,
                          label: 'Apply Leave',
                          color: const Color(0xFFF59E0B),
                          isDark: isDark,
                          onTap: () => context.go('/employee/leave'),
                        ),
                        _HeroActionChip(
                          icon: LucideIcons.clock,
                          label: 'Attendance',
                          color: const Color(0xFF10B981),
                          isDark: isDark,
                          onTap: () => context.go('/employee/attendance'),
                        ),
                        _HeroActionChip(
                          icon: LucideIcons.briefcase,
                          label: 'My Projects',
                          color: const Color(0xFF8B5CF6),
                          isDark: isDark,
                          onTap: () => context.go('/employee/projects'),
                        ),
                      ],
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    ),
  );
},
),
),
);
}

  Widget _buildAvatar(String? url, String name, bool isDark) {
    final initials = _getInitials(name);

    Widget buildInitialsFallback() => Container(
          width: 48,
          height: 48,
          color: isDark ? const Color(0xFF1E293B) : Colors.white,
          alignment: Alignment.center,
          child: Text(
            initials,
            style: const TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.bold,
              color: AppColors.primary,
            ),
          ),
        );

    return Container(
      width: 52,
      height: 52,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: AppColors.primaryGradient,
        boxShadow: [
          BoxShadow(
            color: AppColors.primary.withValues(alpha: 0.3),
            blurRadius: 10,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Padding(
        padding: const EdgeInsets.all(2),
        child: ClipOval(
          child: (url != null && url.isNotEmpty)
              ? Image.network(
                  url.startsWith('http') ? url : '${ApiConfig.baseUrl}$url',
                  width: 48,
                  height: 48,
                  fit: BoxFit.cover,
                  errorBuilder: (context, error, stackTrace) =>
                      buildInitialsFallback(),
                  loadingBuilder: (context, child, loadingProgress) {
                    if (loadingProgress == null) return child;
                    return buildInitialsFallback();
                  },
                )
              : buildInitialsFallback(),
        ),
      ),
    );
  }

  Widget _buildStatusPill(
    String label,
    Color color,
    String emoji,
    bool isDark,
  ) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(
        color: color.withValues(alpha: isDark ? 0.16 : 0.10),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: color.withValues(alpha: 0.35),
          width: 1.2,
        ),
        boxShadow: [
          BoxShadow(
            color: color.withValues(alpha: 0.15),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 7,
            height: 7,
            decoration: BoxDecoration(
              color: color,
              shape: BoxShape.circle,
              boxShadow: [
                BoxShadow(
                  color: color.withValues(alpha: 0.7),
                  blurRadius: 4,
                  spreadRadius: 1,
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Text(
            label,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w800,
              color: color,
              letterSpacing: -0.1,
            ),
          ),
        ],
      ),
    );
  }
}

/// Interactive Quick Action Chip with smooth hover scale
class _HeroActionChip extends StatefulWidget {
  final IconData icon;
  final String label;
  final Color color;
  final bool isDark;
  final VoidCallback onTap;

  const _HeroActionChip({
    required this.icon,
    required this.label,
    required this.color,
    required this.isDark,
    required this.onTap,
  });

  @override
  State<_HeroActionChip> createState() => _HeroActionChipState();
}

class _HeroActionChipState extends State<_HeroActionChip> {
  bool _isHovered = false;
  bool _isPressed = false;

  @override
  Widget build(BuildContext context) {
    final scale = _isPressed ? 0.98 : (_isHovered ? 1.01 : 1.0);

    return MouseRegion(
      onEnter: (_) {
        if (!_isHovered) setState(() => _isHovered = true);
      },
      onExit: (_) {
        if (_isHovered) {
          setState(() {
            _isHovered = false;
            _isPressed = false;
          });
        }
      },
      cursor: SystemMouseCursors.click,
      child: Listener(
        onPointerDown: (_) => setState(() => _isPressed = true),
        onPointerUp: (_) => setState(() => _isPressed = false),
        onPointerCancel: (_) => setState(() => _isPressed = false),
        child: GestureDetector(
          onTap: widget.onTap,
          child: AnimatedScale(
            scale: scale,
            duration: const Duration(milliseconds: 160),
            curve: Curves.easeOutCubic,
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 180),
              curve: Curves.easeOutCubic,
              height: 46,
              padding: const EdgeInsets.symmetric(horizontal: 16),
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: _isHovered
                      ? (widget.isDark
                          ? [const Color(0xFF24334A), const Color(0xFF1E293B)]
                          : [const Color(0xFFF8FAFC), Colors.white])
                      : (widget.isDark
                          ? [const Color(0xFF1E293B), const Color(0xFF162032)]
                          : [Colors.white, const Color(0xFFFAFAFE)]),
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(
                  color: _isHovered
                      ? widget.color.withValues(alpha: widget.isDark ? 0.60 : 0.45)
                      : (widget.isDark
                          ? Colors.white.withValues(alpha: 0.10)
                          : const Color(0xFFE2E8F0)),
                  width: _isHovered ? 1.4 : 1.1,
                ),
                boxShadow: [
                  if (_isHovered)
                    BoxShadow(
                      color: widget.color.withValues(alpha: widget.isDark ? 0.25 : 0.14),
                      blurRadius: 14,
                      offset: const Offset(0, 4),
                    )
                  else
                    BoxShadow(
                      color: Colors.black.withValues(alpha: widget.isDark ? 0.12 : 0.03),
                      blurRadius: 4,
                      offset: const Offset(0, 1),
                    ),
                ],
              ),
              child: Row(
                mainAxisSize: MainAxisSize.max,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Container(
                    width: 26,
                    height: 26,
                    decoration: BoxDecoration(
                      color: widget.color.withValues(alpha: widget.isDark ? 0.22 : 0.12),
                      borderRadius: BorderRadius.circular(7),
                    ),
                    child: Icon(
                      widget.icon,
                      size: 14,
                      color: widget.color,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Flexible(
                    child: Text(
                      widget.label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        color: _isHovered
                            ? widget.color
                            : (widget.isDark ? Colors.white : const Color(0xFF1E293B)),
                        letterSpacing: -0.2,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
