class AboutInformationModel {
  final String id;
  final String appDescription;
  final String mission;
  final String vision;
  final String history;
  final String version;
  final String copyright;
  final String createdAt;
  final String updatedAt;
  final String status;

  const AboutInformationModel({
    required this.id,
    required this.appDescription,
    required this.mission,
    required this.vision,
    required this.history,
    required this.version,
    required this.copyright,
    required this.createdAt,
    required this.updatedAt,
    this.status = 'Active',
  });

  factory AboutInformationModel.fromMap(Map<String, dynamic> map) {
    final now = DateTime.now().toIso8601String();
    return AboutInformationModel(
      id: map['id'] ?? 'about_default',
      appDescription:
          map['appDescription'] ??
          'ApexDesk is a production-ready Windows desktop application built with Flutter and SQLite.',
      mission:
          map['mission'] ??
          'Empower modern enterprise teams with lightning-fast, offline-first desktop management tools.',
      vision:
          map['vision'] ??
          'To set the industry benchmark for zero-cloud latency desktop business software.',
      history:
          map['history'] ??
          'Founded in 2024 to revolutionize enterprise office administration with local-first databases.',
      version: map['version'] ?? 'v2.5.0-Enterprise',
      copyright:
          map['copyright'] ??
          '© 2026 ApexDesk Technologies. All rights reserved.',
      createdAt: map['createdAt'] ?? now,
      updatedAt: map['updatedAt'] ?? now,
      status: map['status'] ?? 'Active',
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'appDescription': appDescription,
      'mission': mission,
      'vision': vision,
      'history': history,
      'version': version,
      'copyright': copyright,
      'createdAt': createdAt,
      'updatedAt': updatedAt,
      'status': status,
    };
  }

  AboutInformationModel copyWith({
    String? id,
    String? appDescription,
    String? mission,
    String? vision,
    String? history,
    String? version,
    String? copyright,
    String? createdAt,
    String? updatedAt,
    String? status,
  }) {
    return AboutInformationModel(
      id: id ?? this.id,
      appDescription: appDescription ?? this.appDescription,
      mission: mission ?? this.mission,
      vision: vision ?? this.vision,
      history: history ?? this.history,
      version: version ?? this.version,
      copyright: copyright ?? this.copyright,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? DateTime.now().toIso8601String(),
      status: status ?? this.status,
    );
  }
}
