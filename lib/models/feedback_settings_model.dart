class FeedbackSettingsModel {
  final String id;
  final bool enableRating;
  final bool enableComments;
  final bool allowScreenshot;
  final bool anonymousFeedback;
  final String feedbackCategories;
  final String createdAt;
  final String updatedAt;
  final String status;

  const FeedbackSettingsModel({
    required this.id,
    this.enableRating = true,
    this.enableComments = true,
    this.allowScreenshot = true,
    this.anonymousFeedback = true,
    required this.feedbackCategories,
    required this.createdAt,
    required this.updatedAt,
    this.status = 'Active',
  });

  factory FeedbackSettingsModel.fromMap(Map<String, dynamic> map) {
    final now = DateTime.now().toIso8601String();
    return FeedbackSettingsModel(
      id: map['id'] ?? 'fb_default',
      enableRating: (map['enableRating'] is int)
          ? map['enableRating'] == 1
          : (map['enableRating'] ?? true),
      enableComments: (map['enableComments'] is int)
          ? map['enableComments'] == 1
          : (map['enableComments'] ?? true),
      allowScreenshot: (map['allowScreenshot'] is int)
          ? map['allowScreenshot'] == 1
          : (map['allowScreenshot'] ?? true),
      anonymousFeedback: (map['anonymousFeedback'] is int)
          ? map['anonymousFeedback'] == 1
          : (map['anonymousFeedback'] ?? true),
      feedbackCategories:
          map['feedbackCategories'] ??
          'UI & Experience, Performance, Feature Idea, Bug Report',
      createdAt: map['createdAt'] ?? now,
      updatedAt: map['updatedAt'] ?? now,
      status: map['status'] ?? 'Active',
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'enableRating': enableRating ? 1 : 0,
      'enableComments': enableComments ? 1 : 0,
      'allowScreenshot': allowScreenshot ? 1 : 0,
      'anonymousFeedback': anonymousFeedback ? 1 : 0,
      'feedbackCategories': feedbackCategories,
      'createdAt': createdAt,
      'updatedAt': updatedAt,
      'status': status,
    };
  }

  FeedbackSettingsModel copyWith({
    String? id,
    bool? enableRating,
    bool? enableComments,
    bool? allowScreenshot,
    bool? anonymousFeedback,
    String? feedbackCategories,
    String? createdAt,
    String? updatedAt,
    String? status,
  }) {
    return FeedbackSettingsModel(
      id: id ?? this.id,
      enableRating: enableRating ?? this.enableRating,
      enableComments: enableComments ?? this.enableComments,
      allowScreenshot: allowScreenshot ?? this.allowScreenshot,
      anonymousFeedback: anonymousFeedback ?? this.anonymousFeedback,
      feedbackCategories: feedbackCategories ?? this.feedbackCategories,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? DateTime.now().toIso8601String(),
      status: status ?? this.status,
    );
  }
}
