import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:font_awesome_flutter/font_awesome_flutter.dart';
import 'package:intl/intl.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:url_launcher/url_launcher.dart';

import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import '../../models/inquiry_model.dart';
import '../../providers/auth_provider.dart';
import '../../providers/inquiry_provider.dart';
import '../../theme/app_colors.dart';
import '../../utils/pdf_generator.dart';
import '../../utils/workspace_utils.dart';
import '../../widgets/common/custom_overlay_dropdown.dart';
import '../../widgets/dialogs/conversion_request_dialogs.dart';
import '../../widgets/dialogs/lead_pdf_preview_dialog.dart';
import '../../widgets/leads/sales_stage_stepper.dart';
import '../../widgets/common/apex_action_menu.dart';

// ─── Avatar Palette (matches Admin Lead deterministic gradients) ───────────
const _avatarGradients = [
  [Color(0xFF6366F1), Color(0xFF8B5CF6)],
  [Color(0xFF3B82F6), Color(0xFF06B6D4)],
  [Color(0xFF10B981), Color(0xFF34D399)],
  [Color(0xFFF59E0B), Color(0xFFF97316)],
  [Color(0xFFEF4444), Color(0xFFF97316)],
  [Color(0xFF8B5CF6), Color(0xFFEC4899)],
  [Color(0xFF14B8A6), Color(0xFF22D3EE)],
  [Color(0xFFF43F5E), Color(0xFFFB923C)],
  [Color(0xFF6366F1), Color(0xFF22D3EE)],
  [Color(0xFF84CC16), Color(0xFF22C55E)],
  [Color(0xFFA855F7), Color(0xFF3B82F6)],
  [Color(0xFFFFBA08), Color(0xFFF43F5E)],
];

List<Color> _gradientForId(String? avatarId, String fallbackName) {
  if (avatarId != null && avatarId.isNotEmpty) {
    final idx = int.tryParse(avatarId.replaceAll('avatar_', ''));
    if (idx != null && idx >= 1 && idx <= _avatarGradients.length) {
      return _avatarGradients[idx - 1];
    }
  }
  final hash = fallbackName.codeUnits.fold(0, (a, b) => a + b);
  return _avatarGradients[hash % _avatarGradients.length];
}

// ─── Status Colors ─────────────────────────────────────────────────────────
const _statusColors = {
  'Total': Color(0xFF6366F1),
  'New': Color(0xFF3B82F6),
  'Contacted': Color(0xFF0EA5E9),
  'Follow Up': Color(0xFFF59E0B),
  'Confirmed': Color(0xFF10B981),
  'Lost': Color(0xFFEF4444),
};

Color _statusColor(String s) {
  if (s == 'Follow-up') return const Color(0xFFF59E0B);
  if (s == 'Requirement') return const Color(0xFF8B5CF6);
  if (s == 'Converted') return const Color(0xFF6366F1);
  return _statusColors[s] ?? AppColors.primary;
}

// ===========================================================================
// Main Screen: EmployeeLeadsScreen
// ===========================================================================
class EmployeeLeadsScreen extends ConsumerStatefulWidget {
  final String? targetId;

  const EmployeeLeadsScreen({super.key, this.targetId});

  @override
  ConsumerState<EmployeeLeadsScreen> createState() =>
      _EmployeeLeadsScreenState();
}

class _EmployeeLeadsScreenState extends ConsumerState<EmployeeLeadsScreen> {
  String _searchQuery = '';
  String _filterStatus = 'All';
  String _sortOption = 'Newest';
  final _searchController = TextEditingController();
  final Set<String> _selectedLeadIds = {};
  final Map<String, GlobalKey> _leadKeys = {};
  final Set<String> _autoExpandedIds = {};
  String? _processedTargetId;

  // Local drag feedback state
  bool _isDraggingAnyLead = false;
  // Transient drag-and-drop order for current session (never persisted to backend/DB)
  List<String> _transientLeadOrder = [];

  @override
  void initState() {
    super.initState();
    _checkTargetId();
  }

  @override
  void didUpdateWidget(covariant EmployeeLeadsScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    _checkTargetId();
  }

