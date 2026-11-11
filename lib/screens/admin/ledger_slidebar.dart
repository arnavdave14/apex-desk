import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:font_awesome_flutter/font_awesome_flutter.dart';
import 'package:intl/intl.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../models/ledger_models.dart';
import '../../providers/ledger_provider.dart';
import '../../providers/settings_provider.dart';
import '../../services/whatsapp_template_service.dart';
import '../../widgets/common/apex_action_menu.dart';

// ─── Colour constants (keep in sync with AppColors if you prefer)-----------------------
const _kGreen = Color(0xFF16A34A);
const _kRed = Color(0xFFDC2626);
const _kGrey = Color(0xFF94A3B8);
const _kBorder = Color(0xFFE2E8F0);
const _kBorderDark = Color(0xFF1E293B);

class LedgerSlidebar extends ConsumerStatefulWidget {
  final VoidCallback onClose;
  final bool openAddParty;
  const LedgerSlidebar({super.key, required this.onClose, this.openAddParty = false});

  @override
  ConsumerState<LedgerSlidebar> createState() => _LedgerSlidebarState();
}

class _LedgerSlidebarState extends ConsumerState<LedgerSlidebar> {
  Party? _selectedParty;
  final TextEditingController _searchController = TextEditingController();
  String _searchQuery = '';
  int _filterIndex = 0; // 0: All, 1: Remaining, 2: Settled

