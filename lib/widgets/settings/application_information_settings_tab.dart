import 'package:flutter/material.dart';
import '../common/custom_overlay_dropdown.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../models/company_profile_model.dart';
import '../../models/about_information_model.dart';
import '../../models/help_center_model.dart';
import '../../models/faq_model.dart';
import '../../models/keyboard_shortcut_model.dart';
import '../../models/support_settings_model.dart';
import '../../models/feedback_settings_model.dart';
import '../../models/visibility_settings_model.dart';
import '../../providers/app_information_provider.dart';
import '../../theme/app_colors.dart';
import '../desktop_skeleton_loader.dart';
import '../premium/toast_service.dart';
import 'package:project_office/utils/workspace_utils.dart';

class ApplicationInformationSettingsTab extends ConsumerStatefulWidget {
  final bool isDark;

  const ApplicationInformationSettingsTab({super.key, required this.isDark});

  @override
  ConsumerState<ApplicationInformationSettingsTab> createState() =>
      _ApplicationInformationSettingsTabState();
}

class _ApplicationInformationSettingsTabState
    extends ConsumerState<ApplicationInformationSettingsTab>
    with SingleTickerProviderStateMixin {
  late TabController _subTabController;

  // Controllers for Company Profile
  final _cpNameCtrl = TextEditingController();
  final _cpTaglineCtrl = TextEditingController();
  final _cpWebsiteCtrl = TextEditingController();
  final _cpEmailCtrl = TextEditingController();
  final _cpPhoneCtrl = TextEditingController();
  final _cpAddressCtrl = TextEditingController();

  // Controllers for About
  final _aboutDescCtrl = TextEditingController();
  final _aboutMissionCtrl = TextEditingController();
  final _aboutVisionCtrl = TextEditingController();
  final _aboutHistoryCtrl = TextEditingController();
  final _aboutVersionCtrl = TextEditingController();
  final _aboutCopyrightCtrl = TextEditingController();

  // Controllers for Help Center
  final _helpEmpGuideCtrl = TextEditingController();
  final _helpAdminGuideCtrl = TextEditingController();
  final _helpDocsUrlCtrl = TextEditingController();
  final _helpPdfPathCtrl = TextEditingController();
  final _helpTutorialsCtrl = TextEditingController();

  // Controllers for Support Settings
  final _suppEmailCtrl = TextEditingController();
  final _suppPhoneCtrl = TextEditingController();
  final _suppHoursCtrl = TextEditingController();
  final _suppDeptsCtrl = TextEditingController();
  final _suppCatsCtrl = TextEditingController();
  final _suppPriosCtrl = TextEditingController();
  final _suppAutoReplyCtrl = TextEditingController();

  // Controllers for Feedback Settings
  final _fbCatsCtrl = TextEditingController();
  bool _fbEnableRating = true;
  bool _fbEnableComments = true;
  bool _fbAllowScreenshot = true;
  bool _fbAnonymous = true;

  bool _isInitialized = false;

  @override
  void initState() {
    super.initState();
    _subTabController = TabController(length: 5, vsync: this);
  }

  @override
  void dispose() {
    _subTabController.dispose();
    _cpNameCtrl.dispose();
    _cpTaglineCtrl.dispose();
    _cpWebsiteCtrl.dispose();
    _cpEmailCtrl.dispose();
    _cpPhoneCtrl.dispose();
    _cpAddressCtrl.dispose();
    _aboutDescCtrl.dispose();
    _aboutMissionCtrl.dispose();
    _aboutVisionCtrl.dispose();
    _aboutHistoryCtrl.dispose();
    _aboutVersionCtrl.dispose();
    _aboutCopyrightCtrl.dispose();
    _helpEmpGuideCtrl.dispose();
    _helpAdminGuideCtrl.dispose();
    _helpDocsUrlCtrl.dispose();
    _helpPdfPathCtrl.dispose();
    _helpTutorialsCtrl.dispose();
    _suppEmailCtrl.dispose();
    _suppPhoneCtrl.dispose();
    _suppHoursCtrl.dispose();
    _suppDeptsCtrl.dispose();
    _suppCatsCtrl.dispose();
    _suppPriosCtrl.dispose();
    _suppAutoReplyCtrl.dispose();
    _fbCatsCtrl.dispose();
    super.dispose();
  }

  void _populate(
    CompanyProfileModel cp,
    AboutInformationModel about,
    HelpCenterModel help,
    SupportSettingsModel supp,
    FeedbackSettingsModel fb,
  ) {
    if (_isInitialized) return;
    _cpNameCtrl.text = cp.companyName;
    _cpTaglineCtrl.text = cp.tagline;
    _cpWebsiteCtrl.text = cp.website ?? '';
    _cpEmailCtrl.text = cp.email;
    _cpPhoneCtrl.text = cp.phone;
    _cpAddressCtrl.text = cp.address;

    _aboutDescCtrl.text = about.appDescription;
    _aboutMissionCtrl.text = about.mission;
    _aboutVisionCtrl.text = about.vision;
    _aboutHistoryCtrl.text = about.history;
    _aboutVersionCtrl.text = about.version;
    _aboutCopyrightCtrl.text = about.copyright;

    _helpEmpGuideCtrl.text = help.employeeGuide;
    _helpAdminGuideCtrl.text = help.adminGuide;
    _helpDocsUrlCtrl.text = help.documentationLinks ?? '';
    _helpPdfPathCtrl.text = help.documentationPdfPath ?? '';
    _helpTutorialsCtrl.text = help.tutorialLinks ?? '';

    _suppEmailCtrl.text = supp.supportEmail;
    _suppPhoneCtrl.text = supp.supportPhone;
    _suppHoursCtrl.text = supp.workingHours;
    _suppDeptsCtrl.text = supp.departments;
    _suppCatsCtrl.text = supp.ticketCategories;
    _suppPriosCtrl.text = supp.priorityLevels;
    _suppAutoReplyCtrl.text = supp.autoReplyMessage ?? '';

    _fbCatsCtrl.text = fb.feedbackCategories;
    _fbEnableRating = fb.enableRating;
    _fbEnableComments = fb.enableComments;
    _fbAllowScreenshot = fb.allowScreenshot;
    _fbAnonymous = fb.anonymousFeedback;

    _isInitialized = true;
  }

  @override
  Widget build(BuildContext context) {
    final cpAsync = ref.watch(companyProfileNotifierProvider);
    final aboutAsync = ref.watch(aboutInformationNotifierProvider);
    final helpAsync = ref.watch(helpCenterNotifierProvider);
    final suppAsync = ref.watch(supportSettingsNotifierProvider);
    final fbAsync = ref.watch(feedbackSettingsNotifierProvider);

    return cpAsync.when(
      data: (cp) => aboutAsync.when(
        data: (about) => helpAsync.when(
          data: (help) => suppAsync.when(
            data: (supp) => fbAsync.when(
              data: (fb) {
                _populate(cp, about, help, supp, fb);

                return Column(
                  children: [
                    // Sub-navigation pill bar
                    Container(
                      margin: const EdgeInsets.only(bottom: 16),
                      decoration: BoxDecoration(
                        color: widget.isDark
                            ? AppColors.surfaceDark
                            : Colors.grey.shade100,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: TabBar(
                        controller: _subTabController,
                        isScrollable: true,
                        tabAlignment: TabAlignment.start,
                        indicatorColor: const Color(0xFF6366F1),
                        labelColor: const Color(0xFF6366F1),
                        unselectedLabelColor: widget.isDark
                            ? Colors.white60
                            : Colors.black54,
                        dividerColor: Colors.transparent,
                        tabs: const [
                          Tab(text: "Company Profile"),
                          Tab(text: "About"),
                          Tab(text: "Help Center"),
                          Tab(text: "FAQ Management"),
                          Tab(text: "Keyboard Shortcuts"),
                        ],
                      ),
                    ),

                    Expanded(
                      child: AnimatedSize(
                        duration: const Duration(milliseconds: 250),
                        curve: Curves.easeOutCubic,
                        child: TabBarView(
                          controller: _subTabController,
                          children: [
                            _buildCompanyProfileTab(cp),
                            _buildAboutTab(about),
                            _buildHelpCenterTab(help),
                            _buildFaqTab(),
                            _buildShortcutsTab(),
                          ],
                        ),
                      ),
                    ),
                  ],
                );
              },
              loading: () =>
                  const DesktopSkeletonList(itemCount: 4, itemHeight: 80),
              error: (e, s) => Text("Error: $e"),
            ),
            loading: () =>
                const DesktopSkeletonList(itemCount: 4, itemHeight: 80),
            error: (e, s) => Text("Error: $e"),
          ),
          loading: () =>
              const DesktopSkeletonList(itemCount: 4, itemHeight: 80),
          error: (e, s) => Text("Error: $e"),
        ),
        loading: () => const DesktopSkeletonList(itemCount: 4, itemHeight: 80),
        error: (e, s) => Text("Error: $e"),
      ),
      loading: () => const DesktopSkeletonList(itemCount: 4, itemHeight: 80),
      error: (e, s) => Text("Error: $e"),
    );
  }

  // 1. Company Profile
  Widget _buildCompanyProfileTab(CompanyProfileModel cp) {
    return _buildSettingsCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _buildHeader("Company Profile (sqflite)"),
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(child: _buildField("Company Name", _cpNameCtrl)),
              const SizedBox(width: 16),
              Expanded(child: _buildField("Tagline", _cpTaglineCtrl)),
            ],
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(child: _buildField("Support Email", _cpEmailCtrl)),
              const SizedBox(width: 16),
              Expanded(child: _buildField("Phone", _cpPhoneCtrl)),
            ],
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(child: _buildField("Website URL", _cpWebsiteCtrl)),
              const SizedBox(width: 16),
              Expanded(child: _buildField("Office Address", _cpAddressCtrl)),
            ],
          ),
          const SizedBox(height: 24),
          ElevatedButton.icon(
            onPressed: () async {
              final updated = cp.copyWith(
                companyName: _cpNameCtrl.text.trim(),
                tagline: _cpTaglineCtrl.text.trim(),
                website: _cpWebsiteCtrl.text.trim(),
                email: _cpEmailCtrl.text.trim(),
                phone: _cpPhoneCtrl.text.trim(),
                address: _cpAddressCtrl.text.trim(),
              );
              await ref
                  .read(companyProfileNotifierProvider.notifier)
                  .updateProfile(updated);
              _showToast("Company Profile saved to SQLite!");
            },
            icon: const Icon(LucideIcons.save, size: 16),
            label: const Text("Save Company Profile"),
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFF6366F1),
              foregroundColor: Colors.white,
            ),
          ),
        ],
      ),
    );
  }

  // 2. About
  Widget _buildAboutTab(AboutInformationModel about) {
    return _buildSettingsCard(
      child: Padding(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            const SizedBox(height: 24),
            Icon(
              LucideIcons.monitor,
              size: 64,
              color: const Color(0xFF6366F1),
            ),
            const SizedBox(height: 16),
            const Text(
              "ApexDesk Enterprise",
              style: TextStyle(
                fontSize: 28,
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 8),
            const Text(
              "v2.5.0-Enterprise",
              style: TextStyle(
                fontSize: 14,
                color: Colors.grey,
              ),
            ),
            const SizedBox(height: 32),
            const Text(
              "A production-ready Windows desktop application built to empower modern enterprise teams with lightning-fast desktop management tools.",
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 16),
            ),
            const SizedBox(height: 32),
            const Divider(),
            const SizedBox(height: 16),
            const Text(
              "Built by",
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w600,
                color: Colors.grey,
              ),
            ),
            const SizedBox(height: 8),
            const Text(
              "ApexDesk Technologies",
              style: TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 4),
            const Text(
              "Founded in 2024 to revolutionize enterprise office administration.",
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 14),
            ),
            const SizedBox(height: 32),
            const Text(
              "© 2026 ApexDesk Technologies. All rights reserved.",
              style: TextStyle(
                fontSize: 12,
                color: Colors.grey,
              ),
            ),
            const SizedBox(height: 16),
          ],
        ),
      ),
    );
  }

  // 3. Help Center
  Widget _buildHelpCenterTab(HelpCenterModel help) {
    final issueCtrl = TextEditingController();
    return _buildSettingsCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _buildHeader("Support Center / Contact Us"),
          const SizedBox(height: 8),
          const Text(
            "Facing an issue? Fill out the form below to contact the ApexDesk support team directly.",
            style: TextStyle(color: Colors.grey),
          ),
          const SizedBox(height: 24),
          Row(
            children: [
              Expanded(
                child: _buildField(
                  "Mobile Number", 
                  TextEditingController(text: "9893224689"),
                ),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: _buildField(
                  "Email ID", 
                  TextEditingController(text: "aaravyaenterprises1@gmail.com"),
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          _buildField("Address", TextEditingController()),
          const SizedBox(height: 16),
          _buildField("Reason / Issue Description", issueCtrl, maxLines: 5),
          const SizedBox(height: 24),
          ElevatedButton.icon(
            onPressed: () {
              _showToast("Enquiry submitted successfully to Aaravya Enterprises Support!");
              issueCtrl.clear();
            },
            icon: const Icon(LucideIcons.send, size: 16),
            label: const Text("Submit Enquiry"),
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFF6366F1),
              foregroundColor: Colors.white,
            ),
          ),
        ],
      ),
    );
  }

  // 4. FAQ
  Widget _buildFaqTab() {
    final faqsAsync = ref.watch(faqListNotifierProvider);

    return Column(
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            _buildHeader("FAQ Management"),
            ElevatedButton.icon(
              onPressed: null,
              icon: const Icon(LucideIcons.plus, size: 16),
              label: const Text("Add FAQ"),
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF6366F1),
                foregroundColor: Colors.white,
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        Expanded(
          child: faqsAsync.when(
            data: (faqs) {
              if (faqs.isEmpty) {
                return const Center(child: Text("No FAQs in SQLite database."));
              }
              return ListView.builder(
                itemCount: faqs.length,
                itemBuilder: (context, index) {
                  final item = faqs[index];
                  final isHidden = item.status == 'Hidden' || !item.isVisible;
                  return Card(
                    margin: const EdgeInsets.only(bottom: 10),
                    color: widget.isDark ? AppColors.surfaceDark : Colors.white,
                    child: ExpansionTile(
                      title: Text(
                        item.question,
                        style: TextStyle(
                          fontWeight: FontWeight.bold,
                          decoration: isHidden
                              ? TextDecoration.lineThrough
                              : null,
                        ),
                      ),
                      subtitle: Text(
                        "Status: ${item.status} • Role: ${item.role}",
                        style: const TextStyle(fontSize: 12, color: Colors.grey),
                      ),
                      childrenPadding: const EdgeInsets.all(16.0),
                      expandedAlignment: Alignment.centerLeft,
                      children: [
                        Text(item.answer),
                        const SizedBox(height: 16),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.end,
                          children: [
                            TextButton.icon(
                              icon: Icon(
                                isHidden ? LucideIcons.eyeOff : LucideIcons.eye,
                                size: 16,
                              ),
                              label: Text(isHidden ? "Unhide" : "Hide"),
                              onPressed: () {
                                ref
                                    .read(faqListNotifierProvider.notifier)
                                    .updateFaqStatus(
                                      item.id,
                                      isHidden ? 'Active' : 'Hidden',
                                    );
                              },
                            ),
                            TextButton.icon(
                              icon: const Icon(LucideIcons.edit3, size: 16),
                              label: const Text("Edit"),
                              onPressed: () => _showFaqDialog(context, faq: item),
                            ),
                            TextButton.icon(
                              icon: const Icon(
                                LucideIcons.trash2,
                                size: 16,
                                color: AppColors.error,
                              ),
                              label: const Text("Delete", style: TextStyle(color: AppColors.error)),
                              onPressed: () => ref
                                  .read(faqListNotifierProvider.notifier)
                                  .deleteFaq(item.id),
                            ),
                          ],
                        ),
                      ],
                    ),
                  );
                },
              );
            },
            loading: () =>
                const DesktopSkeletonList(itemCount: 4, itemHeight: 65),
            error: (e, s) => Text("Error: $e"),
          ),
        ),
      ],
    );
  }

  // 5. Shortcuts
  Widget _buildShortcutsTab() {
    final shortcutsAsync = ref.watch(shortcutListNotifierProvider);

    return Column(
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            _buildHeader("Keyboard Shortcuts Management"),
            ElevatedButton.icon(
              onPressed: null,
              icon: const Icon(LucideIcons.plus, size: 16),
              label: const Text("Add Shortcut"),
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF6366F1),
                foregroundColor: Colors.white,
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        Expanded(
          child: shortcutsAsync.when(
            data: (shortcuts) {
              if (shortcuts.isEmpty) {
                return const Center(
                  child: Text("No Shortcuts in SQLite database."),
                );
              }
              return ListView.builder(
                itemCount: shortcuts.length,
                itemBuilder: (context, index) {
                  final item = shortcuts[index];
                  // Parse keys if separated by '+'
                  final keys = item.shortcutKey.split('+').map((s) => s.trim()).toList();

                  return Card(
                    margin: const EdgeInsets.only(bottom: 10),
                    color: widget.isDark ? AppColors.surfaceDark : Colors.white,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 16),
                      child: Row(
                        children: [
                          Expanded(
                            flex: 2,
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  item.action,
                                  style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  item.description,
                                  style: const TextStyle(fontSize: 12, color: Colors.grey),
                                ),
                              ],
                            ),
                          ),
                          Expanded(
                            flex: 1,
                            child: Wrap(
                              spacing: 4,
                              children: keys.map((k) => Chip(
                                label: Text(k, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12)),
                                backgroundColor: widget.isDark ? Colors.grey[800] : Colors.grey[200],
                                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(4)),
                              )).toList(),
                            ),
                          ),
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              IconButton(
                                icon: const Icon(LucideIcons.edit3, size: 18),
                                onPressed: () =>
                                    _showShortcutDialog(context, shortcut: item),
                              ),
                              IconButton(
                                icon: const Icon(
                                  LucideIcons.trash2,
                                  size: 18,
                                  color: AppColors.error,
                                ),
                                onPressed: () => ref
                                    .read(shortcutListNotifierProvider.notifier)
                                    .deleteShortcut(item.id),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  );
                },
              );
            },
            loading: () =>
                const DesktopSkeletonList(itemCount: 4, itemHeight: 65),
            error: (e, s) => Text("Error: $e"),
          ),
        ),
      ],
    );
  }

  // 6. Support Settings
  // ignore: unused_element
  Widget _buildSupportTab(SupportSettingsModel supp) {
    return _buildSettingsCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _buildHeader("Support Settings (sqflite)"),
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(child: _buildField("Support Email", _suppEmailCtrl)),
              const SizedBox(width: 16),
              Expanded(child: _buildField("Support Phone", _suppPhoneCtrl)),
            ],
          ),
          const SizedBox(height: 16),
          _buildField("Working Hours", _suppHoursCtrl),
          const SizedBox(height: 16),
          _buildField("Departments (comma-separated)", _suppDeptsCtrl),
          const SizedBox(height: 16),
          _buildField("Ticket Categories (comma-separated)", _suppCatsCtrl),
          const SizedBox(height: 16),
          _buildField("Priority Levels", _suppPriosCtrl),
          const SizedBox(height: 16),
          _buildField("Auto Reply Message", _suppAutoReplyCtrl, maxLines: 2),
          const SizedBox(height: 24),
          ElevatedButton.icon(
            onPressed: () async {
              final updated = supp.copyWith(
                supportEmail: _suppEmailCtrl.text.trim(),
                supportPhone: _suppPhoneCtrl.text.trim(),
                workingHours: _suppHoursCtrl.text.trim(),
                departments: _suppDeptsCtrl.text.trim(),
                ticketCategories: _suppCatsCtrl.text.trim(),
                priorityLevels: _suppPriosCtrl.text.trim(),
                autoReplyMessage: _suppAutoReplyCtrl.text.trim(),
              );
              await ref
                  .read(supportSettingsNotifierProvider.notifier)
                  .updateSupport(updated);
              _showToast("Support Settings saved to SQLite!");
            },
            icon: const Icon(LucideIcons.save, size: 16),
            label: const Text("Save Support Settings"),
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFF6366F1),
              foregroundColor: Colors.white,
            ),
          ),
        ],
      ),
    );
  }

  // 7. Feedback Settings
  // ignore: unused_element
  Widget _buildFeedbackTab(FeedbackSettingsModel fb) {
    return _buildSettingsCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _buildHeader("Feedback Settings (sqflite)"),
          const SizedBox(height: 16),
          SwitchListTile(
            title: const Text("Enable Star Rating"),
            value: _fbEnableRating,
            activeThumbColor: const Color(0xFF6366F1),
            onChanged: null,
          ),
          SwitchListTile(
            title: const Text("Enable Comments"),
            value: _fbEnableComments,
            activeThumbColor: const Color(0xFF6366F1),
            onChanged: null,
          ),
          SwitchListTile(
            title: const Text("Allow Screenshots"),
            value: _fbAllowScreenshot,
            activeThumbColor: const Color(0xFF6366F1),
            onChanged: null,
          ),
          SwitchListTile(
            title: const Text("Allow Anonymous Feedback"),
            value: _fbAnonymous,
            activeThumbColor: const Color(0xFF6366F1),
            onChanged: null,
          ),
          const SizedBox(height: 16),
          _buildField("Feedback Categories", _fbCatsCtrl),
          const SizedBox(height: 24),
          ElevatedButton.icon(
            onPressed: () async {
              final updated = fb.copyWith(
                enableRating: _fbEnableRating,
                enableComments: _fbEnableComments,
                allowScreenshot: _fbAllowScreenshot,
                anonymousFeedback: _fbAnonymous,
                feedbackCategories: _fbCatsCtrl.text.trim(),
              );
              await ref
                  .read(feedbackSettingsNotifierProvider.notifier)
                  .updateFeedback(updated);
              _showToast("Feedback Settings saved to SQLite!");
            },
            icon: const Icon(LucideIcons.save, size: 16),
            label: const Text("Save Feedback Settings"),
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFF6366F1),
              foregroundColor: Colors.white,
            ),
          ),
        ],
      ),
    );
  }

  // 8. Visibility Settings
  // ignore: unused_element
  Widget _buildVisibilityTab(AsyncValue<VisibilitySettingsModel> visAsync) {
    return visAsync.when(
      data: (vis) => _buildSettingsCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _buildHeader("Application Information Visibility Switches"),
            const SizedBox(height: 8),
            Text(
              "Disabling any switch automatically updates the Application Information Panel in real-time.",
              style: TextStyle(
                fontSize: 12,
                color: widget.isDark ? Colors.white54 : Colors.black54,
              ),
            ),
            const SizedBox(height: 16),
            SwitchListTile(
              title: const Text("Show About"),
              subtitle: const Text("Display About option in footer menu"),
              value: vis.showAbout,
              activeThumbColor: const Color(0xFF6366F1),
              onChanged: null,
            ),
            SwitchListTile(
              title: const Text("Show Help Center"),
              subtitle: const Text("Display Help Center option in footer menu"),
              value: vis.showHelpCenter,
              activeThumbColor: const Color(0xFF6366F1),
              onChanged: null,
            ),
            SwitchListTile(
              title: const Text("Show FAQ"),
              subtitle: const Text("Display FAQ option in footer menu"),
              value: vis.showFAQ,
              activeThumbColor: const Color(0xFF6366F1),
              onChanged: null,
            ),
            SwitchListTile(
              title: const Text("Show Keyboard Shortcuts"),
              subtitle: const Text("Display Shortcuts option in footer menu"),
              value: vis.showKeyboardShortcuts,
              activeThumbColor: const Color(0xFF6366F1),
              onChanged: null,
            ),
            SwitchListTile(
              title: const Text("Show Support"),
              subtitle: const Text("Display Support option in footer menu"),
              value: vis.showSupport,
              activeThumbColor: const Color(0xFF6366F1),
              onChanged: null,
            ),
            SwitchListTile(
              title: const Text("Show Feedback"),
              subtitle: const Text("Display Feedback option in footer menu"),
              value: vis.showFeedback,
              activeThumbColor: const Color(0xFF6366F1),
              onChanged: null,
            ),
          ],
        ),
      ),
      loading: () => const DesktopSkeletonList(itemCount: 6, itemHeight: 50),
      error: (e, s) => Text("Error: $e"),
    );
  }

  // Hoverable Settings Card Wrapper with Soft Shadow & Border Highlight
  Widget _buildSettingsCard({required Widget child}) {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(4),
      child: _HoverCardContainer(isDark: widget.isDark, child: child),
    );
  }

  // Helper Add/Edit Dialogs
  void _showFaqDialog(BuildContext context, {FaqModel? faq}) {
    final qCtrl = TextEditingController(text: faq?.question ?? '');
    final aCtrl = TextEditingController(text: faq?.answer ?? '');
    String role = faq?.role ?? 'Both';

    showWorkspaceDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(faq == null ? "Add FAQ" : "Edit FAQ"),
        content: StatefulBuilder(
          builder: (ctx, setStateDialog) => Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: qCtrl,
                decoration: const InputDecoration(labelText: "Question"),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: aCtrl,
                maxLines: 2,
                decoration: const InputDecoration(labelText: "Answer"),
              ),
              const SizedBox(height: 10),
              CustomOverlayDropdown<String>(
                label: 'Target Role',
                value: role,
                items: const ['Both', 'Admin', 'Employee'],
                itemLabel: (String val) {
                  switch (val) {
                    case 'Both': return 'Both (Admin & Employee)';
                    case 'Admin': return 'Admin Only';
                    case 'Employee': return 'Employee Only';
                    default: return val;
                  }
                },
                isDark: Theme.of(context).brightness == Brightness.dark,
                onChanged: (val) => setStateDialog(() => role = val),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text("Cancel"),
          ),
          ElevatedButton(
            onPressed: () {
              final now = DateTime.now().toIso8601String();
              final newFaq = FaqModel(
                id: faq?.id ?? 'faq_${DateTime.now().millisecondsSinceEpoch}',
                question: qCtrl.text.trim(),
                answer: aCtrl.text.trim(),
                role: role,
                createdAt: faq?.createdAt ?? now,
                updatedAt: now,
              );
              ref.read(faqListNotifierProvider.notifier).saveFaq(newFaq);
              Navigator.pop(ctx);
            },
            child: const Text("Save"),
          ),
        ],
      ),
    );
  }

  void _showShortcutDialog(
    BuildContext context, {
    KeyboardShortcutModel? shortcut,
  }) {
    final keyCtrl = TextEditingController(text: shortcut?.shortcutKey ?? '');
    final actionCtrl = TextEditingController(text: shortcut?.action ?? '');
    final descCtrl = TextEditingController(text: shortcut?.description ?? '');
    String role = shortcut?.role ?? 'Both';

    showWorkspaceDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(
          shortcut == null ? "Add Keyboard Shortcut" : "Edit Shortcut",
        ),
        content: StatefulBuilder(
          builder: (ctx, setStateDialog) => Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: keyCtrl,
                decoration: const InputDecoration(
                  labelText: "Key (e.g. Ctrl + K)",
                ),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: actionCtrl,
                decoration: const InputDecoration(labelText: "Action Name"),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: descCtrl,
                decoration: const InputDecoration(labelText: "Description"),
              ),
              const SizedBox(height: 10),
              CustomOverlayDropdown<String>(
                label: 'Target Role',
                value: role,
                items: const ['Both', 'Admin', 'Employee'],
                itemLabel: (String val) {
                  switch (val) {
                    case 'Both': return 'Both (Admin & Employee)';
                    case 'Admin': return 'Admin Only';
                    case 'Employee': return 'Employee Only';
                    default: return val;
                  }
                },
                isDark: Theme.of(context).brightness == Brightness.dark,
                onChanged: (val) => setStateDialog(() => role = val),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text("Cancel"),
          ),
          ElevatedButton(
            onPressed: () {
              final now = DateTime.now().toIso8601String();
              final newShortcut = KeyboardShortcutModel(
                id:
                    shortcut?.id ??
                    'ks_${DateTime.now().millisecondsSinceEpoch}',
                shortcutKey: keyCtrl.text.trim(),
                action: actionCtrl.text.trim(),
                description: descCtrl.text.trim(),
                role: role,
                createdAt: shortcut?.createdAt ?? now,
                updatedAt: now,
              );
              ref
                  .read(shortcutListNotifierProvider.notifier)
                  .saveShortcut(newShortcut);
              Navigator.pop(ctx);
            },
            child: const Text("Save"),
          ),
        ],
      ),
    );
  }

  Widget _buildHeader(String title) {
    return Text(
      title,
      style: TextStyle(
        fontSize: 16,
        fontWeight: FontWeight.bold,
        color: widget.isDark ? Colors.white : AppColors.textPrimaryLight,
      ),
    );
  }

  Widget _buildField(
    String label,
    TextEditingController controller, {
    int maxLines = 1,
  }) {
    return TextField(
      controller: controller,
      readOnly: true,
      maxLines: maxLines,
      decoration: InputDecoration(
        labelText: label,
        filled: true,
        fillColor: widget.isDark ? AppColors.surfaceDark : Colors.grey.shade50,
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
      ),
    );
  }

  void _showToast(String msg) {
    ToastService.success(
      context,
      msg,
      title: 'Updated',
      source: 'Settings',
    );
  }
}

