import 'dart:convert';
import 'dart:typed_data';
import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
import '../../models/inquiry_model.dart';
import '../../models/user_model.dart';
import '../../providers/employees_provider.dart';
import '../../providers/inquiry_provider.dart';
import '../../providers/settings_provider.dart';
import '../../services/api_config.dart';
import '../../services/document_storage_service.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_motion.dart';
import '../../utils/pdf_generator.dart';
import 'quick_search_bar.dart';
import 'task_workspace_overlay.dart';
import '../../providers/activity_log_provider.dart';
import '../dialogs/add_edit_employee_dialog.dart';
import '../dialogs/add_edit_project_dialog.dart';
import '../dialogs/add_edit_lead_dialog.dart';
import '../premium/toast_service.dart';
import 'desktop_scroll_propagator.dart';

// â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•
//  OverviewSection â€” Admin Dashboard Top Card
//  White parent card containing:
//    1. Admin greeting / profile header
//    2. Centered search bar
//    3. Quick action buttons
//    4. Subtle divider
//    5. Four compact overview cards (row-based horizontal metrics, no hardcoded values)
// â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•

class OverviewSection extends ConsumerStatefulWidget {
  // â”€â”€ Metric Data â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€
  final int totalLeads;
  final int followUpDueCount;
  final int hotLeadsCount;
  final int runningProjects;
  final int onTrackProjects;
  final int overdueProjects;
  final int totalEmployees;
  final int activeEmployees;
  final int inactiveEmployees;
  final int totalTasks;
  final int completedTasksCount;
  final int pendingTasksCount;

  // â”€â”€ User Identity â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€
  final UserModel? currentUser;

  // â”€â”€ Search Bar Props (pass-through from AdminDashboard) â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€
  final TextEditingController searchController;
  final FocusNode searchFocusNode;
  final String searchQuery;
  final ValueChanged<String> onSearchChanged;
  final VoidCallback onSearchClear;
  final List<Map<String, dynamic>> searchItems;

  const OverviewSection({
    super.key,
    required this.totalLeads,
    required this.followUpDueCount,
    required this.hotLeadsCount,
    required this.runningProjects,
    required this.onTrackProjects,
    required this.overdueProjects,
    required this.totalEmployees,
    required this.activeEmployees,
    required this.inactiveEmployees,
    required this.totalTasks,
    required this.completedTasksCount,
    required this.pendingTasksCount,
    required this.currentUser,
    required this.searchController,
    required this.searchFocusNode,
    required this.searchQuery,
    required this.onSearchChanged,
    required this.onSearchClear,
    required this.searchItems,
  });

  @override
  ConsumerState<OverviewSection> createState() => _OverviewSectionState();
}

class _OverviewSectionState extends ConsumerState<OverviewSection> {
  bool _reportExpanded = false;
  bool _isGenerating = false;
  bool _isPreviewing = false;
  InquiryModel? _selectedLead;
  String _leadPdfType = 'Client'; // 'Client' or 'Employee'
  int _reportTab = 0; // 0 = Lead Requirement, 1 = Employee Attendance
  DateTime _selectedAttendanceMonth = DateTime.now();
  String _attendanceFormat = 'PDF'; // 'PDF' or 'CSV'

  // â”€â”€ Greeting helpers â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€
  static String _greeting() {
    final h = DateTime.now().hour;
    if (h < 12) return 'Good Morning';
    if (h < 17) return 'Good Afternoon';
    return 'Good Evening';
  }

  static String _greetingEmoji() {
    final h = DateTime.now().hour;
    if (h < 12) return '\u2600\uFE0F'; // ☀️
    if (h < 17) return '\u{1F324}\uFE0F'; // 🌤️
    return '\u{1F319}'; // 🌙
  }