  @override
  void initState() {
    super.initState();
    if (widget.openAddParty) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _addPartyModal();
      });
    }
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _deleteParty(Party party) async {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: isDark ? const Color(0xFF1E293B) : Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: const Text('Delete Party?', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
        content: Text(
          'Are you sure you want to delete ${party.name} and all associated transactions? This cannot be undone.',
          style: TextStyle(fontSize: 13, color: isDark ? Colors.white70 : const Color(0xFF334155)),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: FilledButton.styleFrom(
              backgroundColor: _kRed,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
            ),
            child: const Text('Delete', style: TextStyle(color: Colors.white)),
          ),
        ],
      ),
    );

    if (confirm == true) {
      try {
        await LedgerApi.deleteParty(party.id);
        ref.invalidate(partiesProvider);
        if (_selectedParty?.id == party.id) {
          setState(() => _selectedParty = null);
        }
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(SnackBar(
            content: Text('Party deleted successfully'),
            behavior: SnackBarBehavior.floating,
            backgroundColor: _kGreen,
          ));
        }
      } catch (e) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(SnackBar(
            content: Text('Failed to delete party: $e'),
            behavior: SnackBarBehavior.floating,
            backgroundColor: _kRed,
          ));
        }
      }
    }
  }

  void _addPartyModal() {
    final nameCtrl = TextEditingController();
    final phoneCtrl = TextEditingController();
    final isDark = Theme.of(context).brightness == Brightness.dark;
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: isDark ? const Color(0xFF1E293B) : Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: const Text('Add New Party', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            _StyledField(controller: nameCtrl, label: 'Party Name', icon: Icons.person_outline, isDark: isDark),
            const SizedBox(height: 10),
            _StyledField(controller: phoneCtrl, label: 'Phone (Optional)', icon: Icons.phone_outlined, isDark: isDark, keyboardType: TextInputType.phone),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          FilledButton(
            style: FilledButton.styleFrom(shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8))),
            onPressed: () async {
              if (nameCtrl.text.trim().isNotEmpty) {
                await LedgerApi.createParty(nameCtrl.text.trim(), phoneCtrl.text.trim());
                ref.invalidate(partiesProvider);
                if (ctx.mounted) Navigator.pop(ctx);
              }
            },
            child: const Text('Save'),
          ),
        ],
      ),
    );
  }

  void _editPartyModal(Party party) {
    final nameCtrl = TextEditingController(text: party.name);
    final phoneCtrl = TextEditingController(text: party.phone ?? '');
    final isDark = Theme.of(context).brightness == Brightness.dark;
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: isDark ? const Color(0xFF1E293B) : Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: const Text('Edit Party', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            _StyledField(controller: nameCtrl, label: 'Party Name', icon: Icons.person_outline, isDark: isDark),
            const SizedBox(height: 10),
            _StyledField(controller: phoneCtrl, label: 'Phone (Optional)', icon: Icons.phone_outlined, isDark: isDark, keyboardType: TextInputType.phone),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          FilledButton(
            style: FilledButton.styleFrom(shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8))),
            onPressed: () async {
              if (nameCtrl.text.trim().isNotEmpty) {
                await LedgerApi.updateParty(party.id, nameCtrl.text.trim(), phoneCtrl.text.trim());
                ref.invalidate(partiesProvider);
                if (ctx.mounted) Navigator.pop(ctx);
              }
            },
            child: const Text('Save'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: [
        // Backdrop Blur
        GestureDetector(
          onTap: widget.onClose,
          child: BackdropFilter(
            filter: ImageFilter.blur(sigmaX: 4.0, sigmaY: 4.0),
            child: Container(color: Colors.black.withValues(alpha: 0.2)),
          ),
        ),
        // Slidebar
        Align(
          alignment: Alignment.centerRight,
          child: Material(
            color: Colors.transparent,
            child: Container(
              width: MediaQuery.of(context).size.width * 0.45,
              height: double.infinity,
              decoration: BoxDecoration(
                color: Theme.of(context).scaffoldBackgroundColor.withValues(alpha: 0.97),
                boxShadow: [BoxShadow(color: Colors.black26, blurRadius: 24)],
              ),
              child: AnimatedSwitcher(
                duration: const Duration(milliseconds: 280),
                transitionBuilder: (child, animation) => SlideTransition(
                  position: Tween<Offset>(begin: const Offset(1, 0), end: Offset.zero).animate(animation),
                  child: child,
                ),
                child: _selectedParty == null
                    ? _buildPartiesList()
                    : _PartyDetailView(
                        key: ValueKey(_selectedParty!.id),
                        party: _selectedParty!,
                        onBack: () => setState(() => _selectedParty = null),
                      ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildPartiesList() {
    final partiesAsync = ref.watch(partiesProvider);
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Column(
      key: const ValueKey('list'),
      children: [
        // ── Header ──────────────────────────────────────────────────────────
        Container(
          padding: const EdgeInsets.fromLTRB(18, 16, 12, 14),
          decoration: BoxDecoration(
            border: Border(bottom: BorderSide(color: isDark ? _kBorderDark : _kBorder)),
          ),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Customer Ledger',
                      style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700,
                        color: isDark ? Colors.white : const Color(0xFF0F172A))),
                    const SizedBox(height: 2),
                    Text('Manage parties & weighbridge khata',
                      style: TextStyle(fontSize: 11, color: isDark ? _kGrey : const Color(0xFF64748B))),
                  ],
                ),
              ),
              _OutlinedIconBtn(
                icon: Icons.person_add_outlined,
                label: 'Add Party',
                onTap: _addPartyModal,
                isDark: isDark,
              ),
              const SizedBox(width: 4),
              IconButton(
                icon: Icon(Icons.close, size: 18, color: isDark ? _kGrey : const Color(0xFF64748B)),
                onPressed: widget.onClose,
                splashRadius: 18,
              ),
            ],
          ),
        ),
        // ── Party list & Overview ───────────────────────────────────────────
        Expanded(
          child: partiesAsync.when(
            loading: () => const Center(child: CircularProgressIndicator()),
            error: (err, _) => Center(child: Text('Error: $err')),
            data: (parties) {
              if (parties.isEmpty) {
                return Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.people_outline, size: 48, color: isDark ? _kGrey : const Color(0xFFCBD5E1)),
                      const SizedBox(height: 10),
                      Text('No parties yet', style: TextStyle(color: isDark ? _kGrey : const Color(0xFF64748B), fontSize: 13)),
                      const SizedBox(height: 6),
                      TextButton.icon(
                        onPressed: _addPartyModal,
                        icon: const Icon(Icons.add, size: 14),
                        label: const Text('Add your first party', style: TextStyle(fontSize: 12)),
                      ),
                    ],
                  ),
                );
              }

              final totalRemaining = parties.fold<double>(0.0, (sum, p) => sum + (p.balance > 0 ? p.balance : 0.0));
              final totalAdvance = parties.fold<double>(0.0, (sum, p) => sum + (p.balance < 0 ? p.balance.abs() : 0.0));
              final remainingCount = parties.where((p) => p.balance > 0).length;
              final settledCount = parties.where((p) => p.balance == 0).length;

              final filtered = parties.where((p) {
                final matchesSearch = _searchQuery.isEmpty ||
                    p.name.toLowerCase().contains(_searchQuery.toLowerCase()) ||
                    (p.phone != null && p.phone!.contains(_searchQuery));
                if (!matchesSearch) return false;

                if (_filterIndex == 1) return p.balance > 0;
                if (_filterIndex == 2) return p.balance == 0;
                return true;
              }).toList();

              return Column(
                children: [
                  // ── Top Summary Banner ────────────────────────────────────
                  Container(
                    margin: const EdgeInsets.fromLTRB(14, 12, 14, 8),
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        colors: isDark
                            ? [const Color(0xFF1E293B), const Color(0xFF0F172A)]
                            : [const Color(0xFFF0FDF4), const Color(0xFFF8FAFC)],
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                      ),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: isDark ? Colors.white12 : const Color(0xFFBBF7D0),
                      ),
                    ),
                    child: Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.all(8),
                          decoration: BoxDecoration(
                            color: _kGreen.withValues(alpha: 0.12),
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: const Icon(Icons.account_balance_wallet_outlined, color: _kGreen, size: 22),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'TOTAL MARKET REMAINING (कुल बाक़ी)',
                                style: TextStyle(
                                  fontSize: 10,
                                  fontWeight: FontWeight.w700,
                                  letterSpacing: 0.5,
                                  color: isDark ? _kGrey : const Color(0xFF15803D),
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                '₹${totalRemaining.toStringAsFixed(2)}',
                                style: TextStyle(
                                  fontSize: 18,
                                  fontWeight: FontWeight.w800,
                                  color: isDark ? Colors.white : const Color(0xFF15803D),
                                ),
                              ),
                            ],
                          ),
                        ),
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: [
                            Text(
                              '$remainingCount Pending / $settledCount Settled',
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w600,
                                color: isDark ? _kGrey : const Color(0xFF475569),
                              ),
                            ),
                            if (totalAdvance > 0) ...[
                              const SizedBox(height: 2),
                              Text(
                                'Adv: ₹${totalAdvance.toStringAsFixed(2)}',
                                style: const TextStyle(fontSize: 10, color: _kRed, fontWeight: FontWeight.w600),
                              ),
                            ],
                          ],
                        ),
                      ],
                    ),
                  ),

                  // ── Search & Filter Bar ───────────────────────────────────
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                    child: Column(
                      children: [
                        SizedBox(
                          height: 38,
                          child: TextField(
                            controller: _searchController,
                            onChanged: (val) => setState(() => _searchQuery = val.trim()),
                            style: TextStyle(fontSize: 12, color: isDark ? Colors.white : const Color(0xFF0F172A)),
                            decoration: InputDecoration(
                              hintText: 'Search party name or phone...',
                              hintStyle: TextStyle(fontSize: 12, color: isDark ? _kGrey : const Color(0xFF94A3B8)),
                              prefixIcon: Icon(Icons.search, size: 16, color: isDark ? _kGrey : const Color(0xFF94A3B8)),
                              suffixIcon: _searchQuery.isNotEmpty
                                  ? IconButton(
                                      icon: const Icon(Icons.clear, size: 14),
                                      onPressed: () {
                                        _searchController.clear();
                                        setState(() => _searchQuery = '');
                                      },
                                    )
                                  : null,
                              contentPadding: const EdgeInsets.symmetric(vertical: 8, horizontal: 10),
                              filled: true,
                              fillColor: isDark ? const Color(0xFF1E293B) : const Color(0xFFF1F5F9),
                              border: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(8),
                                borderSide: BorderSide.none,
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(height: 8),
                        Row(
                          children: [
                            _buildFilterChip(0, 'All (${parties.length})', isDark),
                            const SizedBox(width: 6),
                            _buildFilterChip(1, 'Remaining ($remainingCount)', isDark, color: _kGreen),
                            const SizedBox(width: 6),
                            _buildFilterChip(2, 'Settled ($settledCount)', isDark),
                          ],
                        ),
                      ],
                    ),
                  ),

                  const SizedBox(height: 4),
                  Divider(height: 1, color: isDark ? _kBorderDark : _kBorder),

                  // ── Parties List ───────────────────────────────────────────
                  Expanded(
                    child: filtered.isEmpty
                        ? Center(
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(Icons.search_off_rounded, size: 36, color: isDark ? _kGrey : const Color(0xFFCBD5E1)),
                                const SizedBox(height: 8),
                                Text('No matching parties found',
                                  style: TextStyle(fontSize: 12, color: isDark ? _kGrey : const Color(0xFF64748B))),
                                if (_searchQuery.isNotEmpty || _filterIndex != 0)
                                  TextButton(
                                    onPressed: () {
                                      _searchController.clear();
                                      setState(() {
                                        _searchQuery = '';
                                        _filterIndex = 0;
                                      });
                                    },
                                    child: const Text('Reset filters', style: TextStyle(fontSize: 11)),
                                  ),
                              ],
                            ),
                          )
                        : ListView.separated(
                            padding: const EdgeInsets.symmetric(vertical: 4),
                            itemCount: filtered.length,
                            separatorBuilder: (_, __) => Divider(
                              height: 1, indent: 16, endIndent: 16,
                              color: isDark ? _kBorderDark : _kBorder,
                            ),
                            itemBuilder: (ctx, i) {
                              final party = filtered[i];
                              final isPositive = party.balance >= 0;
                              final balColor = party.balance == 0 ? _kGrey : (isPositive ? _kGreen : _kRed);
                              final initials = party.name.trim().isEmpty ? '?' : party.name.trim()[0].toUpperCase();

                              return InkWell(
                                onTap: () => setState(() => _selectedParty = party),
                                child: Padding(
                                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                                  child: Row(
                                    children: [
                                      // Avatar
                                      CircleAvatar(
                                        radius: 19,
                                        backgroundColor: balColor.withValues(alpha: 0.12),
                                        child: Text(initials,
                                          style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: balColor)),
                                      ),
                                      const SizedBox(width: 12),
                                      // Name & phone
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment: CrossAxisAlignment.start,
                                          children: [
                                            Text(party.name,
                                              style: TextStyle(fontWeight: FontWeight.w600, fontSize: 13,
                                                color: isDark ? Colors.white : const Color(0xFF0F172A))),
                                            if (party.phone != null && party.phone!.isNotEmpty)
                                              Text(party.phone!,
                                                style: TextStyle(fontSize: 11, color: isDark ? _kGrey : const Color(0xFF64748B))),
                                          ],
                                        ),
                                      ),
                                      // Balance + badge
                                      Column(
                                        crossAxisAlignment: CrossAxisAlignment.end,
                                        children: [
                                          Text('₹${party.balance.abs().toStringAsFixed(2)}',
                                            style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: balColor)),
                                          Container(
                                            margin: const EdgeInsets.only(top: 2),
                                            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                            decoration: BoxDecoration(
                                              color: balColor.withValues(alpha: 0.1),
                                              borderRadius: BorderRadius.circular(20),
                                            ),
                                            child: Text(
                                              party.balance == 0 ? 'Settled' : (isPositive ? 'Remaining' : 'Advance'),
                                              style: TextStyle(fontSize: 9, fontWeight: FontWeight.w600, color: balColor),
                                            ),
                                          ),
                                        ],
                                      ),
                                      const SizedBox(width: 8),

                                      // 1-Click WhatsApp reminder button
                                      if (party.balance > 0)
                                        Tooltip(
                                          message: 'Send WhatsApp Reminder',
                                          child: InkWell(
                                            borderRadius: BorderRadius.circular(20),
                                            onTap: () => sendWhatsAppReminderHelper(
                                              context: context,
                                              ref: ref,
                                              party: party,
                                            ),
                                            child: Container(
                                              padding: const EdgeInsets.all(7),
                                              decoration: BoxDecoration(
                                                color: const Color(0xFF25D366).withValues(alpha: 0.12),
                                                shape: BoxShape.circle,
                                              ),
                                              child: const FaIcon(
                                                FontAwesomeIcons.whatsapp,
                                                size: 15,
                                                color: Color(0xFF25D366),
                                              ),
                                            ),
                                          ),
                                        ),
                                      const SizedBox(width: 4),
                                      Tooltip(
                                        message: 'Edit Party',
                                        child: InkWell(
                                          borderRadius: BorderRadius.circular(20),
                                          onTap: () => _editPartyModal(party),
                                          child: Container(
                                            padding: const EdgeInsets.all(7),
                                            decoration: BoxDecoration(
                                              color: (isDark ? Colors.white : Colors.black).withValues(alpha: 0.05),
                                              shape: BoxShape.circle,
                                            ),
                                            child: Icon(
                                              LucideIcons.edit2,
                                              size: 15,
                                              color: isDark ? Colors.white70 : Colors.black87,
                                            ),
                                          ),
                                        ),
                                      ),
                                      const SizedBox(width: 4),
                                      Tooltip(
                                        message: 'Delete Party',
                                        child: InkWell(
                                          borderRadius: BorderRadius.circular(20),
                                          onTap: () => _deleteParty(party),
                                          child: Container(
                                            padding: const EdgeInsets.all(7),
                                            decoration: BoxDecoration(
                                              color: _kRed.withValues(alpha: 0.12),
                                              shape: BoxShape.circle,
                                            ),
                                            child: const Icon(
                                              LucideIcons.trash2,
                                              size: 15,
                                              color: _kRed,
                                            ),
                                          ),
                                        ),
                                      ),
                                      const SizedBox(width: 4),
                                      Icon(Icons.chevron_right, size: 16, color: isDark ? _kGrey : const Color(0xFFCBD5E1)),
                                    ],
                                  ),
                                ),
                              );
                            },
                          ),
                  ),
                ],
              );
            },
          ),
        ),
      ],
    );
  }

  Widget _buildFilterChip(int index, String label, bool isDark, {Color? color}) {
    final isSelected = _filterIndex == index;
    return InkWell(
      onTap: () => setState(() => _filterIndex = index),
      borderRadius: BorderRadius.circular(20),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 140),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        decoration: BoxDecoration(
          color: isSelected
              ? (color ?? (isDark ? Colors.white : const Color(0xFF0F172A)))
              : (isDark ? const Color(0xFF1E293B) : const Color(0xFFF1F5F9)),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: isSelected
                ? Colors.transparent
                : (isDark ? Colors.white12 : _kBorder),
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 10,
            fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
            color: isSelected
                ? Colors.white
                : (isDark ? Colors.white70 : const Color(0xFF475569)),
          ),
        ),
      ),
    );
  }
}

