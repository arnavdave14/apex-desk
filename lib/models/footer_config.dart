class InformationItem {
  final String title;
  final String actionId;
  final bool isVisible;

  InformationItem({
    required this.title,
    required this.actionId,
    this.isVisible = true,
  });

  factory InformationItem.fromJson(Map<String, dynamic> json) {
    return InformationItem(
      title: json['title'] as String,
      actionId: json['actionId'] as String,
      isVisible: json['isVisible'] as bool? ?? true,
    );
  }

  Map<String, dynamic> toJson() {
    return {'title': title, 'actionId': actionId, 'isVisible': isVisible};
  }
}

class SocialLink {
  final String name;
  final String url;
  final bool isVisible;

  SocialLink({required this.name, required this.url, this.isVisible = true});

  factory SocialLink.fromJson(Map<String, dynamic> json) {
    return SocialLink(
      name: json['name'] as String,
      url: json['url'] as String,
      isVisible: json['isVisible'] as bool? ?? true,
    );
  }

  Map<String, dynamic> toJson() {
    return {'name': name, 'url': url, 'isVisible': isVisible};
  }
}

class FooterConfig {
  final String companyName;
  final String subtitle;
  final String description;
  final String version;
  final bool isServerOnline;

  final String companyEmail;
  final String phoneNumber;
  final String officeAddress;

  final List<InformationItem> informationItems;
  final List<SocialLink> socialLinks;

  final bool showAbout;
  final bool showDocumentation;
  final bool showReleaseNotes;
  final bool showSupport;
  final bool showFeedback;
  final bool showSocialLinks;

  FooterConfig({
    required this.companyName,
    required this.subtitle,
    required this.description,
    required this.version,
    required this.isServerOnline,
    required this.companyEmail,
    required this.phoneNumber,
    required this.officeAddress,
    required this.informationItems,
    required this.socialLinks,
    this.showAbout = true,
    this.showDocumentation = true,
    this.showReleaseNotes = true,
    this.showSupport = true,
    this.showFeedback = true,
    this.showSocialLinks = true,
  });

  factory FooterConfig.initial() {
    return FooterConfig(
      companyName: "ApexDesk",
      subtitle: "Smart Office Management System",
      description:
          "One Platform for Attendance, Projects and Employee Management.",
      version: "Version 1.0.0",
      isServerOnline: true,
      companyEmail: "support@apexdesk.com",
      phoneNumber: "+1 (555) 123-4567",
      officeAddress: "123 Business Avenue, Tech District\nNew York, NY 10001",
      informationItems: [
        InformationItem(title: "About", actionId: "about"),
        InformationItem(title: "Documentation", actionId: "documentation"),
        InformationItem(title: "Release Notes", actionId: "release_notes"),
        InformationItem(title: "Support", actionId: "support"),
        InformationItem(title: "Feedback", actionId: "feedback"),
      ],
      socialLinks: [
        SocialLink(name: "Website", url: "https://example.com"),
        SocialLink(name: "LinkedIn", url: "https://linkedin.com"),
        SocialLink(name: "Instagram", url: "https://instagram.com"),
        SocialLink(name: "Facebook", url: "https://facebook.com"),
        SocialLink(name: "GitHub", url: "https://github.com"),
      ],
    );
  }

  factory FooterConfig.fromJson(Map<String, dynamic> json) {
    return FooterConfig(
      companyName: json['companyName'] as String? ?? "ApexDesk",
      subtitle: json['subtitle'] as String? ?? "Smart Office Management System",
      description:
          json['description'] as String? ??
          "One Platform for Attendance, Projects and Employee Management.",
      version: json['version'] as String? ?? "Version 1.0.0",
      isServerOnline: json['isServerOnline'] as bool? ?? true,
      companyEmail: json['companyEmail'] as String? ?? "support@apexdesk.com",
      phoneNumber: json['phoneNumber'] as String? ?? "+1 (555) 123-4567",
      officeAddress:
          json['officeAddress'] as String? ??
          "123 Business Avenue, Tech District\nNew York, NY 10001",
      informationItems:
          (json['informationItems'] as List<dynamic>?)
              ?.map((e) => InformationItem.fromJson(e as Map<String, dynamic>))
              .toList() ??
          [],
      socialLinks:
          (json['socialLinks'] as List<dynamic>?)
              ?.map((e) => SocialLink.fromJson(e as Map<String, dynamic>))
              .toList() ??
          [],
      showAbout: json['showAbout'] as bool? ?? true,
      showDocumentation: json['showDocumentation'] as bool? ?? true,
      showReleaseNotes: json['showReleaseNotes'] as bool? ?? true,
      showSupport: json['showSupport'] as bool? ?? true,
      showFeedback: json['showFeedback'] as bool? ?? true,
      showSocialLinks: json['showSocialLinks'] as bool? ?? true,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'companyName': companyName,
      'subtitle': subtitle,
      'description': description,
      'version': version,
      'isServerOnline': isServerOnline,
      'companyEmail': companyEmail,
      'phoneNumber': phoneNumber,
      'officeAddress': officeAddress,
      'informationItems': informationItems.map((e) => e.toJson()).toList(),
      'socialLinks': socialLinks.map((e) => e.toJson()).toList(),
      'showAbout': showAbout,
      'showDocumentation': showDocumentation,
      'showReleaseNotes': showReleaseNotes,
      'showSupport': showSupport,
      'showFeedback': showFeedback,
      'showSocialLinks': showSocialLinks,
    };
  }
}
