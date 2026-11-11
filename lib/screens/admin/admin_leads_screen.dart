import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../../widgets/common/custom_overlay_dropdown.dart';
import '../../utils/formatters.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:project_office/providers/settings_provider.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:font_awesome_flutter/font_awesome_flutter.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:intl/intl.dart';
import '../../theme/app_colors.dart';
import '../../providers/inquiry_provider.dart';
import '../../providers/employees_provider.dart';
import '../../providers/projects_provider.dart';
import '../../services/inquiry_service.dart';
import '../../models/inquiry_model.dart';
import '../../utils/pdf_generator.dart';
import '../../utils/workspace_utils.dart';
import '../../widgets/dialogs/delete_confirmation_dialog.dart';
import '../../providers/profile_provider.dart';
import '../../providers/auth_provider.dart';
import '../../widgets/common/app_compact_dropdown.dart';
import '../../widgets/dialogs/add_edit_lead_dialog.dart';
import '../../widgets/dialogs/add_edit_project_dialog.dart';
import '../../widgets/dialogs/conversion_request_dialogs.dart';
import '../../widgets/dialogs/lead_pdf_preview_dialog.dart';
import '../../widgets/leads/sales_stage_stepper.dart';
import '../../widgets/common/apex_action_menu.dart';

// ─── Avatar palette  ───────────────────────────
const _avatarGradients = [
  [Color(0xFF6366F1), Color(0xFF8B5CF6)],
  [Color(0xFF3B82F6), Color(0xFF06B6D4)],
  [Color(0xFF10B981), Color(0xFF34D399)],
  [Color(0xFFF59E0B), Color(0xFFF97316)],
  [Color(0xFFEF4444), Color(0xFFF97316)], // Red-Orange
  [Color(0xFF8B5CF6), Color(0xFFEC4899)], // Purple-Pink
  [Color(0xFF14B8A6), Color(0xFF22D3EE)], // Teal-Sky
  [Color(0xFFF43F5E), Color(0xFFFB923C)], // Rose-Orange
  [Color(0xFF6366F1), Color(0xFF22D3EE)], // Indigo-Cyan
  [Color(0xFF84CC16), Color(0xFF22C55E)], // Lime-Green
  [Color(0xFFA855F7), Color(0xFF3B82F6)], // Purple-Blue
  [Color(0xFFFFBA08), Color(0xFFF43F5E)], // Yellow-Rose
];

List<Color> _gradientForId(String? avatarId, String fallbackName) {
  if (avatarId != null && avatarId.isNotEmpty) {
    final idx = int.tryParse(avatarId.replaceAll('avatar_', ''));
    if (idx != null && idx >= 1 && idx <= _avatarGradients.length) {
      return _avatarGradients[idx - 1];
    }
  }
  // Deterministic by name
  final hash = fallbackName.codeUnits.fold(0, (a, b) => a + b);
  return _avatarGradients[hash % _avatarGradients.length];
}

// ─── Status config ────────────────────────────────────────────
const _allStatuses = ['New', 'Contacted', 'Follow Up', 'Confirmed', 'Lost'];
const _statusColors = {
  'Total': Color(0xFF6366F1),
  'New': Color(0xFF3B82F6),
  'Contacted': Color(0xFF0EA5E9),
  'Follow Up': Color(0xFFF59E0B),
  'Confirmed': Color(0xFF10B981),
  'Lost': Color(0xFFEF4444),
};

Color _statusColor(String s) => _statusColors[s] ?? AppColors.info;


// =============================================================
// Main Screen
// =============================================================
class AdminLeadsScreen extends ConsumerStatefulWidget {
  final String? targetId;

  const AdminLeadsScreen({super.key, this.targetId});

  @override
  ConsumerState<AdminLeadsScreen> createState() => _AdminLeadsScreenState();
}

class _AdminLeadsScreenState extends ConsumerState<AdminLeadsScreen> {
  String _searchQuery = '';
  String _filterStatus = 'All';
  String _sortOption = 'Newest';
  final _searchController = TextEditingController();
  final Set<String> _deletingIds = {};
  final Set<String> _selectedLeadIds = {};
  bool _isDraggingAnyLead = false;
  final Map<String, GlobalKey> _leadKeys = {};
  final Set<String> _autoExpandedIds = {};
  String? _processedTargetId;

  @override
  void initState() {
    super.initState();
    _checkTargetId();
  }