// ─── Reusable WhatsApp Reminder Helper ────────────────────────────────────────
Future<void> sendWhatsAppReminderHelper({
  required BuildContext context,
  required WidgetRef ref,
  required Party party,
}) async {
  final isDark = Theme.of(context).brightness == Brightness.dark;
  final bal = party.balance.abs().toStringAsFixed(2);
  final isDue = party.balance > 0;
  final companySettings = ref.read(companySettingsProvider);
  final savedTemplate = await WhatsAppTemplateService.getLedgerTemplate(
    isDue: isDue,
    companySettings: companySettings,
  );
  final defaultMsg = WhatsAppTemplateService.formatLedgerTemplate(
    savedTemplate,
    clientName: party.name,
    balance: bal,
    companySettings: companySettings,
  );

  var initialPhone = (party.phone ?? '').trim();
  if (initialPhone.startsWith('+91')) {
    initialPhone = initialPhone.substring(3).trim();
  } else if (initialPhone.startsWith('91') && initialPhone.length == 12) {
    initialPhone = initialPhone.substring(2).trim();
  }

  final nameCtrl = TextEditingController(text: party.name);
  final phoneCtrl = TextEditingController(text: initialPhone);
  final msgCtrl = TextEditingController(text: defaultMsg);
  bool isTemplateEditUnlocked = false;

  if (!context.mounted) return;
  final sent = await showDialog<bool>(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (_, setState) {
        return CallbackShortcuts(
          bindings: <ShortcutActivator, VoidCallback>{
            const SingleActivator(LogicalKeyboardKey.keyM, control: true): () {
              setState(() {
                isTemplateEditUnlocked = true;
              });
            },
          },
          child: Focus(
            autofocus: true,
            child: AlertDialog(
              backgroundColor: isDark ? const Color(0xFF1E293B) : Colors.white,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
              contentPadding: const EdgeInsets.fromLTRB(24, 20, 24, 16),
              actionsPadding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
              actionsAlignment: MainAxisAlignment.end,
              title: Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: const Color(0xFF25D366).withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: const FaIcon(FontAwesomeIcons.whatsapp, color: Color(0xFF25D366), size: 20),
                  ),
                  const SizedBox(width: 12),
                  const Expanded(
                    child: Text('WhatsApp Reminder', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
                  ),
                ],
              ),
              content: SizedBox(
                width: 440,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text('Client / Firm Name', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: isDark ? Colors.white54 : const Color(0xFF64748B))),
                              const SizedBox(height: 6),
                              _StyledField(controller: nameCtrl, label: '', hintText: 'Client Name', icon: Icons.person_outline, isDark: isDark),
                            ],
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text('Phone Number', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: isDark ? Colors.white54 : const Color(0xFF64748B))),
                              const SizedBox(height: 6),
                              _StyledField(
                                controller: phoneCtrl,
                                label: '',
                                prefixText: '+91 ',
                                hintText: '9827669137',
                                icon: Icons.phone_outlined,
                                isDark: isDark,
                                keyboardType: TextInputType.phone,
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),
                    if (isTemplateEditUnlocked) ...[
                      Container(
                        margin: const EdgeInsets.only(bottom: 12),
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                        decoration: BoxDecoration(
                          color: const Color(0xFF4F46E5).withValues(alpha: 0.1),
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(color: const Color(0xFF4F46E5).withValues(alpha: 0.3)),
                        ),
                        child: Row(
                          children: [
                            const Icon(LucideIcons.unlock, size: 14, color: Color(0xFF4F46E5)),
                            const SizedBox(width: 8),
                            const Expanded(
                              child: Text(
                                'Default Template Edit Mode Unlocked (Ledger)',
                                style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: Color(0xFF4F46E5)),
                              ),
                            ),
                            FilledButton.icon(
                              onPressed: () async {
                                final newTemplate = msgCtrl.text.trim();
                                if (newTemplate.isNotEmpty) {
                                  await WhatsAppTemplateService.saveLedgerTemplate(newTemplate);
                                  if (ctx.mounted) {
                                    ScaffoldMessenger.of(ctx).showSnackBar(
                                      const SnackBar(
                                        content: Text('Ledger default WhatsApp template saved!'),
                                        backgroundColor: Color(0xFF10B981),
                                      ),
                                    );
                                  }
                                }
                              },
                              icon: const Icon(LucideIcons.save, size: 12),
                              label: const Text('Save as Default', style: TextStyle(fontSize: 11)),
                              style: FilledButton.styleFrom(
                                backgroundColor: const Color(0xFF4F46E5),
                                foregroundColor: Colors.white,
                                visualDensity: VisualDensity.compact,
                                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text('Message Preview', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: isDark ? Colors.white54 : const Color(0xFF64748B))),
                        Text('Editable', style: TextStyle(fontSize: 10, color: isDark ? Colors.white38 : const Color(0xFF94A3B8), fontStyle: FontStyle.italic)),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Container(
                      decoration: BoxDecoration(
                        color: isDark ? const Color(0xFF0F172A) : const Color(0xFFF8FAFC),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: isDark ? Colors.white12 : const Color(0xFFE2E8F0)),
                      ),
                      child: TextField(
                        controller: msgCtrl,
                        maxLines: 5,
                        style: TextStyle(fontSize: 13, color: isDark ? const Color(0xDEFFFFFF) : const Color(0xFF334155)),
                        decoration: const InputDecoration(
                          border: InputBorder.none,
                          contentPadding: EdgeInsets.all(12),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              actions: [
                OutlinedButton.icon(
                  onPressed: () async {
                    await Clipboard.setData(ClipboardData(text: msgCtrl.text));
                    if (ctx.mounted) {
                      ScaffoldMessenger.of(ctx).showSnackBar(const SnackBar(content: Text('Message copied!')));
                    }
                  },
                  style: OutlinedButton.styleFrom(
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
                    padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
                    side: BorderSide(color: isDark ? Colors.white24 : const Color(0xFFCBD5E1)),
                    foregroundColor: isDark ? Colors.white : const Color(0xFF4F46E5),
                  ),
                  icon: const Icon(Icons.copy_rounded, size: 15),
                  label: const Text('Copy Message', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 13)),
                ),
                const SizedBox(width: 8),
                FilledButton.icon(
                  onPressed: () => Navigator.pop(ctx, true),
                  style: FilledButton.styleFrom(
                    backgroundColor: const Color(0xFF25D366),
                    foregroundColor: Colors.white,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
                    padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
                    elevation: 0,
                  ),
                  icon: const FaIcon(FontAwesomeIcons.whatsapp, size: 16, color: Colors.white),
                  label: const Text('Open WhatsApp', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 13)),
                ),
              ],
            ),
          ),
        );
      },
    ),
  );

  if (sent == true) {
    // Save phone if it was updated
    final enteredPhone = phoneCtrl.text.trim();
    if (enteredPhone.isNotEmpty && enteredPhone != (party.phone ?? '').trim()) {
      await LedgerApi.updateParty(party.id, party.name, enteredPhone);
      ref.invalidate(partiesProvider);
    }

    var cleanPhone = enteredPhone.replaceAll(RegExp(r'\D'), '');
    if (cleanPhone.length == 10) cleanPhone = '91$cleanPhone';

    final encodedMsg = Uri.encodeComponent(msgCtrl.text);

    // Try native whatsapp:// first — this avoids dual-opening (web + app)
    try {
      final nativeUri = Uri.parse('whatsapp://send?phone=$cleanPhone&text=$encodedMsg');
      if (await canLaunchUrl(nativeUri)) {
        await launchUrl(nativeUri, mode: LaunchMode.externalApplication);
        return;
      }
    } catch (_) {}

    // Fallback to web URL
    try {
      final webUri = Uri.parse('https://wa.me/$cleanPhone?text=$encodedMsg');
      await launchUrl(webUri, mode: LaunchMode.externalApplication);
    } catch (_) {
      await Clipboard.setData(ClipboardData(text: msgCtrl.text));
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('WhatsApp message clipboard mein copy kar diya gaya hai!')),
        );
      }
    }
  }
}

