import '../models/activity_log_model.dart';

class DemoActivityLogsData {
  static List<ActivityLogModel> getLogs() {
    final now = DateTime.now();
    return [
      ActivityLogModel(
        id: 'act_101',
        module: 'Attendance',
        description: 'Aarav Sharma punched in on time at 09:18 AM (Desktop Client).',
        performedBy: 'Aarav Sharma',
        timestamp: DateTime(now.year, now.month, now.day, 9, 18),
      ),
      ActivityLogModel(
        id: 'act_102',
        module: 'Tasks',
        description: 'Completed Task: Design Payroll Report & Payslip Tax Breakdown.',
        performedBy: 'Ananya Patel',
        timestamp: DateTime(now.year, now.month, now.day, 8, 45),
      ),
      ActivityLogModel(
        id: 'act_103',
        module: 'Leads',
        description: 'New technology lead registered: Dr. Shalini Kothari (Shree Hospitals).',
        performedBy: 'Aman Singhania',
        timestamp: DateTime(now.year, now.month, now.day - 1, 17, 30),
      ),
      ActivityLogModel(
        id: 'act_104',
        module: 'Finance',
        description: 'Payment milestone of ₹75,000 recorded for Invoice INV-2026-001 (TechCorp).',
        performedBy: 'Pooja Singh',
        timestamp: DateTime(now.year, now.month, now.day - 1, 15, 10),
      ),
      ActivityLogModel(
        id: 'act_105',
        module: 'Leave',
        description: 'Divya Nair submitted Casual Leave application for 14-16 Aug.',
        performedBy: 'Divya Nair',
        timestamp: DateTime(now.year, now.month, now.day - 1, 11, 20),
      ),
      ActivityLogModel(
        id: 'act_106',
        module: 'Projects',
        description: 'Project "ApexDesk Office Suite" milestone achieved: 78% progress.',
        performedBy: 'Aman Singhania',
        timestamp: DateTime(now.year, now.month, now.day - 2, 16, 40),
      ),
      ActivityLogModel(
        id: 'act_107',
        module: 'System',
        description: 'Automatic SQLite database backup completed successfully (42.6 MB).',
        performedBy: 'System Cron',
        timestamp: DateTime(now.year, now.month, now.day - 2, 2, 0),
      ),
    ];
  }
}
