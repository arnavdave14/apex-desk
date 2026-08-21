import 'dart:convert';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/company_profile_model.dart';
import '../models/about_information_model.dart';
import '../models/help_center_model.dart';
import '../models/faq_model.dart';
import '../models/keyboard_shortcut_model.dart';
import '../models/support_settings_model.dart';
import '../models/feedback_settings_model.dart';
import '../models/visibility_settings_model.dart';

abstract class ApplicationInformationRepository {
  // 1. Company Profile
  Future<CompanyProfileModel> getCompanyProfile();
  Future<void> updateCompanyProfile(CompanyProfileModel profile);

  // 2. About Information
  Future<AboutInformationModel> getAboutInformation();
  Future<void> updateAboutInformation(AboutInformationModel about);

  // 3. Help Center
  Future<HelpCenterModel> getHelpCenter();
  Future<void> updateHelpCenter(HelpCenterModel help);

  // 4. FAQ Management
  Future<List<FaqModel>> getFaqs({String? roleFilter});
  Future<void> saveFaq(FaqModel faq);
  Future<void> deleteFaq(String id);
  Future<void> updateFaqStatus(
    String id,
    String status,
  ); // Active, Hidden, Restore

  // 5. Keyboard Shortcuts
  Future<List<KeyboardShortcutModel>> getKeyboardShortcuts({
    String? roleFilter,
  });
  Future<void> saveKeyboardShortcut(KeyboardShortcutModel shortcut);
  Future<void> deleteKeyboardShortcut(String id);

  // 6. Support Settings
  Future<SupportSettingsModel> getSupportSettings();
  Future<void> updateSupportSettings(SupportSettingsModel support);

  // 7. Feedback Settings
  Future<FeedbackSettingsModel> getFeedbackSettings();
  Future<void> updateFeedbackSettings(FeedbackSettingsModel feedback);

  // 8. Visibility Settings
  Future<VisibilitySettingsModel> getVisibilitySettings();
  Future<void> updateVisibilitySettings(VisibilitySettingsModel visibility);
}

class ApplicationInformationRepositoryImpl
    implements ApplicationInformationRepository {

  Future<SharedPreferences> _getPrefs() async => await SharedPreferences.getInstance();

  @override
  Future<CompanyProfileModel> getCompanyProfile() async {
    final now = DateTime.now().toIso8601String();
    return CompanyProfileModel(
      id: 'cp_default',
      companyName: 'ApexDesk Technologies',
      tagline: 'Smart Enterprise Desktop Operations Suite',
      email: 'support@apexdesk.io',
      phone: '+1 (800) 555-0199',
      address: '100 Technology Plaza, Suite 400, San Francisco, CA',
      createdAt: now,
      updatedAt: now,
    );
  }

  @override
  Future<void> updateCompanyProfile(CompanyProfileModel profile) async {}

  @override
  Future<AboutInformationModel> getAboutInformation() async {
    final now = DateTime.now().toIso8601String();
    return AboutInformationModel(
      id: 'about_default',
      appDescription:
          'ApexDesk is a production-ready Windows desktop application built with Flutter and PostgreSQL.',
      mission:
          'Empower modern enterprise teams with lightning-fast desktop management tools.',
      vision:
          'To set the industry benchmark for enterprise desktop business software.',
      history:
          'Founded in 2024 to revolutionize enterprise office administration.',
      version: 'v2.5.0-Enterprise',
      copyright: '© 2026 ApexDesk Technologies. All rights reserved.',
      createdAt: now,
      updatedAt: now,
    );
  }

  @override
  Future<void> updateAboutInformation(AboutInformationModel about) async {}

  @override
  Future<HelpCenterModel> getHelpCenter() async {
    final now = DateTime.now().toIso8601String();
    return HelpCenterModel(
      id: 'help_default',
      employeeGuide:
          'Employee Guide: Log daily attendance, submit leave requests, view projects, and track tasks.',
      adminGuide:
          'Admin Guide: Full system control. Manage employees, approve leaves, generate performance invoices, and configure settings.',
      createdAt: now,
      updatedAt: now,
    );
  }

  @override
  Future<void> updateHelpCenter(HelpCenterModel help) async {}

  @override
  Future<List<FaqModel>> getFaqs({String? roleFilter}) async {
    return [];
  }

  @override
  Future<void> saveFaq(FaqModel faq) async {}

  @override
  Future<void> deleteFaq(String id) async {}

  @override
  Future<void> updateFaqStatus(String id, String status) async {}

  @override
  Future<List<KeyboardShortcutModel>> getKeyboardShortcuts({
    String? roleFilter,
  }) async {
    return [];
  }

  @override
  Future<void> saveKeyboardShortcut(KeyboardShortcutModel shortcut) async {}

  @override
  Future<void> deleteKeyboardShortcut(String id) async {}

  @override
  Future<SupportSettingsModel> getSupportSettings() async {
    final now = DateTime.now().toIso8601String();
    return SupportSettingsModel(
      id: 'supp_default',
      supportEmail: 'support@apexdesk.io',
      supportPhone: '+1 (800) 555-0199',
      workingHours: 'Mon - Fri: 09:00 AM - 06:00 PM EST',
      departments: 'Engineering, Accounting, HR, Operations, Sales',
      ticketCategories:
          'Technical Issue, Account Access, Payroll, Feature Request',
      priorityLevels: 'Low, Medium, High, Critical',
      autoReplyMessage: 'Thank you for reaching out to ApexDesk Support!',
      createdAt: now,
      updatedAt: now,
    );
  }

  @override
  Future<void> updateSupportSettings(SupportSettingsModel support) async {}

  @override
  Future<FeedbackSettingsModel> getFeedbackSettings() async {
    final now = DateTime.now().toIso8601String();
    return FeedbackSettingsModel(
      id: 'fb_default',
      feedbackCategories:
          'UI & Experience, Performance, Feature Idea, Bug Report',
      createdAt: now,
      updatedAt: now,
    );
  }

  @override
  Future<void> updateFeedbackSettings(FeedbackSettingsModel feedback) async {}

  @override
  Future<VisibilitySettingsModel> getVisibilitySettings() async {
    final now = DateTime.now().toIso8601String();
    return VisibilitySettingsModel(
      id: 'vis_default',
      createdAt: now,
      updatedAt: now,
    );
  }

  @override
  Future<void> updateVisibilitySettings(
    VisibilitySettingsModel visibility,
  ) async {}
}