// ─── Styled text field ────────────────────────────────────────────────────────
class _StyledField extends StatelessWidget {
  final TextEditingController controller;
  final String label;
  final IconData icon;
  final bool isDark;
  final TextInputType? keyboardType;
  final ValueChanged<String>? onChanged;
  final String? hintText;
  final String? prefixText;

  const _StyledField({
    required this.controller,
    required this.label,
    required this.icon,
    required this.isDark,
    this.keyboardType,
    this.onChanged,
    this.hintText,
    this.prefixText,
  });

  @override
  Widget build(BuildContext context) {
    return TextField(
      controller: controller,
      keyboardType: keyboardType,
      onChanged: onChanged,
      style: TextStyle(fontSize: 13, color: isDark ? Colors.white : Colors.black87),
      decoration: InputDecoration(
        labelText: label.isNotEmpty ? label : null,
        hintText: hintText,
        hintStyle: TextStyle(
          fontSize: 13,
          color: isDark ? Colors.white38 : const Color(0xFF94A3B8),
        ),
        prefixText: prefixText,
        prefixStyle: TextStyle(
          fontSize: 13,
          fontWeight: FontWeight.w600,
          color: isDark ? Colors.white70 : const Color(0xFF334155),
        ),
        prefixIcon: Icon(icon, size: 16, color: const Color(0xFF6366F1)),
        isDense: true,
        filled: true,
        fillColor: isDark ? const Color(0xFF0F172A) : const Color(0xFFF8FAFC),
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: BorderSide(color: isDark ? Colors.white12 : _kBorder),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: const BorderSide(color: Color(0xFF6366F1), width: 1.5),
        ),
      ),
    );
  }
}

// ─── 2nd-screenshot style outlined button ────────────────────────────────────
class _OutlinedIconBtn extends StatefulWidget {
  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final bool isDark;

  const _OutlinedIconBtn({required this.icon, required this.label, required this.onTap, required this.isDark});

  @override
  State<_OutlinedIconBtn> createState() => _OutlinedIconBtnState();
}

class _OutlinedIconBtnState extends State<_OutlinedIconBtn> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final borderColor = _hovered
        ? const Color(0xFF6366F1)
        : (widget.isDark ? Colors.white12 : _kBorder);
    final textColor = _hovered
        ? const Color(0xFF6366F1)
        : (widget.isDark ? Colors.white70 : const Color(0xFF475569));

    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) { WidgetsBinding.instance.addPostFrameCallback((_) { if (mounted) setState(() => _hovered = true); }); },
      onExit: (_) { WidgetsBinding.instance.addPostFrameCallback((_) { if (mounted) setState(() => _hovered = false); }); },
      child: GestureDetector(
        onTap: widget.onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          decoration: BoxDecoration(
            color: _hovered
                ? const Color(0xFF6366F1).withValues(alpha: 0.07)
                : (widget.isDark ? const Color(0xFF1E293B) : const Color(0xFFF8FAFC)),
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: borderColor),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(widget.icon, size: 14, color: textColor),
              const SizedBox(width: 5),
              Text(widget.label,
                style: TextStyle(fontSize: 12, fontWeight: FontWeight.w500, color: textColor)),
            ],
          ),
        ),
      ),
    );
  }
}