class _HoverCardContainer extends StatefulWidget {
  final bool isDark;
  final Widget child;

  const _HoverCardContainer({required this.isDark, required this.child});

  @override
  State<_HoverCardContainer> createState() => _HoverCardContainerState();
}

class _HoverCardContainerState extends State<_HoverCardContainer> {
  bool _isHovered = false;

  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      onEnter: (_) { WidgetsBinding.instance.addPostFrameCallback((_) { if (mounted) setState(() => _isHovered = true); }); },
      onExit: (_) { WidgetsBinding.instance.addPostFrameCallback((_) { if (mounted) setState(() => _isHovered = false); }); },
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        curve: Curves.easeInOut,
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          color: widget.isDark ? AppColors.surfaceDark : Colors.white,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: _isHovered
                ? const Color(0xFF6366F1).withValues(alpha: 0.5)
                : (widget.isDark ? Colors.white12 : Colors.black12),
            width: _isHovered ? 1.5 : 1.0,
          ),
          boxShadow: [
            BoxShadow(
              color: _isHovered
                  ? const Color(0xFF6366F1).withValues(alpha: 0.12)
                  : Colors.black.withValues(alpha: 0.04),
              blurRadius: _isHovered ? 16 : 8,
              offset: Offset(0, _isHovered ? 6 : 2),
            ),
          ],
        ),
        child: widget.child,
      ),
    );
  }
}

