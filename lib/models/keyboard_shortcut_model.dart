class KeyboardShortcutModel {
  final String id;
  final String shortcutKey;
  final String action;
  final String description;
  final String role; // 'Admin', 'Employee', 'Both'
  final int displayOrder;
  final bool isVisible;
  final String createdAt;
  final String updatedAt;
  final String status;

  const KeyboardShortcutModel({
    required this.id,
    required this.shortcutKey,
    required this.action,
    required this.description,
    this.role = 'Both',
    this.displayOrder = 0,
    this.isVisible = true,
    required this.createdAt,
    required this.updatedAt,
    this.status = 'Active',
  });

  factory KeyboardShortcutModel.fromMap(Map<String, dynamic> map) {
    final now = DateTime.now().toIso8601String();
    return KeyboardShortcutModel(
      id: map['id'] ?? '',
      shortcutKey: map['shortcutKey'] ?? '',
      action: map['action'] ?? '',
      description: map['description'] ?? '',
      role: map['role'] ?? 'Both',
      displayOrder: map['displayOrder'] ?? 0,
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
      'shortcutKey': shortcutKey,
      'action': action,
      'description': description,
      'role': role,
      'displayOrder': displayOrder,
      'isVisible': isVisible ? 1 : 0,
      'createdAt': createdAt,
      'updatedAt': updatedAt,
      'status': status,
    };
  }

  KeyboardShortcutModel copyWith({
    String? id,
    String? shortcutKey,
    String? action,
    String? description,
    String? role,
    int? displayOrder,
    bool? isVisible,
    String? createdAt,
    String? updatedAt,
    String? status,
  }) {
    return KeyboardShortcutModel(
      id: id ?? this.id,
      shortcutKey: shortcutKey ?? this.shortcutKey,
      action: action ?? this.action,
      description: description ?? this.description,
      role: role ?? this.role,
      displayOrder: displayOrder ?? this.displayOrder,
      isVisible: isVisible ?? this.isVisible,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? DateTime.now().toIso8601String(),
      status: status ?? this.status,
    );
  }
}