  void _checkTargetId() {
    final targetId = widget.targetId;
    if (targetId != null &&
        targetId.isNotEmpty &&
        targetId != _processedTargetId) {
      _processedTargetId = targetId;
      _searchController.clear();
      _searchQuery = '';
      _filterStatus = 'All';
      _autoExpandedIds.add(targetId);

      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        final allLeads = ref.read(leadsProvider).leads;
        final exists = allLeads.any((l) => l.id == targetId);
        if (!exists) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Related lead record is no longer available.'),
              backgroundColor: AppColors.error,
              behavior: SnackBarBehavior.floating,
            ),
          );
          return;
        }
        final key = _leadKeys[targetId];
        if (key?.currentContext != null) {
          Scrollable.ensureVisible(
            key!.currentContext!,
            duration: const Duration(milliseconds: 500),
            curve: Curves.easeInOut,
            alignment: 0.3,
          );
        }
      });
    }
  }

  void _toggleSelection(String id) {
    setState(() {
      if (_selectedLeadIds.contains(id)) {
        _selectedLeadIds.remove(id);
      } else {
        _selectedLeadIds.add(id);
      }
    });
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  List<InquiryModel> _filterAndSort(List<InquiryModel> rawLeads) {
    var list = List<InquiryModel>.from(rawLeads);

    // Status filter
    if (_filterStatus != 'All') {
      list = list.where((l) {
        if (_filterStatus == 'Follow Up') {
          return l.status == 'Follow Up' || l.status == 'Follow-up';
        }
        return l.status.toLowerCase() == _filterStatus.toLowerCase();
      }).toList();
    }

    // Search query
    final q = _searchQuery.toLowerCase().trim();
    if (q.isNotEmpty) {
      list = list.where((l) {
        final nameMatch = l.clientName.toLowerCase().contains(q);
        final companyMatch = l.companyName.toLowerCase().contains(q);
        final phoneMatch = l.clientPhone.contains(q);
        final projectMatch = l.projectName.toLowerCase().contains(q);
        final reqMatch = (l.requirements ?? '').toLowerCase().contains(q);
        final detailMatch = l.details.toLowerCase().contains(q);
        return nameMatch ||
            companyMatch ||
            phoneMatch ||
            projectMatch ||
            reqMatch ||
            detailMatch;
      }).toList();
    }

    // If Custom sort is active from a drag reorder, respect the transient order
    if (_sortOption == 'Custom' && _transientLeadOrder.isNotEmpty) {
      list.sort((a, b) {
        final aIdx = _transientLeadOrder.indexOf(a.id);
        final bIdx = _transientLeadOrder.indexOf(b.id);
        if (aIdx == -1 && bIdx == -1) return 0;
        if (aIdx == -1) return 1;
        if (bIdx == -1) return -1;
        return aIdx.compareTo(bIdx);
      });
      return list;
    }

    // Sorting (client-side presentation sort without altering backend ordering)
    switch (_sortOption) {
      case 'Newest':
        list.sort((a, b) => b.createdAt.compareTo(a.createdAt));
        break;
      case 'Oldest':
        list.sort((a, b) => a.createdAt.compareTo(b.createdAt));
        break;
      case 'Recently Updated':
        list.sort((a, b) {
          final aTime = a.updatedAt ?? a.createdAt;
          final bTime = b.updatedAt ?? b.createdAt;
          return bTime.compareTo(aTime);
        });
        break;
      case 'Client Name A–Z':
        list.sort((a, b) =>
            a.clientName.toLowerCase().compareTo(b.clientName.toLowerCase()));
        break;
    }

    return list;
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final leadsState = ref.watch(leadsProvider);
    final currentUser = ref.watch(currentUserProvider).asData?.value;
    final empId = currentUser?.employeeId;

    // Filter leads assigned and visible to logged-in employee (strict security preserved)
    final myLeads = leadsState.leads.where((l) {
      if (!l.isVisibleToEmployee) return false;
      if (empId != null && empId.isNotEmpty) {
        return l.assignedEmployeeId == empId ||
            (currentUser?.name != null &&
                l.assignedEmployeeName == currentUser!.name);
      }
      return l.handlerType == 'EMPLOYEE' &&
          l.assignedEmployeeId != null &&
          l.assignedEmployeeId!.isNotEmpty;
    }).toList();

    final filtered = _filterAndSort(myLeads);
    final total = myLeads.length;

    // Counts for the 6 pill cards
    final byStatus = <String, int>{
      'New': myLeads.where((l) => l.status == 'New').length,
      'Contacted': myLeads.where((l) => l.status == 'Contacted').length,
      'Follow Up': myLeads
          .where((l) => l.status == 'Follow Up' || l.status == 'Follow-up')
          .length,
      'Confirmed': myLeads.where((l) => l.status == 'Confirmed').length,
      'Lost': myLeads.where((l) => l.status == 'Lost').length,
    };

    return Scaffold(
      backgroundColor:
          isDark ? AppColors.backgroundDark : AppColors.backgroundLight,
      body: MouseRegion(
        cursor:
            _isDraggingAnyLead ? SystemMouseCursors.grab : MouseCursor.defer,
        child: Listener(
          onPointerUp: (_) {
            if (_isDraggingAnyLead) setState(() => _isDraggingAnyLead = false);
          },
          onPointerCancel: (_) {
            if (_isDraggingAnyLead) setState(() => _isDraggingAnyLead = false);
          },
          child: RefreshIndicator(
            onRefresh: () => ref.read(leadsProvider.notifier).refresh(),
            child: SingleChildScrollView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.symmetric(
                horizontal: 32.0,
                vertical: 24.0,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // ─── Header ──────────────────────────────────────────────
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'My Leads',
                              style: Theme.of(context)
                                  .textTheme
                                  .headlineMedium
                                  ?.copyWith(
                                    fontWeight: FontWeight.bold,
                                  ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              'Manage your assigned leads, follow-ups, and opportunities.',
                              style: Theme.of(context)
                                  .textTheme
                                  .bodyLarge
                                  ?.copyWith(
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
                  const SizedBox(height: 24),

                  // ─── 6 Status Summary Cards (Fully Pill Rounded: 999) ────
                  _buildCounterRow(context, isDark, total, byStatus),
                  const SizedBox(height: 24),

                  // ─── Search + Sort Toolbar ───────────────────────────────
                  _buildSearchAndSort(context, isDark, filtered.length, total),
                  const SizedBox(height: 24),

                  // ─── Lead List Content ───────────────────────────────────
                  if (leadsState.isLoading && myLeads.isEmpty)
                    const Center(
                      child: Padding(
                        padding: EdgeInsets.symmetric(vertical: 60),
                        child: CircularProgressIndicator(),
                      ),
                    )
                  else if (leadsState.error != null && myLeads.isEmpty)
                    Center(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 60),
                        child: Column(
                          children: [
                            Icon(
                              LucideIcons.alertCircle,
                              size: 48,
                              color: AppColors.error.withValues(alpha: 0.7),
                            ),
                            const SizedBox(height: 12),
                            const Text(
                              'Could not load your leads',
                              style: TextStyle(
                                color: AppColors.error,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                            const SizedBox(height: 8),
                            TextButton(
                              onPressed: () =>
                                  ref.read(leadsProvider.notifier).refresh(),
                              child: const Text('Retry'),
                            ),
                          ],
                        ),
                      ),
                    )
                  else if (filtered.isEmpty)
                    Center(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 60),
                        child: Column(
                          children: [
                            Icon(
                              LucideIcons.inbox,
                              size: 56,
                              color: Colors.grey.shade400,
                            ),
                            const SizedBox(height: 16),
                            Text(
                              _filterStatus != 'All'
                                  ? 'No $_filterStatus Leads'
                                  : (_searchQuery.isNotEmpty
                                      ? 'No leads match your search'
                                      : 'No assigned leads found'),
                              style: TextStyle(
                                fontSize: 18,
                                fontWeight: FontWeight.bold,
                                color: isDark
                                    ? Colors.white70
                                    : Colors.grey.shade700,
                              ),
                            ),
                            const SizedBox(height: 8),
                            Text(
                              _filterStatus != 'All'
                                  ? 'There are currently no assigned leads in $_filterStatus status.'
                                  : 'New leads assigned to you will appear here.',
                              style: TextStyle(
                                fontSize: 13.5,
                                color: isDark
                                    ? AppColors.textSecondaryDark
                                    : AppColors.textSecondaryLight,
                              ),
                            ),
                          ],
                        ),
                      ),
                    )
                  else
                    ReorderableListView.builder(
                      shrinkWrap: true,
                      physics: const NeverScrollableScrollPhysics(),
                      buildDefaultDragHandles: false,
                      // ignore: deprecated_member_use
                      onReorder: (oldIndex, newIndex) {
                        final targetIndex =
                            newIndex > oldIndex ? newIndex - 1 : newIndex;
                        setState(() {
                          _isDraggingAnyLead = false;
                          _sortOption = 'Custom';
                          final currentIds = filtered.map((l) => l.id).toList();
                          final movedId = currentIds.removeAt(oldIndex);
                          currentIds.insert(targetIndex, movedId);
                          _transientLeadOrder = currentIds;
                        });
                      },
                      proxyDecorator: (child, index, animation) {
                        if (!_isDraggingAnyLead) {
                          WidgetsBinding.instance.addPostFrameCallback((_) {
                            if (mounted && !_isDraggingAnyLead) {
                              setState(() => _isDraggingAnyLead = true);
                            }
                          });
                        }
                        return AnimatedBuilder(
                          animation: animation,
                          builder: (context, child) {
                            final animValue =
                                Curves.easeInOut.transform(animation.value);
                            final scale = 1.0 + (0.02 * animValue);
                            return Transform.scale(
                              scale: scale,
                              child: MouseRegion(
                                cursor: SystemMouseCursors.grab,
                                child: Material(
                                  elevation: 8 * animValue,
                                  color: Colors.transparent,
                                  shadowColor:
                                      Colors.black.withValues(alpha: 0.5),
                                  borderRadius: BorderRadius.circular(16),
                                  child: child,
                                ),
                              ),
                            );
                          },
                          child: child,
                        );
                      },
                      itemCount: filtered.length,
                      itemBuilder: (context, index) {
                        final lead = filtered[index];
                        return KeyedSubtree(
                          key: ValueKey(lead.id),
                          child: _EmployeeLeadCard(
                            key: _leadKeys.putIfAbsent(
                                lead.id, () => GlobalKey()),
                            lead: lead,
                            index: index,
                            initialExpanded: _autoExpandedIds.contains(lead.id),
                            isSelected: _selectedLeadIds.contains(lead.id),
                            onSelect: () => _toggleSelection(lead.id),
                            onDragStart: () {
                              if (mounted) {
                                setState(() => _isDraggingAnyLead = true);
                              }
                            },
                            onDragEnd: () {
                              if (mounted) {
                                setState(() => _isDraggingAnyLead = false);
                              }
                            },
                          ),
                        );
                      },
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  // ─── Six Status Summary Cards (Fully Pill: BorderRadius 999) ─────────────
  Widget _buildCounterRow(
    BuildContext context,
    bool isDark,
    int total,
    Map<String, int> byStatus,
  ) {
    final chips = [
      ('Total', total, const Color(0xFF6366F1), 'All'),
      ('New', byStatus['New'] ?? 0, const Color(0xFF3B82F6), 'New'),
      (
        'Contacted',
        byStatus['Contacted'] ?? 0,
        const Color(0xFF0EA5E9),
        'Contacted'
      ),
      (
        'Follow Up',
        byStatus['Follow Up'] ?? 0,
        const Color(0xFFF59E0B),
        'Follow Up'
      ),
      (
        'Confirmed',
        byStatus['Confirmed'] ?? 0,
        const Color(0xFF10B981),
        'Confirmed'
      ),
      ('Lost', byStatus['Lost'] ?? 0, const Color(0xFFEF4444), 'Lost'),
    ];

    return LayoutBuilder(
      builder: (context, constraints) {
        final isWide = constraints.maxWidth > 960;
        if (isWide) {
          return Row(
            children: chips.asMap().entries.map((entry) {
              final (label, count, color, filterVal) = entry.value;
              final isSelected = _filterStatus == filterVal;
              return Expanded(
                child: Padding(
                  padding: EdgeInsets.only(
                    right: entry.key == chips.length - 1 ? 0 : 10.0,
                  ),
                  child: _EmployeePillSummaryCard(
                    key: ValueKey(filterVal),
                    label: label,
                    count: count,
                    color: color,
                    filterVal: filterVal,
                    isSelected: isSelected,
                    isDark: isDark,
                    onTap: () => setState(() => _filterStatus = filterVal),
                  ),
                ),
              );
            }).toList(),
          );
        } else if (constraints.maxWidth > 620) {
          final itemWidth = (constraints.maxWidth - 20) / 3;
          return Wrap(
            spacing: 10,
            runSpacing: 10,
            children: chips.map((chip) {
              final (label, count, color, filterVal) = chip;
              final isSelected = _filterStatus == filterVal;
              return SizedBox(
                width: itemWidth,
                child: _EmployeePillSummaryCard(
                  key: ValueKey(filterVal),
                  label: label,
                  count: count,
                  color: color,
                  filterVal: filterVal,
                  isSelected: isSelected,
                  isDark: isDark,
                  onTap: () => setState(() => _filterStatus = filterVal),
                ),
              );
            }).toList(),
          );
        } else {
          final itemWidth = (constraints.maxWidth - 12) / 2;
          return Wrap(
            spacing: 12,
            runSpacing: 12,
            children: chips.map((chip) {
              final (label, count, color, filterVal) = chip;
              final isSelected = _filterStatus == filterVal;
              return SizedBox(
                width: itemWidth,
                child: _EmployeePillSummaryCard(
                  key: ValueKey(filterVal),
                  label: label,
                  count: count,
                  color: color,
                  filterVal: filterVal,
                  isSelected: isSelected,
                  isDark: isDark,
                  onTap: () => setState(() => _filterStatus = filterVal),
                ),
              );
            }).toList(),
          );
        }
      },
    );
  }

  // ─── Search & Sort Bar ───────────────────────────────────────────────────
  Widget _buildSearchAndSort(
    BuildContext context,
    bool isDark,
    int filteredCount,
    int totalCount,
  ) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: SizedBox(
                height: 44,
                child: TextField(
                  controller: _searchController,
                  onChanged: (v) => setState(() => _searchQuery = v),
                  decoration: InputDecoration(
                    hintText:
                        'Search leads by name, company, phone, project...',
                    hintStyle: TextStyle(
                      fontSize: 13.5,
                      color: isDark ? Colors.white38 : Colors.grey.shade500,
                    ),
                    prefixIcon: const Icon(LucideIcons.search, size: 18),
                    suffixIcon: _searchQuery.isNotEmpty
                        ? IconButton(
                            icon: const Icon(LucideIcons.x, size: 16),
                            onPressed: () {
                              _searchController.clear();
                              setState(() => _searchQuery = '');
                            },
                          )
                        : null,
                    filled: true,
                    fillColor: isDark
                        ? Colors.white.withValues(alpha: 0.04)
                        : Colors.white,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(999),
                      borderSide: BorderSide(
                        color: isDark
                            ? Colors.white.withValues(alpha: 0.1)
                            : Colors.grey.shade200,
                      ),
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(999),
                      borderSide: BorderSide(
                        color: isDark
                            ? Colors.white.withValues(alpha: 0.1)
                            : Colors.grey.shade200,
                      ),
                    ),
                    focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(999),
                      borderSide: const BorderSide(
                        color: AppColors.primary,
                        width: 1.5,
                      ),
                    ),
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 20,
                      vertical: 0,
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(width: 12),
            Container(
              height: 44,
              width: 185,
              decoration: BoxDecoration(
                color: isDark
                    ? Colors.white.withValues(alpha: 0.04)
                    : Colors.white,
                borderRadius: BorderRadius.circular(999),
                border: Border.all(
                  color: isDark
                      ? Colors.white.withValues(alpha: 0.1)
                      : Colors.grey.shade200,
                ),
              ),
              child: Material(
                color: Colors.transparent,
                borderRadius: BorderRadius.circular(999),
                clipBehavior: Clip.antiAlias,
                child: PopupMenuButton<String>(
                  initialValue: _sortOption,
                  tooltip: 'Sort Leads',
                  color: isDark ? AppColors.surfaceDark : Colors.white,
                  shape: apexPopupMenuShape(isDark),
                  elevation: 8,
                  position: PopupMenuPosition.under,
                  offset: const Offset(0, 6),
                  onSelected: (v) {
                    setState(() {
                      _sortOption = v;
                      _transientLeadOrder.clear();
                    });
                  },
                  itemBuilder: (context) {
                    return [
                      'Newest',
                      'Oldest',
                      'Recently Updated',
                      'Client Name A–Z',
                    ].map((opt) {
                      final isSel = _sortOption == opt;
                      return PopupMenuItem<String>(
                        value: opt,
                        height: 38,
                        padding: EdgeInsets.zero,
                        mouseCursor: SystemMouseCursors.click,
                        child: ApexMenuHoverTile(
                          label: opt,
                          isDark: isDark,
                          isSelected: isSel,
                          trailing: isSel
                              ? const Icon(LucideIcons.check,
                                  size: 15, color: AppColors.primary)
                              : null,
                        ),
                      );
                    }).toList();
                  },
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 14),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Row(
                          children: [
                            Icon(
                              LucideIcons.arrowUpDown,
                              size: 15,
                              color: isDark
                                  ? Colors.white60
                                  : Colors.grey.shade600,
                            ),
                            const SizedBox(width: 8),
                            Text(
                              _sortOption,
                              style: TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w500,
                                color: isDark
                                    ? AppColors.textPrimaryDark
                                    : AppColors.textPrimaryLight,
                              ),
                            ),
                          ],
                        ),
                        Icon(
                          LucideIcons.chevronDown,
                          size: 14,
                          color: isDark ? Colors.white54 : Colors.grey.shade600,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        Padding(
          padding: const EdgeInsets.only(left: 4),
          child: Text(
            'Showing $filteredCount of $totalCount assigned leads',
            style: TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w500,
              color: isDark
                  ? AppColors.textSecondaryDark
                  : AppColors.textSecondaryLight,
            ),
          ),
        ),
      ],
    );
  }
}

// ===========================================================================
// Pill-Shaped Status Summary Card (BorderRadius 999)
// ===========================================================================
class _EmployeePillSummaryCard extends StatefulWidget {
  final String label;
  final int count;
  final Color color;
  final String filterVal;
  final bool isSelected;
  final bool isDark;
  final VoidCallback onTap;

  const _EmployeePillSummaryCard({
    super.key,
    required this.label,
    required this.count,
    required this.color,
    required this.filterVal,
    required this.isSelected,
    required this.isDark,
    required this.onTap,
  });

  @override
  State<_EmployeePillSummaryCard> createState() =>
      _EmployeePillSummaryCardState();
}

class _EmployeePillSummaryCardState extends State<_EmployeePillSummaryCard> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final isSelected = widget.isSelected;
    final color = widget.color;
    final isActive = isSelected || _hovered;

    final textStyle = TextStyle(
      fontSize: 12.0,
      fontWeight: isActive ? FontWeight.w700 : FontWeight.w600,
      letterSpacing: 0.3,
    );

    final tp = TextPainter(
      text: TextSpan(text: widget.label, style: textStyle),
      textDirection: Directionality.of(context),
      textScaler: MediaQuery.textScalerOf(context),
    )..layout();
    final textLineWidth = tp.width;

    return MouseRegion(
      onEnter: (_) {
        if (mounted) setState(() => _hovered = true);
      },
      onExit: (_) {
        if (mounted) setState(() => _hovered = false);
      },
      cursor: SystemMouseCursors.click,
      child: GestureDetector(
        onTap: widget.onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 120),
          curve: Curves.easeOutCubic,
          height: 38,
          padding: const EdgeInsets.symmetric(horizontal: 14),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(18),
            color: isSelected
                ? color.withValues(alpha: widget.isDark ? 0.12 : 0.04)
                : (widget.isDark ? AppColors.surfaceDark : Colors.white),
            border: Border.all(
              color: isSelected
                  ? color.withValues(alpha: widget.isDark ? 0.55 : 0.38)
                  : (widget.isDark
                      ? Colors.white.withValues(alpha: 0.08)
                      : Colors.grey.shade200),
              width: 1.0,
            ),
            boxShadow: [
              if (isSelected)
                BoxShadow(
                  color: color.withValues(alpha: 0.05),
                  blurRadius: 4,
                  offset: const Offset(0, 1),
                )
              else if (!widget.isDark)
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.02),
                  blurRadius: 3,
                  offset: const Offset(0, 1),
                ),
            ],
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    widget.label,
                    style: TextStyle(
                      fontSize: 12.0,
                      color: isActive
                          ? (widget.isDark ? Colors.white : color)
                          : (widget.isDark
                              ? AppColors.textSecondaryDark
                              : AppColors.textSecondaryLight),
                      fontWeight:
                          isActive ? FontWeight.w700 : FontWeight.w600,
                      letterSpacing: 0.3,
                    ),
                  ),
                  const SizedBox(height: 2),
                  AnimatedContainer(
                    duration: const Duration(milliseconds: 140),
                    curve: Curves.easeOutCubic,
                    height: 2.0,
                    width: isActive ? textLineWidth : 0.0,
                    decoration: BoxDecoration(
                      color: color,
                      borderRadius: BorderRadius.circular(1),
                      boxShadow: [
                        BoxShadow(
                          color: isActive
                              ? color.withValues(alpha: 0.35)
                              : Colors.transparent,
                          blurRadius: 2,
                          offset: const Offset(0, 0.5),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(width: 8),
              AnimatedSwitcher(
                duration: const Duration(milliseconds: 160),
                transitionBuilder: (child, animation) {
                  return ScaleTransition(scale: animation, child: child);
                },
                child: Text(
                  '${widget.count}',
                  key: ValueKey('${widget.label}_${widget.count}'),
                  style: TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 13.0,
                    color: isActive ? color : color.withValues(alpha: 0.85),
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

// ===========================================================================
// Reorder Drag Handle (Visual treatment matching Admin)
// ===========================================================================
class _EmployeeLeadDragHandle extends StatefulWidget {
  final int index;
  final VoidCallback? onDragStart;
  final VoidCallback? onDragEnd;
  final ValueChanged<bool>? onHoverChange;

  const _EmployeeLeadDragHandle({
    required this.index,
    this.onDragStart,
    this.onDragEnd,
    this.onHoverChange,
  });

  @override
  State<_EmployeeLeadDragHandle> createState() =>
      _EmployeeLeadDragHandleState();
}

class _EmployeeLeadDragHandleState extends State<_EmployeeLeadDragHandle> {
  bool _isHovered = false;
  bool _isDragging = false;

  void _updateHover(bool hovered) {
    if (mounted) {
      setState(() => _isHovered = hovered);
      widget.onHoverChange?.call(hovered);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return MouseRegion(
      cursor: (_isHovered || _isDragging)
          ? SystemMouseCursors.grab
          : SystemMouseCursors.basic,
      onEnter: (_) => _updateHover(true),
      onExit: (_) => _updateHover(false),
      child: ReorderableDragStartListener(
        index: widget.index,
        child: Listener(
          onPointerDown: (_) {
            if (mounted) {
              setState(() => _isDragging = true);
              widget.onDragStart?.call();
            }
          },
          onPointerUp: (_) {
            if (mounted) {
              setState(() => _isDragging = false);
              widget.onDragEnd?.call();
            }
          },
          onPointerCancel: (_) {
            if (mounted) {
              setState(() => _isDragging = false);
              widget.onDragEnd?.call();
            }
          },
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 8),
            color: Colors.transparent,
            child: Icon(
              LucideIcons.gripVertical,
              size: 20,
              color: (_isHovered || _isDragging)
                  ? AppColors.primary
                  : (isDark ? Colors.white38 : Colors.grey.shade400),
            ),
          ),
        ),
      ),
    );
  }
}

// ===========================================================================
// Employee Lead Card (Accordion with Staggered Entrance & Rich Details)
// ===========================================================================
class _EmployeeLeadCard extends ConsumerStatefulWidget {
  final InquiryModel lead;
  final int index;
  final bool isSelected;
  final bool initialExpanded;
  final VoidCallback onSelect;
  final VoidCallback? onDragStart;
  final VoidCallback? onDragEnd;

  const _EmployeeLeadCard({
    super.key,
    required this.lead,
    required this.index,
    required this.isSelected,
    this.initialExpanded = false,
    required this.onSelect,
    this.onDragStart,
    this.onDragEnd,
  });

  @override
  ConsumerState<_EmployeeLeadCard> createState() => _EmployeeLeadCardState();
}

class _EmployeeLeadCardState extends ConsumerState<_EmployeeLeadCard>
    with TickerProviderStateMixin {
  bool _isExpanded = false;
  bool _isCardHovered = false;
  bool _isDragHandleHovered = false;
  bool _isEditingRequirement = false;
  bool _isSavingRequirement = false;
  bool _isGeneratingPdf = false;
  bool _isPreviewingPdf = false;
  bool _isFollowUpAccordionOpen = false;
  bool _detailsLoaded = false;
  final TextEditingController _reqEditController = TextEditingController();

  late AnimationController _entranceController;
  late Animation<double> _entranceFade;
  late Animation<Offset> _entranceSlide;

  String _getLeadRequirement(InquiryModel lead) {
    final r = (lead.requirements ?? '').trim();
    final d = lead.details.trim();
    final p = lead.projectName.trim();
    if (r.isNotEmpty &&
        r != p &&
        r != 'Project Inquiry' &&
        !r.toLowerCase().startsWith('cloud erp')) {
      return r;
    }
    if (d.isNotEmpty &&
        d != p &&
        d != 'Project Inquiry' &&
        !d.toLowerCase().startsWith('cloud erp')) {
      return d;
    }
    return r.isNotEmpty ? r : (d.isNotEmpty ? d : '');
  }

  @override
  void initState() {
    super.initState();
    _reqEditController.text = _getLeadRequirement(widget.lead);
    if (widget.initialExpanded) {
      _isExpanded = true;
      _loadDetails();
    }
    _entranceController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 400),
    );
    _entranceFade =
        CurvedAnimation(parent: _entranceController, curve: Curves.easeOut);
    _entranceSlide =
        Tween<Offset>(begin: const Offset(0, 0.15), end: Offset.zero).animate(
      CurvedAnimation(
        parent: _entranceController,
        curve: Curves.easeOutCubic,
      ),
    );

    Future.delayed(Duration(milliseconds: 50 * math.min(widget.index, 8)), () {
      if (mounted) _entranceController.forward();
    });
  }

  @override
  void didUpdateWidget(covariant _EmployeeLeadCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!_isEditingRequirement) {
      final newText = _getLeadRequirement(widget.lead);
      if (_reqEditController.text != newText) {
        _reqEditController.text = newText;
      }
    }
  }

  @override
  void dispose() {
    _reqEditController.dispose();
    _entranceController.dispose();
    super.dispose();
  }

  void _toggleExpanded() {
    setState(() => _isExpanded = !_isExpanded);
    if (_isExpanded && !_detailsLoaded) {
      _loadDetails();
    }
  }

  Future<void> _loadDetails() async {
    final id = widget.lead.id;
    await Future.wait<void>([
      ref.read(leadsProvider.notifier).loadFollowUps(id),
      ref.read(leadsProvider.notifier).loadContacts(id),
    ]);
    if (mounted) setState(() => _detailsLoaded = true);
  }

  @override
  Widget build(BuildContext context) {
    final leads = ref.watch(leadsProvider).leads;
    final lead = leads.firstWhere(
      (l) => l.id == widget.lead.id,
      orElse: () => widget.lead,
    );
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bool effectiveHover =
        !_isExpanded && _isCardHovered && !_isDragHandleHovered;

    return FadeTransition(
      opacity: _entranceFade,
      child: SlideTransition(
        position: _entranceSlide,
        child: MouseRegion(
          onEnter: (_) {
            if (mounted) setState(() => _isCardHovered = true);
          },
          onExit: (_) {
            if (mounted) setState(() => _isCardHovered = false);
          },
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 200),
            margin: const EdgeInsets.only(bottom: 12),
            transform: Matrix4.translationValues(0, effectiveHover ? -2 : 0, 0),
            decoration: BoxDecoration(
              color: isDark ? AppColors.surfaceDark : Colors.white,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(
                color: widget.isSelected
                    ? AppColors.primary.withValues(alpha: isDark ? 0.55 : 0.38)
                    : (_isExpanded
                        ? AppColors.primary.withValues(alpha: 0.45)
                        : (effectiveHover
                            ? AppColors.primary.withValues(alpha: 0.35)
                            : (isDark
                                ? Colors.white.withValues(alpha: 0.08)
                                : Colors.black.withValues(alpha: 0.06)))),
                width: 1.0,
              ),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(
                    alpha: widget.isSelected
                        ? 0.12
                        : (_isExpanded
                            ? (isDark ? 0.30 : 0.09)
                            : (effectiveHover
                                ? (isDark ? 0.25 : 0.07)
                                : (isDark ? 0.15 : 0.03))),
                  ),
                  blurRadius: _isExpanded ? 16 : (effectiveHover ? 12 : 6),
                  offset: const Offset(0, 2),
                ),
              ],
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // ─── Collapsed Header Row ─────────────────────────────────
                Material(
                  color: Colors.transparent,
                  borderRadius: BorderRadius.circular(16),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(16),
                    splashColor: Colors.transparent,
                    highlightColor: Colors.transparent,
                    hoverColor: Colors.transparent,
                    focusColor: Colors.transparent,
                    onTap: _toggleExpanded,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 14,
                      ),
                      child: Row(
                        children: [
                          _EmployeeLeadDragHandle(
                            index: widget.index,
                            onDragStart: widget.onDragStart,
                            onDragEnd: widget.onDragEnd,
                            onHoverChange: (hovered) {
                              if (mounted) {
                                setState(() => _isDragHandleHovered = hovered);
                              }
                            },
                          ),
                          const SizedBox(width: 4),
                          Checkbox(
                            value: widget.isSelected,
                            onChanged: (_) => widget.onSelect(),
                            activeColor: AppColors.primary,
                            mouseCursor: SystemMouseCursors.click,
                            splashRadius: 0,
                            overlayColor: const WidgetStatePropertyAll(
                                Colors.transparent),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(4),
                            ),
                          ),
                          const SizedBox(width: 6),
                          _buildAvatar(lead, isDark, effectiveHover),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    Flexible(
                                      child: Text(
                                        lead.clientName,
                                        style: const TextStyle(
                                          fontWeight: FontWeight.bold,
                                          fontSize: 15.5,
                                        ),
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                    ),
                                    if (lead.companyName.isNotEmpty) ...[
                                      const SizedBox(width: 6),
                                      Flexible(
                                        child: Text(
                                          '• ${lead.companyName}',
                                          style: TextStyle(
                                            fontSize: 13,
                                            color: isDark
                                                ? AppColors.textSecondaryDark
                                                : AppColors.textSecondaryLight,
                                          ),
                                          overflow: TextOverflow.ellipsis,
                                        ),
                                      ),
                                    ],
                                  ],
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  lead.projectName.isNotEmpty
                                      ? lead.projectName
                                      : (lead.details.isNotEmpty
                                          ? lead.details
                                          : 'Assigned Lead'),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 13,
                                    color: isDark
                                        ? AppColors.textSecondaryDark
                                        : AppColors.textSecondaryLight,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 8),
                          _StatusBadge(status: lead.status),
                          if (lead.projectId != null &&
                              lead.projectId!.isNotEmpty) ...[
                            const SizedBox(width: 8),
                            InkWell(
                              onTap: () => context
                                  .go('/employee/projects/${lead.projectId}'),
                              borderRadius: BorderRadius.circular(16),
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 8, vertical: 3.5),
                                decoration: BoxDecoration(
                                  color: const Color(0xFF10B981)
                                      .withValues(alpha: 0.12),
                                  borderRadius: BorderRadius.circular(16),
                                  border: Border.all(
                                    color: const Color(0xFF10B981)
                                        .withValues(alpha: 0.35),
                                  ),
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    const Icon(LucideIcons.folderCheck,
                                        size: 12, color: Color(0xFF10B981)),
                                    const SizedBox(width: 4),
                                    Text(
                                      'Project #${lead.projectId}',
                                      style: const TextStyle(
                                        fontSize: 11,
                                        fontWeight: FontWeight.bold,
                                        color: Color(0xFF059669),
                                      ),
                                    ),
                                    const SizedBox(width: 2),
                                    const Icon(LucideIcons.arrowUpRight,
                                        size: 10, color: Color(0xFF059669)),
                                  ],
                                ),
                              ),
                            ),
                          ],
                          const SizedBox(width: 10),
                          AnimatedRotation(
                            turns: _isExpanded ? 0.5 : 0,
                            duration: const Duration(milliseconds: 350),
                            curve: Curves.easeInOutCubic,
                            child: Icon(
                              LucideIcons.chevronDown,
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

                // ─── Expanded Body (Inline Expansion) ─────────────────────
                AnimatedSize(
                  duration: const Duration(milliseconds: 350),
                  curve: Curves.easeInOutCubic,
                  clipBehavior: Clip.antiAlias,
                  alignment: Alignment.topCenter,
                  child: _isExpanded
                      ? _buildExpandedBody(context, lead, isDark)
                      : const SizedBox.shrink(),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildAvatar(InquiryModel lead, bool isDark, bool isHovered) {
    final colors = _gradientForId(lead.avatarId, lead.clientName);
    return AnimatedScale(
      scale: isHovered ? 1.04 : 1.0,
      duration: const Duration(milliseconds: 180),
      child: Container(
        width: 34,
        height: 34,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          gradient: LinearGradient(
            colors: colors,
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
          boxShadow: [
            BoxShadow(
              color: colors.first.withValues(alpha: 0.25),
              blurRadius: 6,
              offset: const Offset(0, 2),
            ),
          ],
        ),
        child: Text(
          lead.initials,
          style: const TextStyle(
            color: Colors.white,
            fontWeight: FontWeight.bold,
            fontSize: 12.5,
            letterSpacing: 0.5,
          ),
        ),
      ),
    );
  }

  Widget _buildExpandedBody(
    BuildContext context,
    InquiryModel lead,
    bool isDark,
  ) {
    return Container(
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Divider(),
          const SizedBox(height: 10),

          // ─── Visual Sales Stage Progress Stepper ─────────────────────────
          SalesStageStepper(
            lead: lead,
            isAdmin: false,
            onConvertToProject: () => _confirmLead(context, lead),
          ),

          // ─── Admin Instruction Banner (if assigned with notes) ─────────────
          if (lead.assignmentNote != null &&
              lead.assignmentNote!.trim().isNotEmpty) ...[
            Container(
              width: double.infinity,
              margin: const EdgeInsets.only(bottom: 12),
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              decoration: BoxDecoration(
                color:
                    isDark ? const Color(0xFF1E293B) : const Color(0xFFEFF6FF),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(
                  color: const Color(0xFF3B82F6).withValues(alpha: 0.35),
                ),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Icon(LucideIcons.messageSquareQuote,
                      size: 16, color: Color(0xFF3B82F6)),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Admin Instruction${lead.assignedBy != null && lead.assignedBy!.isNotEmpty ? ' (by ${lead.assignedBy})' : ''}:',
                          style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.bold,
                            color: Color(0xFF3B82F6),
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          lead.assignmentNote!,
                          style: TextStyle(
                            fontSize: 13,
                            color: isDark
                                ? Colors.white.withValues(alpha: 0.9)
                                : const Color(0xFF1E293B),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ],

          // ─── Contact Phone Numbers List (Primary & Secondary) ─────────────
          _buildPhoneList(lead, isDark),
          const SizedBox(height: 14),

          // ─── Work Order Metadata Wrap ────────────────────────────────────
          Wrap(
            spacing: 16,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              _infoRow(
                LucideIcons.hash,
                'Ref: LD-${int.tryParse(lead.id) != null ? int.parse(lead.id).toString().padLeft(4, '0') : lead.id}',
                context,
                isDark,
              ),
              if (lead.expectedDelivery != null)
                _infoRow(
                  LucideIcons.calendar,
                  'Target Delivery: ${DateFormat('dd MMM yyyy').format(lead.expectedDelivery!)}',
                  context,
                  isDark,
                ),
              if (lead.nextFollowup != null) ...[
                _infoRow(
                  LucideIcons.calendarClock,
                  'Next Follow-up: ${DateFormat('dd MMM yyyy, h:mm a').format(lead.nextFollowup!)}',
                  context,
                  isDark,
                ),
                _buildFollowUpDueBadge(lead.nextFollowup, isDark),
                _buildQuickSnoozePill(
                    context, lead, const Duration(days: 1), '+1 Day', isDark),
                _buildQuickSnoozePill(
                    context, lead, const Duration(days: 3), '+3 Days', isDark),
                _buildQuickSnoozePill(context, lead, const Duration(days: 7),
                    'Next Week', isDark),
              ],
              _infoRow(
                LucideIcons.clock,
                'Assigned: ${DateFormat('dd MMM yyyy').format(lead.createdAt)}',
                context,
                isDark,
              ),
            ],
          ),
          const SizedBox(height: 14),

          // ─── Inline Editable Inquiry & Requirements ──────────────────────
          _buildInquiryRequirementsSection(lead, isDark),

          // ─── Action Buttons Row ──────────────────────────────────────────
          Wrap(
            spacing: 10,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              if (lead.status != 'Lost' && lead.clientPhone.isNotEmpty)
                _ActionButton(
                  icon: FontAwesomeIcons.whatsapp,
                  label: 'WhatsApp',
                  color: const Color(0xFF25D366),
                  onTap: () => _openWhatsApp(lead.clientPhone, lead.clientName),
                ),
              _ActionButton(
                icon: LucideIcons.messageCircle,
                label: 'Follow Up',
                color: const Color(0xFF3B82F6),
                onTap: () => _showAddFollowUpDialog(context, lead),
              ),
              _ActionButton(
                icon: LucideIcons.fileText,
                label: 'View Document',
                color: const Color(0xFF6366F1),
                isLoading: _isPreviewingPdf,
                onTap: _isPreviewingPdf
                    ? null
                    : () => _previewRequirementPdf(context, lead),
              ),
              // Convert to Project or Open Project
              if (lead.projectId != null && lead.projectId!.isNotEmpty)
                _ActionButton(
                  icon: LucideIcons.folderOpen,
                  label: 'Open Project',
                  color: const Color(0xFF10B981),
                  onTap: () {
                    context.go('/employee/projects/${lead.projectId}');
                  },
                )
              else if (lead.status == 'Confirmed') ...[
                if (lead.conversionStatus == 'PENDING')
                  Tooltip(
                    message:
                        'Conversion requested. Awaiting Admin review & budget setup.',
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 11, vertical: 5.5),
                      decoration: BoxDecoration(
                        color: const Color(0xFFF59E0B).withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(
                          color: const Color(0xFFF59E0B).withValues(alpha: 0.4),
                          width: 1.1,
                        ),
                      ),
                      child: const Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          SizedBox(
                            width: 10,
                            height: 10,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Color(0xFFF59E0B),
                            ),
                          ),
                          SizedBox(width: 6),
                          Text(
                            'Pending Approval',
                            style: TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w600,
                              color: Color(0xFFD97706),
                            ),
                          ),
                        ],
                      ),
                    ),
                  )
                else if (lead.conversionStatus == 'REJECTED')
                  InkWell(
                    onTap: () => _confirmLead(context, lead),
                    borderRadius: BorderRadius.circular(20),
                    splashColor: Colors.transparent,
                    highlightColor: Colors.transparent,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 11, vertical: 5.5),
                      decoration: BoxDecoration(
                        color: const Color(0xFFEF4444).withValues(alpha: 0.1),
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(
                          color:
                              const Color(0xFFEF4444).withValues(alpha: 0.35),
                          width: 1.1,
                        ),
                      ),
                      child: const Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(LucideIcons.alertCircle,
                              size: 12, color: Color(0xFFEF4444)),
                          SizedBox(width: 5),
                          Text(
                            'Rejected (Re-request)',
                            style: TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w600,
                              color: Color(0xFFEF4444),
                            ),
                          ),
                        ],
                      ),
                    ),
                  )
                else
                  _ActionButton(
                    icon: LucideIcons.rocket,
                    label: 'Request Conversion',
                    color: const Color(0xFF059669),
                    onTap: () => _confirmLead(context, lead),
                  ),
              ],
              // Interactive Status Pill Dropdown
              InkWell(
                onTap: () => _showStatusUpdateDialog(context, lead),
                borderRadius: BorderRadius.circular(20),
                child: Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 11, vertical: 5.5),
                  decoration: BoxDecoration(
                    color: _statusColor(lead.status).withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(
                      color: _statusColor(lead.status).withValues(alpha: 0.35),
                      width: 1.1,
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        width: 7,
                        height: 7,
                        decoration: BoxDecoration(
                          color: _statusColor(lead.status),
                          shape: BoxShape.circle,
                        ),
                      ),
                      const SizedBox(width: 6),
                      Text(
                        'Status: ${lead.status}',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: _statusColor(lead.status),
                        ),
                      ),
                      const SizedBox(width: 4),
                      Icon(
                        LucideIcons.chevronDown,
                        size: 13,
                        color: _statusColor(lead.status),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),

          // ─── Follow-up History Accordion ─────────────────────────────────
          const SizedBox(height: 16),
          _buildFollowUpHistory(lead, isDark),
        ],
      ),
    );
  }

  Widget _buildFollowUpDueBadge(DateTime? nextFollowup, bool isDark) {
    if (nextFollowup == null) return const SizedBox.shrink();
    final now = DateTime.now();
    final isOverdue = nextFollowup.isBefore(now);
    final isToday = nextFollowup.year == now.year &&
        nextFollowup.month == now.month &&
        nextFollowup.day == now.day;

    final color = isOverdue
        ? Colors.red
        : (isToday ? const Color(0xFFF59E0B) : const Color(0xFF10B981));
    final label = isOverdue ? 'Overdue' : (isToday ? 'Due Today' : 'Upcoming');

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: color.withValues(alpha: 0.35)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(LucideIcons.alarmClock, size: 11, color: color),
          const SizedBox(width: 4),
          Text(
            label,
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.bold,
              color: color,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildQuickSnoozePill(
    BuildContext context,
    InquiryModel lead,
    Duration offset,
    String label,
    bool isDark,
  ) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: () => _quickSnooze(context, lead, offset, label),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 7.5, vertical: 3),
          decoration: BoxDecoration(
            color: isDark
                ? Colors.white.withValues(alpha: 0.05)
                : const Color(0xFFF1F5F9),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: isDark ? Colors.white12 : const Color(0xFFCBD5E1),
              width: 0.9,
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                LucideIcons.clock,
                size: 10,
                color: isDark ? Colors.white70 : const Color(0xFF64748B),
              ),
              const SizedBox(width: 3.5),
              Text(
                label,
                style: TextStyle(
                  fontSize: 10.5,
                  fontWeight: FontWeight.w600,
                  color: isDark ? Colors.white70 : const Color(0xFF475569),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _quickSnooze(
    BuildContext context,
    InquiryModel lead,
    Duration offset,
    String label,
  ) async {
    final now = DateTime.now();
    final targetDate = now.add(offset);
    final scheduledDate = DateTime(
      targetDate.year,
      targetDate.month,
      targetDate.day,
      10,
      0,
    );

    try {
      await ref.read(leadsProvider.notifier).updateLead(lead.id, {
        'next_followup': scheduledDate.toIso8601String(),
      });
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'Follow-up rescheduled to $label (${DateFormat('dd MMM, h:mm a').format(scheduledDate)})',
            ),
            backgroundColor: AppColors.success,
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Failed to reschedule follow-up: $e'),
            backgroundColor: AppColors.error,
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    }
  }

  void _confirmLead(BuildContext context, InquiryModel lead) {
    if (lead.projectId != null && lead.projectId!.isNotEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Project already created for this lead!'),
          backgroundColor: AppColors.info,
        ),
      );
      return;
    }

    if (lead.conversionStatus == 'PENDING') {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Row(
            children: [
              const Icon(LucideIcons.clock, color: Colors.white, size: 16),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Conversion request is already pending Admin review (${lead.conversionRequestedAt != null ? DateFormat('dd MMM, hh:mm a').format(lead.conversionRequestedAt!) : 'Submitted'}).',
                ),
              ),
            ],
          ),
          backgroundColor: const Color(0xFFF59E0B),
          behavior: SnackBarBehavior.floating,
        ),
      );
      return;
    }

    showRequestConversionDialog(
      context,
      lead,
      onRequested: () async {
        try {
          await ref.read(leadsProvider.notifier).load();
        } catch (_) {}
      },
    );
  }

  Widget _infoRow(
    IconData icon,
    String text,
    BuildContext context,
    bool isDark,
  ) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 14, color: AppColors.primary),
        const SizedBox(width: 6),
        Text(
          text,
          style: TextStyle(
            fontSize: 12.5,
            fontWeight: FontWeight.w500,
            color: isDark
                ? AppColors.textSecondaryDark
                : AppColors.textSecondaryLight,
          ),
        ),
      ],
    );
  }

  // ─── Inline Requirements Section (Matches Admin Polish) ──────────────────
  Widget _buildInquiryRequirementsSection(InquiryModel lead, bool isDark) {
    final currentReq = _getLeadRequirement(lead);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              'Inquiry & Requirements',
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
                color: isDark ? Colors.white70 : Colors.grey.shade700,
              ),
            ),
            if (!_isEditingRequirement)
              Tooltip(
                message: 'Edit Requirements',
                child: InkWell(
                  borderRadius: BorderRadius.circular(6),
                  onTap: () {
                    setState(() {
                      _reqEditController.text = currentReq;
                      _isEditingRequirement = true;
                    });
                  },
                  child: const Padding(
                    padding: EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(LucideIcons.pencil,
                            size: 13, color: AppColors.primary),
                        SizedBox(width: 4),
                        Text(
                          'Edit',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: AppColors.primary,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
          ],
        ),
        const SizedBox(height: 8),
        Container(
          width: double.infinity,
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 12),
          decoration: BoxDecoration(
            color: isDark
                ? Colors.white.withValues(alpha: 0.03)
                : const Color(0xFFF8FAFC),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: isDark ? Colors.white12 : const Color(0xFFE2E8F0),
              width: 1,
            ),
          ),
          child: _isEditingRequirement
              ? Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Theme(
                      data: Theme.of(context).copyWith(
                        inputDecorationTheme: const InputDecorationTheme(
                          filled: false,
                          fillColor: Colors.transparent,
                          border: InputBorder.none,
                          enabledBorder: InputBorder.none,
                          focusedBorder: InputBorder.none,
                          contentPadding: EdgeInsets.zero,
                        ),
                      ),
                      child: TextField(
                        controller: _reqEditController,
                        minLines: 3,
                        maxLines: 8,
                        keyboardType: TextInputType.multiline,
                        autofocus: true,
                        style: const TextStyle(fontSize: 13.5, height: 1.5),
                        decoration: InputDecoration(
                          hintText:
                              'Enter customer requirements, specifications, and scope...',
                          hintStyle: TextStyle(
                            fontSize: 13.5,
                            color:
                                isDark ? Colors.white38 : Colors.grey.shade400,
                          ),
                          filled: false,
                          isDense: true,
                          contentPadding: EdgeInsets.zero,
                        ),
                      ),
                    ),
                    const SizedBox(height: 10),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.end,
                      children: [
                        TextButton(
                          onPressed: _isSavingRequirement
                              ? null
                              : () {
                                  setState(() => _isEditingRequirement = false);
                                },
                          style: TextButton.styleFrom(
                            visualDensity: VisualDensity.compact,
                            padding: const EdgeInsets.symmetric(
                                horizontal: 10, vertical: 4),
                          ),
                          child: const Text('Cancel',
                              style: TextStyle(fontSize: 12.5)),
                        ),
                        const SizedBox(width: 8),
                        ElevatedButton.icon(
                          onPressed: _isSavingRequirement
                              ? null
                              : () async {
                                  final newText =
                                      _reqEditController.text.trim();
                                  setState(() => _isSavingRequirement = true);
                                  try {
                                    await ref
                                        .read(leadsProvider.notifier)
                                        .updateLead(lead.id, {
                                      'requirements': newText,
                                      'message': newText,
                                    });
                                    if (mounted) {
                                      setState(() {
                                        _isEditingRequirement = false;
                                        _isSavingRequirement = false;
                                      });
                                      ScaffoldMessenger.of(context)
                                          .showSnackBar(
                                        const SnackBar(
                                          content: Text(
                                              'Requirements updated successfully.'),
                                          behavior: SnackBarBehavior.floating,
                                        ),
                                      );
                                    }
                                  } catch (e) {
                                    if (mounted) {
                                      setState(
                                          () => _isSavingRequirement = false);
                                      ScaffoldMessenger.of(context)
                                          .showSnackBar(
                                        SnackBar(
                                          content: Text(
                                              'Failed to update requirements: $e'),
                                          backgroundColor: AppColors.error,
                                          behavior: SnackBarBehavior.floating,
                                        ),
                                      );
                                    }
                                  }
                                },
                          icon: _isSavingRequirement
                              ? const SizedBox(
                                  width: 12,
                                  height: 12,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                    color: Colors.white,
                                  ),
                                )
                              : Icon(LucideIcons.check,
                                  size: 13,
                                  color: isDark
                                      ? AppColors.primaryLight
                                      : AppColors.primary),
                          label: Text(
                            _isSavingRequirement ? 'Saving...' : 'Save',
                            style: TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w600,
                              color: isDark
                                  ? AppColors.primaryLight
                                  : AppColors.primary,
                            ),
                          ),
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
                            visualDensity: VisualDensity.compact,
                            padding: const EdgeInsets.symmetric(
                                horizontal: 14, vertical: 6),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(999),
                            ),
                            elevation: 0,
                          ),
                        ),
                      ],
                    ),
                  ],
                )
              : InkWell(
                  onTap: () {
                    setState(() {
                      _reqEditController.text = currentReq;
                      _isEditingRequirement = true;
                    });
                  },
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxHeight: 250),
                    child: SingleChildScrollView(
                      physics: const BouncingScrollPhysics(),
                      child: currentReq.isNotEmpty
                          ? Text(
                              currentReq,
                              style: const TextStyle(
                                fontSize: 13.5,
                                height: 1.5,
                              ),
                            )
                          : Text(
                              'No requirements added yet. Click ✏️ to add.',
                              style: TextStyle(
                                fontSize: 13,
                                fontStyle: FontStyle.italic,
                                color: isDark
                                    ? Colors.white38
                                    : Colors.grey.shade400,
                              ),
                            ),
                    ),
                  ),
                ),
        ),
        const SizedBox(height: 16),
      ],
    );
  }

  // ─── Follow-Up History Accordion (Admin Style) ───────────────────────────
  Widget _buildFollowUpHistory(InquiryModel lead, bool isDark) {
    final followups = lead.followUps;
    if (followups.isEmpty) {
      return const SizedBox.shrink();
    }

    final latestFollowUp = followups.first;
    final latestDateStr =
        DateFormat('dd MMM, h:mm a').format(latestFollowUp.createdAt.toLocal());

    return Container(
      decoration: BoxDecoration(
        color: isDark
            ? Colors.white.withValues(alpha: 0.03)
            : const Color(0xFFF8FAFC),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: isDark ? Colors.white10 : const Color(0xFFE2E8F0),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Accordion Header
          InkWell(
            borderRadius: BorderRadius.circular(12),
            onTap: () {
              setState(
                  () => _isFollowUpAccordionOpen = !_isFollowUpAccordionOpen);
            },
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
              child: Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(6),
                    decoration: BoxDecoration(
                      color: AppColors.primary.withValues(alpha: 0.1),
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: const Icon(
                      LucideIcons.history,
                      size: 14,
                      color: AppColors.primary,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Text(
                    'Follow-up History',
                    style: TextStyle(
                      fontWeight: FontWeight.w600,
                      fontSize: 13,
                      color: isDark
                          ? AppColors.textPrimaryDark
                          : AppColors.textPrimaryLight,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                    decoration: BoxDecoration(
                      color: AppColors.primary.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Text(
                      '${followups.length}',
                      style: const TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.bold,
                        color: AppColors.primary,
                      ),
                    ),
                  ),
                  const Spacer(),
                  if (!_isFollowUpAccordionOpen)
                    Flexible(
                      child: Text(
                        'Latest: $latestDateStr',
                        style: TextStyle(
                          fontSize: 11.5,
                          color: isDark ? Colors.white38 : Colors.grey.shade500,
                        ),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  const SizedBox(width: 8),
                  AnimatedRotation(
                    turns: _isFollowUpAccordionOpen ? 0.5 : 0,
                    duration: const Duration(milliseconds: 200),
                    child: Icon(
                      LucideIcons.chevronDown,
                      size: 16,
                      color: isDark ? Colors.white54 : Colors.grey.shade600,
                    ),
                  ),
                ],
              ),
            ),
          ),

          // Accordion Body
          AnimatedSize(
            duration: const Duration(milliseconds: 250),
            curve: Curves.easeInOut,
            child: _isFollowUpAccordionOpen
                ? Column(
                    children: [
                      Divider(
                        height: 1,
                        color:
                            isDark ? Colors.white10 : const Color(0xFFE2E8F0),
                      ),
                      Padding(
                        padding: const EdgeInsets.all(14),
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(maxHeight: 240),
                          child: SingleChildScrollView(
                            physics: const BouncingScrollPhysics(),
                            child: Column(
                              children: followups.asMap().entries.map((entry) {
                                final f = entry.value;
                                final isLast =
                                    entry.key == followups.length - 1;
                                final dateStr =
                                    DateFormat('dd MMM yyyy, h:mm a')
                                        .format(f.createdAt.toLocal());

                                String noteText = f.note;
                                String typeTag = f.followupType;
                                Color typeColor = AppColors.primary;
                                dynamic typeIcon = LucideIcons.messageSquare;

                                if (noteText.startsWith('[') &&
                                    noteText.contains(']')) {
                                  final closingIdx = noteText.indexOf(']');
                                  typeTag = noteText.substring(1, closingIdx);
                                  noteText =
                                      noteText.substring(closingIdx + 1).trim();
                                }

                                switch (typeTag.toLowerCase()) {
                                  case 'call':
                                    typeColor = const Color(0xFF3B82F6);
                                    typeIcon = LucideIcons.phoneCall;
                                    break;
                                  case 'whatsapp':
                                    typeColor = const Color(0xFF25D366);
                                    typeIcon = FontAwesomeIcons.whatsapp;
                                    break;
                                  case 'meeting':
                                    typeColor = const Color(0xFF8B5CF6);
                                    typeIcon = LucideIcons.users;
                                    break;
                                  case 'email':
                                    typeColor = const Color(0xFFF59E0B);
                                    typeIcon = LucideIcons.mail;
                                    break;
                                }

                                return Padding(
                                  padding:
                                      EdgeInsets.only(bottom: isLast ? 0 : 12),
                                  child: Row(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Container(
                                        padding: const EdgeInsets.all(5),
                                        decoration: BoxDecoration(
                                          color:
                                              typeColor.withValues(alpha: 0.12),
                                          borderRadius:
                                              BorderRadius.circular(6),
                                        ),
                                        child: typeIcon is IconData
                                            ? Icon(typeIcon,
                                                size: 12, color: typeColor)
                                            : FaIcon(typeIcon,
                                                size: 12, color: typeColor),
                                      ),
                                      const SizedBox(width: 10),
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            Row(
                                              children: [
                                                Text(
                                                  typeTag,
                                                  style: TextStyle(
                                                    fontSize: 11,
                                                    fontWeight: FontWeight.bold,
                                                    color: typeColor,
                                                  ),
                                                ),
                                                const SizedBox(width: 6),
                                                Text(
                                                  '• $dateStr',
                                                  style: TextStyle(
                                                    fontSize: 11,
                                                    color: isDark
                                                        ? Colors.white38
                                                        : Colors.grey.shade500,
                                                  ),
                                                ),
                                              ],
                                            ),
                                            const SizedBox(height: 2),
                                            Text(
                                              noteText,
                                              style: TextStyle(
                                                fontSize: 12.5,
                                                color: isDark
                                                    ? AppColors.textPrimaryDark
                                                    : AppColors
                                                        .textPrimaryLight,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                      const SizedBox(width: 8),
                                      Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          Tooltip(
                                            message: 'Edit Follow-up',
                                            child: InkWell(
                                              onTap: () =>
                                                  _showEditFollowUpModal(
                                                      context, lead, f),
                                              borderRadius:
                                                  BorderRadius.circular(6),
                                              child: Container(
                                                padding:
                                                    const EdgeInsets.all(5),
                                                decoration: BoxDecoration(
                                                  color: isDark
                                                      ? Colors.white10
                                                      : Colors.black.withValues(
                                                          alpha: 0.04),
                                                  borderRadius:
                                                      BorderRadius.circular(6),
                                                ),
                                                child: Icon(
                                                  LucideIcons.pencil,
                                                  size: 11.5,
                                                  color: isDark
                                                      ? Colors.white70
                                                      : Colors.grey.shade700,
                                                ),
                                              ),
                                            ),
                                          ),
                                          const SizedBox(width: 6),
                                          Tooltip(
                                            message: 'Delete Follow-up',
                                            child: InkWell(
                                              onTap: () =>
                                                  _confirmDeleteFollowUp(
                                                      context, lead, f),
                                              borderRadius:
                                                  BorderRadius.circular(6),
                                              child: Container(
                                                padding:
                                                    const EdgeInsets.all(5),
                                                decoration: BoxDecoration(
                                                  color: Colors.red
                                                      .withValues(alpha: 0.1),
                                                  borderRadius:
                                                      BorderRadius.circular(6),
                                                ),
                                                child: const Icon(
                                                  LucideIcons.trash2,
                                                  size: 11.5,
                                                  color: Colors.red,
                                                ),
                                              ),
                                            ),
                                          ),
                                        ],
                                      ),
                                    ],
                                  ),
                                );
                              }).toList(),
                            ),
                          ),
                        ),
                      ),
                    ],
                  )
                : const SizedBox.shrink(),
          ),
        ],
      ),
    );
  }

  // ─── Contact Phone Numbers List (Primary & Secondary) ────────────────────
  Widget _buildPhoneList(InquiryModel lead, bool isDark) {
    final List<Map<String, dynamic>> phones = [];
    if (lead.clientPhone.isNotEmpty) {
      phones.add({
        'id': null,
        'number': lead.clientPhone,
        'label': 'Primary',
        'isPrimary': true,
      });
    }
    for (var c in lead.contacts) {
      if (c.phoneNumber.isNotEmpty &&
          !phones.any((p) => p['number'] == c.phoneNumber)) {
        phones.add({
          'id': c.id,
          'number': c.phoneNumber,
          'label': c.contactType.isNotEmpty ? c.contactType : 'Secondary',
          'isPrimary': c.isPrimary,
        });
      }
    }

    if (phones.isEmpty) {
      return Text(
        'No phone number added',
        style: TextStyle(
          fontSize: 12.5,
          color: isDark ? Colors.white38 : Colors.grey.shade500,
        ),
      );
    }

    return Wrap(
      spacing: 10,
      runSpacing: 8,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        ...phones.map((p) {
          final phone = p['number'] as String;
          final label = p['label'] as String;
          final isPrimary = p['isPrimary'] as bool;
          final contactId = p['id'] as int?;

          return Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
            decoration: BoxDecoration(
              color: isDark
                  ? Colors.white.withValues(alpha: 0.04)
                  : Colors.grey.withValues(alpha: 0.06),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(
                color: isPrimary
                    ? AppColors.primary.withValues(alpha: 0.35)
                    : (isDark ? Colors.white10 : Colors.black12),
              ),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  isPrimary ? LucideIcons.phoneCall : LucideIcons.phone,
                  size: 14,
                  color: isPrimary ? AppColors.primary : Colors.grey,
                ),
                const SizedBox(width: 6),
                Text(
                  phone,
                  style: const TextStyle(
                      fontSize: 13, fontWeight: FontWeight.w600),
                ),
                const SizedBox(width: 5),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 6, vertical: 1.5),
                  decoration: BoxDecoration(
                    color: isPrimary
                        ? AppColors.primary.withValues(alpha: 0.12)
                        : (isDark
                            ? Colors.white10
                            : Colors.black.withValues(alpha: 0.05)),
                    borderRadius: BorderRadius.circular(4),
                  ),
                  child: Text(
                    label,
                    style: TextStyle(
                      fontSize: 10,
                      fontWeight:
                          isPrimary ? FontWeight.bold : FontWeight.normal,
                      color: isPrimary
                          ? AppColors.primary
                          : (isDark ? Colors.white70 : Colors.grey.shade700),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                // Call action
                InkWell(
                  onTap: () => _makePhoneCall(phone),
                  borderRadius: BorderRadius.circular(6),
                  splashColor: Colors.transparent,
                  highlightColor: Colors.transparent,
                  hoverColor: Colors.transparent,
                  child: Container(
                    padding: const EdgeInsets.all(5),
                    decoration: BoxDecoration(
                      color: Colors.blue.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: const Icon(LucideIcons.phoneOutgoing,
                        size: 13, color: Colors.blue),
                  ),
                ),
                const SizedBox(width: 6),
                // WhatsApp action
                InkWell(
                  onTap: () => _openWhatsApp(phone, lead.clientName),
                  borderRadius: BorderRadius.circular(6),
                  splashColor: Colors.transparent,
                  highlightColor: Colors.transparent,
                  hoverColor: Colors.transparent,
                  child: Container(
                    padding: const EdgeInsets.all(5),
                    decoration: BoxDecoration(
                      color: const Color(0xFF25D366).withValues(alpha: 0.15),
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: const FaIcon(FontAwesomeIcons.whatsapp,
                        size: 13, color: Color(0xFF25D366)),
                  ),
                ),
                // Delete action for non-primary contacts
                if (!isPrimary && contactId != null) ...[
                  const SizedBox(width: 6),
                  InkWell(
                    onTap: () =>
                        _confirmDeleteContact(context, lead, contactId, phone),
                    borderRadius: BorderRadius.circular(6),
                    splashColor: Colors.transparent,
                    highlightColor: Colors.transparent,
                    hoverColor: Colors.transparent,
                    child: Container(
                      padding: const EdgeInsets.all(5),
                      decoration: BoxDecoration(
                        color: Colors.red.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: const Icon(LucideIcons.trash2,
                          size: 13, color: Colors.red),
                    ),
                  ),
                ],
              ],
            ),
          );
        }),
        // Add number button
        InkWell(
          onTap: () => _showAddPhoneNumberDialog(context, lead),
          borderRadius: BorderRadius.circular(10),
          splashColor: Colors.transparent,
          highlightColor: Colors.transparent,
          hoverColor: Colors.transparent,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
            decoration: BoxDecoration(
              color: AppColors.primary.withValues(alpha: 0.08),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(
                color: AppColors.primary.withValues(alpha: 0.3),
              ),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(LucideIcons.plus,
                    size: 13, color: AppColors.primary),
                const SizedBox(width: 5),
                Text(
                  'Add Number',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: AppColors.primary,
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Future<void> _confirmDeleteContact(BuildContext context, InquiryModel lead,
      int contactId, String phone) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: Colors.red.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(8),
              ),
              child:
                  const Icon(LucideIcons.trash2, color: Colors.red, size: 18),
            ),
            const SizedBox(width: 10),
            const Text('Delete Contact',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
          ],
        ),
        content: Text('Are you sure you want to delete phone number $phone?'),
        actions: [
          OutlinedButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            style: OutlinedButton.styleFrom(
              backgroundColor: Colors.transparent,
              foregroundColor: const Color(0xFF475569),
              side: const BorderSide(color: Color(0xFF475569), width: 1.0),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            ),
            child: const Text('Cancel'),
          ),
          const SizedBox(width: 8),
          OutlinedButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            style: OutlinedButton.styleFrom(
              backgroundColor: Colors.transparent,
              foregroundColor: Colors.red,
              side: const BorderSide(color: Colors.red, width: 1.0),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            ),
            child: const Text('Delete'),
          ),
        ],
      ),
    );

    if (confirm == true && context.mounted) {
      try {
        await ref
            .read(leadsProvider.notifier)
            .deleteContact(lead.id, contactId);
        if (context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('Contact $phone deleted successfully!'),
              backgroundColor: AppColors.success,
              behavior: SnackBarBehavior.floating,
            ),
          );
        }
      } catch (e) {
        if (context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('Failed to delete contact: $e'),
              backgroundColor: Colors.red,
              behavior: SnackBarBehavior.floating,
            ),
          );
        }
      }
    }
  }

  void _showAddPhoneNumberDialog(BuildContext context, InquiryModel lead) {
    final phoneCtrl = TextEditingController();
    String contactType = 'Secondary';
    String? errorText;
    bool isSaving = false;

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) {
          final isDark = Theme.of(ctx).brightness == Brightness.dark;
          return AlertDialog(
            shape:
                RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
            title: Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: AppColors.primary.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: const Icon(LucideIcons.phoneCall,
                      color: AppColors.primary, size: 18),
                ),
                const SizedBox(width: 10),
                const Text('Add Phone Number',
                    style:
                        TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
              ],
            ),
            content: SizedBox(
              width: 360,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  TextField(
                    controller: phoneCtrl,
                    keyboardType: TextInputType.phone,
                    autofocus: true,
                    inputFormatters: [
                      FilteringTextInputFormatter.digitsOnly,
                      LengthLimitingTextInputFormatter(10),
                    ],
                    decoration: InputDecoration(
                      labelText: 'Phone Number *',
                      hintText: '10-digit mobile number',
                      prefixIcon: const Icon(LucideIcons.phone, size: 16),
                      errorText: errorText,
                      border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(10)),
                      contentPadding: const EdgeInsets.symmetric(
                          horizontal: 12, vertical: 12),
                    ),
                  ),
                  const SizedBox(height: 14),
                  CustomOverlayDropdown<String>(
                    label: 'Number Type',
                    value: contactType,
                    items: const [
                      'Secondary',
                      'WhatsApp',
                      'Office',
                      'Home',
                      'Alternate'
                    ],
                    itemLabel: (v) => v,
                    isDark: Theme.of(context).brightness == Brightness.dark,
                    onChanged: (v) {
                      setDialogState(() => contactType = v);
                    },
                  ),
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: isSaving ? null : () => Navigator.of(ctx).pop(),
                child: const Text('Cancel'),
              ),
              ElevatedButton(
                onPressed: isSaving
                    ? null
                    : () async {
                        final raw = phoneCtrl.text
                            .trim()
                            .replaceAll(RegExp(r'[^\d]'), '');
                        if (raw.length != 10) {
                          setDialogState(() => errorText =
                              'Please enter a valid 10-digit number');
                          return;
                        }
                        setDialogState(() => isSaving = true);
                        try {
                          await ref.read(leadsProvider.notifier).addContact(
                              lead.id, raw,
                              contactType: contactType);
                          if (ctx.mounted) Navigator.of(ctx).pop();
                          if (context.mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(
                                  content:
                                      Text('Phone number added successfully!'),
                                  backgroundColor: AppColors.success,
                                  behavior: SnackBarBehavior.floating),
                            );
                          }
                        } catch (e) {
                          setDialogState(() {
                            isSaving = false;
                            errorText = 'Failed to add: $e';
                          });
                        }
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
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(999)),
                  elevation: 0,
                ),
                child: isSaving
                    ? SizedBox(
                        width: 14,
                        height: 14,
                        child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: isDark
                                ? AppColors.primaryLight
                                : AppColors.primary))
                    : Text(
                        'Save Number',
                        style: TextStyle(
                          fontWeight: FontWeight.bold,
                          color: isDark
                              ? AppColors.primaryLight
                              : AppColors.primary,
                        ),
                      ),
              ),
            ],
          );
        },
      ),
    );
  }

  // ─── Actions Execution ───────────────────────────────────────────────────
  Future<void> _makePhoneCall(String phone) async {
    final clean = phone.replaceAll(RegExp(r'[^\d+]'), '');
    final uri = Uri.parse('tel:$clean');
    if (await canLaunchUrl(uri)) {
      await launchUrl(uri);
    }
  }

  Future<void> _openWhatsApp(String phone, String clientName) async {
    final clean = phone.replaceAll(RegExp(r'[^\d]'), '');
    final msg = Uri.encodeComponent(
        'Hello $clientName, I am contacting you regarding your project inquiry.');
    final appUri = Uri.parse('whatsapp://send?phone=$clean&text=$msg');
    if (await canLaunchUrl(appUri)) {
      await launchUrl(appUri);
    } else {
      final webUri = Uri.parse('https://wa.me/$clean?text=$msg');
      await launchUrl(webUri, mode: LaunchMode.externalApplication);
    }
  }

  Future<void> _downloadRequirementPdf(
      BuildContext context, InquiryModel lead) async {
    if (_isGeneratingPdf) return;
    setState(() => _isGeneratingPdf = true);
    try {
      final path = await PdfGenerator.generateEmployeeRequirementPdf(lead);
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Requirement Work Order PDF saved: $path'),
            backgroundColor: AppColors.success,
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Error generating PDF: $e'),
            backgroundColor: AppColors.error,
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _isGeneratingPdf = false);
    }
  }

  Future<void> _previewRequirementPdf(
      BuildContext context, InquiryModel lead) async {
    setState(() => _isPreviewingPdf = true);
    try {
      final bytes = await PdfGenerator.buildEmployeeRequirementPdfBytes(lead);
      if (context.mounted) {
        final isDark = Theme.of(context).brightness == Brightness.dark;
        LeadPdfPreviewDialog.show(
          context: context,
          title: 'Requirement Work Order Preview',
          subtitle:
              '${lead.clientName} • LD-${int.tryParse(lead.id) != null ? int.parse(lead.id).toString().padLeft(4, '0') : lead.id}',
          pdfFileName: 'Work_Order_LD_${lead.id}.pdf',
          pdfBytes: bytes,
          isDark: isDark,
          onDownload: () => _downloadRequirementPdf(context, lead),
        );
      }
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Error generating preview: $e'),
            backgroundColor: AppColors.error,
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _isPreviewingPdf = false);
    }
  }

  void _showStatusUpdateDialog(BuildContext context, InquiryModel lead) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final statuses = [
      'New',
      'Contacted',
      'Requirement',
      'Follow-up',
      'Confirmed',
      'Lost'
    ];

    showWorkspaceDialog(
      context: context,
      builder: (ctx) => Dialog(
        backgroundColor: isDark ? AppColors.surfaceDark : Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        child: Container(
          width: 380,
          padding: const EdgeInsets.all(20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: AppColors.primary.withValues(alpha: 0.1),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: const Icon(LucideIcons.refreshCw,
                        size: 16, color: AppColors.primary),
                  ),
                  const SizedBox(width: 12),
                  const Text(
                    'Update Lead Status',
                    style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                  ),
                  const Spacer(),
                  IconButton(
                    icon: const Icon(LucideIcons.x, size: 18),
                    onPressed: () => Navigator.pop(ctx),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              ...statuses.map((st) {
                final isCurrent = lead.status.toLowerCase() == st.toLowerCase();
                final color = _statusColor(st);
                return Container(
                  margin: const EdgeInsets.only(bottom: 6),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                      color: isCurrent
                          ? color.withValues(alpha: 0.4)
                          : (isDark ? Colors.white10 : Colors.grey.shade200),
                    ),
                  ),
                  child: Material(
                    color: isCurrent
                        ? color.withValues(alpha: 0.1)
                        : Colors.transparent,
                    borderRadius: BorderRadius.circular(10),
                    child: InkWell(
                      borderRadius: BorderRadius.circular(10),
                      onTap: () async {
                        Navigator.pop(ctx);
                        try {
                          await ref
                              .read(leadsProvider.notifier)
                              .updateStatus(lead.id, st);
                          if (context.mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(
                                content: Text('Lead status updated to $st'),
                                behavior: SnackBarBehavior.floating,
                              ),
                            );
                          }
                        } catch (e) {
                          if (context.mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(
                                content: Text('Failed to update status: $e'),
                                backgroundColor: AppColors.error,
                                behavior: SnackBarBehavior.floating,
                              ),
                            );
                          }
                        }
                      },
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 16, vertical: 12),
                        child: Row(
                          children: [
                            Container(
                              width: 8,
                              height: 8,
                              decoration: BoxDecoration(
                                color: color,
                                shape: BoxShape.circle,
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Text(
                                st,
                                style: TextStyle(
                                  fontWeight: isCurrent
                                      ? FontWeight.bold
                                      : FontWeight.w500,
                                  color: isCurrent
                                      ? color
                                      : (isDark
                                          ? Colors.white
                                          : Colors.black87),
                                  fontSize: 13.5,
                                ),
                              ),
                            ),
                            if (isCurrent)
                              Icon(LucideIcons.check, size: 18, color: color),
                          ],
                        ),
                      ),
                    ),
                  ),
                );
              }),
            ],
          ),
        ),
      ),
    );
  }

  void _showAddFollowUpDialog(BuildContext context, InquiryModel lead) {
    _showFollowUpModal(context, lead, null);
  }

  void _showEditFollowUpModal(
      BuildContext context, InquiryModel lead, LeadFollowup followup) {
    _showFollowUpModal(context, lead, followup);
  }

  void _showFollowUpModal(
      BuildContext context, InquiryModel lead, LeadFollowup? existingFollowup) {
    showWorkspaceDialog(
      context: context,
      builder: (ctx) => _EmployeeFollowUpDialog(
        lead: lead,
        existingFollowup: existingFollowup,
        onSave: (note, date, type) async {
          if (existingFollowup != null) {
            await ref.read(leadsProvider.notifier).updateFollowUp(
                  lead.id,
                  existingFollowup.id,
                  note,
                  followupDate: date,
                  followupType: type,
                );
          } else {
            await ref.read(leadsProvider.notifier).addFollowUp(
                  lead.id,
                  note,
                  followupDate: date,
                  followupType: type,
                );
          }
        },
      ),
    );
  }

  Future<void> _confirmDeleteFollowUp(
      BuildContext context, InquiryModel lead, LeadFollowup followup) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: Colors.red.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(8),
              ),
              child:
                  const Icon(LucideIcons.trash2, color: Colors.red, size: 18),
            ),
            const SizedBox(width: 10),
            const Text('Delete Follow-up',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
          ],
        ),
        content: const Text(
            'Are you sure you want to delete this follow-up record? This action cannot be undone.'),
        actions: [
          OutlinedButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            style: OutlinedButton.styleFrom(
              backgroundColor: Colors.transparent,
              foregroundColor: const Color(0xFF475569),
              side: const BorderSide(color: Color(0xFF475569), width: 1.0),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            ),
            child: const Text('Cancel'),
          ),
          const SizedBox(width: 8),
          OutlinedButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            style: OutlinedButton.styleFrom(
              backgroundColor: Colors.transparent,
              foregroundColor: Colors.red,
              side: const BorderSide(color: Colors.red, width: 1.0),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            ),
            child: const Text('Delete'),
          ),
        ],
      ),
    );

    if (confirm == true && context.mounted) {
      try {
        await ref
            .read(leadsProvider.notifier)
            .deleteFollowUp(lead.id, followup.id);
        if (context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Follow-up deleted successfully.'),
              backgroundColor: AppColors.success,
              behavior: SnackBarBehavior.floating,
            ),
          );
        }
      } catch (e) {
        if (context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('Failed to delete follow-up: $e'),
              backgroundColor: AppColors.error,
              behavior: SnackBarBehavior.floating,
            ),
          );
        }
      }
    }
  }
}

