import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/legacy.dart'
    show StateNotifier, StateNotifierProvider;
import '../services/settings_service.dart';

// Settings Service Provider
final settingsServiceProvider = Provider<SettingsService>((ref) {
  return SettingsService();
});

// Theme Mode Provider
final themeModeProvider = StateNotifierProvider<ThemeModeNotifier, ThemeMode>((
  ref,
) {
  return ThemeModeNotifier();
});

class ThemeModeNotifier extends StateNotifier<ThemeMode> {
  ThemeModeNotifier() : super(ThemeMode.light) {
    _loadTheme();
  }

  Future<void> _loadTheme() async {
    final prefs = await SharedPreferences.getInstance();
    final savedTheme = prefs.getString('app_theme_mode');
    if (savedTheme == 'dark') {
      state = ThemeMode.dark;
    } else if (savedTheme == 'light') {
      state = ThemeMode.light;
    }
  }

  Future<void> setThemeMode(ThemeMode mode) async {
    state = mode;
    final prefs = await SharedPreferences.getInstance();
    if (mode == ThemeMode.dark) {
      await prefs.setString('app_theme_mode', 'dark');
    } else if (mode == ThemeMode.light) {
      await prefs.setString('app_theme_mode', 'light');
    } else {
      await prefs.setString('app_theme_mode', 'system');
    }
  }
}

// Company Settings State Model
class CompanySettings {
  final String companyName;
  final String companyShortName;
  final String appShortName;
  final String companyTagline;
  final String loginTagline;
  final String companyLogoUrl;
  final String loginImageUrl;
  final String contactEmail;
  final String supportPhone;
  final String officeAddress;
  final String gstinTaxId;
  final String defaultCurrency;
  final String officeWorkingHoursStart;
  final String officeWorkingHoursEnd;
  final int gracePeriodMins;
  final List<String> weeklyOff;
  final Map<String, List<String>> departmentWeeklyOff;
  final double halfDayThresholdHours;
  final double defaultPaidLeaves;
  final bool carryForwardLeaves;
  final bool sandwichLeaveEnabled;
  final bool autoApproveLeaveRequests;
  final bool overtimeEnabled;
  final bool weekoffOvertimeEnabled;
  final String? officeWifiSsid;
  final String? officeWifiBssid;
  final String? officeIpRange;
  final bool allowWfh;
  final bool requireWfhApproval;
  final bool enforceAttendanceLock;
  final String dateFormat;
  final String primaryAccentColor;
  final String appThemeMode; // "light", "dark", "system"
  final bool enableAnimations;
  final bool compactLayout;
  final bool isLoading;
  final String? errorMessage;

  CompanySettings({
    required this.companyName,
    required this.companyShortName,
    required this.appShortName,
    required this.companyTagline,
    required this.loginTagline,
    required this.companyLogoUrl,
    this.loginImageUrl = "",
    required this.contactEmail,
    required this.supportPhone,
    required this.officeAddress,
    required this.gstinTaxId,
    required this.defaultCurrency,
    required this.officeWorkingHoursStart,
    required this.officeWorkingHoursEnd,
    required this.gracePeriodMins,
    required this.weeklyOff,
    this.departmentWeeklyOff = const {},
    required this.halfDayThresholdHours,
    required this.defaultPaidLeaves,
    required this.carryForwardLeaves,
    this.sandwichLeaveEnabled = true,
    required this.autoApproveLeaveRequests,
    this.overtimeEnabled = true,
    this.weekoffOvertimeEnabled = true,
    this.officeWifiSsid,
    this.officeWifiBssid,
    this.officeIpRange,
    this.allowWfh = true,
    this.requireWfhApproval = false,
    this.enforceAttendanceLock = false,
    required this.dateFormat,
    required this.primaryAccentColor,
    required this.appThemeMode,
    this.enableAnimations = true,
    this.compactLayout = false,
    this.isLoading = false,
    this.errorMessage,
  });

