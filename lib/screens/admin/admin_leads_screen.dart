import 'dart:math' as math;
import 'package:flutter/material.dart';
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
import '../../services/inquiry_service.dart';
import '../../models/inquiry_model.dart';
import '../../utils/pdf_generator.dart';
import '../../utils/workspace_utils.dart';
import '../../widgets/dialogs/delete_confirmation_dialog.dart';
import '../../providers/profile_provider.dart';
import '../../widgets/common/app_compact_dropdown.dart';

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
const _allPriorities = ['High', 'Medium', 'Low'];
const _statusColors = {
  'Total': Color(0xFF6366F1),
  'New': Color(0xFF3B82F6),
  'Contacted': Color(0xFF0EA5E9),
  'Follow Up': Color(0xFFF59E0B),
  'Confirmed': Color(0xFF10B981),
  'Lost': Color(0xFFEF4444),
};

Color _statusColor(String s) => _statusColors[s] ?? AppColors.info;

// ─── Sources ──────────────────────────────────────────────────
const _sources = ['Website', 'Referral', 'Cold Call', 'Social Media', 'Exhibition', 'Other'];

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
    if (targetId != null && targetId.isNotEmpty && targetId != _processedTargetId) {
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
    
    final confirmed = await showDeleteConfirmationDialog(
      context,
      title: 'Delete Selected Leads',
      message: 'You are about to delete ${_selectedLeadIds.length} leads. This action cannot be undone.',
    );

    if (confirmed == true && mounted) {
      ref.read(leadsProvider.notifier).deleteMultipleLocal(_selectedLeadIds);
      final count = _selectedLeadIds.length;
      setState(() {
        _selectedLeadIds.clear();
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('$count leads deleted successfully.'),
          backgroundColor: AppColors.success,
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  List<InquiryModel> _filtered(List<InquiryModel> all) {
    var list = List<InquiryModel>.from(all);

    // Filter by status
    if (_filterStatus != 'All') {
      list = list.where((l) => l.status == _filterStatus).toList();
    }

    // Filter by search query
    final q = _searchQuery.toLowerCase().trim();
    if (q.isNotEmpty) {
      list = list.where((l) {
        final nameMatch = l.clientName.toLowerCase().contains(q);
        final phoneMatch = l.clientPhone.contains(q) || l.contacts.any((c) => c.phoneNumber.contains(q));
        final emailMatch = l.clientEmail.toLowerCase().contains(q);
        final projectMatch = l.projectName.toLowerCase().contains(q) || l.details.toLowerCase().contains(q);
        final assignedMatch = l.assignedEmployeeName?.toLowerCase().contains(q) ?? false;
        return nameMatch || phoneMatch || emailMatch || projectMatch || assignedMatch;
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
        list.sort((a, b) => a.clientName.toLowerCase().compareTo(b.clientName.toLowerCase()));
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
    final byStatus = <String, int>{for (final s in _allStatuses) s: allLeads.where((l) => l.status == s).length};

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
        padding: const EdgeInsets.symmetric(horizontal: 32.0, vertical: 24.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // ─── Header / Selection Toolbar ───
            AnimatedSwitcher(
              duration: const Duration(milliseconds: 250),
              child: _selectedLeadIds.isNotEmpty
                  ? Container(
                      key: const ValueKey('selection_toolbar'),
                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                      decoration: BoxDecoration(
                        color: AppColors.primary.withValues(alpha: 0.05),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: AppColors.primary.withValues(alpha: 0.3)),
                      ),
                      child: Row(
                        children: [
                          Checkbox(
                            value: _selectedLeadIds.length == filtered.length ? true : null,
                            tristate: true,
                            onChanged: (val) => _selectAll(val, filtered),
                            activeColor: AppColors.primary,
                            mouseCursor: SystemMouseCursors.click,
                          ),
                          const SizedBox(width: 8),
                          Text(
                            '${_selectedLeadIds.length} selected',
                            style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16, color: AppColors.primary),
                          ),
                          const Spacer(),
                          TextButton.icon(
                            onPressed: () => _confirmDeleteSelected(context),
                            icon: const Icon(LucideIcons.trash2, size: 18, color: AppColors.error),
                            label: const Text('Delete', style: TextStyle(color: AppColors.error)),
                            style: TextButton.styleFrom(
                              backgroundColor: AppColors.error.withValues(alpha: 0.1),
                              foregroundColor: AppColors.error,
                              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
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
                                style: Theme.of(context).textTheme.headlineMedium?.copyWith(
                                      fontWeight: FontWeight.bold,
                                    ),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                'Manage inquiries, follow-ups, payments, and task assignments.',
                                style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                                      color: isDark
                                          ? AppColors.textSecondaryDark
                                          : AppColors.textSecondaryLight,
                                    ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 16),
                        _PrimaryNewLeadButton(
                          onPressed: () => _showAddLeadDialog(context),
                        ),
                      ],
                    ),
            ),
            const SizedBox(height: 24),

            // ─── Counters ───
            _buildCounterRow(context, isDark, total, byStatus),
            const SizedBox(height: 24),

            // ─── Search + Sort Toolbar ───
            _buildSearchAndSort(context, isDark, filtered.length, total),
            const SizedBox(height: 24),

            // ─── Lead list ───
            if (leadsState.isLoading && allLeads.isEmpty)
              const Center(child: Padding(padding: EdgeInsets.symmetric(vertical: 60), child: CircularProgressIndicator()))
            else if (leadsState.error != null && allLeads.isEmpty)
              Center(
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 60),
                  child: Column(
                    children: [
                      Icon(LucideIcons.alertCircle, size: 48, color: AppColors.error.withValues(alpha: 0.7)),
                      const SizedBox(height: 12),
                      Text('Could not load leads', style: TextStyle(color: AppColors.error, fontWeight: FontWeight.bold)),
                      const SizedBox(height: 8),
                      TextButton(onPressed: () => ref.read(leadsProvider.notifier).refresh(), child: const Text('Retry')),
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
                      Icon(LucideIcons.inbox, size: 56, color: Colors.grey.shade400),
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
                          color: isDark ? Colors.white70 : Colors.grey.shade700,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        _filterStatus != 'All'
                            ? 'There are currently no leads in $_filterStatus status.'
                            : 'Add a new lead to get started.',
                        style: TextStyle(
                          fontSize: 13.5,
                          color: isDark ? AppColors.textSecondaryDark : AppColors.textSecondaryLight,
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
                onReorder: (oldIndex, newIndex) {
                  if (_isDraggingAnyLead) {
                    setState(() {
                      _isDraggingAnyLead = false;
                      _sortOption = 'Custom';
                    });
                  } else {
                    setState(() => _sortOption = 'Custom');
                  }
                  final oldLead = filtered[oldIndex];
                  final targetIndex = newIndex > oldIndex ? newIndex - 1 : newIndex;
                  final newLead = filtered[targetIndex];
                  final trueOldIndex = allLeads.indexOf(oldLead);
                  final trueNewIndex = allLeads.indexOf(newLead);
                  if (trueOldIndex != -1 && trueNewIndex != -1) {
                    ref.read(leadsProvider.notifier).reorderLocal(trueOldIndex, trueNewIndex);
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
                      final animValue = Curves.easeInOut.transform(animation.value);
                      final scale = 1.0 + (0.02 * animValue);
                      return Transform.scale(
                        scale: scale,
                        child: MouseRegion(
                          cursor: SystemMouseCursors.click,
                          child: Material(
                            elevation: 8 * animValue,
                            color: Colors.transparent,
                            shadowColor: Colors.black.withValues(alpha: 0.5),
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
                      key: _leadKeys.putIfAbsent(lead.id, () => GlobalKey()),
                      lead: lead,
                      index: index,
                      initialExpanded: _autoExpandedIds.contains(lead.id),
                      isSelected: _selectedLeadIds.contains(lead.id),
                      onSelect: () => _toggleSelection(lead.id),
                      onDelete: (id) async {
                        setState(() => _deletingIds.add(id));
                        await Future.delayed(const Duration(milliseconds: 320));
                        ref.read(leadsProvider.notifier).deleteLead(id);
                        setState(() => _deletingIds.remove(id));
                      },
                      onDragStart: () {
                        if (mounted) setState(() => _isDraggingAnyLead = true);
                      },
                      onDragEnd: () {
                        if (mounted) setState(() => _isDraggingAnyLead = false);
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

  Widget _buildCounterRow(BuildContext context, bool isDark, int total, Map<String, int> byStatus) {
    final chips = [
      ('Total', total, const Color(0xFF6366F1), 'All'),
      ('New', byStatus['New'] ?? 0, const Color(0xFF3B82F6), 'New'),
      ('Contacted', byStatus['Contacted'] ?? 0, const Color(0xFF0EA5E9), 'Contacted'),
      ('Follow Up', byStatus['Follow Up'] ?? 0, const Color(0xFFF59E0B), 'Follow Up'),
      ('Confirmed', byStatus['Confirmed'] ?? 0, const Color(0xFF10B981), 'Confirmed'),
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
                  padding: EdgeInsets.only(right: entry.key == chips.length - 1 ? 0 : 12.0),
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
            spacing: 12,
            runSpacing: 12,
            children: chips.map((chip) {
              final (label, count, color, filterVal) = chip;
              final isSelected = _filterStatus == filterVal;
              final itemWidth = (constraints.maxWidth - 12) / 2;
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

  Widget _buildSearchAndSort(BuildContext context, bool isDark, int filteredCount, int totalCount) {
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
                    fillColor: isDark ? Colors.white.withValues(alpha: 0.04) : Colors.white,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(999),
                      borderSide: BorderSide(
                        color: isDark ? Colors.white.withValues(alpha: 0.1) : Colors.grey.shade200,
                      ),
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(999),
                      borderSide: BorderSide(
                        color: isDark ? Colors.white.withValues(alpha: 0.1) : Colors.grey.shade200,
                      ),
                    ),
                    focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(999),
                      borderSide: const BorderSide(color: AppColors.primary, width: 1.5),
                    ),
                    contentPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 0),
                  ),
                ),
              ),
            ),
            const SizedBox(width: 12),
            Container(
              height: 44,
              width: 185,
              decoration: BoxDecoration(
                color: isDark ? Colors.white.withValues(alpha: 0.04) : Colors.white,
                borderRadius: BorderRadius.circular(999),
                border: Border.all(
                  color: isDark ? Colors.white.withValues(alpha: 0.1) : Colors.grey.shade200,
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
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                  elevation: 8,
                  position: PopupMenuPosition.under,
                  offset: const Offset(0, 8),
                  onSelected: (v) => setState(() => _sortOption = v),
                  itemBuilder: (context) {
                    return ['Newest', 'Oldest', 'Recently Updated', 'Client Name A–Z'].map((opt) {
                      final isSel = _sortOption == opt;
                      return PopupMenuItem<String>(
                        value: opt,
                        height: 40,
                        mouseCursor: SystemMouseCursors.click,
                        child: Row(
                          children: [
                            Icon(
                              LucideIcons.check,
                              size: 16,
                              color: isSel ? AppColors.primary : Colors.transparent,
                            ),
                            const SizedBox(width: 10),
                            Text(
                              opt,
                              style: TextStyle(
                                fontSize: 13,
                                fontWeight: isSel ? FontWeight.w600 : FontWeight.normal,
                                color: isSel ? AppColors.primary : (isDark ? Colors.white : Colors.black87),
                              ),
                            ),
                          ],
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
            color: isDark ? AppColors.textSecondaryDark : AppColors.textSecondaryLight,
          ),
        ),
      ],
    );
  }

  void _showAddLeadDialog(BuildContext context) {
    showWorkspaceDialog(
      context: context,
      builder: (ctx) => _AddLeadDialog(
        onCreated: (lead, extraPhones) async {
          await ref.read(leadsProvider.notifier).addLead(lead, extraPhones: extraPhones);
        },
      ),
    );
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
    const primaryColor = AppColors.primary;

    return MouseRegion(
      onEnter: (_) => setState(() => _isHovered = true),
      onExit: (_) => setState(() => _isHovered = false),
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
            ..translate(0.0, _isHovered && !_isPressed ? -2.0 : 0.0)
            ..scale(_isPressed ? 0.97 : (_isHovered ? 1.02 : 1.0)),
          height: 38,
          padding: const EdgeInsets.symmetric(horizontal: 16),
          decoration: BoxDecoration(
            color: primaryColor.withValues(alpha: _isHovered ? 0.18 : 0.10),
            borderRadius: BorderRadius.circular(999),
            border: Border.all(
              color: primaryColor.withValues(alpha: _isHovered ? 0.5 : 0.3),
              width: 1.2,
            ),
            boxShadow: [
              BoxShadow(
                color: primaryColor.withValues(alpha: _isHovered ? 0.22 : 0.10),
                blurRadius: _isHovered ? 10 : 5,
                offset: Offset(0, _isHovered ? 4 : 2),
              ),
            ],
          ),
          child: const Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(LucideIcons.plus, size: 16, color: primaryColor),
              SizedBox(width: 6),
              Text(
                'New Lead',
                style: TextStyle(
                  color: primaryColor,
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

    return MouseRegion(
      onEnter: (_) => setState(() => _isHovered = true),
      onExit: (_) => setState(() => _isHovered = false),
      cursor: SystemMouseCursors.click,
      child: GestureDetector(
        onTap: widget.onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          curve: Curves.easeOut,
          transform: Matrix4.translationValues(0, _isHovered ? -2 : 0, 0),
          height: 46,
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          decoration: BoxDecoration(
            color: isActive
                ? color.withValues(alpha: isDark ? 0.20 : 0.10)
                : (isDark ? Colors.white.withValues(alpha: 0.03) : Colors.white),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: isActive
                  ? color
                  : (isDark ? Colors.white.withValues(alpha: 0.08) : Colors.grey.shade200),
              width: isActive ? 1.5 : 1.0,
            ),
            boxShadow: [
              if (isActive)
                BoxShadow(
                  color: color.withValues(alpha: _isHovered ? 0.22 : 0.12),
                  blurRadius: _isHovered ? 10 : 6,
                  offset: Offset(0, _isHovered ? 4 : 2),
                )
              else if (!isDark)
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.02),
                  blurRadius: 4,
                  offset: const Offset(0, 2),
                ),
            ],
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Text(
                widget.label,
                style: TextStyle(
                  fontSize: 13.5,
                  color: isActive
                      ? (isDark ? Colors.white : color)
                      : (isDark ? AppColors.textSecondaryDark : AppColors.textSecondaryLight),
                  fontWeight: isActive ? FontWeight.w700 : FontWeight.w600,
                ),
              ),
              AnimatedSwitcher(
                duration: const Duration(milliseconds: 220),
                transitionBuilder: (child, animation) {
                  return ScaleTransition(scale: animation, child: child);
                },
                child: Text(
                  '${widget.count}',
                  key: ValueKey('${widget.label}_${widget.count}'),
                  style: TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 15,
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
      cursor: (_isHovered || _isDragging) ? SystemMouseCursors.click : SystemMouseCursors.basic,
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
              color: (_isHovered || _isDragging) ? AppColors.primary : Colors.grey.shade400,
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
  bool _isConfirming = false;
  bool _isDeleting = false;
  bool _isGeneratingPdf = false;

  late AnimationController _entranceController;
  late Animation<double> _entranceFade;
  late Animation<Offset> _entranceSlide;

  // Detail state (loaded on expand)
  bool _detailsLoaded = false;

  @override
  void initState() {
    super.initState();
    if (widget.initialExpanded) {
      _isExpanded = true;
      _loadDetails();
    }
    _entranceController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 400),
    );
    _entranceFade = CurvedAnimation(parent: _entranceController, curve: Curves.easeOut);
    _entranceSlide = Tween<Offset>(begin: const Offset(0, 0.15), end: Offset.zero)
        .animate(CurvedAnimation(parent: _entranceController, curve: Curves.easeOutCubic));

    Future.delayed(Duration(milliseconds: 50 * math.min(widget.index, 8)), () {
      if (mounted) _entranceController.forward();
    });
  }

  @override
  void dispose() {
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
    final lead = leads.firstWhere((l) => l.id == widget.lead.id, orElse: () => widget.lead);
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return FadeTransition(
      opacity: _entranceFade,
      child: SlideTransition(
        position: _entranceSlide,
        child: MouseRegion(
          onEnter: (_) => setState(() => _isHovered = true),
          onExit: (_) => setState(() => _isHovered = false),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 200),
            margin: const EdgeInsets.only(bottom: 10),
            transform: Matrix4.translationValues(0, _isHovered && !_isExpanded ? -3 : 0, 0),
            decoration: BoxDecoration(
              color: widget.isSelected
                  ? AppColors.primary.withValues(alpha: 0.05)
                  : Theme.of(context).cardColor,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(
                color: widget.isSelected
                    ? AppColors.primary.withValues(alpha: 0.6)
                    : _isExpanded
                        ? AppColors.primary.withValues(alpha: 0.4)
                        : _isHovered
                            ? AppColors.primary.withValues(alpha: 0.15)
                            : Colors.transparent,
                width: 1.5,
              ),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(
                    alpha: _isExpanded ? 0.12 : _isHovered ? 0.08 : 0.04,
                  ),
                  blurRadius: _isExpanded ? 20 : _isHovered ? 12 : 8,
                  offset: const Offset(0, 4),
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
                    onTap: _toggleExpanded,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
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
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(4)),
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
                                        style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 16),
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
                                            color: isDark ? AppColors.textSecondaryDark : AppColors.textSecondaryLight,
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
                                      : (lead.details.isNotEmpty ? lead.details : 'New Lead'),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 13,
                                    color: isDark ? AppColors.textSecondaryDark : AppColors.textSecondaryLight,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 8),
                          if (lead.isFollowUpOverdue)
                            Container(
                              margin: const EdgeInsets.only(right: 6),
                              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
                              decoration: BoxDecoration(
                                color: AppColors.error.withValues(alpha: 0.12),
                                borderRadius: BorderRadius.circular(6),
                              ),
                              child: const Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(LucideIcons.clockAlert, size: 11, color: AppColors.error),
                                  SizedBox(width: 3),
                                  Text(
                                    'Overdue',
                                    style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.bold, color: AppColors.error),
                                  ),
                                ],
                              ),
                            ),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                            decoration: BoxDecoration(
                              color: lead.isHot
                                  ? Colors.red.withValues(alpha: 0.12)
                                  : (lead.isCold ? Colors.blue.withValues(alpha: 0.12) : Colors.amber.withValues(alpha: 0.12)),
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(lead.temperatureEmoji, style: const TextStyle(fontSize: 11)),
                                const SizedBox(width: 3),
                                Text(
                                  lead.temperature,
                                  style: TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.bold,
                                    color: lead.isHot
                                        ? Colors.red
                                        : (lead.isCold ? Colors.blue : Colors.amber.shade800),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 8),
                          _PriorityBadge(priority: lead.priority),
                          const SizedBox(width: 8),
                          _StatusBadge(status: lead.status),
                          const SizedBox(width: 12),
                          AnimatedRotation(
                            turns: _isExpanded ? 0.5 : 0,
                            duration: const Duration(milliseconds: 300),
                            child: Icon(
                              LucideIcons.chevronDown,
                              color: isDark ? AppColors.textSecondaryDark : AppColors.textSecondaryLight,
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
      scale: _isHovered ? 1.05 : 1.0,
      duration: const Duration(milliseconds: 180),
      child: Container(
        width: 44,
        height: 44,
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
              color: colors.first.withValues(alpha: 0.35),
              blurRadius: 10,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: Text(
          lead.initials,
          style: const TextStyle(
            color: Colors.white,
            fontWeight: FontWeight.w700,
            fontSize: 15,
            letterSpacing: 1.0,
          ),
        ),
      ),
    );
  }

  Widget _buildExpandedBody(BuildContext context, InquiryModel lead, bool isDark) {
    final currencyFormatter = NumberFormat.currency(locale: 'en_IN', symbol: '₹', decimalDigits: 0);

    return Container(
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Divider(),
          const SizedBox(height: 10),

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
              if (lead.preferredContactMethod != null && lead.preferredContactMethod!.isNotEmpty)
                _infoRow(LucideIcons.messageSquare, 'Prefers: ${lead.preferredContactMethod}', context, isDark),
              if (lead.source != null && lead.source!.isNotEmpty)
                _infoRow(LucideIcons.globe, 'Source: ${lead.source}', context, isDark),
              if (lead.requirementType != null && lead.requirementType!.isNotEmpty)
                _infoRow(LucideIcons.layers, 'Type: ${lead.requirementType}', context, isDark),
              if (lead.budget > 0)
                _infoRow(LucideIcons.indianRupee, 'Budget: ${currencyFormatter.format(lead.budget)}', context, isDark, isHighlight: true),
              if (lead.nextFollowup != null)
                _infoRow(LucideIcons.calendarClock, 'Next Follow-up: ${DateFormat('dd MMM yyyy, h:mm a').format(lead.nextFollowup!)}', context, isDark),
              if (lead.expectedDecisionDate != null)
                _infoRow(LucideIcons.calendarCheck, 'Decision: ${DateFormat('dd MMM yyyy').format(lead.expectedDecisionDate!)}', context, isDark),
              if (lead.createdBy != null && lead.createdBy!.isNotEmpty)
                _infoRow(LucideIcons.userPlus, 'Created By: ${lead.createdBy}', context, isDark),
            ],
          ),
          const SizedBox(height: 14),

          // Lost Reason alert box
          if (lead.status == 'Lost' && lead.lostReason != null && lead.lostReason!.isNotEmpty) ...[
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              decoration: BoxDecoration(
                color: AppColors.error.withValues(alpha: 0.08),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: AppColors.error.withValues(alpha: 0.3)),
              ),
              child: Row(
                children: [
                  const Icon(LucideIcons.alertTriangle, color: AppColors.error, size: 18),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      'Lost Reason: ${lead.lostReason}',
                      style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13, color: AppColors.error),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),
          ],

          // Assignment Note
          if (lead.assignmentNote != null && lead.assignmentNote!.isNotEmpty) ...[
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              decoration: BoxDecoration(
                color: AppColors.primary.withValues(alpha: 0.06),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: AppColors.primary.withValues(alpha: 0.2)),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Icon(LucideIcons.stickyNote, color: AppColors.primary, size: 18),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Assignment Note (from ${lead.assignedBy ?? "Admin"}):',
                          style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12, color: AppColors.primary),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          lead.assignmentNote!,
                          style: const TextStyle(fontSize: 13, height: 1.4),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),
          ],

          // Single Unified Inquiry / Requirement Details
          if (lead.details.isNotEmpty || (lead.requirements != null && lead.requirements!.isNotEmpty)) ...[
            _sectionTitle('Inquiry & Requirements', isDark),
            const SizedBox(height: 8),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: isDark ? Colors.white.withValues(alpha: 0.04) : Colors.grey.shade50,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: isDark ? Colors.white.withValues(alpha: 0.08) : Colors.grey.shade200,
                ),
              ),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxHeight: 180),
                child: SingleChildScrollView(
                  child: Text(
                    lead.details.isNotEmpty
                        ? lead.details
                        : (lead.requirements ?? ''),
                    style: const TextStyle(fontSize: 13.5, height: 1.5),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 16),
          ],

          // Action buttons (Context-Aware)
          Wrap(
            spacing: 12,
            runSpacing: 10,
            children: [
              if (lead.status != 'Lost' && lead.clientPhone.isNotEmpty)
                _ActionButton(
                  icon: FontAwesomeIcons.whatsapp,
                  label: 'WhatsApp',
                  color: const Color(0xFF25D366),
                  isPrimary: true,
                  onTap: () => _onWhatsApp(context, lead),
                ),
              if (lead.status != 'Confirmed' && lead.status != 'Lost')
                _ActionButton(
                  icon: LucideIcons.messageCircle,
                  label: 'Follow Up',
                  color: const Color(0xFF3B82F6),
                  onTap: () => _showFollowUpModal(context, lead),
                ),
              if (lead.status != 'Confirmed' && lead.status != 'Lost')
                _ActionButton(
                  icon: LucideIcons.checkCircle,
                  label: 'Confirm',
                  color: const Color(0xFF10B981),
                  isLoading: _isConfirming,
                  onTap: () => _confirmLead(context, lead),
                ),
              if (lead.status == 'Confirmed')
                _ActionButton(
                  icon: LucideIcons.folderOpen,
                  label: 'Open Project',
                  color: const Color(0xFF10B981),
                  onTap: () {
                    if (lead.projectId != null && lead.projectId!.isNotEmpty) {
                      context.go('/admin/projects/${lead.projectId}');
                    } else {
                      context.go('/admin/projects');
                    }
                  },
                ),
              _ActionButton(
                icon: LucideIcons.edit2,
                label: 'Edit',
                color: AppColors.primary,
                onTap: () => _showEditModal(context, lead),
              ),
              _ActionButton(
                icon: LucideIcons.fileDown,
                label: 'PDF',
                color: const Color(0xFF8B5CF6),
                isLoading: _isGeneratingPdf,
                onTap: _isGeneratingPdf ? null : () => _downloadPdf(context, lead),
              ),
              _ActionButton(
                icon: LucideIcons.trash2,
                label: 'Delete',
                color: const Color(0xFFEF4444),
                isDestructive: true,
                isLoading: _isDeleting,
                onTap: () => _deleteLead(context, lead),
              ),
            ],
          ),

          // Assigned employee
          if (lead.assignedEmployeeName != null && lead.assignedEmployeeName!.isNotEmpty) ...[
            const SizedBox(height: 16),
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: AppColors.success.withValues(alpha: 0.08),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: AppColors.success.withValues(alpha: 0.25)),
              ),
              child: Row(
                children: [
                  const Icon(LucideIcons.userCheck, color: AppColors.success, size: 20),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Task Assigned To',
                          style: TextStyle(
                            fontSize: 12,
                            color: isDark ? AppColors.textSecondaryDark : AppColors.textSecondaryLight,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          lead.assignedEmployeeName!,
                          style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15, color: AppColors.success),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ],

          // Follow-ups and Notifications
          const SizedBox(height: 16),
          _buildFollowUpHistory(lead, isDark),

          // WhatsApp message section
          const SizedBox(height: 16),
          _WhatsAppMessageSection(lead: lead),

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

  Widget _buildPhoneList(InquiryModel lead, bool isDark) {
    final List<Map<String, dynamic>> phones = [];
    if (lead.clientPhone.isNotEmpty) {
      phones.add({
        'number': lead.clientPhone,
        'label': 'Primary',
        'isPrimary': true,
      });
    }
    for (var c in lead.contacts) {
      if (c.phoneNumber.isNotEmpty && !phones.any((p) => p['number'] == c.phoneNumber)) {
        phones.add({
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
      children: phones.map((p) {
        final phone = p['number'] as String;
        final label = p['label'] as String;
        final isPrimary = p['isPrimary'] as bool;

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
                style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
              ),
              const SizedBox(width: 5),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1.5),
                decoration: BoxDecoration(
                  color: isPrimary
                      ? AppColors.primary.withValues(alpha: 0.12)
                      : (isDark ? Colors.white10 : Colors.black.withValues(alpha: 0.05)),
                  borderRadius: BorderRadius.circular(4),
                ),
                child: Text(
                  label,
                  style: TextStyle(
                    fontSize: 10,
                    fontWeight: isPrimary ? FontWeight.bold : FontWeight.normal,
                    color: isPrimary ? AppColors.primary : (isDark ? Colors.white70 : Colors.grey.shade700),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              // Call action
              InkWell(
                onTap: () => _makePhoneCall(phone),
                borderRadius: BorderRadius.circular(6),
                child: Container(
                  padding: const EdgeInsets.all(5),
                  decoration: BoxDecoration(
                    color: Colors.blue.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: const Icon(LucideIcons.phoneOutgoing, size: 13, color: Colors.blue),
                ),
              ),
              const SizedBox(width: 6),
              // WhatsApp action
              InkWell(
                onTap: () => _openWhatsAppDirect(phone, lead.clientName),
                borderRadius: BorderRadius.circular(6),
                child: Container(
                  padding: const EdgeInsets.all(5),
                  decoration: BoxDecoration(
                    color: const Color(0xFF25D366).withValues(alpha: 0.15),
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: const FaIcon(FontAwesomeIcons.whatsapp, size: 13, color: Color(0xFF25D366)),
                ),
              ),
            ],
          ),
        );
      }).toList(),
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
    final message = Uri.encodeComponent('Hi $name, regarding your inquiry with us...');
    final uri = Uri.parse('https://wa.me/$fullNumber?text=$message');
    if (await canLaunchUrl(uri)) {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    }
  }

  Widget _buildFollowUpHistory(InquiryModel lead, bool isDark) {
    final followups = lead.followUps;
    if (followups.isEmpty) {
      return Container(
        margin: const EdgeInsets.only(top: 4),
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: isDark ? Colors.white.withValues(alpha: 0.02) : Colors.grey.shade50,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: isDark ? Colors.white.withValues(alpha: 0.05) : Colors.grey.shade200,
          ),
        ),
        child: Row(
          children: [
            Icon(LucideIcons.calendarCheck2, size: 18, color: Colors.grey.shade400),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                'No follow-up history recorded yet. Click "Follow Up" above to schedule a reminder or note.',
                style: TextStyle(
                  fontSize: 12.5,
                  color: isDark ? AppColors.textSecondaryDark : AppColors.textSecondaryLight,
                ),
              ),
            ),
          ],
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _sectionTitle('Follow-up History', isDark),
        const SizedBox(height: 8),
        ConstrainedBox(
          constraints: const BoxConstraints(maxHeight: 200),
          child: SingleChildScrollView(
            child: Column(
              children: followups.map((f) {
                final dateStr = DateFormat('dd MMM yyyy, hh:mm a').format(f.createdAt.toLocal());
                return Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Icon(LucideIcons.cornerDownRight, size: 16,
                          color: isDark ? AppColors.textSecondaryDark : AppColors.textSecondaryLight),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(f.note, style: const TextStyle(fontSize: 13)),
                            const SizedBox(height: 2),
                            Text(dateStr, style: TextStyle(
                              fontSize: 11,
                              color: isDark ? AppColors.textSecondaryDark : AppColors.textSecondaryLight,
                            )),
                          ],
                        ),
                      ),
                    ],
                  ),
                );
              }).toList(),
            ),
          ),
        ),
      ],
    );
  }

  Widget _paymentRow(LeadPayment p, bool isDark) {
    final dateStr = DateFormat('dd MMM yyyy').format(p.createdAt.toLocal());
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        children: [
          const Icon(LucideIcons.indianRupee, size: 16, color: AppColors.success),
          const SizedBox(width: 8),
          Text('₹${p.amount.toStringAsFixed(0)}',
              style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
          const SizedBox(width: 8),
          Text('via ${p.method ?? 'N/A'}',
              style: TextStyle(fontSize: 12,
                  color: isDark ? AppColors.textSecondaryDark : AppColors.textSecondaryLight)),
          const Spacer(),
          Text(dateStr,
              style: TextStyle(fontSize: 11,
                  color: isDark ? AppColors.textSecondaryDark : AppColors.textSecondaryLight)),
        ],
      ),
    );
  }

  Widget _infoRow(IconData icon, String text, BuildContext context, bool isDark, {bool isHighlight = false}) {
    return InkWell(
      onTap: () {
        Clipboard.setData(ClipboardData(text: text));
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Copied to clipboard'), behavior: SnackBarBehavior.floating),
        );
      },
      borderRadius: BorderRadius.circular(8),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 4.0, horizontal: 6.0),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 15, color: isHighlight ? AppColors.success : AppColors.primary),
            const SizedBox(width: 8),
            Text(
              text,
              style: TextStyle(
                fontSize: 13,
                fontWeight: isHighlight ? FontWeight.w600 : FontWeight.normal,
                color: isHighlight
                    ? (isDark ? const Color(0xFF34D399) : const Color(0xFF059669))
                    : (isDark ? AppColors.textSecondaryDark : AppColors.textSecondaryLight),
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
    final msg = lead.whatsAppMessage ?? await service.getWhatsAppMessage(lead.id);
    final template = msg?.messageTemplate ??
        'Hello ${lead.clientName}, thank you for contacting us regarding ${lead.requirements ?? lead.details}.';
    final resolved = service.resolveTemplate(template, lead);

    final contacts = lead.contacts;
    if (contacts.isEmpty || contacts.length == 1) {
      final phoneNum = contacts.isNotEmpty ? contacts.first.phoneNumber : lead.clientPhone;
      final phone = phoneNum.replaceAll(RegExp(r'[^\d+]'), '');
      final uri = Uri.parse('https://wa.me/$phone?text=${Uri.encodeComponent(resolved)}');
      if (await canLaunchUrl(uri)) {
        await launchUrl(uri, mode: LaunchMode.externalApplication);
      } else {
        if (context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Could not launch WhatsApp'), backgroundColor: AppColors.error),
          );
        }
      }
    } else {
      showWorkspaceDialog(
        context: context,
        builder: (ctx) => StatefulBuilder(
          builder: (ctx, setS) {
            final selectedPhones = <String>{};
            return AlertDialog(
              title: const Text('Select WhatsApp Contacts'),
              content: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: contacts.map((c) {
                    final isSel = selectedPhones.contains(c.phoneNumber);
                    return CheckboxListTile(
                      value: isSel,
                      title: Text('${c.phoneNumber}${c.isPrimary ? " (Primary)" : ""}'),
                      subtitle: c.contactName != null ? Text(c.contactName!) : null,
                      onChanged: (val) {
                        setS(() {
                          if (val == true) selectedPhones.add(c.phoneNumber);
                          else selectedPhones.remove(c.phoneNumber);
                        });
                      },
                    );
                  }).toList(),
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () {
                    Clipboard.setData(ClipboardData(text: resolved));
                    Navigator.pop(ctx);
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(content: Text('Message copied to clipboard!')),
                    );
                  },
                  child: const Text('Copy Message'),
                ),
                ElevatedButton(
                  onPressed: () async {
                    Navigator.pop(ctx);
                    for (var p in selectedPhones) {
                      final phone = p.replaceAll(RegExp(r'[^\d+]'), '');
                      final uri = Uri.parse('https://wa.me/$phone?text=${Uri.encodeComponent(resolved)}');
                      if (await canLaunchUrl(uri)) {
                        await launchUrl(uri, mode: LaunchMode.externalApplication);
                      }
                    }
                  },
                  child: const Text('Send WhatsApp Message'),
                ),
              ],
            );
          },
        ),
      );
    }
  }

  void _showFollowUpModal(BuildContext context, InquiryModel lead) {
    showWorkspaceDialog(
      context: context,
      builder: (ctx) => _FollowUpDialog(
        lead: lead,
        onSave: (note, date) async {
          await ref.read(leadsProvider.notifier).addFollowUp(lead.id, note, followupDate: date);
        },
      ),
    );
  }

  void _confirmLead(BuildContext context, InquiryModel lead) {
    if (lead.projectId != null && lead.projectId!.isNotEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Project already created for this lead!'), backgroundColor: AppColors.info),
      );
      return;
    }

    showWorkspaceDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: const Row(
          children: [
            Icon(LucideIcons.arrowRightCircle, color: AppColors.primary),
            SizedBox(width: 10),
            Text('Convert Lead to Project'),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Converting this lead will automatically transfer customer details, company info, requirements, and uploaded documents to create a new project.\n',
              style: TextStyle(fontSize: 13.5),
            ),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: Colors.blue.withValues(alpha: 0.08),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Customer: ${lead.clientName}', style: const TextStyle(fontWeight: FontWeight.bold)),
                  if (lead.companyName.isNotEmpty) Text('Company: ${lead.companyName}'),
                  Text('Project: ${lead.projectName.isNotEmpty ? lead.projectName : lead.details}'),
                  if (lead.requirements != null && lead.requirements!.isNotEmpty)
                    Text('Requirements: ${lead.requirements}', maxLines: 2, overflow: TextOverflow.ellipsis),
                  Text('Handler: ${lead.handlerType == "ADMIN" ? "Me / Admin" : (lead.assignedEmployeeName ?? "Employee")}'),
                ],
              ),
            ),
            const SizedBox(height: 12),
            const Text(
              'Note: Project Team & Manager assignment can be specified separately on the project page after conversion.',
              style: TextStyle(fontSize: 12, color: Colors.grey),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.primary,
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
            ),
            onPressed: () async {
              Navigator.of(ctx).pop();
              if (!mounted) return;
              setState(() => _isConfirming = true);
              final messenger = ScaffoldMessenger.of(context);
              try {
                await ref.read(leadsProvider.notifier).convertLeadToProject(lead.id);
                messenger.showSnackBar(
                  const SnackBar(content: Text('Lead converted into Project successfully!'), backgroundColor: AppColors.success, behavior: SnackBarBehavior.floating),
                );
              } catch (e) {
                messenger.showSnackBar(
                  SnackBar(content: Text('Error: $e'), backgroundColor: AppColors.error, behavior: SnackBarBehavior.floating),
                );
              } finally {
                if (mounted) setState(() => _isConfirming = false);
              }
            },
            child: const Text('Convert to Project'),
          ),
        ],
      ),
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
    final confirmed = await showDeleteConfirmationDialog(
      context,
      title: 'Delete Lead',
      message: 'Are you sure you want to permanently delete "${lead.clientName}"? This will also remove all follow-ups, payments, and messages for this lead.',
    );

    if (confirmed == true && mounted) {
      setState(() => _isDeleting = true);
      final messenger = ScaffoldMessenger.of(context);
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
          SnackBar(content: Text('Error: $e'), backgroundColor: AppColors.error, behavior: SnackBarBehavior.floating),
        );
      } finally {
        if (mounted) setState(() => _isDeleting = false);
      }
    }
  }
}

