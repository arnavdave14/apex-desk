import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:file_picker/file_picker.dart';
import '../../utils/firebase_stub.dart';
import '../../providers/settings_provider.dart';
import '../../theme/app_colors.dart';
import '../../widgets/common/custom_overlay_dropdown.dart';
import '../../widgets/dialogs/delete_confirmation_dialog.dart';
import '../../widgets/universal_image.dart';
import 'package:go_router/go_router.dart';
import '../../widgets/settings/application_information_settings_tab.dart';
import '../../providers/app_information_provider.dart';
import 'package:project_office/utils/workspace_utils.dart';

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
  bool _isSecurityUnlocked = false;
  static const _secretKey = 'oms2026';

  // General tab controllers
  final _companyNameController = TextEditingController();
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

  // Timings tab state & controllers
  String _workingHoursStart = "09:00";
  String _workingHoursEnd = "18:00";
  final _gracePeriodController = TextEditingController();
  final _halfDayThresholdController = TextEditingController();
  List<String> _selectedWeeklyOff = ["Sunday"];
  bool _overtimeEnabled = true;
  bool _weekoffOvertimeEnabled = true;

  // Leaves tab controllers
  final _defaultPaidLeavesController = TextEditingController();
  bool _carryForwardLeaves = false;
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
    _tabController = TabController(length: 9, vsync: this);
    Future.microtask(() {
      final settings = ref.read(companySettingsProvider);
      _populateFields(settings);
    });
  }

  @override
  void dispose() {
    _tabController.dispose();
    _focusNode.dispose();
    _companyNameController.dispose();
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
    super.dispose();
  }

  void _populateFields(CompanySettings settings) {
    _companyNameController.text = settings.companyName;
    _companyShortNameController.text = settings.companyShortName;
    _appShortNameController.text = settings.appShortName;
    _loginTaglineController.text = settings.loginTagline;
    _contactEmailController.text = settings.contactEmail;
    _supportPhoneController.text = settings.supportPhone;
    _officeAddressController.text = settings.officeAddress;
    _gstinTaxIdController.text = settings.gstinTaxId;
    _gracePeriodController.text = settings.gracePeriodMins.toString();
    _halfDayThresholdController.text = settings.halfDayThresholdHours
        .toString();
    _defaultPaidLeavesController.text = settings.defaultPaidLeaves.toString();

    _selectedCurrency = settings.defaultCurrency;
    _logoUrl = settings.companyLogoUrl;
    _workingHoursStart = settings.officeWorkingHoursStart;
    _workingHoursEnd = settings.officeWorkingHoursEnd;
    _selectedWeeklyOff = List<String>.from(settings.weeklyOff);
    _overtimeEnabled = settings.overtimeEnabled;
    _weekoffOvertimeEnabled = settings.weekoffOvertimeEnabled;
    _carryForwardLeaves = settings.carryForwardLeaves;
    _autoApproveLeaves = settings.autoApproveLeaveRequests;
    _dateFormat = settings.dateFormat;
    _primaryAccentColor = settings.primaryAccentColor;
    _themeMode = settings.appThemeMode;
    _enableAnimations = settings.enableAnimations;
    _compactLayout = settings.compactLayout;
    _pickedLogoFile = null;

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
      type: FileType.image,
      withData: true,
    );

    if (result != null && result.files.isNotEmpty) {
      setState(() {
        _pickedLogoFile = result.files.first;
        _hasChanges = true;
      });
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
      if (_selectedWeeklyOff.contains(day)) {
        _selectedWeeklyOff.remove(day);
      } else {
        _selectedWeeklyOff.add(day);
      }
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
        companyShortName: _companyShortNameController.text.trim(),
        appShortName: _appShortNameController.text.trim(),
        loginTagline: _loginTaglineController.text.trim(),
        companyLogoUrl:
            _logoUrl, // Backend will update this if new file is uploaded
        contactEmail: _contactEmailController.text.trim(),
        supportPhone: _supportPhoneController.text.trim(),
        officeAddress: _officeAddressController.text.trim(),
        gstinTaxId: _gstinTaxIdController.text.trim(),
        defaultCurrency: _selectedCurrency,
        officeWorkingHoursStart: _workingHoursStart,
        officeWorkingHoursEnd: _workingHoursEnd,
        gracePeriodMins: int.tryParse(_gracePeriodController.text) ?? 15,
        weeklyOff: _selectedWeeklyOff,
        halfDayThresholdHours:
            double.tryParse(_halfDayThresholdController.text) ?? 4.0,
        defaultPaidLeaves:
            double.tryParse(_defaultPaidLeavesController.text) ?? 1.5,
        carryForwardLeaves: _carryForwardLeaves,
        autoApproveLeaveRequests: _autoApproveLeaves,
        overtimeEnabled: _overtimeEnabled,
        weekoffOvertimeEnabled: _weekoffOvertimeEnabled,
        dateFormat: _dateFormat,
        primaryAccentColor: _primaryAccentColor,
        appThemeMode: _themeMode,
        enableAnimations: _enableAnimations,
        compactLayout: _compactLayout,
      );

      await ref
          .read(companySettingsProvider.notifier)
          .updateSettings(updatedSettings, logoFile: _pickedLogoFile);

      ref.invalidate(companyProfileNotifierProvider);

      setState(() {
        _pickedLogoFile = null;
        // Sync the saved logo URL from provider back to local state
        _logoUrl = ref.read(companySettingsProvider).companyLogoUrl;
        _hasChanges = false;
      });

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text("Settings updated successfully!"),
            backgroundColor: AppColors.success,
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text("Failed to save settings: ${e.toString()}"),
            backgroundColor: AppColors.error,
          ),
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
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text("Application cache cleared successfully!"),
        backgroundColor: AppColors.success,
      ),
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
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Row(
              children: [
                Icon(LucideIcons.shieldCheck, color: Colors.white, size: 18),
                SizedBox(width: 10),
                Text('Security & Danger Zone Unlocked'),
              ],
            ),
            backgroundColor: AppColors.success,
            behavior: SnackBarBehavior.floating,
          ),
        );
      } else {
        setDialogState(() => hasError = true);
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Row(
              children: [
                Icon(LucideIcons.shieldX, color: Colors.white, size: 18),
                SizedBox(width: 10),
                Text('Access Denied: Invalid Authorization Key'),
              ],
            ),
            backgroundColor: AppColors.error,
            behavior: SnackBarBehavior.floating,
          ),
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
                        errorText: hasError
                            ? 'Invalid authorization key'
                            : null,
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

        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text("All application data has been reset successfully!"),
            backgroundColor: AppColors.success,
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        Navigator.of(context).pop(); // Dismiss loading dialog
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text("Reset failed: ${e.toString()}"),
            backgroundColor: AppColors.error,
          ),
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
                          style: Theme.of(context).textTheme.headlineMedium
                              ?.copyWith(fontWeight: FontWeight.bold),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          "Configure branding, working rules, regional properties, and system checks.",
                          style: Theme.of(context).textTheme.bodyLarge
                              ?.copyWith(
                                color: isDark
                                    ? AppColors.textSecondaryDark
                                    : AppColors.textSecondaryLight,
                              ),
                        ),
                      ],
                    ),
                    Row(
                      children: [
                        OutlinedButton.icon(
                          onPressed: () {
                            // Minimal logout action
                            context.go('/login');
                          },
                          icon: const Icon(LucideIcons.logOut, size: 18),
                          label: const Text(
                            "Logout",
                            style: TextStyle(fontWeight: FontWeight.bold),
                          ),
                          style: OutlinedButton.styleFrom(
                            foregroundColor: AppColors.error,
                            side: const BorderSide(color: AppColors.error),
                          ),
                        ),
                        if (_hasChanges) ...[
                          const SizedBox(width: 16),
                          ElevatedButton.icon(
                            onPressed: _isSaving ? null : _saveSettings,
                            icon: _isSaving
                                ? const SizedBox(
                                    width: 16,
                                    height: 16,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                      color: Colors.white,
                                    ),
                                  )
                                : const Icon(LucideIcons.save, size: 18),
                            label: const Text(
                              "Save Changes",
                              style: TextStyle(fontWeight: FontWeight.bold),
                            ),
                            style: ElevatedButton.styleFrom(
                              backgroundColor: Theme.of(
                                context,
                              ).colorScheme.primary,
                              foregroundColor: Colors.white,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ],
                ),
              ),

              // TabBar inside a styled container
              Container(
                margin: const EdgeInsets.symmetric(
                  horizontal: 24.0,
                  vertical: 12.0,
                ),
                decoration: BoxDecoration(
                  color: isDark ? AppColors.surfaceDark : Colors.white,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(
                    color: Colors.grey.withValues(alpha: 0.15),
                  ),
                ),
                child: TabBar(
                  controller: _tabController,
                  isScrollable: true,
                  tabAlignment: TabAlignment.start,
                  indicatorColor: Theme.of(context).colorScheme.primary,
                  indicatorSize: TabBarIndicatorSize.tab,
                  labelColor: Theme.of(context).colorScheme.primary,
                  unselectedLabelColor: isDark
                      ? AppColors.textSecondaryDark
                      : AppColors.textSecondaryLight,
                  dividerColor: Colors.transparent,
                  tabs: [
                    const Tab(
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(LucideIcons.building2, size: 18),
                          SizedBox(width: 8),
                          Text("General & Branding"),
                        ],
                      ),
                    ),
                    const Tab(
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(LucideIcons.clock, size: 18),
                          SizedBox(width: 8),
                          Text("Office Timings"),
                        ],
                      ),
                    ),
                    const Tab(
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(LucideIcons.calendarOff, size: 18),
                          SizedBox(width: 8),
                          Text("Leaves & Policy"),
                        ],
                      ),
                    ),
                    const Tab(
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(LucideIcons.palette, size: 18),
                          SizedBox(width: 8),
                          Text("Appearance"),
                        ],
                      ),
                    ),
                    const Tab(
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(LucideIcons.bell, size: 18),
                          SizedBox(width: 8),
                          Text("Announcements"),
                        ],
                      ),
                    ),
                    const Tab(
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(LucideIcons.calendarDays, size: 18),
                          SizedBox(width: 8),
                          Text("Holidays"),
                        ],
                      ),
                    ),
                    const Tab(
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(LucideIcons.info, size: 18),
                          SizedBox(width: 8),
                          Text("Application Information"),
                        ],
                      ),
                    ),
                    const Tab(
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(LucideIcons.paintbrush, size: 18),
                          SizedBox(width: 8),
                          Text("Company Branding"),
                        ],
                      ),
                    ),
                    const Tab(
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            LucideIcons.shieldCheck,
                            size: 18,
                            color: AppColors.error,
                          ),
                          SizedBox(width: 8),
                          Text(
                            "Security & Danger Zone",
                            style: TextStyle(color: AppColors.error),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),

              // Tab contents
              Expanded(
                child: TabBarView(
                  controller: _tabController,
                  children: [
                    _buildGeneralTab(isDark),
                    _buildTimingsTab(isDark),
                    _buildLeavesTab(isDark),
                    _buildAppearanceTab(isDark),
                    _buildAnnouncementsTab(isDark),
                    _buildHolidaysTab(isDark),
                    ApplicationInformationSettingsTab(isDark: isDark),
                    _buildBrandingTab(isDark),
                    _isSecurityUnlocked
                        ? _buildSecurityTab(isDark)
                        : _buildLockedSecurityTab(isDark),
                  ],
                ),
              ),
            ],
          ),
        ),
        // Floating Save changes bar at bottom
        bottomNavigationBar: _hasChanges
            ? AnimatedContainer(
                duration: const Duration(milliseconds: 300),
                padding: const EdgeInsets.symmetric(
                  horizontal: 24,
                  vertical: 16,
                ),
                decoration: BoxDecoration(
                  color: isDark ? AppColors.surfaceDark : Colors.white,
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.08),
                      blurRadius: 10,
                      offset: const Offset(0, -4),
                    ),
                  ],
                  border: Border(
                    top: BorderSide(color: Colors.grey.withValues(alpha: 0.15)),
                  ),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      "You have unsaved changes in Settings",
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        color: isDark
                            ? Colors.white70
                            : AppColors.textPrimaryLight,
                      ),
                    ),
                    Row(
                      children: [
                        TextButton(
                          onPressed: () => _populateFields(settings),
                          child: const Text("Discard"),
                        ),
                        const SizedBox(width: 12),
                        ElevatedButton(
                          onPressed: _isSaving ? null : _saveSettings,
                          style: ElevatedButton.styleFrom(
                            backgroundColor: Theme.of(
                              context,
                            ).colorScheme.primary,
                            foregroundColor: Colors.white,
                            padding: const EdgeInsets.symmetric(
                              horizontal: 24,
                              vertical: 12,
                            ),
                          ),
                          child: _isSaving
                              ? const SizedBox(
                                  width: 18,
                                  height: 18,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                    color: Colors.white,
                                  ),
                                )
                              : const Text("Save Changes"),
                        ),
                      ],
                    ),
                  ],
                ),
              )
            : null,
      ),
    );
  }

  // --- GENERAL TAB ---
  Widget _buildGeneralTab(bool isDark) {
    return SingleChildScrollView(
      padding: const EdgeInsets.symmetric(horizontal: 24.0, vertical: 12.0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Logo Upload Section
              Expanded(
                flex: 1,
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
                      children: [
                        Text(
                          "Company Logo",
                          style: Theme.of(context).textTheme.titleMedium
                              ?.copyWith(fontWeight: FontWeight.bold),
                        ),
                        const SizedBox(height: 16),
                        Container(
                          width: 140,
                          height: 140,
                          decoration: BoxDecoration(
                            color: isDark
                                ? AppColors.backgroundDark
                                : Colors.grey.shade100,
                            borderRadius: BorderRadius.circular(20),
                            border: Border.all(
                              color: Colors.grey.withValues(alpha: 0.2),
                            ),
                          ),
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(18),
                            child: _pickedLogoFile != null
                                ? (_pickedLogoFile!.bytes != null
                                      ? Image.memory(
                                          _pickedLogoFile!.bytes!,
                                          fit: BoxFit.cover,
                                        )
                                      : Image.file(
                                          File(_pickedLogoFile!.path!),
                                          fit: BoxFit.cover,
                                        ))
                                : (_logoUrl.isNotEmpty
                                      ? UniversalImage(
                                          _logoUrl,
                                          fit: BoxFit.cover,
                                          errorBuilder:
                                              (context, error, stackTrace) =>
                                                  const Center(
                                                    child: Icon(
                                                      LucideIcons.imageOff,
                                                      size: 36,
                                                    ),
                                                  ),
                                        )
                                      : const Center(
                                          child: Icon(
                                            LucideIcons.image,
                                            size: 36,
                                            color: Colors.grey,
                                          ),
                                        )),
                          ),
                        ),
                        const SizedBox(height: 20),
                        SizedBox(
                          width: double.infinity,
                          child: OutlinedButton.icon(
                            onPressed: _pickLogo,
                            icon: const Icon(LucideIcons.uploadCloud, size: 16),
                            label: const Text("Choose Logo File"),
                            style: OutlinedButton.styleFrom(
                              padding: const EdgeInsets.symmetric(vertical: 12),
                            ),
                          ),
                        ),
                        if (_pickedLogoFile != null)
                          Padding(
                            padding: const EdgeInsets.only(top: 8.0),
                            child: Text(
                              _pickedLogoFile!.name,
                              style: const TextStyle(
                                fontSize: 12,
                                color: Colors.grey,
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 24),
              // Main Company Details Form Fields
              Expanded(
                flex: 2,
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
                          "Branding & Company Info",
                          style: Theme.of(context).textTheme.titleMedium
                              ?.copyWith(fontWeight: FontWeight.bold),
                        ),
                        const Divider(height: 24),
                        Row(
                          children: [
                            Expanded(
                              flex: 2,
                              child: _buildTextField(
                                controller: _companyNameController,
                                label: "Company Full Name",
                                hint: "E.g. Acme Corporation",
                                icon: LucideIcons.building,
                                validator: (val) =>
                                    val == null || val.trim().isEmpty
                                    ? "Required"
                                    : null,
                              ),
                            ),
                            const SizedBox(width: 16),
                            Expanded(
                              flex: 1,
                              child: _buildTextField(
                                controller: _companyShortNameController,
                                label: "Short Name (Logo Text)",
                                hint: "E.g. ACME",
                                icon: LucideIcons.fileText,
                                validator: (val) =>
                                    val == null || val.trim().isEmpty
                                    ? "Required"
                                    : null,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 16),
                        Row(
                          children: [
                            Expanded(
                              child: _buildTextField(
                                controller: _contactEmailController,
                                label: "Corporate Contact Email",
                                hint: "info@company.com",
                                icon: LucideIcons.mail,
                              ),
                            ),
                            const SizedBox(width: 16),
                            Expanded(
                              child: _buildTextField(
                                controller: _supportPhoneController,
                                label: "Support Phone Number",
                                hint: "+1 (555) 019-2834",
                                icon: LucideIcons.phone,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 16),
                        Row(
                          children: [
                            Expanded(
                              flex: 2,
                              child: _buildTextField(
                                controller: _officeAddressController,
                                label: "HQ Office Address",
                                hint: "123 Business Rd, Suite 400",
                                icon: LucideIcons.mapPin,
                              ),
                            ),
                            const SizedBox(width: 16),
                            Expanded(
                              flex: 1,
                              child: _buildTextField(
                                controller: _gstinTaxIdController,
                                label: "GSTIN / Tax ID",
                                hint: "27AAAAA1111A1Z1",
                                icon: LucideIcons.percent,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 16),
                        _buildDropdownField(
                          label: "Default System Currency",
                          value: _selectedCurrency,
                          icon: LucideIcons.banknote,
                          items: const ["INR ₹", "EUR €", "GBP £", "JPY ¥"],
                          onChanged: (val) {
                            if (val != null) {
                              setState(() {
                                _selectedCurrency = val;
                                _hasChanges = true;
                              });
                            }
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
                          style: Theme.of(context).textTheme.titleMedium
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
              // Right: Weekly Off Days Selector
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
                          "Weekly Off Days",
                          style: Theme.of(context).textTheme.titleMedium
                              ?.copyWith(fontWeight: FontWeight.bold),
                        ),
                        const Divider(height: 24),
                        Text(
                          "Select days that are considered weekly holidays (non-working days):",
                          style: TextStyle(
                            fontSize: 13,
                            color: isDark
                                ? Colors.white70
                                : Colors.grey.shade600,
                          ),
                        ),
                        const SizedBox(height: 16),
                        ListView.builder(
                          shrinkWrap: true,
                          physics: const NeverScrollableScrollPhysics(),
                          itemCount: daysOfWeek.length,
                          itemBuilder: (context, index) {
                            final day = daysOfWeek[index];
                            final isChecked = _selectedWeeklyOff.contains(day);

                            return CheckboxListTile(
                              title: Text(day),
                              value: isChecked,
                              onChanged: (_) => _toggleWeeklyOff(day),
                              controlAffinity: ListTileControlAffinity.leading,
                              fillColor: WidgetStateProperty.resolveWith((
                                states,
                              ) {
                                if (states.contains(WidgetState.selected)) {
                                  return Theme.of(context).colorScheme.primary;
                                }
                                return null;
                              }),
                              contentPadding: EdgeInsets.zero,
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
                        style: Theme.of(context).textTheme.titleMedium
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
                    hint: "E.g. 1.5",
                    icon: LucideIcons.calendarCheck2,
                    isNumeric: true,
                  ),
                  const SizedBox(height: 20),
                  SwitchListTile(
                    title: const Text("Carry-Forward Leaves"),
                    subtitle: const Text(
                      "Allow unused leaves to roll over to the next month/year.",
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
        ],
      ),
    );
  }

  // --- APPEARANCE TAB ---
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
                          style: Theme.of(context).textTheme.titleMedium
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
                          style: Theme.of(context).textTheme.titleMedium
                              ?.copyWith(fontWeight: FontWeight.bold),
                        ),
                        const Divider(height: 24),
                        Text(
                          "Select the theme accent color used for primary actions, titles, and active headers:",
                          style: TextStyle(
                            fontSize: 13,
                            color: isDark
                                ? Colors.white70
                                : Colors.grey.shade600,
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
                                    color: isSelected
                                        ? color
                                        : Colors.transparent,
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
              ? primaryColor.withValues(alpha: 0.08)
              : (isDark ? AppColors.surfaceDark : Colors.grey.shade50),
          border: Border.all(
            color: isSelected
                ? primaryColor
                : Colors.grey.withValues(alpha: 0.15),
            width: isSelected ? 2 : 1,
          ),
          borderRadius: BorderRadius.circular(12),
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
            _buildDiagnosticsRow("Firebase Status", "Initialized (Connected)"),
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
              "firebase_storage / default_bucket",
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
    String? Function(String?)? validator,
  }) {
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
          keyboardType: isNumeric
              ? const TextInputType.numberWithOptions(decimal: true)
              : null,
          decoration: InputDecoration(
            hintText: hint,
            prefixIcon: Icon(icon, size: 20),
          ),
          onChanged: (_) => _markChanged(),
          validator: validator,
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
          borderRadius: BorderRadius.circular(12),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
            decoration: BoxDecoration(
              color: isDark ? AppColors.surfaceDark : Colors.white,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: Colors.grey.withValues(alpha: 0.2)),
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
    return Scaffold(
      floatingActionButton: FloatingActionButton(
        heroTag: 'announcements_fab',
        onPressed: () => _showAddAnnouncementDialog(null),
        backgroundColor: Theme.of(context).colorScheme.primary,
        child: const Icon(LucideIcons.plus, color: Colors.white),
      ),
      body: StreamBuilder<QuerySnapshot>(
        stream: FirebaseFirestore.instance
            .collection('announcements')
            .orderBy('timestamp', descending: true)
            .snapshots(),
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return const Center(child: Text('Error loading announcements'));
          }
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }

          final docs = snapshot.data?.docs ?? [];
          if (docs.isEmpty) {
            return const Center(child: Text('No announcements found'));
          }

          return ListView.builder(
            padding: const EdgeInsets.all(24),
            itemCount: docs.length,
            itemBuilder: (context, index) {
              final data = docs[index].data();
              final id = docs[index].id;
              final timestamp = data['timestamp'] as Timestamp?;
              final dateStr = timestamp != null
                  ? DateTime.fromMillisecondsSinceEpoch(
                      timestamp.millisecondsSinceEpoch,
                    ).toString().split(' ')[0]
                  : '';

              return Card(
                margin: const EdgeInsets.only(bottom: 12),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                  side: BorderSide(color: Colors.grey.withValues(alpha: 0.2)),
                ),
                elevation: 0,
                color: isDark ? AppColors.surfaceDark : Colors.white,
                child: ListTile(
                  title: Text(
                    data['title'] ?? '',
                    style: const TextStyle(fontWeight: FontWeight.bold),
                  ),
                  subtitle: Text(
                    '${data['description'] ?? ''}\nDate: $dateStr',
                  ),
                  isThreeLine: true,
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      IconButton(
                        icon: const Icon(LucideIcons.edit, size: 18),
                        onPressed: () =>
                            _showAddAnnouncementDialog(docs[index]),
                      ),
                      IconButton(
                        icon: const Icon(
                          LucideIcons.trash2,
                          size: 18,
                          color: AppColors.error,
                        ),
                        onPressed: () async {
                          final confirmed = await showDeleteConfirmationDialog(
                            context,
                            title: 'Delete Announcement',
                            message: 'Are you sure you want to delete this announcement?',
                          );
                          if (confirmed == true) {
                            FirebaseFirestore.instance
                                .collection('announcements')
                                .doc(id)
                                .delete();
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
      ),
    );
  }

  void _showAddAnnouncementDialog(DocumentSnapshot? doc) {
    final isEditing = doc != null;
    final data = isEditing ? doc.data() : {};
    final titleController = TextEditingController(text: data['title'] ?? '');
    final descController = TextEditingController(
      text: data['description'] ?? '',
    );

    showWorkspaceDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(isEditing ? 'Edit Announcement' : 'Add Announcement'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: titleController,
              decoration: const InputDecoration(labelText: 'Title'),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: descController,
              decoration: const InputDecoration(labelText: 'Description'),
              maxLines: 3,
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () {
              if (titleController.text.isEmpty || descController.text.isEmpty) {
                return;
              }
              final collection = FirebaseFirestore.instance.collection(
                'announcements',
              );
              final payload = {
                'title': titleController.text,
                'description': descController.text,
                'timestamp': isEditing
                    ? data['timestamp']
                    : FieldValue.serverTimestamp(),
              };
              if (isEditing) {
                collection.doc(doc.id).update(payload);
              } else {
                collection.add(payload);
              }
              Navigator.pop(ctx);
            },
            child: const Text('Save'),
          ),
        ],
      ),
    );
  }

  // --- HOLIDAYS TAB ---
  Widget _buildHolidaysTab(bool isDark) {
    return Scaffold(
      floatingActionButton: FloatingActionButton(
        heroTag: 'holidays_fab',
        onPressed: () => _showAddHolidayDialog(null),
        backgroundColor: Theme.of(context).colorScheme.primary,
        child: const Icon(LucideIcons.plus, color: Colors.white),
      ),
      body: StreamBuilder<QuerySnapshot>(
        stream: FirebaseFirestore.instance
            .collection('holidays')
            .orderBy('date')
            .snapshots(),
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return const Center(child: Text('Error loading holidays'));
          }
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }

          final docs = snapshot.data?.docs ?? [];
          if (docs.isEmpty) {
            return const Center(child: Text('No holidays found'));
          }

          return ListView.builder(
            padding: const EdgeInsets.all(24),
            itemCount: docs.length,
            itemBuilder: (context, index) {
              final data = docs[index].data();
              final id = docs[index].id;
              final timestamp = data['date'] as Timestamp?;
              final dateStr = timestamp != null
                  ? DateTime.fromMillisecondsSinceEpoch(
                      timestamp.millisecondsSinceEpoch,
                    ).toString().split(' ')[0]
                  : '';

              return Card(
                margin: const EdgeInsets.only(bottom: 12),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                  side: BorderSide(color: Colors.grey.withValues(alpha: 0.2)),
                ),
                elevation: 0,
                color: isDark ? AppColors.surfaceDark : Colors.white,
                child: ListTile(
                  title: Text(
                    data['name'] ?? '',
                    style: const TextStyle(fontWeight: FontWeight.bold),
                  ),
                  subtitle: Text(
                    'Date: $dateStr | Type: ${data['type'] ?? 'Public'}',
                  ),
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      IconButton(
                        icon: const Icon(LucideIcons.edit, size: 18),
                        onPressed: () => _showAddHolidayDialog(docs[index]),
                      ),
                      IconButton(
                        icon: const Icon(
                          LucideIcons.trash2,
                          size: 18,
                          color: AppColors.error,
                        ),
                        onPressed: () async {
                          final confirmed = await showDeleteConfirmationDialog(
                            context,
                            title: 'Delete Holiday',
                            message: 'Are you sure you want to delete this holiday?',
                          );
                          if (confirmed == true) {
                            FirebaseFirestore.instance
                                .collection('holidays')
                                .doc(id)
                                .delete();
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
      ),
    );
  }

  void _showAddHolidayDialog(DocumentSnapshot? doc) {
    final isEditing = doc != null;
    final data = isEditing ? doc.data() : {};
    final nameController = TextEditingController(text: data['name'] ?? '');
    DateTime? selectedDate = isEditing && data['date'] != null
        ? (data['date'] as Timestamp).toDate()
        : DateTime.now();

    showWorkspaceDialog(
      context: context,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (context, setStateDialog) {
            return AlertDialog(
              title: Text(isEditing ? 'Edit Holiday' : 'Add Holiday'),
              content: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextField(
                    controller: nameController,
                    decoration: const InputDecoration(
                      labelText: 'Holiday Name',
                    ),
                  ),
                  const SizedBox(height: 16),
                  Row(
                    children: [
                      Text(
                        selectedDate != null
                            ? "${selectedDate!.toLocal()}".split(' ')[0]
                            : 'Select Date',
                      ),
                      const Spacer(),
                      ElevatedButton(
                        onPressed: () async {
                          final picked = await showDatePicker(
                            context: context,
                            initialDate: selectedDate ?? DateTime.now(),
                            firstDate: DateTime(2000),
                            lastDate: DateTime(2100),
                          );
                          if (picked != null) {
                            setStateDialog(() {
                              selectedDate = picked;
                            });
                          }
                        },
                        child: const Text('Pick Date'),
                      ),
                    ],
                  ),
                ],
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(ctx),
                  child: const Text('Cancel'),
                ),
                ElevatedButton(
                  onPressed: () {
                    if (nameController.text.isEmpty || selectedDate == null) {
                      return;
                    }
                    final collection = FirebaseFirestore.instance.collection(
                      'holidays',
                    );
                    final payload = {
                      'name': nameController.text,
                      'date': Timestamp.fromDate(selectedDate!),
                      'type': 'Public',
                    };
                    if (isEditing) {
                      collection.doc(doc.id).update(payload);
                    } else {
                      collection.add(payload);
                    }
                    Navigator.pop(ctx);
                  },
                  child: const Text('Save'),
                ),
              ],
            );
          },
        );
      },
    );
  }

  // ─── COMPANY BRANDING TAB ─────────────────────────────────────────────────
  Widget _buildBrandingTab(bool isDark) {
    final companyAsync = ref.watch(companyProfileNotifierProvider);

    return companyAsync.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (e, _) => Center(child: Text('Error loading branding: $e')),
      data: (company) {
        // Pre-fill controllers from live company profile data
        final nameCtrl = TextEditingController(text: company.companyName);
        final taglineCtrl = TextEditingController(text: company.tagline);
        final websiteCtrl = TextEditingController(text: company.website ?? '');
        final emailCtrl = TextEditingController(text: company.email);
        final phoneCtrl = TextEditingController(text: company.phone);
        final addressCtrl = TextEditingController(text: company.address);

        return SingleChildScrollView(
          padding: const EdgeInsets.symmetric(horizontal: 24.0, vertical: 20.0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Section Header
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: Theme.of(
                        context,
                      ).colorScheme.primary.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Icon(
                      LucideIcons.paintbrush,
                      color: Theme.of(context).colorScheme.primary,
                      size: 20,
                    ),
                  ),
                  const SizedBox(width: 14),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Company Branding',
                        style: Theme.of(context).textTheme.titleLarge?.copyWith(
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      Text(
                        'Changes reflect in Sidebar, Hero Banner, and About Dialog immediately.',
                        style: TextStyle(
                          fontSize: 13,
                          color: isDark ? Colors.white54 : Colors.black45,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
              const SizedBox(height: 24),

              // Core Identity Card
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
                        'Core Identity',
                        style: Theme.of(context).textTheme.titleMedium
                            ?.copyWith(fontWeight: FontWeight.bold),
                      ),
                      const SizedBox(height: 20),
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(
                            child: TextFormField(
                              controller: nameCtrl,
                              decoration: const InputDecoration(
                                labelText: 'Company Name',
                                hintText: 'e.g. ApexDesk Technologies',
                                prefixIcon: Icon(
                                  LucideIcons.building2,
                                  size: 18,
                                ),
                              ),
                              onChanged: (_) => _markChanged(),
                            ),
                          ),
                          const SizedBox(width: 16),
                          Expanded(
                            child: TextFormField(
                              controller: taglineCtrl,
                              decoration: const InputDecoration(
                                labelText: 'Company Tagline',
                                hintText:
                                    'e.g. Smart Enterprise Operations Suite',
                                prefixIcon: Icon(LucideIcons.quote, size: 18),
                              ),
                              onChanged: (_) => _markChanged(),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 16),
                      TextFormField(
                        controller: websiteCtrl,
                        decoration: const InputDecoration(
                          labelText: 'Website URL',
                          hintText: 'https://yourcompany.com',
                          prefixIcon: Icon(LucideIcons.globe, size: 18),
                        ),
                        onChanged: (_) => _markChanged(),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 16),

              // Contact Information Card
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
                        'Contact Information',
                        style: Theme.of(context).textTheme.titleMedium
                            ?.copyWith(fontWeight: FontWeight.bold),
                      ),
                      const SizedBox(height: 20),
                      Row(
                        children: [
                          Expanded(
                            child: TextFormField(
                              controller: emailCtrl,
                              decoration: const InputDecoration(
                                labelText: 'Support Email',
                                hintText: 'support@yourcompany.com',
                                prefixIcon: Icon(LucideIcons.mail, size: 18),
                              ),
                              onChanged: (_) => _markChanged(),
                            ),
                          ),
                          const SizedBox(width: 16),
                          Expanded(
                            child: TextFormField(
                              controller: phoneCtrl,
                              decoration: const InputDecoration(
                                labelText: 'Support Phone',
                                hintText: '+1 (800) 555-0199',
                                prefixIcon: Icon(LucideIcons.phone, size: 18),
                              ),
                              onChanged: (_) => _markChanged(),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 16),
                      TextFormField(
                        controller: addressCtrl,
                        maxLines: 2,
                        decoration: const InputDecoration(
                          labelText: 'Office Address',
                          hintText: '100 Business Tower, Tech Park, City',
                          prefixIcon: Icon(LucideIcons.mapPin, size: 18),
                          alignLabelWithHint: true,
                        ),
                        onChanged: (_) => _markChanged(),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 16),

              // Theme Color Card (reuses existing color preset data)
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
                        'Primary Theme Color',
                        style: Theme.of(context).textTheme.titleMedium
                            ?.copyWith(fontWeight: FontWeight.bold),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        'This color controls sidebar accents, button styles, and focus highlights across the entire app.',
                        style: TextStyle(
                          fontSize: 13,
                          color: isDark ? Colors.white54 : Colors.black45,
                        ),
                      ),
                      const SizedBox(height: 20),
                      Wrap(
                        spacing: 12,
                        runSpacing: 12,
                        children: _colorPresets.map((preset) {
                          final colorValue =
                              int.tryParse(preset['value'] as String) ??
                              0xFF4F46E5;
                          final color = Color(colorValue);
                          final isSelected =
                              _primaryAccentColor == preset['value'];
                          return GestureDetector(
                            onTap: () {
                              setState(() {
                                _primaryAccentColor = preset['value'] as String;
                                _hasChanges = true;
                              });
                            },
                            child: AnimatedContainer(
                              duration: const Duration(milliseconds: 180),
                              width: 44,
                              height: 44,
                              decoration: BoxDecoration(
                                color: color,
                                shape: BoxShape.circle,
                                border: Border.all(
                                  color: isSelected
                                      ? Colors.white
                                      : Colors.transparent,
                                  width: 3,
                                ),
                                boxShadow: [
                                  BoxShadow(
                                    color: color.withValues(
                                      alpha: isSelected ? 0.6 : 0.2,
                                    ),
                                    blurRadius: isSelected ? 12 : 4,
                                    offset: const Offset(0, 2),
                                  ),
                                ],
                              ),
                              child: isSelected
                                  ? const Icon(
                                      LucideIcons.check,
                                      color: Colors.white,
                                      size: 18,
                                    )
                                  : null,
                            ),
                          );
                        }).toList(),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 16),

              // Coming Soon Placeholders
              Card(
                elevation: 0,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(16),
                  side: BorderSide(
                    color: Colors.amber.withValues(alpha: 0.3),
                    style: BorderStyle.solid,
                  ),
                ),
                child: Padding(
                  padding: const EdgeInsets.all(24.0),
                  child: Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: Colors.amber.withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: const Icon(
                          LucideIcons.sparkles,
                          color: Colors.amber,
                          size: 20,
                        ),
                      ),
                      const SizedBox(width: 16),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text(
                              'More Branding Options Coming Soon',
                              style: TextStyle(
                                fontWeight: FontWeight.bold,
                                fontSize: 15,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              'Dashboard background image, login splash logo, and custom favicon will be available in a future update.',
                              style: TextStyle(
                                fontSize: 13,
                                color: isDark ? Colors.white54 : Colors.black45,
                                height: 1.5,
                              ),
                            ),
                          ],
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 5,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.amber.withValues(alpha: 0.15),
                          borderRadius: BorderRadius.circular(20),
                          border: Border.all(
                            color: Colors.amber.withValues(alpha: 0.4),
                          ),
                        ),
                        child: const Text(
                          'Coming Soon',
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.bold,
                            color: Colors.amber,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 24),

              // Save Branding Button
              SizedBox(
                width: double.infinity,
                child: ElevatedButton.icon(
                  onPressed: () async {
                    final updatedProfile = company.copyWith(
                      companyName: nameCtrl.text.trim(),
                      tagline: taglineCtrl.text.trim(),
                      website: websiteCtrl.text.trim(),
                      email: emailCtrl.text.trim(),
                      phone: phoneCtrl.text.trim(),
                      address: addressCtrl.text.trim(),
                      updatedAt: DateTime.now().toIso8601String(),
                    );

                    await ref
                        .read(companyProfileNotifierProvider.notifier)
                        .updateProfile(updatedProfile);

                    // Also update primary accent color in company settings
                    await ref
                        .read(companySettingsProvider.notifier)
                        .updateSettings(
                          ref
                              .read(companySettingsProvider)
                              .copyWith(
                                primaryAccentColor: _primaryAccentColor,
                              ),
                        );

                    if (mounted) {
                      setState(() => _hasChanges = false);
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(
                          content: Row(
                            children: [
                              Icon(
                                LucideIcons.checkCircle,
                                color: Colors.white,
                                size: 18,
                              ),
                              SizedBox(width: 10),
                              Text('Company Branding saved successfully!'),
                            ],
                          ),
                          backgroundColor: Color(0xFF22C55E),
                          behavior: SnackBarBehavior.floating,
                        ),
                      );
                    }
                  },
                  icon: const Icon(LucideIcons.save, size: 18),
                  label: const Text(
                    'Save Branding',
                    style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
                  ),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: Theme.of(context).colorScheme.primary,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 16),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}