  CompanySettings copyWith({
    String? companyName,
    String? companyShortName,
    String? appShortName,
    String? companyTagline,
    String? loginTagline,
    String? companyLogoUrl,
    String? loginImageUrl,
    String? contactEmail,
    String? supportPhone,
    String? officeAddress,
    String? gstinTaxId,
    String? defaultCurrency,
    String? officeWorkingHoursStart,
    String? officeWorkingHoursEnd,
    int? gracePeriodMins,
    List<String>? weeklyOff,
    Map<String, List<String>>? departmentWeeklyOff,
    double? halfDayThresholdHours,
    double? defaultPaidLeaves,
    bool? carryForwardLeaves,
    bool? sandwichLeaveEnabled,
    bool? autoApproveLeaveRequests,
    bool? overtimeEnabled,
    bool? weekoffOvertimeEnabled,
    String? officeWifiSsid,
    String? officeWifiBssid,
    String? officeIpRange,
    bool? allowWfh,
    bool? requireWfhApproval,
    bool? enforceAttendanceLock,
    String? dateFormat,
    String? primaryAccentColor,
    String? appThemeMode,
    bool? enableAnimations,
    bool? compactLayout,
    bool? isLoading,
    String? errorMessage,
  }) {
    return CompanySettings(
      companyName: companyName ?? this.companyName,
      companyShortName: companyShortName ?? this.companyShortName,
      appShortName: appShortName ?? this.appShortName,
      companyTagline: companyTagline ?? this.companyTagline,
      loginTagline: loginTagline ?? this.loginTagline,
      companyLogoUrl: companyLogoUrl ?? this.companyLogoUrl,
      loginImageUrl: loginImageUrl ?? this.loginImageUrl,
      contactEmail: contactEmail ?? this.contactEmail,
      supportPhone: supportPhone ?? this.supportPhone,
      officeAddress: officeAddress ?? this.officeAddress,
      gstinTaxId: gstinTaxId ?? this.gstinTaxId,
      defaultCurrency: defaultCurrency ?? this.defaultCurrency,
      officeWorkingHoursStart:
          officeWorkingHoursStart ?? this.officeWorkingHoursStart,
      officeWorkingHoursEnd:
          officeWorkingHoursEnd ?? this.officeWorkingHoursEnd,
      gracePeriodMins: gracePeriodMins ?? this.gracePeriodMins,
      weeklyOff: weeklyOff ?? this.weeklyOff,
      departmentWeeklyOff: departmentWeeklyOff ?? this.departmentWeeklyOff,
      halfDayThresholdHours:
          halfDayThresholdHours ?? this.halfDayThresholdHours,
      defaultPaidLeaves: defaultPaidLeaves ?? this.defaultPaidLeaves,
      carryForwardLeaves: carryForwardLeaves ?? this.carryForwardLeaves,
      sandwichLeaveEnabled: sandwichLeaveEnabled ?? this.sandwichLeaveEnabled,
      autoApproveLeaveRequests:
          autoApproveLeaveRequests ?? this.autoApproveLeaveRequests,
      overtimeEnabled: overtimeEnabled ?? this.overtimeEnabled,
      weekoffOvertimeEnabled:
          weekoffOvertimeEnabled ?? this.weekoffOvertimeEnabled,
      officeWifiSsid: officeWifiSsid ?? this.officeWifiSsid,
      officeWifiBssid: officeWifiBssid ?? this.officeWifiBssid,
      officeIpRange: officeIpRange ?? this.officeIpRange,
      allowWfh: allowWfh ?? this.allowWfh,
      requireWfhApproval: requireWfhApproval ?? this.requireWfhApproval,
      enforceAttendanceLock:
          enforceAttendanceLock ?? this.enforceAttendanceLock,
      dateFormat: dateFormat ?? this.dateFormat,
      primaryAccentColor: primaryAccentColor ?? this.primaryAccentColor,
      appThemeMode: appThemeMode ?? this.appThemeMode,
      enableAnimations: enableAnimations ?? this.enableAnimations,
      compactLayout: compactLayout ?? this.compactLayout,
      isLoading: isLoading ?? this.isLoading,
      errorMessage: errorMessage ?? this.errorMessage,
    );
  }

  String get displayCompanyName {
    final name = companyName.trim();
    if (name.isNotEmpty) return name;
    final shortName = companyShortName.trim();
    if (shortName.isNotEmpty) return shortName;
    final app = appShortName.trim();
    return app.isNotEmpty ? app : 'ApexDesk';
  }

  String get displayShortName {
    final shortName = companyShortName.trim();
    if (shortName.isNotEmpty) return shortName;
    final app = appShortName.trim();
    return app.isNotEmpty ? app : 'ApexDesk';
  }

  String get displayAppName {
    final app = appShortName.trim();
    if (app.isNotEmpty) return app;
    final shortName = companyShortName.trim();
    return shortName.isNotEmpty ? shortName : 'ApexDesk';
  }

