import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../models/company_profile_model.dart';
import '../models/about_information_model.dart';
import '../models/help_center_model.dart';
import '../models/faq_model.dart';
import '../models/keyboard_shortcut_model.dart';
import '../models/support_settings_model.dart';
import '../models/feedback_settings_model.dart';
import '../models/visibility_settings_model.dart';
import '../repositories/application_information_repository.dart';

final appInfoRepoProvider = Provider<ApplicationInformationRepository>((ref) {
  return ApplicationInformationRepositoryImpl();
});

// 1. Company Profile Notifier
class CompanyProfileNotifier extends AsyncNotifier<CompanyProfileModel> {
  @override
  Future<CompanyProfileModel> build() async {
    final repo = ref.watch(appInfoRepoProvider);
    return await repo.getCompanyProfile();
  }

  Future<void> updateProfile(CompanyProfileModel profile) async {
    state = const AsyncValue.loading();
    state = await AsyncValue.guard(() async {
      final repo = ref.read(appInfoRepoProvider);
      await repo.updateCompanyProfile(profile);
      return profile;
    });
  }
}

final companyProfileNotifierProvider =
    AsyncNotifierProvider<CompanyProfileNotifier, CompanyProfileModel>(
      CompanyProfileNotifier.new,
    );

// 2. About Information Notifier
class AboutInformationNotifier extends AsyncNotifier<AboutInformationModel> {
  @override
  Future<AboutInformationModel> build() async {
    final repo = ref.watch(appInfoRepoProvider);
    return await repo.getAboutInformation();
  }

  Future<void> updateAbout(AboutInformationModel about) async {
    state = const AsyncValue.loading();
    state = await AsyncValue.guard(() async {
      final repo = ref.read(appInfoRepoProvider);
      await repo.updateAboutInformation(about);
      return about;
    });
  }
}

final aboutInformationNotifierProvider =
    AsyncNotifierProvider<AboutInformationNotifier, AboutInformationModel>(
      AboutInformationNotifier.new,
    );

// 3. Help Center Notifier
class HelpCenterNotifier extends AsyncNotifier<HelpCenterModel> {
  @override
  Future<HelpCenterModel> build() async {
    final repo = ref.watch(appInfoRepoProvider);
    return await repo.getHelpCenter();
  }

  Future<void> updateHelp(HelpCenterModel help) async {
    state = const AsyncValue.loading();
    state = await AsyncValue.guard(() async {
      final repo = ref.read(appInfoRepoProvider);
      await repo.updateHelpCenter(help);
      return help;
    });
  }
}

final helpCenterNotifierProvider =
    AsyncNotifierProvider<HelpCenterNotifier, HelpCenterModel>(
      HelpCenterNotifier.new,
    );

// 4. FAQ Notifier
class FaqListNotifier extends AsyncNotifier<List<FaqModel>> {
  @override
  Future<List<FaqModel>> build() async {
    final repo = ref.watch(appInfoRepoProvider);
    return await repo.getFaqs();
  }

  Future<void> saveFaq(FaqModel faq) async {
    state = const AsyncValue.loading();
    state = await AsyncValue.guard(() async {
      final repo = ref.read(appInfoRepoProvider);
      await repo.saveFaq(faq);
      return await repo.getFaqs();
    });
  }

  Future<void> deleteFaq(String id) async {
    state = const AsyncValue.loading();
    state = await AsyncValue.guard(() async {
      final repo = ref.read(appInfoRepoProvider);
      await repo.deleteFaq(id);
      return await repo.getFaqs();
    });
  }

  Future<void> updateFaqStatus(String id, String status) async {
    state = const AsyncValue.loading();
    state = await AsyncValue.guard(() async {
      final repo = ref.read(appInfoRepoProvider);
      await repo.updateFaqStatus(id, status);
      return await repo.getFaqs();
    });
  }
}

final faqListNotifierProvider =
    AsyncNotifierProvider<FaqListNotifier, List<FaqModel>>(FaqListNotifier.new);

// 5. Keyboard Shortcut Notifier
class ShortcutListNotifier extends AsyncNotifier<List<KeyboardShortcutModel>> {
  @override
  Future<List<KeyboardShortcutModel>> build() async {
    final repo = ref.watch(appInfoRepoProvider);
    return await repo.getKeyboardShortcuts();
  }

  Future<void> saveShortcut(KeyboardShortcutModel shortcut) async {
    state = const AsyncValue.loading();
    state = await AsyncValue.guard(() async {
      final repo = ref.read(appInfoRepoProvider);
      await repo.saveKeyboardShortcut(shortcut);
      return await repo.getKeyboardShortcuts();
    });
  }

  Future<void> deleteShortcut(String id) async {
    state = const AsyncValue.loading();
    state = await AsyncValue.guard(() async {
      final repo = ref.read(appInfoRepoProvider);
      await repo.deleteKeyboardShortcut(id);
      return await repo.getKeyboardShortcuts();
    });
  }
}

final shortcutListNotifierProvider =
    AsyncNotifierProvider<ShortcutListNotifier, List<KeyboardShortcutModel>>(
      ShortcutListNotifier.new,
    );

// 6. Support Settings Notifier
class SupportSettingsNotifier extends AsyncNotifier<SupportSettingsModel> {
  @override
  Future<SupportSettingsModel> build() async {
    final repo = ref.watch(appInfoRepoProvider);
    return await repo.getSupportSettings();
  }

  Future<void> updateSupport(SupportSettingsModel support) async {
    state = const AsyncValue.loading();
    state = await AsyncValue.guard(() async {
      final repo = ref.read(appInfoRepoProvider);
      await repo.updateSupportSettings(support);
      return support;
    });
  }
}

final supportSettingsNotifierProvider =
    AsyncNotifierProvider<SupportSettingsNotifier, SupportSettingsModel>(
      SupportSettingsNotifier.new,
    );

// 7. Feedback Settings Notifier
class FeedbackSettingsNotifier extends AsyncNotifier<FeedbackSettingsModel> {
  @override
  Future<FeedbackSettingsModel> build() async {
    final repo = ref.watch(appInfoRepoProvider);
    return await repo.getFeedbackSettings();
  }

  Future<void> updateFeedback(FeedbackSettingsModel feedback) async {
    state = const AsyncValue.loading();
    state = await AsyncValue.guard(() async {
      final repo = ref.read(appInfoRepoProvider);
      await repo.updateFeedbackSettings(feedback);
      return feedback;
    });
  }
}

final feedbackSettingsNotifierProvider =
    AsyncNotifierProvider<FeedbackSettingsNotifier, FeedbackSettingsModel>(
      FeedbackSettingsNotifier.new,
    );

// 8. Visibility Settings Notifier
class VisibilitySettingsNotifier
    extends AsyncNotifier<VisibilitySettingsModel> {
  @override
  Future<VisibilitySettingsModel> build() async {
    final repo = ref.watch(appInfoRepoProvider);
    return await repo.getVisibilitySettings();
  }

  Future<void> updateVisibility(VisibilitySettingsModel visibility) async {
    state = const AsyncValue.loading();
    state = await AsyncValue.guard(() async {
      final repo = ref.read(appInfoRepoProvider);
      await repo.updateVisibilitySettings(visibility);
      return visibility;
    });
  }
}

final visibilitySettingsNotifierProvider =
    AsyncNotifierProvider<VisibilitySettingsNotifier, VisibilitySettingsModel>(
      VisibilitySettingsNotifier.new,
    );
