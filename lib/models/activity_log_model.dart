
class ActivityLogModel {
  final String id;
  final String module;
  final String description;
  final String performedBy;
  final DateTime timestamp;

  ActivityLogModel({
    required this.id,
    required this.module,
    required this.description,
    required this.performedBy,
    required this.timestamp,
  });

  factory ActivityLogModel.fromMap(Map<String, dynamic> data) {
    return ActivityLogModel(
      id: data['id'] as String,
      module: data['module'] as String,
      description: data['description'] as String,
      performedBy: data['performedBy'] as String,
      timestamp: DateTime.parse(data['timestamp'] as String),
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'module': module,
      'description': description,
      'performedBy': performedBy,
      'timestamp': timestamp.toIso8601String(),
    };
  }
}