  String get displayTagline {
    final tagline = companyTagline.trim();
    if (tagline.isNotEmpty) return tagline;
    final cleanLogin = loginTagline.replaceAll('\n', ' ').trim();
    return cleanLogin.isNotEmpty ? cleanLogin : 'Smart Office Solution';
  }

  Map<String, dynamic> toMap() {
    return {
      'companyName': companyName,
      'companyShortName': companyShortName,
      'appShortName': appShortName,
      'companyTagline': companyTagline,
      'loginTagline': loginTagline,
      'companyLogoUrl': companyLogoUrl,
      'loginImageUrl': loginImageUrl,
      'contactEmail': contactEmail,
      'supportPhone': supportPhone,
      'officeAddress': officeAddress,
      'gstinTaxId': gstinTaxId,
      'defaultCurrency': defaultCurrency,
      'officeWorkingHoursStart': officeWorkingHoursStart,
      'officeWorkingHoursEnd': officeWorkingHoursEnd,
      'gracePeriodMins': gracePeriodMins,
      'weeklyOff': weeklyOff,
      'departmentWeeklyOff': departmentWeeklyOff,
      'halfDayThresholdHours': halfDayThresholdHours,
      'defaultPaidLeaves': defaultPaidLeaves,
      'carryForwardLeaves': carryForwardLeaves,
      'sandwichLeaveEnabled': sandwichLeaveEnabled,
      'autoApproveLeaveRequests': autoApproveLeaveRequests,
      'overtimeEnabled': overtimeEnabled,
      'weekoffOvertimeEnabled': weekoffOvertimeEnabled,
      'officeWifiSsid': officeWifiSsid,
      'officeWifiBssid': officeWifiBssid,
      'officeIpRange': officeIpRange,
      'office_wifi_ssid': officeWifiSsid,
      'office_wifi_bssid': officeWifiBssid,
      'office_ip_range': officeIpRange,
      'allowWfh': allowWfh,
      'allow_wfh': allowWfh,
      'requireWfhApproval': requireWfhApproval,
      'require_wfh_approval': requireWfhApproval,
      'enforceAttendanceLock': enforceAttendanceLock,
      'enforce_attendance_lock': enforceAttendanceLock,
      'dateFormat': dateFormat,
      'primaryAccentColor': primaryAccentColor,
      'appThemeMode': appThemeMode,
      'enableAnimations': enableAnimations,
      'compactLayout': compactLayout,
    };
  }