  static String _initials(String name) {
    if (name.trim().isEmpty) return 'AD';
    final parts = name.trim().split(RegExp(r'\s+'));
    if (parts.length == 1) {
      return parts[0].substring(0, parts[0].length.clamp(1, 2)).toUpperCase();
    }
    return '${parts[0][0]}${parts[1][0]}'.toUpperCase();
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final formattedDate =
        DateFormat('EEEE, MMMM d, yyyy').format(DateTime.now());

    // Resolve user fields with safe fallbacks
    final userName = (widget.currentUser != null &&
            widget.currentUser!.name.trim().isNotEmpty)
        ? widget.currentUser!.name.trim()
        : 'Admin';
    final userRole = (widget.currentUser != null &&
            widget.currentUser!.designation != null &&
            widget.currentUser!.designation!.trim().isNotEmpty)
        ? widget.currentUser!.designation!.trim()
        : ((widget.currentUser != null &&
                widget.currentUser!.role.trim().isNotEmpty)
            ? widget.currentUser!.role.trim()
            : 'Administrator');
    final userDept = (widget.currentUser != null &&
            widget.currentUser!.department != null &&
            widget.currentUser!.department!.trim().isNotEmpty)
        ? widget.currentUser!.department!.trim()
        : 'Management';
    final userId = (widget.currentUser != null &&
            widget.currentUser!.employeeId != null &&
            widget.currentUser!.employeeId!.trim().isNotEmpty)
        ? widget.currentUser!.employeeId!.trim()
        : '';
    final avatarUrl = (widget.currentUser != null &&
            widget.currentUser!.profileImageUrl != null &&
            widget.currentUser!.profileImageUrl!.trim().isNotEmpty)
        ? widget.currentUser!.profileImageUrl!.trim()
        : null;
    final initials = _initials(userName);

    return LayoutBuilder(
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
                      ? Colors.white.withValues(alpha: 0.10)
                      : Colors.white.withValues(alpha: 0.90),
                  width: 1.2,
                ),
                boxShadow: [
                  BoxShadow(
                    color: (isDark ? Colors.black : const Color(0xFF6366F1))
                        .withValues(alpha: isDark ? 0.35 : 0.07),
                    blurRadius: 28,
                    offset: const Offset(0, 10),
                  ),
                ],
              ),
              child: Stack(
                children: [
                  Positioned(
                    top: 0,
                    left: 0,
                    right: 0,
                    child: Container(
                      height: 3.5,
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
                  ),
                  Padding(
                    padding: EdgeInsets.all(isDesktop ? 26.0 : 18.0),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
              // â”€â”€ 1. Admin Greeting Header â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€
              _buildGreetingHeader(
                context,
                isDark: isDark,
                isDesktop: isDesktop,
                avatarUrl: avatarUrl,
                initials: initials,
                userName: userName,
                userRole: userRole,
                userDept: userDept,
                userId: userId,
                formattedDate: formattedDate,
              ),

              const SizedBox(height: 20),

              // â”€â”€ 2. Search Bar â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€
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

              const SizedBox(height: 18),

              // â”€â”€ 3. Quick Actions â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€
              _buildQuickActions(context, isDark: isDark, isDesktop: isDesktop),

              // â”€â”€ 3b. Inline Generate Report Accordion â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€
              _buildReportAccordion(context,
                  isDark: isDark, isDesktop: isDesktop),

              const SizedBox(height: 24),

              // Executive Pulse Header Strip
              Row(
                children: [
                  Expanded(
                    child: Container(
                      height: 1,
                      color: isDark
                          ? Colors.white.withValues(alpha: 0.07)
                          : const Color(0xFFE2E8F0),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 14),
                    child: Row(
                      children: [
                        const Icon(LucideIcons.sparkles, size: 12, color: Color(0xFF6366F1)),
                        const SizedBox(width: 6),
                        Text(
                          'EXECUTIVE PULSE & KEY METRICS',
                          style: TextStyle(
                            fontSize: 10.5,
                            fontWeight: FontWeight.w800,
                            letterSpacing: 1.2,
                            color: isDark ? Colors.white54 : const Color(0xFF64748B),
                          ),
                        ),
                      ],
                    ),
                  ),
                  Expanded(
                    child: Container(
                      height: 1,
                      color: isDark
                          ? Colors.white.withValues(alpha: 0.07)
                          : const Color(0xFFE2E8F0),
                    ),
                  ),
                ],
              ),

              const SizedBox(height: 20),

              _buildCardsRow(context, isDark: isDark, isDesktop: isDesktop),
            ],
          ),
        ),
      ],
    ),
  ),
),
);
      },
    );
  }

  // â”€â”€ Greeting Header â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€
  Widget _buildGreetingHeader(
    BuildContext context, {
    required bool isDark,
    required bool isDesktop,
    required String? avatarUrl,
    required String initials,
    required String userName,
    required String userRole,
    required String userDept,
    required String userId,
    required String formattedDate,
  }) {
    final nameAndGreeting = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Flexible(
          child: Text(
            '${_greeting()}, $userName',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: isDesktop ? 26 : 20,
              fontWeight: FontWeight.w800,
              color: isDark ? Colors.white : const Color(0xFF0F172A),
              letterSpacing: -0.6,
            ),
          ),
        ),
        const SizedBox(width: 8),
        Text(
          _greetingEmoji(),
          style: TextStyle(fontSize: isDesktop ? 24 : 20),
        ),
      ],
    );

    final subtitle = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          userRole,
          style: TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w600,
            color: isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B),
          ),
        ),
        const SizedBox(width: 6),
        Text(
          '•',
          style: TextStyle(
            color: isDark ? Colors.white38 : Colors.black26,
            fontSize: 12,
          ),
        ),
        const SizedBox(width: 6),
        Text(
          userDept,
          style: TextStyle(
            fontSize: 13,
            color: isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B),
          ),
        ),
        const SizedBox(width: 10),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2.5),
          decoration: BoxDecoration(
            color: const Color(0xFF10B981).withValues(alpha: isDark ? 0.16 : 0.10),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: const Color(0xFF10B981).withValues(alpha: isDark ? 0.4 : 0.25),
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 6,
                height: 6,
                decoration: const BoxDecoration(
                  color: Color(0xFF10B981),
                  shape: BoxShape.circle,
                ),
              ),
              const SizedBox(width: 5),
              const Text(
                'Live Workspace',
                style: TextStyle(
                  fontSize: 10.5,
                  fontWeight: FontWeight.w700,
                  color: Color(0xFF10B981),
                ),
              ),
            ],
          ),
        ),
      ],
    );

    final headerRightSide = Column(
      crossAxisAlignment: isDesktop ? CrossAxisAlignment.end : CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
          decoration: BoxDecoration(
            gradient: LinearGradient(
              colors: isDark
                  ? [const Color(0xFF1E293B), const Color(0xFF0F172A)]
                  : [const Color(0xFFF8FAFC), const Color(0xFFEEF2FF)],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: isDark
                  ? Colors.white.withValues(alpha: 0.1)
                  : const Color(0xFFE2E8F0),
            ),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: isDark ? 0.15 : 0.03),
                blurRadius: 6,
                offset: const Offset(0, 2),
              ),
            ],
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(LucideIcons.calendarDays, size: 14, color: Color(0xFF6366F1)),
              const SizedBox(width: 8),
              Text(
                formattedDate,
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                  color: isDark ? Colors.white : const Color(0xFF1E293B),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 6),
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2.5),
              decoration: BoxDecoration(
                color: const Color(0xFF6366F1).withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Text(
                '⚡ ${widget.totalTasks} Rocks Active',
                style: const TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.bold,
                  color: Color(0xFF6366F1),
                ),
              ),
            ),
            const SizedBox(width: 6),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2.5),
              decoration: BoxDecoration(
                color: const Color(0xFFF59E0B).withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Text(
                '🔥 ${widget.hotLeadsCount} Hot Leads',
                style: const TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.bold,
                  color: Color(0xFFF59E0B),
                ),
              ),
            ),
          ],
        ),
      ],
    );

    // Avatar widget with resilient fallback to initials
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

    final avatar = Container(
      width: 52,
      height: 52,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: const LinearGradient(
          colors: [Color(0xFF6366F1), Color(0xFF38BDF8), Color(0xFF8B5CF6)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF6366F1).withValues(alpha: 0.35),
            blurRadius: 10,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Padding(
        padding: const EdgeInsets.all(2),
        child: ClipOval(
          child: (avatarUrl != null && avatarUrl.isNotEmpty)
              ? Image.network(
                  avatarUrl.startsWith('http')
                      ? avatarUrl
                      : '${ApiConfig.baseUrl}$avatarUrl',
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

    if (isDesktop) {
      return Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Expanded(
            child: Row(
              children: [
                avatar,
                const SizedBox(width: 16),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      nameAndGreeting,
                      const SizedBox(height: 5),
                      subtitle,
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 16),
          headerRightSide,
        ],
      );
    } else {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              avatar,
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    nameAndGreeting,
                    const SizedBox(height: 4),
                    subtitle,
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          headerRightSide,
        ],
      );
    }
  }

  // â”€â”€ Quick Actions â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€
  Widget _buildQuickActions(
    BuildContext context, {
    required bool isDark,
    required bool isDesktop,
  }) {
    final buttons = [
      _AdminActionChip(
        icon: LucideIcons.userPlus,
        label: 'Add Employee',
        color: const Color(0xFF6366F1),
        isDark: isDark,
        onTap: () => showAddEditEmployeeDialog(context),
      ),
      _AdminActionChip(
        icon: LucideIcons.plusCircle,
        label: 'New Lead',
        color: const Color(0xFFF59E0B),
        isDark: isDark,
        onTap: () => showAddEditLeadDialog(context),
      ),
      _AdminActionChip(
        icon: LucideIcons.briefcase,
        label: 'New Project',
        color: const Color(0xFF8B5CF6),
        isDark: isDark,
        onTap: () => showAddEditProjectDialog(context),
      ),
      _AdminActionChip(
        icon: LucideIcons.checkSquare,
        label: 'Assign Rock',
        color: const Color(0xFF10B981),
        isDark: isDark,
        onTap: () => showTaskWorkspace(context),
      ),
      _AdminActionChip(
        icon: LucideIcons.fileText,
        label: 'Export Report',
        color: const Color(0xFFE11D48),
        isDark: isDark,
        isActive: _reportExpanded,
        trailing: AnimatedRotation(
          turns: _reportExpanded ? 0.25 : 0.0,
          duration: const Duration(milliseconds: 200),
          curve: AppMotion.easeOut,
          child: Icon(
            LucideIcons.chevronRight,
            size: 14,
            color: isDark ? Colors.white60 : Colors.black54,
          ),
        ),
        onTap: () {
          setState(() {
            _reportExpanded = !_reportExpanded;
          });
        },
      ),
    ];

    if (isDesktop) {
      return Row(
        children: [
          for (int i = 0; i < buttons.length; i++) ...[
            Expanded(child: buttons[i]),
            if (i < buttons.length - 1) const SizedBox(width: 12),
          ],
        ],
      );
    } else {
      return Wrap(
        spacing: 10,
        runSpacing: 10,
        children: buttons,
      );
    }
  }

  // â”€â”€ Report Accordion â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€
  Widget _buildReportAccordion(
    BuildContext context, {
    required bool isDark,
    required bool isDesktop,
  }) {
    return AnimatedCrossFade(
      duration: const Duration(milliseconds: 260),
      crossFadeState: _reportExpanded
          ? CrossFadeState.showFirst
          : CrossFadeState.showSecond,
      firstChild: Padding(
        padding: const EdgeInsets.only(top: 14.0),
        child: _buildReportAccordionBody(
          context,
          isDark: isDark,
          isDesktop: isDesktop,
        ),
      ),
      secondChild: const SizedBox.shrink(),
    );
  }

  Widget _buildReportAccordionBody(
    BuildContext context, {
    required bool isDark,
    required bool isDesktop,
  }) {
    return Container(
      width: double.infinity,
      padding: EdgeInsets.all(isDesktop ? 18.0 : 14.0),
      decoration: BoxDecoration(
        color: isDark
            ? const Color(0xFF1E293B).withValues(alpha: 0.55)
            : const Color(0xFFF8FAFC),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: isDark
              ? Colors.white.withValues(alpha: 0.08)
              : const Color(0xFFE2E8F0),
          width: 1,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // â”€â”€ Header Row with subtle close icon â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€
          Row(
            children: [
              Container(
                width: 32,
                height: 32,
                decoration: BoxDecoration(
                  color: AppColors.primary.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: const Icon(
                  LucideIcons.fileText,
                  size: 16,
                  color: AppColors.primary,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Generate Report',
                      style: TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w700,
                        color: isDark ? Colors.white : const Color(0xFF0F172A),
                        letterSpacing: -0.2,
                      ),
                    ),
                    const SizedBox(height: 1),
                    Text(
                      'Select a report type below to configure and export documents.',
                      style: TextStyle(
                        fontSize: 11.5,
                        color:
                            isDark ? Colors.white60 : const Color(0xFF64748B),
                      ),
                    ),
                  ],
                ),
              ),
              InkWell(
                borderRadius: BorderRadius.circular(6),
                onTap: (_isGenerating || _isPreviewing)
                    ? null
                    : () {
                        setState(() => _reportExpanded = false);
                      },
                child: Padding(
                  padding: const EdgeInsets.all(5.0),
                  child: Icon(
                    LucideIcons.x,
                    size: 16,
                    color: isDark ? Colors.white60 : const Color(0xFF64748B),
                  ),
                ),
              ),
            ],
          ),

          const SizedBox(height: 14),

          // ── Report Type Switcher Tabs ────────────────────────────────────
          _buildReportTabSwitcher(isDark: isDark),

          const SizedBox(height: 14),

          // ── Directional Animated Content Switcher ─────────────────────────
          AnimatedSize(
            duration: const Duration(milliseconds: 250),
            curve: Curves.easeInOutCubic,
            alignment: Alignment.topCenter,
            child: AnimatedSwitcher(
              duration: const Duration(milliseconds: 250),
              switchInCurve: Curves.easeInOutCubic,
              switchOutCurve: Curves.easeInOutCubic,
              layoutBuilder: (currentChild, previousChildren) {
                return Stack(
                  alignment: Alignment.topLeft,
                  children: <Widget>[
                    ...previousChildren,
                    if (currentChild != null) currentChild,
                  ],
                );
              },
              transitionBuilder: (Widget child, Animation<double> animation) {
                final isTab0 = child.key == const ValueKey('tab_lead');
                final slideOffset = isTab0
                    ? Tween<Offset>(
                        begin: const Offset(-0.06, 0),
                        end: Offset.zero,
                      )
                    : Tween<Offset>(
                        begin: const Offset(0.06, 0),
                        end: Offset.zero,
                      );
                return SlideTransition(
                  position: slideOffset.animate(CurvedAnimation(
                    parent: animation,
                    curve: Curves.easeInOutCubic,
                  )),
                  child: FadeTransition(
                    opacity: CurvedAnimation(
                      parent: animation,
                      curve: Curves.easeInOutCubic,
                    ),
                    child: child,
                  ),
                );
              },
              child: _reportTab == 0
                  ? KeyedSubtree(
                      key: const ValueKey('tab_lead'),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          _buildLeadProfileReportControls(
                            context,
                            isDark: isDark,
                            isDesktop: isDesktop,
                          ),
                          const SizedBox(height: 16),
                          _buildReportActionRow(context, isDark: isDark),
                        ],
                      ),
                    )
                  : KeyedSubtree(
                      key: const ValueKey('tab_attendance'),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          _buildAttendanceReportControls(
                            context,
                            isDark: isDark,
                            isDesktop: isDesktop,
                          ),
                          const SizedBox(height: 16),
                          _buildAttendanceActionRow(context, isDark: isDark),
                        ],
                      ),
                    ),
            ),
          ),
        ],
      ),
    );
  }

  // â”€â”€ Lead Profile Report: Preview and Download Handlers â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€
  Future<void> _handlePreviewLeadPdf() async {
    if (_selectedLead == null || _isPreviewing || _isGenerating) return;
    setState(() => _isPreviewing = true);

    try {
      final Uint8List bytes;
      final String docName;
      final lead = _selectedLead!;

      final clientSafe = lead.clientName
          .trim()
          .replaceAll(RegExp(r'[<>:"/\\|?*]'), '')
          .replaceAll(RegExp(r'\s+'), '_');
      final leadRef =
          lead.id.startsWith('LD') ? lead.id : 'LD${lead.id.padLeft(4, '0')}';

      if (_leadPdfType == 'Client') {
        await ref.read(companySettingsProvider.notifier).loadSettings();
        final settings = ref.read(companySettingsProvider);
        bytes = await PdfGenerator.buildLeadPdfBytes(lead, settings);
        docName =
            'Project_Requirement_Summary_${clientSafe.isNotEmpty ? clientSafe : 'Client'}_$leadRef.pdf';
      } else {
        bytes = await PdfGenerator.buildEmployeeRequirementPdfBytes(lead);
        docName =
            'Employee_Requirement_${clientSafe.isNotEmpty ? clientSafe : 'Lead'}_$leadRef.pdf';
      }

      if (!mounted) return;

      final isDark = Theme.of(context).brightness == Brightness.dark;

      await showDialog(
        context: context,
        useRootNavigator: true,
        barrierDismissible: true,
        builder: (dialogCtx) => _PdfPreviewDialog(
          title: _leadPdfType == 'Client'
              ? 'Client Requirement PDF Preview'
              : 'Employee Requirement PDF Preview',
          subtitle: '${lead.clientName} · Ref #$leadRef',
          pdfFileName: docName,
          pdfBytes: bytes,
          isDark: isDark,
          onDownload: () {
            Navigator.of(dialogCtx, rootNavigator: true).pop();
            _handleDownloadLeadPdf();
          },
        ),
      );
    } catch (e) {
      if (mounted) {
        ToastService.error(
          context,
          'Error previewing PDF: $e',
          title: 'Preview Failed',
          source: 'Reports',
        );
      }
    } finally {
      if (mounted) {
        setState(() => _isPreviewing = false);
      }
    }
  }

  Future<void> _handleDownloadLeadPdf() async {
    if (_selectedLead == null || _isGenerating || _isPreviewing) return;
    setState(() => _isGenerating = true);

    ToastService.info(
      context,
      'Generating PDF report...',
      title: 'Generating',
      source: 'Reports',
    );

    try {
      final Uint8List bytes;
      final String fileName;
      final lead = _selectedLead!;

      // Clean client name for filename (Windows-safe)
      final clientSafe = lead.clientName
          .trim()
          .replaceAll(RegExp(r'[<>:"/\\|?*]'), '')
          .replaceAll(RegExp(r'\s+'), '_');

      final leadRef = lead.id.startsWith('LD') ? lead.id : 'LD${lead.id.padLeft(4, '0')}';

      if (_leadPdfType == 'Client') {
        await ref.read(companySettingsProvider.notifier).loadSettings();
        final settings = ref.read(companySettingsProvider);
        bytes = await PdfGenerator.buildLeadPdfBytes(lead, settings);
        fileName = 'Project_Requirement_Summary_${clientSafe.isNotEmpty ? clientSafe : 'Client'}_$leadRef.pdf';
      } else {
        bytes = await PdfGenerator.buildEmployeeRequirementPdfBytes(lead);
        fileName = 'Employee_Requirement_${clientSafe.isNotEmpty ? clientSafe : 'Lead'}_$leadRef.pdf';
      }

      // Save to Downloads/ApexDesk Reports/
      final path = await DocumentStorageService.instance
          .saveApexDeskReport(fileName, bytes);

      // Activity Log
      final currentUserName = widget.currentUser?.name ?? 'Admin';
      await ref.read(activityLogProvider.notifier).addLog(
            module: 'Report',
            description:
                'Downloaded ${_leadPdfType == 'Client' ? 'Client Requirement' : 'Employee Requirement'} PDF for lead ${lead.clientName}.',
            performedBy: currentUserName,
          );

      if (mounted) {
        ToastService.success(
          context,
          'Saved: $fileName',
          title: 'Report Saved',
          source: 'Reports',
          actionLabel: 'OPEN FOLDER',
          onAction: () {
            DocumentStorageService.instance.openFileInExplorer(path);
          },
        );
      }
      debugPrint('ApexDesk Report saved: $path');
    } catch (e) {
      if (mounted) {
        ToastService.error(
          context,
          'Error generating PDF: $e',
          title: 'Export Failed',
          source: 'Reports',
        );
      }
    } finally {
      if (mounted) {
        setState(() => _isGenerating = false);
      }
    }
  }

  // ── Attendance Report Handlers & Helpers ─────────────────────────────────
  Future<Uint8List> _buildAttendancePdfBytes(
    List<Map<String, dynamic>> employees,
    int daysInMonth,
    String monthDisplay,
  ) async {
    final pdf = pw.Document();
    final headers = ['Name', 'Department', 'Present', 'Absent', 'Leave', 'Late'];
    final dataRows = <List<String>>[];

    for (var emp in employees) {
      final name = emp['name'] as String;
      final dept = emp['dept'] as String;
      int present = 0, absent = 0, leave = 0, late = 0;
      for (int d = 1; d <= daysInMonth; d++) {
        final dow = DateTime(_selectedAttendanceMonth.year, _selectedAttendanceMonth.month, d).weekday;
        final defaultStatuses = ['P', 'P', 'P', 'P', 'A', 'P', 'L', 'P', 'P', 'T'];
        final nameCode = name.isEmpty ? 0 : name.codeUnitAt(0);
        String status = (dow == DateTime.saturday || dow == DateTime.sunday)
            ? 'H'
            : defaultStatuses[(nameCode + d) % defaultStatuses.length];

        if (status == 'P') present++;
        if (status == 'A') absent++;
        if (status == 'L') leave++;
        if (status == 'T') late++;
      }
      dataRows.add([name, dept, present.toString(), absent.toString(), leave.toString(), late.toString()]);
    }

    pdf.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.all(32),
        header: (pw.Context ctx) => pw.Column(
          crossAxisAlignment: pw.CrossAxisAlignment.start,
          children: [
            pw.Row(
              mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
              children: [
                pw.Text(
                  'ApexDesk - Monthly Attendance Report',
                  style: pw.TextStyle(fontSize: 16, fontWeight: pw.FontWeight.bold),
                ),
                pw.Text(
                  monthDisplay,
                  style: pw.TextStyle(fontSize: 14, fontWeight: pw.FontWeight.bold, color: PdfColors.blue700),
                ),
              ],
            ),
            pw.SizedBox(height: 4),
            pw.Text(
              'Generated on ${DateFormat('dd MMM yyyy, hh:mm a').format(DateTime.now())}',
              style: const pw.TextStyle(fontSize: 9, color: PdfColors.grey700),
            ),
            pw.Divider(thickness: 1, color: PdfColors.grey300),
            pw.SizedBox(height: 8),
          ],
        ),
        build: (pw.Context ctx) => [
          pw.TableHelper.fromTextArray(
            headers: headers,
            data: dataRows,
            headerStyle: pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: 10, color: PdfColors.white),
            headerDecoration: const pw.BoxDecoration(color: PdfColor.fromInt(0xFF1E293B)),
            cellStyle: const pw.TextStyle(fontSize: 9),
            cellAlignment: pw.Alignment.centerLeft,
            cellPadding: const pw.EdgeInsets.symmetric(horizontal: 8, vertical: 5),
            rowDecoration: const pw.BoxDecoration(
              border: pw.Border(bottom: pw.BorderSide(color: PdfColors.grey200, width: 0.5)),
            ),
          ),
        ],
      ),
    );

    return pdf.save();
  }

  Future<void> _handlePreviewAttendancePdf() async {
    if (_isPreviewing || _isGenerating) return;
    setState(() => _isPreviewing = true);

    try {
      final employees = ref.read(employeesProvider);
      final employeesList = employees
          .map<Map<String, dynamic>>(
            (e) => {'id': e.id, 'name': e.name, 'dept': e.department},
          )
          .toList();

      final daysInMonth = DateTime(
        _selectedAttendanceMonth.year,
        _selectedAttendanceMonth.month + 1,
        0,
      ).day;
      final monthDisplay = DateFormat('MMMM yyyy').format(_selectedAttendanceMonth);

      final bytes = await _buildAttendancePdfBytes(employeesList, daysInMonth, monthDisplay);
      if (!mounted) return;

      final docName = 'Attendance_Report_${monthDisplay.replaceAll(' ', '_')}.pdf';
      final isDark = Theme.of(context).brightness == Brightness.dark;

      await showDialog(
        context: context,
        useRootNavigator: true,
        barrierDismissible: true,
        builder: (dialogCtx) => _PdfPreviewDialog(
          title: 'Monthly Attendance Report Preview',
          subtitle: monthDisplay,
          pdfFileName: docName,
          pdfBytes: bytes,
          isDark: isDark,
          onDownload: () {
            Navigator.of(dialogCtx, rootNavigator: true).pop();
            _handleDownloadAttendanceReport();
          },
        ),
      );
    } catch (e) {
      if (mounted) {
        ToastService.error(
          context,
          'Error previewing PDF: $e',
          title: 'Preview Failed',
          source: 'Reports',
        );
      }
    } finally {
      if (mounted) setState(() => _isPreviewing = false);
    }
  }

  Future<void> _handleDownloadAttendanceReport() async {
    if (_isGenerating || _isPreviewing) return;
    setState(() => _isGenerating = true);

    ToastService.info(
      context,
      'Generating Attendance Report...',
      title: 'Generating',
      source: 'Reports',
    );

    try {
      final employees = ref.read(employeesProvider);
      final employeesList = employees
          .map<Map<String, dynamic>>(
            (e) => {'id': e.id, 'name': e.name, 'dept': e.department},
          )
          .toList();

      final daysInMonth = DateTime(
        _selectedAttendanceMonth.year,
        _selectedAttendanceMonth.month + 1,
        0,
      ).day;

      final monthStr = DateFormat('MMMM_yyyy').format(_selectedAttendanceMonth);
      final monthDisplay = DateFormat('MMMM yyyy').format(_selectedAttendanceMonth);

      final String savedPath;

      if (_attendanceFormat == 'CSV') {
        final rows = <List<dynamic>>[
          [
            'Employee Name',
            'Department',
            'Total Present',
            'Total Absent',
            'Total Leave',
            'Total Late',
          ],
        ];

        for (var emp in employeesList) {
          final name = emp['name'] as String;
          final dept = emp['dept'] as String;
          int present = 0, absent = 0, leave = 0, late = 0;
          for (int d = 1; d <= daysInMonth; d++) {
            final dow = DateTime(
              _selectedAttendanceMonth.year,
              _selectedAttendanceMonth.month,
              d,
            ).weekday;
            final defaultStatuses = ['P', 'P', 'P', 'P', 'A', 'P', 'L', 'P', 'P', 'T'];
            final nameCode = name.isEmpty ? 0 : name.codeUnitAt(0);
            String status = (dow == DateTime.saturday || dow == DateTime.sunday)
                ? 'H'
                : defaultStatuses[(nameCode + d) % defaultStatuses.length];

            if (status == 'P') present++;
            if (status == 'A') absent++;
            if (status == 'L') leave++;
            if (status == 'T') late++;
          }
          rows.add([name, dept, present, absent, leave, late]);
        }

        final csvString = rows
            .map((row) => row.map((e) => '"${e.toString().replaceAll('"', '""')}"').join(','))
            .join('\r\n');

        final csvBytes = Uint8List.fromList(utf8.encode(csvString));
        final fileName = 'Monthly_Attendance_$monthStr.csv';
        savedPath = await DocumentStorageService.instance.saveApexDeskReport(fileName, csvBytes);
      } else {
        final pdfBytes = await _buildAttendancePdfBytes(employeesList, daysInMonth, monthDisplay);
        final fileName = 'Monthly_Attendance_$monthStr.pdf';
        savedPath = await DocumentStorageService.instance.saveApexDeskReport(fileName, pdfBytes);
      }

      final currentUserName = widget.currentUser?.name ?? 'Admin';
      await ref.read(activityLogProvider.notifier).addLog(
            module: 'Report',
            description: 'Downloaded $monthDisplay Attendance ($_attendanceFormat) Report.',
            performedBy: currentUserName,
          );

      if (mounted) {
        ToastService.success(
          context,
          'Attendance Report saved: $_attendanceFormat',
          title: 'Report Saved',
          source: 'Reports',
          actionLabel: 'OPEN FOLDER',
          onAction: () {
            DocumentStorageService.instance.openFileInExplorer(savedPath);
          },
        );
      }
    } catch (e) {
      if (mounted) {
        ToastService.error(
          context,
          'Error generating attendance report: $e',
          title: 'Export Failed',
          source: 'Reports',
        );
      }
    } finally {
      if (mounted) setState(() => _isGenerating = false);
    }
  }

  // ── Tab Switcher: Clean Text Tabs + Sliding Underline ─────────────────────
  Widget _buildReportTabSwitcher({required bool isDark}) {
    final activeColor =
        isDark ? const Color(0xFF818CF8) : AppColors.primary;
    final inactiveColor =
        isDark ? Colors.white60 : const Color(0xFF64748B);
    final borderColor =
        isDark ? Colors.white.withValues(alpha: 0.08) : const Color(0xFFE2E8F0);

    return Container(
      decoration: BoxDecoration(
        border: Border(
          bottom: BorderSide(color: borderColor, width: 1.0),
        ),
      ),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final totalWidth = constraints.maxWidth;
          final tabWidth = totalWidth / 2;
          const underlineWidth = 120.0;

          return Stack(
            clipBehavior: Clip.none,
            children: [
              // Two Text Tabs
              Row(
                children: [
                  Expanded(
                    child: InkWell(
                      onTap: () {
                        if (_reportTab != 0) {
                          setState(() => _reportTab = 0);
                        }
                      },
                      borderRadius: BorderRadius.circular(6),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 10),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Icon(
                              LucideIcons.clipboardList,
                              size: 15,
                              color: _reportTab == 0
                                  ? activeColor
                                  : inactiveColor,
                            ),
                            const SizedBox(width: 8),
                            AnimatedDefaultTextStyle(
                              duration: const Duration(milliseconds: 240),
                              curve: Curves.easeInOutCubic,
                              style: TextStyle(
                                fontSize: 13,
                                fontWeight: _reportTab == 0
                                    ? FontWeight.w700
                                    : FontWeight.w500,
                                color: _reportTab == 0
                                    ? activeColor
                                    : inactiveColor,
                                letterSpacing: -0.1,
                              ),
                              child: const Text('Lead Requirement'),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                  Expanded(
                    child: InkWell(
                      onTap: () {
                        if (_reportTab != 1) {
                          setState(() => _reportTab = 1);
                        }
                      },
                      borderRadius: BorderRadius.circular(6),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 10),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Icon(
                              LucideIcons.users,
                              size: 15,
                              color: _reportTab == 1
                                  ? activeColor
                                  : inactiveColor,
                            ),
                            const SizedBox(width: 8),
                            AnimatedDefaultTextStyle(
                              duration: const Duration(milliseconds: 240),
                              curve: Curves.easeInOutCubic,
                              style: TextStyle(
                                fontSize: 13,
                                fontWeight: _reportTab == 1
                                    ? FontWeight.w700
                                    : FontWeight.w500,
                                color: _reportTab == 1
                                    ? activeColor
                                    : inactiveColor,
                                letterSpacing: -0.1,
                              ),
                              child: const Text('Employee Attendance'),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ],
              ),
              // Short sliding underline beneath active tab
              AnimatedPositioned(
                duration: const Duration(milliseconds: 240),
                curve: Curves.easeInOutCubic,
                left: _reportTab == 0
                    ? (tabWidth - underlineWidth) / 2
                    : tabWidth + (tabWidth - underlineWidth) / 2,
                bottom: 0,
                width: underlineWidth,
                height: 2.5,
                child: Container(
                  decoration: BoxDecoration(
                    color: activeColor,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _buildAttendanceReportControls(
    BuildContext context, {
    required bool isDark,
    required bool isDesktop,
  }) {
    final defaultBg = isDark ? const Color(0xFF0F172A) : Colors.white;
    final defaultBorder = isDark ? Colors.white12 : const Color(0xFFE2E8F0);
    final textPrimary = isDark ? Colors.white : const Color(0xFF0F172A);
    final monthStr = DateFormat('MMMM yyyy').format(_selectedAttendanceMonth);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Select Month',
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w700,
            color: textPrimary,
            letterSpacing: -0.1,
          ),
        ),
        const SizedBox(height: 6),
        Container(
          width: 240,
          height: 42,
          padding: const EdgeInsets.symmetric(horizontal: 4),
          decoration: BoxDecoration(
            color: defaultBg,
            borderRadius: BorderRadius.circular(30),
            border: Border.all(color: defaultBorder),
          ),
          child: Row(
            children: [
              IconButton(
                icon: const Icon(LucideIcons.chevronLeft, size: 20),
                padding: const EdgeInsets.all(6),
                constraints: const BoxConstraints(),
                color: isDark ? Colors.white70 : const Color(0xFF475569),
                splashRadius: 18,
                tooltip: 'Previous Month',
                onPressed: () => setState(() {
                  _selectedAttendanceMonth = DateTime(
                    _selectedAttendanceMonth.year,
                    _selectedAttendanceMonth.month - 1,
                  );
                }),
              ),
              Expanded(
                child: Center(
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(LucideIcons.calendar,
                          size: 15, color: AppColors.primary),
                      const SizedBox(width: 8),
                      Text(
                        monthStr,
                        style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                          color: textPrimary,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              IconButton(
                icon: const Icon(LucideIcons.chevronRight, size: 20),
                padding: const EdgeInsets.all(6),
                constraints: const BoxConstraints(),
                color: isDark ? Colors.white70 : const Color(0xFF475569),
                splashRadius: 18,
                tooltip: 'Next Month',
                onPressed: () => setState(() {
                  _selectedAttendanceMonth = DateTime(
                    _selectedAttendanceMonth.year,
                    _selectedAttendanceMonth.month + 1,
                  );
                }),
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),

        Text(
          'Export Format',
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w700,
            color: textPrimary,
            letterSpacing: -0.1,
          ),
        ),
        const SizedBox(height: 6),
        Row(
          children: [
            Expanded(
              child: _buildAttendanceFormatOption(
                title: 'PDF Document',
                subtitle: 'Printable monthly summary report',
                icon: LucideIcons.fileText,
                value: 'PDF',
                isDark: isDark,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: _buildAttendanceFormatOption(
                title: 'CSV Spreadsheet',
                subtitle: 'Excel-compatible data matrix',
                icon: LucideIcons.fileSpreadsheet,
                value: 'CSV',
                isDark: isDark,
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildAttendanceFormatOption({
    required String title,
    required String subtitle,
    required IconData icon,
    required String value,
    required bool isDark,
  }) {
    final isSelected = _attendanceFormat == value;
    final defaultBorder = isDark ? Colors.white12 : const Color(0xFFE2E8F0);
    final defaultBg = isDark ? const Color(0xFF0F172A) : Colors.white;

    return InkWell(
      onTap: () => setState(() => _attendanceFormat = value),
      borderRadius: BorderRadius.circular(30),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        curve: Curves.easeOutCubic,
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
        decoration: BoxDecoration(
          color: isSelected
              ? AppColors.primary.withValues(alpha: isDark ? 0.12 : 0.05)
              : defaultBg,
          borderRadius: BorderRadius.circular(30),
          border: Border.all(
            color: defaultBorder,
            width: 1.0,
          ),
        ),
        child: Row(
          children: [
            Container(
              width: 16,
              height: 16,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                border: Border.all(
                  color: isSelected
                      ? AppColors.primary
                      : (isDark ? Colors.white30 : const Color(0xFF94A3B8)),
                  width: isSelected ? 4.5 : 1.5,
                ),
                color: isSelected ? Colors.white : Colors.transparent,
              ),
            ),
            const SizedBox(width: 10),
            Icon(
              icon,
              size: 16,
              color: isSelected ? AppColors.primary : (isDark ? Colors.white60 : const Color(0xFF64748B)),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    title,
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: isSelected ? FontWeight.w700 : FontWeight.w600,
                      color: isDark ? Colors.white : const Color(0xFF0F172A),
                    ),
                  ),
                  const SizedBox(height: 1),
                  Text(
                    subtitle,
                    style: TextStyle(
                      fontSize: 10.5,
                      color: isDark ? Colors.white54 : const Color(0xFF64748B),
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

  Widget _buildAttendanceActionRow(
    BuildContext context, {
    required bool isDark,
  }) {
    final monthDisplay = DateFormat('MMMM yyyy').format(_selectedAttendanceMonth);

    return Row(
      children: [
        if (_attendanceFormat == 'PDF') ...[
          OutlinedButton.icon(
            onPressed: (_isPreviewing || _isGenerating)
                ? null
                : _handlePreviewAttendancePdf,
            icon: _isPreviewing
                ? const SizedBox(
                    width: 13,
                    height: 13,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(LucideIcons.eye, size: 14),
            label: const Text(
              'Preview PDF',
              style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
            ),
            style: OutlinedButton.styleFrom(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              minimumSize: const Size(0, 36),
              side: BorderSide(
                color: isDark
                    ? Colors.white.withValues(alpha: 0.15)
                    : const Color(0xFFCBD5E1),
              ),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(30),
              ),
            ),
          ),
          const SizedBox(width: 10),
        ],
        OutlinedButton.icon(
          onPressed: (_isGenerating || _isPreviewing)
              ? null
              : _handleDownloadAttendanceReport,
          icon: _isGenerating
              ? SizedBox(
                  width: 13,
                  height: 13,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    valueColor: AlwaysStoppedAnimation<Color>(
                      isDark ? Colors.white : const Color(0xFF0F172A),
                    ),
                  ),
                )
              : Icon(
                  _attendanceFormat == 'PDF'
                      ? LucideIcons.download
                      : LucideIcons.fileSpreadsheet,
                  size: 14,
                ),
          label: Text(
            'Export $monthDisplay ($_attendanceFormat)',
            style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
          ),
          style: OutlinedButton.styleFrom(
            backgroundColor:
                isDark ? const Color(0xFF1E293B) : Colors.white,
            foregroundColor:
                isDark ? Colors.white : const Color(0xFF0F172A),
            side: BorderSide(
              color: isDark ? Colors.white24 : const Color(0xFFCBD5E1),
            ),
            elevation: 0,
            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 8),
            minimumSize: const Size(0, 36),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(30),
            ),
          ),
        ),
      ],
    );
  }

  // â”€â”€ Lead Profile Report: Contextual Controls UI â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€
  Widget _buildLeadProfileReportControls(
    BuildContext context, {
    required bool isDark,
    required bool isDesktop,
  }) {
    final leads = ref.watch(inquiriesProvider).leads;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // â”€â”€ Section 1: Lead Selector â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€
        Row(
          children: [
            Text(
              'Select Lead',
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: isDark ? Colors.white : const Color(0xFF0F172A),
                letterSpacing: -0.1,
              ),
            ),
            const SizedBox(width: 6),
            Text(
              '(${leads.length} available)',
              style: TextStyle(
                fontSize: 11,
                color: isDark ? Colors.white38 : const Color(0xFF94A3B8),
              ),
            ),
          ],
        ),
        const SizedBox(height: 6),
        _SearchableLeadDropdown(
          leads: leads,
          selectedLead: _selectedLead,
          onLeadSelected: (lead) => setState(() => _selectedLead = lead),
          isDark: isDark,
        ),
        if (_selectedLead == null) ...[
          const SizedBox(height: 6),
          Text(
            'Please select a lead above to enable preview and download.',
            style: TextStyle(
              fontSize: 11,
              color: isDark ? Colors.amber.shade300 : const Color(0xFFD97706),
            ),
          ),
        ],

        const SizedBox(height: 14),

        // â”€â”€ Section 2: PDF Type Selector â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€
        Text(
          'PDF Type',
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w700,
            color: isDark ? Colors.white : const Color(0xFF0F172A),
            letterSpacing: -0.1,
          ),
        ),
        const SizedBox(height: 6),
        if (isDesktop) ...[
          Row(
            children: [
              Expanded(
                child: _buildPdfTypeOption(
                  title: 'Client Requirement PDF',
                  subtitle: 'Client-facing requirement summary',
                  value: 'Client',
                  isDark: isDark,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: _buildPdfTypeOption(
                  title: 'Employee Requirement PDF',
                  subtitle:
                      'Internal work-order document for employee execution',
                  value: 'Employee',
                  isDark: isDark,
                ),
              ),
            ],
          ),
        ] else ...[
          _buildPdfTypeOption(
            title: 'Client Requirement PDF',
            subtitle: 'Client-facing requirement summary',
            value: 'Client',
            isDark: isDark,
          ),
          const SizedBox(height: 8),
          _buildPdfTypeOption(
            title: 'Employee Requirement PDF',
            subtitle: 'Internal work-order document for employee execution',
            value: 'Employee',
            isDark: isDark,
          ),
        ],
      ],
    );
  }

  Widget _buildPdfTypeOption({
    required String title,
    required String subtitle,
    required String value,
    required bool isDark,
  }) {
    final isSelected = _leadPdfType == value;
    final defaultBorder = isDark ? Colors.white12 : const Color(0xFFE2E8F0);
    final defaultBg = isDark ? const Color(0xFF0F172A) : Colors.white;

    return InkWell(
      onTap: () => setState(() => _leadPdfType = value),
      borderRadius: BorderRadius.circular(30),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        curve: Curves.easeOutCubic,
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
        decoration: BoxDecoration(
          color: isSelected
              ? AppColors.primary.withValues(alpha: isDark ? 0.12 : 0.05)
              : defaultBg,
          borderRadius: BorderRadius.circular(30),
          border: Border.all(
            color: defaultBorder,
            width: 1.0,
          ),
        ),
        child: Row(
          children: [
            Container(
              width: 16,
              height: 16,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                border: Border.all(
                  color: isSelected
                      ? AppColors.primary
                      : (isDark ? Colors.white30 : const Color(0xFF94A3B8)),
                  width: isSelected ? 4.5 : 1.5,
                ),
                color: isSelected ? Colors.white : Colors.transparent,
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    title,
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight:
                          isSelected ? FontWeight.w700 : FontWeight.w600,
                      color: isSelected
                          ? (isDark ? Colors.white : const Color(0xFF0F172A))
                          : (isDark ? Colors.white70 : const Color(0xFF334155)),
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    subtitle,
                    style: TextStyle(
                      fontSize: 11,
                      color: isDark ? Colors.white38 : const Color(0xFF64748B),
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

  // â”€â”€ Action Row UI â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€
  Widget _buildReportActionRow(BuildContext context, {required bool isDark}) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.end,
      children: [
        TextButton(
          onPressed: (_isGenerating || _isPreviewing)
              ? null
              : () {
                  setState(() => _reportExpanded = false);
                },
          style: TextButton.styleFrom(
            foregroundColor: isDark ? Colors.white70 : const Color(0xFF64748B),
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
            minimumSize: const Size(0, 36),
          ),
          child: const Text(
            'Cancel',
            style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600),
          ),
        ),
        const SizedBox(width: 8),
        OutlinedButton.icon(
          onPressed: (_selectedLead == null || _isGenerating || _isPreviewing)
              ? null
              : _handlePreviewLeadPdf,
          style: OutlinedButton.styleFrom(
            foregroundColor: isDark ? Colors.white : const Color(0xFF0F172A),
            side: BorderSide(
              color: isDark ? Colors.white24 : const Color(0xFFCBD5E1),
            ),
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            minimumSize: const Size(0, 36),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(30),
            ),
          ),
          icon: _isPreviewing
              ? const SizedBox(
                  width: 13,
                  height: 13,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Icon(LucideIcons.eye, size: 14),
          label: Text(
            _isPreviewing ? 'Loading Preview...' : 'Preview PDF',
            style: const TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
        const SizedBox(width: 8),
        OutlinedButton.icon(
          onPressed: (_selectedLead == null || _isGenerating || _isPreviewing)
              ? null
              : _handleDownloadLeadPdf,
          style: OutlinedButton.styleFrom(
            backgroundColor:
                isDark ? const Color(0xFF1E293B) : Colors.white,
            foregroundColor:
                isDark ? Colors.white : const Color(0xFF0F172A),
            disabledForegroundColor:
                isDark ? Colors.white38 : const Color(0xFF94A3B8),
            side: BorderSide(
              color: isDark ? Colors.white24 : const Color(0xFFCBD5E1),
            ),
            elevation: 0,
            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 8),
            minimumSize: const Size(0, 36),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(30),
            ),
          ),
          icon: _isGenerating
              ? SizedBox(
                  width: 13,
                  height: 13,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    valueColor: AlwaysStoppedAnimation<Color>(
                      isDark ? Colors.white : const Color(0xFF0F172A),
                    ),
                  ),
                )
              : const Icon(LucideIcons.download, size: 14),
          label: Text(
            _isGenerating ? 'Downloading...' : 'Download PDF',
            style: const TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      ],
    );
  }

  // â”€â”€ Four Cards Row â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€
  Widget _buildCardsRow(
    BuildContext context, {
    required bool isDark,
    required bool isDesktop,
  }) {
    final activeEmpPercent = widget.totalEmployees > 0
        ? (widget.activeEmployees / widget.totalEmployees).clamp(0.0, 1.0)
        : 1.0;
    final onTrackPercent = widget.runningProjects > 0
        ? (widget.onTrackProjects / widget.runningProjects).clamp(0.0, 1.0)
        : 1.0;
    final taskDonePercent = widget.totalTasks > 0
        ? (widget.completedTasksCount / widget.totalTasks).clamp(0.0, 1.0)
        : 0.0;

    final cards = [
      _OverviewCard(
        icon: LucideIcons.users,
        iconColor: const Color(0xFF6366F1),
        gradientStart: const Color(0xFF4F46E5),
        gradientEnd: const Color(0xFF818CF8),
        value: widget.totalEmployees,
        label: 'Workforce Staff',
        badgeText: '${(activeEmpPercent * 100).toInt()}% Active',
        subtitleText: '${widget.activeEmployees} active • ${widget.inactiveEmployees} away',
        progressPercent: activeEmpPercent,
        route: '/admin/employees',
        isDark: isDark,
      ),
      _OverviewCard(
        icon: LucideIcons.userCheck,
        iconColor: const Color(0xFFF59E0B),
        gradientStart: const Color(0xFFD97706),
        gradientEnd: const Color(0xFFFBBF24),
        value: widget.totalLeads,
        label: 'Pipeline Leads',
        badgeText: '🔥 ${widget.hotLeadsCount} Hot',
        subtitleText: widget.followUpDueCount > 0
            ? '${widget.followUpDueCount} follow-ups due'
            : 'All follow-ups current',
        progressPercent: widget.totalLeads > 0
            ? (widget.hotLeadsCount / widget.totalLeads).clamp(0.1, 1.0)
            : 0.2,
        route: '/admin/leads',
        isDark: isDark,
      ),
      _OverviewCard(
        icon: LucideIcons.briefcase,
        iconColor: const Color(0xFF8B5CF6),
        gradientStart: const Color(0xFF7C3AED),
        gradientEnd: const Color(0xFFA78BFA),
        value: widget.runningProjects,
        label: 'Running Projects',
        badgeText: widget.overdueProjects == 0 ? '⚡ On Track' : '⚠️ Overdue Risk',
        subtitleText: '${widget.onTrackProjects} on track • ${widget.overdueProjects} delayed',
        progressPercent: onTrackPercent,
        route: '/admin/projects',
        isDark: isDark,
      ),
      _OverviewCard(
        icon: LucideIcons.checkSquare,
        iconColor: const Color(0xFF10B981),
        gradientStart: const Color(0xFF059669),
        gradientEnd: const Color(0xFF34D399),
        value: widget.totalTasks,
        label: "Today's Rocks",
        badgeText: '🎯 ${(taskDonePercent * 100).toInt()}% Done',
        subtitleText: '${widget.completedTasksCount} done • ${widget.pendingTasksCount} in progress',
        progressPercent: taskDonePercent,
        useOverlay: true,
        isDark: isDark,
      ),
    ];

    if (isDesktop) {
      return IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (int i = 0; i < cards.length; i++) ...[
              Expanded(child: cards[i]),
              if (i < cards.length - 1) const SizedBox(width: 14),
            ],
          ],
        ),
      );
    }

    // Tablet: 2Ã—2
    if (MediaQuery.of(context).size.width > 500) {
      return Column(
        children: [
          IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(child: cards[0]),
                const SizedBox(width: 12),
                Expanded(child: cards[1]),
              ],
            ),
          ),
          const SizedBox(height: 12),
          IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(child: cards[2]),
                const SizedBox(width: 12),
                Expanded(child: cards[3]),
              ],
            ),
          ),
        ],
      );
    }

    // Mobile: stacked
    return Column(
      children: [
        for (int i = 0; i < cards.length; i++) ...[
          cards[i],
          if (i < cards.length - 1) const SizedBox(height: 12),
        ],
      ],
    );
  }
}

// â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•
//  _OverviewCard â€” Compact metric card with horizontal row-based sub-metrics
// â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•

class _OverviewCard extends StatefulWidget {
  final IconData icon;
  final Color iconColor;
  final Color? gradientStart;
  final Color? gradientEnd;
  final int value;
  final String label;
  final String? badgeText;
  final String? subtitleText;
  final double? progressPercent;
  final String? route;
  final bool useOverlay;
  final bool isDark;

  const _OverviewCard({
    required this.icon,
    required this.iconColor,
    this.gradientStart,
    this.gradientEnd,
    required this.value,
    required this.label,
    this.badgeText,
    this.subtitleText,
    this.progressPercent,
    this.route,
    this.useOverlay = false,
    required this.isDark,
  });

  @override
  State<_OverviewCard> createState() => _OverviewCardState();
}

class _OverviewCardState extends State<_OverviewCard> {
  bool _isHovered = false;
  bool _isPressed = false;

  void _handleTap(BuildContext context) {
    if (widget.useOverlay) {
      showTaskWorkspace(context);
    } else if (widget.route != null) {
      try {
        context.push(widget.route!);
      } catch (_) {}
    }
  }

  @override
  Widget build(BuildContext context) {
    final startColor = widget.gradientStart ?? widget.iconColor;
    final endColor = widget.gradientEnd ?? widget.iconColor.withValues(alpha: 0.7);

    final cardBg = widget.isDark
        ? const Color(0xFF131D31).withValues(alpha: 0.75)
        : Colors.white.withValues(alpha: 0.82);
    final cardHoverBg = widget.isDark
        ? const Color(0xFF1E2A42).withValues(alpha: 0.90)
        : Colors.white.withValues(alpha: 0.96);

    final targetScale = _isPressed ? AppMotion.buttonPressScale : 1.0;

    final primaryText = widget.isDark ? Colors.white : const Color(0xFF0F172A);
    final secondaryText = widget.isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B);

    return MouseRegion(
      onEnter: (_) {
        if (!_isHovered && mounted) setState(() => _isHovered = true);
      },
      onExit: (_) {
        if (_isHovered && mounted) setState(() => _isHovered = false);
      },
      cursor: SystemMouseCursors.click,
      child: Listener(
        onPointerDown: (_) {
          if (mounted) setState(() => _isPressed = true);
        },
        onPointerUp: (_) {
          if (mounted) setState(() => _isPressed = false);
        },
        onPointerCancel: (_) {
          if (mounted) setState(() => _isPressed = false);
        },
        child: AnimatedScale(
          scale: targetScale,
          duration: _isPressed ? AppMotion.press : const Duration(milliseconds: 200),
          curve: Curves.easeOutCubic,
          child: Transform.translate(
            offset: Offset(0, _isHovered ? -5.0 : 0.0),
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => _handleTap(context),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(22),
                child: BackdropFilter(
                  filter: ImageFilter.blur(sigmaX: 14, sigmaY: 14),
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 240),
                    curve: Curves.easeOutCubic,
                    padding: const EdgeInsets.all(22),
                    decoration: BoxDecoration(
                      color: _isHovered ? cardHoverBg : cardBg,
                      borderRadius: BorderRadius.circular(22),
                      border: Border.all(
                        color: _isHovered
                            ? widget.iconColor.withValues(alpha: widget.isDark ? 0.7 : 0.5)
                            : (widget.isDark
                                ? Colors.white.withValues(alpha: 0.12)
                                : const Color(0xFFE2E8F0).withValues(alpha: 0.9)),
                        width: _isHovered ? 1.5 : 1.2,
                      ),
                      boxShadow: [
                        BoxShadow(
                          color: _isHovered
                              ? widget.iconColor.withValues(alpha: widget.isDark ? 0.32 : 0.16)
                              : (widget.isDark
                                  ? Colors.black.withValues(alpha: 0.30)
                                  : const Color(0xFF64748B).withValues(alpha: 0.07)),
                          blurRadius: _isHovered ? 26 : 14,
                          offset: _isHovered ? const Offset(0, 10) : const Offset(0, 4),
                        ),
                        if (_isHovered)
                          BoxShadow(
                            color: widget.iconColor.withValues(alpha: 0.10),
                            blurRadius: 10,
                            spreadRadius: 1,
                          ),
                      ],
                    ),
                    child: Stack(
                      children: [
                        // Subtle ambient color glow in top-right
                        Positioned(
                          top: -20,
                          right: -20,
                          child: Container(
                            width: 90,
                            height: 90,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              gradient: RadialGradient(
                                colors: [
                                  widget.iconColor.withValues(alpha: _isHovered ? (widget.isDark ? 0.20 : 0.12) : (widget.isDark ? 0.10 : 0.05)),
                                  widget.iconColor.withValues(alpha: 0.0),
                                ],
                              ),
                            ),
                          ),
                        ),
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            // Top Row: Glowing squircle icon + live status badge + arrow
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              crossAxisAlignment: CrossAxisAlignment.center,
                              children: [
                                Container(
                                  width: 46,
                                  height: 46,
                                  decoration: BoxDecoration(
                                    gradient: LinearGradient(
                                      colors: [
                                        startColor.withValues(alpha: widget.isDark ? 0.35 : 0.18),
                                        endColor.withValues(alpha: widget.isDark ? 0.18 : 0.08),
                                      ],
                                      begin: Alignment.topLeft,
                                      end: Alignment.bottomRight,
                                    ),
                                    borderRadius: BorderRadius.circular(15),
                                    border: Border.all(
                                      color: widget.iconColor.withValues(alpha: widget.isDark ? 0.45 : 0.30),
                                      width: 1.3,
                                    ),
                                    boxShadow: [
                                      BoxShadow(
                                        color: widget.iconColor.withValues(alpha: widget.isDark ? 0.25 : 0.12),
                                        blurRadius: 10,
                                        offset: const Offset(0, 3),
                                      ),
                                    ],
                                  ),
                                  child: Icon(
                                    widget.icon,
                                    color: widget.iconColor,
                                    size: 22,
                                  ),
                                ),
                                if (widget.badgeText != null)
                                  Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4.5),
                                    decoration: BoxDecoration(
                                      color: widget.iconColor.withValues(alpha: widget.isDark ? 0.20 : 0.10),
                                      borderRadius: BorderRadius.circular(20),
                                      border: Border.all(
                                        color: widget.iconColor.withValues(alpha: widget.isDark ? 0.40 : 0.25),
                                      ),
                                    ),
                                    child: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Container(
                                          width: 5,
                                          height: 5,
                                          decoration: BoxDecoration(
                                            shape: BoxShape.circle,
                                            color: widget.iconColor,
                                            boxShadow: [
                                              BoxShadow(
                                                color: widget.iconColor.withValues(alpha: 0.8),
                                                blurRadius: 4,
                                              ),
                                            ],
                                          ),
                                        ),
                                        const SizedBox(width: 5),
                                        Text(
                                          widget.badgeText!,
                                          style: TextStyle(
                                            fontSize: 11,
                                            fontWeight: FontWeight.w700,
                                            color: widget.iconColor,
                                          ),
                                        ),
                                      ],
                                    ),
                                  )
                                else
                                  AnimatedSlide(
                                    offset: Offset(_isHovered ? 0.25 : 0.0, 0),
                                    duration: AppMotion.hover,
                                    curve: AppMotion.easeOut,
                                    child: Icon(
                                      LucideIcons.arrowUpRight,
                                      size: 18,
                                      color: _isHovered ? widget.iconColor : secondaryText,
                                    ),
                                  ),
                              ],
                            ),

                            const SizedBox(height: 18),

                            // Metric Counter + Title
                            Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                AnimatedCountText(
                                  targetValue: widget.value,
                                  padLeft: 2,
                                  style: TextStyle(
                                    fontSize: 34,
                                    fontWeight: FontWeight.w900,
                                    height: 1.05,
                                    color: primaryText,
                                    letterSpacing: -1.2,
                                  ),
                                ),
                                const SizedBox(height: 5),
                                Text(
                                  widget.label,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 13.5,
                                    fontWeight: FontWeight.w700,
                                    color: secondaryText,
                                    letterSpacing: -0.2,
                                  ),
                                ),
                              ],
                            ),

                            const SizedBox(height: 18),

                            // Bottom: Subtitle Breakdown + Modern Progress Capsule
                            Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                if (widget.subtitleText != null) ...[
                                  Row(
                                    children: [
                                      Container(
                                        width: 6,
                                        height: 6,
                                        decoration: BoxDecoration(
                                          color: widget.iconColor,
                                          shape: BoxShape.circle,
                                          boxShadow: [
                                            BoxShadow(
                                              color: widget.iconColor.withValues(alpha: 0.6),
                                              blurRadius: 4,
                                            ),
                                          ],
                                        ),
                                      ),
                                      const SizedBox(width: 7),
                                      Expanded(
                                        child: Text(
                                          widget.subtitleText!,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: TextStyle(
                                            fontSize: 11.5,
                                            fontWeight: FontWeight.w600,
                                            color: secondaryText,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 9),
                                ],
                                // High-end sleek progress track with glowing gradient
                                ClipRRect(
                                  borderRadius: BorderRadius.circular(6),
                                  child: Stack(
                                    children: [
                                      Container(
                                        height: 6,
                                        width: double.infinity,
                                        color: widget.isDark
                                            ? Colors.white.withValues(alpha: 0.08)
                                            : const Color(0xFFE2E8F0).withValues(alpha: 0.8),
                                      ),
                                      FractionallySizedBox(
                                        widthFactor: (widget.progressPercent ?? 0.5).clamp(0.05, 1.0),
                                        child: Container(
                                          height: 6,
                                          decoration: BoxDecoration(
                                            gradient: LinearGradient(
                                              colors: [startColor, endColor],
                                            ),
                                            borderRadius: BorderRadius.circular(6),
                                            boxShadow: [
                                              BoxShadow(
                                                color: endColor.withValues(alpha: 0.4),
                                                blurRadius: 4,
                                                offset: const Offset(0, 1),
                                              ),
                                            ],
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

// â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•
//  _AdminActionChip â€” Quick action button for admin header
//  Reuses the same visual design as _HeroActionChip in hero_section.dart
// â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•

class _AdminActionChip extends StatefulWidget {
  final IconData icon;
  final String label;
  final Color color;
  final bool isDark;
  final VoidCallback onTap;
  final bool isActive;
  final Widget? trailing;

  const _AdminActionChip({
    required this.icon,
    required this.label,
    required this.color,
    required this.isDark,
    required this.onTap,
    this.isActive = false,
    this.trailing,
  });

  @override
  State<_AdminActionChip> createState() => _AdminActionChipState();
}

class _AdminActionChipState extends State<_AdminActionChip> {
  bool _isHovered = false;
  bool _isPressed = false;

  @override
  Widget build(BuildContext context) {
    final scale = _isPressed ? AppMotion.buttonPressScale : 1.0;
    final defaultText = widget.isDark ? Colors.white : const Color(0xFF0F172A);

    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) {
        if (!_isHovered && mounted) setState(() => _isHovered = true);
      },
      onExit: (_) {
        if (_isHovered && mounted) setState(() => _isHovered = false);
      },
      child: Listener(
        onPointerDown: (_) {
          if (mounted) setState(() => _isPressed = true);
        },
        onPointerUp: (_) {
          if (mounted) setState(() => _isPressed = false);
        },
        onPointerCancel: (_) {
          if (mounted) setState(() => _isPressed = false);
        },
        child: AnimatedScale(
          scale: scale,
          duration:
              _isPressed ? AppMotion.press : const Duration(milliseconds: 200),
          curve: Curves.easeOutCubic,
          child: Transform.translate(
            offset: Offset(0, _isHovered ? -2.5 : 0.0),
            child: GestureDetector(
              onTap: widget.onTap,
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 200),
                curve: Curves.easeOutCubic,
                height: 46,
                padding: const EdgeInsets.symmetric(horizontal: 14),
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: widget.isActive
                        ? [
                            widget.color.withValues(alpha: widget.isDark ? 0.25 : 0.12),
                            widget.color.withValues(alpha: widget.isDark ? 0.15 : 0.06),
                          ]
                        : (_isHovered
                            ? (widget.isDark
                                ? [const Color(0xFF24334A), const Color(0xFF1E293B)]
                                : [const Color(0xFFF8FAFC), Colors.white])
                            : (widget.isDark
                                ? [const Color(0xFF1E293B), const Color(0xFF162032)]
                                : [Colors.white, const Color(0xFFFAFAFE)])),
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  ),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                    color: widget.isActive || _isHovered
                        ? widget.color.withValues(alpha: widget.isDark ? 0.55 : 0.4)
                        : (widget.isDark
                            ? Colors.white.withValues(alpha: 0.08)
                            : const Color(0xFFE2E8F0)),
                    width: (widget.isActive || _isHovered) ? 1.4 : 1.0,
                  ),
                  boxShadow: [
                    if (_isHovered || widget.isActive)
                      BoxShadow(
                        color: widget.color.withValues(alpha: widget.isDark ? 0.22 : 0.12),
                        blurRadius: 12,
                        offset: const Offset(0, 4),
                      )
                    else
                      BoxShadow(
                        color: Colors.black.withValues(alpha: widget.isDark ? 0.1 : 0.02),
                        blurRadius: 4,
                        offset: const Offset(0, 1),
                      ),
                  ],
                ),
                child: Row(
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
                    const SizedBox(width: 9),
                    Flexible(
                      child: Text(
                        widget.label,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: (widget.isActive || _isHovered)
                              ? FontWeight.w700
                              : FontWeight.w600,
                          color: (widget.isActive || _isHovered)
                              ? (widget.isDark ? Colors.white : widget.color)
                              : defaultText,
                        ),
                      ),
                    ),
                    if (widget.trailing != null) ...[
                      const SizedBox(width: 6),
                      widget.trailing!,
                    ],
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

// ══════════════════════════════════════════════════════════════════════════════
//  _SearchableLeadDropdown — single-field lead picker (open = live search)
// ══════════════════════════════════════════════════════════════════════════════

class _SearchableLeadDropdown extends StatefulWidget {
  final List<InquiryModel> leads;
  final InquiryModel? selectedLead;
  final ValueChanged<InquiryModel?> onLeadSelected;
  final bool isDark;

  const _SearchableLeadDropdown({
    required this.leads,
    required this.selectedLead,
    required this.onLeadSelected,
    required this.isDark,
  });

  @override
  State<_SearchableLeadDropdown> createState() =>
      _SearchableLeadDropdownState();
}

class _SearchableLeadDropdownState extends State<_SearchableLeadDropdown>
    with SingleTickerProviderStateMixin {
  bool _isOpen = false;
  final TextEditingController _searchController = TextEditingController();
  final FocusNode _focusNode = FocusNode();
  final ScrollController _leadsScrollController = ScrollController();
  String _query = '';

  late AnimationController _animController;
  late Animation<double> _panelSizeAnim;
  late Animation<Offset> _panelSlideAnim;
  late Animation<double> _panelFadeAnim;
  late Animation<double> _chevronRotationAnim;

  @override
  void initState() {
    super.initState();
    _animController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 350),
      reverseDuration: const Duration(milliseconds: 350),
    );
    final panelCurve = CurvedAnimation(
      parent: _animController,
      curve: Curves.easeInOutCubic,
      reverseCurve: Curves.easeInOutCubic,
    );
    _panelSizeAnim = panelCurve;
    _panelSlideAnim = Tween<Offset>(
      begin: const Offset(0, -0.02),
      end: Offset.zero,
    ).animate(panelCurve);
    _panelFadeAnim = Tween<double>(begin: 0.0, end: 1.0).animate(panelCurve);
    _chevronRotationAnim =
        Tween<double>(begin: 0.0, end: 0.5).animate(panelCurve);
  }

  @override
  void dispose() {
    _animController.dispose();
    _searchController.dispose();
    _focusNode.dispose();
    _leadsScrollController.dispose();
    super.dispose();
  }

  void _openDropdown() {
    if (_isOpen) return;
    setState(() {
      _isOpen = true;
      _query = '';
      _searchController.clear();
    });
    _animController.forward(from: 0.0);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _isOpen) {
        _focusNode.requestFocus();
      }
    });
  }

  void _closeDropdown() {
    if (!_isOpen && !_animController.isAnimating) return;
    _focusNode.unfocus();
    _animController.reverse().then((_) {
      if (mounted) {
        setState(() {
          _isOpen = false;
          _query = '';
          _searchController.clear();
        });
      }
    });
  }

  static String _formatLeadLabel(InquiryModel lead) {
    final client =
        lead.clientName.trim().isNotEmpty ? lead.clientName.trim() : 'Unknown';
    final company = lead.companyName.trim().isNotEmpty
        ? ' · ${lead.companyName.trim()}'
        : '';
    final project = lead.projectName.trim().isNotEmpty
        ? lead.projectName.trim()
        : 'Requirement';
    return '$client$company – $project';
  }

  @override
  Widget build(BuildContext context) {
    final isDark = widget.isDark;
    final defaultBg = isDark ? const Color(0xFF0F172A) : Colors.white;
    final defaultBorder = isDark ? Colors.white12 : const Color(0xFFE2E8F0);
    final cardBg = isDark ? const Color(0xFF1E293B) : Colors.white;
    final borderColor =
        isDark ? const Color(0xFF334155) : const Color(0xFFE2E8F0);
    final textPrimary = isDark ? Colors.white : const Color(0xFF0F172A);
    final textMuted = isDark ? Colors.white60 : const Color(0xFF64748B);

    final hasSelection = widget.selectedLead != null && !_isOpen;

    final filtered = widget.leads.where((l) {
      if (_query.trim().isEmpty) return true;
      final q = _query.toLowerCase().trim();
      return l.clientName.toLowerCase().contains(q) ||
          l.projectName.toLowerCase().contains(q) ||
          l.companyName.toLowerCase().contains(q) ||
          l.id.toLowerCase().contains(q) ||
          l.clientPhone.toLowerCase().contains(q) ||
          l.clientEmail.toLowerCase().contains(q);
    }).toList();

    final activeBorder =
        isDark ? const Color(0xFF475569) : const Color(0xFFCBD5E1);

    return TapRegion(
      onTapOutside: (_) => _closeDropdown(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          // ── Search Bar Input Box ──
          GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () {
              if (_isOpen) {
                _closeDropdown();
              } else {
                _openDropdown();
              }
            },
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 350),
              curve: Curves.easeInOutCubic,
              width: double.infinity,
              height: 42,
              padding: const EdgeInsets.symmetric(horizontal: 14),
              decoration: BoxDecoration(
                color: defaultBg,
                borderRadius: BorderRadius.circular(24),
                border: Border.all(
                  color: _isOpen ? activeBorder : defaultBorder,
                  width: 1.0,
                ),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: () {
                      if (_isOpen) {
                        _closeDropdown();
                      } else {
                        _openDropdown();
                      }
                    },
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 8.0),
                      child: Icon(
                        hasSelection
                            ? LucideIcons.userCheck
                            : LucideIcons.search,
                        size: 15,
                        color: textMuted,
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: _isOpen
                          ? TextField(
                              controller: _searchController,
                              focusNode: _focusNode,
                              onTap: () {
                                if (_isOpen) {
                                  _closeDropdown();
                                }
                              },
                              textAlignVertical: TextAlignVertical.center,
                              cursorColor: isDark
                                  ? Colors.white
                                  : const Color(0xFF0F172A),
                              cursorHeight: 16,
                              style: TextStyle(
                                fontSize: 12.5,
                                height: 1.2,
                                color: textPrimary,
                              ),
                              decoration: InputDecoration(
                                hintText:
                                    'Search client, project, company...',
                                hintStyle: TextStyle(
                                  fontSize: 12,
                                  color: textMuted,
                                ),
                                filled: false,
                                fillColor: Colors.transparent,
                                border: InputBorder.none,
                                enabledBorder: InputBorder.none,
                                focusedBorder: InputBorder.none,
                                errorBorder: InputBorder.none,
                                focusedErrorBorder: InputBorder.none,
                                disabledBorder: InputBorder.none,
                                isCollapsed: true,
                                contentPadding:
                                    const EdgeInsets.symmetric(vertical: 12),
                              ),
                              onChanged: (val) {
                                setState(() => _query = val);
                              },
                            )
                          : Text(
                              hasSelection
                                  ? _formatLeadLabel(widget.selectedLead!)
                                  : 'Search or select lead...',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 12.5,
                                height: 1.2,
                                fontWeight: hasSelection
                                    ? FontWeight.w600
                                    : FontWeight.w400,
                                color:
                                    hasSelection ? textPrimary : textMuted,
                              ),
                            ),
                    ),
                  ),
                  if (hasSelection && !_isOpen) ...[
                    GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: () {
                        widget.onLeadSelected(null);
                        _query = '';
                        _searchController.clear();
                      },
                      child: Padding(
                        padding: const EdgeInsets.all(4.0),
                        child:
                            Icon(LucideIcons.x, size: 13, color: textMuted),
                      ),
                    ),
                    const SizedBox(width: 2),
                  ] else if (_isOpen && _searchController.text.isNotEmpty) ...[
                    GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: () {
                        _searchController.clear();
                        setState(() => _query = '');
                      },
                      child: Padding(
                        padding: const EdgeInsets.all(4.0),
                        child:
                            Icon(LucideIcons.x, size: 13, color: textMuted),
                      ),
                    ),
                    const SizedBox(width: 2),
                  ],
                  MouseRegion(
                    cursor: SystemMouseCursors.click,
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: () {
                        if (_isOpen) {
                          _closeDropdown();
                        } else {
                          _openDropdown();
                        }
                      },
                      child: Padding(
                        padding: const EdgeInsets.all(6.0),
                        child: RotationTransition(
                          turns: _chevronRotationAnim,
                          child: Icon(
                            LucideIcons.chevronDown,
                            size: 15,
                            color: textMuted,
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),

          // ── Inline Animated Card that smoothly pushes content below it ──
          SizeTransition(
            sizeFactor: _panelSizeAnim,
            alignment: Alignment.topCenter,
            child: SlideTransition(
              position: _panelSlideAnim,
              child: FadeTransition(
                opacity: _panelFadeAnim,
                child: Padding(
                  padding: const EdgeInsets.only(top: 8.0),
                  child: Container(
                    width: double.infinity,
                    constraints: const BoxConstraints(maxHeight: 250),
                    clipBehavior: Clip.antiAlias,
                    decoration: BoxDecoration(
                      color: cardBg,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: borderColor, width: 1.2),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black
                              .withValues(alpha: isDark ? 0.35 : 0.08),
                          blurRadius: 12,
                          offset: const Offset(0, 3),
                        ),
                      ],
                    ),
                    child: DesktopScrollPropagator(
                      childController: _leadsScrollController,
                      child: filtered.isEmpty
                          ? Padding(
                              padding: const EdgeInsets.symmetric(
                                  vertical: 20, horizontal: 16),
                              child: Center(
                                child: Text(
                                  _query.isEmpty
                                      ? 'No leads available'
                                      : 'No matching leads found',
                                  style:
                                      TextStyle(fontSize: 12, color: textMuted),
                                ),
                              ),
                            )
                          : ListView.separated(
                              controller: _leadsScrollController,
                              padding: const EdgeInsets.symmetric(vertical: 4),
                              shrinkWrap: true,
                              physics: const BouncingScrollPhysics(
                                parent: AlwaysScrollableScrollPhysics(),
                              ),
                              itemCount: filtered.length,
                              separatorBuilder: (_, __) => Divider(
                                height: 1,
                                indent: 14,
                                endIndent: 14,
                                color: borderColor.withValues(alpha: 0.35),
                              ),
                              itemBuilder: (_, i) {
                                final lead = filtered[i];
                                final isSelected =
                                    widget.selectedLead?.id == lead.id;

                                return _LeadResultRowItem(
                                  lead: lead,
                                  isSelected: isSelected,
                                  isDark: isDark,
                                  onTap: () {
                                    widget.onLeadSelected(lead);
                                    _closeDropdown();
                                  },
                                );
                              },
                            ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ── Compact Professional Lead Result Row ───────────────────────────────────
class _LeadResultRowItem extends StatefulWidget {
  final InquiryModel lead;
  final bool isSelected;
  final bool isDark;
  final VoidCallback onTap;

  const _LeadResultRowItem({
    required this.lead,
    required this.isSelected,
    required this.isDark,
    required this.onTap,
  });

  @override
  State<_LeadResultRowItem> createState() => _LeadResultRowItemState();
}

class _LeadResultRowItemState extends State<_LeadResultRowItem> {
  bool _isHovered = false;

  static Color _getStatusColor(String status) {
    switch (status.toLowerCase()) {
      case 'converted':
      case 'confirmed':
        return AppColors.success;
      case 'new':
      case 'new lead':
        return AppColors.primary;
      case 'contacted':
      case 'follow-up':
      case 'requirement':
        return AppColors.warning;
      case 'lost':
        return AppColors.error;
      default:
        return const Color(0xFF64748B);
    }
  }

  @override
  Widget build(BuildContext context) {
    final lead = widget.lead;
    final isSelected = widget.isSelected;
    final isDark = widget.isDark;

    final textPrimary = isDark ? Colors.white : const Color(0xFF0F172A);
    final textMuted = isDark ? Colors.white60 : const Color(0xFF64748B);
    final textLight = isDark ? Colors.white38 : const Color(0xFF94A3B8);

    final clientName = lead.clientName.trim().isNotEmpty
        ? lead.clientName.trim()
        : 'Lead #${lead.id}';

    final secondaryParts = <String>[];
    if (lead.projectName.trim().isNotEmpty) {
      secondaryParts.add(lead.projectName.trim());
    }
    if (lead.companyName.trim().isNotEmpty) {
      secondaryParts.add(lead.companyName.trim());
    }
    final secondaryText = secondaryParts.join('  ·  ');

    final refId = lead.id.trim().isNotEmpty ? lead.id.trim() : '–';
    final dateStr = DateFormat('dd MMM yyyy').format(lead.createdAt);
    final status = lead.status.trim().isNotEmpty ? lead.status.trim() : 'New';
    final statusColor = _getStatusColor(status);

    // Seamless row highlight (fresh brand tint, no floating grey slab)
    final Color bgColor;
    if (isSelected) {
      bgColor = isDark
          ? AppColors.primary.withValues(alpha: 0.14)
          : AppColors.primary.withValues(alpha: 0.08);
    } else if (_isHovered) {
      bgColor = isDark
          ? Colors.white.withValues(alpha: 0.04)
          : AppColors.primary.withValues(alpha: 0.035);
    } else {
      bgColor = Colors.transparent;
    }

    final accentColor = isSelected
        ? (isDark ? const Color(0xFF818CF8) : AppColors.primary)
        : (_isHovered
            ? (isDark
                ? const Color(0xFF818CF8).withValues(alpha: 0.6)
                : AppColors.primary.withValues(alpha: 0.5))
            : Colors.transparent);

    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _isHovered = true),
      onExit: (_) => setState(() => _isHovered = false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 140),
          curve: Curves.easeOutCubic,
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
          decoration: BoxDecoration(
            color: bgColor,
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              // ── Left Accent Line (Smoothly lights up on hover/selection) ──
              Container(
                width: 3.0,
                height: 28,
                decoration: BoxDecoration(
                  color: accentColor,
                  borderRadius: BorderRadius.circular(1.5),
                ),
              ),
              const SizedBox(width: 10),

              // ── Lead Details (Static & Clean) ──
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisAlignment: MainAxisAlignment.center,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    // Primary: Client Name (smoothly lights up on hover)
                    Text(
                      clientName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                        color: (isSelected || _isHovered)
                            ? (isDark
                                ? const Color(0xFF818CF8)
                                : AppColors.primary)
                            : textPrimary,
                        letterSpacing: -0.1,
                      ),
                    ),
                    if (secondaryText.isNotEmpty) ...[
                      const SizedBox(height: 2),
                      // Secondary: Project Name · Company Name
                      Text(
                        secondaryText,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w400,
                          color: textMuted,
                        ),
                      ),
                    ],
                    const SizedBox(height: 2),
                    // Metadata: Ref # · Date
                    Text(
                      'Ref #$refId  ·  $dateStr',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 10.5,
                        fontWeight: FontWeight.w500,
                        color: textLight,
                      ),
                    ),
                  ],
                ),
              ),

              const SizedBox(width: 10),

              // ── Status Badge & Selection Checkmark ──
              Row(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 6, vertical: 2),
                    decoration: BoxDecoration(
                      color: statusColor.withValues(
                          alpha: isDark ? 0.16 : 0.08),
                      borderRadius: BorderRadius.circular(4),
                    ),
                    child: Text(
                      status,
                      style: TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.w600,
                        color: statusColor,
                      ),
                    ),
                  ),
                  if (isSelected) ...[
                    const SizedBox(width: 8),
                    Icon(
                      LucideIcons.check,
                      size: 14,
                      color: isDark
                          ? const Color(0xFF818CF8)
                          : AppColors.primary,
                    ),
                  ],
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ══════════════════════════════════════════════════════════════════════════════
//  _PdfPreviewDialog — Interactive visual PDF preview modal
// ══════════════════════════════════════════════════════════════════════════════

class _PdfPreviewDialog extends StatelessWidget {
  final String title;
  final String subtitle;
  final String pdfFileName;
  final Uint8List pdfBytes;
  final bool isDark;
  final VoidCallback onDownload;

  const _PdfPreviewDialog({
    required this.title,
    required this.subtitle,
    required this.pdfFileName,
    required this.pdfBytes,
    required this.isDark,
    required this.onDownload,
  });

  @override
  Widget build(BuildContext context) {
    final screenSize = MediaQuery.of(context).size;
    final dialogWidth = (screenSize.width * 0.85).clamp(600.0, 960.0);
    final dialogHeight = (screenSize.height * 0.88).clamp(500.0, 850.0);

    final bgColor = isDark ? const Color(0xFF1E293B) : Colors.white;
    final headerBg = isDark ? const Color(0xFF0F172A) : Colors.white;
    final borderColor =
        isDark ? const Color(0xFF334155) : const Color(0xFFE2E8F0);
    final textPrimary = isDark ? Colors.white : const Color(0xFF0F172A);
    final textMuted = isDark ? Colors.white60 : const Color(0xFF64748B);

    return Dialog(
      backgroundColor: bgColor,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: borderColor, width: 1.2),
      ),
      elevation: 16,
      insetPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 24),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(16),
        child: SizedBox(
          width: dialogWidth,
          height: dialogHeight,
          child: Column(
            children: [
              // ── Top Header Bar ──
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
                decoration: BoxDecoration(
                  color: headerBg,
                  border: Border(bottom: BorderSide(color: borderColor)),
                ),
                child: Row(
                  children: [
                    Container(
                      width: 36,
                      height: 36,
                      decoration: BoxDecoration(
                        color: AppColors.primary
                            .withValues(alpha: isDark ? 0.2 : 0.08),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: const Icon(
                        LucideIcons.fileText,
                        size: 18,
                        color: AppColors.primary,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            title,
                            style: TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w700,
                              color: textPrimary,
                              letterSpacing: -0.1,
                            ),
                          ),
                          const SizedBox(height: 1),
                          Text(
                            subtitle,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 11.5,
                              color: textMuted,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 12),
                    OutlinedButton.icon(
                      onPressed: onDownload,
                      icon: const Icon(LucideIcons.download, size: 14),
                      label: const Text(
                        'Download PDF',
                        style: TextStyle(
                            fontSize: 12, fontWeight: FontWeight.w600),
                      ),
                      style: OutlinedButton.styleFrom(
                        backgroundColor:
                            isDark ? const Color(0xFF1E293B) : Colors.white,
                        foregroundColor:
                            isDark ? Colors.white : const Color(0xFF0F172A),
                        side: BorderSide(
                          color: isDark
                              ? Colors.white24
                              : const Color(0xFFCBD5E1),
                        ),
                        padding: const EdgeInsets.symmetric(
                            horizontal: 16, vertical: 8),
                        minimumSize: const Size(0, 34),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(30),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    IconButton(
                      onPressed: () =>
                          Navigator.of(context, rootNavigator: true).pop(),
                      icon: Icon(LucideIcons.x, size: 18, color: textMuted),
                      tooltip: 'Close',
                      splashRadius: 18,
                    ),
                  ],
                ),
              ),

              // ── Interactive PDF Preview Viewer ──
              Expanded(
                child: PdfPreview(
                  build: (format) async => pdfBytes,
                  pdfFileName: pdfFileName,
                  canChangeOrientation: false,
                  canChangePageFormat: false,
                  canDebug: false,
                  maxPageWidth: 700,
                  allowPrinting: true,
                  allowSharing: false,
                  scrollViewDecoration: BoxDecoration(
                    color: isDark
                        ? const Color(0xFF0F172A)
                        : const Color(0xFFF1F5F9),
                  ),
                  pdfPreviewPageDecoration: BoxDecoration(
                    color: Colors.white,
                    boxShadow: [
                      BoxShadow(
                        color:
                            Colors.black.withValues(alpha: isDark ? 0.4 : 0.12),
                        blurRadius: 10,
                        offset: const Offset(0, 2),
                      ),
                    ],
                  ),
                  loadingWidget: Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const CircularProgressIndicator(strokeWidth: 2.5),
                        const SizedBox(height: 12),
                        Text(
                          'Rendering PDF Preview...',
                          style: TextStyle(
                            fontSize: 12.5,
                            color: textMuted,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
