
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
    DateTime parseDate(dynamic val) {
      if (val == null) return DateTime.now();
      if (val is DateTime) return val;
      try {
        return DateTime.parse(val.toString());
      } catch (_) {
        return DateTime.now();
      }
    }

    return ActivityLogModel(
      id: data['id']?.toString() ?? '',
      module: data['module'] as String? ?? data['action'] as String? ?? 'General',
      description: data['description'] as String? ?? data['details'] as String? ?? '',
      performedBy: data['performedBy'] as String? ?? data['performed_by'] as String? ?? 'System',
      timestamp: parseDate(data['timestamp'] ?? data['created_at']),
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
