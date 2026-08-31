import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:intl/intl.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../theme/app_colors.dart';
import '../../theme/glass_styles.dart';
import '../../widgets/common/custom_overlay_dropdown.dart';
import '../../providers/inquiry_provider.dart';
import '../../providers/auth_provider.dart';
import '../../models/inquiry_model.dart';
import '../../utils/pdf_generator.dart';

class EmployeeLeadsScreen extends ConsumerStatefulWidget {
  final String? targetId;

  const EmployeeLeadsScreen({super.key, this.targetId});

  @override
  ConsumerState<EmployeeLeadsScreen> createState() => _EmployeeLeadsScreenState();
}

class _EmployeeLeadsScreenState extends ConsumerState<EmployeeLeadsScreen> {
  String _searchQuery = '';
  String _filterStatus = 'All';
  InquiryModel? _selectedLead;

  final _statusColors = <String, Color>{
    'New': const Color(0xFF3B82F6),
    'Contacted': const Color(0xFF0EA5E9),
    'Requirement': const Color(0xFF8B5CF6),
    'Follow-up': const Color(0xFFF59E0B),
    'Follow Up': const Color(0xFFF59E0B),
    'Confirmed': const Color(0xFF10B981),
    'Converted': const Color(0xFF6366F1),
    'Lost': const Color(0xFFEF4444),
  };

  final _priorityColors = <String, Color>{
    'Low': const Color(0xFF10B981),
    'Medium': const Color(0xFFF59E0B),
    'High': const Color(0xFFEF4444),
  };

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final leadsState = ref.watch(leadsProvider);
    final currentUser = ref.watch(currentUserProvider).asData?.value;
    final empId = currentUser?.employeeId;

    // Filter leads assigned to logged-in employee
    final myLeads = leadsState.leads.where((l) {
      if (!l.isVisibleToEmployee) return false;
      if (empId != null && empId.isNotEmpty) {
        return l.assignedEmployeeId == empId || (currentUser?.name != null && l.assignedEmployeeName == currentUser!.name);
      }
      return l.handlerType == 'EMPLOYEE' && l.assignedEmployeeId != null && l.assignedEmployeeId!.isNotEmpty;
    }).toList();

    // Filter by search & status
    final filteredLeads = myLeads.where((l) {
      final matchesSearch = _searchQuery.isEmpty ||
          l.clientName.toLowerCase().contains(_searchQuery.toLowerCase()) ||
          l.companyName.toLowerCase().contains(_searchQuery.toLowerCase()) ||
          l.projectName.toLowerCase().contains(_searchQuery.toLowerCase()) ||
          l.clientPhone.contains(_searchQuery);
      
      final matchesStatus = _filterStatus == 'All' || 
          l.status.toLowerCase() == _filterStatus.toLowerCase();

      return matchesSearch && matchesStatus;
    }).toList();

