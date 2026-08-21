import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../models/footer_config.dart';
import 'app_information_provider.dart';

final footerConfigProvider = FutureProvider<FooterConfig>((ref) async {
  final companyProfile = await ref.watch(companyProfileNotifierProvider.future);
  final aboutInfo = await ref.watch(aboutInformationNotifierProvider.future);
  final visibility = await ref.watch(visibilitySettingsNotifierProvider.future);

  final items = <InformationItem>[];

  if (visibility.showAbout) {
    items.add(InformationItem(title: "About", actionId: "about"));
  }
  if (visibility.showHelpCenter) {
    items.add(InformationItem(title: "Help Center", actionId: "help_center"));
  }
  if (visibility.showFAQ) {
    items.add(InformationItem(title: "FAQ", actionId: "faq"));
  }
  if (visibility.showKeyboardShortcuts) {
    items.add(
      InformationItem(
        title: "Keyboard Shortcuts",
        actionId: "keyboard_shortcuts",
      ),
    );
  }
  if (visibility.showSupport) {
    items.add(InformationItem(title: "Support", actionId: "support"));
  }
  if (visibility.showFeedback) {
    items.add(InformationItem(title: "Feedback", actionId: "feedback"));
  }

  return FooterConfig(
    companyName: companyProfile.companyName,
    subtitle: companyProfile.tagline,
    description: aboutInfo.appDescription,
    version: aboutInfo.version,
    isServerOnline: true,
    companyEmail: companyProfile.email,
    phoneNumber: companyProfile.phone,
    officeAddress: companyProfile.address,
    informationItems: items,
    socialLinks: [
      if (companyProfile.website != null && companyProfile.website!.isNotEmpty)
        SocialLink(name: "Website", url: companyProfile.website!),
      SocialLink(name: "Support Email", url: "mailto:${companyProfile.email}"),
    ],
  );
});