  factory CompanySettings.fromMap(Map<String, dynamic> map) {
    int parseInt(dynamic value, int fallback) {
      if (value is int) return value;
      if (value is String) return int.tryParse(value) ?? fallback;
      return fallback;
    }

    double parseDouble(dynamic value, double fallback) {
      if (value is double) return value;
      if (value is int) return value.toDouble();
      if (value is String) return double.tryParse(value) ?? fallback;
      return fallback;
    }

    bool parseBool(dynamic value, bool fallback) {
      if (value is bool) return value;
      if (value is String) return value.toLowerCase() == 'true';
      return fallback;
    }

    List<String> parseList(dynamic value, List<String> fallback) {
      if (value is List) {
        return value
            .where((e) => e != null)
            .map((e) => e.toString().trim())
            .where((e) => e.isNotEmpty)
            .toList();
      }
      if (value is String) {
        return value.isEmpty
            ? []
            : value.split(',').map((e) => e.trim()).toList();
      }
      return fallback;
    }

    Map<String, List<String>> parseDeptOffs(dynamic value) {
      if (value is Map) {
        return value.map<String, List<String>>((k, v) {
          if (v is List) {
            return MapEntry(k.toString(), v.map((e) => e.toString().trim()).where((e) => e.isNotEmpty).toList());
          }
          if (v is String) {
            return MapEntry(k.toString(), v.split(',').map((e) => e.trim()).where((e) => e.isNotEmpty).toList());
          }
          return MapEntry(k.toString(), ['Sunday']);
        });
      }
      return const {};
    }

    return CompanySettings(
      companyName: map['companyName']?.toString() ?? "Office Management System",
      companyShortName: map['companyShortName']?.toString() ?? "ApexDesk",
      appShortName: map['appShortName']?.toString() ?? "ApexDesk",
      companyTagline: map['companyTagline']?.toString() ?? "Smart Office Solution",
      loginTagline:
          map['loginTagline']?.toString() ??
          "Manage Your\nOffice\nEffortlessly.",
      companyLogoUrl: map['companyLogoUrl']?.toString() ?? map['company_logo_url']?.toString() ?? "",
      loginImageUrl: map['loginImageUrl']?.toString() ?? map['login_image_url']?.toString() ?? "",
      contactEmail: map['contactEmail']?.toString() ?? "",
      supportPhone: map['supportPhone']?.toString() ?? "",
      officeAddress: map['officeAddress']?.toString() ?? "",
      gstinTaxId: map['gstinTaxId']?.toString() ?? "",
      defaultCurrency: map['defaultCurrency']?.toString() ?? "INR ₹",
      officeWorkingHoursStart:
          map['officeWorkingHoursStart']?.toString() ?? map['work_day_start']?.toString() ?? "09:00",
      officeWorkingHoursEnd:
          map['officeWorkingHoursEnd']?.toString() ?? map['work_day_end']?.toString() ?? "18:00",
      gracePeriodMins: parseInt(map['gracePeriodMins'] ?? map['late_grace_minutes'], 15),
      weeklyOff: parseList(map['weeklyOff'] ?? map['weekly_off_days'], ["Sunday"]),
      departmentWeeklyOff: parseDeptOffs(map['departmentWeeklyOff'] ?? map['department_weekly_offs']),
      halfDayThresholdHours: parseDouble(map['halfDayThresholdHours'] ?? map['half_day_minimum_hours'], 4.0),
      defaultPaidLeaves: parseDouble(map['defaultPaidLeaves'], 2.0).roundToDouble(),
      carryForwardLeaves: parseBool(map['carryForwardLeaves'] ?? map['carry_forward_leaves'], true),
      sandwichLeaveEnabled: parseBool(map['sandwichLeaveEnabled'] ?? map['sandwich_leave_enabled'], true),
      autoApproveLeaveRequests: parseBool(
        map['autoApproveLeaveRequests'],
        false,
      ),
      overtimeEnabled: parseBool(map['overtimeEnabled'] ?? map['overtime_enabled'], true),
      weekoffOvertimeEnabled: parseBool(map['weekoffOvertimeEnabled'] ?? map['weekoff_overtime_enabled'], true),
      officeWifiSsid: map['officeWifiSsid']?.toString() ?? map['office_wifi_ssid']?.toString(),
      officeWifiBssid: map['officeWifiBssid']?.toString() ?? map['office_wifi_bssid']?.toString(),
      officeIpRange: map['officeIpRange']?.toString() ?? map['office_ip_range']?.toString(),
      allowWfh: parseBool(map['allowWfh'] ?? map['allow_wfh'], true),
      requireWfhApproval: parseBool(map['requireWfhApproval'] ?? map['require_wfh_approval'], false),
      enforceAttendanceLock: parseBool(map['enforceAttendanceLock'] ?? map['enforce_attendance_lock'], false),
      dateFormat: map['dateFormat']?.toString() ?? "DD-MM-YYYY",
      primaryAccentColor: map['primaryAccentColor']?.toString() ?? "0xFF4F46E5",
      appThemeMode: map['appThemeMode']?.toString() ?? "light",
      enableAnimations: parseBool(map['enableAnimations'], true),
      compactLayout: parseBool(map['compactLayout'], false),
    );
  }
}

// Company Settings Provider
final companySettingsProvider =
    StateNotifierProvider<CompanySettingsNotifier, CompanySettings>((ref) {
      return CompanySettingsNotifier(ref);
    });

class CompanySettingsNotifier extends StateNotifier<CompanySettings> {
  final Ref _ref;

  CompanySettingsNotifier(this._ref)
    : super(
        CompanySettings(
          companyName: "Office Management System",
          companyShortName: "ApexDesk",
          appShortName: "ApexDesk",
          companyTagline: "Smart Office Solution",
          loginTagline: "Manage Your\nOffice\nEffortlessly.",
          companyLogoUrl: "",
          contactEmail: "",
          supportPhone: "",
          officeAddress: "",
          gstinTaxId: "",
          defaultCurrency: "INR ₹",
          officeWorkingHoursStart: "09:00",
          officeWorkingHoursEnd: "18:00",
          gracePeriodMins: 15,
          weeklyOff: ["Sunday"],
          halfDayThresholdHours: 4.0,
          defaultPaidLeaves: 2.0,
          carryForwardLeaves: true,
          sandwichLeaveEnabled: true,
          autoApproveLeaveRequests: false,
          dateFormat: "DD-MM-YYYY",
          primaryAccentColor: "0xFF4F46E5",
          appThemeMode: "light",
          enableAnimations: true,
          compactLayout: false,
        ),
      ) {
    _loadCachedLogo();
    loadSettings();
  }

