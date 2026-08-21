class FaqModel {
  final String id;
  final String question;
  final String answer;
  final int displayOrder;
  final String role; // 'Admin', 'Employee', 'Both'
  final bool isVisible;
  final String createdAt;
  final String updatedAt;
  final String status; // 'Active', 'Hidden', 'Deleted'

  const FaqModel({
    required this.id,
    required this.question,
    required this.answer,
    this.displayOrder = 0,
    this.role = 'Both',
    this.isVisible = true,
    required this.createdAt,
    required this.updatedAt,
    this.status = 'Active',
  });

  factory FaqModel.fromMap(Map<String, dynamic> map) {
    final now = DateTime.now().toIso8601String();
    return FaqModel(
      id: map['id'] ?? '',
      question: map['question'] ?? '',
      answer: map['answer'] ?? '',
      displayOrder: map['displayOrder'] ?? 0,
      role: map['role'] ?? 'Both',
      isVisible: (map['isVisible'] is int)
          ? map['isVisible'] == 1
          : (map['isVisible'] ?? true),
      createdAt: map['createdAt'] ?? now,
      updatedAt: map['updatedAt'] ?? now,
      status: map['status'] ?? 'Active',
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'question': question,
      'answer': answer,
      'displayOrder': displayOrder,
      'role': role,
      'isVisible': isVisible ? 1 : 0,
      'createdAt': createdAt,
      'updatedAt': updatedAt,
      'status': status,
    };
  }

  FaqModel copyWith({
    String? id,
    String? question,
    String? answer,
    int? displayOrder,
    String? role,
    bool? isVisible,
    String? createdAt,
    String? updatedAt,
    String? status,
  }) {
    return FaqModel(
      id: id ?? this.id,
      question: question ?? this.question,
      answer: answer ?? this.answer,
      displayOrder: displayOrder ?? this.displayOrder,
      role: role ?? this.role,
      isVisible: isVisible ?? this.isVisible,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? DateTime.now().toIso8601String(),
      status: status ?? this.status,
    );
  }
}