// =============================================================
// Priority Badge & Status Badge
// =============================================================
class _PriorityBadge extends StatelessWidget {
  final String priority;
  const _PriorityBadge({required this.priority});

  @override
  Widget build(BuildContext context) {
    Color color;
    IconData icon;
    switch (priority.toLowerCase()) {
      case 'high':
        color = const Color(0xFFEF4444);
        icon = LucideIcons.flame;
        break;
      case 'low':
        color = const Color(0xFF10B981);
        icon = LucideIcons.clock;
        break;
      case 'medium':
      default:
        color = const Color(0xFFF59E0B);
        icon = LucideIcons.zap;
        break;
    }
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: color.withValues(alpha: 0.3), width: 1),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 12, color: color),
          const SizedBox(width: 4),
          Text(
            priority,
            style: TextStyle(color: color, fontWeight: FontWeight.w600, fontSize: 11.5),
          ),
        ],
      ),
    );
  }
}

class _StatusBadge extends StatelessWidget {
  final String status;
  const _StatusBadge({required this.status});

  @override
  Widget build(BuildContext context) {
    final color = _statusColor(status);
    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 250),
      transitionBuilder: (child, anim) => FadeTransition(opacity: anim, child: child),
      child: Container(
        key: ValueKey(status),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.15),
          borderRadius: BorderRadius.circular(20),
        ),
        child: Text(
          status,
          style: TextStyle(color: color, fontWeight: FontWeight.w600, fontSize: 12),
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
  ConsumerState<_WhatsAppMessageSection> createState() => _WhatsAppMessageSectionState();
}