  Future<void> _loadCachedLogo() async {
    final prefs = await SharedPreferences.getInstance();
    final cachedLogo = prefs.getString('cached_company_logo_url');
    final cachedLoginImg = prefs.getString('cached_login_image_url');
    if ((cachedLogo != null && cachedLogo.isNotEmpty) ||
        (cachedLoginImg != null && cachedLoginImg.isNotEmpty)) {
      state = state.copyWith(
        companyLogoUrl: (cachedLogo != null && cachedLogo.isNotEmpty) ? cachedLogo : null,
        loginImageUrl: (cachedLoginImg != null && cachedLoginImg.isNotEmpty) ? cachedLoginImg : null,
      );
    }
  }

  Future<void> loadSettings() async {
    try {
      state = state.copyWith(isLoading: true);
      final data = await _ref
          .read(settingsServiceProvider)
          .getCompanySettings();
      if (data != null) {
        state = CompanySettings.fromMap(data).copyWith(isLoading: false);
        // Cache branding images
        final prefs = await SharedPreferences.getInstance();
        if (state.companyLogoUrl.isNotEmpty) {
          await prefs.setString(
            'cached_company_logo_url',
            state.companyLogoUrl,
          );
        } else {
          await prefs.remove('cached_company_logo_url');
        }
        if (state.loginImageUrl.isNotEmpty) {
          await prefs.setString(
            'cached_login_image_url',
            state.loginImageUrl,
          );
        } else {
          await prefs.remove('cached_login_image_url');
        }
      } else {
        state = state.copyWith(isLoading: false);
      }
    } catch (e) {
      state = state.copyWith(isLoading: false, errorMessage: e.toString());
    }
  }

  Future<void> updateSettings(
    CompanySettings newSettings, {
    dynamic logoFile,
    dynamic loginImageFile,
  }) async {
    try {
      state = state.copyWith(isLoading: true);
      final result = await _ref
          .read(settingsServiceProvider)
          .saveCompanySettings(
            newSettings.toMap(),
            logoFile: logoFile,
            loginImageFile: loginImageFile,
          );

      if (result != null) {
        state = CompanySettings.fromMap(result).copyWith(isLoading: false);
      } else {
        state = newSettings.copyWith(isLoading: false);
      }

      final prefs = await SharedPreferences.getInstance();
      if (state.companyLogoUrl.isNotEmpty) {
        await prefs.setString('cached_company_logo_url', state.companyLogoUrl);
      } else {
        await prefs.remove('cached_company_logo_url');
      }
      if (state.loginImageUrl.isNotEmpty) {
        await prefs.setString('cached_login_image_url', state.loginImageUrl);
      } else {
        await prefs.remove('cached_login_image_url');
      }
    } catch (e) {
      state = state.copyWith(isLoading: false, errorMessage: e.toString());
      rethrow;
    }
  }

  Future<void> resetAllData() async {
    try {
      state = state.copyWith(isLoading: true);
      await _ref.read(settingsServiceProvider).resetApplicationData();
      // Restore default state
      state = CompanySettings(
        companyName: "Office Management System",
        companyShortName: "ApexDesk",
        appShortName: "ApexDesk",
        companyTagline: "Smart Office Solution",
        loginTagline: "Manage Your\nOffice\nEffortlessly.",
        companyLogoUrl: "",
        contactEmail: "",
        supportPhone: "",
        officeAddress: "",
        gstinTaxId: "",
        defaultCurrency: "INR ₹",
        officeWorkingHoursStart: "09:00",
        officeWorkingHoursEnd: "18:00",
        gracePeriodMins: 15,
        weeklyOff: ["Sunday"],
        halfDayThresholdHours: 4.0,
        defaultPaidLeaves: 2.0,
        carryForwardLeaves: true,
        sandwichLeaveEnabled: true,
        autoApproveLeaveRequests: false,
        dateFormat: "DD-MM-YYYY",
        primaryAccentColor: "0xFF4F46E5",
        appThemeMode: "light",
      );
    } catch (e) {
      state = state.copyWith(isLoading: false, errorMessage: e.toString());
      rethrow;
    }
  }
}