// ===========================================================================
// Employee Follow-Up Modal Dialog (Matches Admin Polish + Outcome Tags)
// ===========================================================================
class _EmployeeFollowUpDialog extends StatefulWidget {
  final InquiryModel lead;
  final LeadFollowup? existingFollowup;
  final Future<void> Function(String note, DateTime? date, String type) onSave;

  const _EmployeeFollowUpDialog({
    required this.lead,
    this.existingFollowup,
    required this.onSave,
  });

  @override
  State<_EmployeeFollowUpDialog> createState() =>
      _EmployeeFollowUpDialogState();
}

class _EmployeeFollowUpDialogState extends State<_EmployeeFollowUpDialog> {
  final _noteController = TextEditingController();
  DateTime? _selectedDate;
  String _followupType = 'Call';
  bool _isSaving = false;
  String? _noteError;

  final _typeOptions = const [
    {'label': 'Call', 'icon': LucideIcons.phone},
    {'label': 'WhatsApp', 'icon': LucideIcons.messageSquare},
    {'label': 'Meeting', 'icon': LucideIcons.users},
    {'label': 'Email', 'icon': LucideIcons.mail},
    {'label': 'Other', 'icon': LucideIcons.moreHorizontal},
  ];

  final _outcomeTags = const [
    'Interested',
    'Needs Demo',
    'Quotation Sent',
    'Callback Requested',
    'Budget Constraint',
    'No Answer / Busy',
  ];

