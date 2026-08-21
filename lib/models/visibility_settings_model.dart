class VisibilitySettingsModel {
  final String id;
  final bool showAbout;
  final bool showHelpCenter;
  final bool showFAQ;
  final bool showKeyboardShortcuts;
  final bool showSupport;
  final bool showFeedback;
  final String createdAt;
  final String updatedAt;
  final String status;

  const VisibilitySettingsModel({
    required this.id,
    this.showAbout = true,
    this.showHelpCenter = true,
    this.showFAQ = true,
    this.showKeyboardShortcuts = true,
    this.showSupport = true,
    this.showFeedback = true,
    required this.createdAt,
    required this.updatedAt,
    this.status = 'Active',
  });

  factory VisibilitySettingsModel.fromMap(Map<String, dynamic> map) {
    final now = DateTime.now().toIso8601String();
    return VisibilitySettingsModel(
      id: map['id'] ?? 'vis_default',
      showAbout: (map['showAbout'] is int)
          ? map['showAbout'] == 1
          : (map['showAbout'] ?? true),
      showHelpCenter: (map['showHelpCenter'] is int)
          ? map['showHelpCenter'] == 1
          : (map['showHelpCenter'] ?? true),
      showFAQ: (map['showFAQ'] is int)
          ? map['showFAQ'] == 1
          : (map['showFAQ'] ?? true),
      showKeyboardShortcuts: (map['showKeyboardShortcuts'] is int)
          ? map['showKeyboardShortcuts'] == 1
          : (map['showKeyboardShortcuts'] ?? true),
      showSupport: (map['showSupport'] is int)
          ? map['showSupport'] == 1
          : (map['showSupport'] ?? true),
      showFeedback: (map['showFeedback'] is int)
          ? map['showFeedback'] == 1
          : (map['showFeedback'] ?? true),
      createdAt: map['createdAt'] ?? now,
      updatedAt: map['updatedAt'] ?? now,
      status: map['status'] ?? 'Active',
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'showAbout': showAbout ? 1 : 0,
      'showHelpCenter': showHelpCenter ? 1 : 0,
      'showFAQ': showFAQ ? 1 : 0,
      'showKeyboardShortcuts': showKeyboardShortcuts ? 1 : 0,
      'showSupport': showSupport ? 1 : 0,
      'showFeedback': showFeedback ? 1 : 0,
      'createdAt': createdAt,
      'updatedAt': updatedAt,
      'status': status,
    };
  }

  VisibilitySettingsModel copyWith({
    String? id,
    bool? showAbout,
    bool? showHelpCenter,
    bool? showFAQ,
    bool? showKeyboardShortcuts,
    bool? showSupport,
    bool? showFeedback,
    String? createdAt,
    String? updatedAt,
    String? status,
  }) {
    return VisibilitySettingsModel(
      id: id ?? this.id,
      showAbout: showAbout ?? this.showAbout,
      showHelpCenter: showHelpCenter ?? this.showHelpCenter,
      showFAQ: showFAQ ?? this.showFAQ,
      showKeyboardShortcuts:
          showKeyboardShortcuts ?? this.showKeyboardShortcuts,
      showSupport: showSupport ?? this.showSupport,
      showFeedback: showFeedback ?? this.showFeedback,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? DateTime.now().toIso8601String(),
      status: status ?? this.status,
    );
  }
}