    return Scaffold(
      backgroundColor: isDark ? AppColors.backgroundDark : AppColors.backgroundLight,
      body: Row(
        children: [
          // ─── LEADS LIST VIEW ──────────────────────────────────────
          Expanded(
            flex: _selectedLead != null ? 5 : 12,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Top Header Bar
                Container(
                  padding: const EdgeInsets.all(20),
                  decoration: BoxDecoration(
                    color: isDark ? AppColors.surfaceDark : Colors.white,
                    border: Border(
                      bottom: BorderSide(
                        color: isDark ? Colors.white12 : Colors.black12,
                      ),
                    ),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Icon(LucideIcons.headset, color: AppColors.primary, size: 24),
                          const SizedBox(width: 12),
                          Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'My Leads Workspace',
                                style: TextStyle(
                                  fontSize: 20,
                                  fontWeight: FontWeight.bold,
                                  color: isDark ? Colors.white : AppColors.textPrimaryLight,
                                ),
                              ),
                              Text(
                                '${myLeads.length} leads assigned to you',
                                style: TextStyle(
                                  fontSize: 12,
                                  color: isDark ? AppColors.textSecondaryDark : AppColors.textSecondaryLight,
                                ),
                              ),
                            ],
                          ),
                          const Spacer(),
                          IconButton(
                            icon: const Icon(LucideIcons.refreshCw, size: 18),
                            onPressed: () => ref.read(leadsProvider.notifier).refresh(),
                            tooltip: 'Refresh Leads',
                          ),
                        ],
                      ),
                      const SizedBox(height: 16),
                      // Search & Status Filters
                      Row(
                        children: [
                          Expanded(
                            child: TextField(
                              onChanged: (val) => setState(() => _searchQuery = val),
                              decoration: InputDecoration(
                                hintText: 'Search customer, company, phone...',
                                prefixIcon: const Icon(LucideIcons.search, size: 18),
                                isDense: true,
                                border: OutlineInputBorder(
                                  borderRadius: BorderRadius.circular(12),
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(width: 12),
                          SizedBox(
                            width: 140,
                            child: CustomOverlayDropdown<String>(
                              label: 'Status',
                              value: _filterStatus,
                              items: const ['All', 'New', 'Contacted', 'Requirement', 'Follow-up', 'Confirmed', 'Lost'],
                              itemLabel: (s) => s,
                              showBorder: false,
                              isDark: Theme.of(context).brightness == Brightness.dark,
                              onChanged: (val) {
                                setState(() => _filterStatus = val);
                              },
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),

                // Leads List
                Expanded(
                  child: leadsState.isLoading
                      ? const Center(child: CircularProgressIndicator())
                      : filteredLeads.isEmpty
                          ? Center(
                              child: Column(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  Icon(LucideIcons.inbox, size: 48, color: Colors.grey.shade400),
                                  const SizedBox(height: 12),
                                  Text(
                                    'No assigned leads found',
                                    style: TextStyle(
                                      color: isDark ? AppColors.textSecondaryDark : AppColors.textSecondaryLight,
                                    ),
                                  ),
                                ],
                              ),
                            )
                          : ListView.builder(
                              itemCount: filteredLeads.length,
                              padding: const EdgeInsets.all(16),
                              itemBuilder: (context, index) {
                                final lead = filteredLeads[index];
                                final isSelected = _selectedLead?.id == lead.id;
                                final statusColor = _statusColors[lead.status] ?? AppColors.primary;
                                final priorityColor = _priorityColors[lead.priority] ?? Colors.amber;

                                return Padding(
                                  padding: const EdgeInsets.only(bottom: 12),
                                  child: Material(
                                    color: isDark ? AppColors.surfaceDark : Colors.white,
                                    borderRadius: BorderRadius.circular(16),
                                    elevation: isSelected ? 3 : 1,
                                    child: InkWell(
                                      borderRadius: BorderRadius.circular(16),
                                      onTap: () {
                                        setState(() => _selectedLead = lead);
                                        ref.read(leadsProvider.notifier).loadFollowUps(lead.id);
                                      },
                                      child: Container(
                                        padding: const EdgeInsets.all(16),
                                        decoration: BoxDecoration(
                                          borderRadius: BorderRadius.circular(16),
                                          border: Border.all(
                                            color: isSelected
                                                ? AppColors.primary
                                                : (isDark ? Colors.white10 : Colors.black.withValues(alpha: 0.05)),
                                            width: isSelected ? 2 : 1,
                                          ),
                                        ),
                                        child: Row(
                                          crossAxisAlignment: CrossAxisAlignment.start,
                                          children: [
                                            CircleAvatar(
                                              radius: 22,
                                              backgroundColor: AppColors.primary.withValues(alpha: 0.15),
                                              child: Text(
                                                lead.initials,
                                                style: const TextStyle(
                                                  fontWeight: FontWeight.bold,
                                                  color: AppColors.primary,
                                                ),
                                              ),
                                            ),
                                            const SizedBox(width: 14),
                                            Expanded(
                                              child: Column(
                                                crossAxisAlignment: CrossAxisAlignment.start,
                                                children: [
                                                  Row(
                                                    children: [
                                                      Expanded(
                                                        child: Text(
                                                          lead.clientName,
                                                          style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
                                                          overflow: TextOverflow.ellipsis,
                                                        ),
                                                      ),
                                                      if (lead.companyName.isNotEmpty) ...[
                                                        const SizedBox(width: 6),
                                                        Text(
                                                          '(${lead.companyName})',
                                                          style: TextStyle(
                                                            fontSize: 13,
                                                            color: isDark ? Colors.grey.shade400 : Colors.grey.shade600,
                                                          ),
                                                          overflow: TextOverflow.ellipsis,
                                                        ),
                                                      ],
                                                      const SizedBox(width: 8),
                                                      Container(
                                                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                                                        decoration: BoxDecoration(
                                                          color: statusColor.withValues(alpha: 0.12),
                                                          borderRadius: BorderRadius.circular(20),
                                                          border: Border.all(color: statusColor.withValues(alpha: 0.4)),
                                                        ),
                                                        child: Text(
                                                          lead.status,
                                                          style: TextStyle(
                                                            fontSize: 11,
                                                            fontWeight: FontWeight.bold,
                                                            color: statusColor,
                                                          ),
                                                        ),
                                                      ),
                                                    ],
                                                  ),
                                                  const SizedBox(height: 6),
                                                  if (lead.projectName.isNotEmpty)
                                                    Text(
                                                      'Project: ${lead.projectName}',
                                                      style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13),
                                                    ),
                                                  if (lead.requirements != null && lead.requirements!.isNotEmpty)
                                                    Text(
                                                      'Req: ${lead.requirements}',
                                                      maxLines: 2,
                                                      overflow: TextOverflow.ellipsis,
                                                      style: TextStyle(fontSize: 12, color: Colors.grey.shade500),
                                                    ),
                                                  const SizedBox(height: 8),
                                                  Row(
                                                    children: [
                                                      Icon(LucideIcons.phone, size: 13, color: Colors.grey.shade500),
                                                      const SizedBox(width: 4),
                                                      Text(lead.clientPhone, style: const TextStyle(fontSize: 12)),
                                                      const SizedBox(width: 16),
                                                      Icon(LucideIcons.flag, size: 13, color: priorityColor),
                                                      const SizedBox(width: 4),
                                                      Text(
                                                        '${lead.priority} Priority',
                                                        style: TextStyle(fontSize: 12, color: priorityColor, fontWeight: FontWeight.w600),
                                                      ),
                                                      const Spacer(),
                                                      if (lead.nextFollowup != null)
                                                        Text(
                                                          'Next: ${DateFormat('dd MMM').format(lead.nextFollowup!)}',
                                                          style: const TextStyle(fontSize: 11, color: AppColors.primary),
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
                                  ),
                                );
                              },
                            ),
                ),
              ],
            ),
          ),

          // ─── LEAD DETAIL WORKSPACE PANEL ─────────────────────────
          if (_selectedLead != null)
            Expanded(
              flex: 7,
              child: Container(
                decoration: BoxDecoration(
                  color: isDark ? AppColors.surfaceDark : Colors.white,
                  border: Border(
                    left: BorderSide(
                      color: isDark ? Colors.white12 : Colors.black12,
                    ),
                  ),
                ),
                child: _buildLeadDetailWorkspace(context, _selectedLead!, isDark),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildLeadDetailWorkspace(BuildContext context, InquiryModel lead, bool isDark) {
    final statusColor = _statusColors[lead.status] ?? AppColors.primary;

    return Column(
      children: [
        // Workspace Header
        Container(
          padding: const EdgeInsets.all(20),
          color: isDark ? Colors.black12 : Colors.grey.shade50,
          child: Row(
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'LD-${int.tryParse(lead.id) != null ? int.parse(lead.id).toString().padLeft(4, '0') : lead.id}',
                    style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: AppColors.primary),
                  ),
                  Text(
                    lead.clientName,
                    style: const TextStyle(fontSize: 22, fontWeight: FontWeight.bold),
                  ),
                  if (lead.companyName.isNotEmpty)
                    Text(lead.companyName, style: TextStyle(color: Colors.grey.shade500, fontSize: 13)),
                ],
              ),
              const Spacer(),
              IconButton(
                icon: const Icon(LucideIcons.x, size: 20),
                onPressed: () => setState(() => _selectedLead = null),
                tooltip: 'Close Workspace',
              ),
            ],
          ),
        ),

        Expanded(
          child: ListView(
            padding: const EdgeInsets.all(20),
            children: [
              // Lifecycle Status Timeline
              _buildLifecycleTimeline(lead.status, isDark),
              const SizedBox(height: 20),

              // Action Buttons
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  ElevatedButton.icon(
                    onPressed: () => _showStatusUpdateDialog(lead),
                    icon: const Icon(LucideIcons.refreshCw, size: 16),
                    label: Text('Status: ${lead.status}'),
                    style: ElevatedButton.styleFrom(backgroundColor: statusColor, foregroundColor: Colors.white),
                  ),
                  OutlinedButton.icon(
                    onPressed: () => _showAddFollowUpDialog(lead),
                    icon: const Icon(LucideIcons.calendarPlus, size: 16),
                    label: const Text('Add Follow-up'),
                  ),
                  OutlinedButton.icon(
                    onPressed: () async {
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
                      }
                    },
                    icon: const Icon(LucideIcons.fileDown, size: 16),
                    label: const Text('Requirement PDF'),
                  ),
                ],
              ),
              const SizedBox(height: 24),

              // Details Grid Card (Sanitized Work Order Details)
              Card(
                elevation: 0,
                color: isDark ? Colors.white.withValues(alpha: 0.05) : Colors.grey.shade100,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text('Work Order Details', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
                      const SizedBox(height: 12),
                      _detailRow('Reference', 'LD-${int.tryParse(lead.id) != null ? int.parse(lead.id).toString().padLeft(4, '0') : lead.id}', LucideIcons.hash),
                      _detailRow('Project Name', lead.projectName.isNotEmpty ? lead.projectName : 'General Project', LucideIcons.folder),
                      _detailRow('Priority', lead.priority, LucideIcons.flag),
                      _detailRow('Status', lead.status, LucideIcons.activity),
                      if (lead.expectedDelivery != null)
                        _detailRow('Target Delivery', DateFormat('dd MMM yyyy').format(lead.expectedDelivery!), LucideIcons.calendar),
                      if (lead.nextFollowup != null)
                        _detailRow('Next Follow-up', DateFormat('dd MMM yyyy, hh:mm a').format(lead.nextFollowup!), LucideIcons.calendarClock),
                      if (lead.assignmentNote != null && lead.assignmentNote!.isNotEmpty)
                        _detailRow('Instruction', lead.assignmentNote!, LucideIcons.stickyNote),
                      _detailRow('Assigned Date', DateFormat('dd MMM yyyy').format(lead.createdAt), LucideIcons.clock),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 20),

              // Requirement Summary
              Card(
                elevation: 0,
                color: isDark ? Colors.white.withValues(alpha: 0.05) : Colors.grey.shade100,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          const Text('Requirement Summary', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
                          IconButton(
                            icon: const Icon(LucideIcons.edit2, size: 16),
                            onPressed: () => _showEditRequirementDialog(lead),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      Text(
                        (lead.requirements != null && lead.requirements!.isNotEmpty)
                            ? lead.requirements!
                            : 'No requirement uploaded yet.',
                        style: TextStyle(color: isDark ? Colors.grey.shade300 : Colors.grey.shade800),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 20),

              // Follow-up History
              Card(
                elevation: 0,
                color: isDark ? Colors.white.withValues(alpha: 0.05) : Colors.grey.shade100,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text('Follow-up History', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
                      const SizedBox(height: 12),
                      if (lead.followUps.isEmpty)
                        const Text('No follow-up notes recorded yet.', style: TextStyle(fontSize: 13, color: Colors.grey))
                      else
                        ...lead.followUps.map((f) => Container(
                              margin: const EdgeInsets.only(bottom: 8),
                              padding: const EdgeInsets.all(10),
                              decoration: BoxDecoration(
                                color: isDark ? Colors.black26 : Colors.white,
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                    children: [
                                      Text(
                                        f.followupType,
                                        style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12, color: AppColors.primary),
                                      ),
                                      Text(
                                        DateFormat('dd MMM, hh:mm a').format(f.createdAt),
                                        style: const TextStyle(fontSize: 11, color: Colors.grey),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 4),
                                  Text(f.note, style: const TextStyle(fontSize: 13)),
                                ],
                              ),
                            )),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildLifecycleTimeline(String currentStatus, bool isDark) {
    final stages = ['New', 'Contacted', 'Requirement', 'Follow-up', 'Confirmed', 'Converted'];
    final currentIdx = stages.indexWhere((s) => s.toLowerCase() == currentStatus.toLowerCase());

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: isDark ? Colors.white.withValues(alpha: 0.05) : Colors.blue.shade50.withValues(alpha: 0.5),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('Lifecycle Stage', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
          const SizedBox(height: 12),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: stages.asMap().entries.map((entry) {
                final idx = entry.key;
                final stage = entry.value;
                final isReached = currentIdx >= idx;
                final isCurrent = currentIdx == idx;

                return Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                      decoration: BoxDecoration(
                        color: isCurrent
                            ? AppColors.primary
                            : (isReached ? AppColors.primary.withValues(alpha: 0.2) : Colors.grey.withValues(alpha: 0.2)),
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: Text(
                        stage,
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: isCurrent ? FontWeight.bold : FontWeight.normal,
                          color: isCurrent ? Colors.white : (isReached ? AppColors.primary : Colors.grey),
                        ),
                      ),
                    ),
                    if (idx < stages.length - 1)
                      Container(
                        width: 20,
                        height: 2,
                        color: isReached ? AppColors.primary : Colors.grey.shade400,
                      ),
                  ],
                );
              }).toList(),
            ),
          ),
        ],
      ),
    );
  }

  Widget _detailRow(String label, String value, IconData icon) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        children: [
          Icon(icon, size: 16, color: AppColors.primary),
          const SizedBox(width: 10),
          Text(label, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13)),
          const Spacer(),
          Text(value, style: const TextStyle(fontSize: 13)),
        ],
      ),
    );
  }

  void _showStatusUpdateDialog(InquiryModel lead) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Update Lead Status'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: ['New', 'Contacted', 'Requirement', 'Follow-up', 'Confirmed', 'Lost']
              .map((st) => ListTile(
                    title: Text(st),
                    trailing: lead.status == st ? const Icon(Icons.check, color: AppColors.primary) : null,
                    onTap: () async {
                      Navigator.pop(ctx);
                      final updated = await ref.read(leadsProvider.notifier).updateStatus(lead.id, st);
                      setState(() => _selectedLead = updated);
                    },
                  ))
              .toList(),
        ),
      ),
    );
  }

  void _showAddFollowUpDialog(InquiryModel lead) {
    final noteCtrl = TextEditingController();
    String followupType = 'Call';
    DateTime selectedDate = DateTime.now().add(const Duration(days: 1));

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Add Follow-up'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: noteCtrl,
              decoration: const InputDecoration(labelText: 'Follow-up Notes'),
              maxLines: 3,
            ),
            const SizedBox(height: 12),
            StatefulBuilder(
              builder: (ctx, setStateDialog) => CustomOverlayDropdown<String>(
                label: 'Type',
                value: followupType,
                items: const ['Call', 'WhatsApp', 'Email', 'Meeting', 'Other'],
                itemLabel: (t) => t,
                isDark: Theme.of(context).brightness == Brightness.dark,
                onChanged: (val) {
                  setStateDialog(() => followupType = val);
                },
              ),
            ),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          ElevatedButton(
            onPressed: () async {
              if (noteCtrl.text.trim().isEmpty) return;
              Navigator.pop(ctx);
              await ref.read(leadsProvider.notifier).addFollowUp(
                lead.id,
                noteCtrl.text.trim(),
                followupDate: selectedDate,
                followupType: followupType,
              );
              final updatedList = ref.read(leadsProvider).leads;
              setState(() {
                _selectedLead = updatedList.firstWhere((l) => l.id == lead.id, orElse: () => lead);
              });
            },
            child: const Text('Save'),
          ),
        ],
      ),
    );
  }

  void _showEditRequirementDialog(InquiryModel lead) {
    final reqCtrl = TextEditingController(text: lead.requirements ?? '');
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Update Requirement Summary'),
        content: TextField(
          controller: reqCtrl,
          decoration: const InputDecoration(labelText: 'Requirement Details'),
          maxLines: 5,
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          ElevatedButton(
            onPressed: () async {
              Navigator.pop(ctx);
              final updated = await ref.read(leadsProvider.notifier).updateLead(lead.id, {
                'requirements': reqCtrl.text.trim(),
                'status': lead.status == 'New' ? 'Requirement' : lead.status,
              });
              setState(() => _selectedLead = updated);
            },
            child: const Text('Update'),
          ),
        ],
      ),
    );
  }
}
