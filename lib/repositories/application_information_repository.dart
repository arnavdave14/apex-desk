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
    final now = DateTime.now().toIso8601String();
    return [
      FaqModel(
        id: 'faq_1',
        question: 'How to connect with the support team?',
        answer: 'You can connect with our support team by navigating to the Help Center tab and filling out the Support Contact Form. Alternatively, you can email us at aaravyaenterprises1@gmail.com or call 9893224689.',
        createdAt: now,
        updatedAt: now,
      ),
      FaqModel(
        id: 'faq_2',
        question: 'How do I add a new employee to the system?',
        answer: 'Navigate to the Employees module from the sidebar, click on "Add Employee", fill in the required personal and professional details, and click save. They will receive an email with their login credentials.',
        createdAt: now,
        updatedAt: now,
      ),
      FaqModel(
        id: 'faq_3',
        question: 'Can I customize the working hours?',
        answer: 'Yes, you can customize working hours for the entire organization or for specific departments under System Settings > Office Timings.',
        createdAt: now,
        updatedAt: now,
      ),
      FaqModel(
        id: 'faq_4',
        question: 'How do I generate a performance report?',
        answer: 'Go to the Reports section, select Performance Reports, choose the date range and the employee or department, and click Generate. You can export this to PDF or Excel.',
        createdAt: now,
        updatedAt: now,
      ),
    ];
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
    final now = DateTime.now().toIso8601String();
    return [
      KeyboardShortcutModel(
        id: 'ks_1',
        shortcutKey: 'Ctrl + S',
        action: 'Save Current Form',
        description: 'Saves the data in the currently active form or settings page.',
        createdAt: now,
        updatedAt: now,
      ),
      KeyboardShortcutModel(
        id: 'ks_2',
        shortcutKey: 'Ctrl + N',
        action: 'New Employee / Record',
        description: 'Opens the dialog to create a new employee or record depending on the active module.',
        createdAt: now,
        updatedAt: now,
      ),
      KeyboardShortcutModel(
        id: 'ks_3',
        shortcutKey: 'Ctrl + /',
        action: 'Global Search',
        description: 'Focuses the global search bar to quickly find employees, projects, or settings.',
        createdAt: now,
        updatedAt: now,
      ),
      KeyboardShortcutModel(
        id: 'ks_4',
        shortcutKey: 'Alt + H',
        action: 'Open Help Center',
        description: 'Quickly navigates to the Help Center from anywhere in the application.',
        createdAt: now,
        updatedAt: now,
      ),
      KeyboardShortcutModel(
        id: 'ks_5',
        shortcutKey: 'Ctrl + Shift + D',
        action: 'Toggle Dark Mode',
        description: 'Switches the application theme between light and dark modes.',
        createdAt: now,
        updatedAt: now,
      ),
    ];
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
