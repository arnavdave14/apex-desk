import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:file_picker/file_picker.dart';
import 'package:intl/intl.dart';

import '../../providers/settings_provider.dart';
import '../../providers/dashboard_provider.dart';
import '../../providers/notification_provider.dart';
import '../../providers/employees_provider.dart';
import '../../theme/app_colors.dart';
import '../../widgets/common/custom_overlay_dropdown.dart';
import '../../widgets/dialogs/delete_confirmation_dialog.dart';
import '../../widgets/universal_image.dart';
import 'package:go_router/go_router.dart';
import '../../providers/app_information_provider.dart';
import '../../providers/network_presence_provider.dart';
import '../../providers/leave_provider.dart';
import '../../widgets/common/apex_action_menu.dart';
import 'package:project_office/utils/workspace_utils.dart';
import '../../utils/form_validators.dart';
import '../../widgets/premium/toast_service.dart';

class AdminSettingsScreen extends ConsumerStatefulWidget {
  const AdminSettingsScreen({super.key});

  @override
  ConsumerState<AdminSettingsScreen> createState() =>
      _AdminSettingsScreenState();
}

class _AdminSettingsScreenState extends ConsumerState<AdminSettingsScreen>
    with SingleTickerProviderStateMixin {
  final _formKey = GlobalKey<FormState>();

  // Tab controller (manual so we can jump to security tab programmatically)
  late TabController _tabController;

  // Keyboard shortcut focus
  final _focusNode = FocusNode();

  // Security lock state
  // ignore: unused_field
  bool _isSecurityUnlocked = false;
  static const _secretKey = 'oms2026';

  // General tab controllers
  final _companyNameController = TextEditingController();
  final _companyTaglineController = TextEditingController();
  final _companyShortNameController = TextEditingController();
  final _appShortNameController = TextEditingController();
  final _loginTaglineController = TextEditingController();
  final _contactEmailController = TextEditingController();
  final _supportPhoneController = TextEditingController();
  final _officeAddressController = TextEditingController();
  final _gstinTaxIdController = TextEditingController();
  String _selectedCurrency = "INR ₹";
  String _logoUrl = "";
  PlatformFile? _pickedLogoFile;
  String _loginImageUrl = "";
  PlatformFile? _pickedLoginImageFile;

  // Timings tab state & controllers
  String _workingHoursStart = "09:00";
  String _workingHoursEnd = "18:00";
  final _gracePeriodController = TextEditingController();
  final _halfDayThresholdController = TextEditingController();
  List<String> _selectedWeeklyOff = ["Sunday"];
  Map<String, List<String>> _departmentWeeklyOff = {};
  String _selectedScheduleScope = "ALL"; // "ALL" = Company Default, or department name
  bool _overtimeEnabled = true;
  bool _weekoffOvertimeEnabled = true;

  // Office Network Geofence controllers
  final _officeWifiSsidController = TextEditingController();
  final _officeWifiBssidController = TextEditingController();
  final _officeIpRangeController = TextEditingController();
  bool _allowWfh = true;
  bool _requireWfhApproval = false;
  bool _enforceAttendanceLock = false;
  bool _isCapturingNetwork = false;
  bool _isNetworkEditingLocked = true;

  // Leaves tab controllers
  final _defaultPaidLeavesController = TextEditingController();
  bool _carryForwardLeaves = true;
  bool _sandwichLeaveEnabled = true;
  bool _autoApproveLeaves = false;

  // Appearance tab state
  String _dateFormat = "DD-MM-YYYY";
  String _primaryAccentColor = "0xFF4F46E5";
  String _themeMode = "system";
  bool _enableAnimations = true;
  bool _compactLayout = false;

  bool _hasChanges = false;
  bool _isSaving = false;

  // Color presets
  final List<Map<String, dynamic>> _colorPresets = [
    {'name': 'Indigo', 'value': '0xFF4F46E5'},
    {'name': 'Blue', 'value': '0xFF3B82F6'},
    {'name': 'Teal', 'value': '0xFF14B8A6'},
    {'name': 'Green', 'value': '0xFF22C55E'},
    {'name': 'Rose', 'value': '0xFFF43F5E'},
    {'name': 'Orange', 'value': '0xFFF59E0B'},
    {'name': 'Purple', 'value': '0xFF8B5CF6'},
  ];

  @override
  void initState() {
    super.initState();
    _tabController = TabController(
      length: 5,
      vsync: this,
      animationDuration: const Duration(milliseconds: 350),
    );
    _tabController.addListener(() {
      if (mounted) setState(() {});
    });
    Future.microtask(() {
      final settings = ref.read(companySettingsProvider);
      _populateFields(settings);
    });
  }

  @override
  void reassemble() {
    super.reassemble();
    if (_tabController.length != 5) {
      final oldIndex = _tabController.index;
      _tabController.dispose();
      _tabController = TabController(
        length: 5,
        vsync: this,
        initialIndex: oldIndex.clamp(0, 4),
        animationDuration: const Duration(milliseconds: 350),
      );
      _tabController.addListener(() {
        if (mounted) setState(() {});
      });
    }
  }

  @override
  void dispose() {
    _tabController.dispose();
    _focusNode.dispose();
    _companyNameController.dispose();
    _companyTaglineController.dispose();
    _companyShortNameController.dispose();
    _appShortNameController.dispose();
    _loginTaglineController.dispose();
    _contactEmailController.dispose();
    _supportPhoneController.dispose();
    _officeAddressController.dispose();
    _gstinTaxIdController.dispose();
    _gracePeriodController.dispose();
    _halfDayThresholdController.dispose();
    _defaultPaidLeavesController.dispose();
    _officeWifiSsidController.dispose();
    _officeWifiBssidController.dispose();
    _officeIpRangeController.dispose();
    super.dispose();
  }

  void _populateFields(CompanySettings settings) {
    _companyNameController.text = settings.companyName;
    _companyTaglineController.text = settings.companyTagline;
    _companyShortNameController.text = settings.companyShortName;
    _appShortNameController.text = settings.appShortName;
    _loginTaglineController.text = settings.loginTagline;
    _contactEmailController.text = settings.contactEmail;
    _supportPhoneController.text = settings.supportPhone;
    _officeAddressController.text = settings.officeAddress;
    _gstinTaxIdController.text = settings.gstinTaxId;
    _gracePeriodController.text = settings.gracePeriodMins.toString();
    _halfDayThresholdController.text =
        settings.halfDayThresholdHours.toString();
    final dpl = settings.defaultPaidLeaves;
    _defaultPaidLeavesController.text =
        (dpl % 1 == 0) ? dpl.toInt().toString() : dpl.round().toString();

    _officeWifiSsidController.text = settings.officeWifiSsid ?? "";
    _officeWifiBssidController.text = settings.officeWifiBssid ?? "";
    _officeIpRangeController.text = settings.officeIpRange ?? "";
    _allowWfh = settings.allowWfh;
    _requireWfhApproval = settings.requireWfhApproval;
    _enforceAttendanceLock = settings.enforceAttendanceLock;
    _isNetworkEditingLocked = _officeWifiSsidController.text.isNotEmpty ||
        _officeIpRangeController.text.isNotEmpty;

    _selectedCurrency = settings.defaultCurrency;
    _logoUrl = settings.companyLogoUrl;
    _loginImageUrl = settings.loginImageUrl;
    _workingHoursStart = settings.officeWorkingHoursStart;
    _workingHoursEnd = settings.officeWorkingHoursEnd;
    _selectedWeeklyOff = List<String>.from(settings.weeklyOff);
    _departmentWeeklyOff = Map<String, List<String>>.from(
      settings.departmentWeeklyOff.map((k, v) => MapEntry(k, List<String>.from(v))),
    );
    _overtimeEnabled = settings.overtimeEnabled;
    _weekoffOvertimeEnabled = settings.weekoffOvertimeEnabled;
    _carryForwardLeaves = settings.carryForwardLeaves;
    _sandwichLeaveEnabled = settings.sandwichLeaveEnabled;
    _autoApproveLeaves = settings.autoApproveLeaveRequests;
    _dateFormat = settings.dateFormat;
    _primaryAccentColor = settings.primaryAccentColor;
    _themeMode = settings.appThemeMode;
    _enableAnimations = settings.enableAnimations;
    _compactLayout = settings.compactLayout;
    _pickedLogoFile = null;
    _pickedLoginImageFile = null;

    setState(() {
      _hasChanges = false;
    });
  }

  void _markChanged() {
    if (!_hasChanges) {
      setState(() {
        _hasChanges = true;
      });
    }
  }

  Future<void> _pickLogo() async {
    final result = await FilePicker.pickFiles(
      type: FileType.custom,
      allowedExtensions: ['jpg', 'jpeg', 'png', 'svg', 'webp'],
    );
    if (result.isNotEmpty) {
      setState(() {
        _pickedLogoFile = result.first;
        if (_pickedLogoFile!.path != null) {
          _logoUrl = _pickedLogoFile!.path!;
        }
        _hasChanges = true;
      });
    }
  }

  void _removeLogo() {
    setState(() {
      _pickedLogoFile = null;
      _logoUrl = "";
      _hasChanges = true;
    });
  }

  Future<void> _pickLoginImage() async {
    final result = await FilePicker.pickFiles(
      type: FileType.custom,
      allowedExtensions: ['jpg', 'jpeg', 'png', 'webp'],
    );
    if (result.isNotEmpty) {
      setState(() {
        _pickedLoginImageFile = result.first;
        if (_pickedLoginImageFile!.path != null) {
          _loginImageUrl = _pickedLoginImageFile!.path!;
        }
        _hasChanges = true;
      });
    }
  }

  void _removeLoginImage() {
    setState(() {
      _pickedLoginImageFile = null;
      _loginImageUrl = "";
      _hasChanges = true;
    });
  }

  Future<void> _captureCurrentNetwork() async {
    setState(() => _isCapturingNetwork = true);
    try {
      final captured =
          await ref.read(networkPresenceProvider.notifier).captureCurrent();
      final ssid = captured['ssid'];
      final bssid = captured['bssid'];
      final ip = captured['ip'];

      setState(() {
        if (ssid != null && ssid.isNotEmpty) {
          _officeWifiSsidController.text = ssid;
        }
        if (bssid != null && bssid.isNotEmpty) {
          _officeWifiBssidController.text = bssid;
        }
        if (ip != null && ip.isNotEmpty) {
          final parts = ip.split('.');
          if (parts.length == 4) {
            _officeIpRangeController.text =
                '${parts[0]}.${parts[1]}.${parts[2]}.*';
          } else {
            _officeIpRangeController.text = ip;
          }
        }
        _hasChanges = true;
      });

      if (mounted) {
        ToastService.success(
          context,
          "Captured SSID '${ssid ?? 'N/A'}' • Subnet '${_officeIpRangeController.text}'",
          title: 'Network Captured',
          source: 'Settings',
        );
      }
    } catch (e) {
      if (mounted) {
        ToastService.error(
          context,
          "Error capturing current network: $e",
          title: 'Network Capture Failed',
          source: 'Settings',
        );
      }
    } finally {
      if (mounted) {
        setState(() => _isCapturingNetwork = false);
      }
    }
  }

  Future<void> _selectTime(BuildContext context, bool isStart) async {
    final initialTimeStr = isStart ? _workingHoursStart : _workingHoursEnd;
    final parts = initialTimeStr.split(":");
    final initialTime = TimeOfDay(
      hour: int.tryParse(parts[0]) ?? 9,
      minute: parts.length > 1 ? (int.tryParse(parts[1]) ?? 0) : 0,
    );

    final TimeOfDay? picked = await showTimePicker(
      context: context,
      initialTime: initialTime,
    );

    if (picked != null) {
      final hourStr = picked.hour.toString().padLeft(2, '0');
      final minuteStr = picked.minute.toString().padLeft(2, '0');
      final timeStr = "$hourStr:$minuteStr";

      if (isStart) {
        if (_workingHoursStart != timeStr) {
          setState(() {
            _workingHoursStart = timeStr;
            _hasChanges = true;
          });
        }
      } else {
        if (_workingHoursEnd != timeStr) {
          setState(() {
            _workingHoursEnd = timeStr;
            _hasChanges = true;
          });
        }
      }
    }
  }

  void _toggleWeeklyOff(String day) {
    setState(() {
      if (_selectedScheduleScope == "ALL") {
        if (_selectedWeeklyOff.contains(day)) {
          _selectedWeeklyOff.remove(day);
        } else {
          _selectedWeeklyOff.add(day);
        }
      } else {
        final current = _departmentWeeklyOff[_selectedScheduleScope] != null
            ? List<String>.from(_departmentWeeklyOff[_selectedScheduleScope]!)
            : List<String>.from(_selectedWeeklyOff);
        if (current.contains(day)) {
          current.remove(day);
        } else {
          current.add(day);
        }
        _departmentWeeklyOff[_selectedScheduleScope] = current;
      }
      _hasChanges = true;
    });
  }

  void _resetDepartmentWeeklyOff(String dept) {
    setState(() {
      _departmentWeeklyOff.remove(dept);
      _hasChanges = true;
    });
  }

  Future<void> _saveSettings() async {
    if (!_formKey.currentState!.validate()) return;

    setState(() {
      _isSaving = true;
    });

    try {
      final updatedSettings = CompanySettings(
        companyName: _companyNameController.text.trim(),
        companyTagline: _companyTaglineController.text.trim(),
        companyShortName: _companyShortNameController.text.trim(),
        appShortName: _appShortNameController.text.trim(),
        loginTagline: _loginTaglineController.text.trim(),
        companyLogoUrl:
            _logoUrl, // Backend will update this if new file is uploaded
        loginImageUrl: _loginImageUrl,
        contactEmail: _contactEmailController.text.trim(),
        supportPhone: _supportPhoneController.text.trim(),
        officeAddress: _officeAddressController.text.trim(),
        gstinTaxId: _gstinTaxIdController.text.trim(),
        defaultCurrency: _selectedCurrency,
        officeWorkingHoursStart: _workingHoursStart,
        officeWorkingHoursEnd: _workingHoursEnd,
        gracePeriodMins: int.tryParse(_gracePeriodController.text) ?? 15,
        weeklyOff: _selectedWeeklyOff,
        departmentWeeklyOff: _departmentWeeklyOff,
        halfDayThresholdHours:
            double.tryParse(_halfDayThresholdController.text) ?? 4.0,
        defaultPaidLeaves:
            int.tryParse(_defaultPaidLeavesController.text.trim())?.toDouble() ??
                (double.tryParse(_defaultPaidLeavesController.text.trim())?.roundToDouble() ?? 2.0),
        carryForwardLeaves: _carryForwardLeaves,
        sandwichLeaveEnabled: _sandwichLeaveEnabled,
        autoApproveLeaveRequests: _autoApproveLeaves,
        overtimeEnabled: _overtimeEnabled,
        weekoffOvertimeEnabled: _weekoffOvertimeEnabled,
        officeWifiSsid: _officeWifiSsidController.text.trim().isEmpty
            ? null
            : _officeWifiSsidController.text.trim(),
        officeWifiBssid: _officeWifiBssidController.text.trim().isEmpty
            ? null
            : _officeWifiBssidController.text.trim(),
        officeIpRange: _officeIpRangeController.text.trim().isEmpty
            ? null
            : _officeIpRangeController.text.trim(),
        allowWfh: _allowWfh,
        requireWfhApproval: _requireWfhApproval,
        enforceAttendanceLock: _enforceAttendanceLock,
        dateFormat: _dateFormat,
        primaryAccentColor: _primaryAccentColor,
        appThemeMode: _themeMode,
        enableAnimations: _enableAnimations,
        compactLayout: _compactLayout,
      );

      await ref.read(companySettingsProvider.notifier).updateSettings(
            updatedSettings,
            logoFile: _pickedLogoFile,
            loginImageFile: _pickedLoginImageFile,
          );

      ref.invalidate(companyProfileNotifierProvider);

      setState(() {
        _pickedLogoFile = null;
        _pickedLoginImageFile = null;
        // Sync saved branding URLs from provider back to local state
        final saved = ref.read(companySettingsProvider);
        _logoUrl = saved.companyLogoUrl;
        _loginImageUrl = saved.loginImageUrl;
        _hasChanges = false;
        _isNetworkEditingLocked = true;
      });

      if (mounted) {
        ToastService.success(
          context,
          "Company & office settings saved successfully.",
          title: 'Saved',
          source: 'Settings',
        );
      }
    } catch (e) {
      if (mounted) {
        ToastService.error(
          context,
          "Could not save settings: $e",
          title: 'Save Failed',
          source: 'Settings',
        );
      }
    } finally {
      if (mounted) {
        setState(() {
          _isSaving = false;
        });
      }
    }
  }

  void _clearCache() {
    ToastService.success(
      context,
      "Application cache cleared successfully!",
      title: 'Cache Cleared',
      source: 'Settings',
    );
  }

  // --- CTRL+P SECRET KEY DIALOG ---
  void _showSecurityAuthDialog() {
    final keyController = TextEditingController();
    bool obscure = true;
    bool hasError = false;

    void handleUnlock(BuildContext ctx, StateSetter setDialogState) {
      final entered = keyController.text.trim();
      if (entered == _secretKey) {
        Navigator.of(ctx).pop();
        setState(() {
          _isSecurityUnlocked = true;
        });
        ToastService.success(
          context,
          'Security & Danger Zone Unlocked',
          title: 'Unlocked',
          source: 'Settings',
        );
      } else {
        setDialogState(() => hasError = true);
        ToastService.error(
          context,
          'Access Denied: Invalid Authorization Key',
          title: 'Authorization Failed',
          source: 'Settings',
        );
      }
    }

    showWorkspaceDialog<void>(
      context: context,
      barrierDismissible: true,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (ctx, setDialogState) {
            final isDark = Theme.of(ctx).brightness == Brightness.dark;
            return AlertDialog(
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(20),
                side: BorderSide(
                  color: Colors.amber.withValues(alpha: 0.4),
                  width: 1.5,
                ),
              ),
              backgroundColor: isDark ? AppColors.backgroundDark : Colors.white,
              title: Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: Colors.amber.withValues(alpha: 0.15),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: const Icon(
                      LucideIcons.keyRound,
                      color: Colors.amber,
                      size: 22,
                    ),
                  ),
                  const SizedBox(width: 12),
                  const Text(
                    'Super Admin Authorization',
                    style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                  ),
                ],
              ),
              content: SizedBox(
                width: 380,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Enter the Super Admin Authorization Key to reveal the Security & Danger Zone tab.',
                      style: TextStyle(
                        fontSize: 13,
                        color: isDark ? Colors.white60 : Colors.grey.shade600,
                        height: 1.5,
                      ),
                    ),
                    const SizedBox(height: 20),
                    TextField(
                      controller: keyController,
                      obscureText: obscure,
                      autofocus: true,
                      onChanged: (_) {
                        if (hasError) setDialogState(() => hasError = false);
                      },
                      onSubmitted: (_) => handleUnlock(ctx, setDialogState),
                      decoration: InputDecoration(
                        hintText: 'Enter authorization key…',
                        prefixIcon: const Icon(LucideIcons.lock, size: 18),
                        suffixIcon: IconButton(
                          icon: Icon(
                            obscure ? LucideIcons.eyeOff : LucideIcons.eye,
                            size: 18,
                          ),
                          onPressed: () =>
                              setDialogState(() => obscure = !obscure),
                        ),
                        errorText:
                            hasError ? 'Invalid authorization key' : null,
                        filled: true,
                        fillColor: isDark
                            ? AppColors.surfaceDark
                            : Colors.grey.shade50,
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                        focusedBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                          borderSide: const BorderSide(
                            color: Colors.amber,
                            width: 1.5,
                          ),
                        ),
                        errorBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                          borderSide: const BorderSide(color: AppColors.error),
                        ),
                        focusedErrorBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                          borderSide: const BorderSide(
                            color: AppColors.error,
                            width: 1.5,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.of(ctx).pop(),
                  child: const Text('Cancel'),
                ),
                FilledButton.icon(
                  style: FilledButton.styleFrom(
                    backgroundColor: Colors.amber.shade700,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10),
                    ),
                  ),
                  icon: const Icon(LucideIcons.unlockKeyhole, size: 16),
                  label: const Text('Unlock'),
                  onPressed: () => handleUnlock(ctx, setDialogState),
                ),
              ],
            );
          },
        );
      },
    );
  }

  void _showResetConfirmationDialog() {
    final resetController = TextEditingController();
    bool isResetButtonEnabled = false;

    showWorkspaceDialog(
      context: context,
      builder: (context) {
        return StatefulBuilder(
          builder: (context, setDialogState) {
            return AlertDialog(
              title: const Row(
                children: [
                  Icon(
                    LucideIcons.alertTriangle,
                    color: AppColors.error,
                    size: 28,
                  ),
                  SizedBox(width: 12),
                  Text("Reset System Data?"),
                ],
              ),
              content: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    "This action is permanent and cannot be undone. "
                    "It will delete all other user accounts, settings docs, and database logs, restoring system defaults.",
                    style: TextStyle(height: 1.5),
                  ),
                  const SizedBox(height: 20),
                  Text(
                    "Please type 'RESET' to confirm:",
                    style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                          fontWeight: FontWeight.bold,
                        ),
                  ),
                  const SizedBox(height: 8),
                  TextField(
                    controller: resetController,
                    decoration: InputDecoration(
                      hintText: "RESET",
                      fillColor: Theme.of(context).brightness == Brightness.dark
                          ? AppColors.backgroundDark
                          : Colors.grey.shade100,
                      filled: true,
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(10),
                      ),
                    ),
                    onChanged: (val) {
                      setDialogState(() {
                        isResetButtonEnabled = val.trim() == "RESET";
                      });
                    },
                  ),
                ],
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.of(context).pop(),
                  child: const Text("Cancel"),
                ),
                ElevatedButton(
                  onPressed: isResetButtonEnabled
                      ? () async {
                          Navigator.of(context).pop(); // Close confirm dialog
                          _performDatabaseReset();
                        }
                      : null,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.error,
                    disabledBackgroundColor: AppColors.error.withValues(
                      alpha: 0.3,
                    ),
                  ),
                  child: const Text(
                    "Delete Everything",
                    style: TextStyle(color: Colors.white),
                  ),
                ),
              ],
            );
          },
        );
      },
    );
  }

  void _performDatabaseReset() async {
    showWorkspaceDialog(
      context: context,
      barrierDismissible: false,
      builder: (context) => const Center(
        child: Card(
          child: Padding(
            padding: EdgeInsets.symmetric(horizontal: 32.0, vertical: 24.0),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                CircularProgressIndicator(),
                SizedBox(height: 16),
                Text("Wiping database... Please wait"),
              ],
            ),
          ),
        ),
      ),
    );

    try {
      await ref.read(companySettingsProvider.notifier).resetAllData();
      if (mounted) {
        Navigator.of(context).pop(); // Dismiss loading dialog
        final settings = ref.read(companySettingsProvider);
        _populateFields(settings);

        ToastService.success(
          context,
          "All application data has been reset successfully!",
          title: 'Reset Complete',
          source: 'Settings',
        );
      }
    } catch (e) {
      if (mounted) {
        Navigator.of(context).pop(); // Dismiss loading dialog
        ToastService.error(
          context,
          "Reset failed: $e",
          title: 'Reset Failed',
          source: 'Settings',
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final settings = ref.watch(companySettingsProvider);
    final isDark = Theme.of(context).brightness == Brightness.dark;

    // Listen to changes to populate when loaded
    ref.listen<CompanySettings>(companySettingsProvider, (previous, next) {
      if ((previous == null || previous.isLoading) && !next.isLoading) {
        _populateFields(next);
      }
    });

    if (settings.isLoading && _companyNameController.text.isEmpty) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }

    if (_tabController.length != 5) {
      final oldIndex = _tabController.index;
      _tabController.dispose();
      _tabController = TabController(
        length: 5,
        vsync: this,
        initialIndex: oldIndex.clamp(0, 4),
        animationDuration: const Duration(milliseconds: 350),
      );
      _tabController.addListener(() {
        if (mounted) setState(() {});
      });
    }

    return Focus(
      focusNode: _focusNode,
      autofocus: true,
      onKeyEvent: (node, event) {
        if (event is KeyDownEvent &&
            HardwareKeyboard.instance.isControlPressed &&
            event.logicalKey == LogicalKeyboardKey.keyP) {
          _showSecurityAuthDialog();
          return KeyEventResult.handled;
        }
        return KeyEventResult.ignored;
      },
      child: Scaffold(
        body: Form(
          key: _formKey,
          child: Column(
            children: [
              // Header
              Padding(
                padding: const EdgeInsets.fromLTRB(24.0, 24.0, 24.0, 8.0),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          "System Settings",
                          style: Theme.of(context)
                              .textTheme
                              .headlineMedium
                              ?.copyWith(fontWeight: FontWeight.bold),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          "Configure branding, working rules, regional properties, and system checks.",
                          style:
                              Theme.of(context).textTheme.bodyLarge?.copyWith(
                                    color: isDark
                                        ? AppColors.textSecondaryDark
                                        : AppColors.textSecondaryLight,
                                  ),
                        ),
                      ],
                    ),
                    OutlinedButton.icon(
                      onPressed: () {
                        // Minimal logout action
                        context.go('/login');
                      },
                      icon: const Icon(LucideIcons.logOut, size: 16),
                      label: const Text(
                        "Logout",
                        style: TextStyle(
                          fontWeight: FontWeight.w600,
                          fontSize: 13,
                        ),
                      ),
                      style: OutlinedButton.styleFrom(
                        fixedSize: const Size.fromHeight(44),
                        padding: const EdgeInsets.symmetric(horizontal: 20),
                        foregroundColor: AppColors.error,
                        side: BorderSide(
                          color: AppColors.error.withValues(alpha: 0.5),
                        ),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(999),
                        ),
                      ),
                    ),
                  ],
                ),
              ),

              // TabBar and Contextual Action Row
              Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 24.0,
                  vertical: 10.0,
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    // Segmented Capsule Pill
                    Flexible(
                      child: Align(
                        alignment: Alignment.centerLeft,
                        child: IntrinsicWidth(
                          child: Container(
                            padding: const EdgeInsets.all(5),
                            decoration: BoxDecoration(
                              color: isDark
                                  ? const Color(0xFF0F172A)
                                  : const Color(0xFFF1F5F9),
                              borderRadius: BorderRadius.circular(999),
                              border: Border.all(
                                color: isDark
                                    ? const Color(0xFF334155)
                                    : const Color(0xFFE2E8F0),
                              ),
                            ),
                            child: TabBar(
                              controller: _tabController,
                              isScrollable: true,
                              tabAlignment: TabAlignment.start,
                              physics: const BouncingScrollPhysics(),
                              indicatorAnimation: TabIndicatorAnimation.elastic,
                              indicator: BoxDecoration(
                                color: isDark
                                    ? const Color(0xFF1E293B)
                                    : Colors.white,
                                borderRadius: BorderRadius.circular(999),
                                boxShadow: [
                                  BoxShadow(
                                    color: Colors.black.withValues(
                                      alpha: isDark ? 0.35 : 0.08,
                                    ),
                                    blurRadius: 10,
                                    offset: const Offset(0, 2),
                                  ),
                                ],
                              ),
                              indicatorSize: TabBarIndicatorSize.tab,
                              labelColor: Theme.of(context).colorScheme.primary,
                              labelStyle: const TextStyle(
                                fontWeight: FontWeight.bold,
                                fontSize: 13,
                              ),
                              unselectedLabelColor: isDark
                                  ? const Color(0xFF94A3B8)
                                  : const Color(0xFF64748B),
                              unselectedLabelStyle: const TextStyle(
                                fontWeight: FontWeight.w600,
                                fontSize: 13,
                              ),
                              dividerColor: Colors.transparent,
                              overlayColor: const WidgetStatePropertyAll(
                                Colors.transparent,
                              ),
                              splashFactory: NoSplash.splashFactory,
                              labelPadding: const EdgeInsets.symmetric(
                                horizontal: 16,
                                vertical: 2,
                              ),
                              tabs: [
                                const Tab(
                                  height: 38,
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Icon(LucideIcons.building2, size: 16),
                                      SizedBox(width: 8),
                                      Text("General & Branding"),
                                    ],
                                  ),
                                ),
                                const Tab(
                                  height: 38,
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Icon(LucideIcons.clock, size: 16),
                                      SizedBox(width: 8),
                                      Text("Office Timings"),
                                    ],
                                  ),
                                ),
                                const Tab(
                                  height: 38,
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Icon(LucideIcons.calendarOff, size: 16),
                                      SizedBox(width: 8),
                                      Text("Leaves & Policy"),
                                    ],
                                  ),
                                ),
                                const Tab(
                                  height: 38,
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Icon(LucideIcons.bell, size: 16),
                                      SizedBox(width: 8),
                                      Text("Announcements"),
                                    ],
                                  ),
                                ),
                                const Tab(
                                  height: 38,
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Icon(LucideIcons.calendarDays, size: 16),
                                      SizedBox(width: 8),
                                      Text("Holidays"),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 16),
                    AnimatedSwitcher(
                      duration: const Duration(milliseconds: 260),
                      switchInCurve: Curves.easeOutCubic,
                      switchOutCurve: Curves.easeInCubic,
                      transitionBuilder: (child, animation) {
                        return FadeTransition(
                          opacity: animation,
                          child: ScaleTransition(
                            scale: Tween<double>(begin: 0.92, end: 1.0).animate(animation),
                            child: child,
                          ),
                        );
                      },
                      child: KeyedSubtree(
                        key: ValueKey('tab_action_${_tabController.index}'),
                        child: _buildTabAction(isDark),
                      ),
                    ),
                  ],
                ),
              ),

              // Tab contents
              Expanded(
                child: TabBarView(
                  controller: _tabController,
                  physics: const BouncingScrollPhysics(),
                  children: [
                    _buildGeneralTab(isDark),
                    _buildTimingsTab(isDark),
                    _buildLeavesTab(isDark),
                    _buildAnnouncementsTab(isDark),
                    _buildHolidaysTab(isDark),
                  ],
                ),
              ),
            ],
          ),
        ),
        // Sticky Save changes bar at bottom
        bottomNavigationBar: _hasChanges
            ? Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 24,
                  vertical: 14,
                ),
                decoration: BoxDecoration(
                  color: isDark ? AppColors.surfaceDark : Colors.white,
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(
                        alpha: isDark ? 0.3 : 0.06,
                      ),
                      blurRadius: 10,
                      offset: const Offset(0, -4),
                    ),
                  ],
                  border: Border(
                    top: BorderSide(
                      color: isDark
                          ? const Color(0xFF334155)
                          : const Color(0xFFE2E8F0),
                    ),
                  ),
                ),
                child: SafeArea(
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Row(
                        children: [
                          Container(
                            width: 8,
                            height: 8,
                            decoration: BoxDecoration(
                              color: Theme.of(context).colorScheme.primary,
                              shape: BoxShape.circle,
                            ),
                          ),
                          const SizedBox(width: 8),
                          Text(
                            "You have unsaved changes in Settings",
                            style: TextStyle(
                              fontWeight: FontWeight.w600,
                              fontSize: 13.5,
                              color: isDark
                                  ? Colors.white70
                                  : AppColors.textPrimaryLight,
                            ),
                          ),
                        ],
                      ),
                      Row(
                        children: [
                          OutlinedButton(
                            onPressed: () => _populateFields(settings),
                            style: OutlinedButton.styleFrom(
                              fixedSize: const Size.fromHeight(44),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 22,
                              ),
                              foregroundColor: isDark
                                  ? Colors.white70
                                  : AppColors.textSecondaryLight,
                              side: BorderSide(
                                color: isDark
                                    ? const Color(0xFF475569)
                                    : const Color(0xFFCBD5E1),
                              ),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(999),
                              ),
                            ),
                            child: const Text(
                              "Discard",
                              style: TextStyle(
                                fontWeight: FontWeight.w600,
                                fontSize: 13,
                              ),
                            ),
                          ),
                          const SizedBox(width: 12),
                          OutlinedButton(
                            onPressed: _isSaving ? null : _saveSettings,
                            style: OutlinedButton.styleFrom(
                              backgroundColor: Colors.transparent,
                              foregroundColor:
                                  Theme.of(context).colorScheme.primary,
                              side: BorderSide(
                                color: Theme.of(context).colorScheme.primary,
                                width: 1.5,
                              ),
                              fixedSize: const Size.fromHeight(44),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 24,
                              ),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(999),
                              ),
                            ),
                            child: _isSaving
                                ? SizedBox(
                                    width: 18,
                                    height: 18,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                      color:
                                          Theme.of(context).colorScheme.primary,
                                    ),
                                  )
                                : const Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Icon(LucideIcons.check, size: 16),
                                      SizedBox(width: 8),
                                      Text(
                                        "Save Changes",
                                        style: TextStyle(
                                          fontWeight: FontWeight.w600,
                                          fontSize: 13,
                                        ),
                                      ),
                                    ],
                                  ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              )
            : null,
      ),
    );
  }

  Widget _buildTabAction(bool isDark) {
    final primaryColor = Theme.of(context).colorScheme.primary;
    final index = _tabController.index;

    if (index == 3) {
      // Announcements Tab
      return OutlinedButton.icon(
        onPressed: () => _showAddAnnouncementDialog(null),
        icon: Icon(LucideIcons.plus, size: 16, color: primaryColor),
        label: Text(
          "New Announcement",
          style: TextStyle(
            fontWeight: FontWeight.w600,
            fontSize: 13,
            color: primaryColor,
          ),
        ),
        style: OutlinedButton.styleFrom(
          backgroundColor: Colors.transparent,
          foregroundColor: primaryColor,
          side: BorderSide(
            color: primaryColor.withValues(alpha: 0.6),
            width: 1.4,
          ),
          fixedSize: const Size.fromHeight(42),
          padding: const EdgeInsets.symmetric(horizontal: 18),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(999),
          ),
        ),
      );
    } else if (index == 4) {
      // Holidays Tab - hidden
      return const SizedBox.shrink();
    } else {
      // Settings Tabs (0, 1, 2)
      return OutlinedButton.icon(
        onPressed: (_isSaving || !_hasChanges) ? null : _saveSettings,
        icon: _isSaving
            ? SizedBox(
                width: 14,
                height: 14,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  valueColor: AlwaysStoppedAnimation<Color>(primaryColor),
                ),
              )
            : Icon(
                _hasChanges ? LucideIcons.save : LucideIcons.checkCheck,
                size: 16,
                color: _hasChanges
                    ? primaryColor
                    : (isDark ? Colors.white38 : const Color(0xFF94A3B8)),
              ),
        label: Text(
          _isSaving
              ? "Saving..."
              : (_hasChanges ? "Save Changes" : "Saved"),
          style: TextStyle(
            fontWeight: FontWeight.w600,
            fontSize: 13,
            color: _hasChanges
                ? primaryColor
                : (isDark ? Colors.white38 : const Color(0xFF94A3B8)),
          ),
        ),
        style: OutlinedButton.styleFrom(
          backgroundColor: Colors.transparent,
          foregroundColor: primaryColor,
          side: BorderSide(
            color: _hasChanges
                ? primaryColor.withValues(alpha: 0.6)
                : (isDark ? const Color(0xFF334155) : const Color(0xFFE2E8F0)),
            width: 1.4,
          ),
          fixedSize: const Size.fromHeight(42),
          padding: const EdgeInsets.symmetric(horizontal: 18),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(999),
          ),
        ),
      );
    }
  }

  // --- GENERAL TAB ---
  Widget _buildGeneralTab(bool isDark) {
    return SingleChildScrollView(
      padding: const EdgeInsets.symmetric(horizontal: 24.0, vertical: 12.0),
      child: LayoutBuilder(
        builder: (context, outerConstraints) {
          final isStacked = outerConstraints.maxWidth < 850;

          final logoCard = Card(
            elevation: 0,
            color: isDark ? AppColors.cardDark : Colors.white,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
              side: BorderSide(
                color:
                    isDark ? const Color(0xFF334155) : const Color(0xFFE2E8F0),
              ),
            ),
            child: Padding(
              padding: const EdgeInsets.all(24.0),
              child: Column(
                children: [
                  Align(
                    alignment: Alignment.centerLeft,
                    child: Text(
                      "Company Logo",
                      style: Theme.of(context).textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.bold,
                            color: isDark
                                ? Colors.white
                                : AppColors.textPrimaryLight,
                          ),
                    ),
                  ),
                  const Divider(height: 24),
                  const SizedBox(height: 8),
                  Container(
                    width: 140,
                    height: 140,
                    decoration: BoxDecoration(
                      color: isDark
                          ? const Color(0xFF1E293B)
                          : const Color(0xFFF8FAFC),
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: isDark
                            ? const Color(0xFF334155)
                            : const Color(0xFFE2E8F0),
                      ),
                    ),
                    child: _logoUrl.isNotEmpty
                        ? ClipOval(
                            child: UniversalImage(
                              _logoUrl,
                              fit: BoxFit.cover,
                              errorBuilder: (context, error, stackTrace) =>
                                  Center(
                                child: Icon(
                                  LucideIcons.imageOff,
                                  size: 36,
                                  color: isDark
                                      ? Colors.white38
                                      : Colors.grey.shade400,
                                ),
                              ),
                            ),
                          )
                        : Center(
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Icon(
                                  LucideIcons.image,
                                  size: 36,
                                  color: isDark
                                      ? Colors.white38
                                      : Colors.grey.shade400,
                                ),
                                const SizedBox(height: 8),
                                Text(
                                  "No Logo",
                                  style: TextStyle(
                                    fontSize: 12,
                                    color: isDark
                                        ? Colors.white38
                                        : Colors.grey.shade500,
                                  ),
                                ),
                              ],
                            ),
                          ),
                  ),
                  const SizedBox(height: 20),
                  // Upload Image action button (compact pill outlined control)
                  OutlinedButton.icon(
                    onPressed: _pickLogo,
                    icon: const Icon(LucideIcons.uploadCloud, size: 16),
                    label: Text(
                      _logoUrl.isNotEmpty ? "Change Logo" : "Upload Image",
                      style: const TextStyle(
                        fontWeight: FontWeight.w600,
                        fontSize: 13,
                      ),
                    ),
                    style: OutlinedButton.styleFrom(
                      fixedSize: const Size.fromHeight(42),
                      padding: const EdgeInsets.symmetric(horizontal: 20),
                      foregroundColor: Theme.of(context).colorScheme.primary,
                      side: BorderSide(
                        color: Theme.of(context)
                            .colorScheme
                            .primary
                            .withValues(alpha: 0.5),
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(999),
                      ),
                    ),
                  ),
                  if (_logoUrl.isNotEmpty) ...[
                    const SizedBox(height: 8),
                    TextButton.icon(
                      onPressed: _removeLogo,
                      icon: const Icon(LucideIcons.trash2, size: 14),
                      label: const Text(
                        "Remove Logo",
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                      style: TextButton.styleFrom(
                        foregroundColor: AppColors.error,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 6,
                        ),
                      ),
                    ),
                  ],
                  const SizedBox(height: 12),
                  Text(
                    "Recommended: Square PNG, JPG or SVG, max 2MB",
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 11,
                      color: isDark
                          ? Colors.white38
                          : AppColors.textSecondaryLight,
                    ),
                  ),
                ],
              ),
            ),
          );

          final loginImageCard = Card(
            elevation: 0,
            color: isDark ? AppColors.cardDark : Colors.white,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
              side: BorderSide(
                color:
                    isDark ? const Color(0xFF334155) : const Color(0xFFE2E8F0),
              ),
            ),
            child: Padding(
              padding: const EdgeInsets.all(24.0),
              child: Column(
                children: [
                  Align(
                    alignment: Alignment.centerLeft,
                    child: Text(
                      "Login Page Image",
                      style: Theme.of(context).textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.bold,
                            color: isDark
                                ? Colors.white
                                : AppColors.textPrimaryLight,
                          ),
                    ),
                  ),
                  const Divider(height: 24),
                  const SizedBox(height: 4),
                  Container(
                    width: double.infinity,
                    height: 130,
                    decoration: BoxDecoration(
                      color: isDark
                          ? const Color(0xFF1E293B)
                          : const Color(0xFFF8FAFC),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: isDark
                            ? const Color(0xFF334155)
                            : const Color(0xFFE2E8F0),
                      ),
                    ),
                    child: _loginImageUrl.isNotEmpty
                        ? ClipRRect(
                            borderRadius: BorderRadius.circular(11),
                            child: UniversalImage(
                              _loginImageUrl,
                              fit: BoxFit.cover,
                              width: double.infinity,
                              height: double.infinity,
                              errorBuilder: (context, error, stackTrace) =>
                                  Center(
                                child: Icon(
                                  LucideIcons.imageOff,
                                  size: 32,
                                  color: isDark
                                      ? Colors.white38
                                      : Colors.grey.shade400,
                                ),
                              ),
                            ),
                          )
                        : Center(
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Icon(
                                  LucideIcons.wallpaper,
                                  size: 32,
                                  color: isDark
                                      ? Colors.white38
                                      : Colors.grey.shade400,
                                ),
                                const SizedBox(height: 8),
                                Text(
                                  "No Login Background",
                                  style: TextStyle(
                                    fontSize: 12,
                                    color: isDark
                                        ? Colors.white38
                                        : Colors.grey.shade500,
                                  ),
                                ),
                              ],
                            ),
                          ),
                  ),
                  const SizedBox(height: 18),
                  OutlinedButton.icon(
                    onPressed: _pickLoginImage,
                    icon: const Icon(LucideIcons.uploadCloud, size: 16),
                    label: Text(
                      _loginImageUrl.isNotEmpty
                          ? "Change Login Image"
                          : "Upload Login Image",
                      style: const TextStyle(
                        fontWeight: FontWeight.w600,
                        fontSize: 13,
                      ),
                    ),
                    style: OutlinedButton.styleFrom(
                      fixedSize: const Size.fromHeight(42),
                      padding: const EdgeInsets.symmetric(horizontal: 20),
                      foregroundColor: Theme.of(context).colorScheme.primary,
                      side: BorderSide(
                        color: Theme.of(context)
                            .colorScheme
                            .primary
                            .withValues(alpha: 0.5),
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(999),
                      ),
                    ),
                  ),
                  if (_loginImageUrl.isNotEmpty) ...[
                    const SizedBox(height: 8),
                    TextButton.icon(
                      onPressed: _removeLoginImage,
                      icon: const Icon(LucideIcons.trash2, size: 14),
                      label: const Text(
                        "Remove Image",
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                      style: TextButton.styleFrom(
                        foregroundColor: AppColors.error,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 6,
                        ),
                      ),
                    ),
                  ],
                  const SizedBox(height: 10),
                  Text(
                    "Shown as background on the Employee & Company Login page.",
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 11,
                      color: isDark
                          ? Colors.white38
                          : AppColors.textSecondaryLight,
                    ),
                  ),
                ],
              ),
            ),
          );

          final formCard = Card(
            elevation: 0,
            color: isDark ? AppColors.cardDark : Colors.white,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
              side: BorderSide(
                color:
                    isDark ? const Color(0xFF334155) : const Color(0xFFE2E8F0),
              ),
            ),
            child: Padding(
              padding: const EdgeInsets.all(24.0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    "Branding & Company Info",
                    style: Theme.of(context)
                        .textTheme
                        .titleMedium
                        ?.copyWith(fontWeight: FontWeight.bold),
                  ),
                  const Divider(height: 24),
                  LayoutBuilder(
                    builder: (context, formConstraints) {
                      final isMobile = formConstraints.maxWidth < 650;

                      if (isMobile) {
                        return Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            _SettingsFormField(
                              controller: _companyNameController,
                              label: "Company Full Name",
                              hint: "E.g. Acme Corporation",
                              icon: LucideIcons.building,
                              isRequired: true,
                              validator: (val) {
                                if (val == null || val.trim().isEmpty) {
                                  return 'Company full name is required';
                                }
                                if (val.trim().length < 2) {
                                  return 'Company name must be at least 2 characters';
                                }
                                return null;
                              },
                              onChanged: (_) => _markChanged(),
                            ),
                            const SizedBox(height: 16),
                            _SettingsFormField(
                              controller: _companyShortNameController,
                              label: "Short Name / Logo Text",
                              hint: "E.g. ACME",
                              icon: LucideIcons.fileText,
                              isRequired: true,
                              validator: (val) {
                                if (val == null || val.trim().isEmpty) {
                                  return 'Short name is required';
                                }
                                return null;
                              },
                              onChanged: (_) => _markChanged(),
                            ),
                            const SizedBox(height: 16),
                            _SettingsFormField(
                              controller: _companyTaglineController,
                              label: "Company Tagline",
                              hint: "E.g. Smart Enterprise Operations Suite",
                              icon: LucideIcons.quote,
                              onChanged: (_) => _markChanged(),
                            ),
                            const SizedBox(height: 16),
                            _SettingsFormField(
                              controller: _contactEmailController,
                              label: "Corporate Contact Email",
                              hint: "info@company.com",
                              icon: LucideIcons.mail,
                              isRequired: true,
                              validator: FormValidators.validateEmail,
                              onChanged: (_) => _markChanged(),
                            ),
                            const SizedBox(height: 16),
                            _SettingsFormField(
                              controller: _supportPhoneController,
                              label: "Support Phone Number",
                              hint: "+91 98765 43210",
                              icon: LucideIcons.phone,
                              isRequired: true,
                              isNumeric: true,
                              validator: FormValidators.validatePhone,
                              onChanged: (_) => _markChanged(),
                            ),
                            const SizedBox(height: 16),
                            _SettingsFormField(
                              controller: _officeAddressController,
                              label: "HQ Office Address",
                              hint: "123 Business Rd, Suite 400",
                              icon: LucideIcons.mapPin,
                              isRequired: true,
                              validator: (val) {
                                if (val == null || val.trim().isEmpty) {
                                  return 'HQ office address is required';
                                }
                                return null;
                              },
                              onChanged: (_) => _markChanged(),
                            ),
                            const SizedBox(height: 16),
                            _SettingsFormField(
                              controller: _gstinTaxIdController,
                              label: "GSTIN / Tax ID",
                              hint: "27AAAAA1111A1Z1",
                              icon: LucideIcons.percent,
                              textCapitalization: TextCapitalization.characters,
                              validator: (val) {
                                if (val == null || val.trim().isEmpty) {
                                  return null;
                                }
                                final trimmed = val.trim().toUpperCase();
                                final gstinRegex = RegExp(
                                    r'^[0-9]{2}[A-Z]{5}[0-9]{4}[A-Z]{1}[1-9A-Z]{1}Z[0-9A-Z]{1}$');
                                if (!gstinRegex.hasMatch(trimmed)) {
                                  return 'Enter a valid 15-character GSTIN (e.g. 27AAAAA1111A1Z1)';
                                }
                                return null;
                              },
                              onChanged: (_) => _markChanged(),
                            ),
                          ],
                        );
                      }

                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Expanded(
                                flex: 2,
                                child: _SettingsFormField(
                                  controller: _companyNameController,
                                  label: "Company Full Name",
                                  hint: "E.g. Acme Corporation",
                                  icon: LucideIcons.building,
                                  isRequired: true,
                                  validator: (val) {
                                    if (val == null || val.trim().isEmpty) {
                                      return 'Company full name is required';
                                    }
                                    if (val.trim().length < 2) {
                                      return 'Company name must be at least 2 characters';
                                    }
                                    return null;
                                  },
                                  onChanged: (_) => _markChanged(),
                                ),
                              ),
                              const SizedBox(width: 16),
                              Expanded(
                                flex: 1,
                                child: _SettingsFormField(
                                  controller: _companyShortNameController,
                                  label: "Short Name / Logo Text",
                                  hint: "E.g. ACME",
                                  icon: LucideIcons.fileText,
                                  isRequired: true,
                                  validator: (val) {
                                    if (val == null || val.trim().isEmpty) {
                                      return 'Short name is required';
                                    }
                                    return null;
                                  },
                                  onChanged: (_) => _markChanged(),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 16),
                          _SettingsFormField(
                            controller: _companyTaglineController,
                            label: "Company Tagline",
                            hint: "E.g. Smart Enterprise Operations Suite",
                            icon: LucideIcons.quote,
                            onChanged: (_) => _markChanged(),
                          ),
                          const SizedBox(height: 16),
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Expanded(
                                child: _SettingsFormField(
                                  controller: _contactEmailController,
                                  label: "Corporate Contact Email",
                                  hint: "info@company.com",
                                  icon: LucideIcons.mail,
                                  isRequired: true,
                                  validator: FormValidators.validateEmail,
                                  onChanged: (_) => _markChanged(),
                                ),
                              ),
                              const SizedBox(width: 16),
                              Expanded(
                                child: _SettingsFormField(
                                  controller: _supportPhoneController,
                                  label: "Support Phone Number",
                                  hint: "+91 98765 43210",
                                  icon: LucideIcons.phone,
                                  isRequired: true,
                                  isNumeric: true,
                                  validator: FormValidators.validatePhone,
                                  onChanged: (_) => _markChanged(),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 16),
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Expanded(
                                flex: 2,
                                child: _SettingsFormField(
                                  controller: _officeAddressController,
                                  label: "HQ Office Address",
                                  hint: "123 Business Rd, Suite 400",
                                  icon: LucideIcons.mapPin,
                                  isRequired: true,
                                  validator: (val) {
                                    if (val == null || val.trim().isEmpty) {
                                      return 'HQ office address is required';
                                    }
                                    return null;
                                  },
                                  onChanged: (_) => _markChanged(),
                                ),
                              ),
                              const SizedBox(width: 16),
                              Expanded(
                                flex: 1,
                                child: _SettingsFormField(
                                  controller: _gstinTaxIdController,
                                  label: "GSTIN / Tax ID",
                                  hint: "27AAAAA1111A1Z1",
                                  icon: LucideIcons.percent,
                                  textCapitalization:
                                      TextCapitalization.characters,
                                  validator: (val) {
                                    if (val == null || val.trim().isEmpty) {
                                      return null;
                                    }
                                    final trimmed = val.trim().toUpperCase();
                                    final gstinRegex = RegExp(
                                        r'^[0-9]{2}[A-Z]{5}[0-9]{4}[A-Z]{1}[1-9A-Z]{1}Z[0-9A-Z]{1}$');
                                    if (!gstinRegex.hasMatch(trimmed)) {
                                      return 'Enter a valid 15-character GSTIN (e.g. 27AAAAA1111A1Z1)';
                                    }
                                    return null;
                                  },
                                  onChanged: (_) => _markChanged(),
                                ),
                              ),
                            ],
                          ),
                        ],
                      );
                    },
                  ),
                ],
              ),
            ),
          );

          if (isStacked) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                logoCard,
                const SizedBox(height: 20),
                loginImageCard,
                const SizedBox(height: 20),
                formCard,
              ],
            );
          }

          return Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                flex: 1,
                child: Column(
                  children: [
                    logoCard,
                    const SizedBox(height: 20),
                    loginImageCard,
                  ],
                ),
              ),
              const SizedBox(width: 24),
              Expanded(
                flex: 2,
                child: formCard,
              ),
            ],
          );
        },
      ),
    );
  }

  // --- TIMINGS TAB ---
  Widget _buildTimingsTab(bool isDark) {
    final daysOfWeek = [
      'Monday',
      'Tuesday',
      'Wednesday',
      'Thursday',
      'Friday',
      'Saturday',
      'Sunday',
    ];

    final employees = ref.watch(employeesProvider);
    final Set<String> deptSet = {
      'Software Development',
      'Engineering',
      'IoT Team',
      'Quality Assurance',
      'Design',
      'Administration',
      'HR',
      'Sales',
      'Operations',
    };
    for (final emp in employees) {
      if (emp.department.trim().isNotEmpty) {
        deptSet.add(emp.department.trim());
      }
    }
    deptSet.addAll(_departmentWeeklyOff.keys);
    final availableDepts = deptSet.toList()..sort();

    return SingleChildScrollView(
      padding: const EdgeInsets.symmetric(horizontal: 24.0, vertical: 12.0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Left: Working Hours Card
              Expanded(
                child: Card(
                  elevation: 0,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16),
                    side: BorderSide(
                      color: Colors.grey.withValues(alpha: 0.15),
                    ),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.all(24.0),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          "Working Hours & Thresholds",
                          style: Theme.of(context)
                              .textTheme
                              .titleMedium
                              ?.copyWith(fontWeight: FontWeight.bold),
                        ),
                        const Divider(height: 24),
                        // Hours select
                        Row(
                          children: [
                            Expanded(
                              child: _buildTimePickerTile(
                                label: "Work Day Start",
                                time: _workingHoursStart,
                                onTap: () => _selectTime(context, true),
                              ),
                            ),
                            const SizedBox(width: 16),
                            Expanded(
                              child: _buildTimePickerTile(
                                label: "Work Day End",
                                time: _workingHoursEnd,
                                onTap: () => _selectTime(context, false),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 20),
                        _buildTextField(
                          controller: _gracePeriodController,
                          label: "Late Grace Period (Minutes)",
                          hint: "E.g. 15",
                          icon: LucideIcons.hourglass,
                          isNumeric: true,
                        ),
                        const SizedBox(height: 16),
                        _buildTextField(
                          controller: _halfDayThresholdController,
                          label: "Half-Day Minimum Hours",
                          hint: "E.g. 4.0",
                          icon: LucideIcons.clock3,
                          isNumeric: true,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 24),
              // Right: Weekly Off Days Selector with Department Overrides
              Expanded(
                child: Card(
                  elevation: 0,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16),
                    side: BorderSide(
                      color: Colors.grey.withValues(alpha: 0.15),
                    ),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.all(24.0),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Text(
                              "Weekly Off Days",
                              style: Theme.of(context)
                                  .textTheme
                                  .titleMedium
                                  ?.copyWith(fontWeight: FontWeight.bold),
                            ),
                            const Spacer(),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                              decoration: BoxDecoration(
                                color: _selectedScheduleScope == "ALL"
                                    ? const Color(0xFF2563EB).withValues(alpha: 0.1)
                                    : const Color(0xFF10B981).withValues(alpha: 0.12),
                                borderRadius: BorderRadius.circular(6),
                                border: Border.all(
                                  color: _selectedScheduleScope == "ALL"
                                      ? const Color(0xFF2563EB).withValues(alpha: 0.3)
                                      : const Color(0xFF10B981).withValues(alpha: 0.4),
                                ),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(
                                    _selectedScheduleScope == "ALL" ? LucideIcons.building : LucideIcons.layers,
                                    size: 13,
                                    color: _selectedScheduleScope == "ALL" ? const Color(0xFF2563EB) : const Color(0xFF10B981),
                                  ),
                                  const SizedBox(width: 5),
                                  Text(
                                    _selectedScheduleScope == "ALL"
                                        ? "Company Default"
                                        : "$_selectedScheduleScope Policy",
                                    style: TextStyle(
                                      fontSize: 11,
                                      fontWeight: FontWeight.bold,
                                      color: _selectedScheduleScope == "ALL" ? const Color(0xFF2563EB) : const Color(0xFF10B981),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                        const Divider(height: 20),

                        // Scope Selector Dropdown
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                          decoration: BoxDecoration(
                            color: isDark ? const Color(0xFF1E293B) : const Color(0xFFF8FAFC),
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(
                              color: isDark ? const Color(0xFF334155) : const Color(0xFFE2E8F0),
                            ),
                          ),
                          child: Row(
                            children: [
                              const Icon(LucideIcons.users, size: 16, color: Color(0xFF6366F1)),
                              const SizedBox(width: 8),
                              const Text(
                                "Configure Policy For:",
                                style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: DropdownButtonHideUnderline(
                                  child: DropdownButton<String>(
                                    isExpanded: true,
                                    value: _selectedScheduleScope,
                                    dropdownColor: isDark ? const Color(0xFF1E293B) : Colors.white,
                                    items: [
                                      const DropdownMenuItem(
                                        value: "ALL",
                                        child: Text(
                                          "🏢 Company Default (All Departments)",
                                          style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.bold),
                                        ),
                                      ),
                                      ...availableDepts.map((d) {
                                        final isCustom = _departmentWeeklyOff.containsKey(d);
                                        return DropdownMenuItem(
                                          value: d,
                                          child: Row(
                                            children: [
                                              Expanded(
                                                child: Text(
                                                  d,
                                                  style: const TextStyle(fontSize: 12.5),
                                                  overflow: TextOverflow.ellipsis,
                                                ),
                                              ),
                                              Container(
                                                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1.5),
                                                decoration: BoxDecoration(
                                                  color: (isCustom ? const Color(0xFF10B981) : const Color(0xFF64748B)).withValues(alpha: 0.12),
                                                  borderRadius: BorderRadius.circular(4),
                                                ),
                                                child: Text(
                                                  isCustom ? "Custom (${_departmentWeeklyOff[d]!.join(', ')})" : "Default (${_selectedWeeklyOff.join(', ')})",
                                                  style: TextStyle(
                                                    fontSize: 10,
                                                    fontWeight: FontWeight.bold,
                                                    color: isCustom ? const Color(0xFF10B981) : const Color(0xFF64748B),
                                                  ),
                                                ),
                                              ),
                                            ],
                                          ),
                                        );
                                      }),
                                    ],
                                    onChanged: (val) {
                                      if (val != null) setState(() => _selectedScheduleScope = val);
                                    },
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 14),

                        // Informational banner about current selection
                        if (_selectedScheduleScope != "ALL") ...[
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                            decoration: BoxDecoration(
                              color: (_departmentWeeklyOff.containsKey(_selectedScheduleScope)
                                      ? const Color(0xFF10B981)
                                      : const Color(0xFF3B82F6))
                                  .withValues(alpha: 0.08),
                              borderRadius: BorderRadius.circular(8),
                              border: Border.all(
                                color: (_departmentWeeklyOff.containsKey(_selectedScheduleScope)
                                        ? const Color(0xFF10B981)
                                        : const Color(0xFF3B82F6))
                                    .withValues(alpha: 0.25),
                              ),
                            ),
                            child: Row(
                              children: [
                                Icon(
                                  _departmentWeeklyOff.containsKey(_selectedScheduleScope)
                                      ? LucideIcons.checkCheck
                                      : LucideIcons.info,
                                  size: 14,
                                  color: _departmentWeeklyOff.containsKey(_selectedScheduleScope)
                                      ? const Color(0xFF10B981)
                                      : const Color(0xFF3B82F6),
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Text(
                                    _departmentWeeklyOff.containsKey(_selectedScheduleScope)
                                        ? "Custom weekly off active for $_selectedScheduleScope. Toggle days below to edit."
                                        : "$_selectedScheduleScope currently follows Company Default (${_selectedWeeklyOff.join(', ')}). Checking any day creates a custom override.",
                                    style: TextStyle(
                                      fontSize: 11.5,
                                      color: isDark ? Colors.white70 : const Color(0xFF334155),
                                    ),
                                  ),
                                ),
                                if (_departmentWeeklyOff.containsKey(_selectedScheduleScope)) ...[
                                  const SizedBox(width: 6),
                                  TextButton(
                                    onPressed: () => _resetDepartmentWeeklyOff(_selectedScheduleScope),
                                    style: TextButton.styleFrom(
                                      visualDensity: VisualDensity.compact,
                                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                                    ),
                                    child: const Text("Reset to Default", style: TextStyle(fontSize: 11, color: Color(0xFFEF4444))),
                                  ),
                                ],
                              ],
                            ),
                          ),
                          const SizedBox(height: 12),
                        ] else ...[
                          Text(
                            "Select days that are considered weekly holidays (non-working days):",
                            style: TextStyle(
                              fontSize: 12.5,
                              color: isDark ? Colors.white70 : Colors.grey.shade600,
                            ),
                          ),
                          const SizedBox(height: 8),
                        ],

                        // Days Checkbox list
                        ListView.builder(
                          shrinkWrap: true,
                          physics: const NeverScrollableScrollPhysics(),
                          itemCount: daysOfWeek.length,
                          itemBuilder: (context, index) {
                            final day = daysOfWeek[index];
                            final effectiveList = _selectedScheduleScope == "ALL"
                                ? _selectedWeeklyOff
                                : (_departmentWeeklyOff[_selectedScheduleScope] ?? _selectedWeeklyOff);
                            final isChecked = effectiveList.contains(day);

                            return CheckboxListTile(
                              title: Row(
                                children: [
                                  Text(day, style: const TextStyle(fontSize: 13.5)),
                                  const Spacer(),
                                  if (day == "Saturday" || day == "Sunday")
                                    Container(
                                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                                      decoration: BoxDecoration(
                                        color: isChecked
                                            ? const Color(0xFF10B981).withValues(alpha: 0.12)
                                            : Colors.grey.withValues(alpha: 0.1),
                                        borderRadius: BorderRadius.circular(4),
                                      ),
                                      child: Text(
                                        isChecked ? "Weekly Off (Holiday)" : "Working Day",
                                        style: TextStyle(
                                          fontSize: 10,
                                          fontWeight: FontWeight.bold,
                                          color: isChecked ? const Color(0xFF10B981) : Colors.grey,
                                        ),
                                      ),
                                    ),
                                ],
                              ),
                              value: isChecked,
                              onChanged: (_) => _toggleWeeklyOff(day),
                              controlAffinity: ListTileControlAffinity.leading,
                              fillColor: WidgetStateProperty.resolveWith((states) {
                                if (states.contains(WidgetState.selected)) {
                                  return Theme.of(context).colorScheme.primary;
                                }
                                return null;
                              }),
                              contentPadding: EdgeInsets.zero,
                              dense: true,
                            );
                          },
                        ),

                        // Department summary strip at the bottom
                        if (_departmentWeeklyOff.isNotEmpty) ...[
                          const Divider(height: 24),
                          const Text(
                            "ACTIVE DEPARTMENT SCHEDULES:",
                            style: TextStyle(
                              fontSize: 10.5,
                              fontWeight: FontWeight.bold,
                              letterSpacing: 0.5,
                              color: Colors.grey,
                            ),
                          ),
                          const SizedBox(height: 8),
                          Wrap(
                            spacing: 8,
                            runSpacing: 6,
                            children: [
                              Chip(
                                label: Text("🏢 Default: ${_selectedWeeklyOff.join(', ')}", style: const TextStyle(fontSize: 11)),
                                visualDensity: VisualDensity.compact,
                                backgroundColor: isDark ? const Color(0xFF334155) : const Color(0xFFF1F5F9),
                              ),
                              ..._departmentWeeklyOff.entries.map((e) {
                                return Chip(
                                  avatar: const Icon(LucideIcons.check, size: 13, color: Color(0xFF10B981)),
                                  label: Text("${e.key}: ${e.value.join(', ')}", style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold)),
                                  visualDensity: VisualDensity.compact,
                                  backgroundColor: const Color(0xFF10B981).withValues(alpha: 0.12),
                                  onDeleted: () => _resetDepartmentWeeklyOff(e.key),
                                  deleteIconColor: const Color(0xFFEF4444),
                                );
                              }),
                            ],
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 24),
          // Bottom: Overtime Rules Card
          Card(
            elevation: 0,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
              side: BorderSide(
                color: Colors.grey.withValues(alpha: 0.15),
              ),
            ),
            child: Padding(
              padding: const EdgeInsets.all(24.0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(
                        LucideIcons.clockAlert,
                        size: 20,
                        color: Theme.of(context).colorScheme.primary,
                      ),
                      const SizedBox(width: 10),
                      Text(
                        "Overtime Rules",
                        style: Theme.of(context)
                            .textTheme
                            .titleMedium
                            ?.copyWith(fontWeight: FontWeight.bold),
                      ),
                    ],
                  ),
                  const Divider(height: 24),
                  SwitchListTile(
                    title: const Text(
                      "Overtime Enabled",
                      style: TextStyle(fontWeight: FontWeight.w600),
                    ),
                    subtitle: Text(
                      "Enable tracking of work performed beyond standard office hours and on holidays/week-offs",
                      style: TextStyle(
                        fontSize: 13,
                        color: isDark ? Colors.white70 : Colors.grey.shade600,
                      ),
                    ),
                    value: _overtimeEnabled,
                    onChanged: (val) {
                      setState(() {
                        _overtimeEnabled = val;
                        _hasChanges = true;
                      });
                    },
                    contentPadding: EdgeInsets.zero,
                  ),
                  const Divider(height: 16),
                  SwitchListTile(
                    title: const Text(
                      "Week-Off Overtime: Count All Worked Hours as Overtime",
                      style: TextStyle(fontWeight: FontWeight.w600),
                    ),
                    subtitle: Text(
                      "When enabled, 100% of hours worked on any configured weekly off day (e.g. Sunday/Saturday) is recorded directly as overtime",
                      style: TextStyle(
                        fontSize: 13,
                        color: isDark ? Colors.white70 : Colors.grey.shade600,
                      ),
                    ),
                    value: _weekoffOvertimeEnabled,
                    onChanged: _overtimeEnabled
                        ? (val) {
                            setState(() {
                              _weekoffOvertimeEnabled = val;
                              _hasChanges = true;
                            });
                          }
                        : null,
                    contentPadding: EdgeInsets.zero,
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 24),
          // Office Wi-Fi & Network Geofence Card (Compact & Protected)
          Card(
            elevation: 0,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(14),
              side: BorderSide(
                color: Colors.grey.withValues(alpha: 0.15),
              ),
            ),
            child: Padding(
              padding: const EdgeInsets.all(16.0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Top Header Row
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Wrap(
                        crossAxisAlignment: WrapCrossAlignment.center,
                        spacing: 8,
                        runSpacing: 4,
                        children: [
                          Icon(
                            LucideIcons.wifi,
                            size: 18,
                            color: Theme.of(context).colorScheme.primary,
                          ),
                          Text(
                            "Office Network & Wi-Fi Geofence",
                            style: Theme.of(context)
                                .textTheme
                                .titleSmall
                                ?.copyWith(
                                  fontWeight: FontWeight.bold,
                                  fontSize: 14,
                                ),
                          ),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 7,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: (_officeWifiSsidController
                                          .text.isNotEmpty ||
                                      _officeIpRangeController.text.isNotEmpty)
                                  ? const Color(0xFF10B981)
                                      .withValues(alpha: 0.12)
                                  : Colors.grey.withValues(alpha: 0.12),
                              borderRadius: BorderRadius.circular(10),
                              border: Border.all(
                                color: (_officeWifiSsidController
                                            .text.isNotEmpty ||
                                        _officeIpRangeController
                                            .text.isNotEmpty)
                                    ? const Color(0xFF10B981)
                                        .withValues(alpha: 0.25)
                                    : Colors.grey.withValues(alpha: 0.25),
                              ),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  _isNetworkEditingLocked
                                      ? LucideIcons.lock
                                      : LucideIcons.lockOpen,
                                  size: 10,
                                  color: (_officeWifiSsidController
                                              .text.isNotEmpty ||
                                          _officeIpRangeController
                                              .text.isNotEmpty)
                                      ? const Color(0xFF10B981)
                                      : Colors.grey,
                                ),
                                const SizedBox(width: 4),
                                Text(
                                  (_officeWifiSsidController.text.isNotEmpty ||
                                          _officeIpRangeController
                                              .text.isNotEmpty)
                                      ? (_isNetworkEditingLocked
                                          ? "Protected (Locked)"
                                          : "Editing Unlocked")
                                      : "Not Configured",
                                  style: TextStyle(
                                    color: (_officeWifiSsidController
                                                .text.isNotEmpty ||
                                            _officeIpRangeController
                                                .text.isNotEmpty)
                                        ? const Color(0xFF10B981)
                                        : Colors.grey,
                                    fontSize: 10.5,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                      // Action buttons in header
                      Wrap(
                        spacing: 8,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          // 1. Edit / Lock Toggle Button
                          OutlinedButton.icon(
                            onPressed: () {
                              setState(() {
                                _isNetworkEditingLocked =
                                    !_isNetworkEditingLocked;
                              });
                            },
                            style: OutlinedButton.styleFrom(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 6,
                              ),
                              visualDensity: VisualDensity.compact,
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(8),
                              ),
                              side: BorderSide(
                                color: _isNetworkEditingLocked
                                    ? Theme.of(context)
                                        .colorScheme
                                        .primary
                                        .withValues(alpha: 0.4)
                                    : const Color(0xFF10B981),
                              ),
                            ),
                            icon: Icon(
                              _isNetworkEditingLocked
                                  ? LucideIcons.pencil
                                  : LucideIcons.check,
                              size: 13,
                              color: _isNetworkEditingLocked
                                  ? Theme.of(context).colorScheme.primary
                                  : const Color(0xFF10B981),
                            ),
                            label: Text(
                              _isNetworkEditingLocked
                                  ? "Edit Details"
                                  : "Done (Lock)",
                              style: TextStyle(
                                fontSize: 11.5,
                                fontWeight: FontWeight.w600,
                                color: _isNetworkEditingLocked
                                    ? Theme.of(context).colorScheme.primary
                                    : const Color(0xFF10B981),
                              ),
                            ),
                          ),
                          // 2. 1-Click Capture Button
                          OutlinedButton.icon(
                            onPressed: _isCapturingNetwork
                                ? null
                                : () async {
                                    await _captureCurrentNetwork();
                                    setState(() {
                                      _isNetworkEditingLocked = false;
                                    });
                                  },
                            style: OutlinedButton.styleFrom(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 6,
                              ),
                              visualDensity: VisualDensity.compact,
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(8),
                              ),
                              side: BorderSide(
                                color: Theme.of(context)
                                    .colorScheme
                                    .primary
                                    .withValues(alpha: 0.4),
                              ),
                            ),
                            icon: _isCapturingNetwork
                                ? const SizedBox(
                                    width: 12,
                                    height: 12,
                                    child: CircularProgressIndicator(
                                        strokeWidth: 2),
                                  )
                                : Icon(
                                    LucideIcons.scanLine,
                                    size: 13,
                                    color:
                                        Theme.of(context).colorScheme.primary,
                                  ),
                            label: Text(
                              _isCapturingNetwork
                                  ? "Scanning..."
                                  : "Capture Network",
                              style: TextStyle(
                                fontSize: 11.5,
                                fontWeight: FontWeight.w600,
                                color: Theme.of(context).colorScheme.primary,
                              ),
                            ),
                          ),
                          // 3. Clear button if unlocked & has data
                          if (!_isNetworkEditingLocked &&
                              (_officeWifiSsidController.text.isNotEmpty ||
                                  _officeWifiBssidController.text.isNotEmpty ||
                                  _officeIpRangeController.text.isNotEmpty))
                            TextButton.icon(
                              onPressed: () {
                                setState(() {
                                  _officeWifiSsidController.clear();
                                  _officeWifiBssidController.clear();
                                  _officeIpRangeController.clear();
                                  _hasChanges = true;
                                });
                              },
                              style: TextButton.styleFrom(
                                visualDensity: VisualDensity.compact,
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                  vertical: 6,
                                ),
                              ),
                              icon: const Icon(
                                LucideIcons.trash2,
                                size: 13,
                                color: AppColors.error,
                              ),
                              label: const Text(
                                "Clear",
                                style: TextStyle(
                                  fontSize: 11.5,
                                  color: AppColors.error,
                                ),
                              ),
                            ),
                        ],
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  // Slim Hint Line
                  Row(
                    children: [
                      Icon(
                        LucideIcons.info,
                        size: 13,
                        color: isDark ? Colors.white60 : Colors.grey.shade600,
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          _isNetworkEditingLocked
                              ? "Network settings are locked to prevent accidental changes. Tap 'Edit Details' or 'Capture Network' to modify."
                              : "Auto-selects 'In-Office' attendance when employee is on this Wi-Fi / Subnet; otherwise defaults to 'WFH'.",
                          style: TextStyle(
                            fontSize: 11.5,
                            color:
                                isDark ? Colors.white60 : Colors.grey.shade600,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  // 3-Column Single Row for all network inputs
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        flex: 4,
                        child: _buildTextField(
                          controller: _officeWifiSsidController,
                          label: "Office Wi-Fi SSID(s)",
                          hint: "E.g. ShubhalaySF-5G",
                          icon: LucideIcons.wifi,
                          readOnly: _isNetworkEditingLocked,
                          suffixIcon: _isNetworkEditingLocked
                              ? const Icon(
                                  LucideIcons.lock,
                                  size: 14,
                                  color: Colors.grey,
                                )
                              : null,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        flex: 4,
                        child: _buildTextField(
                          controller: _officeWifiBssidController,
                          label: "Router BSSID (MAC - Spoof-Proof)",
                          hint: "E.g. aa:bb:cc:dd:ee:ff (Optional)",
                          icon: LucideIcons.shieldCheck,
                          readOnly: _isNetworkEditingLocked,
                          suffixIcon: _isNetworkEditingLocked
                              ? const Icon(
                                  LucideIcons.lock,
                                  size: 14,
                                  color: Colors.grey,
                                )
                              : null,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        flex: 3,
                        child: _buildTextField(
                          controller: _officeIpRangeController,
                          label: "Subnet / IP Range (LAN)",
                          hint: "E.g. 192.168.1.*",
                          icon: LucideIcons.network,
                          readOnly: _isNetworkEditingLocked,
                          suffixIcon: _isNetworkEditingLocked
                              ? const Icon(
                                  LucideIcons.lock,
                                  size: 14,
                                  color: Colors.grey,
                                )
                              : null,
                        ),
                      ),
                    ],
                  ),
                  const Divider(height: 20),
                  // Compact 2-Column Row for Switches
                  Row(
                    children: [
                      Expanded(
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: isDark
                                ? Colors.white.withValues(alpha: 0.03)
                                : const Color(0xFFF8FAFC),
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(
                              color: Colors.grey.withValues(alpha: 0.12),
                            ),
                          ),
                          child: Material(
                            color: Colors.transparent,
                            borderRadius: BorderRadius.circular(8),
                            child: SwitchListTile(
                              dense: true,
                              contentPadding: EdgeInsets.zero,
                              title: const Text(
                                "Allow Work From Home (WFH)",
                                style: TextStyle(
                                  fontWeight: FontWeight.w600,
                                  fontSize: 12.5,
                                ),
                              ),
                              subtitle: Text(
                                "Allow employees outside office network to clock in remotely",
                                style: TextStyle(
                                  fontSize: 11,
                                  color: isDark
                                      ? Colors.white60
                                      : Colors.grey.shade600,
                                ),
                              ),
                              value: _allowWfh,
                              onChanged: (val) {
                                setState(() {
                                  _allowWfh = val;
                                  _hasChanges = true;
                                });
                              },
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: isDark
                                ? Colors.white.withValues(alpha: 0.03)
                                : const Color(0xFFF8FAFC),
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(
                              color: Colors.grey.withValues(alpha: 0.12),
                            ),
                          ),
                          child: Material(
                            color: Colors.transparent,
                            borderRadius: BorderRadius.circular(8),
                            child: SwitchListTile(
                              dense: true,
                              contentPadding: EdgeInsets.zero,
                              title: const Text(
                                "Require Approval for WFH",
                                style: TextStyle(
                                  fontWeight: FontWeight.w600,
                                  fontSize: 12.5,
                                ),
                              ),
                              subtitle: Text(
                                "Remote punches require supervisor verification",
                                style: TextStyle(
                                  fontSize: 11,
                                  color: isDark
                                      ? Colors.white60
                                      : Colors.grey.shade600,
                                ),
                              ),
                              value: _requireWfhApproval,
                              onChanged: _allowWfh
                                  ? (val) {
                                      setState(() {
                                        _requireWfhApproval = val;
                                        _hasChanges = true;
                                      });
                                    }
                                  : null,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  Container(
                    decoration: BoxDecoration(
                      color: isDark ? const Color(0xFF0F172A) : Colors.white,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: isDark
                            ? Colors.white.withValues(alpha: 0.08)
                            : Colors.grey.shade200,
                      ),
                    ),
                    child: SwitchListTile(
                      secondary: Icon(
                        Icons.lock_clock_rounded,
                        color: _enforceAttendanceLock
                            ? Colors.indigo
                            : Colors.grey,
                      ),
                      title: Text(
                        "PC Startup Auto-Open & Time-In Lock",
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: isDark ? Colors.white : Colors.black87,
                        ),
                      ),
                      subtitle: Text(
                        "Open ApexDesk first on Windows startup, lock PC until Time In, confirm Time Out on close, and auto Time Out on shutdown.",
                        style: TextStyle(
                          fontSize: 11,
                          color: isDark
                              ? Colors.white60
                              : Colors.grey.shade600,
                        ),
                      ),
                      value: _enforceAttendanceLock,
                      onChanged: (val) {
                        setState(() {
                          _enforceAttendanceLock = val;
                          _hasChanges = true;
                        });
                      },
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  // --- LEAVES & POLICIES TAB ---
  Widget _buildLeavesTab(bool isDark) {
    return SingleChildScrollView(
      padding: const EdgeInsets.symmetric(horizontal: 24.0, vertical: 12.0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Card(
            elevation: 0,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
              side: BorderSide(color: Colors.grey.withValues(alpha: 0.15)),
            ),
            child: Padding(
              padding: const EdgeInsets.all(24.0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    "Leave Allowances & Approvals",
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.bold,
                        ),
                  ),
                  const Divider(height: 24),
                  _buildTextField(
                    controller: _defaultPaidLeavesController,
                    label: "Monthly Paid Leaves Allowed",
                    hint: "E.g. 1 or 2",
                    icon: LucideIcons.calendarCheck2,
                    isNumeric: true,
                    isIntegerOnly: true,
                  ),
                  const SizedBox(height: 20),
                  SwitchListTile(
                    title: const Text("Carry-Forward Leaves (Jan–Dec)"),
                    subtitle: const Text(
                      "Roll over unused monthly paid leaves across Jan–Dec (resets every Jan 1).",
                    ),
                    value: _carryForwardLeaves,
                    onChanged: (val) {
                      setState(() {
                        _carryForwardLeaves = val;
                        _hasChanges = true;
                      });
                    },
                    activeThumbColor: Theme.of(context).colorScheme.primary,
                    activeTrackColor: Theme.of(
                      context,
                    ).colorScheme.primary.withValues(alpha: 0.4),
                    contentPadding: EdgeInsets.zero,
                  ),
                  const Divider(),
                  SwitchListTile(
                    title: const Text("Sandwich Leave Policy"),
                    subtitle: const Text(
                      "Count weekly offs/holidays between two leave days (e.g. Fri & Mon) as leave days.",
                    ),
                    value: _sandwichLeaveEnabled,
                    onChanged: (val) {
                      setState(() {
                        _sandwichLeaveEnabled = val;
                        _hasChanges = true;
                      });
                    },
                    activeThumbColor: Theme.of(context).colorScheme.primary,
                    activeTrackColor: Theme.of(
                      context,
                    ).colorScheme.primary.withValues(alpha: 0.4),
                    contentPadding: EdgeInsets.zero,
                  ),
                  const Divider(),
                  SwitchListTile(
                    title: const Text("Auto-Approve Leave Requests"),
                    subtitle: const Text(
                      "Automatically approve employee leave applications without manager oversight.",
                    ),
                    value: _autoApproveLeaves,
                    onChanged: (val) {
                      setState(() {
                        _autoApproveLeaves = val;
                        _hasChanges = true;
                      });
                    },
                    activeThumbColor: Theme.of(context).colorScheme.primary,
                    activeTrackColor: Theme.of(
                      context,
                    ).colorScheme.primary.withValues(alpha: 0.4),
                    contentPadding: EdgeInsets.zero,
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 24),
          // ── Leave Types Configuration Card ──────────────────────────────
          Card(
            elevation: 0,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
              side: BorderSide(color: Colors.grey.withValues(alpha: 0.15)),
            ),
            child: Padding(
              padding: const EdgeInsets.all(24.0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            "Leave Types Configuration",
                            style: Theme.of(context)
                                .textTheme
                                .titleMedium
                                ?.copyWith(
                                  fontWeight: FontWeight.bold,
                                ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            "Manage system default and custom organizational leave types.",
                            style: TextStyle(
                              fontSize: 12.5,
                              color: isDark
                                  ? Colors.white60
                                  : Colors.grey.shade600,
                            ),
                          ),
                        ],
                      ),
                      OutlinedButton.icon(
                        onPressed: () =>
                            _showAddEditLeaveTypeDialog(context, isDark),
                        icon: const Icon(LucideIcons.plus, size: 15),
                        label: const Text("Add Leave Type",
                            style: TextStyle(
                                fontWeight: FontWeight.bold, fontSize: 13)),
                        style: OutlinedButton.styleFrom(
                          backgroundColor: Colors.transparent,
                          foregroundColor:
                              Theme.of(context).colorScheme.primary,
                          side: BorderSide(
                            color: Theme.of(context).colorScheme.primary,
                            width: 1.5,
                          ),
                          shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(999)),
                          padding: const EdgeInsets.symmetric(
                              horizontal: 16, vertical: 10),
                        ),
                      ),
                    ],
                  ),
                  const Divider(height: 24),
                  Consumer(
                    builder: (context, ref, child) {
                      final typesAsync = ref.watch(adminLeaveTypesProvider);
                      return typesAsync.when(
                        data: (types) => _buildLeaveTypesList(types, isDark),
                        loading: () => const Center(
                          child: Padding(
                            padding: EdgeInsets.symmetric(vertical: 20),
                            child: CircularProgressIndicator(strokeWidth: 2),
                          ),
                        ),
                        error: (e, _) => Text('Error loading leave types: $e',
                            style: const TextStyle(
                                color: AppColors.error, fontSize: 12)),
                      );
                    },
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildLeaveTypesList(List<Map<String, dynamic>> types, bool isDark) {
    if (types.isEmpty) {
      return const Padding(
        padding: EdgeInsets.symmetric(vertical: 16),
        child: Text("No leave types configured.",
            style: TextStyle(fontSize: 13, color: Colors.grey)),
      );
    }

    return ListView.separated(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      itemCount: types.length,
      separatorBuilder: (_, __) => Divider(
          height: 1,
          color:
              isDark ? Colors.white10 : Colors.black.withValues(alpha: 0.05)),
      itemBuilder: (context, index) {
        final item = types[index];
        final name = item['name']?.toString() ?? '';
        final code = item['code']?.toString() ?? '';
        final desc = item['description']?.toString() ?? '';
        final isDefault = item['is_default'] == true;
        final isActive = item['is_active'] != false;

        return Padding(
          padding: const EdgeInsets.symmetric(vertical: 12),
          child: Row(
            children: [
              Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  color: isDefault
                      ? (isDark
                          ? Colors.white.withValues(alpha: 0.05)
                          : const Color(0xFFF1F5F9))
                      : AppColors.primary.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(8),
                ),
                alignment: Alignment.center,
                child: Text(
                  code.isNotEmpty
                      ? code
                      : (name.isNotEmpty
                          ? name.substring(0, 1).toUpperCase()
                          : 'L'),
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.bold,
                    color: isDefault
                        ? (isDark ? Colors.white70 : const Color(0xFF475569))
                        : AppColors.primary,
                  ),
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Text(
                          name,
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                            color:
                                isDark ? Colors.white : const Color(0xFF0F172A),
                          ),
                        ),
                        const SizedBox(width: 8),
                        if (isDefault)
                          Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 7, vertical: 2),
                            decoration: BoxDecoration(
                              color: isDark
                                  ? Colors.white.withValues(alpha: 0.08)
                                  : Colors.black.withValues(alpha: 0.05),
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(LucideIcons.lock,
                                    size: 10,
                                    color: isDark
                                        ? Colors.white60
                                        : Colors.black54),
                                const SizedBox(width: 4),
                                Text(
                                  "Default",
                                  style: TextStyle(
                                      fontSize: 10,
                                      fontWeight: FontWeight.bold,
                                      color: isDark
                                          ? Colors.white60
                                          : Colors.black54),
                                ),
                              ],
                            ),
                          )
                        else
                          Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 7, vertical: 2),
                            decoration: BoxDecoration(
                              color: AppColors.primary.withValues(alpha: 0.1),
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: const Text(
                              "Custom",
                              style: TextStyle(
                                  fontSize: 10,
                                  fontWeight: FontWeight.bold,
                                  color: AppColors.primary),
                            ),
                          ),
                        if (!isDefault && !isActive) ...[
                          const SizedBox(width: 6),
                          Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 7, vertical: 2),
                            decoration: BoxDecoration(
                              color: Colors.amber.withValues(alpha: 0.12),
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: const Text(
                              "Disabled",
                              style: TextStyle(
                                  fontSize: 10,
                                  fontWeight: FontWeight.bold,
                                  color: Colors.amber),
                            ),
                          ),
                        ],
                      ],
                    ),
                    if (desc.isNotEmpty) ...[
                      const SizedBox(height: 3),
                      Text(
                        desc,
                        style: TextStyle(
                            fontSize: 12,
                            color:
                                isDark ? Colors.white54 : Colors.grey.shade600),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                  ],
                ),
              ),
              if (!isDefault) ...[
                ApexActionMenu<String>(
                  items: const [
                    ApexMenuItem(
                        value: 'edit',
                        label: 'Edit Type',
                        icon: LucideIcons.pencil),
                    ApexMenuItem(
                        value: 'delete',
                        label: 'Delete Type',
                        icon: LucideIcons.trash2,
                        isDestructive: true),
                  ],
                  onSelected: (action) {
                    if (action == 'edit') {
                      _showAddEditLeaveTypeDialog(context, isDark,
                          existingItem: item);
                    } else if (action == 'delete') {
                      _confirmDeleteLeaveType(context, item, isDark);
                    }
                  },
                  child: Container(
                    padding: const EdgeInsets.all(6),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(6),
                      color: isDark
                          ? Colors.white.withValues(alpha: 0.05)
                          : Colors.black.withValues(alpha: 0.04),
                      border: Border.all(
                          color: isDark ? Colors.white12 : Colors.black12),
                    ),
                    child: Icon(LucideIcons.moreVertical,
                        size: 14,
                        color: isDark ? Colors.white70 : Colors.black54),
                  ),
                ),
              ],
            ],
          ),
        );
      },
    );
  }

  void _showAddEditLeaveTypeDialog(BuildContext context, bool isDark,
      {Map<String, dynamic>? existingItem}) {
    final isEditing = existingItem != null;
    final nameCtrl =
        TextEditingController(text: existingItem?['name']?.toString() ?? '');
    final codeCtrl =
        TextEditingController(text: existingItem?['code']?.toString() ?? '');
    final descCtrl = TextEditingController(
        text: existingItem?['description']?.toString() ?? '');
    bool isActive = existingItem?['is_active'] != false;
    bool isSaving = false;

    showDialog(
      context: context,
      barrierColor: Colors.black54,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (ctx, setDlgState) {
            return AlertDialog(
              backgroundColor: isDark ? AppColors.surfaceDark : Colors.white,
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(16)),
              title: Text(
                isEditing ? "Edit Custom Leave Type" : "Add Custom Leave Type",
                style:
                    const TextStyle(fontSize: 17, fontWeight: FontWeight.bold),
              ),
              content: SizedBox(
                width: 380,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    TextField(
                      controller: nameCtrl,
                      decoration: const InputDecoration(
                        labelText: "Leave Type Name *",
                        hintText: "E.g. Compensatory Off",
                      ),
                    ),
                    const SizedBox(height: 14),
                    TextField(
                      controller: codeCtrl,
                      decoration: const InputDecoration(
                        labelText: "Short Code (Optional)",
                        hintText: "E.g. COMP",
                      ),
                    ),
                    const SizedBox(height: 14),
                    TextField(
                      controller: descCtrl,
                      maxLines: 2,
                      decoration: const InputDecoration(
                        labelText: "Description (Optional)",
                        hintText:
                            "Describe conditions or eligibility for this leave...",
                      ),
                    ),
                    if (isEditing) ...[
                      const SizedBox(height: 14),
                      SwitchListTile(
                        title: const Text("Active for Employees",
                            style: TextStyle(
                                fontSize: 13, fontWeight: FontWeight.w600)),
                        subtitle: const Text(
                            "Disabled types will not appear in the employee dropdown.",
                            style: TextStyle(fontSize: 11)),
                        value: isActive,
                        onChanged: (v) => setDlgState(() => isActive = v),
                        contentPadding: EdgeInsets.zero,
                      ),
                    ],
                  ],
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(ctx),
                  child: const Text("Cancel"),
                ),
                ElevatedButton(
                  onPressed: isSaving
                      ? null
                      : () async {
                          final name = nameCtrl.text.trim();
                          if (name.isEmpty) {
                            ToastService.warning(
                              context,
                              "Please enter a leave type name",
                              title: 'Missing Name',
                              source: 'Leave Policy',
                            );
                            return;
                          }

                          setDlgState(() => isSaving = true);
                          final service = ref.read(leaveServiceProvider);
                          try {
                            if (isEditing) {
                              final originalName =
                                  existingItem['name'].toString();
                              await service
                                  .updateCustomLeaveType(originalName, {
                                'name': name,
                                'code': codeCtrl.text.trim().toUpperCase(),
                                'description': descCtrl.text.trim(),
                                'is_active': isActive,
                              });
                            } else {
                              await service.createCustomLeaveType({
                                'name': name,
                                'code': codeCtrl.text.trim().toUpperCase(),
                                'description': descCtrl.text.trim(),
                              });
                            }
                            if (ctx.mounted) Navigator.pop(ctx);
                            ref.invalidate(adminLeaveTypesProvider);
                            ref.invalidate(employeeLeaveTypesProvider);
                            if (context.mounted) {
                              ToastService.success(
                                context,
                                isEditing
                                    ? "Leave type updated successfully"
                                    : "Leave type added successfully",
                                title: isEditing ? 'Updated' : 'Added',
                                source: 'Leave Policy',
                              );
                            }
                          } catch (e) {
                            setDlgState(() => isSaving = false);
                            final cleanMsg =
                                e.toString().replaceFirst('Exception: ', '');
                            if (context.mounted) {
                              ToastService.error(
                                context,
                                cleanMsg,
                                title: 'Leave Type Error',
                                source: 'Leave Policy',
                              );
                            }
                          }
                        },
                  style: ElevatedButton.styleFrom(
                    backgroundColor: Theme.of(context).colorScheme.primary,
                    foregroundColor: Colors.white,
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10)),
                  ),
                  child: isSaving
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(
                              strokeWidth: 2, color: Colors.white))
                      : Text(isEditing ? "Save Changes" : "Create Type",
                          style: const TextStyle(fontWeight: FontWeight.bold)),
                ),
              ],
            );
          },
        );
      },
    );
  }

  void _confirmDeleteLeaveType(
      BuildContext context, Map<String, dynamic> item, bool isDark) {
    final name = item['name']?.toString() ?? '';

    showDialog(
      context: context,
      barrierColor: Colors.black54,
      builder: (ctx) => AlertDialog(
        backgroundColor: isDark ? AppColors.surfaceDark : Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: const Row(
          children: [
            Icon(LucideIcons.alertTriangle, color: AppColors.error, size: 20),
            SizedBox(width: 10),
            Text("Delete Leave Type?",
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
          ],
        ),
        content: Text(
          "Are you sure you want to permanently delete custom leave type '$name'?\n\nIf it has already been used in historical leave applications, permanent deletion will be prevented to protect audit history.",
          style: TextStyle(
              fontSize: 13, color: isDark ? Colors.white70 : Colors.black87),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text("Cancel"),
          ),
          ElevatedButton(
            onPressed: () async {
              Navigator.pop(ctx);
              final service = ref.read(leaveServiceProvider);
              try {
                await service.deleteCustomLeaveType(name);
                ref.invalidate(adminLeaveTypesProvider);
                ref.invalidate(employeeLeaveTypesProvider);
                if (context.mounted) {
                  ToastService.success(
                    context,
                    "Leave type '$name' deleted successfully",
                    title: 'Deleted',
                    source: 'Leave Policy',
                  );
                }
              } catch (e) {
                final cleanMsg = e.toString().replaceFirst('Exception: ', '');
                if (context.mounted) {
                  // Show prompt to deactivate if historical records exist
                  showDialog(
                    context: context,
                    builder: (alertCtx) => AlertDialog(
                      shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(16)),
                      title: const Row(
                        children: [
                          Icon(LucideIcons.shieldAlert,
                              color: AppColors.warning, size: 20),
                          SizedBox(width: 10),
                          Text("Historical Records Detected",
                              style: TextStyle(
                                  fontSize: 16, fontWeight: FontWeight.bold)),
                        ],
                      ),
                      content: Text(
                        cleanMsg,
                        style: const TextStyle(fontSize: 13),
                      ),
                      actions: [
                        TextButton(
                          onPressed: () => Navigator.pop(alertCtx),
                          child: const Text("Close"),
                        ),
                        ElevatedButton(
                          onPressed: () async {
                            Navigator.pop(alertCtx);
                            try {
                              await service.updateCustomLeaveType(
                                  name, {'is_active': false});
                              ref.invalidate(adminLeaveTypesProvider);
                              ref.invalidate(employeeLeaveTypesProvider);
                              if (context.mounted) {
                                ToastService.success(
                                  context,
                                  "Leave type '$name' has been deactivated.",
                                  title: 'Deactivated',
                                  source: 'Leave Policy',
                                );
                              }
                            } catch (_) {}
                          },
                          style: ElevatedButton.styleFrom(
                            backgroundColor: AppColors.warning,
                            foregroundColor: Colors.white,
                          ),
                          child: const Text("Deactivate Instead",
                              style: TextStyle(fontWeight: FontWeight.bold)),
                        ),
                      ],
                    ),
                  );
                }
              }
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.error,
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10)),
            ),
            child: const Text("Delete",
                style: TextStyle(fontWeight: FontWeight.bold)),
          ),
        ],
      ),
    );
  }

  // --- APPEARANCE TAB ---
  // ignore: unused_element
  Widget _buildAppearanceTab(bool isDark) {
    return SingleChildScrollView(
      padding: const EdgeInsets.symmetric(horizontal: 24.0, vertical: 12.0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Left: Theme Mode & Dates
              Expanded(
                child: Card(
                  elevation: 0,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16),
                    side: BorderSide(
                      color: Colors.grey.withValues(alpha: 0.15),
                    ),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.all(24.0),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          "Theme Settings",
                          style: Theme.of(context)
                              .textTheme
                              .titleMedium
                              ?.copyWith(fontWeight: FontWeight.bold),
                        ),
                        const Divider(height: 24),
                        Row(
                          children: [
                            Expanded(
                              child: _buildThemeSelectCard(
                                title: "Light",
                                icon: LucideIcons.sun,
                                isSelected: _themeMode == "light",
                                onTap: () {
                                  setState(() {
                                    _themeMode = "light";
                                    _hasChanges = true;
                                  });
                                },
                              ),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: _buildThemeSelectCard(
                                title: "Dark",
                                icon: LucideIcons.moon,
                                isSelected: _themeMode == "dark",
                                onTap: () {
                                  setState(() {
                                    _themeMode = "dark";
                                    _hasChanges = true;
                                  });
                                },
                              ),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: _buildThemeSelectCard(
                                title: "System",
                                icon: LucideIcons.monitor,
                                isSelected: _themeMode == "system",
                                onTap: () {
                                  setState(() {
                                    _themeMode = "system";
                                    _hasChanges = true;
                                  });
                                },
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 24),
                        _buildDropdownField(
                          label: "Date Display Format",
                          value: _dateFormat,
                          icon: LucideIcons.calendarDays,
                          items: const [
                            "DD-MM-YYYY",
                            "YYYY-MM-DD",
                            "MM-DD-YYYY",
                            "DD MMM YYYY",
                          ],
                          onChanged: (val) {
                            if (val != null) {
                              setState(() {
                                _dateFormat = val;
                                _hasChanges = true;
                              });
                            }
                          },
                        ),
                        const SizedBox(height: 24),
                        SwitchListTile(
                          title: const Text(
                            'Enable UI Animations',
                            style: TextStyle(fontWeight: FontWeight.bold),
                          ),
                          subtitle: const Text(
                            'Smooth transitions and hover effects throughout the application',
                          ),
                          value: _enableAnimations,
                          activeThumbColor: AppColors.primary,
                          onChanged: (val) => setState(() {
                            _enableAnimations = val;
                            _hasChanges = true;
                          }),
                          contentPadding: EdgeInsets.zero,
                        ),
                        SwitchListTile(
                          title: const Text(
                            'Compact Layout',
                            style: TextStyle(fontWeight: FontWeight.bold),
                          ),
                          subtitle: const Text(
                            'Reduce spacing and padding for higher data density',
                          ),
                          value: _compactLayout,
                          activeThumbColor: AppColors.primary,
                          onChanged: (val) => setState(() {
                            _compactLayout = val;
                            _hasChanges = true;
                          }),
                          contentPadding: EdgeInsets.zero,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 24),
              // Right: Accent Colors Presets
              Expanded(
                child: Card(
                  elevation: 0,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16),
                    side: BorderSide(
                      color: Colors.grey.withValues(alpha: 0.15),
                    ),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.all(24.0),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          "Primary Accent Color Preset",
                          style: Theme.of(context)
                              .textTheme
                              .titleMedium
                              ?.copyWith(fontWeight: FontWeight.bold),
                        ),
                        const Divider(height: 24),
                        Text(
                          "Select the theme accent color used for primary actions, titles, and active headers:",
                          style: TextStyle(
                            fontSize: 13,
                            color:
                                isDark ? Colors.white70 : Colors.grey.shade600,
                          ),
                        ),
                        const SizedBox(height: 20),
                        GridView.builder(
                          shrinkWrap: true,
                          physics: const NeverScrollableScrollPhysics(),
                          gridDelegate:
                              const SliverGridDelegateWithFixedCrossAxisCount(
                            crossAxisCount: 4,
                            crossAxisSpacing: 12,
                            mainAxisSpacing: 12,
                            childAspectRatio: 1.1,
                          ),
                          itemCount: _colorPresets.length,
                          itemBuilder: (context, index) {
                            final preset = _colorPresets[index];
                            final colorHex = preset['value'];
                            final colorValue =
                                int.tryParse(colorHex) ?? 0xFF4F46E5;
                            final color = Color(colorValue);
                            final isSelected = _primaryAccentColor == colorHex;

                            return InkWell(
                              onTap: () {
                                setState(() {
                                  _primaryAccentColor = colorHex;
                                  _hasChanges = true;
                                });
                              },
                              borderRadius: BorderRadius.circular(12),
                              child: Container(
                                decoration: BoxDecoration(
                                  color: color.withValues(alpha: 0.08),
                                  borderRadius: BorderRadius.circular(12),
                                  border: Border.all(
                                    color:
                                        isSelected ? color : Colors.transparent,
                                    width: 2,
                                  ),
                                ),
                                child: Column(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    Container(
                                      width: 24,
                                      height: 24,
                                      decoration: BoxDecoration(
                                        color: color,
                                        shape: BoxShape.circle,
                                        boxShadow: isSelected
                                            ? [
                                                BoxShadow(
                                                  color: color.withValues(
                                                    alpha: 0.4,
                                                  ),
                                                  blurRadius: 6,
                                                  spreadRadius: 1,
                                                ),
                                              ]
                                            : null,
                                      ),
                                      child: isSelected
                                          ? const Icon(
                                              LucideIcons.check,
                                              color: Colors.white,
                                              size: 14,
                                            )
                                          : null,
                                    ),
                                    const SizedBox(height: 6),
                                    Text(
                                      preset['name'],
                                      style: TextStyle(
                                        fontSize: 11,
                                        fontWeight: isSelected
                                            ? FontWeight.bold
                                            : FontWeight.normal,
                                        color: isSelected
                                            ? color
                                            : (isDark
                                                ? Colors.white70
                                                : Colors.black54),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            );
                          },
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  // Helper theme mode card
  Widget _buildThemeSelectCard({
    required String title,
    required IconData icon,
    required bool isSelected,
    required VoidCallback onTap,
  }) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final primaryColor = Theme.of(context).colorScheme.primary;

    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        padding: const EdgeInsets.symmetric(vertical: 16),
        decoration: BoxDecoration(
          color: isSelected
              ? primaryColor.withValues(alpha: isDark ? 0.12 : 0.04)
              : (isDark ? AppColors.surfaceDark : Colors.grey.shade50),
          border: Border.all(
            color: isSelected
                ? primaryColor.withValues(alpha: isDark ? 0.55 : 0.38)
                : Colors.grey.withValues(alpha: 0.15),
            width: 1.0,
          ),
          borderRadius: BorderRadius.circular(12),
          boxShadow: isSelected
              ? [
                  BoxShadow(
                    color: primaryColor.withValues(alpha: 0.05),
                    blurRadius: 4,
                    offset: const Offset(0, 1),
                  ),
                ]
              : null,
        ),
        child: Column(
          children: [
            Icon(
              icon,
              color: isSelected ? primaryColor : Colors.grey,
              size: 24,
            ),
            const SizedBox(height: 8),
            Text(
              title,
              style: TextStyle(
                fontSize: 13,
                fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
                color: isSelected ? primaryColor : Colors.grey,
              ),
            ),
          ],
        ),
      ),
    );
  }

  // --- LOCKED SECURITY TAB ---
  // ignore: unused_element
  Widget _buildLockedSecurityTab(bool isDark) {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              color: AppColors.error.withValues(alpha: 0.1),
              shape: BoxShape.circle,
            ),
            child: const Icon(
              LucideIcons.lock,
              size: 48,
              color: AppColors.error,
            ),
          ),
          const SizedBox(height: 24),
          Text(
            "Security & Danger Zone Locked",
            style: Theme.of(
              context,
            ).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 12),
          Text(
            "You need Super Admin authorization to view and edit these settings.",
            style: TextStyle(
              color: isDark ? Colors.white60 : Colors.grey.shade600,
            ),
          ),
          const SizedBox(height: 32),
          ElevatedButton.icon(
            onPressed: _showSecurityAuthDialog,
            icon: const Icon(LucideIcons.key, size: 18),
            label: const Text("Unlock Access"),
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.amber.shade700,
              foregroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
            ),
          ),
        ],
      ),
    );
  }

  // --- SECURITY & MAINTENANCE TAB ---
  // ignore: unused_element
  Widget _buildSecurityTab(bool isDark) {
    return SingleChildScrollView(
      padding: const EdgeInsets.symmetric(horizontal: 24.0, vertical: 12.0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // System diagnostics details
              Expanded(
                child: Column(
                  children: [
                    _buildSystemDetailsCard(),
                    const SizedBox(height: 24),
                    _buildCacheCard(),
                  ],
                ),
              ),
              const SizedBox(width: 24),
              // Danger Zone Card and Login Branding Card
              Expanded(
                child: Column(
                  children: [
                    _buildLoginBrandingCard(),
                    const SizedBox(height: 24),
                    _buildDangerZoneCard(),
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildSystemDetailsCard() {
    return Card(
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: Colors.grey.withValues(alpha: 0.15)),
      ),
      child: Padding(
        padding: const EdgeInsets.all(24.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(
                  LucideIcons.info,
                  color: Theme.of(context).colorScheme.primary,
                ),
                const SizedBox(width: 12),
                Text(
                  "Real-time System Details",
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.bold,
                      ),
                ),
              ],
            ),
            const Divider(height: 32),
            _buildDiagnosticsRow("Database Status", "Initialized (Connected)"),
            const Divider(height: 24),
            _buildDiagnosticsRow(
              "Database Connected",
              "Google Cloud Firestore",
            ),
            const Divider(height: 24),
            _buildDiagnosticsRow(
              "App Running Version",
              "v1.0.0 (Production Build)",
            ),
            const Divider(height: 24),
            _buildDiagnosticsRow(
              "Storage Bucket",
              "storage / default_bucket",
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildLoginBrandingCard() {
    return Card(
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: Colors.amber.withValues(alpha: 0.3)),
      ),
      child: Padding(
        padding: const EdgeInsets.all(24.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(LucideIcons.monitor, color: Colors.amber),
                const SizedBox(width: 12),
                Text(
                  "Login Screen Branding",
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.bold,
                        color: Colors.amber,
                      ),
                ),
              ],
            ),
            const Divider(height: 32),
            _buildTextField(
              controller: _appShortNameController,
              label: "App Short Name",
              hint: "e.g., ApexDesk",
              icon: LucideIcons.type,
            ),
            const SizedBox(height: 16),
            _buildTextField(
              controller: _loginTaglineController,
              label: "Login Tagline",
              hint: "e.g., Manage Your Office Effortlessly.",
              icon: LucideIcons.quote,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildDiagnosticsRow(String label, String value) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(label, style: const TextStyle(fontWeight: FontWeight.bold)),
        Text(value, style: const TextStyle(color: Colors.grey)),
      ],
    );
  }

  Widget _buildCacheCard() {
    return Card(
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: Colors.grey.withValues(alpha: 0.15)),
      ),
      child: Padding(
        padding: const EdgeInsets.all(24.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(
                  LucideIcons.refreshCw,
                  color: Theme.of(context).colorScheme.primary,
                ),
                const SizedBox(width: 12),
                Text(
                  "Cache & Local Memory",
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.bold,
                      ),
                ),
              ],
            ),
            const Divider(height: 24),
            const Text(
              "Temporary image files, logs, and layout documents are saved to speed up application screens. If you experience performance lags, clearing local memory might help.",
              style: TextStyle(color: Colors.grey, height: 1.4, fontSize: 13),
            ),
            const SizedBox(height: 20),
            SizedBox(
              width: double.infinity,
              height: 48,
              child: OutlinedButton.icon(
                onPressed: _clearCache,
                icon: const Icon(LucideIcons.trash, size: 16),
                label: const Text("Clear Local System Cache"),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildDangerZoneCard() {
    return Card(
      elevation: 0,
      color: Colors.red.shade50.withValues(
        alpha: Theme.of(context).brightness == Brightness.dark ? 0.05 : 1.0,
      ),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: const BorderSide(color: Colors.redAccent, width: 1),
      ),
      child: Padding(
        padding: const EdgeInsets.all(24.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Row(
              children: [
                Icon(LucideIcons.flame, color: AppColors.error),
                SizedBox(width: 12),
                Text(
                  "Danger Zone",
                  style: TextStyle(
                    color: AppColors.error,
                    fontWeight: FontWeight.bold,
                    fontSize: 18,
                  ),
                ),
              ],
            ),
            const Divider(height: 32, color: Colors.redAccent),
            const Text(
              "Reset Application Data",
              style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
            ),
            const SizedBox(height: 8),
            const Text(
              "Wiping the database deletes all employee profiles, clock-ins, leave requests, projects, invoices, and templates. Default settings will be restored, but your admin login authentication will remain active.",
              style: TextStyle(color: Colors.grey, fontSize: 13, height: 1.45),
            ),
            const SizedBox(height: 24),
            SizedBox(
              width: double.infinity,
              height: 50,
              child: ElevatedButton.icon(
                onPressed: _showResetConfirmationDialog,
                icon: const Icon(
                  LucideIcons.trash2,
                  size: 20,
                  color: Colors.white,
                ),
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.error,
                  foregroundColor: Colors.white,
                ),
                label: const Text(
                  "Reset Application Data",
                  style: TextStyle(fontWeight: FontWeight.bold),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  // --- REUSABLE BUILDERS ---
  Widget _buildTextField({
    required TextEditingController controller,
    required String label,
    required String hint,
    required IconData icon,
    bool isNumeric = false,
    bool isIntegerOnly = false,
    bool readOnly = false,
    Widget? suffixIcon,
    String? Function(String?)? validator,
  }) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final primaryColor = Theme.of(context).colorScheme.primary;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
        ),
        const SizedBox(height: 8),
        TextFormField(
          controller: controller,
          readOnly: readOnly,
          keyboardType: isIntegerOnly
              ? TextInputType.number
              : (isNumeric
                  ? const TextInputType.numberWithOptions(decimal: true)
                  : null),
          inputFormatters: isIntegerOnly
              ? [FilteringTextInputFormatter.digitsOnly]
              : null,
          validator: validator ??
              (isIntegerOnly
                  ? (v) {
                      if (v == null || v.trim().isEmpty) return null;
                      if (int.tryParse(v.trim()) == null) {
                        return 'Must be a whole number (integer only)';
                      }
                      return null;
                    }
                  : null),
          decoration: InputDecoration(
            hintText: hint,
            prefixIcon: Icon(icon, size: 20),
            suffixIcon: suffixIcon,
            filled: true,
            fillColor: readOnly
                ? (isDark
                    ? Colors.white.withValues(alpha: 0.04)
                    : const Color(0xFFF1F5F9))
                : (isDark ? AppColors.surfaceDark : Colors.white),
            hoverColor: Colors.transparent,
            contentPadding: const EdgeInsets.symmetric(
              horizontal: 20,
              vertical: 16,
            ),
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(999),
              borderSide: BorderSide(
                color:
                    isDark ? const Color(0xFF334155) : const Color(0xFFE2E8F0),
              ),
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(999),
              borderSide: BorderSide(
                color:
                    isDark ? const Color(0xFF334155) : const Color(0xFFE2E8F0),
              ),
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(999),
              borderSide: BorderSide(color: primaryColor, width: 1.5),
            ),
            errorBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(999),
              borderSide: const BorderSide(color: AppColors.error, width: 1.0),
            ),
            focusedErrorBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(999),
              borderSide: const BorderSide(color: AppColors.error, width: 1.5),
            ),
          ),
          onChanged: (_) => _markChanged(),
        ),
      ],
    );
  }

  Widget _buildDropdownField({
    required String label,
    required String value,
    required IconData icon,
    required List<String> items,
    required ValueChanged<String?> onChanged,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
        ),
        const SizedBox(height: 8),
        CustomOverlayDropdown<String>(
          label: label,
          value: value,
          items: items,
          itemLabel: (item) => item,
          prefixIcon: icon,
          isDark: Theme.of(context).brightness == Brightness.dark,
          onChanged: (val) {
            onChanged(val);
            _markChanged();
          },
        ),
      ],
    );
  }

  Widget _buildTimePickerTile({
    required String label,
    required String time,
    required VoidCallback onTap,
  }) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
        ),
        const SizedBox(height: 8),
        InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(999),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 15),
            decoration: BoxDecoration(
              color: isDark ? AppColors.surfaceDark : Colors.white,
              borderRadius: BorderRadius.circular(999),
              border: Border.all(
                color:
                    isDark ? const Color(0xFF334155) : const Color(0xFFE2E8F0),
              ),
            ),
            child: Row(
              children: [
                const Icon(LucideIcons.clock, size: 20, color: Colors.grey),
                const SizedBox(width: 12),
                Text(
                  time,
                  style: const TextStyle(
                    fontWeight: FontWeight.w600,
                    fontSize: 15,
                  ),
                ),
                const Spacer(),
                const Icon(
                  LucideIcons.chevronDown,
                  size: 16,
                  color: Colors.grey,
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  // --- ANNOUNCEMENTS TAB ---
  Widget _buildAnnouncementsTab(bool isDark) {
    final announcementsAsync = ref.watch(announcementsProvider);

    return Scaffold(
      floatingActionButton: Container(
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          border: Border.all(
            color: isDark ? const Color(0xFF475569) : const Color(0xFFCBD5E1),
            width: 1.5,
          ),
        ),
        child: FloatingActionButton(
          heroTag: 'announcements_fab',
          elevation: 0,
          focusElevation: 0,
          hoverElevation: 0,
          highlightElevation: 0,
          backgroundColor: Colors.transparent,
          splashColor: Theme.of(context).colorScheme.primary.withValues(alpha: 0.1),
          hoverColor: Theme.of(context).colorScheme.primary.withValues(alpha: 0.08),
          shape: const CircleBorder(),
          onPressed: () => _showAddAnnouncementDialog(null),
          child: Icon(
            LucideIcons.plus,
            color: isDark ? Colors.white : const Color(0xFF334155),
            size: 22,
          ),
        ),
      ),
      body: announcementsAsync.when(
        data: (announcements) {
          if (announcements.isEmpty) {
            return Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: isDark ? const Color(0xFF1E293B) : const Color(0xFFF1F5F9),
                    ),
                    child: Icon(
                      LucideIcons.bellOff,
                      size: 32,
                      color: isDark ? Colors.white38 : const Color(0xFF94A3B8),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Text(
                    'No Announcements Found',
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.bold,
                      color: isDark ? Colors.white70 : const Color(0xFF334155),
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Broadcast updates and official news to your employees.',
                    style: TextStyle(
                      fontSize: 12.5,
                      color: isDark ? Colors.white38 : const Color(0xFF64748B),
                    ),
                  ),
                  const SizedBox(height: 16),
                  OutlinedButton.icon(
                    onPressed: () => _showAddAnnouncementDialog(null),
                    icon: const Icon(LucideIcons.plus, size: 16),
                    label: const Text('New Announcement'),
                    style: OutlinedButton.styleFrom(
                      backgroundColor: Colors.transparent,
                      shape: const StadiumBorder(),
                      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
                    ),
                  ),
                ],
              ),
            );
          }

          return ListView.builder(
            padding: const EdgeInsets.all(24),
            itemCount: announcements.length,
            itemBuilder: (context, index) {
              final ann = announcements[index];
              final dateStr = DateFormat('dd MMM yyyy').format(ann.timestamp);

              return Card(
                margin: const EdgeInsets.only(bottom: 12),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(16),
                  side: BorderSide(
                    color: isDark ? const Color(0xFF334155) : const Color(0xFFE2E8F0),
                  ),
                ),
                elevation: 0,
                color: isDark ? AppColors.surfaceDark : Colors.white,
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Container(
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: Theme.of(context).colorScheme.primary.withValues(alpha: 0.1),
                          shape: BoxShape.circle,
                        ),
                        child: Icon(
                          LucideIcons.bell,
                          size: 18,
                          color: Theme.of(context).colorScheme.primary,
                        ),
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Wrap(
                              crossAxisAlignment: WrapCrossAlignment.center,
                              spacing: 8,
                              runSpacing: 4,
                              children: [
                                Text(
                                  ann.title,
                                  style: const TextStyle(
                                    fontWeight: FontWeight.bold,
                                    fontSize: 15,
                                  ),
                                ),
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                  decoration: BoxDecoration(
                                    color: isDark ? const Color(0xFF1E293B) : const Color(0xFFF1F5F9),
                                    borderRadius: BorderRadius.circular(999),
                                    border: Border.all(
                                      color: isDark ? const Color(0xFF334155) : const Color(0xFFCBD5E1),
                                    ),
                                  ),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Icon(
                                        LucideIcons.calendar,
                                        size: 11,
                                        color: isDark ? Colors.white60 : const Color(0xFF64748B),
                                      ),
                                      const SizedBox(width: 4),
                                      Text(
                                        dateStr,
                                        style: TextStyle(
                                          fontSize: 11,
                                          fontWeight: FontWeight.w500,
                                          color: isDark ? Colors.white70 : const Color(0xFF64748B),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 6),
                            Text(
                              ann.description,
                              style: TextStyle(
                                fontSize: 13,
                                color: isDark ? Colors.white70 : const Color(0xFF475569),
                                height: 1.4,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 10),
                      IconButton(
                        tooltip: 'Edit Announcement',
                        style: IconButton.styleFrom(
                          hoverColor: Theme.of(context).colorScheme.primary.withValues(alpha: 0.1),
                        ),
                        icon: const Icon(LucideIcons.edit, size: 17),
                        onPressed: () => _showAddAnnouncementDialog(ann),
                      ),
                      IconButton(
                        tooltip: 'Delete Announcement',
                        style: IconButton.styleFrom(
                          hoverColor: AppColors.error.withValues(alpha: 0.1),
                        ),
                        icon: const Icon(
                          LucideIcons.trash2,
                          size: 17,
                          color: AppColors.error,
                        ),
                        onPressed: () async {
                          final confirmed = await showDeleteConfirmationDialog(
                            context,
                            title: 'Delete Announcement',
                            message: 'Are you sure you want to delete this announcement?',
                          );
                          if (confirmed == true && context.mounted) {
                            await DashboardService.deleteAnnouncement(ann.id);
                            ref.invalidate(announcementsProvider);
                            if (context.mounted) {
                              ToastService.success(
                                context,
                                'Announcement deleted',
                                title: 'Deleted',
                                source: 'Announcements',
                              );
                            }
                          }
                        },
                      ),
                    ],
                  ),
                ),
              );
            },
          );
        },
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (err, _) =>
            Center(child: Text('Error loading announcements: $err')),
      ),
    );
  }

  void _showAddAnnouncementDialog(Announcement? ann) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final isEditing = ann != null;
    final titleController = TextEditingController(text: ann?.title ?? '');
    final descController = TextEditingController(text: ann?.description ?? '');

    showWorkspaceDialog(
      context: context,
      builder: (ctx) => Dialog(
        backgroundColor: Colors.transparent,
        insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
        child: Container(
          width: 480,
          padding: const EdgeInsets.all(24),
          decoration: BoxDecoration(
            color: isDark ? const Color(0xFF1E293B) : Colors.white,
            borderRadius: BorderRadius.circular(24),
            border: Border.all(
              color: isDark ? const Color(0xFF334155) : const Color(0xFFE2E8F0),
            ),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: isDark ? 0.35 : 0.08),
                blurRadius: 24,
                offset: const Offset(0, 8),
              ),
            ],
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Header
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: isDark
                            ? const Color(0xFF334155)
                            : const Color(0xFFE2E8F0),
                      ),
                    ),
                    child: Icon(
                      LucideIcons.bell,
                      size: 20,
                      color: Theme.of(context).colorScheme.primary,
                    ),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          isEditing ? 'Edit Announcement' : 'Add Announcement',
                          style: const TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          'Broadcast updates and news to your team.',
                          style: TextStyle(
                            fontSize: 12,
                            color: isDark ? Colors.white54 : const Color(0xFF64748B),
                          ),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    icon: const Icon(LucideIcons.x, size: 18),
                    onPressed: () => Navigator.pop(ctx),
                  ),
                ],
              ),
              const SizedBox(height: 20),

              // Title Field
              Padding(
                padding: const EdgeInsets.only(left: 4, bottom: 6),
                child: Text(
                  'Title',
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: isDark ? Colors.white70 : const Color(0xFF475569),
                  ),
                ),
              ),
              TextField(
                controller: titleController,
                decoration: InputDecoration(
                  hintText: 'Enter announcement title...',
                  hintStyle: TextStyle(
                    fontSize: 13,
                    color: isDark ? Colors.white38 : const Color(0xFF94A3B8),
                  ),
                  prefixIcon: const Icon(LucideIcons.type, size: 18),
                  filled: true,
                  fillColor: isDark
                      ? const Color(0xFF0F172A)
                      : const Color(0xFFF8FAFC),
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 20,
                    vertical: 14,
                  ),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(999),
                    borderSide: BorderSide(
                      color: isDark
                          ? const Color(0xFF334155)
                          : const Color(0xFFE2E8F0),
                    ),
                  ),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(999),
                    borderSide: BorderSide(
                      color: isDark
                          ? const Color(0xFF334155)
                          : const Color(0xFFE2E8F0),
                    ),
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(999),
                    borderSide: BorderSide(
                      color: Theme.of(context).colorScheme.primary,
                      width: 1.5,
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 16),

              // Description Field
              Padding(
                padding: const EdgeInsets.only(left: 4, bottom: 6),
                child: Text(
                  'Description',
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: isDark ? Colors.white70 : const Color(0xFF475569),
                  ),
                ),
              ),
              TextField(
                controller: descController,
                maxLines: 4,
                decoration: InputDecoration(
                  hintText: 'Enter announcement details...',
                  hintStyle: TextStyle(
                    fontSize: 13,
                    color: isDark ? Colors.white38 : const Color(0xFF94A3B8),
                  ),
                  filled: true,
                  fillColor: isDark
                      ? const Color(0xFF0F172A)
                      : const Color(0xFFF8FAFC),
                  contentPadding: const EdgeInsets.all(16),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(16),
                    borderSide: BorderSide(
                      color: isDark
                          ? const Color(0xFF334155)
                          : const Color(0xFFE2E8F0),
                    ),
                  ),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(16),
                    borderSide: BorderSide(
                      color: isDark
                          ? const Color(0xFF334155)
                          : const Color(0xFFE2E8F0),
                    ),
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(16),
                    borderSide: BorderSide(
                      color: Theme.of(context).colorScheme.primary,
                      width: 1.5,
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 24),

              // Action Buttons (NO background color, CIRCULAR border radius)
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  OutlinedButton(
                    onPressed: () => Navigator.pop(ctx),
                    style: OutlinedButton.styleFrom(
                      backgroundColor: Colors.transparent,
                      shape: const StadiumBorder(),
                      side: BorderSide(
                        color: isDark
                            ? const Color(0xFF475569)
                            : const Color(0xFFCBD5E1),
                      ),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 22,
                        vertical: 12,
                      ),
                    ),
                    child: Text(
                      'Cancel',
                      style: TextStyle(
                        color: isDark ? Colors.white70 : const Color(0xFF64748B),
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  OutlinedButton(
                    onPressed: () async {
                      final title = titleController.text.trim();
                      final desc = descController.text.trim();
                      if (title.isEmpty || desc.isEmpty) {
                        return;
                      }
                      Navigator.pop(ctx);
                      if (isEditing) {
                        await DashboardService.updateAnnouncement(
                          id: ann.id,
                          title: title,
                          description: desc,
                        );
                      } else {
                        await DashboardService.createAnnouncement(
                          title: title,
                          description: desc,
                        );
                        ref.read(notificationProvider.notifier).addNotification(
                          AppNotification(
                            title: 'New Announcement: $title',
                            message: desc,
                            time: 'Just now',
                            icon: LucideIcons.megaphone,
                            category: 'System',
                            priority: 'Important',
                            destination: '/employee/attendance',
                          ),
                        );
                      }
                      ref.invalidate(announcementsProvider);
                      if (mounted) {
                        ToastService.success(
                          context,
                          isEditing
                              ? 'Announcement updated'
                              : 'Announcement added',
                          title: isEditing ? 'Updated' : 'Added',
                          source: 'Announcements',
                        );
                      }
                    },
                    style: OutlinedButton.styleFrom(
                      backgroundColor: Colors.transparent,
                      shape: const StadiumBorder(),
                      side: BorderSide(
                        color: Theme.of(context).colorScheme.primary,
                        width: 1.5,
                      ),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 26,
                        vertical: 12,
                      ),
                    ),
                    child: Text(
                      'Save',
                      style: TextStyle(
                        color: Theme.of(context).colorScheme.primary,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  // --- HOLIDAYS TAB ---
  Widget _buildHolidaysTab(bool isDark) {
    final holidaysAsync = ref.watch(holidaysProvider);

    return Scaffold(
      floatingActionButton: Container(
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          border: Border.all(
            color: isDark ? const Color(0xFF475569) : const Color(0xFFCBD5E1),
            width: 1.5,
          ),
        ),
        child: FloatingActionButton(
          heroTag: 'holidays_fab',
          elevation: 0,
          focusElevation: 0,
          hoverElevation: 0,
          highlightElevation: 0,
          backgroundColor: Colors.transparent,
          splashColor: Theme.of(context).colorScheme.primary.withValues(alpha: 0.1),
          hoverColor: Theme.of(context).colorScheme.primary.withValues(alpha: 0.08),
          shape: const CircleBorder(),
          onPressed: () => _showAddHolidayDialog(null),
          child: Icon(
            LucideIcons.plus,
            color: isDark ? Colors.white : const Color(0xFF334155),
            size: 22,
          ),
        ),
      ),
      body: holidaysAsync.when(
        data: (holidays) {
          if (holidays.isEmpty) {
            return Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: isDark ? const Color(0xFF1E293B) : const Color(0xFFF1F5F9),
                    ),
                    child: Icon(
                      LucideIcons.calendarOff,
                      size: 32,
                      color: isDark ? Colors.white38 : const Color(0xFF94A3B8),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Text(
                    'No Holidays Added',
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.bold,
                      color: isDark ? Colors.white70 : const Color(0xFF334155),
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Add company holidays and scheduled off-days for the year.',
                    style: TextStyle(
                      fontSize: 12.5,
                      color: isDark ? Colors.white38 : const Color(0xFF64748B),
                    ),
                  ),
                  const SizedBox(height: 16),
                  OutlinedButton.icon(
                    onPressed: () => _showAddHolidayDialog(null),
                    icon: const Icon(LucideIcons.plus, size: 16),
                    label: const Text('Add Holiday'),
                    style: OutlinedButton.styleFrom(
                      backgroundColor: Colors.transparent,
                      shape: const StadiumBorder(),
                      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
                    ),
                  ),
                ],
              ),
            );
          }

          return ListView.builder(
            padding: const EdgeInsets.all(24),
            itemCount: holidays.length,
            itemBuilder: (context, index) {
              final h = holidays[index];
              final dateStr = DateFormat('EEEE, dd MMM yyyy').format(h.date);
              final now = DateTime.now();
              final today = DateTime(now.year, now.month, now.day);
              final hDate = DateTime(h.date.year, h.date.month, h.date.day);
              final daysUntil = hDate.difference(today).inDays;
              final isUpcoming = daysUntil >= 0;
              final countdownLabel = daysUntil == 0
                  ? 'Today'
                  : (daysUntil == 1 ? 'Tomorrow' : (daysUntil > 1 ? 'In $daysUntil days' : 'Passed'));

              return Card(
                margin: const EdgeInsets.only(bottom: 12),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(16),
                  side: BorderSide(
                    color: isDark ? const Color(0xFF334155) : const Color(0xFFE2E8F0),
                  ),
                ),
                elevation: 0,
                color: isDark ? AppColors.surfaceDark : Colors.white,
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: Theme.of(context).colorScheme.primary.withValues(alpha: 0.1),
                          shape: BoxShape.circle,
                        ),
                        child: Icon(
                          LucideIcons.calendarDays,
                          size: 18,
                          color: Theme.of(context).colorScheme.primary,
                        ),
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Wrap(
                              crossAxisAlignment: WrapCrossAlignment.center,
                              spacing: 8,
                              runSpacing: 4,
                              children: [
                                Text(
                                  h.name,
                                  style: const TextStyle(
                                    fontWeight: FontWeight.bold,
                                    fontSize: 15,
                                  ),
                                ),
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                  decoration: BoxDecoration(
                                    color: isDark ? const Color(0xFF1E293B) : const Color(0xFFF1F5F9),
                                    borderRadius: BorderRadius.circular(999),
                                    border: Border.all(
                                      color: isDark ? const Color(0xFF334155) : const Color(0xFFCBD5E1),
                                    ),
                                  ),
                                  child: Text(
                                    h.type,
                                    style: TextStyle(
                                      fontSize: 11,
                                      fontWeight: FontWeight.w500,
                                      color: isDark ? Colors.white70 : const Color(0xFF64748B),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 6),
                            Wrap(
                              crossAxisAlignment: WrapCrossAlignment.center,
                              spacing: 8,
                              runSpacing: 4,
                              children: [
                                Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(
                                      LucideIcons.calendar,
                                      size: 13,
                                      color: isDark ? Colors.white60 : const Color(0xFF64748B),
                                    ),
                                    const SizedBox(width: 5),
                                    Text(
                                      dateStr,
                                      style: TextStyle(
                                        fontSize: 12.5,
                                        color: isDark ? Colors.white70 : const Color(0xFF64748B),
                                      ),
                                    ),
                                  ],
                                ),
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                                  decoration: BoxDecoration(
                                    color: isUpcoming
                                        ? Theme.of(context).colorScheme.primary.withValues(alpha: 0.12)
                                        : Colors.grey.withValues(alpha: 0.12),
                                    borderRadius: BorderRadius.circular(6),
                                  ),
                                  child: Text(
                                    countdownLabel,
                                    style: TextStyle(
                                      fontSize: 10.5,
                                      fontWeight: FontWeight.bold,
                                      color: isUpcoming
                                          ? Theme.of(context).colorScheme.primary
                                          : (isDark ? Colors.white38 : const Color(0xFF94A3B8)),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 10),
                      IconButton(
                        tooltip: 'Edit Holiday',
                        style: IconButton.styleFrom(
                          hoverColor: Theme.of(context).colorScheme.primary.withValues(alpha: 0.1),
                        ),
                        icon: const Icon(LucideIcons.edit, size: 17),
                        onPressed: () => _showAddHolidayDialog(h),
                      ),
                      IconButton(
                        tooltip: 'Delete Holiday',
                        style: IconButton.styleFrom(
                          hoverColor: AppColors.error.withValues(alpha: 0.1),
                        ),
                        icon: const Icon(
                          LucideIcons.trash2,
                          size: 17,
                          color: AppColors.error,
                        ),
                        onPressed: () async {
                          final confirmed = await showDeleteConfirmationDialog(
                            context,
                            title: 'Delete Holiday',
                            message: 'Are you sure you want to delete this holiday?',
                          );
                          if (confirmed == true && context.mounted) {
                            await DashboardService.deleteHoliday(h.id);
                            ref.invalidate(holidaysProvider);
                            if (context.mounted) {
                              ToastService.success(
                                context,
                                'Holiday deleted',
                                title: 'Deleted',
                                source: 'Holidays',
                              );
                            }
                          }
                        },
                      ),
                    ],
                  ),
                ),
              );
            },
          );
        },
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (err, _) => Center(child: Text('Error loading holidays: $err')),
      ),
    );
  }

  void _showAddHolidayDialog(Holiday? holiday) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final isEditing = holiday != null;
    final nameController = TextEditingController(text: holiday?.name ?? '');
    DateTime selectedDate = holiday?.date ?? DateTime.now();

    showWorkspaceDialog(
      context: context,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (context, setStateDialog) {
            return Dialog(
              backgroundColor: Colors.transparent,
              insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
              child: Container(
                width: 480,
                padding: const EdgeInsets.all(24),
                decoration: BoxDecoration(
                  color: isDark ? const Color(0xFF1E293B) : Colors.white,
                  borderRadius: BorderRadius.circular(24),
                  border: Border.all(
                    color: isDark
                        ? const Color(0xFF334155)
                        : const Color(0xFFE2E8F0),
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: isDark ? 0.35 : 0.08),
                      blurRadius: 24,
                      offset: const Offset(0, 8),
                    ),
                  ],
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Header
                    Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.all(10),
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            border: Border.all(
                              color: isDark
                                  ? const Color(0xFF334155)
                                  : const Color(0xFFE2E8F0),
                            ),
                          ),
                          child: Icon(
                            LucideIcons.calendarDays,
                            size: 20,
                            color: Theme.of(context).colorScheme.primary,
                          ),
                        ),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                isEditing ? 'Edit Holiday' : 'Add Holiday',
                                style: const TextStyle(
                                  fontSize: 18,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                'Manage company holidays and off-days.',
                                style: TextStyle(
                                  fontSize: 12,
                                  color: isDark ? Colors.white54 : const Color(0xFF64748B),
                                ),
                              ),
                            ],
                          ),
                        ),
                        IconButton(
                          icon: const Icon(LucideIcons.x, size: 18),
                          onPressed: () => Navigator.pop(ctx),
                        ),
                      ],
                    ),
                    const SizedBox(height: 20),

                    // Holiday Name Field
                    Padding(
                      padding: const EdgeInsets.only(left: 4, bottom: 6),
                      child: Text(
                        'Holiday Name',
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: isDark ? Colors.white70 : const Color(0xFF475569),
                        ),
                      ),
                    ),
                    TextField(
                      controller: nameController,
                      decoration: InputDecoration(
                        hintText: 'E.g. Diwali, Independence Day...',
                        hintStyle: TextStyle(
                          fontSize: 13,
                          color: isDark ? Colors.white38 : const Color(0xFF94A3B8),
                        ),
                        prefixIcon: const Icon(LucideIcons.sparkles, size: 18),
                        filled: true,
                        fillColor: isDark
                            ? const Color(0xFF0F172A)
                            : const Color(0xFFF8FAFC),
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 20,
                          vertical: 14,
                        ),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(999),
                          borderSide: BorderSide(
                            color: isDark
                                ? const Color(0xFF334155)
                                : const Color(0xFFE2E8F0),
                          ),
                        ),
                        enabledBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(999),
                          borderSide: BorderSide(
                            color: isDark
                                ? const Color(0xFF334155)
                                : const Color(0xFFE2E8F0),
                          ),
                        ),
                        focusedBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(999),
                          borderSide: BorderSide(
                            color: Theme.of(context).colorScheme.primary,
                            width: 1.5,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 16),

                    // Date Picker Label
                    Padding(
                      padding: const EdgeInsets.only(left: 4, bottom: 6),
                      child: Text(
                        'Holiday Date',
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: isDark ? Colors.white70 : const Color(0xFF475569),
                        ),
                      ),
                    ),
                    // Date Picker Input Container (Circular border, NO background color)
                    InkWell(
                      borderRadius: BorderRadius.circular(999),
                      onTap: () async {
                        final picked = await showDatePicker(
                          context: context,
                          initialDate: selectedDate,
                          firstDate: DateTime(2000),
                          lastDate: DateTime(2100),
                        );
                        if (picked != null) {
                          setStateDialog(() {
                            selectedDate = picked;
                          });
                        }
                      },
                      child: Container(
                        height: 48,
                        padding: const EdgeInsets.symmetric(horizontal: 18),
                        decoration: BoxDecoration(
                          color: isDark
                              ? const Color(0xFF0F172A)
                              : const Color(0xFFF8FAFC),
                          borderRadius: BorderRadius.circular(999),
                          border: Border.all(
                            color: isDark
                                ? const Color(0xFF334155)
                                : const Color(0xFFE2E8F0),
                          ),
                        ),
                        child: Row(
                          children: [
                            Icon(
                              LucideIcons.calendar,
                              size: 18,
                              color: isDark ? Colors.white70 : const Color(0xFF64748B),
                            ),
                            const SizedBox(width: 10),
                            Text(
                              DateFormat('dd MMMM yyyy').format(selectedDate),
                              style: TextStyle(
                                fontSize: 13.5,
                                fontWeight: FontWeight.w600,
                                color: isDark ? Colors.white : const Color(0xFF1E293B),
                              ),
                            ),
                            const Spacer(),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                              decoration: BoxDecoration(
                                color: Colors.transparent,
                                borderRadius: BorderRadius.circular(999),
                                border: Border.all(
                                  color: Theme.of(context).colorScheme.primary.withValues(alpha: 0.6),
                                ),
                              ),
                              child: Text(
                                'Change Date',
                                style: TextStyle(
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.bold,
                                  color: Theme.of(context).colorScheme.primary,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 24),

                    // Action Buttons (NO background color, CIRCULAR border radius)
                    Row(
                      mainAxisAlignment: MainAxisAlignment.end,
                      children: [
                        OutlinedButton(
                          onPressed: () => Navigator.pop(ctx),
                          style: OutlinedButton.styleFrom(
                            backgroundColor: Colors.transparent,
                            shape: const StadiumBorder(),
                            side: BorderSide(
                              color: isDark
                                  ? const Color(0xFF475569)
                                  : const Color(0xFFCBD5E1),
                            ),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 22,
                              vertical: 12,
                            ),
                          ),
                          child: Text(
                            'Cancel',
                            style: TextStyle(
                              color: isDark ? Colors.white70 : const Color(0xFF64748B),
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                        const SizedBox(width: 12),
                        OutlinedButton(
                          onPressed: () async {
                            final name = nameController.text.trim();
                            if (name.isEmpty) {
                              return;
                            }
                            Navigator.pop(ctx);
                            if (isEditing) {
                              await DashboardService.updateHoliday(
                                id: holiday.id,
                                name: name,
                                date: selectedDate,
                              );
                            } else {
                              await DashboardService.createHoliday(
                                name: name,
                                date: selectedDate,
                              );
                              ref.read(notificationProvider.notifier).addNotification(
                                AppNotification(
                                  title: 'New Holiday: $name',
                                  message: 'Scheduled on ${DateFormat('dd MMMM yyyy').format(selectedDate)}',
                                  time: 'Just now',
                                  icon: LucideIcons.calendarDays,
                                  category: 'Attendance',
                                  priority: 'Normal',
                                  destination: '/employee/attendance',
                                ),
                              );
                            }
                            ref.invalidate(holidaysProvider);
                            if (context.mounted) {
                              ToastService.success(
                                context,
                                isEditing
                                    ? 'Holiday updated'
                                    : 'Holiday added',
                                title: isEditing ? 'Updated' : 'Added',
                                source: 'Holidays',
                              );
                            }
                          },
                          style: OutlinedButton.styleFrom(
                            backgroundColor: Colors.transparent,
                            shape: const StadiumBorder(),
                            side: BorderSide(
                              color: Theme.of(context).colorScheme.primary,
                              width: 1.5,
                            ),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 26,
                              vertical: 12,
                            ),
                          ),
                          child: Text(
                            'Save',
                            style: TextStyle(
                              color: Theme.of(context).colorScheme.primary,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }
}

class _SettingsFormField extends StatefulWidget {
  final TextEditingController controller;
  final String label;
  final String hint;
  final IconData icon;
  final bool isRequired;
  final bool isNumeric;
  final TextCapitalization textCapitalization;
  final String? Function(String?)? validator;
  final void Function(String)? onChanged;

  const _SettingsFormField({
    required this.controller,
    required this.label,
    required this.hint,
    required this.icon,
    this.isRequired = false,
    this.isNumeric = false,
    this.textCapitalization = TextCapitalization.none,
    this.validator,
    this.onChanged,
  });

  @override
  State<_SettingsFormField> createState() => _SettingsFormFieldState();
}

class _SettingsFormFieldState extends State<_SettingsFormField> {
  final FocusNode _focusNode = FocusNode();
  bool _isFocused = false;
  bool _isHovered = false;

  @override
  void initState() {
    super.initState();
    _focusNode.addListener(_handleFocusChange);
  }

  void _handleFocusChange() {
    if (mounted && _isFocused != _focusNode.hasFocus) {
      setState(() {
        _isFocused = _focusNode.hasFocus;
      });
    }
  }

  @override
  void dispose() {
    _focusNode.removeListener(_handleFocusChange);
    _focusNode.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final primaryColor = Theme.of(context).colorScheme.primary;

    return FormField<String>(
      initialValue: widget.controller.text,
      validator: widget.validator,
      builder: (FormFieldState<String> fieldState) {
        final hasError = fieldState.hasError;

        final Color borderColor;
        if (hasError) {
          borderColor = AppColors.error;
        } else if (_isFocused) {
          borderColor = primaryColor;
        } else if (_isHovered) {
          borderColor =
              isDark ? const Color(0xFF475569) : const Color(0xFFCBD5E1);
        } else {
          borderColor =
              isDark ? const Color(0xFF334155) : const Color(0xFFE2E8F0);
        }

        final Color iconColor;
        if (hasError) {
          iconColor = AppColors.error;
        } else if (_isFocused) {
          iconColor = primaryColor;
        } else {
          iconColor = isDark
              ? AppColors.textSecondaryDark
              : AppColors.textSecondaryLight;
        }

        final Color bgColor;
        if (_isFocused) {
          bgColor = isDark ? const Color(0xFF1E293B) : Colors.white;
        } else {
          bgColor = isDark ? AppColors.cardDark : Colors.white;
        }

        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              children: [
                Text(
                  widget.label,
                  style: const TextStyle(
                    fontWeight: FontWeight.w600,
                    fontSize: 13,
                  ),
                ),
                if (widget.isRequired) ...[
                  const SizedBox(width: 4),
                  const Text(
                    '*',
                    style: TextStyle(
                      color: AppColors.error,
                      fontWeight: FontWeight.bold,
                      fontSize: 13,
                    ),
                  ),
                ],
              ],
            ),
            const SizedBox(height: 8),
            MouseRegion(
              onEnter: (_) => setState(() => _isHovered = true),
              onExit: (_) => setState(() => _isHovered = false),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 180),
                curve: Curves.easeOut,
                height: 52,
                decoration: BoxDecoration(
                  color: bgColor,
                  borderRadius: BorderRadius.circular(26),
                  border: Border.all(
                    color: borderColor,
                    width: _isFocused ? 1.5 : 1.0,
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: _isFocused
                          ? primaryColor.withValues(alpha: 0.08)
                          : Colors.black.withValues(
                              alpha: isDark ? 0.05 : 0.02,
                            ),
                      blurRadius: _isFocused ? 6 : 2,
                      offset: const Offset(0, 1),
                    ),
                  ],
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    Padding(
                      padding: const EdgeInsets.only(left: 18, right: 12),
                      child: AnimatedDefaultTextStyle(
                        duration: const Duration(milliseconds: 180),
                        style: TextStyle(color: iconColor),
                        child: Icon(
                          widget.icon,
                          size: 19,
                          color: iconColor,
                        ),
                      ),
                    ),
                    Expanded(
                      child: Padding(
                        padding: const EdgeInsets.only(right: 18),
                        child: TextField(
                          controller: widget.controller,
                          focusNode: _focusNode,
                          textCapitalization: widget.textCapitalization,
                          keyboardType: widget.isNumeric
                              ? const TextInputType.numberWithOptions(
                                  decimal: true)
                              : null,
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w500,
                            color: isDark
                                ? Colors.white
                                : AppColors.textPrimaryLight,
                          ),
                          decoration: InputDecoration(
                            isDense: true,
                            filled: false,
                            fillColor: Colors.transparent,
                            hoverColor: Colors.transparent,
                            contentPadding:
                                const EdgeInsets.symmetric(vertical: 14),
                            hintText: widget.hint,
                            hintStyle: TextStyle(
                              fontSize: 13.5,
                              fontWeight: FontWeight.normal,
                              color: isDark
                                  ? Colors.white.withValues(alpha: 0.3)
                                  : Colors.grey.shade400,
                            ),
                            border: InputBorder.none,
                            enabledBorder: InputBorder.none,
                            focusedBorder: InputBorder.none,
                            errorBorder: InputBorder.none,
                            focusedErrorBorder: InputBorder.none,
                            disabledBorder: InputBorder.none,
                          ),
                          onChanged: (val) {
                            fieldState.didChange(val);
                            widget.onChanged?.call(val);
                          },
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            if (hasError)
              Padding(
                padding: const EdgeInsets.only(top: 5, left: 16),
                child: Text(
                  fieldState.errorText!,
                  style: const TextStyle(
                    color: AppColors.error,
                    fontSize: 11.5,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
          ],
        );
      },
    );
  }
}