  @override
  void initState() {
    super.initState();
    if (widget.existingFollowup != null) {
      final f = widget.existingFollowup!;
      String cleanNote = f.note;
      String type = f.followupType;
      if (cleanNote.startsWith('[') && cleanNote.contains(']')) {
        final closeIdx = cleanNote.indexOf(']');
        type = cleanNote.substring(1, closeIdx);
        cleanNote = cleanNote.substring(closeIdx + 1).trim();
      }
      _followupType = type;
      _noteController.text = cleanNote;
      _selectedDate = f.followupDate ?? f.createdAt;
    } else {
      final now = DateTime.now();
      _selectedDate = DateTime(now.year, now.month, now.day + 1, 11, 0);
    }
  }

  @override
  void dispose() {
    _noteController.dispose();
    super.dispose();
  }

  void _setDatePreset(int days) {
    final now = DateTime.now();
    setState(() {
      _selectedDate = DateTime(now.year, now.month, now.day + days, 11, 0);
    });
  }

  void _applyOutcomeTag(String tag) {
    final current = _noteController.text.trim();
    if (current.isEmpty) {
      _noteController.text = tag;
    } else if (!current.contains(tag)) {
      _noteController.text = '$current • $tag';
    }
    setState(() {});
  }

  Widget _presetChip(String label, int days, bool isDark) {
    final now = DateTime.now();
    final targetDate = DateTime(now.year, now.month, now.day + days, 11, 0);
    final isSelected = _selectedDate != null &&
        _selectedDate!.year == targetDate.year &&
        _selectedDate!.month == targetDate.month &&
        _selectedDate!.day == targetDate.day;

    return InkWell(
      onTap: () => _setDatePreset(days),
      borderRadius: BorderRadius.circular(20),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
        decoration: BoxDecoration(
          color: isSelected
              ? AppColors.primary.withValues(alpha: isDark ? 0.12 : 0.04)
              : (isDark ? Colors.white10 : Colors.grey.shade100),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: isSelected
                ? AppColors.primary.withValues(alpha: isDark ? 0.55 : 0.38)
                : Colors.transparent,
            width: 1.0,
          ),
          boxShadow: isSelected
              ? [
                  BoxShadow(
                    color: AppColors.primary.withValues(alpha: 0.05),
                    blurRadius: 4,
                    offset: const Offset(0, 1),
                  ),
                ]
              : null,
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 11.5,
            fontWeight: isSelected ? FontWeight.bold : FontWeight.w500,
            color: isSelected
                ? AppColors.primary
                : (isDark ? Colors.white70 : Colors.grey.shade700),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final isEditing = widget.existingFollowup != null;

    return Dialog(
      backgroundColor: Colors.transparent,
      insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 20),
      child: Container(
        width: 480,
        padding: const EdgeInsets.all(24),
        decoration: BoxDecoration(
          color: isDark ? const Color(0xFF1E293B) : Colors.white,
          borderRadius: BorderRadius.circular(20),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: isDark ? 0.45 : 0.18),
              blurRadius: 30,
              offset: const Offset(0, 12),
            ),
          ],
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // ── Header ──
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: AppColors.primary.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Icon(
                    isEditing ? LucideIcons.pencil : LucideIcons.calendarClock,
                    color: AppColors.primary,
                    size: 20,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        isEditing ? 'Edit Follow-up' : 'Record Follow-up',
                        style: const TextStyle(
                          fontSize: 17,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        '${widget.lead.clientName} • LD-${int.tryParse(widget.lead.id) != null ? int.parse(widget.lead.id).toString().padLeft(4, '0') : widget.lead.id}',
                        style: TextStyle(
                          fontSize: 12.5,
                          color: isDark ? Colors.white54 : Colors.grey.shade600,
                          fontWeight: FontWeight.w500,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                  ),
                ),
                IconButton(
                  onPressed: () => Navigator.of(context).pop(),
                  icon: const Icon(LucideIcons.x, size: 18),
                  style: IconButton.styleFrom(
                    visualDensity: VisualDensity.compact,
                    foregroundColor: isDark ? Colors.white54 : Colors.grey,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 18),

            // ── Follow-up Type Selector ──
            Text(
              'FOLLOW-UP TYPE',
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.bold,
                letterSpacing: 0.6,
                color: isDark ? Colors.white60 : Colors.grey.shade700,
              ),
            ),
            const SizedBox(height: 8),
            Row(
              children: _typeOptions.map((opt) {
                final isSelected = _followupType == opt['label'];
                final icon = opt['icon'] as IconData;
                final label = opt['label'] as String;

                return Expanded(
                  child: Padding(
                    padding: const EdgeInsets.only(right: 4),
                    child: InkWell(
                      onTap: () => setState(() => _followupType = label),
                      borderRadius: BorderRadius.circular(10),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 4, vertical: 8),
                        decoration: BoxDecoration(
                          color: isSelected
                              ? AppColors.primary.withValues(alpha: 0.12)
                              : (isDark
                                  ? Colors.white.withValues(alpha: 0.04)
                                  : Colors.grey.withValues(alpha: 0.06)),
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(
                            color: isSelected
                                ? AppColors.primary.withValues(alpha: isDark ? 0.55 : 0.38)
                                : (isDark ? Colors.white10 : Colors.black12),
                            width: 1.0,
                          ),
                        ),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Icon(
                              icon,
                              size: 13,
                              color: isSelected
                                  ? AppColors.primary
                                  : (isDark
                                      ? Colors.white70
                                      : Colors.grey.shade700),
                            ),
                            const SizedBox(width: 4),
                            Flexible(
                              child: Text(
                                label,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 11,
                                  fontWeight: isSelected
                                      ? FontWeight.bold
                                      : FontWeight.w500,
                                  color: isSelected
                                      ? AppColors.primary
                                      : (isDark
                                          ? Colors.white70
                                          : Colors.grey.shade800),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                );
              }).toList(),
            ),
            const SizedBox(height: 16),

            // ── Date & Time Section ──
            Text(
              'DATE & TIME',
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.bold,
                letterSpacing: 0.6,
                color: isDark ? Colors.white60 : Colors.grey.shade700,
              ),
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                _presetChip('Tomorrow', 1, isDark),
                const SizedBox(width: 6),
                _presetChip('In 3 Days', 3, isDark),
                const SizedBox(width: 6),
                _presetChip('In 1 Week', 7, isDark),
              ],
            ),
            const SizedBox(height: 8),
            InkWell(
              onTap: () async {
                final date = await showDatePicker(
                  context: context,
                  initialDate: _selectedDate ??
                      DateTime.now().add(const Duration(days: 1)),
                  firstDate: DateTime.now().subtract(const Duration(days: 30)),
                  lastDate: DateTime.now().add(const Duration(days: 365)),
                );
                if (date != null && context.mounted) {
                  final time = await showTimePicker(
                    context: context,
                    initialTime: _selectedDate != null
                        ? TimeOfDay.fromDateTime(_selectedDate!)
                        : const TimeOfDay(hour: 11, minute: 0),
                  );
                  final fullDate = DateTime(
                    date.year,
                    date.month,
                    date.day,
                    time?.hour ?? 11,
                    time?.minute ?? 0,
                  );
                  setState(() => _selectedDate = fullDate);
                }
              },
              borderRadius: BorderRadius.circular(12),
              child: Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                decoration: BoxDecoration(
                  color: isDark
                      ? Colors.white.withValues(alpha: 0.04)
                      : Colors.grey.withValues(alpha: 0.05),
                  border: Border.all(
                      color: isDark ? Colors.white12 : Colors.grey.shade300),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Row(
                  children: [
                    const Icon(LucideIcons.calendar,
                        size: 15, color: AppColors.primary),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        _selectedDate != null
                            ? DateFormat('EEEE, dd MMM yyyy • h:mm a')
                                .format(_selectedDate!)
                            : 'Select date and time',
                        style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                          color: _selectedDate != null
                              ? (isDark ? Colors.white : Colors.black87)
                              : Colors.grey,
                        ),
                      ),
                    ),
                    const Icon(LucideIcons.chevronDown,
                        size: 14, color: Colors.grey),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 16),

            // ── Quick Outcome Tags ──
            Text(
              'QUICK OUTCOME TAGS',
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.bold,
                letterSpacing: 0.6,
                color: isDark ? Colors.white60 : Colors.grey.shade700,
              ),
            ),
            const SizedBox(height: 6),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: _outcomeTags.map((tag) {
                return InkWell(
                  onTap: () => _applyOutcomeTag(tag),
                  borderRadius: BorderRadius.circular(16),
                  child: Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                    decoration: BoxDecoration(
                      color: isDark
                          ? Colors.white.withValues(alpha: 0.06)
                          : Colors.grey.shade100,
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(
                        color: isDark ? Colors.white12 : Colors.grey.shade300,
                      ),
                    ),
                    child: Text(
                      tag,
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w500,
                        color: isDark ? Colors.white70 : Colors.grey.shade800,
                      ),
                    ),
                  ),
                );
              }).toList(),
            ),
            const SizedBox(height: 16),

            // ── Notes ──
            Text(
              'FOLLOW-UP NOTE',
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.bold,
                letterSpacing: 0.6,
                color: isDark ? Colors.white60 : Colors.grey.shade700,
              ),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: _noteController,
              maxLines: 3,
              style: const TextStyle(fontSize: 13),
              decoration: InputDecoration(
                hintText:
                    'Discussed client requirements, agreed to quote, demo...',
                hintStyle: TextStyle(
                  fontSize: 12.5,
                  color: isDark ? Colors.white38 : Colors.grey.shade400,
                ),
                errorText: _noteError,
                filled: true,
                fillColor: isDark
                    ? Colors.white.withValues(alpha: 0.04)
                    : Colors.grey.withValues(alpha: 0.04),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: BorderSide(
                      color: isDark ? Colors.white12 : Colors.grey.shade300),
                ),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: BorderSide(
                      color: isDark ? Colors.white12 : Colors.grey.shade300),
                ),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide:
                      const BorderSide(color: AppColors.primary, width: 1.5),
                ),
                contentPadding: const EdgeInsets.all(12),
              ),
            ),
            const SizedBox(height: 20),

            // ── Actions ──
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                OutlinedButton(
                  onPressed: () => Navigator.of(context).pop(),
                  style: OutlinedButton.styleFrom(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 18, vertical: 10),
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10)),
                    side: BorderSide(
                        color: isDark ? Colors.white24 : Colors.grey.shade300),
                  ),
                  child: Text(
                    'Cancel',
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                      color: isDark ? Colors.white70 : Colors.grey.shade700,
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                ElevatedButton.icon(
                  onPressed: _isSaving
                      ? null
                      : () async {
                          final rawNote = _noteController.text.trim();
                          if (rawNote.isEmpty) {
                            setState(() => _noteError =
                                'Please enter follow-up discussion notes');
                            return;
                          }
                          setState(() {
                            _noteError = null;
                            _isSaving = true;
                          });
                          final formattedNote = '[$_followupType] $rawNote';
                          final navigator = Navigator.of(context);
                          final messenger = ScaffoldMessenger.of(context);
                          try {
                            await widget.onSave(
                                formattedNote, _selectedDate, _followupType);
                            navigator.pop();
                            messenger.showSnackBar(
                              SnackBar(
                                content: Text(isEditing
                                    ? 'Follow-up updated successfully!'
                                    : 'Follow-up recorded successfully!'),
                                backgroundColor: AppColors.success,
                                behavior: SnackBarBehavior.floating,
                              ),
                            );
                          } catch (e) {
                            messenger.showSnackBar(
                              SnackBar(
                                content: Text('Error: $e'),
                                backgroundColor: AppColors.error,
                                behavior: SnackBarBehavior.floating,
                              ),
                            );
                          } finally {
                            if (mounted) setState(() => _isSaving = false);
                          }
                        },
                  icon: _isSaving
                      ? const SizedBox(
                          width: 12,
                          height: 12,
                          child: CircularProgressIndicator(
                              strokeWidth: 2, color: Colors.white),
                        )
                      : Icon(
                          isEditing ? LucideIcons.check : LucideIcons.save,
                          size: 14,
                          color: isDark ? AppColors.primaryLight : AppColors.primary,
                        ),
                  label: Text(
                    isEditing ? 'Update Follow-up' : 'Save Follow-up',
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.bold,
                      color: isDark ? AppColors.primaryLight : AppColors.primary,
                    ),
                  ),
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
                    padding: const EdgeInsets.symmetric(
                        horizontal: 18, vertical: 10),
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(999)),
                    elevation: 0,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

