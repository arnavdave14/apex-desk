import 'package:flutter/material.dart';
// Canonical Project Status
// =============================================================

enum ProjectStatus {
  pending,
  inProgress,
  review,
  completed,
  archived;

  String get label {
    switch (this) {
      case ProjectStatus.pending:
        return 'Pending';
      case ProjectStatus.inProgress:
        return 'In Progress';
      case ProjectStatus.review:
        return 'Review';
      case ProjectStatus.completed:
        return 'Completed';
      case ProjectStatus.archived:
        return 'Archived';
    }
  }

  String get displayName => label;

  Color get color {
    switch (this) {
      case ProjectStatus.pending:
        return const Color(0xFFF59E0B); // Amber
      case ProjectStatus.inProgress:
        return const Color(0xFF3B82F6); // Cobalt Blue
      case ProjectStatus.review:
        return const Color(0xFF8B5CF6); // Purple
      case ProjectStatus.completed:
        return const Color(0xFF10B981); // Emerald
      case ProjectStatus.archived:
        return const Color(0xFF64748B); // Slate
    }
  }

  Color get backgroundColor => color.withValues(alpha: 0.10);
  Color get borderColor => color.withValues(alpha: 0.28);

  static ProjectStatus fromString(String? val, {bool isArchived = false}) {
    if (isArchived) return ProjectStatus.archived;
    final s = (val ?? '').trim().toLowerCase();
    switch (s) {
      case 'in progress':
      case 'in_progress':
      case 'running':
      case 'active':
        return ProjectStatus.inProgress;
      case 'review':
      case 'in review':
        return ProjectStatus.review;
      case 'done':
      case 'completed':
      case 'finished':
        return ProjectStatus.completed;
      case 'archived':
        return ProjectStatus.archived;
      case 'pending':
      case 'todo':
      case 'to do':
      default:
        return ProjectStatus.pending;
    }
  }

  static String toCanonicalString(String? val, {bool isArchived = false}) {
    return fromString(val, isArchived: isArchived).label;
  }
}

// =============================================================
// Calculated Project Health
// =============================================================

enum ProjectHealth {
  onTrack,
  atRisk,
  overdue;

  String get label {
    switch (this) {
      case ProjectHealth.onTrack:
        return 'On Track';
      case ProjectHealth.atRisk:
        return 'At Risk';
      case ProjectHealth.overdue:
        return 'Overdue';
    }
  }

  String get explanation {
    switch (this) {
      case ProjectHealth.onTrack:
        return 'Progress and deadline are currently aligned.';
      case ProjectHealth.atRisk:
        return 'Deadline approaching with low task completion.';
      case ProjectHealth.overdue:
        return 'Project deadline has passed.';
    }
  }

  Color get color {
    switch (this) {
      case ProjectHealth.onTrack:
        return const Color(0xFF10B981); // Emerald
      case ProjectHealth.atRisk:
        return const Color(0xFFF59E0B); // Amber
      case ProjectHealth.overdue:
        return const Color(0xFFEF4444); // Red
    }
  }

  Color get backgroundColor => color.withValues(alpha: 0.10);
  Color get borderColor => color.withValues(alpha: 0.28);

  /// Centralized, deterministic Project Health calculation.
  /// Zero external AI dependency, zero performance overhead.
  static ProjectHealth calculate({
    required DateTime deadline,
    DateTime? startDate,
    required double progress,
    int totalTasks = 0,
    int completedTasks = 0,
    String status = 'Pending',
  }) {
    final canonicalStatus = ProjectStatus.fromString(status);
    if (canonicalStatus == ProjectStatus.completed || progress >= 100.0) {
      return ProjectHealth.onTrack;
    }

    final now = DateTime.now();
    if (now.isAfter(deadline)) {
      return ProjectHealth.overdue;
    }

    final daysRemaining = deadline.difference(now).inDays;
    final totalDays = startDate != null ? deadline.difference(startDate).inDays : 30;

    // High risk if <= 3 days remaining and less than 60% complete
    if (daysRemaining <= 3 && progress < 60.0) {
      return ProjectHealth.atRisk;
    }

    // High risk if in final 20% of timeline and progress is lagging significantly
    if (totalDays > 0 && (daysRemaining / totalDays < 0.20) && progress < 50.0) {
      return ProjectHealth.atRisk;
    }

    // Task-based risk: deadline is near and less than half the tasks are completed
    if (totalTasks > 0 && daysRemaining <= 5 && (completedTasks / totalTasks) < 0.5) {
      return ProjectHealth.atRisk;
    }

    return ProjectHealth.onTrack;
  }
}

// =============================================================
// Reusable Project Health Badge
// =============================================================

class ProjectHealthBadge extends StatelessWidget {
  final ProjectHealth health;
  final bool compact;

  const ProjectHealthBadge({
    super.key,
    required this.health,
    this.compact = false,
  });

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: health.explanation,
      waitDuration: const Duration(milliseconds: 300),
      child: Container(
        padding: EdgeInsets.symmetric(
          horizontal: compact ? 7 : 9,
          vertical: compact ? 2.5 : 4,
        ),
        decoration: BoxDecoration(
          color: health.backgroundColor,
          borderRadius: BorderRadius.circular(6),
          border: Border.all(color: health.borderColor),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 6,
              height: 6,
              decoration: BoxDecoration(
                color: health.color,
                shape: BoxShape.circle,
              ),
            ),
            const SizedBox(width: 5),
            Text(
              health.label,
              style: TextStyle(
                color: health.color,
                fontWeight: FontWeight.w700,
                fontSize: compact ? 10.5 : 11.5,
                letterSpacing: 0.2,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