class _WhatsAppMessageSectionState extends ConsumerState<_WhatsAppMessageSection> {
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
            color: isDark ? AppColors.textPrimaryDark : AppColors.textPrimaryLight,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          'Use {{name}}, {{phone}}, {{requirements}} as variables',
          style: TextStyle(
            fontSize: 11,
            color: isDark ? AppColors.textSecondaryDark : AppColors.textSecondaryLight,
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
            onPressed: _isSaving ? null : () async {
              setState(() => _isSaving = true);
              final messenger = ScaffoldMessenger.of(context);
              try {
                await ref.read(leadsProvider.notifier).saveWhatsAppMessage(
                  widget.lead.id,
                  _msgController.text.trim(),
                );
                messenger.showSnackBar(
                  const SnackBar(content: Text('Message saved'), backgroundColor: AppColors.success, behavior: SnackBarBehavior.floating),
                );
              } catch (e) {
                messenger.showSnackBar(
                  SnackBar(content: Text('Error: $e'), backgroundColor: AppColors.error, behavior: SnackBarBehavior.floating),
                );
              } finally {
                if (mounted) setState(() => _isSaving = false);
              }
            },
            icon: _isSaving
                ? const SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                : const Icon(LucideIcons.save, size: 16),
            label: const Text('Save Message'),
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFF25D366),
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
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
  final Future<void> Function(String note, DateTime? date) onSave;
  const _FollowUpDialog({required this.lead, required this.onSave});