// ===========================================================================
// Badges: Priority & Status
// ===========================================================================

class _StatusBadge extends StatelessWidget {
  final String status;

  const _StatusBadge({required this.status});

  @override
  Widget build(BuildContext context) {
    final color = _statusColor(status);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: color.withValues(alpha: 0.4)),
      ),
      child: Text(
        status,
        style: TextStyle(
          fontSize: 11.5,
          fontWeight: FontWeight.bold,
          color: color,
        ),
      ),
    );
  }
}

// ===========================================================================
// Action Button (Micro-interactions matching Admin)
// ===========================================================================
class _ActionButton extends StatefulWidget {
  final dynamic icon;
  final String label;
  final Color color;
  final bool isLoading;
  final VoidCallback? onTap;

  const _ActionButton({
    required this.icon,
    required this.label,
    required this.color,
    this.isLoading = false,
    this.onTap,
  });

  @override
  State<_ActionButton> createState() => _ActionButtonState();
}

class _ActionButtonState extends State<_ActionButton> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final color = widget.color;
    final isDisabled = widget.onTap == null && !widget.isLoading;
    final borderRadius = BorderRadius.circular(20);

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: widget.isLoading ? null : widget.onTap,
        onHover: (v) {
          if (!isDisabled) setState(() => _hovered = v);
        },
        borderRadius: borderRadius,
        splashColor: Colors.transparent,
        highlightColor: Colors.transparent,
        hoverColor: Colors.transparent,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 160),
          padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 5.5),
          decoration: BoxDecoration(
            color: _hovered && !isDisabled
                ? color.withValues(alpha: 0.12)
                : color.withValues(alpha: 0.03),
            borderRadius: borderRadius,
            border: Border.all(
              color: _hovered && !isDisabled
                  ? color.withValues(alpha: 0.6)
                  : color.withValues(alpha: 0.3),
              width: 1.1,
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (widget.isLoading)
                SizedBox(
                  width: 13.5,
                  height: 13.5,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: color,
                  ),
                )
              else if (widget.icon is IconData)
                Icon(
                  widget.icon as IconData,
                  size: 13.5,
                  color: isDisabled ? Colors.grey : color,
                )
              else if (widget.icon is Widget)
                widget.icon as Widget
              else
                FaIcon(
                  widget.icon,
                  size: 13.5,
                  color: isDisabled ? Colors.grey : color,
                ),
              const SizedBox(width: 6),
              Text(
                widget.label,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: isDisabled ? Colors.grey : color,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