  @override
  void didUpdateWidget(covariant AdminLeadsScreen oldWidget) {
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

  void _selectAll(bool? select, List<InquiryModel> visibleLeads) {
    setState(() {
      if (select == true) {
        _selectedLeadIds.addAll(visibleLeads.map((l) => l.id));
      } else {
        _selectedLeadIds.clear();
      }
    });
  }

  void _confirmDeleteSelected(BuildContext context) async {
    if (_selectedLeadIds.isEmpty) return;

    final messenger = ScaffoldMessenger.of(context);
    final confirmed = await showDeleteConfirmationDialog(
      context,
      title: 'Delete Selected Leads',
      message:
          'You are about to delete ${_selectedLeadIds.length} leads. This action cannot be undone.',
    );

    if (confirmed == true && mounted) {
      final idsToDelete = Set<String>.from(_selectedLeadIds);
      final count = idsToDelete.length;
      try {
        await ref.read(leadsProvider.notifier).deleteMultiple(idsToDelete);
        if (!mounted) return;
        setState(() {
          _selectedLeadIds.clear();
        });
        messenger.showSnackBar(
          SnackBar(
            content: Text('$count leads deleted successfully.'),
            backgroundColor: AppColors.success,
            behavior: SnackBarBehavior.floating,
          ),
        );
      } catch (e) {
        if (!mounted) return;
        messenger.showSnackBar(
          SnackBar(
            content: Text('Failed to delete selected leads: $e'),
            backgroundColor: AppColors.error,
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    }
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  List<InquiryModel> _filtered(List<InquiryModel> all) {
    var list = List<InquiryModel>.from(all);

    // Filter by status or conversion requests
    if (_filterStatus != 'All') {
      if (_filterStatus == 'Requests') {
        list = list.where((l) => l.conversionStatus == 'PENDING').toList();
      } else {
        list = list.where((l) => l.status == _filterStatus).toList();
      }
    }

    // Filter by search query
    final q = _searchQuery.toLowerCase().trim();
    if (q.isNotEmpty) {
      list = list.where((l) {
        final nameMatch = l.clientName.toLowerCase().contains(q);
        final phoneMatch = l.clientPhone.contains(q) ||
            l.contacts.any((c) => c.phoneNumber.contains(q));
        final emailMatch = l.clientEmail.toLowerCase().contains(q);
        final projectMatch = l.projectName.toLowerCase().contains(q) ||
            l.details.toLowerCase().contains(q);
        final assignedMatch =
            l.assignedEmployeeName?.toLowerCase().contains(q) ?? false;
        return nameMatch ||
            phoneMatch ||
            emailMatch ||
            projectMatch ||
            assignedMatch;
      }).toList();
    }

    // Sorting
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
    final allLeads = leadsState.leads;
    final filtered = _filtered(allLeads);

    final total = allLeads.length;
    final byStatus = <String, int>{
      for (final s in _allStatuses)
        s: allLeads.where((l) => l.status == s).length
    };

    return MouseRegion(
      cursor: _isDraggingAnyLead ? SystemMouseCursors.click : MouseCursor.defer,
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
            padding:
                const EdgeInsets.symmetric(horizontal: 32.0, vertical: 24.0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // ─── Header / Selection Toolbar ───
                AnimatedSwitcher(
                  duration: const Duration(milliseconds: 250),
                  child: _selectedLeadIds.isNotEmpty
                      ? Container(
                          key: const ValueKey('selection_toolbar'),
                          padding: const EdgeInsets.symmetric(
                              horizontal: 16, vertical: 8),
                          decoration: BoxDecoration(
                            color: AppColors.primary.withValues(alpha: 0.05),
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(
                                color:
                                    AppColors.primary.withValues(alpha: 0.3)),
                          ),
                          child: Row(
                            children: [
                              Checkbox(
                                value:
                                    _selectedLeadIds.length == filtered.length
                                        ? true
                                        : null,
                                tristate: true,
                                onChanged: (val) => _selectAll(val, filtered),
                                activeColor: AppColors.primary,
                                mouseCursor: SystemMouseCursors.click,
                              ),
                              const SizedBox(width: 8),
                              Text(
                                '${_selectedLeadIds.length} selected',
                                style: const TextStyle(
                                    fontWeight: FontWeight.bold,
                                    fontSize: 16,
                                    color: AppColors.primary),
                              ),
                              const Spacer(),
                              TextButton.icon(
                                onPressed: () =>
                                    _confirmDeleteSelected(context),
                                icon: const Icon(LucideIcons.trash2,
                                    size: 18, color: AppColors.error),
                                label: const Text('Delete',
                                    style: TextStyle(color: AppColors.error)),
                                style: TextButton.styleFrom(
                                  backgroundColor:
                                      AppColors.error.withValues(alpha: 0.1),
                                  foregroundColor: AppColors.error,
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 16, vertical: 12),
                                  shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(8)),
                                ),
                              ),
                            ],
                          ),
                        )
                      : Row(
                          key: const ValueKey('normal_header'),
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          crossAxisAlignment: CrossAxisAlignment.center,
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    'Lead Management',
                                    style: Theme.of(context)
                                        .textTheme
                                        .headlineMedium
                                        ?.copyWith(
                                          fontWeight: FontWeight.bold,
                                        ),
                                  ),
                                  const SizedBox(height: 4),
                                  Text(
                                    'Manage inquiries, follow-ups, payments, and task assignments.',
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
                            const SizedBox(width: 16),
                            if (allLeads.any(
                                (l) => l.conversionStatus == 'PENDING')) ...[
                              _PendingRequestsHeaderButton(
                                count: allLeads
                                    .where(
                                        (l) => l.conversionStatus == 'PENDING')
                                    .length,
                                isDark: isDark,
                                isSelected: _filterStatus == 'Requests',
                                onTap: () {
                                  setState(() {
                                    _filterStatus = _filterStatus == 'Requests'
                                        ? 'All'
                                        : 'Requests';
                                  });
                                },
                              ),
                              const SizedBox(width: 12),
                            ],
                            _PrimaryNewLeadButton(
                              onPressed: () => _showAddLeadDialog(context),
                            ),
                          ],
                        ),
                ),
                const SizedBox(height: 24),

                // ─── Counters ───
                _buildCounterRow(context, isDark, total, byStatus, allLeads),
                const SizedBox(height: 24),

                // ─── Search + Sort Toolbar ───
                _buildSearchAndSort(context, isDark, filtered.length, total),
                const SizedBox(height: 24),

                // ─── Lead list ───
                if (leadsState.isLoading && allLeads.isEmpty)
                  const Center(
                      child: Padding(
                          padding: EdgeInsets.symmetric(vertical: 60),
                          child: CircularProgressIndicator()))
                else if (leadsState.error != null && allLeads.isEmpty)
                  Center(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 60),
                      child: Column(
                        children: [
                          Icon(LucideIcons.alertCircle,
                              size: 48,
                              color: AppColors.error.withValues(alpha: 0.7)),
                          const SizedBox(height: 12),
                          Text('Could not load leads',
                              style: TextStyle(
                                  color: AppColors.error,
                                  fontWeight: FontWeight.bold)),
                          const SizedBox(height: 8),
                          TextButton(
                              onPressed: () =>
                                  ref.read(leadsProvider.notifier).refresh(),
                              child: const Text('Retry')),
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
                          Icon(LucideIcons.inbox,
                              size: 56, color: Colors.grey.shade400),
                          const SizedBox(height: 16),
                          Text(
                            _filterStatus != 'All'
                                ? 'No $_filterStatus Leads'
                                : (_searchQuery.isNotEmpty
                                    ? 'No leads match your search'
                                    : 'No leads found'),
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
                                ? 'There are currently no leads in $_filterStatus status.'
                                : 'Add a new lead to get started.',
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
                    onReorderItem: (oldIndex, newIndex) {
                      if (_isDraggingAnyLead) {
                        setState(() {
                          _isDraggingAnyLead = false;
                          _sortOption = 'Custom';
                        });
                      } else {
                        setState(() => _sortOption = 'Custom');
                      }
                      final oldLead = filtered[oldIndex];
                      final newLead = filtered[newIndex];
                      final trueOldIndex = allLeads.indexOf(oldLead);
                      final trueNewIndex = allLeads.indexOf(newLead);
                      if (trueOldIndex != -1 && trueNewIndex != -1) {
                        ref
                            .read(leadsProvider.notifier)
                            .reorderLocal(trueOldIndex, trueNewIndex);
                      }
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
                              cursor: SystemMouseCursors.click,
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
                      final isDeleting = _deletingIds.contains(lead.id);
                      return AnimatedOpacity(
                        key: ValueKey(lead.id),
                        duration: const Duration(milliseconds: 300),
                        opacity: isDeleting ? 0.0 : 1.0,
                        child: _AnimatedLeadCard(
                          key:
                              _leadKeys.putIfAbsent(lead.id, () => GlobalKey()),
                          lead: lead,
                          index: index,
                          initialExpanded: _autoExpandedIds.contains(lead.id),
                          isSelected: _selectedLeadIds.contains(lead.id),
                          onSelect: () => _toggleSelection(lead.id),
                          onDelete: (id) async {
                            setState(() => _deletingIds.add(id));
                            await Future.delayed(
                                const Duration(milliseconds: 320));
                            ref.read(leadsProvider.notifier).deleteLead(id);
                            setState(() => _deletingIds.remove(id));
                          },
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
    );
  }

  Widget _buildCounterRow(BuildContext context, bool isDark, int total,
      Map<String, int> byStatus, List<InquiryModel> allLeads) {
    final pendingCount =
        allLeads.where((l) => l.conversionStatus == 'PENDING').length;
    final chips = [
      ('Total', total, const Color(0xFF6366F1), 'All'),
      if (pendingCount > 0 || _filterStatus == 'Requests')
        ('Requests', pendingCount, const Color(0xFFF59E0B), 'Requests'),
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
        final isWide = constraints.maxWidth > 900;
        if (isWide) {
          return Row(
            children: chips.asMap().entries.map((entry) {
              final (label, count, color, filterVal) = entry.value;
              final isSelected = _filterStatus == filterVal;
              return Expanded(
                child: Padding(
                  padding: EdgeInsets.only(
                      right: entry.key == chips.length - 1 ? 0 : 8.0),
                  child: _SummaryCard(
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
        } else {
          return Wrap(
            spacing: 8,
            runSpacing: 8,
            children: chips.map((chip) {
              final (label, count, color, filterVal) = chip;
              final isSelected = _filterStatus == filterVal;
              final itemWidth = (constraints.maxWidth - 8) / 2;
              return SizedBox(
                width: itemWidth,
                child: _SummaryCard(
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

  Widget _buildSearchAndSort(
      BuildContext context, bool isDark, int filteredCount, int totalCount) {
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
                    hintText: 'Search leads by name, phone, email, project...',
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
                          color: AppColors.primary, width: 1.5),
                    ),
                    contentPadding:
                        const EdgeInsets.symmetric(horizontal: 20, vertical: 0),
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
                  onSelected: (v) => setState(() => _sortOption = v),
                  itemBuilder: (context) {
                    return [
                      'Newest',
                      'Oldest',
                      'Recently Updated',
                      'Client Name A–Z'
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
                      children: [
                        Icon(
                          LucideIcons.arrowUpDown,
                          size: 16,
                          color: isDark ? Colors.white70 : Colors.grey.shade700,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            _sortOption,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w500,
                              color: isDark ? Colors.white : Colors.black87,
                            ),
                          ),
                        ),
                        const SizedBox(width: 6),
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
        Text(
          'Showing $filteredCount of $totalCount leads',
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

  void _showAddLeadDialog(BuildContext context) {
    showAddEditLeadDialog(context);
  }
}

// ============================================================
// Premium Primary New Lead Button ============================
// ============================================================

class _PrimaryNewLeadButton extends StatefulWidget {
  final VoidCallback onPressed;

  const _PrimaryNewLeadButton({required this.onPressed});

  @override
  State<_PrimaryNewLeadButton> createState() => _PrimaryNewLeadButtonState();
}

class _PrimaryNewLeadButtonState extends State<_PrimaryNewLeadButton> {
  bool _isHovered = false;
  bool _isPressed = false;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final borderColor = isDark ? Colors.white70 : const Color(0xFF475569);
    final textColor = isDark ? Colors.white : const Color(0xFF0F172A);

    return MouseRegion(
      onEnter: (_) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) setState(() => _isHovered = true);
        });
      },
      onExit: (_) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) setState(() => _isHovered = false);
        });
      },
      cursor: SystemMouseCursors.click,
      child: GestureDetector(
        onTapDown: (_) => setState(() => _isPressed = true),
        onTapUp: (_) => setState(() => _isPressed = false),
        onTapCancel: () => setState(() => _isPressed = false),
        onTap: widget.onPressed,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          curve: Curves.easeOut,
          transform: Matrix4.identity()
            ..translateByDouble(
                0.0, _isHovered && !_isPressed ? -2.0 : 0.0, 0.0, 1.0)
            ..scaleByDouble(
              _isPressed ? 0.97 : (_isHovered ? 1.02 : 1.0),
              _isPressed ? 0.97 : (_isHovered ? 1.02 : 1.0),
              1.0,
              1.0,
            ),
          height: 38,
          padding: const EdgeInsets.symmetric(horizontal: 16),
          decoration: BoxDecoration(
            color: Colors.transparent,
            borderRadius: BorderRadius.circular(999),
            border: Border.all(
              color: borderColor,
              width: 1.0,
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(LucideIcons.plus, size: 16, color: textColor),
              const SizedBox(width: 6),
              Text(
                'New Lead',
                style: TextStyle(
                  color: textColor,
                  fontWeight: FontWeight.w600,
                  fontSize: 13.5,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ============================================================
// Premium Summary Card Widget ================================
// ============================================================

class _SummaryCard extends StatefulWidget {
  final String label;
  final int count;
  final Color color;
  final String filterVal;
  final bool isSelected;
  final bool isDark;
  final VoidCallback onTap;

  const _SummaryCard({
    required this.label,
    required this.count,
    required this.color,
    required this.filterVal,
    required this.isSelected,
    required this.isDark,
    required this.onTap,
  });

  @override
  State<_SummaryCard> createState() => _SummaryCardState();
}

class _SummaryCardState extends State<_SummaryCard> {
  bool _isHovered = false;

  @override
  Widget build(BuildContext context) {
    final color = widget.color;
    final isSelected = widget.isSelected;
    final isDark = widget.isDark;
    final isActive = isSelected || _isHovered;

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
        if (mounted) setState(() => _isHovered = true);
      },
      onExit: (_) {
        if (mounted) setState(() => _isHovered = false);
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
            color: isSelected
                ? color.withValues(alpha: isDark ? 0.12 : 0.04)
                : (isDark
                    ? Colors.white.withValues(alpha: 0.03)
                    : Colors.white),
            borderRadius: BorderRadius.circular(18),
            border: Border.all(
              color: isSelected
                  ? color.withValues(alpha: isDark ? 0.55 : 0.38)
                  : (isDark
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
              else if (!isDark)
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
                          ? (isDark ? Colors.white : color)
                          : (isDark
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

class _PendingRequestsHeaderButton extends StatefulWidget {
  final int count;
  final bool isDark;
  final bool isSelected;
  final VoidCallback onTap;

  const _PendingRequestsHeaderButton({
    required this.count,
    required this.isDark,
    required this.isSelected,
    required this.onTap,
  });

  @override
  State<_PendingRequestsHeaderButton> createState() =>
      _PendingRequestsHeaderButtonState();
}

class _PendingRequestsHeaderButtonState
    extends State<_PendingRequestsHeaderButton> {
  bool _isHovered = false;

  @override
  Widget build(BuildContext context) {
    const amberColor = Color(0xFFD97706);
    return MouseRegion(
      onEnter: (_) => setState(() => _isHovered = true),
      onExit: (_) => setState(() => _isHovered = false),
      cursor: SystemMouseCursors.click,
      child: GestureDetector(
        onTap: widget.onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          curve: Curves.easeOutCubic,
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
          decoration: BoxDecoration(
            color: widget.isSelected
                ? amberColor.withValues(alpha: widget.isDark ? 0.15 : 0.05)
                : (_isHovered
                    ? amberColor.withValues(alpha: widget.isDark ? 0.12 : 0.04)
                    : amberColor.withValues(
                        alpha: widget.isDark ? 0.08 : 0.03)),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: widget.isSelected
                  ? amberColor.withValues(alpha: widget.isDark ? 0.55 : 0.38)
                  : amberColor.withValues(alpha: _isHovered ? 0.35 : 0.18),
              width: 1.0,
            ),
            boxShadow: [
              if (widget.isSelected)
                BoxShadow(
                  color: amberColor.withValues(alpha: 0.05),
                  blurRadius: 4,
                  offset: const Offset(0, 1),
                ),
            ],
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                LucideIcons.bellRing,
                size: 15,
                color: widget.isSelected
                    ? amberColor
                    : (widget.isDark ? const Color(0xFFFBBF24) : amberColor),
              ),
              const SizedBox(width: 8),
              Text(
                'Conversion Requests',
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: widget.isSelected
                      ? (widget.isDark ? const Color(0xFFFBBF24) : const Color(0xFF92400E))
                      : (widget.isDark
                          ? Colors.white
                          : const Color(0xFF92400E)),
                ),
              ),
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                decoration: BoxDecoration(
                  color: widget.isSelected
                      ? amberColor.withValues(alpha: widget.isDark ? 0.25 : 0.12)
                      : (widget.isDark
                          ? const Color(0xFFFBBF24).withValues(alpha: 0.2)
                          : amberColor.withValues(alpha: 0.18)),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(
                  '${widget.count}',
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.bold,
                    color: widget.isSelected
                        ? amberColor
                        : (widget.isDark
                            ? const Color(0xFFFBBF24)
                            : amberColor),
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

// ============================================================
// Interactive Lead Drag Handle ===============================
// ============================================================

class _LeadDragHandle extends StatefulWidget {
  final int index;
  final VoidCallback? onDragStart;
  final VoidCallback? onDragEnd;

  const _LeadDragHandle({
    required this.index,
    this.onDragStart,
    this.onDragEnd,
  });

  @override
  State<_LeadDragHandle> createState() => _LeadDragHandleState();
}

class _LeadDragHandleState extends State<_LeadDragHandle> {
  bool _isHovered = false;
  bool _isDragging = false;

  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      onEnter: (_) {
        if (mounted) setState(() => _isHovered = true);
      },
      onExit: (_) {
        if (mounted) setState(() => _isHovered = false);
      },
      cursor: (_isHovered || _isDragging)
          ? SystemMouseCursors.click
          : SystemMouseCursors.basic,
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
                  : Colors.grey.shade400,
            ),
          ),
        ),
      ),
    );
  }
}

// ============================================================
// Animated Lead Card (Accordion) =============================
// ============================================================

class _AnimatedLeadCard extends ConsumerStatefulWidget {
  final InquiryModel lead;
  final int index;
  final bool isSelected;
  final bool initialExpanded;
  final VoidCallback onSelect;
  final Future<void> Function(String id) onDelete;
  final VoidCallback? onDragStart;
  final VoidCallback? onDragEnd;

  const _AnimatedLeadCard({
    super.key,
    required this.lead,
    required this.index,
    required this.isSelected,
    this.initialExpanded = false,
    required this.onSelect,
    required this.onDelete,
    this.onDragStart,
    this.onDragEnd,
  });

  @override
  ConsumerState<_AnimatedLeadCard> createState() => _AnimatedLeadCardState();
}

class _AnimatedLeadCardState extends ConsumerState<_AnimatedLeadCard>
    with TickerProviderStateMixin {
  bool _isExpanded = false;
  bool _isHovered = false;
  bool _isGeneratingPdf = false;
  bool _isPreviewingPdf = false;
  // ignore: unused_field
  bool _isDeleting = false;
  bool _isEditingRequirement = false;
  bool _isSavingRequirement = false;
  bool _isFollowUpAccordionOpen = false;
  final TextEditingController _reqEditController = TextEditingController();

  late AnimationController _entranceController;
  late Animation<double> _entranceFade;
  late Animation<Offset> _entranceSlide;

  // Detail state (loaded on expand)
  bool _detailsLoaded = false;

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
                parent: _entranceController, curve: Curves.easeOutCubic));

    Future.delayed(Duration(milliseconds: 50 * math.min(widget.index, 8)), () {
      if (mounted) _entranceController.forward();
    });
  }

  @override
  void didUpdateWidget(covariant _AnimatedLeadCard oldWidget) {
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
      ref.read(leadsProvider.notifier).loadPayments(id),
    ]);
    if (mounted) setState(() => _detailsLoaded = true);
  }

  @override
  Widget build(BuildContext context) {
    // Watch for updates
    final leads = ref.watch(leadsProvider).leads;
    final lead = leads.firstWhere((l) => l.id == widget.lead.id,
        orElse: () => widget.lead);
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return FadeTransition(
      opacity: _entranceFade,
      child: SlideTransition(
        position: _entranceSlide,
        child: MouseRegion(
          onEnter: (_) {
            WidgetsBinding.instance.addPostFrameCallback((_) {
              if (mounted) setState(() => _isHovered = true);
            });
          },
          onExit: (_) {
            WidgetsBinding.instance.addPostFrameCallback((_) {
              if (mounted) setState(() => _isHovered = false);
            });
          },
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 200),
            margin: const EdgeInsets.only(bottom: 10),
            transform: Matrix4.translationValues(
                0, _isHovered && !_isExpanded ? -3 : 0, 0),
            decoration: BoxDecoration(
              color: widget.isSelected
                  ? AppColors.primary.withValues(alpha: 0.05)
                  : Theme.of(context).cardColor,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(
                color: widget.isSelected
                    ? AppColors.primary.withValues(alpha: 0.6)
                    : _isExpanded
                        ? AppColors.primary.withValues(alpha: 0.45)
                        : _isHovered
                            ? AppColors.primary.withValues(alpha: 0.35)
                            : (isDark
                                ? Colors.white.withValues(alpha: 0.08)
                                : Colors.grey.shade200),
                width: 1.5,
              ),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(
                    alpha: isDark
                        ? (_isExpanded
                            ? 0.35
                            : _isHovered
                                ? 0.28
                                : 0.18)
                        : (_isExpanded
                            ? 0.10
                            : _isHovered
                                ? 0.08
                                : 0.04),
                  ),
                  blurRadius: _isExpanded
                      ? 18
                      : _isHovered
                          ? 12
                          : 8,
                  offset: const Offset(0, 3),
                ),
              ],
            ),
            child: Column(
              children: [
                // ─── Header ───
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
                          horizontal: 16, vertical: 8),
                      child: Row(
                        children: [
                          // ─── Drag Handle ───
                          _LeadDragHandle(
                            index: widget.index,
                            onDragStart: widget.onDragStart,
                            onDragEnd: widget.onDragEnd,
                          ),
                          // ─── Checkbox ───
                          Checkbox(
                            value: widget.isSelected,
                            onChanged: (_) => widget.onSelect(),
                            activeColor: AppColors.primary,
                            splashRadius: 0,
                            overlayColor: const WidgetStatePropertyAll(
                                Colors.transparent),
                            shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(4)),
                          ),
                          const SizedBox(width: 8),
                          _buildAvatar(lead, isDark),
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
                                            fontWeight: FontWeight.w600,
                                            fontSize: 16),
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                    ),
                                    if (lead.companyName.isNotEmpty) ...[
                                      const SizedBox(width: 6),
                                      Flexible(
                                        child: Text(
                                          '• ${lead.companyName}',
                                          style: TextStyle(
                                            fontWeight: FontWeight.w500,
                                            fontSize: 13.5,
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
                                          : 'New Lead'),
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
                                  .go('/admin/projects/${lead.projectId}'),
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
                          const SizedBox(width: 8),
                          Tooltip(
                            message: 'Edit Full Lead',
                            child: InkWell(
                              borderRadius: BorderRadius.circular(8),
                              splashColor: Colors.transparent,
                              highlightColor: Colors.transparent,
                              hoverColor: Colors.transparent,
                              onTap: () => _showEditModal(context, lead),
                              child: Container(
                                padding: const EdgeInsets.all(6),
                                decoration: BoxDecoration(
                                  color: isDark
                                      ? Colors.white.withValues(alpha: 0.05)
                                      : Colors.grey.shade100,
                                  borderRadius: BorderRadius.circular(8),
                                  border: Border.all(
                                    color: isDark
                                        ? Colors.white.withValues(alpha: 0.08)
                                        : Colors.grey.shade200,
                                  ),
                                ),
                                child: Icon(
                                  LucideIcons.edit2,
                                  size: 13,
                                  color: isDark
                                      ? Colors.white70
                                      : Colors.grey.shade700,
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(width: 10),
                          AnimatedRotation(
                            turns: _isExpanded ? 0.5 : 0,
                            duration: const Duration(milliseconds: 300),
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

                // ─── Expanded body ───
                AnimatedSize(
                  duration: const Duration(milliseconds: 300),
                  curve: Curves.easeInOut,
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

  Widget _buildAvatar(InquiryModel lead, bool isDark) {
    final colors = _gradientForId(lead.avatarId, lead.clientName);
    return AnimatedScale(
      scale: _isHovered ? 1.04 : 1.0,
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
      BuildContext context, InquiryModel lead, bool isDark) {
    final currencyFormatter =
        NumberFormat.currency(locale: 'en_IN', symbol: '₹', decimalDigits: 0);

    return Container(
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Divider(),
          const SizedBox(height: 10),

          // ─── Pending Project Conversion Request Banner ─────────────────
          if (lead.conversionStatus == 'PENDING') ...[
            _buildConversionRequestBanner(context, lead, isDark),
            const SizedBox(height: 14),
          ],
          if (lead.conversionStatus == 'REJECTED' &&
              (lead.conversionRejectionReason ?? '').isNotEmpty) ...[
            Container(
              margin: const EdgeInsets.only(bottom: 12),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                color: const Color(0xFFEF4444).withValues(alpha: 0.08),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(
                  color: const Color(0xFFEF4444).withValues(alpha: 0.3),
                ),
              ),
              child: Row(
                children: [
                  const Icon(LucideIcons.circleSlash,
                      size: 14, color: Color(0xFFEF4444)),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Conversion Rejected: ${lead.conversionRejectionReason}',
                      style: const TextStyle(
                        fontSize: 11.5,
                        color: Color(0xFFEF4444),
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],

          // ─── Visual Sales Stage Progress Stepper ─────────────────────────
          SalesStageStepper(
            lead: lead,
            isAdmin: true,
            onConvertToProject: () => _confirmLead(context, lead),
          ),

          // ─── Phone numbers list with direct Call & WhatsApp buttons ───
          _sectionTitle('Contact Phone Numbers', isDark),
          const SizedBox(height: 8),
          _buildPhoneList(lead, isDark),
          const SizedBox(height: 14),

          // Contact & Meta info bar
          Wrap(
            spacing: 16,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              if (lead.clientEmail.isNotEmpty)
                _infoRow(LucideIcons.mail, lead.clientEmail, context, isDark),
              if (lead.preferredContactMethod != null &&
                  lead.preferredContactMethod!.isNotEmpty)
                _infoRow(LucideIcons.messageSquare,
                    'Prefers: ${lead.preferredContactMethod}', context, isDark),
              if (lead.source != null && lead.source!.isNotEmpty)
                _infoRow(LucideIcons.globe, 'Source: ${lead.source}', context,
                    isDark),
              if (lead.requirementType != null &&
                  lead.requirementType!.isNotEmpty)
                _infoRow(LucideIcons.layers, 'Type: ${lead.requirementType}',
                    context, isDark),
              if (lead.budget > 0)
                _infoRow(
                    LucideIcons.indianRupee,
                    'Budget: ${currencyFormatter.format(lead.budget)}',
                    context,
                    isDark,
                    isHighlight: true),
              if (lead.nextFollowup != null)
                _infoRow(
                    LucideIcons.calendarClock,
                    'Next Follow-up: ${DateFormat('dd MMM yyyy, h:mm a').format(lead.nextFollowup!)}',
                    context,
                    isDark),
              if (lead.expectedDecisionDate != null)
                _infoRow(
                    LucideIcons.calendarCheck,
                    'Decision: ${DateFormat('dd MMM yyyy').format(lead.expectedDecisionDate!)}',
                    context,
                    isDark),
              if (lead.createdBy != null && lead.createdBy!.isNotEmpty)
                _infoRow(LucideIcons.userPlus, 'Created By: ${lead.createdBy}',
                    context, isDark),
            ],
          ),
          const SizedBox(height: 14),

          // Lost Reason alert box
          if (lead.status == 'Lost' &&
              lead.lostReason != null &&
              lead.lostReason!.isNotEmpty) ...[
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              decoration: BoxDecoration(
                color: AppColors.error.withValues(alpha: 0.08),
                borderRadius: BorderRadius.circular(10),
                border:
                    Border.all(color: AppColors.error.withValues(alpha: 0.3)),
              ),
              child: Row(
                children: [
                  const Icon(LucideIcons.alertTriangle,
                      color: AppColors.error, size: 18),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      'Lost Reason: ${lead.lostReason}',
                      style: const TextStyle(
                          fontWeight: FontWeight.w600,
                          fontSize: 13,
                          color: AppColors.error),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),
          ],

          // Single Unified Inquiry / Requirement Details (with Inline Edit)
          _buildInquiryRequirementsSection(lead, isDark),

          // Action buttons & Assigned/Visibility Row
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
                  isPrimary: true,
                  onTap: () => _onWhatsApp(context, lead),
                ),
              _ActionButton(
                icon: LucideIcons.messageCircle,
                label: 'Follow Up',
                color: const Color(0xFF3B82F6),
                isCircularPill: true,
                onTap: () => _showFollowUpModal(context, lead),
              ),
              _ActionButton(
                icon: LucideIcons.fileText,
                label: 'View Document',
                color: const Color(0xFF6366F1),
                isLoading: _isPreviewingPdf,
                onTap: _isPreviewingPdf
                    ? null
                    : () => _previewLeadPdf(context, lead),
              ),
              if (lead.projectId != null && lead.projectId!.isNotEmpty)
                _ActionButton(
                  icon: LucideIcons.folderOpen,
                  label: 'Open Project',
                  color: const Color(0xFF10B981),
                  onTap: () {
                    context.go('/admin/projects/${lead.projectId}');
                  },
                )
              else if (lead.conversionStatus == 'PENDING')
                _ActionButton(
                  icon: LucideIcons.bellRing,
                  label: 'Review Request',
                  color: const Color(0xFFD97706),
                  onTap: () => _confirmLead(context, lead),
                )
              else if (lead.status == 'Confirmed')
                _ActionButton(
                  icon: LucideIcons.rocket,
                  label: 'Convert to Project',
                  color: const Color(0xFF059669),
                  onTap: () => _confirmLead(context, lead),
                ),
              _MoreActionButton(
                isDark: isDark,
                onSelected: (value) {
                  if (value == 'visibility') {
                    ref
                        .read(leadsProvider.notifier)
                        .toggleVisibility(lead.id, !lead.isVisibleToEmployee);
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text(lead.isVisibleToEmployee
                            ? 'Lead hidden from employee.'
                            : 'Lead is now visible to employee.'),
                        behavior: SnackBarBehavior.floating,
                      ),
                    );
                  } else if (value == 'convert') {
                    _confirmLead(context, lead);
                  } else if (value == 'delete') {
                    _deleteLead(context, lead);
                  }
                },
                itemBuilder: (ctx) => [
                  if (lead.assignedEmployeeId != null &&
                      lead.assignedEmployeeId!.isNotEmpty)
                    PopupMenuItem(
                      value: 'visibility',
                      height: 40,
                      child: Row(
                        children: [
                          Icon(
                              lead.isVisibleToEmployee
                                  ? LucideIcons.eyeOff
                                  : LucideIcons.eye,
                              size: 16,
                              color: AppColors.primary),
                          const SizedBox(width: 10),
                          Text(
                            lead.isVisibleToEmployee
                                ? 'Hide from Employee'
                                : 'Show to Employee',
                            style: const TextStyle(
                                fontSize: 13, fontWeight: FontWeight.w500),
                          ),
                        ],
                      ),
                    ),
                  if (lead.projectId == null && lead.status != 'Converted')
                    const PopupMenuItem(
                      value: 'convert',
                      height: 40,
                      child: Row(
                        children: [
                          Icon(LucideIcons.arrowRightCircle,
                              size: 16, color: AppColors.success),
                          SizedBox(width: 10),
                          Text(
                            'Convert to Project',
                            style: TextStyle(
                                fontSize: 13, fontWeight: FontWeight.w500),
                          ),
                        ],
                      ),
                    ),
                  const PopupMenuItem(
                    value: 'delete',
                    height: 40,
                    child: Row(
                      children: [
                        Icon(LucideIcons.trash2,
                            size: 16, color: AppColors.error),
                        SizedBox(width: 10),
                        Text(
                          'Delete Lead',
                          style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w500,
                              color: AppColors.error),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              // Assigned employee & 1-Click Visibility Toggle (Inline)
              if (lead.assignedEmployeeName != null &&
                  lead.assignedEmployeeName!.isNotEmpty) ...[
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 5.5),
                  decoration: BoxDecoration(
                    color: isDark
                        ? Colors.white.withValues(alpha: 0.04)
                        : Colors.grey.shade50,
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(
                        color: isDark ? Colors.white12 : Colors.grey.shade200),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        lead.handlerType == 'ADMIN'
                            ? LucideIcons.shieldCheck
                            : LucideIcons.userCheck,
                        color: AppColors.primary,
                        size: 13,
                      ),
                      const SizedBox(width: 5),
                      Text(
                        lead.handlerType == 'ADMIN'
                            ? 'Handled by: '
                            : 'Assigned To: ',
                        style: TextStyle(
                          fontSize: 11.5,
                          color: isDark
                              ? AppColors.textSecondaryDark
                              : AppColors.textSecondaryLight,
                        ),
                      ),
                      Text(
                        lead.assignedEmployeeName!,
                        style: const TextStyle(
                          fontWeight: FontWeight.w600,
                          fontSize: 11.5,
                          color: AppColors.primary,
                        ),
                      ),
                    ],
                  ),
                ),
                if (lead.handlerType == 'EMPLOYEE')
                  InkWell(
                    borderRadius: BorderRadius.circular(20),
                    onTap: () {
                      ref
                          .read(leadsProvider.notifier)
                          .toggleVisibility(lead.id, !lead.isVisibleToEmployee);
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          content: Text(lead.isVisibleToEmployee
                              ? 'Lead hidden from employee portal.'
                              : 'Lead is now visible to employee.'),
                          behavior: SnackBarBehavior.floating,
                        ),
                      );
                    },
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 10, vertical: 5.5),
                      decoration: BoxDecoration(
                        color: lead.isVisibleToEmployee
                            ? AppColors.success.withValues(alpha: 0.08)
                            : AppColors.warning.withValues(alpha: 0.08),
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(
                          color: lead.isVisibleToEmployee
                              ? AppColors.success.withValues(alpha: 0.3)
                              : AppColors.warning.withValues(alpha: 0.3),
                        ),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            lead.isVisibleToEmployee
                                ? LucideIcons.eye
                                : LucideIcons.eyeOff,
                            size: 13,
                            color: lead.isVisibleToEmployee
                                ? AppColors.success
                                : AppColors.warning,
                          ),
                          const SizedBox(width: 5),
                          Text(
                            lead.isVisibleToEmployee
                                ? 'Visible to Employee'
                                : 'Hidden from Employee',
                            style: TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w600,
                              color: lead.isVisibleToEmployee
                                  ? AppColors.success
                                  : AppColors.warning,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
              ],
            ],
          ),

          // Follow-ups and Notifications
          const SizedBox(height: 16),
          _buildFollowUpHistory(lead, isDark),

          // Payment history
          if (lead.payments.isNotEmpty) ...[
            const SizedBox(height: 16),
            _sectionTitle('Payment History', isDark),
            const SizedBox(height: 8),
            ...lead.payments.map((p) => _paymentRow(p, isDark)),
          ],
        ],
      ),
    );
  }

  Widget _buildConversionRequestBanner(
      BuildContext context, InquiryModel lead, bool isDark) {
    final requestedAtStr = lead.conversionRequestedAt != null
        ? DateFormat('dd MMM yyyy, h:mm a')
            .format(lead.conversionRequestedAt!.toLocal())
        : null;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: isDark
              ? [
                  const Color(0xFFD97706).withValues(alpha: 0.18),
                  const Color(0xFFB45309).withValues(alpha: 0.08),
                ]
              : [
                  const Color(0xFFFFFBEB),
                  const Color(0xFFFEF3C7),
                ],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: const Color(0xFFF59E0B).withValues(alpha: isDark ? 0.35 : 0.25),
          width: 1.0,
        ),
        boxShadow: [
          BoxShadow(
            color:
                const Color(0xFFF59E0B).withValues(alpha: isDark ? 0.12 : 0.08),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Container(
                padding: const EdgeInsets.all(7),
                decoration: BoxDecoration(
                  gradient: const LinearGradient(
                    colors: [Color(0xFFF59E0B), Color(0xFFD97706)],
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  ),
                  borderRadius: BorderRadius.circular(10),
                  boxShadow: [
                    BoxShadow(
                      color: const Color(0xFFD97706).withValues(alpha: 0.35),
                      blurRadius: 8,
                      offset: const Offset(0, 2),
                    ),
                  ],
                ),
                child: const Icon(LucideIcons.bellRing,
                    size: 16, color: Colors.white),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        const Text(
                          'PROJECT CONVERSION REQUESTED',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w800,
                            letterSpacing: 0.8,
                            color: Color(0xFFD97706),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 7, vertical: 2),
                          decoration: BoxDecoration(
                            color:
                                const Color(0xFFD97706).withValues(alpha: 0.15),
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: const Text(
                            'Action Required',
                            style: TextStyle(
                              fontSize: 10.5,
                              fontWeight: FontWeight.w700,
                              color: Color(0xFFD97706),
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'Requested by ${lead.conversionRequestedBy ?? lead.assignedEmployeeName ?? 'Sales Employee'}'
                      '${requestedAtStr != null ? ' • $requestedAtStr' : ''}',
                      style: TextStyle(
                        fontSize: 11.5,
                        color:
                            isDark ? Colors.white60 : const Color(0xFF78350F),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),

          const SizedBox(height: 12),

          // Employee Handoff Notes box
          if ((lead.conversionNotes ?? '').isNotEmpty) ...[
            const SizedBox(height: 8),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: isDark
                    ? Colors.black.withValues(alpha: 0.2)
                    : Colors.white.withValues(alpha: 0.7),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(
                  color: isDark ? Colors.white10 : const Color(0xFFFDE68A),
                ),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(
                    LucideIcons.quote,
                    size: 13,
                    color: isDark ? Colors.white38 : const Color(0xFFB45309),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      lead.conversionNotes!,
                      style: TextStyle(
                        fontSize: 12.5,
                        fontStyle: FontStyle.italic,
                        height: 1.4,
                        color: isDark
                            ? Colors.white.withValues(alpha: 0.9)
                            : const Color(0xFF451A03),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],

          const SizedBox(height: 14),

          // Action buttons: Reject & Approve (Zero grey splash)
          Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              // Reject Button
              Material(
                color: Colors.transparent,
                child: InkWell(
                  onTap: () {
                    showRejectConversionDialog(
                      context,
                      lead,
                      onRejected: () {
                        ref.read(leadsProvider.notifier).load();
                      },
                    );
                  },
                  borderRadius: BorderRadius.circular(8),
                  splashColor: Colors.transparent,
                  highlightColor: Colors.transparent,
                  hoverColor: const Color(0xFFEF4444).withValues(alpha: 0.08),
                  child: Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                    decoration: BoxDecoration(
                      color: const Color(0xFFEF4444).withValues(alpha: 0.1),
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(
                        color: const Color(0xFFEF4444).withValues(alpha: 0.4),
                      ),
                    ),
                    child: const Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(LucideIcons.x, size: 14, color: Color(0xFFEF4444)),
                        SizedBox(width: 6),
                        Text(
                          'Reject Request',
                          style: TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w600,
                            color: Color(0xFFEF4444),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 10),

              // Approve & Setup Project Button
              Material(
                color: Colors.transparent,
                child: InkWell(
                  onTap: () => _confirmLead(context, lead),
                  borderRadius: BorderRadius.circular(8),
                  splashColor: Colors.transparent,
                  highlightColor: Colors.transparent,
                  hoverColor: Colors.white.withValues(alpha: 0.1),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 16, vertical: 8.5),
                    decoration: BoxDecoration(
                      gradient: const LinearGradient(
                        colors: [Color(0xFF059669), Color(0xFF10B981)],
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                      ),
                      borderRadius: BorderRadius.circular(8),
                      boxShadow: [
                        BoxShadow(
                          color:
                              const Color(0xFF10B981).withValues(alpha: 0.35),
                          blurRadius: 8,
                          offset: const Offset(0, 2),
                        ),
                      ],
                    ),
                    child: const Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(LucideIcons.rocket, size: 14, color: Colors.white),
                        SizedBox(width: 7),
                        Text(
                          'Approve & Setup Project',
                          style: TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w700,
                            color: Colors.white,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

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
                  onTap: () => _openWhatsAppDirect(phone, lead.clientName),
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
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.red,
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(8)),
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
                    : Text('Save Number',
                        style: TextStyle(
                          fontWeight: FontWeight.bold,
                          color: isDark
                              ? AppColors.primaryLight
                              : AppColors.primary,
                        )),
              ),
            ],
          );
        },
      ),
    );
  }

  Future<void> _makePhoneCall(String phone) async {
    final cleaned = phone.replaceAll(RegExp(r'[^\d+]'), '');
    final uri = Uri.parse('tel:$cleaned');
    if (await canLaunchUrl(uri)) {
      await launchUrl(uri);
    }
  }

  Future<void> _openWhatsAppDirect(String phone, String name) async {
    final cleaned = phone.replaceAll(RegExp(r'[^\d]'), '');
    final fullNumber = cleaned.length == 10 ? '91$cleaned' : cleaned;
    final message =
        Uri.encodeComponent('Hi $name, regarding your inquiry with us...');
    final uri = Uri.parse('https://wa.me/$fullNumber?text=$message');
    if (await canLaunchUrl(uri)) {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    }
  }

  Widget _buildInquiryRequirementsSection(InquiryModel lead, bool isDark) {
    final currentReq = _getLeadRequirement(lead);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            _sectionTitle('Inquiry & Requirements', isDark),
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
                  child: Padding(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(LucideIcons.pencil,
                            size: 13, color: AppColors.primary),
                        const SizedBox(width: 4),
                        const Text(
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
                          errorBorder: InputBorder.none,
                          disabledBorder: InputBorder.none,
                          contentPadding: EdgeInsets.zero,
                        ),
                      ),
                      child: TextField(
                        controller: _reqEditController,
                        minLines: 3,
                        maxLines: 10,
                        keyboardType: TextInputType.multiline,
                        autofocus: true,
                        style: const TextStyle(fontSize: 13.5, height: 1.5),
                        decoration: InputDecoration(
                          hintText:
                              'e.g. Cloud ERP with real-time tracking, custom workflow...',
                          hintStyle: TextStyle(
                            fontSize: 13.5,
                            color:
                                isDark ? Colors.white38 : Colors.grey.shade400,
                          ),
                          filled: false,
                          fillColor: Colors.transparent,
                          hoverColor: Colors.transparent,
                          border: InputBorder.none,
                          enabledBorder: InputBorder.none,
                          focusedBorder: InputBorder.none,
                          errorBorder: InputBorder.none,
                          disabledBorder: InputBorder.none,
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
                                              'Failed to update requirement: $e'),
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
                                      strokeWidth: 2, color: Colors.white),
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
                                borderRadius: BorderRadius.circular(999)),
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
                              style:
                                  const TextStyle(fontSize: 13.5, height: 1.5),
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
          // ─── Accordion Header (1-Click Open / Close) ───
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
                    child: const Icon(LucideIcons.history,
                        size: 14, color: AppColors.primary),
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

          // ─── Accordion Body (Expanded Content) ───
          AnimatedSize(
            duration: const Duration(milliseconds: 250),
            curve: Curves.easeInOut,
            child: _isFollowUpAccordionOpen
                ? Column(
                    children: [
                      Divider(
                          height: 1,
                          color: isDark
                              ? Colors.white10
                              : const Color(0xFFE2E8F0)),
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

                                // Extract type tag if present like [Call] or [WhatsApp]
                                String noteText = f.note;
                                String typeTag = 'Note';
                                Color typeColor = AppColors.primary;
                                dynamic typeIcon = LucideIcons.messageSquare;

                                if (noteText.startsWith('[') &&
                                    noteText.contains(']')) {
                                  final closingIdx = noteText.indexOf(']');
                                  typeTag = noteText.substring(1, closingIdx);
                                  noteText =
                                      noteText.substring(closingIdx + 1).trim();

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
                                                    fontWeight: FontWeight.bold,
                                                    fontSize: 11.5,
                                                    color: typeColor,
                                                  ),
                                                ),
                                                const SizedBox(width: 6),
                                                Text(
                                                  '· $dateStr',
                                                  style: TextStyle(
                                                    fontSize: 11,
                                                    color: isDark
                                                        ? AppColors
                                                            .textSecondaryDark
                                                        : AppColors
                                                            .textSecondaryLight,
                                                  ),
                                                ),
                                              ],
                                            ),
                                            const SizedBox(height: 3),
                                            Text(
                                              noteText.isNotEmpty
                                                  ? noteText
                                                  : f.note,
                                              style: TextStyle(
                                                fontSize: 13,
                                                height: 1.4,
                                                color: isDark
                                                    ? Colors.white
                                                        .withValues(alpha: 0.9)
                                                    : Colors.black87,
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

  Widget _paymentRow(LeadPayment p, bool isDark) {
    final dateStr = DateFormat('dd MMM yyyy').format(p.createdAt.toLocal());
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        children: [
          const Icon(LucideIcons.indianRupee,
              size: 16, color: AppColors.success),
          const SizedBox(width: 8),
          Text('₹${p.amount.toStringAsFixed(0)}',
              style:
                  const TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
          const SizedBox(width: 8),
          Text('via ${p.method ?? 'N/A'}',
              style: TextStyle(
                  fontSize: 12,
                  color: isDark
                      ? AppColors.textSecondaryDark
                      : AppColors.textSecondaryLight)),
          const Spacer(),
          Text(dateStr,
              style: TextStyle(
                  fontSize: 11,
                  color: isDark
                      ? AppColors.textSecondaryDark
                      : AppColors.textSecondaryLight)),
        ],
      ),
    );
  }

  Widget _infoRow(IconData icon, String text, BuildContext context, bool isDark,
      {bool isHighlight = false}) {
    return InkWell(
      onTap: () {
        Clipboard.setData(ClipboardData(text: text));
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
              content: Text('Copied to clipboard'),
              behavior: SnackBarBehavior.floating),
        );
      },
      borderRadius: BorderRadius.circular(8),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 4.0, horizontal: 6.0),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon,
                size: 15,
                color: isHighlight ? AppColors.success : AppColors.primary),
            const SizedBox(width: 8),
            Text(
              text,
              style: TextStyle(
                fontSize: 13,
                fontWeight: isHighlight ? FontWeight.w600 : FontWeight.normal,
                color: isHighlight
                    ? (isDark
                        ? const Color(0xFF34D399)
                        : const Color(0xFF059669))
                    : (isDark
                        ? AppColors.textSecondaryDark
                        : AppColors.textSecondaryLight),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _sectionTitle(String title, bool isDark) {
    return Text(
      title,
      style: TextStyle(
        fontWeight: FontWeight.bold,
        fontSize: 14,
        color: isDark ? AppColors.textPrimaryDark : AppColors.textPrimaryLight,
      ),
    );
  }

  // ─── Actions ──────────────────────────────────────────────────
  Future<void> _previewLeadPdf(BuildContext context, InquiryModel lead) async {
    if (_isPreviewingPdf) return;
    setState(() => _isPreviewingPdf = true);
    try {
      await ref.read(companySettingsProvider.notifier).loadSettings();
      final settings = ref.read(companySettingsProvider);
      final bytes = await PdfGenerator.buildLeadPdfBytes(lead, settings);
      if (context.mounted) {
        final isDark = Theme.of(context).brightness == Brightness.dark;
        LeadPdfPreviewDialog.show(
          context: context,
          title: 'Client Requirement Summary Preview',
          subtitle: '${lead.clientName} • LD-${lead.id}',
          pdfFileName: 'Lead_Summary_LD_${lead.id}.pdf',
          pdfBytes: bytes,
          isDark: isDark,
          onDownload: () => _downloadPdf(context, lead),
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

  void _downloadPdf(BuildContext context, InquiryModel lead) async {
    if (_isGeneratingPdf) return;
    setState(() => _isGeneratingPdf = true);
    final messenger = ScaffoldMessenger.of(context);

    messenger.showSnackBar(
      const SnackBar(
        content: Text('Generating PDF...'),
        duration: Duration(seconds: 1),
        behavior: SnackBarBehavior.floating,
      ),
    );

    try {
      // 1. Fetch latest company branding & settings directly from provider/backend
      await ref.read(companySettingsProvider.notifier).loadSettings();
      final settings = ref.read(companySettingsProvider);

      // 2. Generate client-facing PDF
      final path = await PdfGenerator.generateLeadPdf(lead, settings);

      messenger.hideCurrentSnackBar();
      messenger.showSnackBar(
        SnackBar(
          content: Text('PDF generated successfully: $path'),
          backgroundColor: AppColors.success,
          behavior: SnackBarBehavior.floating,
          duration: const Duration(seconds: 4),
        ),
      );
    } catch (e) {
      messenger.hideCurrentSnackBar();
      messenger.showSnackBar(
        SnackBar(
          content: Text('Error generating PDF: $e'),
          backgroundColor: AppColors.error,
          behavior: SnackBarBehavior.floating,
        ),
      );
    } finally {
      if (mounted) setState(() => _isGeneratingPdf = false);
    }
  }

  void _onWhatsApp(BuildContext context, InquiryModel lead) async {
    final service = InquiryService();
    final msg =
        lead.whatsAppMessage ?? await service.getWhatsAppMessage(lead.id);

    // Auto-fetch: Hello {ClientName}, ...
    String defaultText = msg?.messageTemplate ?? '';
    if (defaultText.isEmpty) {
      final name = lead.clientName.trim();
      final project = lead.projectName.isNotEmpty
          ? lead.projectName
          : (lead.requirements ?? lead.details);
      if (project.isNotEmpty &&
          project != name &&
          project != 'Project Inquiry') {
        defaultText =
            'Hello $name, thank you for reaching out to us regarding $project.';
      } else {
        defaultText =
            'Hello $name, thank you for reaching out to us. How can we help you today?';
      }
    } else {
      defaultText = service.resolveTemplate(defaultText, lead);
    }

    if (!context.mounted) return;

    showWorkspaceDialog(
      context: context,
      builder: (ctx) => _WhatsAppMessageDialog(
        lead: lead,
        initialMessage: defaultText,
        onSend: (selectedPhones, messageText) async {
          // 1. Save template for this lead
          try {
            await ref
                .read(leadsProvider.notifier)
                .saveWhatsAppMessage(lead.id, messageText);
          } catch (_) {}

          // 2. Launch WhatsApp for selected numbers
          for (var p in selectedPhones) {
            final clean = p.replaceAll(RegExp(r'[^\d]'), '');
            final fullNumber = clean.length == 10 ? '91$clean' : clean;
            final uri = Uri.parse(
                'https://wa.me/$fullNumber?text=${Uri.encodeComponent(messageText)}');
            if (await canLaunchUrl(uri)) {
              await launchUrl(uri, mode: LaunchMode.externalApplication);
            }
          }
        },
      ),
    );
  }

  void _showFollowUpModal(BuildContext context, InquiryModel lead,
      [LeadFollowup? existingFollowup]) {
    showWorkspaceDialog(
      context: context,
      builder: (ctx) => _FollowUpDialog(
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

  void _showEditFollowUpModal(
      BuildContext context, InquiryModel lead, LeadFollowup followup) {
    _showFollowUpModal(context, lead, followup);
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
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.red,
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(8)),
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

  void _confirmLead(BuildContext context, InquiryModel lead) {
    if (lead.projectId != null && lead.projectId!.isNotEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
            content: Text('Project already created for this lead!'),
            backgroundColor: AppColors.info),
      );
      return;
    }

    showAddEditProjectDialog(
      context,
      prefillLead: lead,
      onProjectCreated: (created) async {
        // Refresh leads so projectId updates and button switches to "Open Project"
        if (mounted) {
          try {
            await ref.read(leadsProvider.notifier).load();
          } catch (_) {}
        }
      },
    );
  }

  void _showEditModal(BuildContext context, InquiryModel lead) {
    showWorkspaceDialog(
      context: context,
      builder: (ctx) => _EditLeadDialog(
        lead: lead,
        onSaved: (data) async {
          await ref.read(leadsProvider.notifier).updateLead(lead.id, data);
        },
      ),
    );
  }

  void _deleteLead(BuildContext context, InquiryModel lead) async {
    final messenger = ScaffoldMessenger.of(context);
    final confirmed = await showDeleteConfirmationDialog(
      context,
      title: 'Delete Lead',
      message:
          'Are you sure you want to permanently delete "${lead.clientName}"? This will also remove all follow-ups, payments, and messages for this lead.',
    );

    if (confirmed == true && mounted) {
      setState(() => _isDeleting = true);
      try {
        await widget.onDelete(lead.id);
        messenger.showSnackBar(
          SnackBar(
            content: Text('${lead.clientName} deleted successfully.'),
            backgroundColor: AppColors.success,
            behavior: SnackBarBehavior.floating,
          ),
        );
      } catch (e) {
        messenger.showSnackBar(
          SnackBar(
              content: Text('Error: $e'),
              backgroundColor: AppColors.error,
              behavior: SnackBarBehavior.floating),
        );
      } finally {
        if (mounted) setState(() => _isDeleting = false);
      }
    }
  }
}

// =============================================================

class _StatusBadge extends StatelessWidget {
  final String status;
  const _StatusBadge({required this.status});

  @override
  Widget build(BuildContext context) {
    final color = _statusColor(status);
    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 250),
      transitionBuilder: (child, anim) =>
          FadeTransition(opacity: anim, child: child),
      child: Container(
        key: ValueKey(status),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.15),
          borderRadius: BorderRadius.circular(20),
        ),
        child: Text(
          status,
          style: TextStyle(
              color: color, fontWeight: FontWeight.w600, fontSize: 12),
        ),
      ),
    );
  }
}

// =============================================================
// WhatsApp Message Section (inside expanded card)
// =============================================================
class _WhatsAppMessageSection extends ConsumerStatefulWidget {
  final InquiryModel lead;
  const _WhatsAppMessageSection({required this.lead});

  @override
  ConsumerState<_WhatsAppMessageSection> createState() =>
      _WhatsAppMessageSectionState();
}

class _WhatsAppMessageSectionState
    extends ConsumerState<_WhatsAppMessageSection> {
  late TextEditingController _msgController;
  bool _isSaving = false;

  @override
  void initState() {
    super.initState();
    _msgController = TextEditingController(
      text: widget.lead.whatsAppMessage?.messageTemplate ??
          'Hello {{name}}, thank you for contacting us regarding {{requirements}}.',
    );
    _loadMessage();
  }

  @override
  void dispose() {
    _msgController.dispose();
    super.dispose();
  }

  Future<void> _loadMessage() async {
    final service = InquiryService();
    final msg = await service.getWhatsAppMessage(widget.lead.id);
    if (msg != null && mounted) {
      setState(() => _msgController.text = msg.messageTemplate);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'WhatsApp Message',
          style: TextStyle(
            fontWeight: FontWeight.bold,
            fontSize: 14,
            color:
                isDark ? AppColors.textPrimaryDark : AppColors.textPrimaryLight,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          'Use {{name}}, {{phone}}, {{requirements}} as variables',
          style: TextStyle(
            fontSize: 11,
            color: isDark
                ? AppColors.textSecondaryDark
                : AppColors.textSecondaryLight,
          ),
        ),
        const SizedBox(height: 8),
        TextField(
          controller: _msgController,
          maxLines: 3,
          decoration: InputDecoration(
            hintText: 'Type your WhatsApp message template here...',
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
            contentPadding: const EdgeInsets.all(12),
          ),
        ),
        const SizedBox(height: 10),
        SizedBox(
          height: 40,
          child: ElevatedButton.icon(
            onPressed: _isSaving
                ? null
                : () async {
                    setState(() => _isSaving = true);
                    final messenger = ScaffoldMessenger.of(context);
                    try {
                      await ref
                          .read(leadsProvider.notifier)
                          .saveWhatsAppMessage(
                            widget.lead.id,
                            _msgController.text.trim(),
                          );
                      messenger.showSnackBar(
                        const SnackBar(
                            content: Text('Message saved'),
                            backgroundColor: AppColors.success,
                            behavior: SnackBarBehavior.floating),
                      );
                    } catch (e) {
                      messenger.showSnackBar(
                        SnackBar(
                            content: Text('Error: $e'),
                            backgroundColor: AppColors.error,
                            behavior: SnackBarBehavior.floating),
                      );
                    } finally {
                      if (mounted) setState(() => _isSaving = false);
                    }
                  },
            icon: _isSaving
                ? const SizedBox(
                    width: 14,
                    height: 14,
                    child: CircularProgressIndicator(
                        strokeWidth: 2, color: Colors.white))
                : const Icon(LucideIcons.save, size: 16),
            label: const Text('Save Message'),
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFF25D366),
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10)),
              padding: const EdgeInsets.symmetric(horizontal: 16),
            ),
          ),
        ),
      ],
    );
  }
}

// =============================================================
// Follow-up Dialog
// =============================================================
class _FollowUpDialog extends StatefulWidget {
  final InquiryModel lead;
  final LeadFollowup? existingFollowup;
  final Future<void> Function(String note, DateTime? date, String type) onSave;
  const _FollowUpDialog({
    required this.lead,
    this.existingFollowup,
    required this.onSave,
  });

  @override
  State<_FollowUpDialog> createState() => _FollowUpDialogState();
}

class _FollowUpDialogState extends State<_FollowUpDialog> {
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
    'Sent Quotation',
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

  void _applyOutcomeTag(String tag) {
    final current = _noteController.text.trim();
    if (current.isEmpty) {
      _noteController.text = tag;
    } else if (!current.contains(tag)) {
      _noteController.text = '$current • $tag';
    }
    setState(() {});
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

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Dialog(
      backgroundColor: Colors.transparent,
      insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 20),
      child: Container(
        width: 480,
        padding: const EdgeInsets.all(26),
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
                  child: const Icon(LucideIcons.calendarClock,
                      color: AppColors.primary, size: 22),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        widget.existingFollowup != null
                            ? 'Edit Follow-up'
                            : 'Schedule Follow-up',
                        style: TextStyle(
                            fontSize: 18, fontWeight: FontWeight.bold),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        '${widget.lead.clientName} • ${widget.lead.projectName.isNotEmpty ? widget.lead.projectName : "Inquiry"}',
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
            const SizedBox(height: 20),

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
            const SizedBox(height: 18),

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
            // Quick preset chips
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
            // Date Picker Box
            InkWell(
              onTap: () async {
                final date = await showDatePicker(
                  context: context,
                  initialDate: _selectedDate ??
                      DateTime.now().add(const Duration(days: 1)),
                  firstDate: DateTime.now(),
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
                    const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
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
                        size: 16, color: AppColors.primary),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        _selectedDate != null
                            ? DateFormat('EEEE, dd MMM yyyy • h:mm a')
                                .format(_selectedDate!)
                            : 'Select date and time',
                        style: TextStyle(
                          fontSize: 13,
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
            const SizedBox(height: 18),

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
              style: const TextStyle(fontSize: 13.5),
              decoration: InputDecoration(
                hintText:
                    'e.g. Call client to discuss proposal & pricing quotation...',
                hintStyle: TextStyle(
                    fontSize: 13,
                    color: isDark ? Colors.white38 : Colors.grey.shade400),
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
                contentPadding: const EdgeInsets.all(14),
              ),
            ),
            const SizedBox(height: 24),

            // ── Actions ──
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                OutlinedButton(
                  onPressed: () => Navigator.of(context).pop(),
                  style: OutlinedButton.styleFrom(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 20, vertical: 12),
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10)),
                    side: BorderSide(
                        color: isDark ? Colors.white24 : Colors.grey.shade300),
                  ),
                  child: Text(
                    'Cancel',
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: isDark ? Colors.white70 : Colors.grey.shade700,
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                ElevatedButton.icon(
                  onPressed: _isSaving
                      ? null
                      : () async {
                          final rawNote = _noteController.text.trim();
                          if (rawNote.isEmpty) {
                            setState(() => _noteError =
                                'Please enter a note for the follow-up');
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
                              const SnackBar(
                                content:
                                    Text('Follow-up scheduled successfully!'),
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
                          width: 15,
                          height: 15,
                          child: CircularProgressIndicator(
                              strokeWidth: 2, color: Colors.white))
                      : Icon(LucideIcons.send,
                          size: 15,
                          color: isDark
                              ? AppColors.primaryLight
                              : AppColors.primary),
                  label: Text(
                    _isSaving ? 'Scheduling...' : 'Save Follow-up',
                    style: TextStyle(
                      fontSize: 13,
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
                    padding: const EdgeInsets.symmetric(
                        horizontal: 22, vertical: 12),
                    elevation: 0,
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(999)),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _presetChip(String label, int days, bool isDark) {
    final now = DateTime.now();
    final target = DateTime(now.year, now.month, now.day + days);
    final isSelected = _selectedDate != null &&
        _selectedDate!.year == target.year &&
        _selectedDate!.month == target.month &&
        _selectedDate!.day == target.day;

    return InkWell(
      onTap: () => _setDatePreset(days),
      borderRadius: BorderRadius.circular(8),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4.5),
        decoration: BoxDecoration(
          color: isSelected
              ? AppColors.primary.withValues(alpha: 0.12)
              : (isDark
                  ? Colors.white.withValues(alpha: 0.04)
                  : Colors.grey.withValues(alpha: 0.06)),
          borderRadius: BorderRadius.circular(8),
          border: Border.all(
            color: isSelected
                ? AppColors.primary.withValues(alpha: isDark ? 0.55 : 0.38)
                : (isDark ? Colors.white10 : Colors.black12),
            width: 1.0,
          ),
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
}

// =============================================================
// Add Lead Dialog (Compact CRM 2-Column Responsive Form)
// =============================================================
class _AddLeadDialog extends ConsumerStatefulWidget {
  final Future<void> Function(InquiryModel lead, List<String> extraPhones)
      onCreated;
  const _AddLeadDialog({required this.onCreated});

  @override
  ConsumerState<_AddLeadDialog> createState() => _AddLeadDialogState();
}

class _AddLeadDialogState extends ConsumerState<_AddLeadDialog> {
  final _nameC = TextEditingController();
  final _companyNameC = TextEditingController();
  final _projectNameC = TextEditingController();
  final _emailC = TextEditingController();
  final _budgetC = TextEditingController();
  final _detailsC = TextEditingController();
  final _assignmentNoteC = TextEditingController();
  final _customLostReasonC = TextEditingController();

  final List<TextEditingController> _phoneControllers = [
    TextEditingController()
  ];
  int _primaryPhoneIndex = 0;

  // Lead attributes
  final String _status = 'New';
  final String _priority = 'Medium';
  final String _temperature = 'Warm';
  String? _source = 'Website';
  String? _requirementType;
  String? _preferredContactMethod = 'WhatsApp';
  String? _lostReason;
  DateTime? _expectedCompletionDate;
  final List<String> _expectedDateTodos = [];
  final TextEditingController _todoController = TextEditingController();

  // Assignment mode: 'myself' or 'employee'
  String _assignmentMode = 'myself';
  String? _assignedEmployeeId;
  String? _assignedEmployeeName;

  bool _showMoreDetails = false;
  bool _isSaving = false;

  // Validation error strings (inline)
  String? _nameError;
  String? _projectError;
  String? _phoneError;
  String? _emailError;
  String? _contactRequirementError;
  final _sources = const [
    'Website',
    'WhatsApp',
    'Instagram',
    'Facebook',
    'Referral',
    'Phone Call',
    'Walk-in',
    'Other'
  ];
  final _requirementTypes = const [
    'New Project',
    'Existing Project',
    'Maintenance / Support',
    'Upgrade / Modification',
    'Consultation',
    'Other'
  ];
  final _preferredContactMethods = const ['WhatsApp', 'Phone', 'Email'];

  @override
  void dispose() {
    _nameC.dispose();
    _companyNameC.dispose();
    _projectNameC.dispose();
    _emailC.dispose();
    _budgetC.dispose();
    _detailsC.dispose();
    _assignmentNoteC.dispose();
    _customLostReasonC.dispose();
    _todoController.dispose();
    for (var c in _phoneControllers) {
      c.dispose();
    }
    super.dispose();
  }

  void _addPhoneField() {
    if (_phoneControllers.length >= 5) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Maximum 5 phone numbers allowed per lead.'),
          behavior: SnackBarBehavior.floating,
        ),
      );
      return;
    }
    setState(() {
      _phoneControllers.add(TextEditingController());
    });
  }

  void _removePhoneField(int index) {
    if (_phoneControllers.length <= 1) return;
    setState(() {
      _phoneControllers[index].dispose();
      _phoneControllers.removeAt(index);
      if (_primaryPhoneIndex >= _phoneControllers.length) {
        _primaryPhoneIndex = 0;
      }
    });
  }

  bool _validateForm() {
    bool isValid = true;
    setState(() {
      // 1. Client Name Validation
      final name = _nameC.text.trim();
      if (name.isEmpty) {
        _nameError = 'Client Name is required.';
        isValid = false;
      } else if (RegExp(r'^\d+$').hasMatch(name)) {
        _nameError = 'Client Name cannot be a number.';
        isValid = false;
      } else if (!RegExp(r"^[A-Za-z][A-Za-z .'-]{1,49}$").hasMatch(name)) {
        _nameError =
            'Enter a valid client name (letters, spaces, dots, hyphens only).';
        isValid = false;
      } else {
        _nameError = null;
      }

      // 2. Project / Service Interest Validation
      final project = _projectNameC.text.trim();
      if (project.isEmpty) {
        _projectError = 'Project / Service Interest is required.';
        isValid = false;
      } else {
        _projectError = null;
      }

      // 3. Primary Phone Validation
      final primaryPhone =
          _phoneControllers.isNotEmpty ? _phoneControllers[0].text.trim() : '';
      if (primaryPhone.isNotEmpty) {
        final cleaned = primaryPhone
            .replaceAll(RegExp(r'[\s\-\(\)\+]'), '')
            .replaceFirst(RegExp(r'^91'), '');
        if (!RegExp(r'^[6-9]\d{9}$').hasMatch(cleaned)) {
          _phoneError = 'Enter a valid 10-digit Indian phone number.';
          isValid = false;
        } else {
          _phoneError = null;
        }
      } else {
        _phoneError = null;
      }

      // 4. Email Validation
      final email = _emailC.text.trim();
      if (email.isNotEmpty) {
        if (!RegExp(r'^[\w\.\-\+]+@[\w\-]+\.[a-zA-Z]{2,}$').hasMatch(email)) {
          _emailError = 'Enter a valid email address.';
          isValid = false;
        } else {
          _emailError = null;
        }
      } else {
        _emailError = null;
      }

      // 5. Contact Requirement (At least one contact method)
      if (primaryPhone.isEmpty && email.isEmpty) {
        _contactRequirementError =
            'Add at least one phone number or email address.';
        isValid = false;
      } else {
        _contactRequirementError = null;
      }
    });

    return isValid;
  }

  Future<void> _save() async {
    if (!_validateForm()) return;

    final primaryPhoneRaw = _phoneControllers[_primaryPhoneIndex].text.trim();
    final primaryCleaned = primaryPhoneRaw
        .replaceAll(RegExp(r'[\s\-\(\)\+]'), '')
        .replaceFirst(RegExp(r'^91'), '');

    final extraPhones = _phoneControllers
        .map((c) => c.text
            .trim()
            .replaceAll(RegExp(r'[\s\-\(\)\+]'), '')
            .replaceFirst(RegExp(r'^91'), ''))
        .where((p) => p.isNotEmpty && p != primaryCleaned)
        .toSet()
        .toList();

    final rawBudget =
        _budgetC.text.trim().replaceAll(',', '').replaceAll('₹', '');
    final budgetVal = double.tryParse(rawBudget) ?? 0.0;

    final effectiveLostReason = _status == 'Lost'
        ? (_lostReason == 'Other'
            ? 'Other: ${_customLostReasonC.text.trim()}'
            : _lostReason)
        : null;

    final currentUser = ref.read(currentUserProvider).asData?.value;
    final currentUserName =
        (currentUser?.name != null && currentUser!.name.isNotEmpty)
            ? currentUser.name
            : 'Pratham';
    final currentUserEmpId =
        (currentUser?.employeeId != null && currentUser!.employeeId!.isNotEmpty)
            ? currentUser.employeeId!
            : (currentUser?.email ?? 'admin');

    final isAssignToMyself = _assignmentMode == 'myself';

    String? finalNotes;
    if (_expectedCompletionDate != null && _expectedDateTodos.isNotEmpty) {
      final dateStr =
          DateFormat('dd MMM yyyy').format(_expectedCompletionDate!);
      final listStr = _expectedDateTodos.map((t) => '• $t').join('\n');
      finalNotes = '--- Tasks for $dateStr ---\n$listStr';
    }

    final lead = InquiryModel(
      id: '',
      clientName: _nameC.text.trim(),
      companyName: _companyNameC.text.trim(),
      clientPhone: primaryCleaned,
      clientEmail: _emailC.text.trim(),
      projectName: _projectNameC.text.trim(),
      details: '',
      status: _status,
      priority: _priority,
      temperature: _temperature,
      source: _source,
      budget: budgetVal,
      handlerType: isAssignToMyself ? 'ADMIN' : 'EMPLOYEE',
      assignedEmployeeId:
          isAssignToMyself ? currentUserEmpId : _assignedEmployeeId,
      assignedEmployeeName:
          isAssignToMyself ? currentUserName : _assignedEmployeeName,
      assignedBy: currentUserName,
      assignmentNote: isAssignToMyself ? null : _assignmentNoteC.text.trim(),
      preferredContactMethod: _preferredContactMethod,
      requirementType: _requirementType,
      expectedDecisionDate: _expectedCompletionDate,
      notes: finalNotes,
      nextFollowup: null,
      lostReason: effectiveLostReason,
      createdBy: currentUserName,
      createdAt: DateTime.now(),
    );

    final navigator = Navigator.of(context);
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _isSaving = true);

    try {
      await widget.onCreated(lead, extraPhones);
      navigator.pop();
      messenger.showSnackBar(
        const SnackBar(
          content: Text('Lead created successfully!'),
          backgroundColor: AppColors.success,
          behavior: SnackBarBehavior.floating,
        ),
      );
    } catch (e) {
      messenger.showSnackBar(
        SnackBar(
          content: Text('Failed to create lead: $e'),
          backgroundColor: AppColors.error,
          behavior: SnackBarBehavior.floating,
        ),
      );
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final employees = ref.watch(employeesProvider);
    final projects = ref.watch(dynamicProjectsProvider);
    final currentUser = ref.watch(currentUserProvider).asData?.value;
    final currentUserName =
        (currentUser?.name != null && currentUser!.name.isNotEmpty)
            ? currentUser.name
            : 'Pratham';

    return Dialog(
      backgroundColor: Colors.transparent,
      insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 20),
      child: Container(
        width: 790,
        constraints: BoxConstraints(
          maxHeight: MediaQuery.of(context).size.height * 0.90,
        ),
        padding: const EdgeInsets.fromLTRB(26, 22, 26, 22),
        decoration: BoxDecoration(
          color: isDark ? const Color(0xFF1E293B) : Colors.white,
          borderRadius: BorderRadius.circular(20),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.28),
              blurRadius: 30,
              offset: const Offset(0, 10),
            )
          ],
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // ─── Header ───
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(9),
                  decoration: BoxDecoration(
                    color: AppColors.primary.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: const Icon(LucideIcons.userPlus,
                      color: AppColors.primary, size: 20),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Add New Lead',
                        style: TextStyle(
                            fontSize: 18, fontWeight: FontWeight.bold),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        'Capture, qualify and assign project inquiry.',
                        style: TextStyle(
                          fontSize: 12,
                          color: isDark ? Colors.white54 : Colors.grey.shade600,
                        ),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  icon: const Icon(LucideIcons.x, size: 18),
                  tooltip: 'Close',
                  onPressed: () => Navigator.of(context).pop(),
                ),
              ],
            ),
            const SizedBox(height: 14),
            const Divider(height: 1),
            const SizedBox(height: 14),

            // ─── Scrollable Form Body ───
            Expanded(
              child: SingleChildScrollView(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // ── 1. Basic & Company Details ──
                    _sectionHeader('BASIC & COMPANY DETAILS'),
                    const SizedBox(height: 8),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: _compactField(
                            controller: _nameC,
                            label: 'Client Name *',
                            icon: LucideIcons.user,
                            hint: 'e.g. Rahul Sharma',
                            isDark: isDark,
                            errorText: _nameError,
                            onChanged: (_) {
                              if (_nameError != null) {
                                setState(() => _nameError = null);
                              }
                            },
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: _compactField(
                            controller: _companyNameC,
                            label: 'Company / Business Name',
                            icon: LucideIcons.building2,
                            hint: 'e.g. Tech24 Solutions',
                            isDark: isDark,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: _compactField(
                            controller: _projectNameC,
                            label: 'Project / Service Interest *',
                            icon: LucideIcons.folder,
                            hint: 'e.g. Website Development, CRM Software',
                            isDark: isDark,
                            errorText: _projectError,
                            onChanged: (_) {
                              if (_projectError != null) {
                                setState(() => _projectError = null);
                              }
                            },
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: _compactField(
                            controller: _budgetC,
                            label: 'Estimated Budget (₹)',
                            icon: LucideIcons.indianRupee,
                            hint: 'e.g. 50000',
                            isDark: isDark,
                            keyboardType: TextInputType.number,
                            inputFormatters: [
                              FilteringTextInputFormatter.digitsOnly,
                              IndianCurrencyFormatter(),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),

                    // ── 2. Contact Information ──
                    _sectionHeader('CONTACT INFORMATION'),
                    const SizedBox(height: 8),

                    // Multiple Phone Numbers
                    ...List.generate(_phoneControllers.length, (index) {
                      final isPrimary = index == _primaryPhoneIndex;
                      return Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(
                              child: _compactField(
                                controller: _phoneControllers[index],
                                label: index == 0
                                    ? 'Primary Phone Number *'
                                    : 'Secondary Phone ${index + 1}',
                                icon: LucideIcons.phone,
                                hint: 'e.g. 9876543210',
                                isDark: isDark,
                                keyboardType: TextInputType.phone,
                                inputFormatters: [
                                  FilteringTextInputFormatter.digitsOnly,
                                  LengthLimitingTextInputFormatter(10),
                                ],
                                errorText: index == 0 ? _phoneError : null,
                                onChanged: (_) {
                                  if (_phoneError != null) {
                                    setState(() => _phoneError = null);
                                  }
                                  if (_contactRequirementError != null) {
                                    setState(
                                        () => _contactRequirementError = null);
                                  }
                                },
                              ),
                            ),
                            const SizedBox(width: 8),
                            Padding(
                              padding: const EdgeInsets.only(top: 22),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Tooltip(
                                    message: isPrimary
                                        ? 'Primary Number'
                                        : 'Set as Primary',
                                    child: InkWell(
                                      onTap: () => setState(
                                          () => _primaryPhoneIndex = index),
                                      borderRadius: BorderRadius.circular(8),
                                      child: Container(
                                        padding: const EdgeInsets.symmetric(
                                            horizontal: 8, vertical: 8),
                                        decoration: BoxDecoration(
                                          color: isPrimary
                                              ? AppColors.primary
                                                  .withValues(alpha: 0.12)
                                              : (isDark
                                                  ? Colors.white
                                                      .withValues(alpha: 0.04)
                                                  : Colors.grey
                                                      .withValues(alpha: 0.08)),
                                          borderRadius:
                                              BorderRadius.circular(8),
                                          border: Border.all(
                                            color: isPrimary
                                                ? AppColors.primary
                                                : (isDark
                                                    ? Colors.white10
                                                    : Colors.black12),
                                          ),
                                        ),
                                        child: Row(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            Icon(
                                              isPrimary
                                                  ? LucideIcons.checkCircle2
                                                  : LucideIcons.circle,
                                              size: 14,
                                              color: isPrimary
                                                  ? AppColors.primary
                                                  : Colors.grey,
                                            ),
                                            const SizedBox(width: 4),
                                            Text(
                                              isPrimary
                                                  ? 'Primary'
                                                  : 'Make Primary',
                                              style: TextStyle(
                                                fontSize: 11,
                                                fontWeight: isPrimary
                                                    ? FontWeight.bold
                                                    : FontWeight.normal,
                                                color: isPrimary
                                                    ? AppColors.primary
                                                    : (isDark
                                                        ? Colors.white70
                                                        : Colors.black87),
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ),
                                  ),
                                  if (_phoneControllers.length > 1) ...[
                                    const SizedBox(width: 6),
                                    IconButton(
                                      tooltip: 'Remove',
                                      icon: const Icon(LucideIcons.trash2,
                                          size: 16, color: AppColors.error),
                                      onPressed: () => _removePhoneField(index),
                                    ),
                                  ],
                                ],
                              ),
                            ),
                          ],
                        ),
                      );
                    }),

                    if (_phoneControllers.length < 5)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: TextButton.icon(
                          onPressed: _addPhoneField,
                          icon: const Icon(LucideIcons.plus, size: 14),
                          label: const Text('Add another number',
                              style: TextStyle(fontSize: 12.5)),
                          style: TextButton.styleFrom(
                            foregroundColor: AppColors.primary,
                            padding: const EdgeInsets.symmetric(
                                horizontal: 4, vertical: 0),
                            visualDensity: VisualDensity.compact,
                          ),
                        ),
                      ),

                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: _compactField(
                            controller: _emailC,
                            label: 'Email Address',
                            icon: LucideIcons.mail,
                            hint: 'e.g. client@company.com',
                            isDark: isDark,
                            keyboardType: TextInputType.emailAddress,
                            errorText: _emailError,
                            onChanged: (_) {
                              if (_emailError != null) {
                                setState(() => _emailError = null);
                              }
                              if (_contactRequirementError != null) {
                                setState(() => _contactRequirementError = null);
                              }
                            },
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: AppCompactDropdown<String>(
                            label: 'Preferred Contact Method',
                            value: _preferredContactMethod,
                            items: _preferredContactMethods,
                            itemLabel: (v) => v,
                            onChanged: (v) =>
                                setState(() => _preferredContactMethod = v),
                            isDark: isDark,
                            hint: 'Select method (Optional)',
                            prefixIcon: LucideIcons.messageSquare,
                          ),
                        ),
                      ],
                    ),

                    if (_contactRequirementError != null)
                      Padding(
                        padding: const EdgeInsets.only(top: 6),
                        child: Row(
                          children: [
                            const Icon(LucideIcons.alertCircle,
                                size: 13, color: AppColors.error),
                            const SizedBox(width: 5),
                            Text(
                              _contactRequirementError!,
                              style: const TextStyle(
                                  fontSize: 11.5,
                                  color: AppColors.error,
                                  fontWeight: FontWeight.w600),
                            ),
                          ],
                        ),
                      ),
                    const SizedBox(height: 16),

                    // ── 3. Source ──
                    _sectionHeader('SOURCE'),
                    const SizedBox(height: 8),
                    AppCompactDropdown<String>(
                      label: 'Lead Source',
                      value: _source,
                      items: _sources,
                      itemLabel: (v) => v,
                      onChanged: (v) => setState(() => _source = v),
                      isDark: isDark,
                      prefixIcon: LucideIcons.globe,
                    ),
                    const SizedBox(height: 16),

                    // ── 4. Assignment ──
                    _sectionHeader('ASSIGNMENT'),
                    const SizedBox(height: 8),
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: isDark
                            ? Colors.white.withValues(alpha: 0.03)
                            : Colors.grey.withValues(alpha: 0.04),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                            color: isDark ? Colors.white10 : Colors.black12),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          RadioGroup<String>(
                            groupValue: _assignmentMode,
                            onChanged: (v) {
                              if (v != null) setState(() => _assignmentMode = v);
                            },
                            child: Row(
                              children: [
                                _assignmentRadio(
                                    'Handle Myself', 'myself', isDark),
                                const SizedBox(width: 16),
                                _assignmentRadio(
                                    'Assign to Employee', 'employee', isDark),
                              ],
                            ),
                          ),
                          const SizedBox(height: 10),
                          if (_assignmentMode == 'myself')
                            Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 12, vertical: 8),
                              decoration: BoxDecoration(
                                color:
                                    AppColors.primary.withValues(alpha: 0.08),
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: Row(
                                children: [
                                  const Icon(LucideIcons.userCheck,
                                      size: 16, color: AppColors.primary),
                                  const SizedBox(width: 8),
                                  Text(
                                    'Assigned To: $currentUserName (You)',
                                    style: const TextStyle(
                                        fontSize: 12.5,
                                        fontWeight: FontWeight.w600,
                                        color: AppColors.primary),
                                  ),
                                ],
                              ),
                            )
                          else ...[
                            Row(
                              children: [
                                Expanded(
                                  child: AppCompactDropdown<EmployeeModel>(
                                    label: 'Select Active Employee *',
                                    value: employees
                                        .where((e) =>
                                            e.name == _assignedEmployeeName)
                                        .firstOrNull,
                                    items: employees,
                                    itemLabel: (emp) => emp.name,
                                    subtitleBuilder: (emp) {
                                      final count = projects
                                          .where((p) =>
                                              p.managerId == emp.id ||
                                              p.teamMembers
                                                  .contains(emp.name) ||
                                              p.members.any((m) =>
                                                  m.employeeId == emp.id))
                                          .length;
                                      return '${emp.department} • $count active project${count == 1 ? '' : 's'}';
                                    },
                                    onChanged: (emp) {
                                      setState(() {
                                        _assignedEmployeeName = emp.name;
                                        _assignedEmployeeId = emp.employeeId;
                                      });
                                    },
                                    isDark: isDark,
                                    prefixIcon: LucideIcons.user,
                                    hint: 'Select employee',
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 8),
                            _compactField(
                              controller: _assignmentNoteC,
                              label: 'Assignment Note (Optional)',
                              icon: LucideIcons.stickyNote,
                              hint:
                                  'e.g. Please contact client on WhatsApp and share proposal.',
                              isDark: isDark,
                              maxLines: 1,
                            ),
                          ],
                        ],
                      ),
                    ),
                    const SizedBox(height: 16),

                    // ── 5. More Details (Expandable) ──
                    InkWell(
                      onTap: () =>
                          setState(() => _showMoreDetails = !_showMoreDetails),
                      borderRadius: BorderRadius.circular(8),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 4),
                        child: Row(
                          children: [
                            Text(
                              'More Details',
                              style: TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.bold,
                                color: AppColors.primary,
                              ),
                            ),
                            const SizedBox(width: 4),
                            Icon(
                              _showMoreDetails
                                  ? LucideIcons.chevronUp
                                  : LucideIcons.chevronDown,
                              size: 15,
                              color: AppColors.primary,
                            ),
                          ],
                        ),
                      ),
                    ),

                    if (_showMoreDetails) ...[
                      const SizedBox(height: 10),
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(
                            child: AppCompactDropdown<String>(
                              label: 'Requirement Type',
                              value: _requirementType,
                              items: _requirementTypes,
                              itemLabel: (v) => v,
                              onChanged: (v) =>
                                  setState(() => _requirementType = v),
                              isDark: isDark,
                              hint: 'Select type (Optional)',
                              prefixIcon: LucideIcons.layers,
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'Expected Completion Date',
                                  style: TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w600,
                                    color: isDark
                                        ? Colors.white70
                                        : const Color(0xFF475569),
                                  ),
                                ),
                                const SizedBox(height: 5),
                                InkWell(
                                  onTap: () async {
                                    final date = await showDatePicker(
                                      context: context,
                                      initialDate: _expectedCompletionDate ??
                                          DateTime.now()
                                              .add(const Duration(days: 7)),
                                      firstDate: DateTime.now(),
                                      lastDate: DateTime.now()
                                          .add(const Duration(days: 365)),
                                    );
                                    if (date != null) {
                                      setState(
                                          () => _expectedCompletionDate = date);
                                    }
                                  },
                                  borderRadius: BorderRadius.circular(10),
                                  child: Container(
                                    height: 42,
                                    padding: const EdgeInsets.symmetric(
                                        horizontal: 12),
                                    decoration: BoxDecoration(
                                      color: isDark
                                          ? Colors.white.withValues(alpha: 0.04)
                                          : Colors.grey.withValues(alpha: 0.06),
                                      borderRadius: BorderRadius.circular(10),
                                      border: Border.all(
                                          color: isDark
                                              ? Colors.white10
                                              : Colors.black12),
                                    ),
                                    child: Row(
                                      children: [
                                        const Icon(LucideIcons.calendarCheck,
                                            size: 16, color: AppColors.primary),
                                        const SizedBox(width: 8),
                                        Expanded(
                                          child: Text(
                                            _expectedCompletionDate != null
                                                ? DateFormat('dd MMM yyyy')
                                                    .format(
                                                        _expectedCompletionDate!)
                                                : 'Select date',
                                            style: TextStyle(
                                              fontSize: 13,
                                              color: _expectedCompletionDate !=
                                                      null
                                                  ? (isDark
                                                      ? Colors.white
                                                      : Colors.black87)
                                                  : (isDark
                                                      ? Colors.white38
                                                      : Colors.grey.shade500),
                                            ),
                                          ),
                                        ),
                                        if (_expectedCompletionDate != null)
                                          GestureDetector(
                                            onTap: () => setState(() =>
                                                _expectedCompletionDate = null),
                                            child: const Icon(LucideIcons.x,
                                                size: 15, color: Colors.grey),
                                          ),
                                      ],
                                    ),
                                  ),
                                ),
                                if (_expectedCompletionDate != null) ...[
                                  const SizedBox(height: 12),
                                  Text(
                                    'Tasks for this Date',
                                    style: TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w600,
                                      color: isDark
                                          ? Colors.white70
                                          : const Color(0xFF475569),
                                    ),
                                  ),
                                  const SizedBox(height: 6),
                                  Row(
                                    crossAxisAlignment: CrossAxisAlignment.end,
                                    children: [
                                      Expanded(
                                        child: _compactField(
                                          controller: _todoController,
                                          label: '',
                                          icon: LucideIcons.checkSquare,
                                          hint: 'e.g. Follow up with client...',
                                          isDark: isDark,
                                        ),
                                      ),
                                      const SizedBox(width: 8),
                                      InkWell(
                                        onTap: () {
                                          if (_todoController.text
                                              .trim()
                                              .isNotEmpty) {
                                            setState(() {
                                              _expectedDateTodos.add(
                                                  _todoController.text.trim());
                                              _todoController.clear();
                                            });
                                          }
                                        },
                                        borderRadius: BorderRadius.circular(10),
                                        child: Container(
                                          height: 42,
                                          padding: const EdgeInsets.symmetric(
                                              horizontal: 16),
                                          decoration: BoxDecoration(
                                            color: AppColors.primary,
                                            borderRadius:
                                                BorderRadius.circular(10),
                                          ),
                                          alignment: Alignment.center,
                                          child: const Text('Add',
                                              style: TextStyle(
                                                  color: Colors.white,
                                                  fontSize: 13,
                                                  fontWeight: FontWeight.w600)),
                                        ),
                                      ),
                                    ],
                                  ),
                                  if (_expectedDateTodos.isNotEmpty) ...[
                                    const SizedBox(height: 8),
                                    Container(
                                      padding: const EdgeInsets.all(12),
                                      decoration: BoxDecoration(
                                        color: isDark
                                            ? Colors.white
                                                .withValues(alpha: 0.04)
                                            : Colors.grey
                                                .withValues(alpha: 0.06),
                                        borderRadius: BorderRadius.circular(10),
                                        border: Border.all(
                                            color: isDark
                                                ? Colors.white10
                                                : Colors.black12),
                                      ),
                                      child: Column(
                                        children: _expectedDateTodos
                                            .asMap()
                                            .entries
                                            .map((entry) {
                                          int idx = entry.key;
                                          String todo = entry.value;
                                          return Padding(
                                            padding: EdgeInsets.only(
                                                bottom: idx ==
                                                        _expectedDateTodos
                                                                .length -
                                                            1
                                                    ? 0
                                                    : 8),
                                            child: Row(
                                              children: [
                                                const Icon(
                                                    LucideIcons.checkCircle2,
                                                    size: 14,
                                                    color: AppColors.primary),
                                                const SizedBox(width: 8),
                                                Expanded(
                                                  child: Text(
                                                    todo,
                                                    style: TextStyle(
                                                      fontSize: 13,
                                                      color: isDark
                                                          ? Colors.white
                                                          : Colors.black87,
                                                    ),
                                                  ),
                                                ),
                                                GestureDetector(
                                                  onTap: () => setState(() =>
                                                      _expectedDateTodos
                                                          .removeAt(idx)),
                                                  child: const Icon(
                                                      LucideIcons.trash2,
                                                      size: 14,
                                                      color: AppColors.error),
                                                ),
                                              ],
                                            ),
                                          );
                                        }).toList(),
                                      ),
                                    ),
                                  ],
                                ],
                              ],
                            ),
                          ),
                        ],
                      ),
                    ],
                  ],
                ),
              ),
            ),

            const SizedBox(height: 14),
            const Divider(height: 1),
            const SizedBox(height: 14),

            // ─── Footer Actions ───
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                OutlinedButton(
                  onPressed:
                      _isSaving ? null : () => Navigator.of(context).pop(),
                  style: OutlinedButton.styleFrom(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 20, vertical: 12),
                    side: BorderSide(
                      color: isDark
                          ? Colors.white.withValues(alpha: 0.15)
                          : const Color(0xFFCBD5E1),
                    ),
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(999)),
                  ),
                  child: const Text('Cancel'),
                ),
                const SizedBox(width: 12),
                ElevatedButton.icon(
                  onPressed: _isSaving ? null : _save,
                  icon: _isSaving
                      ? SizedBox(
                          width: 14,
                          height: 14,
                          child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: isDark
                                  ? AppColors.primaryLight
                                  : AppColors.primary),
                        )
                      : Icon(LucideIcons.save,
                          size: 15,
                          color: isDark
                              ? AppColors.primaryLight
                              : AppColors.primary),
                  label: Text(
                    _isSaving ? 'Saving...' : 'Save Lead',
                    style: TextStyle(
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
                    padding: const EdgeInsets.symmetric(
                        horizontal: 24, vertical: 12),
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

  Widget _sectionHeader(String title) {
    return Text(
      title,
      style: const TextStyle(
        fontSize: 11.5,
        fontWeight: FontWeight.w800,
        letterSpacing: 0.6,
        color: AppColors.primary,
      ),
    );
  }

  Widget _compactField({
    required TextEditingController controller,
    required String label,
    required IconData icon,
    required String hint,
    required bool isDark,
    int maxLines = 1,
    TextInputType? keyboardType,
    String? errorText,
    ValueChanged<String>? onChanged,
    List<TextInputFormatter>? inputFormatters,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          label,
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w600,
            color: isDark ? Colors.white70 : const Color(0xFF475569),
          ),
        ),
        const SizedBox(height: 5),
        TextField(
          controller: controller,
          maxLines: maxLines,
          keyboardType: keyboardType,
          inputFormatters: inputFormatters,
          onChanged: onChanged,
          textAlignVertical: TextAlignVertical.center,
          style: const TextStyle(fontSize: 13.5),
          decoration: InputDecoration(
            hintText: hint,
            hintStyle: TextStyle(
              fontSize: 12.5,
              color: isDark ? Colors.white24 : Colors.grey.shade400,
            ),
            prefixIcon: Icon(icon, size: 16, color: AppColors.primary),
            prefixIconConstraints:
                const BoxConstraints(minWidth: 40, minHeight: 40),
            filled: true,
            fillColor: isDark
                ? Colors.white.withValues(alpha: 0.04)
                : Colors.grey.withValues(alpha: 0.06),
            isDense: true,
            contentPadding:
                const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(10),
              borderSide: BorderSide(
                color: errorText != null
                    ? AppColors.error
                    : (isDark ? Colors.white10 : Colors.black12),
              ),
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(10),
              borderSide: BorderSide(
                color: errorText != null
                    ? AppColors.error
                    : (isDark ? Colors.white10 : Colors.black12),
              ),
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(10),
              borderSide:
                  const BorderSide(color: AppColors.primary, width: 1.5),
            ),
          ),
        ),
        if (errorText != null) ...[
          const SizedBox(height: 3),
          Text(
            errorText,
            style: const TextStyle(
                fontSize: 11,
                color: AppColors.error,
                fontWeight: FontWeight.w500),
          ),
        ],
      ],
    );
  }

  Widget _assignmentRadio(String label, String value, bool isDark) {
    final isSelected = _assignmentMode == value;
    return InkWell(
      onTap: () => setState(() => _assignmentMode = value),
      borderRadius: BorderRadius.circular(8),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Radio<String>(
            value: value,
            activeColor: AppColors.primary,
            materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
            visualDensity: VisualDensity.compact,
          ),
          Text(
            label,
            style: TextStyle(
              fontSize: 13,
              fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
              color: isSelected
                  ? (isDark ? Colors.white : const Color(0xFF0F172A))
                  : (isDark ? Colors.white70 : Colors.grey.shade700),
            ),
          ),
        ],
      ),
    );
  }
}

// =============================================================
// Edit Lead Dialog (Compact CRM 2-Column Responsive Form)
// =============================================================
class _EditLeadDialog extends ConsumerStatefulWidget {
  final InquiryModel lead;
  final Future<void> Function(Map<String, dynamic> data) onSaved;
  const _EditLeadDialog({required this.lead, required this.onSaved});

  @override
  ConsumerState<_EditLeadDialog> createState() => _EditLeadDialogState();
}

class _EditLeadDialogState extends ConsumerState<_EditLeadDialog> {
  late TextEditingController _nameC,
      _companyNameC,
      _projectNameC,
      _phoneC,
      _emailC,
      _budgetC,
      _detailsC;
  late TextEditingController _assignmentNoteC, _customLostReasonC;

  late String _status;
  late String _priority;
  late String _temperature;
  String? _source;
  String? _requirementType;
  String? _preferredContactMethod;
  String? _lostReason;
  String? _assignedEmployeeId;
  String? _assignedEmployeeName;
  DateTime? _nextFollowupDate;
  DateTime? _expectedDecisionDate;
  final List<String> _expectedDateTodos = [];
  final TextEditingController _todoController = TextEditingController();

  String _assignmentMode = 'myself';
  bool _showMoreDetails = false;
  bool _isSaving = false;

  final _allStatuses = const [
    'New',
    'Contacted',
    'Follow Up',
    'Confirmed',
    'Lost',
  ];
  final _sources = const [
    'Website',
    'WhatsApp',
    'Instagram',
    'Facebook',
    'Referral',
    'Phone Call',
    'Walk-in',
    'Other'
  ];
  final _requirementTypes = const [
    'New Project',
    'Existing Project',
    'Maintenance / Support',
    'Upgrade / Modification',
    'Consultation',
    'Other'
  ];
  final _lostReasons = const [
    'Budget too high',
    'Not interested',
    'Went with competitor',
    'Project cancelled',
    'No response',
    'Wrong / incomplete lead',
    'Other'
  ];
  final _preferredContactMethods = const ['WhatsApp', 'Phone', 'Email'];

  @override
  void initState() {
    super.initState();
    final l = widget.lead;
    _nameC = TextEditingController(text: l.clientName);
    _companyNameC = TextEditingController(text: l.companyName);
    _projectNameC = TextEditingController(text: l.projectName);
    _phoneC = TextEditingController(text: l.clientPhone);
    _emailC = TextEditingController(text: l.clientEmail);
    _budgetC = TextEditingController(
        text: l.budget > 0 ? l.budget.toStringAsFixed(0) : '');
    _detailsC = TextEditingController(
        text: l.details.isNotEmpty ? l.details : (l.requirements ?? ''));
    _assignmentNoteC = TextEditingController(text: l.assignmentNote ?? '');
    _customLostReasonC = TextEditingController();

    _status = l.status;
    _priority = l.priority.isNotEmpty ? l.priority : 'Medium';
    _temperature = l.temperature.isNotEmpty ? l.temperature : 'Warm';
    _source = l.source;
    _requirementType = l.requirementType;
    _preferredContactMethod = l.preferredContactMethod;
    _lostReason = l.lostReason;
    _assignedEmployeeId = l.assignedEmployeeId;
    _assignedEmployeeName = l.assignedEmployeeName;
    _nextFollowupDate = l.nextFollowup;
    _expectedDecisionDate = l.expectedDecisionDate;

    if (l.handlerType == 'EMPLOYEE' &&
        l.assignedEmployeeId != null &&
        l.assignedEmployeeId!.isNotEmpty) {
      _assignmentMode = 'employee';
    } else {
      _assignmentMode = 'myself';
    }
  }

  @override
  void dispose() {
    _nameC.dispose();
    _companyNameC.dispose();
    _projectNameC.dispose();
    _phoneC.dispose();
    _emailC.dispose();
    _budgetC.dispose();
    _detailsC.dispose();
    _assignmentNoteC.dispose();
    _customLostReasonC.dispose();
    _todoController.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_nameC.text.trim().isEmpty) return;

    final rawBudget =
        _budgetC.text.trim().replaceAll(',', '').replaceAll('₹', '');
    final budgetVal = double.tryParse(rawBudget) ?? 0.0;

    final userProfile = ref.read(profileProvider);
    final currentUserName =
        userProfile.name.isNotEmpty ? userProfile.name : 'Admin';
    final currentUserEmpId = userProfile.employeeId.isNotEmpty
        ? userProfile.employeeId
        : userProfile.email;

    final isAssignToMyself = _assignmentMode == 'myself';

    String finalMessage = _detailsC.text.trim();
    if (_expectedDecisionDate != null && _expectedDateTodos.isNotEmpty) {
      final dateStr = DateFormat('dd MMM yyyy').format(_expectedDecisionDate!);
      final listStr = _expectedDateTodos.map((t) => '• $t').join('\n');
      finalMessage = finalMessage.isNotEmpty
          ? '$finalMessage\n\n--- Tasks for $dateStr ---\n$listStr'
          : '--- Tasks for $dateStr ---\n$listStr';
    }

    final navigator = Navigator.of(context);
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _isSaving = true);

    try {
      await widget.onSaved({
        'customer_name': _nameC.text.trim(),
        'company_name': _companyNameC.text.trim(),
        'phone': _phoneC.text.trim(),
        'email': _emailC.text.trim(),
        'subject': _projectNameC.text.trim().isNotEmpty
            ? _projectNameC.text.trim()
            : 'Project Inquiry',
        'message': finalMessage,
        'notes': finalMessage,
        'status': _status,
        'priority': _priority,
        'temperature': _temperature,
        'budget': budgetVal,
        'source': _source,
        'handler_type': isAssignToMyself ? 'ADMIN' : 'EMPLOYEE',
        'assigned_employee_id':
            isAssignToMyself ? currentUserEmpId : _assignedEmployeeId,
        'assigned_employee_name':
            isAssignToMyself ? currentUserName : _assignedEmployeeName,
        'assignment_note':
            isAssignToMyself ? null : _assignmentNoteC.text.trim(),
        'preferred_contact_method': _preferredContactMethod,
        'requirement_type': _requirementType,
        'expected_decision_date': _expectedDecisionDate?.toIso8601String(),
        'next_followup': _nextFollowupDate?.toIso8601String(),
        'lost_reason': _status == 'Lost' ? _lostReason : null,
      });
      navigator.pop();
      messenger.showSnackBar(
        const SnackBar(
          content: Text('Lead updated successfully!'),
          backgroundColor: AppColors.success,
          behavior: SnackBarBehavior.floating,
        ),
      );
    } catch (e) {
      messenger.showSnackBar(
        SnackBar(
            content: Text('Error: $e'),
            backgroundColor: AppColors.error,
            behavior: SnackBarBehavior.floating),
      );
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final employees = ref.watch(employeesProvider);
    final projects = ref.watch(dynamicProjectsProvider);
    final activeEmployees =
        employees.where((e) => e.status == 'Active').toList();

    return Dialog(
      backgroundColor: isDark ? AppColors.surfaceDark : Colors.white,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 790, maxHeight: 860),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Header
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
              decoration: BoxDecoration(
                border: Border(
                  bottom: BorderSide(
                    color: isDark ? Colors.white10 : Colors.black12,
                  ),
                ),
              ),
              child: Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: AppColors.primary.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: const Icon(LucideIcons.edit2,
                        size: 20, color: AppColors.primary),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Edit Lead: ${widget.lead.clientName}',
                          style: TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.bold,
                            color: isDark
                                ? AppColors.textPrimaryDark
                                : AppColors.textPrimaryLight,
                          ),
                        ),
                        Text(
                          'Update contact details, qualification, and stage assignments',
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
                    onPressed: () => Navigator.of(context).pop(),
                    icon: const Icon(LucideIcons.x, size: 18),
                    splashRadius: 20,
                  ),
                ],
              ),
            ),

            // Scrollable Form Content
            Flexible(
              child: SingleChildScrollView(
                padding:
                    const EdgeInsets.symmetric(horizontal: 24, vertical: 18),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Row 1: Client Name & Company Name
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: _inputField(
                            label: 'Client Name *',
                            hint: 'e.g. Rahul Sharma',
                            controller: _nameC,
                            icon: LucideIcons.user,
                            isDark: isDark,
                          ),
                        ),
                        const SizedBox(width: 16),
                        Expanded(
                          child: _inputField(
                            label: 'Company / Business Name',
                            hint: 'e.g. Apex Tech Solutions',
                            controller: _companyNameC,
                            icon: LucideIcons.building,
                            isDark: isDark,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 14),

                    // Row 2: Project / Service Interest & Budget
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: _inputField(
                            label: 'Project / Service Interest *',
                            hint: 'e.g. E-Commerce Mobile App',
                            controller: _projectNameC,
                            icon: LucideIcons.briefcase,
                            isDark: isDark,
                          ),
                        ),
                        const SizedBox(width: 16),
                        Expanded(
                          child: _inputField(
                            label: 'Estimated Budget (₹)',
                            hint: 'e.g. 150000',
                            controller: _budgetC,
                            icon: LucideIcons.indianRupee,
                            isDark: isDark,
                            keyboardType: TextInputType.number,
                            inputFormatters: [
                              FilteringTextInputFormatter.digitsOnly,
                              IndianCurrencyFormatter(),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 14),

                    // Row 3: Phone & Email
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: _inputField(
                            label: 'Primary Phone',
                            hint: 'e.g. 9876543210',
                            controller: _phoneC,
                            icon: LucideIcons.phone,
                            isDark: isDark,
                            keyboardType: TextInputType.phone,
                            inputFormatters: [
                              FilteringTextInputFormatter.digitsOnly,
                              LengthLimitingTextInputFormatter(10),
                            ],
                          ),
                        ),
                        const SizedBox(width: 16),
                        Expanded(
                          child: _inputField(
                            label: 'Email Address',
                            hint: 'e.g. rahul@example.com',
                            controller: _emailC,
                            icon: LucideIcons.mail,
                            isDark: isDark,
                            keyboardType: TextInputType.emailAddress,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 14),

                    // Row 4: Status & Source
                    Row(
                      children: [
                        Expanded(
                          child: AppCompactDropdown<String>(
                            label: 'Status',
                            value: _status,
                            items: _allStatuses,
                            isDark: isDark,
                            itemLabel: (s) => s,
                            onChanged: (val) {
                              setState(() {
                                _status = val;
                                if (_status != 'Lost') _lostReason = null;
                              });
                            },
                          ),
                        ),
                        const SizedBox(width: 16),
                        Expanded(
                          child: AppCompactDropdown<String?>(
                            label: 'Source',
                            value: _source,
                            items: _sources,
                            isDark: isDark,
                            itemLabel: (s) => s ?? 'Select Source',
                            onChanged: (val) => setState(() => _source = val),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 14),

                    // Row 5: Preferred Contact Method
                    AppCompactDropdown<String?>(
                      label: 'Preferred Contact Method',
                      value: _preferredContactMethod,
                      items: _preferredContactMethods,
                      isDark: isDark,
                      itemLabel: (m) => m ?? 'Select Method',
                      onChanged: (val) =>
                          setState(() => _preferredContactMethod = val),
                    ),
                    const SizedBox(height: 14),

                    // Conditional Lost Reason
                    if (_status == 'Lost') ...[
                      AppCompactDropdown<String?>(
                        label: 'Lost Reason *',
                        value: _lostReason,
                        items: _lostReasons,
                        isDark: isDark,
                        itemLabel: (r) => r ?? 'Select Reason',
                        onChanged: (val) => setState(() => _lostReason = val),
                      ),
                      if (_lostReason == 'Other') ...[
                        const SizedBox(height: 10),
                        _inputField(
                          label: 'Specify Lost Reason *',
                          hint: 'Explain why the lead was lost...',
                          controller: _customLostReasonC,
                          icon: LucideIcons.helpCircle,
                          isDark: isDark,
                        ),
                      ],
                      const SizedBox(height: 14),
                    ],

                    // Assignment Mode
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: isDark
                            ? Colors.white.withValues(alpha: 0.03)
                            : Colors.grey.withValues(alpha: 0.04),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(
                            color: isDark ? Colors.white10 : Colors.black12),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Lead Assignment',
                            style: TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.bold,
                              color: isDark
                                  ? AppColors.textSecondaryDark
                                  : AppColors.textSecondaryLight,
                            ),
                          ),
                          const SizedBox(height: 8),
                          RadioGroup<String>(
                            groupValue: _assignmentMode,
                            onChanged: (v) {
                              if (v != null) setState(() => _assignmentMode = v);
                            },
                            child: Row(
                              children: [
                                _assignmentRadio(
                                    'Handle Myself', 'myself', isDark),
                                const SizedBox(width: 20),
                                _assignmentRadio(
                                    'Assign to Employee', 'employee', isDark),
                              ],
                            ),
                          ),
                          if (_assignmentMode == 'employee') ...[
                            const SizedBox(height: 10),
                            AppCompactDropdown<EmployeeModel>(
                              label: 'Assign to Employee *',
                              value: activeEmployees
                                  .where((e) =>
                                      e.employeeId == _assignedEmployeeId)
                                  .firstOrNull,
                              items: activeEmployees,
                              isDark: isDark,
                              itemLabel: (emp) => emp.name,
                              subtitleBuilder: (emp) {
                                final count = projects
                                    .where((p) =>
                                        p.managerId == emp.id ||
                                        p.teamMembers.contains(emp.name) ||
                                        p.members
                                            .any((m) => m.employeeId == emp.id))
                                    .length;
                                return '${emp.department} • $count active project${count == 1 ? '' : 's'}';
                              },
                              onChanged: (emp) {
                                setState(() {
                                  _assignedEmployeeId = emp.employeeId;
                                  _assignedEmployeeName = emp.name;
                                });
                              },
                            ),
                            const SizedBox(height: 10),
                            _inputField(
                              label: 'Assignment Note',
                              hint: 'Instructions for the employee...',
                              controller: _assignmentNoteC,
                              icon: LucideIcons.fileText,
                              isDark: isDark,
                              maxLines: 1,
                            ),
                          ],
                        ],
                      ),
                    ),
                    const SizedBox(height: 14),

                    // Unified Notes
                    _inputField(
                      label: 'Inquiry & Requirement Notes',
                      hint:
                          'Project scope, client demands, tech preferences...',
                      controller: _detailsC,
                      icon: LucideIcons.alignLeft,
                      isDark: isDark,
                      maxLines: 3,
                    ),
                    const SizedBox(height: 14),

                    // Expandable More Details
                    InkWell(
                      onTap: () =>
                          setState(() => _showMoreDetails = !_showMoreDetails),
                      borderRadius: BorderRadius.circular(8),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 6),
                        child: Row(
                          children: [
                            Icon(
                              _showMoreDetails
                                  ? LucideIcons.chevronUp
                                  : LucideIcons.chevronDown,
                              size: 16,
                              color: AppColors.primary,
                            ),
                            const SizedBox(width: 6),
                            Text(
                              _showMoreDetails
                                  ? 'Hide Additional Details'
                                  : 'More Details (Requirement Type, Decision Date)',
                              style: const TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.bold,
                                color: AppColors.primary,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    if (_showMoreDetails) ...[
                      const SizedBox(height: 10),
                      Row(
                        children: [
                          Expanded(
                            child: AppCompactDropdown<String?>(
                              label: 'Requirement Type',
                              value: _requirementType,
                              items: _requirementTypes,
                              isDark: isDark,
                              itemLabel: (r) => r ?? 'Select Type',
                              onChanged: (val) =>
                                  setState(() => _requirementType = val),
                            ),
                          ),
                          const SizedBox(width: 16),
                          Expanded(
                            child: AppCompactDropdown<String?>(
                              label: 'Preferred Contact Method',
                              value: _preferredContactMethod,
                              items: _preferredContactMethods,
                              isDark: isDark,
                              itemLabel: (m) => m ?? 'Select Method',
                              onChanged: (val) =>
                                  setState(() => _preferredContactMethod = val),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ],
                ),
              ),
            ),

            // Footer
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 14),
              decoration: BoxDecoration(
                border: Border(
                  top: BorderSide(
                    color: isDark ? Colors.white10 : Colors.black12,
                  ),
                ),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  TextButton(
                    onPressed: () => Navigator.of(context).pop(),
                    child: const Text('Cancel'),
                  ),
                  const SizedBox(width: 12),
                  FilledButton.icon(
                    onPressed: _isSaving ? null : _save,
                    icon: _isSaving
                        ? SizedBox(
                            width: 14,
                            height: 14,
                            child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: isDark
                                    ? AppColors.primaryLight
                                    : AppColors.primary))
                        : Icon(LucideIcons.check,
                            size: 16,
                            color: isDark
                                ? AppColors.primaryLight
                                : AppColors.primary),
                    label: Text(
                      'Save Changes',
                      style: TextStyle(
                        fontWeight: FontWeight.w600,
                        color: isDark
                            ? AppColors.primaryLight
                            : AppColors.primary,
                      ),
                    ),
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
                      padding: const EdgeInsets.symmetric(
                          horizontal: 20, vertical: 12),
                      shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(999)),
                      elevation: 0,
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

  Widget _inputField({
    required String label,
    required String hint,
    required TextEditingController controller,
    required IconData icon,
    required bool isDark,
    TextInputType keyboardType = TextInputType.text,
    int maxLines = 1,
    List<TextInputFormatter>? inputFormatters,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.bold,
            color: isDark
                ? AppColors.textSecondaryDark
                : AppColors.textSecondaryLight,
          ),
        ),
        const SizedBox(height: 5),
        TextField(
          controller: controller,
          keyboardType: keyboardType,
          inputFormatters: inputFormatters,
          maxLines: maxLines,
          textAlignVertical: TextAlignVertical.center,
          style: const TextStyle(fontSize: 13.5),
          decoration: InputDecoration(
            hintText: hint,
            hintStyle: TextStyle(
                fontSize: 12.5,
                color: isDark ? Colors.white30 : Colors.grey.shade400),
            prefixIcon: Icon(icon, size: 16, color: AppColors.primary),
            prefixIconConstraints:
                const BoxConstraints(minWidth: 40, minHeight: 40),
            filled: true,
            fillColor: isDark
                ? Colors.white.withValues(alpha: 0.04)
                : Colors.grey.shade50,
            contentPadding:
                const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(10),
              borderSide: BorderSide(
                  color: isDark ? Colors.white10 : Colors.grey.shade300),
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(10),
              borderSide: BorderSide(
                  color: isDark ? Colors.white10 : Colors.grey.shade300),
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(10),
              borderSide:
                  const BorderSide(color: AppColors.primary, width: 1.5),
            ),
          ),
        ),
      ],
    );
  }

  Widget _assignmentRadio(String label, String value, bool isDark) {
    final isSelected = _assignmentMode == value;
    return InkWell(
      onTap: () => setState(() => _assignmentMode = value),
      borderRadius: BorderRadius.circular(8),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Radio<String>(
            value: value,
            activeColor: AppColors.primary,
            materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
            visualDensity: VisualDensity.compact,
          ),
          Text(
            label,
            style: TextStyle(
              fontSize: 13,
              fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
              color: isSelected
                  ? (isDark ? Colors.white : const Color(0xFF0F172A))
                  : (isDark ? Colors.white70 : Colors.grey.shade700),
            ),
          ),
        ],
      ),
    );
  }
}

// =============================================================
// Action Button
// =============================================================
class _ActionButton extends StatefulWidget {
  final dynamic icon;
  final String label;
  final Color color;
  final VoidCallback? onTap;
  final bool isPrimary;
  final bool isLoading;
  final bool isCircularPill;

  const _ActionButton({
    required this.icon,
    required this.label,
    required this.color,
    this.onTap,
    this.isPrimary = false,
    this.isLoading = false,
    this.isCircularPill = false,
  });

  @override
  State<_ActionButton> createState() => _ActionButtonState();
}

class _ActionButtonState extends State<_ActionButton> {
  bool _isHovered = false;

  @override
  Widget build(BuildContext context) {
    final isDisabled = widget.onTap == null && !widget.isLoading;
    final borderRadius = BorderRadius.circular(20);

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: widget.isLoading ? null : widget.onTap,
        onHover: (v) {
          if (!isDisabled) setState(() => _isHovered = v);
        },
        borderRadius: borderRadius,
        splashColor: Colors.transparent,
        highlightColor: Colors.transparent,
        hoverColor: Colors.transparent,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 160),
          padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 5.5),
          decoration: BoxDecoration(
            color: _isHovered && !isDisabled
                ? widget.color.withValues(alpha: 0.12)
                : widget.color.withValues(alpha: 0.03),
            borderRadius: borderRadius,
            border: Border.all(
              color: _isHovered && !isDisabled
                  ? widget.color.withValues(alpha: 0.6)
                  : widget.color.withValues(alpha: 0.3),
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
                        strokeWidth: 2, color: widget.color))
              else if (widget.icon is IconData)
                Icon(widget.icon as IconData,
                    size: 13.5, color: isDisabled ? Colors.grey : widget.color)
              else
                FaIcon(widget.icon,
                    size: 13.5, color: isDisabled ? Colors.grey : widget.color),
              const SizedBox(width: 6),
              Text(
                widget.label,
                style: TextStyle(
                  fontWeight: FontWeight.w600,
                  fontSize: 12,
                  color: isDisabled ? Colors.grey : widget.color,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _MoreActionButton extends StatefulWidget {
  final List<PopupMenuEntry<String>> Function(BuildContext) itemBuilder;
  final void Function(String) onSelected;
  final bool isDark;

  const _MoreActionButton({
    required this.itemBuilder,
    required this.onSelected,
    required this.isDark,
  });

  @override
  State<_MoreActionButton> createState() => _MoreActionButtonState();
}

class _MoreActionButtonState extends State<_MoreActionButton> {
  bool _isHovered = false;

  @override
  Widget build(BuildContext context) {
    final color = widget.isDark ? Colors.white70 : const Color(0xFF64748B);
    final borderRadius = BorderRadius.circular(20);

    return PopupMenuButton<String>(
      onSelected: widget.onSelected,
      itemBuilder: widget.itemBuilder,
      position: PopupMenuPosition.under,
      offset: const Offset(0, 6),
      elevation: 6,
      color: widget.isDark ? const Color(0xFF1E293B) : Colors.white,
      shape: apexPopupMenuShape(widget.isDark),
      tooltip: 'More actions',
      child: MouseRegion(
        onEnter: (_) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted) setState(() => _isHovered = true);
          });
        },
        onExit: (_) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted) setState(() => _isHovered = false);
          });
        },
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 160),
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5.5),
          decoration: BoxDecoration(
            color:
                _isHovered ? color.withValues(alpha: 0.12) : Colors.transparent,
            borderRadius: borderRadius,
            border: Border.all(
              color: _isHovered
                  ? color.withValues(alpha: 0.5)
                  : color.withValues(alpha: 0.25),
              width: 1.1,
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(LucideIcons.ellipsis, size: 14, color: color),
              const SizedBox(width: 5),
              Text(
                'More',
                style: TextStyle(
                  fontWeight: FontWeight.w600,
                  fontSize: 12,
                  color: color,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _WhatsAppMessageDialog extends StatefulWidget {
  final InquiryModel lead;
  final String initialMessage;
  final Function(List<String> selectedPhones, String message) onSend;

  const _WhatsAppMessageDialog({
    required this.lead,
    required this.initialMessage,
    required this.onSend,
  });

  @override
  State<_WhatsAppMessageDialog> createState() => _WhatsAppMessageDialogState();
}

class _WhatsAppMessageDialogState extends State<_WhatsAppMessageDialog> {
  late TextEditingController _msgCtrl;
  late Set<String> _selectedPhones;

  @override
  void initState() {
    super.initState();
    _msgCtrl = TextEditingController(text: widget.initialMessage);
    final contacts = widget.lead.contacts;
    if (contacts.isNotEmpty) {
      _selectedPhones = {
        contacts
            .firstWhere((c) => c.isPrimary, orElse: () => contacts.first)
            .phoneNumber,
      };
    } else if (widget.lead.clientPhone.isNotEmpty) {
      _selectedPhones = {widget.lead.clientPhone};
    } else {
      _selectedPhones = {};
    }
  }

  @override
  void dispose() {
    _msgCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final contacts = widget.lead.contacts;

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
              color: Colors.black.withValues(alpha: isDark ? 0.4 : 0.15),
              blurRadius: 24,
              offset: const Offset(0, 10),
            ),
          ],
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Header
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: const Color(0xFF25D366).withValues(alpha: 0.15),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: const FaIcon(FontAwesomeIcons.whatsapp,
                      color: Color(0xFF25D366), size: 20),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Send WhatsApp Message',
                        style: TextStyle(
                            fontSize: 16, fontWeight: FontWeight.bold),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        'Client: ${widget.lead.clientName}',
                        style: TextStyle(
                          fontSize: 12.5,
                          color: isDark ? Colors.white60 : Colors.grey.shade600,
                        ),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  onPressed: () => Navigator.of(context).pop(),
                  icon: const Icon(LucideIcons.x, size: 18),
                  tooltip: 'Close',
                ),
              ],
            ),
            const SizedBox(height: 18),

            // Contacts selection (if multiple contacts exist)
            if (contacts.length > 1) ...[
              Text(
                'SELECT RECIPIENT NUMBER(S)',
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.bold,
                  letterSpacing: 0.5,
                  color: isDark ? Colors.white54 : Colors.grey.shade600,
                ),
              ),
              const SizedBox(height: 8),
              Material(
                color: isDark
                    ? Colors.white.withValues(alpha: 0.03)
                    : const Color(0xFFF8FAFC),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10),
                  side: BorderSide(
                      color: isDark ? Colors.white10 : const Color(0xFFE2E8F0)),
                ),
                clipBehavior: Clip.antiAlias,
                child: Container(
                  constraints: const BoxConstraints(maxHeight: 140),
                  child: ListView(
                    shrinkWrap: true,
                    children: contacts.map((c) {
                      final isSel = _selectedPhones.contains(c.phoneNumber);
                      return CheckboxListTile(
                        value: isSel,
                        activeColor: const Color(0xFF25D366),
                        dense: true,
                        contentPadding:
                            const EdgeInsets.symmetric(horizontal: 10),
                        title: Text(
                          '${c.phoneNumber}${c.isPrimary ? " (Primary)" : ""}',
                          style: TextStyle(
                            fontWeight: c.isPrimary
                                ? FontWeight.bold
                                : FontWeight.normal,
                            fontSize: 13,
                          ),
                        ),
                        subtitle: c.contactName != null
                            ? Text(c.contactName!,
                                style: const TextStyle(fontSize: 11.5))
                            : null,
                        onChanged: (val) {
                          setState(() {
                            if (val == true) {
                              _selectedPhones.add(c.phoneNumber);
                            } else {
                              _selectedPhones.remove(c.phoneNumber);
                            }
                          });
                        },
                      );
                    }).toList(),
                  ),
                ),
              ),
              const SizedBox(height: 16),
            ] else if (_selectedPhones.isNotEmpty) ...[
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                decoration: BoxDecoration(
                  color: const Color(0xFF25D366).withValues(alpha: 0.08),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(
                      color: const Color(0xFF25D366).withValues(alpha: 0.25)),
                ),
                child: Row(
                  children: [
                    const Icon(LucideIcons.phone,
                        size: 14, color: Color(0xFF25D366)),
                    const SizedBox(width: 8),
                    Text(
                      'Recipient: ${_selectedPhones.first}',
                      style: const TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                        color: Color(0xFF25D366),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
            ],

            // Message Editor
            Text(
              'MESSAGE TEXT',
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.bold,
                letterSpacing: 0.5,
                color: isDark ? Colors.white54 : Colors.grey.shade600,
              ),
            ),
            const SizedBox(height: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              decoration: BoxDecoration(
                color: isDark
                    ? Colors.white.withValues(alpha: 0.04)
                    : const Color(0xFFF8FAFC),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                    color: isDark ? Colors.white12 : const Color(0xFFE2E8F0)),
              ),
              child: TextField(
                controller: _msgCtrl,
                minLines: 3,
                maxLines: 6,
                keyboardType: TextInputType.multiline,
                style: const TextStyle(fontSize: 13.5, height: 1.45),
                decoration: InputDecoration(
                  hintText: 'Type your message...',
                  hintStyle: TextStyle(
                    fontSize: 13,
                    color: isDark ? Colors.white30 : Colors.grey.shade400,
                  ),
                  filled: false,
                  fillColor: Colors.transparent,
                  border: InputBorder.none,
                  enabledBorder: InputBorder.none,
                  focusedBorder: InputBorder.none,
                  isDense: true,
                  contentPadding: EdgeInsets.zero,
                ),
              ),
            ),
            const SizedBox(height: 20),

            // Action Buttons
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                TextButton(
                  onPressed: () => Navigator.of(context).pop(),
                  child: const Text('Cancel'),
                ),
                const SizedBox(width: 10),
                ElevatedButton.icon(
                  onPressed: _selectedPhones.isEmpty ||
                          _msgCtrl.text.trim().isEmpty
                      ? null
                      : () {
                          Navigator.of(context).pop();
                          widget.onSend(
                              _selectedPhones.toList(), _msgCtrl.text.trim());
                        },
                  icon: const FaIcon(FontAwesomeIcons.whatsapp, size: 15),
                  label: const Text('Send WhatsApp Message'),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF25D366),
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(
                        horizontal: 16, vertical: 11),
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10)),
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