  @override
  State<_FollowUpDialog> createState() => _FollowUpDialogState();
}

class _FollowUpDialogState extends State<_FollowUpDialog> {
  final _noteController = TextEditingController();
  DateTime? _selectedDate;
  bool _isSaving = false;

  @override
  void dispose() {
    _noteController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Dialog(
      backgroundColor: Colors.transparent,
      child: Container(
        width: 400,
        padding: const EdgeInsets.all(28),
        decoration: BoxDecoration(
          color: isDark ? const Color(0xFF1E1E2D) : Colors.white,
          borderRadius: BorderRadius.circular(20),
          boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.2), blurRadius: 20, offset: const Offset(0, 10))],
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: AppColors.info.withValues(alpha: 0.15),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: const Icon(LucideIcons.messageCircle, color: AppColors.info, size: 22),
                ),
                const SizedBox(width: 14),
                const Text('Schedule Follow-up', style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
              ],
            ),
            const SizedBox(height: 24),
            TextField(
              controller: _noteController,
              maxLines: 3,
              decoration: InputDecoration(
                labelText: 'Follow-up Notes',
                hintText: 'Describe the follow-up action...',
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                contentPadding: const EdgeInsets.all(14),
              ),
            ),
            const SizedBox(height: 16),
            InkWell(
              onTap: () async {
                final date = await showDatePicker(
                  context: context,
                  initialDate: DateTime.now().add(const Duration(days: 1)),
                  firstDate: DateTime.now(),
                  lastDate: DateTime.now().add(const Duration(days: 365)),
                );
                if (date != null) setState(() => _selectedDate = date);
              },
              borderRadius: BorderRadius.circular(12),
              child: Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  border: Border.all(color: Colors.grey.shade300),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Row(
                  children: [
                    const Icon(LucideIcons.calendar, size: 18, color: AppColors.primary),
                    const SizedBox(width: 10),
                    Text(
                      _selectedDate != null
                          ? DateFormat('dd MMM yyyy').format(_selectedDate!)
                          : 'Select date (optional)',
                      style: TextStyle(
                        color: _selectedDate != null
                            ? null
                            : Colors.grey,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 24),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: () => Navigator.of(context).pop(),
                    style: OutlinedButton.styleFrom(padding: const EdgeInsets.symmetric(vertical: 14), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12))),
                    child: const Text('Cancel'),
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: ElevatedButton.icon(
                    onPressed: _isSaving ? null : () async {
                      final note = _noteController.text.trim();
                      if (note.isEmpty) return;
                      setState(() => _isSaving = true);
                      final navigator = Navigator.of(context);
                      final messenger = ScaffoldMessenger.of(context);
                      try {
                        await widget.onSave(note, _selectedDate);
                        navigator.pop();
                        messenger.showSnackBar(
                          const SnackBar(content: Text('Follow-up saved!'), backgroundColor: AppColors.success, behavior: SnackBarBehavior.floating),
                        );
                      } catch (e) {
                        messenger.showSnackBar(
                          SnackBar(content: Text('Error: $e'), backgroundColor: AppColors.error, behavior: SnackBarBehavior.floating),
                        );
                      } finally {
                        if (mounted) setState(() => _isSaving = false);
                      }
                    },
                    icon: _isSaving
                        ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                        : const Icon(LucideIcons.send, size: 16),
                    label: const Text('Save Follow-up'),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.info,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                    ),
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

// =============================================================
// Add Lead Dialog (Compact CRM 2-Column Responsive Form)
// =============================================================
class _AddLeadDialog extends ConsumerStatefulWidget {
  final Future<void> Function(InquiryModel lead, List<String> extraPhones) onCreated;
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

  final List<TextEditingController> _phoneControllers = [TextEditingController()];
  int _primaryPhoneIndex = 0;

  // Lead attributes
  String _status = 'New';
  String _priority = 'Medium';
  String _temperature = 'Warm';
  String? _source = 'Website';
  String? _requirementType;
  String? _preferredContactMethod;
  String? _lostReason;
  DateTime? _nextFollowupDate;
  DateTime? _expectedDecisionDate;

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
  String? _lostReasonError;
  String? _contactRequirementError;

  final _allStatuses = const ['New', 'Contacted', 'Follow Up', 'Confirmed', 'Lost'];
  final _allPriorities = const ['Low', 'Medium', 'High', 'Urgent'];
  final _temperatures = const ['Hot', 'Warm', 'Cold'];
  final _sources = const ['Website', 'WhatsApp', 'Instagram', 'Facebook', 'Referral', 'Phone Call', 'Walk-in', 'Other'];
  final _requirementTypes = const ['New Project', 'Existing Project', 'Maintenance / Support', 'Upgrade / Modification', 'Consultation', 'Other'];
  final _lostReasons = const ['Budget too high', 'Not interested', 'Went with competitor', 'Project cancelled', 'No response', 'Wrong / incomplete lead', 'Other'];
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
        _nameError = 'Enter a valid client name (letters, spaces, dots, hyphens only).';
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
      final primaryPhone = _phoneControllers.isNotEmpty ? _phoneControllers[0].text.trim() : '';
      if (primaryPhone.isNotEmpty) {
        final cleaned = primaryPhone.replaceAll(RegExp(r'[\s\-\(\)\+]'), '').replaceFirst(RegExp(r'^91'), '');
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
        _contactRequirementError = 'Add at least one phone number or email address.';
        isValid = false;
      } else {
        _contactRequirementError = null;
      }

      // 6. Lost Reason Validation
      if (_status == 'Lost') {
        if (_lostReason == null || _lostReason!.isEmpty) {
          _lostReasonError = 'Lost reason is required when status is Lost.';
          isValid = false;
        } else if (_lostReason == 'Other' && _customLostReasonC.text.trim().isEmpty) {
          _lostReasonError = 'Please specify the custom lost reason.';
          isValid = false;
        } else {
          _lostReasonError = null;
        }
      } else {
        _lostReasonError = null;
      }
    });

    return isValid;
  }

  Future<void> _save() async {
    if (!_validateForm()) return;

    final primaryPhoneRaw = _phoneControllers[_primaryPhoneIndex].text.trim();
    final primaryCleaned = primaryPhoneRaw.replaceAll(RegExp(r'[\s\-\(\)\+]'), '').replaceFirst(RegExp(r'^91'), '');

    final extraPhones = _phoneControllers
        .map((c) => c.text.trim().replaceAll(RegExp(r'[\s\-\(\)\+]'), '').replaceFirst(RegExp(r'^91'), ''))
        .where((p) => p.isNotEmpty && p != primaryCleaned)
        .toSet()
        .toList();

    final rawBudget = _budgetC.text.trim().replaceAll(',', '').replaceAll('₹', '');
    final budgetVal = double.tryParse(rawBudget) ?? 0.0;

    final effectiveLostReason = _status == 'Lost'
        ? (_lostReason == 'Other' ? 'Other: ${_customLostReasonC.text.trim()}' : _lostReason)
        : null;

    final userProfile = ref.read(profileProvider);
    final currentUserName = userProfile.name.isNotEmpty ? userProfile.name : 'Admin';
    final currentUserEmpId = userProfile.employeeId.isNotEmpty ? userProfile.employeeId : userProfile.email;

    final isAssignToMyself = _assignmentMode == 'myself';

    final lead = InquiryModel(
      id: '',
      clientName: _nameC.text.trim(),
      companyName: _companyNameC.text.trim(),
      clientPhone: primaryCleaned,
      clientEmail: _emailC.text.trim(),
      projectName: _projectNameC.text.trim(),
      details: _detailsC.text.trim(),
      status: _status,
      priority: _priority,
      temperature: _temperature,
      source: _source,
      budget: budgetVal,
      handlerType: isAssignToMyself ? 'ADMIN' : 'EMPLOYEE',
      assignedEmployeeId: isAssignToMyself ? currentUserEmpId : _assignedEmployeeId,
      assignedEmployeeName: isAssignToMyself ? currentUserName : _assignedEmployeeName,
      assignedBy: currentUserName,
      assignmentNote: isAssignToMyself ? null : _assignmentNoteC.text.trim(),
      preferredContactMethod: _preferredContactMethod,
      requirementType: _requirementType,
      expectedDecisionDate: _expectedDecisionDate,
      nextFollowup: _nextFollowupDate,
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
    final userProfile = ref.watch(profileProvider);
    final currentUserName = userProfile.name.isNotEmpty ? userProfile.name : 'Admin';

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
                  child: const Icon(LucideIcons.userPlus, color: AppColors.primary, size: 20),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Add New Lead',
                        style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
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
                              if (_nameError != null) setState(() => _nameError = null);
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
                              if (_projectError != null) setState(() => _projectError = null);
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
                                errorText: index == 0 ? _phoneError : null,
                                onChanged: (_) {
                                  if (_phoneError != null) setState(() => _phoneError = null);
                                  if (_contactRequirementError != null) setState(() => _contactRequirementError = null);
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
                                    message: isPrimary ? 'Primary Number' : 'Set as Primary',
                                    child: InkWell(
                                      onTap: () => setState(() => _primaryPhoneIndex = index),
                                      borderRadius: BorderRadius.circular(8),
                                      child: Container(
                                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
                                        decoration: BoxDecoration(
                                          color: isPrimary
                                              ? AppColors.primary.withValues(alpha: 0.12)
                                              : (isDark ? Colors.white.withValues(alpha: 0.04) : Colors.grey.withValues(alpha: 0.08)),
                                          borderRadius: BorderRadius.circular(8),
                                          border: Border.all(
                                            color: isPrimary ? AppColors.primary : (isDark ? Colors.white10 : Colors.black12),
                                          ),
                                        ),
                                        child: Row(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            Icon(
                                              isPrimary ? LucideIcons.checkCircle2 : LucideIcons.circle,
                                              size: 14,
                                              color: isPrimary ? AppColors.primary : Colors.grey,
                                            ),
                                            const SizedBox(width: 4),
                                            Text(
                                              isPrimary ? 'Primary' : 'Make Primary',
                                              style: TextStyle(
                                                fontSize: 11,
                                                fontWeight: isPrimary ? FontWeight.bold : FontWeight.normal,
                                                color: isPrimary ? AppColors.primary : (isDark ? Colors.white70 : Colors.black87),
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
                                      icon: const Icon(LucideIcons.trash2, size: 16, color: AppColors.error),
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
                          label: const Text('+ Add another number', style: TextStyle(fontSize: 12.5)),
                          style: TextButton.styleFrom(
                            foregroundColor: AppColors.primary,
                            padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 0),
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
                              if (_emailError != null) setState(() => _emailError = null);
                              if (_contactRequirementError != null) setState(() => _contactRequirementError = null);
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
                            onChanged: (v) => setState(() => _preferredContactMethod = v),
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
                            const Icon(LucideIcons.alertCircle, size: 13, color: AppColors.error),
                            const SizedBox(width: 5),
                            Text(
                              _contactRequirementError!,
                              style: const TextStyle(fontSize: 11.5, color: AppColors.error, fontWeight: FontWeight.w600),
                            ),
                          ],
                        ),
                      ),
                    const SizedBox(height: 16),

                    // ── 3. Inquiry & Requirement Notes ──
                    _sectionHeader('INQUIRY & REQUIREMENT'),
                    const SizedBox(height: 8),
                    _compactField(
                      controller: _detailsC,
                      label: 'Inquiry / Requirement Notes',
                      icon: LucideIcons.fileText,
                      hint: 'Describe the client\'s requirement or inquiry...',
                      isDark: isDark,
                      maxLines: 2,
                    ),
                    const SizedBox(height: 16),

                    // ── 4. Lead Status & Temperature ──
                    _sectionHeader('LEAD STATUS & QUALITY'),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        Expanded(
                          child: AppCompactDropdown<String>(
                            label: 'Status',
                            value: _status,
                            items: _allStatuses,
                            itemLabel: (v) => v,
                            onChanged: (v) => setState(() {
                              _status = v;
                              if (_status != 'Lost') _lostReasonError = null;
                            }),
                            isDark: isDark,
                            prefixIcon: LucideIcons.activity,
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: AppCompactDropdown<String>(
                            label: 'Priority',
                            value: _priority,
                            items: _allPriorities,
                            itemLabel: (v) => v,
                            onChanged: (v) => setState(() => _priority = v),
                            isDark: isDark,
                            prefixIcon: LucideIcons.flame,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        Expanded(
                          child: AppCompactDropdown<String>(
                            label: 'Source',
                            value: _source,
                            items: _sources,
                            itemLabel: (v) => v,
                            onChanged: (v) => setState(() => _source = v),
                            isDark: isDark,
                            prefixIcon: LucideIcons.globe,
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: AppCompactDropdown<String>(
                            label: 'Lead Temperature',
                            value: _temperature,
                            items: _temperatures,
                            itemLabel: (v) {
                              if (v == 'Hot') return '🔥 Hot';
                              if (v == 'Cold') return '❄ Cold';
                              return '🌤 Warm';
                            },
                            onChanged: (v) => setState(() => _temperature = v),
                            isDark: isDark,
                            prefixIcon: LucideIcons.thermometer,
                          ),
                        ),
                      ],
                    ),

                    // Conditional: Lost Reason when Status = Lost
                    if (_status == 'Lost') ...[
                      const SizedBox(height: 10),
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                AppCompactDropdown<String>(
                                  label: 'Lost Reason *',
                                  value: _lostReason,
                                  items: _lostReasons,
                                  itemLabel: (v) => v,
                                  onChanged: (v) => setState(() {
                                    _lostReason = v;
                                    _lostReasonError = null;
                                  }),
                                  isDark: isDark,
                                  prefixIcon: LucideIcons.alertTriangle,
                                  hint: 'Select reason...',
                                ),
                                if (_lostReasonError != null)
                                  Padding(
                                    padding: const EdgeInsets.only(top: 4, left: 2),
                                    child: Text(
                                      _lostReasonError!,
                                      style: const TextStyle(fontSize: 11, color: AppColors.error),
                                    ),
                                  ),
                              ],
                            ),
                          ),
                          if (_lostReason == 'Other') ...[
                            const SizedBox(width: 12),
                            Expanded(
                              child: _compactField(
                                controller: _customLostReasonC,
                                label: 'Specify Reason *',
                                icon: LucideIcons.helpCircle,
                                hint: 'Enter specific reason...',
                                isDark: isDark,
                              ),
                            ),
                          ],
                        ],
                      ),
                    ],
                    const SizedBox(height: 16),

                    // ── 5. Assignment ──
                    _sectionHeader('ASSIGNMENT'),
                    const SizedBox(height: 8),
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: isDark ? Colors.white.withValues(alpha: 0.03) : Colors.grey.withValues(alpha: 0.04),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: isDark ? Colors.white10 : Colors.black12),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              _assignmentRadio('Handle Myself', 'myself', isDark),
                              const SizedBox(width: 16),
                              _assignmentRadio('Assign to Employee', 'employee', isDark),
                            ],
                          ),
                          const SizedBox(height: 10),
                          if (_assignmentMode == 'myself')
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                              decoration: BoxDecoration(
                                color: AppColors.primary.withValues(alpha: 0.08),
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: Row(
                                children: [
                                  const Icon(LucideIcons.userCheck, size: 16, color: AppColors.primary),
                                  const SizedBox(width: 8),
                                  Text(
                                    'Assigned To: $currentUserName (You)',
                                    style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: AppColors.primary),
                                  ),
                                ],
                              ),
                            )
                          else ...[
                            Row(
                              children: [
                                Expanded(
                                  child: AppCompactDropdown<String>(
                                    label: 'Select Active Employee *',
                                    value: _assignedEmployeeName,
                                    items: employees.map((e) => e.name).toList(),
                                    itemLabel: (v) => v,
                                    onChanged: (v) {
                                      final emp = employees.firstWhere((e) => e.name == v, orElse: () => employees.first);
                                      setState(() {
                                        _assignedEmployeeName = v;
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
                              hint: 'e.g. Please contact client on WhatsApp and share proposal.',
                              isDark: isDark,
                              maxLines: 2,
                            ),
                          ],
                        ],
                      ),
                    ),
                    const SizedBox(height: 16),

                    // ── 6. Follow-up ──
                    _sectionHeader('FOLLOW-UP'),
                    const SizedBox(height: 8),
                    InkWell(
                      onTap: () async {
                        final date = await showDatePicker(
                          context: context,
                          initialDate: _nextFollowupDate ?? DateTime.now().add(const Duration(days: 1)),
                          firstDate: DateTime.now(),
                          lastDate: DateTime.now().add(const Duration(days: 365)),
                        );
                        if (date != null) {
                          if (context.mounted) {
                            final time = await showTimePicker(
                              context: context,
                              initialTime: TimeOfDay.now(),
                            );
                            final fullDate = DateTime(
                              date.year,
                              date.month,
                              date.day,
                              time?.hour ?? 11,
                              time?.minute ?? 0,
                            );
                            setState(() => _nextFollowupDate = fullDate);
                          }
                        }
                      },
                      borderRadius: BorderRadius.circular(10),
                      child: Container(
                        height: 42,
                        padding: const EdgeInsets.symmetric(horizontal: 12),
                        decoration: BoxDecoration(
                          color: isDark ? Colors.white.withValues(alpha: 0.04) : Colors.grey.withValues(alpha: 0.06),
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(color: isDark ? Colors.white10 : Colors.black12),
                        ),
                        child: Row(
                          children: [
                            const Icon(LucideIcons.calendarClock, size: 16, color: AppColors.primary),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                _nextFollowupDate != null
                                    ? 'Next Follow-up: ${DateFormat('dd MMM yyyy, h:mm a').format(_nextFollowupDate!)}'
                                    : 'Set Next Follow-up Date & Time (Optional)',
                                style: TextStyle(
                                  fontSize: 13,
                                  fontWeight: _nextFollowupDate != null ? FontWeight.w600 : FontWeight.normal,
                                  color: _nextFollowupDate != null
                                      ? (isDark ? Colors.white : Colors.black87)
                                      : (isDark ? Colors.white38 : Colors.grey.shade500),
                                ),
                              ),
                            ),
                            if (_nextFollowupDate != null)
                              GestureDetector(
                                onTap: () => setState(() => _nextFollowupDate = null),
                                child: const Icon(LucideIcons.x, size: 15, color: Colors.grey),
                              ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 16),

                    // ── 7. More Details (Expandable) ──
                    InkWell(
                      onTap: () => setState(() => _showMoreDetails = !_showMoreDetails),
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
                              _showMoreDetails ? LucideIcons.chevronUp : LucideIcons.chevronDown,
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
                              onChanged: (v) => setState(() => _requirementType = v),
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
                                  'Expected Decision Date',
                                  style: TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w600,
                                    color: isDark ? Colors.white70 : const Color(0xFF475569),
                                  ),
                                ),
                                const SizedBox(height: 5),
                                InkWell(
                                  onTap: () async {
                                    final date = await showDatePicker(
                                      context: context,
                                      initialDate: _expectedDecisionDate ?? DateTime.now().add(const Duration(days: 7)),
                                      firstDate: DateTime.now(),
                                      lastDate: DateTime.now().add(const Duration(days: 365)),
                                    );
                                    if (date != null) setState(() => _expectedDecisionDate = date);
                                  },
                                  borderRadius: BorderRadius.circular(10),
                                  child: Container(
                                    height: 42,
                                    padding: const EdgeInsets.symmetric(horizontal: 12),
                                    decoration: BoxDecoration(
                                      color: isDark ? Colors.white.withValues(alpha: 0.04) : Colors.grey.withValues(alpha: 0.06),
                                      borderRadius: BorderRadius.circular(10),
                                      border: Border.all(color: isDark ? Colors.white10 : Colors.black12),
                                    ),
                                    child: Row(
                                      children: [
                                        const Icon(LucideIcons.calendarCheck, size: 16, color: AppColors.primary),
                                        const SizedBox(width: 8),
                                        Expanded(
                                          child: Text(
                                            _expectedDecisionDate != null
                                                ? DateFormat('dd MMM yyyy').format(_expectedDecisionDate!)
                                                : 'Select date',
                                            style: TextStyle(
                                              fontSize: 13,
                                              color: _expectedDecisionDate != null
                                                  ? (isDark ? Colors.white : Colors.black87)
                                                  : (isDark ? Colors.white38 : Colors.grey.shade500),
                                            ),
                                          ),
                                        ),
                                        if (_expectedDecisionDate != null)
                                          GestureDetector(
                                            onTap: () => setState(() => _expectedDecisionDate = null),
                                            child: const Icon(LucideIcons.x, size: 15, color: Colors.grey),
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
                  onPressed: _isSaving ? null : () => Navigator.of(context).pop(),
                  style: OutlinedButton.styleFrom(
                    padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                  ),
                  child: const Text('Cancel'),
                ),
                const SizedBox(width: 12),
                ElevatedButton.icon(
                  onPressed: _isSaving ? null : _save,
                  icon: _isSaving
                      ? const SizedBox(
                          width: 14,
                          height: 14,
                          child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                        )
                      : const Icon(LucideIcons.save, size: 15),
                  label: Text(_isSaving ? 'Saving...' : 'Save Lead'),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.primary,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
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
          onChanged: onChanged,
          style: const TextStyle(fontSize: 13.5),
          decoration: InputDecoration(
            hintText: hint,
            hintStyle: TextStyle(
              fontSize: 12.5,
              color: isDark ? Colors.white24 : Colors.grey.shade400,
            ),
            prefixIcon: Icon(icon, size: 16, color: AppColors.primary),
            filled: true,
            fillColor: isDark
                ? Colors.white.withValues(alpha: 0.04)
                : Colors.grey.withValues(alpha: 0.06),
            isDense: true,
            contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(10),
              borderSide: BorderSide(
                color: errorText != null ? AppColors.error : (isDark ? Colors.white10 : Colors.black12),
              ),
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(10),
              borderSide: BorderSide(
                color: errorText != null ? AppColors.error : (isDark ? Colors.white10 : Colors.black12),
              ),
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(10),
              borderSide: const BorderSide(color: AppColors.primary, width: 1.5),
            ),
          ),
        ),
        if (errorText != null) ...[
          const SizedBox(height: 3),
          Text(
            errorText,
            style: const TextStyle(fontSize: 11, color: AppColors.error, fontWeight: FontWeight.w500),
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
            groupValue: _assignmentMode,
            onChanged: (v) => setState(() => _assignmentMode = v!),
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
  late TextEditingController _nameC, _companyNameC, _projectNameC, _phoneC, _emailC, _budgetC, _detailsC;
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

  String _assignmentMode = 'myself';
  bool _showMoreDetails = false;
  bool _isSaving = false;

  final _allStatuses = const ['New', 'Contacted', 'Follow Up', 'Confirmed', 'Lost'];
  final _allPriorities = const ['Low', 'Medium', 'High', 'Urgent'];
  final _temperatures = const ['Hot', 'Warm', 'Cold'];
  final _sources = const ['Website', 'WhatsApp', 'Instagram', 'Facebook', 'Referral', 'Phone Call', 'Walk-in', 'Other'];
  final _requirementTypes = const ['New Project', 'Existing Project', 'Maintenance / Support', 'Upgrade / Modification', 'Consultation', 'Other'];
  final _lostReasons = const ['Budget too high', 'Not interested', 'Went with competitor', 'Project cancelled', 'No response', 'Wrong / incomplete lead', 'Other'];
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
    _budgetC = TextEditingController(text: l.budget > 0 ? l.budget.toStringAsFixed(0) : '');
    _detailsC = TextEditingController(text: l.details.isNotEmpty ? l.details : (l.requirements ?? ''));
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

    if (l.handlerType == 'EMPLOYEE' && l.assignedEmployeeId != null && l.assignedEmployeeId!.isNotEmpty) {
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
    super.dispose();
  }

  Future<void> _save() async {
    if (_nameC.text.trim().isEmpty) return;

    final rawBudget = _budgetC.text.trim().replaceAll(',', '').replaceAll('₹', '');
    final budgetVal = double.tryParse(rawBudget) ?? 0.0;

    final userProfile = ref.read(profileProvider);
    final currentUserName = userProfile.name.isNotEmpty ? userProfile.name : 'Admin';
    final currentUserEmpId = userProfile.employeeId.isNotEmpty ? userProfile.employeeId : userProfile.email;

    final isAssignToMyself = _assignmentMode == 'myself';

    final navigator = Navigator.of(context);
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _isSaving = true);

    try {
      await widget.onSaved({
        'customer_name': _nameC.text.trim(),
        'company_name': _companyNameC.text.trim(),
        'phone': _phoneC.text.trim(),
        'email': _emailC.text.trim(),
        'subject': _projectNameC.text.trim().isNotEmpty ? _projectNameC.text.trim() : 'Project Inquiry',
        'message': _detailsC.text.trim(),
        'status': _status,
        'priority': _priority,
        'temperature': _temperature,
        'budget': budgetVal,
        'source': _source,
        'handler_type': isAssignToMyself ? 'ADMIN' : 'EMPLOYEE',
        'assigned_employee_id': isAssignToMyself ? currentUserEmpId : _assignedEmployeeId,
        'assigned_employee_name': isAssignToMyself ? currentUserName : _assignedEmployeeName,
        'assignment_note': isAssignToMyself ? null : _assignmentNoteC.text.trim(),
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
        SnackBar(content: Text('Error: $e'), backgroundColor: AppColors.error, behavior: SnackBarBehavior.floating),
      );
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final employees = ref.watch(employeesProvider);
    final activeEmployees = employees.where((e) => e.status == 'Active').toList();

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
                    child: const Icon(LucideIcons.edit2, size: 20, color: AppColors.primary),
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
                            color: isDark ? AppColors.textPrimaryDark : AppColors.textPrimaryLight,
                          ),
                        ),
                        Text(
                          'Update contact details, qualification, and stage assignments',
                          style: TextStyle(
                            fontSize: 12,
                            color: isDark ? AppColors.textSecondaryDark : AppColors.textSecondaryLight,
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
                padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 18),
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

                    // Row 4: Status & Priority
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
                          child: AppCompactDropdown<String>(
                            label: 'Priority',
                            value: _priority,
                            items: _allPriorities,
                            isDark: isDark,
                            itemLabel: (p) => p,
                            onChanged: (val) => setState(() => _priority = val),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 14),

                    // Row 5: Temperature & Source
                    Row(
                      children: [
                        Expanded(
                          child: AppCompactDropdown<String>(
                            label: 'Lead Temperature',
                            value: _temperature,
                            items: _temperatures,
                            isDark: isDark,
                            itemLabel: (t) {
                              if (t == 'Hot') return '🔥 Hot';
                              if (t == 'Warm') return '🌤 Warm';
                              return '❄ Cold';
                            },
                            onChanged: (val) => setState(() => _temperature = val),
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
                        color: isDark ? Colors.white.withValues(alpha: 0.03) : Colors.grey.withValues(alpha: 0.04),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: isDark ? Colors.white10 : Colors.black12),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Lead Assignment',
                            style: TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.bold,
                              color: isDark ? AppColors.textSecondaryDark : AppColors.textSecondaryLight,
                            ),
                          ),
                          const SizedBox(height: 8),
                          Row(
                            children: [
                              _assignmentRadio('Handle Myself', 'myself', isDark),
                              const SizedBox(width: 20),
                              _assignmentRadio('Assign to Employee', 'employee', isDark),
                            ],
                          ),
                          if (_assignmentMode == 'employee') ...[
                            const SizedBox(height: 10),
                            AppCompactDropdown<String?>(
                              label: 'Assign to Employee *',
                              value: _assignedEmployeeId,
                              items: activeEmployees.map((e) => e.employeeId).toList(),
                              isDark: isDark,
                              itemLabel: (empId) {
                                final emp = activeEmployees.firstWhere((e) => e.employeeId == empId, orElse: () => activeEmployees.first);
                                return emp.designation.isNotEmpty ? '${emp.name} (${emp.designation})' : emp.name;
                              },
                              onChanged: (val) {
                                final emp = activeEmployees.firstWhere((e) => e.employeeId == val);
                                setState(() {
                                  _assignedEmployeeId = val;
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
                              maxLines: 2,
                            ),
                          ],
                        ],
                      ),
                    ),
                    const SizedBox(height: 14),

                    // Unified Notes
                    _inputField(
                      label: 'Inquiry & Requirement Notes',
                      hint: 'Project scope, client demands, tech preferences...',
                      controller: _detailsC,
                      icon: LucideIcons.alignLeft,
                      isDark: isDark,
                      maxLines: 3,
                    ),
                    const SizedBox(height: 14),

                    // Expandable More Details
                    InkWell(
                      onTap: () => setState(() => _showMoreDetails = !_showMoreDetails),
                      borderRadius: BorderRadius.circular(8),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 6),
                        child: Row(
                          children: [
                            Icon(
                              _showMoreDetails ? LucideIcons.chevronUp : LucideIcons.chevronDown,
                              size: 16,
                              color: AppColors.primary,
                            ),
                            const SizedBox(width: 6),
                            Text(
                              _showMoreDetails ? 'Hide Additional Details' : 'More Details (Requirement Type, Decision Date)',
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
                              onChanged: (val) => setState(() => _requirementType = val),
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
                              onChanged: (val) => setState(() => _preferredContactMethod = val),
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
                        ? const SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                        : const Icon(LucideIcons.check, size: 16),
                    label: const Text('Save Changes'),
                    style: FilledButton.styleFrom(
                      backgroundColor: AppColors.primary,
                      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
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
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.bold,
            color: isDark ? AppColors.textSecondaryDark : AppColors.textSecondaryLight,
          ),
        ),
        const SizedBox(height: 5),
        TextField(
          controller: controller,
          keyboardType: keyboardType,
          maxLines: maxLines,
          style: const TextStyle(fontSize: 13.5),
          decoration: InputDecoration(
            hintText: hint,
            hintStyle: TextStyle(fontSize: 12.5, color: isDark ? Colors.white30 : Colors.grey.shade400),
            prefixIcon: maxLines == 1 ? Icon(icon, size: 16, color: AppColors.primary) : null,
            filled: true,
            fillColor: isDark ? Colors.white.withValues(alpha: 0.04) : Colors.grey.shade50,
            contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(10),
              borderSide: BorderSide(color: isDark ? Colors.white10 : Colors.grey.shade300),
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(10),
              borderSide: BorderSide(color: isDark ? Colors.white10 : Colors.grey.shade300),
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(10),
              borderSide: const BorderSide(color: AppColors.primary, width: 1.5),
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
            groupValue: _assignmentMode,
            onChanged: (v) => setState(() => _assignmentMode = v!),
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
  final bool isDestructive;
  final bool isPrimary;
  final bool isLoading;

  const _ActionButton({
    required this.icon,
    required this.label,
    required this.color,
    this.onTap,
    this.isDestructive = false,
    this.isPrimary = false,
    this.isLoading = false,
  });

  @override
  State<_ActionButton> createState() => _ActionButtonState();
}

class _ActionButtonState extends State<_ActionButton> {
  bool _isHovered = false;

  @override
  Widget build(BuildContext context) {
    final isDisabled = widget.onTap == null && !widget.isLoading;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: widget.isLoading ? null : widget.onTap,
        onHover: (v) { if (!isDisabled) setState(() => _isHovered = v); },
        borderRadius: BorderRadius.circular(12),
        splashColor: widget.color.withValues(alpha: 0.2),
        highlightColor: widget.color.withValues(alpha: 0.1),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          decoration: BoxDecoration(
            color: _isHovered && !isDisabled
                ? widget.color.withValues(alpha: 0.12)
                : Colors.transparent,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: _isHovered && !isDisabled
                  ? widget.color.withValues(alpha: 0.3)
                  : Colors.transparent,
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (widget.isLoading)
                SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: widget.color))
              else if (widget.icon is IconData)
                Icon(widget.icon as IconData, size: 18, color: isDisabled ? Colors.grey : widget.color)
              else
                FaIcon(widget.icon, size: 18, color: isDisabled ? Colors.grey : widget.color),
              const SizedBox(width: 8),
              Text(
                widget.label,
                style: TextStyle(
                  fontWeight: FontWeight.w600,
                  fontSize: 13,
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