// ─── Party Detail View ────────────────────────────────────────────────────────
class _PartyDetailView extends ConsumerStatefulWidget {
  final Party party;
  final VoidCallback onBack;

  const _PartyDetailView({super.key, required this.party, required this.onBack});

  @override
  ConsumerState<_PartyDetailView> createState() => _PartyDetailViewState();
}

class _PartyDetailViewState extends ConsumerState<_PartyDetailView> {
  final ScrollController _scrollController = ScrollController();

  @override
  void initState() {
    super.initState();
    _scrollToBottom();
  }

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scrollController.hasClients) {
        _scrollController.animateTo(
          _scrollController.position.maxScrollExtent,
          duration: const Duration(milliseconds: 250),
          curve: Curves.easeOut,
        );
      }
    });
  }

  String _formatSmartDate(DateTime dt) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final yesterday = today.subtract(const Duration(days: 1));
    final dateOnly = DateTime(dt.year, dt.month, dt.day);
    final timeStr = DateFormat('hh:mm a').format(dt);

    if (dateOnly == today) {
      return 'Today, $timeStr';
    } else if (dateOnly == yesterday) {
      return 'Yesterday, $timeStr';
    } else if (now.year == dt.year) {
      return '${DateFormat("dd MMM").format(dt)}, $timeStr';
    } else {
      return '${DateFormat("dd MMM yyyy").format(dt)}, $timeStr';
    }
  }

  void _sendWhatsAppReminder(Party party) {
    sendWhatsAppReminderHelper(
      context: context,
      ref: ref,
      party: party,
    );
  }

  Future<void> _exportPartyPdf(Party party, List<LedgerTransaction> txns) async {
    final companySettings = ref.read(companySettingsProvider);
    final pdf = pw.Document();
    final isPositive = party.balance >= 0;
    final balanceStatus = party.balance == 0
        ? 'Settled (Rs. 0.00)'
        : (isPositive
            ? 'Remaining: Rs. ${party.balance.toStringAsFixed(2)}'
            : 'Advance: Rs. ${party.balance.abs().toStringAsFixed(2)}');
    final dateFormat = DateFormat('dd MMM yyyy, hh:mm a');

    final totalGiven = txns.where((t) => t.type == 'GAVE').fold<double>(0.0, (s, t) => s + t.amount);
    final totalReceived = txns.where((t) => t.type == 'GOT').fold<double>(0.0, (s, t) => s + t.amount);

    pdf.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.all(32),
        build: (pw.Context context) {
          return [
            // Header
            pw.Row(
              mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                pw.Column(
                  crossAxisAlignment: pw.CrossAxisAlignment.start,
                  children: [
                    pw.Text(companySettings.displayCompanyName.toUpperCase(),
                        style: pw.TextStyle(fontSize: 20, fontWeight: pw.FontWeight.bold, color: const PdfColor.fromInt(0xFF0F172A))),
                    pw.SizedBox(height: 3),
                    pw.Text(
                      companySettings.companyTagline.trim().isNotEmpty
                          ? '${companySettings.companyTagline.trim()} — Account Ledger'
                          : 'Sales & Services Account Ledger',
                      style: pw.TextStyle(fontSize: 10, color: const PdfColor.fromInt(0xFF64748B)),
                    ),
                  ],
                ),
                pw.Column(
                  crossAxisAlignment: pw.CrossAxisAlignment.end,
                  children: [
                    pw.Text('Date: ${DateFormat("dd-MM-yyyy").format(DateTime.now())}',
                        style: const pw.TextStyle(fontSize: 10)),
                    pw.SizedBox(height: 5),
                    pw.Container(
                      padding: const pw.EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                      decoration: pw.BoxDecoration(
                        color: isPositive ? const PdfColor.fromInt(0xFFDCFCE7) : const PdfColor.fromInt(0xFFFEE2E2),
                        borderRadius: pw.BorderRadius.circular(4),
                      ),
                      child: pw.Text(
                        balanceStatus,
                        style: pw.TextStyle(
                          fontSize: 11,
                          fontWeight: pw.FontWeight.bold,
                          color: isPositive ? const PdfColor.fromInt(0xFF16A34A) : const PdfColor.fromInt(0xFFDC2626),
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
            pw.SizedBox(height: 14),
            pw.Divider(color: const PdfColor.fromInt(0xFFE2E8F0)),
            pw.SizedBox(height: 8),

            // Party info
            pw.Row(
              mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
              children: [
                pw.Text('Party: ${party.name}', style: pw.TextStyle(fontSize: 13, fontWeight: pw.FontWeight.bold)),
                if (party.phone != null && party.phone!.isNotEmpty)
                  pw.Text('Phone: ${party.phone}', style: const pw.TextStyle(fontSize: 11)),
              ],
            ),
            pw.SizedBox(height: 14),

            // Transactions Table
            pw.TableHelper.fromTextArray(
              headers: ['Date & Time', 'Description / Details', 'Given (Dr)', 'Receive (Cr)'],
              headerStyle: pw.TextStyle(fontSize: 10, fontWeight: pw.FontWeight.bold, color: const PdfColor.fromInt(0xFF0F172A)),
              headerDecoration: const pw.BoxDecoration(color: PdfColor.fromInt(0xFFF1F5F9)),
              cellHeight: 28,
              cellAlignments: {
                0: pw.Alignment.centerLeft,
                1: pw.Alignment.centerLeft,
                2: pw.Alignment.centerRight,
                3: pw.Alignment.centerRight,
              },
              cellStyle: const pw.TextStyle(fontSize: 9),
              data: [
                ...txns.map((txn) {
                  final isGave = txn.type == 'GAVE';
                  return [
                    dateFormat.format(txn.transactionDate),
                    (txn.description == null || txn.description!.isEmpty) ? '-' : txn.description!,
                    isGave ? 'Rs. ${txn.amount.toStringAsFixed(2)}' : '-',
                    !isGave ? 'Rs. ${txn.amount.toStringAsFixed(2)}' : '-',
                  ];
                }),
                // Total Summary Row
                [
                  'Total',
                  'Total Transactions: ${txns.length}',
                  'Rs. ${totalGiven.toStringAsFixed(2)}',
                  'Rs. ${totalReceived.toStringAsFixed(2)}',
                ],
              ],
            ),

            pw.SizedBox(height: 18),
            // Final Summary Box
            pw.Align(
              alignment: pw.Alignment.centerRight,
              child: pw.Container(
                width: 240,
                padding: const pw.EdgeInsets.all(10),
                decoration: pw.BoxDecoration(
                  color: const PdfColor.fromInt(0xFFF8FAFC),
                  border: pw.Border.all(color: const PdfColor.fromInt(0xFFCBD5E1)),
                  borderRadius: pw.BorderRadius.circular(6),
                ),
                child: pw.Column(
                  crossAxisAlignment: pw.CrossAxisAlignment.start,
                  children: [
                    pw.Row(
                      mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                      children: [
                        pw.Text('Total Given:', style: const pw.TextStyle(fontSize: 10)),
                        pw.Text('Rs. ${totalGiven.toStringAsFixed(2)}',
                            style: pw.TextStyle(fontSize: 10, fontWeight: pw.FontWeight.bold, color: const PdfColor.fromInt(0xFFDC2626))),
                      ],
                    ),
                    pw.SizedBox(height: 3),
                    pw.Row(
                      mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                      children: [
                        pw.Text('Total Received:', style: const pw.TextStyle(fontSize: 10)),
                        pw.Text('Rs. ${totalReceived.toStringAsFixed(2)}',
                            style: pw.TextStyle(fontSize: 10, fontWeight: pw.FontWeight.bold, color: const PdfColor.fromInt(0xFF16A34A))),
                      ],
                    ),
                    pw.Divider(color: const PdfColor.fromInt(0xFFE2E8F0), height: 10),
                    pw.Row(
                      mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                      children: [
                        pw.Text('Net Remaining:', style: pw.TextStyle(fontSize: 11, fontWeight: pw.FontWeight.bold)),
                        pw.Text('Rs. ${party.balance.abs().toStringAsFixed(2)}',
                            style: pw.TextStyle(
                              fontSize: 11,
                              fontWeight: pw.FontWeight.bold,
                              color: isPositive ? const PdfColor.fromInt(0xFF16A34A) : const PdfColor.fromInt(0xFFDC2626),
                            )),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ];
        },
      ),
    );

    await Printing.layoutPdf(
      onLayout: (format) async => pdf.save(),
      name: 'Ledger_${party.name.replaceAll(RegExp(r'\s+'), '_')}.pdf',
    );
  }

  void _addTransaction(String type) {
    final amtCtrl = TextEditingController();
    final descCtrl = TextEditingController();
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final isGave = type == 'GAVE';
    double selectedGst = 0.0;
    String selectedMode = 'Cash';

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (context, setModalState) {
          final baseAmt = double.tryParse(amtCtrl.text.trim()) ?? 0.0;
          final gstAmt = baseAmt * (selectedGst / 100.0);
          final totalAmt = baseAmt + gstAmt;

          return AlertDialog(
            backgroundColor: isDark ? const Color(0xFF1E293B) : Colors.white,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
            title: Row(children: [
              Container(
                padding: const EdgeInsets.all(6),
                decoration: BoxDecoration(
                  color: (isGave ? _kRed : _kGreen).withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Icon(isGave ? Icons.arrow_upward : Icons.arrow_downward,
                  size: 16, color: isGave ? _kRed : _kGreen),
              ),
              const SizedBox(width: 10),
              Text(isGave ? 'Given (Dr)' : 'Receive (Cr)',
                style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700,
                  color: isGave ? _kRed : _kGreen)),
            ]),
            content: SizedBox(
              width: 380,
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _StyledField(
                      controller: amtCtrl,
                      label: isGave ? 'Base Amount (₹)' : 'Payment Amount (₹)',
                      icon: Icons.currency_rupee,
                      isDark: isDark,
                      keyboardType: const TextInputType.numberWithOptions(decimal: true),
                      onChanged: (_) => setModalState(() {}),
                    ),
                    if (isGave) ...[
                      const SizedBox(height: 12),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text('GST Rate:',
                            style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600,
                              color: isDark ? Colors.white70 : const Color(0xFF64748B))),
                          if (selectedGst > 0)
                            Text('+₹${gstAmt.toStringAsFixed(2)} GST',
                              style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: Color(0xFF6366F1))),
                        ],
                      ),
                      const SizedBox(height: 6),
                      Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children: [0.0, 5.0, 12.0, 18.0, 28.0].map((rate) {
                          final isSel = selectedGst == rate;
                          return InkWell(
                            onTap: () => setModalState(() => selectedGst = rate),
                            borderRadius: BorderRadius.circular(8),
                            child: AnimatedContainer(
                              duration: const Duration(milliseconds: 140),
                              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                              decoration: BoxDecoration(
                                color: isSel
                                    ? const Color(0xFF6366F1)
                                    : (isDark ? const Color(0xFF0F172A) : const Color(0xFFF1F5F9)),
                                borderRadius: BorderRadius.circular(8),
                                border: Border.all(
                                  color: isSel ? const Color(0xFF6366F1) : (isDark ? Colors.white12 : _kBorder),
                                ),
                              ),
                              child: Text(
                                rate == 0 ? '0% None' : '${rate.toInt()}%',
                                style: TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w600,
                                  color: isSel ? Colors.white : (isDark ? Colors.white70 : const Color(0xFF475569)),
                                ),
                              ),
                            ),
                          );
                        }).toList(),
                      ),
                      if (selectedGst > 0 && baseAmt > 0) ...[
                        const SizedBox(height: 10),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                          decoration: BoxDecoration(
                            color: const Color(0xFF6366F1).withValues(alpha: 0.08),
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(color: const Color(0xFF6366F1).withValues(alpha: 0.25)),
                          ),
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Text('Total Bill with GST:',
                                style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600,
                                  color: isDark ? Colors.white : const Color(0xFF1E293B))),
                              Text('₹${totalAmt.toStringAsFixed(2)}',
                                style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w800, color: Color(0xFF6366F1))),
                            ],
                          ),
                        ),
                      ],
                    ] else ...[
                      const SizedBox(height: 12),
                      Text('Payment Mode:',
                        style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600,
                          color: isDark ? Colors.white70 : const Color(0xFF64748B))),
                      const SizedBox(height: 6),
                      Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children: ['Cash', 'GPay / UPI', 'Bank', 'Cheque'].map((mode) {
                          final isSel = selectedMode == mode;
                          return InkWell(
                            onTap: () {
                              setModalState(() {
                                selectedMode = mode;
                                if (descCtrl.text.isEmpty || ['Cash', 'GPay / UPI', 'Bank', 'Cheque'].contains(descCtrl.text)) {
                                  descCtrl.text = mode;
                                }
                              });
                            },
                            borderRadius: BorderRadius.circular(8),
                            child: AnimatedContainer(
                              duration: const Duration(milliseconds: 140),
                              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                              decoration: BoxDecoration(
                                color: isSel
                                    ? _kGreen
                                    : (isDark ? const Color(0xFF0F172A) : const Color(0xFFF1F5F9)),
                                borderRadius: BorderRadius.circular(8),
                                border: Border.all(
                                  color: isSel ? _kGreen : (isDark ? Colors.white12 : _kBorder),
                                ),
                              ),
                              child: Text(
                                mode,
                                style: TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w600,
                                  color: isSel ? Colors.white : (isDark ? Colors.white70 : const Color(0xFF475569)),
                                ),
                              ),
                            ),
                          );
                        }).toList(),
                      ),
                    ],
                    const SizedBox(height: 12),
                    _StyledField(
                      controller: descCtrl,
                      label: isGave ? 'Kanta Details / Invoice No. (Optional)' : 'Note / Reference No.',
                      icon: Icons.notes_outlined,
                      isDark: isDark,
                      hintText: isGave ? 'e.g. 50 Ton Kanta Bill / Inv #102' : 'e.g. UPI Ref / Cash Received',
                    ),
                  ],
                ),
              ),
            ),
            actions: [
              TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
              FilledButton(
                style: FilledButton.styleFrom(
                  backgroundColor: isGave ? _kRed : _kGreen,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                ),
                onPressed: () async {
                  if (amtCtrl.text.trim().isNotEmpty) {
                    final finalAmt = (isGave && selectedGst > 0) ? totalAmt : baseAmt;
                    String note = descCtrl.text.trim();
                    if (isGave && selectedGst > 0 && note.isEmpty) {
                      note = 'Kanta Bill (Base ₹${baseAmt.toStringAsFixed(0)} + ${selectedGst.toInt()}% GST)';
                    } else if (!isGave && note.isEmpty) {
                      note = selectedMode;
                    }
                    await LedgerApi.createTransaction(widget.party.id, type, finalAmt, note.isEmpty ? null : note, null, DateTime.now());
                    ref.invalidate(partyTransactionsProvider(widget.party.id));
                    ref.invalidate(partiesProvider);
                    _scrollToBottom();
                    if (ctx.mounted) Navigator.pop(ctx);
                  }
                },
                child: Text(
                  isGave && selectedGst > 0 ? 'Save Total (₹${totalAmt.toStringAsFixed(2)})' : 'Save',
                  style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700),
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  void _editTransactionModal(LedgerTransaction txn) {
    final amtCtrl = TextEditingController(text: txn.amount.toStringAsFixed(2));
    final descCtrl = TextEditingController(text: txn.description ?? '');
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final isGave = txn.type == 'GAVE';

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: isDark ? const Color(0xFF1E293B) : Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Row(children: [
          Container(
            padding: const EdgeInsets.all(6),
            decoration: BoxDecoration(
              color: (isGave ? _kRed : _kGreen).withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Icon(isGave ? Icons.arrow_upward : Icons.arrow_downward,
              size: 16, color: isGave ? _kRed : _kGreen),
          ),
          const SizedBox(width: 10),
          Text('Edit ${isGave ? "Given (Debit)" : "Receive (Crrdit)"}',
            style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700,
              color: isGave ? _kRed : _kGreen)),
        ]),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            _StyledField(controller: amtCtrl, label: 'Amount (₹)', icon: Icons.currency_rupee, isDark: isDark, keyboardType: const TextInputType.numberWithOptions(decimal: true)),
            const SizedBox(height: 10),
            _StyledField(controller: descCtrl, label: 'Note / Bill Info', icon: Icons.notes_outlined, isDark: isDark),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: isGave ? _kRed : _kGreen,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
            ),
            onPressed: () async {
              if (amtCtrl.text.isNotEmpty) {
                final amt = double.tryParse(amtCtrl.text) ?? txn.amount;
                await LedgerApi.updateTransaction(txn.id, widget.party.id, amt, descCtrl.text.trim());
                ref.invalidate(partyTransactionsProvider(widget.party.id));
                ref.invalidate(partiesProvider);
                if (ctx.mounted) Navigator.pop(ctx);
              }
            },
            child: const Text('Update', style: TextStyle(color: Colors.white)),
          ),
        ],
      ),
    );
  }

  // ── Custom bottom-anchored popup ──────────────────────────────────────────
  void _showTxnMenu(BuildContext context, LedgerTransaction txn, Offset tapPosition) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    showMenu<String>(
      context: context,
      position: RelativeRect.fromLTRB(
        tapPosition.dx - 120,
        tapPosition.dy + 6,
        tapPosition.dx + 10,
        tapPosition.dy + 120,
      ),
      shape: apexPopupMenuShape(isDark),
      color: isDark ? const Color(0xFF1E293B) : Colors.white,
      elevation: 8,
      items: [
        PopupMenuItem<String>(
          value: 'edit',
          height: 38,
          padding: EdgeInsets.zero,
          child: ApexMenuHoverTile(
            label: 'Edit',
            icon: Icons.edit_outlined,
            isDark: isDark,
          ),
        ),
        PopupMenuItem<String>(
          value: 'delete',
          height: 38,
          padding: EdgeInsets.zero,
          child: ApexMenuHoverTile(
            label: 'Delete',
            icon: Icons.delete_outline,
            isDestructive: true,
            isDark: isDark,
          ),
        ),
      ],
    ).then((val) async {
      if (val == 'edit') {
        _editTransactionModal(txn);
      } else if (val == 'delete') {
        await LedgerApi.deleteTransaction(txn.id, widget.party.id);
        ref.invalidate(partyTransactionsProvider(widget.party.id));
        ref.invalidate(partiesProvider);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final partiesList = ref.watch(partiesProvider).asData?.value;
    final currentParty = partiesList?.firstWhere(
      (p) => p.id == widget.party.id,
      orElse: () => widget.party,
    ) ?? widget.party;

    final transactionsAsync = ref.watch(partyTransactionsProvider(currentParty.id));
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final isPositive = currentParty.balance >= 0;
    final balColor = currentParty.balance == 0 ? _kGrey : (isPositive ? _kGreen : _kRed);
    final initials = currentParty.name.trim().isEmpty ? '?' : currentParty.name.trim()[0].toUpperCase();

    return Column(
      children: [
        // ── Party header ──────────────────────────────────────────────────
        Container(
          padding: const EdgeInsets.fromLTRB(12, 14, 12, 14),
          decoration: BoxDecoration(
            border: Border(bottom: BorderSide(color: isDark ? _kBorderDark : _kBorder)),
          ),
          child: Row(
            children: [
              IconButton(
                icon: Icon(Icons.arrow_back_ios_new, size: 16, color: isDark ? Colors.white70 : const Color(0xFF334155)),
                onPressed: widget.onBack,
                splashRadius: 18,
              ),
              // Avatar
              CircleAvatar(
                radius: 22,
                backgroundColor: balColor.withValues(alpha: 0.12),
                child: Text(initials, style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700, color: balColor)),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(currentParty.name,
                      style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700,
                        color: isDark ? Colors.white : const Color(0xFF0F172A))),
                    const SizedBox(height: 2),
                    Row(
                      children: [
                        Text('₹${currentParty.balance.abs().toStringAsFixed(2)}',
                          style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800, color: balColor)),
                        const SizedBox(width: 8),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                          decoration: BoxDecoration(
                            color: balColor.withValues(alpha: 0.1),
                            borderRadius: BorderRadius.circular(20),
                          ),
                          child: Text(
                            currentParty.balance == 0 ? 'Settled' : (isPositive ? 'Remaining' : 'Advance'),
                            style: TextStyle(fontSize: 10, fontWeight: FontWeight.w600, color: balColor),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              IconButton(
                icon: const Icon(Icons.picture_as_pdf, color: _kRed, size: 20),
                tooltip: 'Export PDF Statement',
                onPressed: () {
                  final txns = transactionsAsync.asData?.value ?? [];
                  _exportPartyPdf(currentParty, txns);
                },
              ),
              IconButton(
                icon: const FaIcon(FontAwesomeIcons.whatsapp, color: Color(0xFF25D366), size: 20),
                tooltip: 'Send WhatsApp Reminder',
                onPressed: () => _sendWhatsAppReminder(currentParty),
              ),
            ],
          ),
        ),

        // ── Table Column Header ───────────────────────────────────────────
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          decoration: BoxDecoration(
            color: isDark ? const Color(0xFF0F172A) : const Color(0xFFF1F5F9),
            border: Border(bottom: BorderSide(color: isDark ? _kBorderDark : _kBorder)),
          ),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  'DATE & DETAILS',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: isDark ? Colors.white60 : const Color(0xFF64748B),
                    letterSpacing: 0.5,
                  ),
                ),
              ),
              SizedBox(
                width: 90,
                child: Text(
                  'RECEIVE',
                  textAlign: TextAlign.right,
                  style: const TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: _kGreen,
                    letterSpacing: 0.5,
                  ),
                ),
              ),
              const SizedBox(width: 14),
              SizedBox(
                width: 90,
                child: Text(
                  'GIVEN',
                  textAlign: TextAlign.right,
                  style: const TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: _kRed,
                    letterSpacing: 0.5,
                  ),
                ),
              ),
              const SizedBox(width: 32), // spacer for 3-dot column
            ],
          ),
        ),

        // ── Transaction list ──────────────────────────────────────────────
        Expanded(
          child: transactionsAsync.when(
            loading: () => const Center(child: CircularProgressIndicator()),
            error: (err, _) => Center(child: Text('Error: $err')),
            data: (transactions) {
              if (transactions.isEmpty) {
                return Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.receipt_long_outlined, size: 48, color: isDark ? _kGrey : const Color(0xFFCBD5E1)),
                      const SizedBox(height: 10),
                      Text('No transactions yet',
                        style: TextStyle(color: isDark ? _kGrey : const Color(0xFF64748B), fontSize: 13)),
                    ],
                  ),
                );
              }
              return ListView.separated(
                controller: _scrollController,
                padding: const EdgeInsets.symmetric(vertical: 4),
                itemCount: transactions.length,
                separatorBuilder: (_, __) => Divider(
                  height: 1, indent: 14, endIndent: 14,
                  color: isDark ? _kBorderDark : _kBorder,
                ),
                itemBuilder: (ctx, i) {
                  final txn = transactions[i];
                  final isGot = txn.type == 'GOT';
                  final desc = (txn.description != null && txn.description!.isNotEmpty)
                      ? txn.description!
                      : (isGot ? 'Receive' : 'Given');

                  return Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: [
                        // ── Date & description (Left) ─────────────────────
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                desc,
                                style: TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w600,
                                  color: isDark ? Colors.white : const Color(0xFF0F172A),
                                ),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                              const SizedBox(height: 3),
                              Row(
                                children: [
                                  Icon(
                                    isGot ? Icons.arrow_downward : Icons.arrow_upward,
                                    size: 11,
                                    color: isGot ? _kGreen : _kRed,
                                  ),
                                  const SizedBox(width: 4),
                                  Text(
                                    _formatSmartDate(txn.transactionDate),
                                    style: const TextStyle(fontSize: 11, color: _kGrey),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),

                        // ── Credit column (Middle-Right) ──────────────────
                        SizedBox(
                          width: 90,
                          child: isGot
                              ? Column(
                                  crossAxisAlignment: CrossAxisAlignment.end,
                                  children: [
                                    Text(
                                      '₹${txn.amount.toStringAsFixed(2)}',
                                      style: const TextStyle(
                                        fontSize: 13,
                                        fontWeight: FontWeight.w700,
                                        color: _kGreen,
                                      ),
                                    ),
                                    Container(
                                      margin: const EdgeInsets.only(top: 2),
                                      padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                                      decoration: BoxDecoration(
                                        color: _kGreen.withValues(alpha: 0.12),
                                        borderRadius: BorderRadius.circular(4),
                                      ),
                                      child: const Text('Recv', style: TextStyle(fontSize: 9, fontWeight: FontWeight.w700, color: _kGreen)),
                                    ),
                                  ],
                                )
                              : const Text('-', textAlign: TextAlign.right, style: TextStyle(color: _kGrey, fontSize: 13)),
                        ),
                        const SizedBox(width: 14),

                        // ── Debit column (RIGHT) ──────────────────────────
                        SizedBox(
                          width: 90,
                          child: !isGot
                              ? Column(
                                  crossAxisAlignment: CrossAxisAlignment.end,
                                  children: [
                                    Text(
                                      '₹${txn.amount.toStringAsFixed(2)}',
                                      style: const TextStyle(
                                        fontSize: 13,
                                        fontWeight: FontWeight.w700,
                                        color: _kRed,
                                      ),
                                    ),
                                    Container(
                                      margin: const EdgeInsets.only(top: 2),
                                      padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                                      decoration: BoxDecoration(
                                        color: _kRed.withValues(alpha: 0.12),
                                        borderRadius: BorderRadius.circular(4),
                                      ),
                                      child: const Text('Given', style: TextStyle(fontSize: 9, fontWeight: FontWeight.w700, color: _kRed)),
                                    ),
                                  ],
                                )
                              : const Text('-', textAlign: TextAlign.right, style: TextStyle(color: _kGrey, fontSize: 13)),
                        ),
                        const SizedBox(width: 4),

                        // ── Three-dot popup button ────────────────────────
                        Builder(
                          builder: (btnCtx) => InkWell(
                            onTap: () {
                              final box = btnCtx.findRenderObject() as RenderBox;
                              final offset = box.localToGlobal(Offset(box.size.width / 2, box.size.height));
                              _showTxnMenu(context, txn, offset);
                            },
                            borderRadius: BorderRadius.circular(20),
                            child: Padding(
                              padding: const EdgeInsets.all(6),
                              child: Icon(Icons.more_vert, size: 18, color: isDark ? _kGrey : const Color(0xFF94A3B8)),
                            ),
                          ),
                        ),
                      ],
                    ),
                  );
                },
              );
            },
          ),
        ),

        // ── Bottom action buttons ─────────────────────────────────────────
        Container(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
          decoration: BoxDecoration(
            color: isDark ? const Color(0xFF0F172A) : Colors.white,
            boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.08), blurRadius: 12, offset: const Offset(0, -3))],
          ),
          child: Row(
            children: [
              Expanded(
                child: _TxnActionBtn(
                  label: 'Given',
                  icon: Icons.arrow_upward,
                  color: _kRed,
                  onTap: () => _addTransaction('GAVE'),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: _TxnActionBtn(
                  label: 'Receive',
                  icon: Icons.arrow_downward,
                  color: _kGreen,
                  onTap: () => _addTransaction('GOT'),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

// ─── Transaction action button (bottom bar) ───────────────────────────────────
class _TxnActionBtn extends StatefulWidget {
  final String label;
  final IconData icon;
  final Color color;
  final VoidCallback onTap;

  const _TxnActionBtn({required this.label, required this.icon, required this.color, required this.onTap});

  @override
  State<_TxnActionBtn> createState() => _TxnActionBtnState();
}

class _TxnActionBtnState extends State<_TxnActionBtn> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) { WidgetsBinding.instance.addPostFrameCallback((_) { if (mounted) setState(() => _hovered = true); }); },
      onExit: (_) { WidgetsBinding.instance.addPostFrameCallback((_) { if (mounted) setState(() => _hovered = false); }); },
      child: GestureDetector(
        onTap: widget.onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 160),
          padding: const EdgeInsets.symmetric(vertical: 13),
          decoration: BoxDecoration(
            color: _hovered ? widget.color : widget.color.withValues(alpha: 0.10),
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: widget.color.withValues(alpha: 0.35)),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(widget.icon, size: 15, color: _hovered ? Colors.white : widget.color),
              const SizedBox(width: 6),
              Text(widget.label,
                style: TextStyle(
                  fontSize: 13, fontWeight: FontWeight.w700,
                  color: _hovered ? Colors.white : widget.color,
                )),
            ],
          ),
        ),
      ),
    );
  }
}

// ─── Menu row item with animated underline on hover ──────────────────────────
class _MenuRow extends StatefulWidget {
  final IconData icon;
  final String label;
  final Color color;
  final Color activeColor;

  const _MenuRow({
    required this.icon,
    required this.label,
    required this.color,
    required this.activeColor,
  });

  @override
  State<_MenuRow> createState() => _MenuRowState();
}

class _MenuRowState extends State<_MenuRow> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final currentColor = _hovered ? widget.activeColor : widget.color;
    return MouseRegion(
      onEnter: (_) { WidgetsBinding.instance.addPostFrameCallback((_) { if (mounted) setState(() => _hovered = true); }); },
      onExit: (_) { WidgetsBinding.instance.addPostFrameCallback((_) { if (mounted) setState(() => _hovered = false); }); },
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 2),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(widget.icon, size: 16, color: currentColor),
                const SizedBox(width: 10),
                Text(
                  widget.label,
                  style: TextStyle(
                    fontSize: 13,
                    color: currentColor,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 3),
            AnimatedContainer(
              duration: const Duration(milliseconds: 200),
              curve: Curves.easeOutCubic,
              height: 2,
              width: _hovered ? 68.0 : 0.0,
              decoration: BoxDecoration(
                color: widget.activeColor,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

