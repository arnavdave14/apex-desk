import 'dart:async';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/legacy.dart'
    show StateNotifier, StateNotifierProvider;
import '../services/network_presence_service.dart';
import '../models/attendance_model.dart';
import 'attendance_provider.dart';
import 'settings_provider.dart';

final networkPresenceServiceProvider = Provider<NetworkPresenceService>((ref) {
  return NetworkPresenceService();
});

class NetworkPresenceNotifier extends StateNotifier<AsyncValue<PresenceResult>> {
  final Ref _ref;
  final NetworkPresenceService _service;
  Timer? _pollingTimer;

  NetworkPresenceNotifier(this._ref, this._service)
      : super(const AsyncValue.loading()) {
    checkPresence();
    // Poll every 10 seconds so changing Wi-Fi is detected quickly
    _pollingTimer = Timer.periodic(const Duration(seconds: 10), (_) {
      checkPresence();
    });

    // React immediately if admin settings or attendance data change
    _ref.listen<CompanySettings>(companySettingsProvider, (_, __) {
      checkPresence();
    });
    _ref.listen(attendanceProvider, (_, __) {
      checkPresence();
    });
  }

  Future<void> checkPresence() async {
    try {
      final companySettings = _ref.read(companySettingsProvider);
      final attendance = _ref.read(attendanceProvider);
      final dashSettings = attendance.dashboardData?.officeSettings;

      final effectiveSsid = (companySettings.officeWifiSsid != null &&
              companySettings.officeWifiSsid!.trim().isNotEmpty)
          ? companySettings.officeWifiSsid!.trim()
          : dashSettings?.officeWifiSsid?.trim();

      final effectiveBssid = (companySettings.officeWifiBssid != null &&
              companySettings.officeWifiBssid!.trim().isNotEmpty)
          ? companySettings.officeWifiBssid!.trim()
          : dashSettings?.officeWifiBssid?.trim();

      final effectiveIpRange = (companySettings.officeIpRange != null &&
              companySettings.officeIpRange!.trim().isNotEmpty)
          ? companySettings.officeIpRange!.trim()
          : dashSettings?.officeIpRange?.trim();

      final settings = OfficeSettingsDataModel(
        workDayStart: dashSettings?.workDayStart ?? companySettings.officeWorkingHoursStart,
        workDayEnd: dashSettings?.workDayEnd ?? companySettings.officeWorkingHoursEnd,
        lateGraceMinutes: dashSettings?.lateGraceMinutes ?? companySettings.gracePeriodMins,
        halfDayMinimumHours: dashSettings?.halfDayMinimumHours ?? companySettings.halfDayThresholdHours,
        weeklyOffDays: dashSettings?.weeklyOffDays ?? companySettings.weeklyOff.join(','),
        overtimeEnabled: dashSettings?.overtimeEnabled ?? companySettings.overtimeEnabled,
        weekoffOvertimeEnabled: dashSettings?.weekoffOvertimeEnabled ?? companySettings.weekoffOvertimeEnabled,
        timezone: dashSettings?.timezone ?? 'Asia/Kolkata',
        officeWifiSsid: effectiveSsid,
        officeWifiBssid: effectiveBssid,
        officeIpRange: effectiveIpRange,
        allowWfh: companySettings.allowWfh,
        requireWfhApproval: companySettings.requireWfhApproval,
      );

      final result = await _service.evaluatePresence(settings);
      if (mounted) {
        state = AsyncValue.data(result);
      }
    } catch (e, st) {
      if (mounted) {
        state = AsyncValue.error(e, st);
      }
    }
  }

  Future<Map<String, String?>> captureCurrent() async {
    return await _service.captureCurrentNetwork();
  }

  @override
  void dispose() {
    _pollingTimer?.cancel();
    super.dispose();
  }
}

final networkPresenceProvider =
    StateNotifierProvider<NetworkPresenceNotifier, AsyncValue<PresenceResult>>((ref) {
  final service = ref.watch(networkPresenceServiceProvider);
  return NetworkPresenceNotifier(ref, service);
});
