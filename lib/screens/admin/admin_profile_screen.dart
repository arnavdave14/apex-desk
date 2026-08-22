import 'dart:io';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:file_picker/file_picker.dart';
import 'package:font_awesome_flutter/font_awesome_flutter.dart';
import 'package:url_launcher/url_launcher.dart';

import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import '../../models/user_model.dart';
import '../../providers/auth_provider.dart';
import '../../providers/profile_provider.dart';
import '../../services/auth_service.dart';
import '../../theme/app_colors.dart';
import '../../widgets/dialogs/delete_confirmation_dialog.dart';

class AdminProfileScreen extends ConsumerStatefulWidget {
  const AdminProfileScreen({super.key});

  @override
  ConsumerState<AdminProfileScreen> createState() => _AdminProfileScreenState();
}

class _AdminProfileScreenState extends ConsumerState<AdminProfileScreen> {
  bool _isEditingPersonal = false;
  bool _isSavingPersonal = false;
  bool _isUploadingPhoto = false;

  // Personal Info Form
  late TextEditingController _fullNameCtrl;
  late TextEditingController _phoneCtrl;
  String? _fullNameError;
  String? _phoneError;

  // Social Profiles
  List<Map<String, dynamic>> _socialProfiles = [];
  bool _isLoadingSocials = false;

  // Dynamic System Permissions & Feature Toggles
  Map<String, bool> _systemPermissions = {
    'Employees Management': true,
    'Leads & Inquiries': true,
    'Projects & Tasks': true,
    'Attendance & Leaves': true,
    'Finance & Accounting': true,
    'System Settings': true,
    'Notifications & Alerts': true,
  };

  // Recent Security Activity
  List<Map<String, dynamic>> _securityActivity = [];

  @override
  void initState() {
    super.initState();
    _fullNameCtrl = TextEditingController();
    _phoneCtrl = TextEditingController();

    WidgetsBinding.instance.addPostFrameCallback((_) {
      _loadData();
    });
  }

  @override
  void dispose() {
    _fullNameCtrl.dispose();
    _phoneCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadData() async {
    final user = await ref.read(currentUserProvider.notifier).fetchCurrentUser(silent: true);
    final activeUser = user ?? ref.read(currentUserProvider).asData?.value;
    if (activeUser != null && mounted) {
      if (_fullNameCtrl.text.isEmpty) {
        _fullNameCtrl.text = activeUser.name;
      }
      if (_phoneCtrl.text.isEmpty) {
        _phoneCtrl.text = activeUser.phone ?? '';
      }
    }
    _fetchSocialProfiles();
    _fetchSecurityActivity();
  }

  Future<void> _fetchSocialProfiles() async {
    setState(() => _isLoadingSocials = true);
    try {
      final authService = ref.read(authServiceProvider);
      final list = await authService.getSocialProfiles();
      if (mounted) {
        setState(() {
          _socialProfiles = list;
          _isLoadingSocials = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _isLoadingSocials = false);
    }
  }

  Future<void> _fetchSecurityActivity() async {
    try {
      final authService = ref.read(authServiceProvider);
      final list = await authService.getAdminActivity();
      if (mounted) {
        setState(() {
          _securityActivity = list;
        });
      }
    } catch (_) {}
  }

  // --- Full Name Validation ---
  bool _validateFullName(String value) {
    final clean = value.trim();
    if (clean.length < 2 || clean.length > 80) {
      setState(() {
        _fullNameError = 'Full name must be between 2 and 80 characters.';
      });
      return false;
    }
    if (RegExp(r'\d').hasMatch(clean) ||
        !RegExp(r"^[a-zA-Z\s'-]+$").hasMatch(clean)) {
      setState(() {
        _fullNameError =
            'Full name can contain letters, spaces, hyphens and apostrophes only.';
      });
      return false;
    }
    setState(() => _fullNameError = null);
    return true;
  }

  bool _validatePhone(String value) {
    if (value.trim().isEmpty) {
      setState(() => _phoneError = null);
      return true;
    }
    final clean = value.trim();
    if (RegExp(r'[a-zA-Z]').hasMatch(clean)) {
      setState(() => _phoneError = 'Phone number cannot contain letters.');
      return false;
    }
    final digits = clean.replaceAll(RegExp(r'\D'), '');
    if (digits.length < 10 || digits.length > 13) {
      setState(() => _phoneError = 'Please enter a valid mobile number.');
      return false;
    }
    setState(() => _phoneError = null);
    return true;
  }

  Future<void> _savePersonalInformation() async {
    final nameValid = _validateFullName(_fullNameCtrl.text);
    final phoneValid = _validatePhone(_phoneCtrl.text);

    if (!nameValid || !phoneValid) return;

    setState(() => _isSavingPersonal = true);

    try {
      final authService = ref.read(authServiceProvider);
      final updatedUser = await authService.updateAdminProfile(
        name: _fullNameCtrl.text.trim(),
        phone: _phoneCtrl.text.trim(),
      );

      ref.read(currentUserProvider.notifier).updateUserLocally(updatedUser);
      ref.read(adminProfileProvider.notifier).updateProfile(
            ref.read(adminProfileProvider).copyWith(
                  name: updatedUser.name,
                  phone: updatedUser.phone ?? '',
                ),
          );

      if (mounted) {
        setState(() {
          _fullNameCtrl.text = updatedUser.name;
          _phoneCtrl.text = updatedUser.phone ?? '';
          _isEditingPersonal = false;
          _isSavingPersonal = false;
        });
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('✓ Profile updated successfully'),
            backgroundColor: AppColors.success,
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        setState(() => _isSavingPersonal = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(e.toString().replaceAll('Exception: ', '')),
            backgroundColor: AppColors.error,
          ),
        );
      }
    }
  }

  Future<void> _handleAvatarUpload() async {
    final result = await FilePicker.pickFiles(
      type: FileType.custom,
      allowedExtensions: ['jpg', 'jpeg', 'png', 'webp'],
    );

    if (result != null && result.files.single.path != null) {
      final file = File(result.files.single.path!);
      setState(() => _isUploadingPhoto = true);

      try {
        final prefs = await SharedPreferences.getInstance();
        final token = prefs.getString('jwt_token');

        var request = http.MultipartRequest(
          'POST',
          Uri.parse('$apiBaseUrl/profile/avatar'),
        );
        request.headers['Authorization'] = 'Bearer $token';
        request.files.add(await http.MultipartFile.fromPath('file', file.path));

        var streamedResponse = await request.send();
        var response = await http.Response.fromStream(streamedResponse);

        if (response.statusCode == 200) {
          await ref.read(currentUserProvider.notifier).fetchCurrentUser();
          if (mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(
                content: Text('✓ Profile picture updated'),
                backgroundColor: AppColors.success,
              ),
            );
          }
        }
      } catch (e) {
        debugPrint('Avatar upload error: $e');
      } finally {
        if (mounted) setState(() => _isUploadingPhoto = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final currentUserAsync = ref.watch(currentUserProvider);
    final currentUser = currentUserAsync.asData?.value ??
        UserModel(
          uid: 'ADM-001',
          email: 'admin@apexdesk.com',
          name: 'Admin User',
          role: 'ADMIN',
        );

    return PopScope(
      canPop: !_isEditingPersonal,
      onPopInvokedWithResult: (didPop, _) async {
        if (didPop) return;
        final shouldLeave = await _showUnsavedDialog();
        if (shouldLeave && context.mounted) {
          setState(() => _isEditingPersonal = false);
          context.pop();
        }
      },
      child: Scaffold(
        backgroundColor: Colors.transparent,
        body: SingleChildScrollView(
                padding: const EdgeInsets.all(24.0),
                child: Center(
                  child: Container(
                    constraints: const BoxConstraints(maxWidth: 960),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        // --- SECTION A: PROFILE HEADER ---
                        _buildProfileHeaderCard(currentUser, isDark),
                        const SizedBox(height: 24),

                        // --- UNIFIED MASTER CARD CONTAINER (APPROACH 2) ---
                        Container(
                          decoration: BoxDecoration(
                            color: isDark ? const Color(0xFF1E293B) : Colors.white,
                            borderRadius: BorderRadius.circular(16),
                            border: Border.all(
                              color: isDark ? const Color(0xFF334155) : const Color(0xFFE2E8F0),
                            ),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              // 1. Personal Information
                              _buildPersonalInformationCard(currentUser, isDark),
                              Divider(
                                height: 1,
                                thickness: 1,
                                color: isDark ? const Color(0xFF334155) : const Color(0xFFE2E8F0),
                              ),

                              // 2. Security & Authentication
                              _buildSecurityCard(currentUser, isDark),
                              Divider(
                                height: 1,
                                thickness: 1,
                                color: isDark ? const Color(0xFF334155) : const Color(0xFFE2E8F0),
                              ),

                              // 3. Admin Access & Dynamic Permissions
                              _buildAdminAccessCard(isDark),
                              Divider(
                                height: 1,
                                thickness: 1,
                                color: isDark ? const Color(0xFF334155) : const Color(0xFFE2E8F0),
                              ),

                              // 4. Social Profiles
                              _buildSocialProfilesCard(isDark),

                              // 5. Recent Security Activity
                              if (_securityActivity.isNotEmpty) ...[
                                Divider(
                                  height: 1,
                                  thickness: 1,
                                  color: isDark ? const Color(0xFF334155) : const Color(0xFFE2E8F0),
                                ),
                                _buildSecurityActivityCard(isDark),
                              ],
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
      ),
    );
  }

  // ═══════════════════════════════════════════════════════════════════════════════
  // SECTION A: PROFILE HEADER CARD
  // ═══════════════════════════════════════════════════════════════════════════════
  Widget _buildProfileHeaderCard(UserModel user, bool isDark) {
    final cardBg = isDark ? const Color(0xFF1E293B) : Colors.white;
    final borderColor = isDark ? const Color(0xFF334155) : const Color(0xFFE2E8F0);

    return Container(
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        color: cardBg,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: borderColor),
      ),
      child: Row(
        children: [
          // Avatar with hover & Initials fallback
          Tooltip(
            message: 'View Profile',
            child: InkWell(
              onTap: () {},
              borderRadius: BorderRadius.circular(50),
              child: Stack(
                children: [
                  CircleAvatar(
                    radius: 42,
                    backgroundColor: AppColors.primary,
                    backgroundImage: user.profileImageUrl != null &&
                            user.profileImageUrl!.isNotEmpty
                        ? NetworkImage(
                            user.profileImageUrl!.startsWith('http')
                                ? user.profileImageUrl!
                                : '$apiBaseUrl${user.profileImageUrl}')
                        : null,
                    child: (user.profileImageUrl == null ||
                            user.profileImageUrl!.isEmpty)
                        ? Text(
                            user.initials,
                            style: const TextStyle(
                              fontSize: 32,
                              fontWeight: FontWeight.bold,
                              color: Colors.white,
                            ),
                          )
                        : null,
                  ),
                  Positioned(
                    right: 0,
                    bottom: 0,
                    child: InkWell(
                      onTap: _isUploadingPhoto ? null : _handleAvatarUpload,
                      child: Container(
                        padding: const EdgeInsets.all(6),
                        decoration: BoxDecoration(
                          color: AppColors.primary,
                          shape: BoxShape.circle,
                          border: Border.all(color: cardBg, width: 2),
                        ),
                        child: _isUploadingPhoto
                            ? const SizedBox(
                                width: 14,
                                height: 14,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: Colors.white,
                                ),
                              )
                            : const Icon(LucideIcons.camera,
                                size: 14, color: Colors.white),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(width: 24),
          // User Details
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                InkWell(
                  onTap: () {},
                  child: Text(
                    user.name.isNotEmpty ? user.name : 'Admin',
                    style: TextStyle(
                      fontSize: 24,
                      fontWeight: FontWeight.bold,
                      color: isDark ? Colors.white : AppColors.textPrimaryLight,
                    ),
                  ),
                ),
                const SizedBox(height: 6),
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 10, vertical: 3),
                      decoration: BoxDecoration(
                        color: AppColors.primary.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: const Text(
                        'Admin',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.bold,
                          color: AppColors.primary,
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Row(
                      children: const [
                        Icon(Icons.circle, size: 8, color: AppColors.success),
                        SizedBox(width: 4),
                        Text(
                          'Active',
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                            color: AppColors.success,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Icon(LucideIcons.mail,
                        size: 14,
                        color: isDark
                            ? Colors.grey.shade400
                            : Colors.grey.shade600),
                    const SizedBox(width: 6),
                    Text(
                      user.email,
                      style: TextStyle(
                        fontSize: 13,
                        color: isDark
                            ? Colors.grey.shade300
                            : Colors.grey.shade700,
                      ),
                    ),
                    const SizedBox(width: 16),
                    Icon(LucideIcons.clock,
                        size: 14,
                        color: isDark
                            ? Colors.grey.shade400
                            : Colors.grey.shade600),
                    const SizedBox(width: 6),
                    Text(
                      'Last login: ${_formatLastLogin(user.lastLoginAt)}',
                      style: TextStyle(
                        fontSize: 13,
                        color: isDark
                            ? Colors.grey.shade400
                            : Colors.grey.shade600,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }


  // ═══════════════════════════════════════════════════════════════════════════════
  // SECTION B: PERSONAL INFORMATION CARD
  // ═══════════════════════════════════════════════════════════════════════════════
  Widget _buildPersonalInformationCard(UserModel user, bool isDark) {
    return Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'Personal Information',
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                  color: isDark ? Colors.white : AppColors.textPrimaryLight,
                ),
              ),
              if (!_isEditingPersonal)
                OutlinedButton.icon(
                  onPressed: () {
                    setState(() {
                      _isEditingPersonal = true;
                      _fullNameCtrl.text = user.name;
                      _phoneCtrl.text = user.phone ?? '';
                      _fullNameError = null;
                      _phoneError = null;
                    });
                  },
                  icon: const Icon(LucideIcons.edit2, size: 14),
                  label: const Text('Edit'),
                  style: OutlinedButton.styleFrom(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 14, vertical: 8),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(8),
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 20),
          if (!_isEditingPersonal) ...[
            _infoRow('Full Name', user.name, isDark),
            const SizedBox(height: 12),
            _infoRow('Email Address', user.email, isDark, isReadOnly: true),
            const SizedBox(height: 12),
            _infoRow('Mobile Number',
                user.phone != null && user.phone!.isNotEmpty ? user.phone! : 'Not set', isDark),
          ] else ...[
            // Full Name Input
            Text(
              'Full Name',
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: isDark ? Colors.grey.shade300 : Colors.grey.shade700,
              ),
            ),
            const SizedBox(height: 6),
            TextField(
              controller: _fullNameCtrl,
              onChanged: _validateFullName,
              decoration: InputDecoration(
                hintText: 'Enter full name',
                errorText: _fullNameError,
                filled: true,
                fillColor: isDark
                    ? const Color(0xFF0F172A)
                    : const Color(0xFFF8FAFC),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(10),
                ),
              ),
            ),
            const SizedBox(height: 16),

            // Email Input (Read-only)
            Text(
              'Email Address (Account Identifier)',
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: isDark ? Colors.grey.shade300 : Colors.grey.shade700,
              ),
            ),
            const SizedBox(height: 6),
            TextField(
              controller: TextEditingController(text: user.email),
              enabled: false,
              decoration: InputDecoration(
                filled: true,
                fillColor: isDark
                    ? Colors.white.withValues(alpha: 0.04)
                    : Colors.grey.shade100,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(10),
                ),
              ),
            ),
            const SizedBox(height: 16),

            // Mobile Number Input
            Text(
              'Mobile Number',
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: isDark ? Colors.grey.shade300 : Colors.grey.shade700,
              ),
            ),
            const SizedBox(height: 6),
            TextField(
              controller: _phoneCtrl,
              onChanged: _validatePhone,
              decoration: InputDecoration(
                hintText: '+91 98765 43210',
                errorText: _phoneError,
                filled: true,
                fillColor: isDark
                    ? const Color(0xFF0F172A)
                    : const Color(0xFFF8FAFC),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(10),
                ),
              ),
            ),
            const SizedBox(height: 24),

            // Actions: Cancel & Save
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                TextButton(
                  onPressed: _isSavingPersonal
                      ? null
                      : () {
                          setState(() {
                            _isEditingPersonal = false;
                            _fullNameError = null;
                            _phoneError = null;
                          });
                        },
                  child: const Text('Cancel'),
                ),
                const SizedBox(width: 12),
                ElevatedButton.icon(
                  onPressed: _isSavingPersonal ? null : _savePersonalInformation,
                  icon: _isSavingPersonal
                      ? const SizedBox(
                          width: 14,
                          height: 14,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      : const Icon(LucideIcons.check, size: 16),
                  label: Text(_isSavingPersonal ? 'Saving...' : 'Save'),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.primary,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(
                        horizontal: 20, vertical: 12),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10),
                    ),
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  Widget _infoRow(String label, String value, bool isDark,
      {bool isReadOnly = false}) {
    return Row(
      children: [
        SizedBox(
          width: 160,
          child: Text(
            label,
            style: TextStyle(
              fontSize: 13,
              color: isDark ? Colors.grey.shade400 : Colors.grey.shade600,
            ),
          ),
        ),
        Expanded(
          child: Text(
            value,
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w600,
              color: isDark ? Colors.white : AppColors.textPrimaryLight,
            ),
          ),
        ),
      ],
    );
  }

  // ═══════════════════════════════════════════════════════════════════════════════
  // SECTION C: SECURITY & AUTHENTICATION CARD
  // ═══════════════════════════════════════════════════════════════════════════════
  Widget _buildSecurityCard(UserModel user, bool isDark) {
    return Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Security & Authentication',
            style: TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.bold,
              color: isDark ? Colors.white : AppColors.textPrimaryLight,
            ),
          ),
          const SizedBox(height: 20),

          // Change Password Row
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Password',
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                      color: isDark ? Colors.white : AppColors.textPrimaryLight,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Requires OTP verification to reset password',
                    style: TextStyle(
                      fontSize: 12,
                      color: isDark
                          ? Colors.grey.shade400
                          : Colors.grey.shade600,
                    ),
                  ),
                ],
              ),
              OutlinedButton.icon(
                onPressed: _showOtpPasswordModal,
                icon: const Icon(LucideIcons.key, size: 14),
                label: const Text('Change Password'),
                style: OutlinedButton.styleFrom(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(8),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 20),
          const Divider(),

          // Active Sessions Row
          const SizedBox(height: 16),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Active Sessions',
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                      color: isDark ? Colors.white : AppColors.textPrimaryLight,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Chrome • Windows (Current Device) • Last active: Just now',
                    style: TextStyle(
                      fontSize: 12,
                      color: isDark
                          ? Colors.grey.shade400
                          : Colors.grey.shade600,
                    ),
                  ),
                ],
              ),
              OutlinedButton(
                onPressed: () async {
                  try {
                    final authService = ref.read(authServiceProvider);
                    final count =
                        await authService.revokeOtherAdminSessions();
                    if (context.mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          content: Text(
                              '✓ Revoked $count other active session(s).'),
                          backgroundColor: AppColors.success,
                        ),
                      );
                    }
                  } catch (e) {
                    if (context.mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          content:
                              Text(e.toString().replaceAll('Exception: ', '')),
                          backgroundColor: AppColors.error,
                        ),
                      );
                    }
                  }
                },
                style: OutlinedButton.styleFrom(
                  foregroundColor: Colors.red.shade400,
                  side: BorderSide(color: Colors.red.shade300),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(8),
                  ),
                ),
                child: const Text('Sign Out All Other Devices'),
              ),
            ],
          ),
        ],
      ),
    );
  }

  // ═══════════════════════════════════════════════════════════════════════════════
  // SECTION D: ADMIN ACCESS & DYNAMIC PERMISSIONS CARD
  // ═══════════════════════════════════════════════════════════════════════════════
  Widget _buildAdminAccessCard(bool isDark) {
    return Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'Admin Access & Feature Modules',
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                  color: isDark ? Colors.white : AppColors.textPrimaryLight,
                ),
              ),
              OutlinedButton.icon(
                onPressed: _showAddPermissionModal,
                icon: const Icon(LucideIcons.plus, size: 14),
                label: const Text('Add Module'),
                style: OutlinedButton.styleFrom(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(8),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              Text(
                'Role: ',
                style: TextStyle(
                  fontSize: 14,
                  color: isDark ? Colors.grey.shade400 : Colors.grey.shade600,
                ),
              ),
              const Text(
                'Admin',
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.bold,
                  color: AppColors.primary,
                ),
              ),
              const SizedBox(width: 24),
              Text(
                'Access Level: ',
                style: TextStyle(
                  fontSize: 14,
                  color: isDark ? Colors.grey.shade400 : Colors.grey.shade600,
                ),
              ),
              const Text(
                'Full Administrative Access',
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.bold,
                  color: AppColors.success,
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              Text(
                'System Modules & Permissions (Click badge to Enable/Disable):',
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: isDark ? Colors.grey.shade300 : Colors.grey.shade700,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: _systemPermissions.entries.map((entry) {
              final name = entry.key;
              final isEnabled = entry.value;
              return Tooltip(
                message: isEnabled
                    ? 'Click to disable/hide $name module'
                    : 'Click to enable/show $name module',
                child: InkWell(
                  onTap: () {
                    setState(() {
                      _systemPermissions[name] = !isEnabled;
                    });
                  },
                  borderRadius: BorderRadius.circular(8),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 10, vertical: 6),
                    decoration: BoxDecoration(
                      color: isEnabled
                          ? (isDark
                              ? AppColors.success.withValues(alpha: 0.12)
                              : AppColors.success.withValues(alpha: 0.08))
                          : (isDark
                              ? Colors.white.withValues(alpha: 0.04)
                              : Colors.grey.shade100),
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(
                        color: isEnabled
                            ? AppColors.success.withValues(alpha: 0.4)
                            : (isDark
                                ? Colors.white.withValues(alpha: 0.1)
                                : Colors.grey.shade300),
                      ),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          isEnabled
                              ? LucideIcons.checkCircle2
                              : LucideIcons.circleOff,
                          size: 14,
                          color: isEnabled
                              ? AppColors.success
                              : Colors.grey.shade500,
                        ),
                        const SizedBox(width: 6),
                        Text(
                          name,
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: isEnabled
                                ? (isDark
                                    ? Colors.white
                                    : AppColors.textPrimaryLight)
                                : Colors.grey.shade500,
                            decoration:
                                isEnabled ? null : TextDecoration.lineThrough,
                          ),
                        ),
                        const SizedBox(width: 6),
                        InkWell(
                          onTap: () {
                            setState(() {
                              _systemPermissions.remove(name);
                            });
                          },
                          child: Icon(
                            LucideIcons.x,
                            size: 12,
                            color: isDark
                                ? Colors.grey.shade500
                                : Colors.grey.shade500,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              );
            }).toList(),
          ),
        ],
      ),
    );
  }

  void _showAddPermissionModal() {
    final moduleCtrl = TextEditingController();
    String? errorText;

    showDialog(
      context: context,
      builder: (ctx) {
        return StatefulBuilder(builder: (ctx, setModalState) {
          return AlertDialog(
            title: const Text('Add Custom System Module / Permission'),
            content: SizedBox(
              width: 380,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Enter module name to enable for this company (e.g. Asset Management, Payroll Sync, Client Portal):',
                    style: TextStyle(fontSize: 13),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: moduleCtrl,
                    decoration: InputDecoration(
                      hintText: 'e.g. Asset Tracker',
                      errorText: errorText,
                      border: const OutlineInputBorder(),
                    ),
                  ),
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text('Cancel'),
              ),
              ElevatedButton(
                onPressed: () {
                  final name = moduleCtrl.text.trim();
                  if (name.isEmpty) {
                    setModalState(() => errorText = 'Module name required.');
                    return;
                  }
                  setState(() {
                    _systemPermissions[name] = true;
                  });
                  Navigator.pop(ctx);
                },
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.primary,
                  foregroundColor: Colors.white,
                ),
                child: const Text('Add Module'),
              ),
            ],
          );
        });
      },
    );
  }

  // ═══════════════════════════════════════════════════════════════════════════════
  // SECTION E: SOCIAL PROFILES CARD
  // ═══════════════════════════════════════════════════════════════════════════════
  Widget _buildSocialProfilesCard(bool isDark) {
    final cardBg = isDark ? const Color(0xFF1E293B) : Colors.white;
    final borderColor = isDark ? const Color(0xFF334155) : const Color(0xFFE2E8F0);

    return Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'Social Profiles',
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                  color: isDark ? Colors.white : AppColors.textPrimaryLight,
                ),
              ),
              OutlinedButton.icon(
                onPressed: _showAddSocialProfileModal,
                icon: const Icon(LucideIcons.plus, size: 14),
                label: const Text('Add Profile'),
                style: OutlinedButton.styleFrom(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(8),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          if (_isLoadingSocials)
            const Center(child: CircularProgressIndicator())
          else if (_socialProfiles.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 12),
              child: Text(
                'No social profiles added yet. Add the profiles you want to display on your account.',
                style: TextStyle(
                  fontSize: 13,
                  color: isDark ? Colors.grey.shade400 : Colors.grey.shade600,
                ),
              ),
            )
          else
            Column(
              children: _socialProfiles.map((s) {
                final id = s['id'];
                final platform = s['platform'] ?? 'Website';
                final url = s['profile_url'] ?? '';
                return Container(
                  margin: const EdgeInsets.only(bottom: 8),
                  padding:
                      const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                  decoration: BoxDecoration(
                    color: isDark
                        ? Colors.white.withValues(alpha: 0.03)
                        : Colors.grey.shade50,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                      color: isDark
                          ? Colors.white.withValues(alpha: 0.08)
                          : Colors.grey.shade200,
                    ),
                  ),
                  child: Row(
                    children: [
                      FaIcon(_getSocialIcon(platform),
                          size: 18, color: AppColors.primary),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              platform,
                              style: TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.bold,
                                color: isDark
                                    ? Colors.white
                                    : AppColors.textPrimaryLight,
                              ),
                            ),
                            Text(
                              url,
                              style: TextStyle(
                                fontSize: 12,
                                color: isDark
                                    ? Colors.grey.shade400
                                    : Colors.grey.shade600,
                              ),
                            ),
                          ],
                        ),
                      ),
                      IconButton(
                        onPressed: () async {
                          if (await canLaunchUrl(Uri.parse(url))) {
                            await launchUrl(Uri.parse(url));
                          }
                        },
                        icon: const Icon(LucideIcons.externalLink, size: 16),
                        tooltip: 'Open Link',
                      ),
                      IconButton(
                        onPressed: () async {
                          final confirm = await showDeleteConfirmationDialog(
                            context,
                            title: 'Delete Social Profile',
                            message:
                                'Are you sure you want to remove this social profile link?',
                          );
                          if (confirm && id != null) {
                            try {
                              final authService =
                                  ref.read(authServiceProvider);
                              await authService.deleteSocialProfile(id);
                              _fetchSocialProfiles();
                            } catch (_) {}
                          }
                        },
                        icon: const Icon(LucideIcons.trash2, size: 16),
                        color: Colors.red.shade400,
                        tooltip: 'Delete Profile',
                      ),
                    ],
                  ),
                );
              }).toList(),
            ),
        ],
      ),
    );
  }

  dynamic _getSocialIcon(String platform) {
    switch (platform.toLowerCase()) {
      case 'linkedin':
        return FontAwesomeIcons.linkedin;
      case 'github':
        return FontAwesomeIcons.github;
      case 'twitter':
      case 'twitter / x':
        return FontAwesomeIcons.xTwitter;
      case 'instagram':
        return FontAwesomeIcons.instagram;
      case 'facebook':
        return FontAwesomeIcons.facebook;
      case 'youtube':
        return FontAwesomeIcons.youtube;
      default:
        return LucideIcons.globe;
    }
  }

  // ═══════════════════════════════════════════════════════════════════════════════
  // SECTION F: RECENT SECURITY ACTIVITY CARD
  // ═══════════════════════════════════════════════════════════════════════════════
  Widget _buildSecurityActivityCard(bool isDark) {
    final cardBg = isDark ? const Color(0xFF1E293B) : Colors.white;
    final borderColor = isDark ? const Color(0xFF334155) : const Color(0xFFE2E8F0);

    return Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Recent Security Activity',
            style: TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.bold,
              color: isDark ? Colors.white : AppColors.textPrimaryLight,
            ),
          ),
          const SizedBox(height: 16),
          Column(
            children: _securityActivity.take(5).map((act) {
              final action = act['action'] ?? 'Security Event';
              final timeStr = act['created_at'] != null
                  ? DateFormat('MMM d, yyyy • h:mm a')
                      .format(DateTime.parse(act['created_at']))
                  : 'Just now';
              return Padding(
                padding: const EdgeInsets.symmetric(vertical: 8.0),
                child: Row(
                  children: [
                    const Icon(LucideIcons.shieldCheck,
                        size: 16, color: AppColors.success),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        action,
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: isDark
                              ? Colors.grey.shade200
                              : AppColors.textPrimaryLight,
                        ),
                      ),
                    ),
                    Text(
                      timeStr,
                      style: TextStyle(
                        fontSize: 12,
                        color: isDark
                            ? Colors.grey.shade400
                            : Colors.grey.shade600,
                      ),
                    ),
                  ],
                ),
              );
            }).toList(),
          ),
        ],
      ),
    );
  }

  // ═══════════════════════════════════════════════════════════════════════════════
  // MODALS: OTP Password Change & Social Profile Dialog
  // ═══════════════════════════════════════════════════════════════════════════════
  void _showOtpPasswordModal() {
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => const _OtpPasswordModal(),
    );
  }

  void _showAddSocialProfileModal() {
    final urlCtrl = TextEditingController();
    final platforms = [
      'LinkedIn',
      'Twitter / X',
      'GitHub',
      'Instagram',
      'Facebook',
      'YouTube',
      'Portfolio / Website',
      'Other'
    ];
    String selectedPlatform = 'LinkedIn';
    String? modalError;

    showDialog(
      context: context,
      builder: (ctx) {
        return StatefulBuilder(builder: (ctx, setModalState) {
          return AlertDialog(
            title: const Text('Add Social Profile'),
            content: SizedBox(
              width: 400,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('Select Platform',
                      style: TextStyle(fontWeight: FontWeight.bold)),
                  const SizedBox(height: 6),
                  DropdownButtonFormField<String>(
                    value: selectedPlatform,
                    items: platforms.map((p) {
                      return DropdownMenuItem(value: p, child: Text(p));
                    }).toList(),
                    onChanged: (val) {
                      if (val != null) {
                        setModalState(() => selectedPlatform = val);
                      }
                    },
                    decoration:
                        const InputDecoration(border: OutlineInputBorder()),
                  ),
                  const SizedBox(height: 16),
                  const Text('Profile URL',
                      style: TextStyle(fontWeight: FontWeight.bold)),
                  const SizedBox(height: 6),
                  TextField(
                    controller: urlCtrl,
                    onChanged: (_) {
                      if (modalError != null) {
                        setModalState(() => modalError = null);
                      }
                    },
                    decoration: InputDecoration(
                      hintText: 'https://linkedin.com/in/username',
                      errorText: modalError,
                      border: const OutlineInputBorder(),
                    ),
                  ),
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text('Cancel'),
              ),
              ElevatedButton(
                onPressed: () async {
                  final input = urlCtrl.text.trim();
                  if (input.isEmpty) {
                    setModalState(
                        () => modalError = 'Profile URL cannot be empty.');
                    return;
                  }

                  final urlRegExp = RegExp(
                    r'^(https?:\/\/)?'
                    r'((([a-zA-Z0-9-]+\.)+[a-zA-Z]{2,})|localhost|'
                    r'(\d{1,3}\.\d{1,3}\.\d{1,3}\.\d{1,3}))'
                    r'(:\d+)?(\/[-a-zA-Z0-9@:%_\+.~#?&//=]*)?$',
                    caseSensitive: false,
                  );

                  if (!urlRegExp.hasMatch(input)) {
                    setModalState(() => modalError =
                        'Please enter a valid URL (e.g., https://linkedin.com/in/username)');
                    return;
                  }

                  try {
                    final authService = ref.read(authServiceProvider);
                    await authService.addSocialProfile(
                        selectedPlatform, input);
                    if (ctx.mounted) Navigator.pop(ctx);
                    _fetchSocialProfiles();
                  } catch (e) {
                    if (ctx.mounted) {
                      setModalState(() => modalError =
                          e.toString().replaceAll('Exception: ', ''));
                    }
                  }
                },
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.primary,
                  foregroundColor: Colors.white,
                ),
                child: const Text('Add Profile'),
              ),
            ],
          );
        });
      },
    );
  }

  Future<bool> _showUnsavedDialog() async {
    final result = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('You have unsaved changes'),
        content: const Text(
            'Are you sure you want to discard your profile edits?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Stay & Save'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: ElevatedButton.styleFrom(backgroundColor: Colors.red),
            child: const Text('Discard Changes'),
          ),
        ],
      ),
    );
    return result ?? false;
  }

  String _formatLastLogin(String? dateStr) {
    if (dateStr == null || dateStr.isEmpty) return 'Today, 3:34 PM';
    try {
      final dt = DateTime.parse(dateStr);
      return DateFormat('MMM d, yyyy • h:mm a').format(dt);
    } catch (_) {
      return dateStr;
    }
  }
}

// ═══════════════════════════════════════════════════════════════════════════════
// OTP PASSWORD CHANGE MODAL WIDGET
// ═══════════════════════════════════════════════════════════════════════════════
class _OtpPasswordModal extends ConsumerStatefulWidget {
  const _OtpPasswordModal();

  @override
  ConsumerState<_OtpPasswordModal> createState() => _OtpPasswordModalState();
}

class _OtpPasswordModalState extends ConsumerState<_OtpPasswordModal> {
  int _step = 1; // 1: Send OTP, 2: Verify OTP, 3: New Password
  bool _isLoading = false;
  String? _error;

  final _otpCtrl = TextEditingController();
  final _newPasswordCtrl = TextEditingController();
  final _confirmPasswordCtrl = TextEditingController();
  String? _tempToken;

  @override
  void dispose() {
    _otpCtrl.dispose();
    _newPasswordCtrl.dispose();
    _confirmPasswordCtrl.dispose();
    super.dispose();
  }

  Future<void> _sendOtp() async {
    setState(() {
      _isLoading = true;
      _error = null;
    });
    try {
      final authService = ref.read(authServiceProvider);
      await authService.initiateChangePasswordOtp();
      setState(() {
        _isLoading = false;
        _step = 2;
      });
    } catch (e) {
      setState(() {
        _isLoading = false;
        _error = e.toString().replaceAll('Exception: ', '');
      });
    }
  }

  Future<void> _verifyOtp() async {
    if (_otpCtrl.text.trim().length != 6) {
      setState(() => _error = 'Please enter a valid 6-digit OTP.');
      return;
    }
    setState(() {
      _isLoading = true;
      _error = null;
    });
    try {
      final authService = ref.read(authServiceProvider);
      final token =
          await authService.verifyChangePasswordOtp(_otpCtrl.text.trim());
      setState(() {
        _tempToken = token;
        _isLoading = false;
        _step = 3;
      });
    } catch (e) {
      setState(() {
        _isLoading = false;
        _error = e.toString().replaceAll('Exception: ', '');
      });
    }
  }

  Future<void> _submitNewPassword() async {
    if (_newPasswordCtrl.text.length < 8) {
      setState(() => _error = 'Password must be at least 8 characters.');
      return;
    }
    if (_newPasswordCtrl.text != _confirmPasswordCtrl.text) {
      setState(() => _error = 'Passwords do not match.');
      return;
    }
    setState(() {
      _isLoading = true;
      _error = null;
    });
    try {
      final authService = ref.read(authServiceProvider);
      await authService.resetPasswordWithOtp(
        _tempToken!,
        _newPasswordCtrl.text,
        _confirmPasswordCtrl.text,
      );
      if (mounted) {
        Navigator.pop(context);
        context.go('/login');
      }
    } catch (e) {
      setState(() {
        _isLoading = false;
        _error = e.toString().replaceAll('Exception: ', '');
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Change Password via OTP'),
      content: SizedBox(
        width: 400,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (_error != null)
              Container(
                margin: const EdgeInsets.only(bottom: 12),
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: Colors.red.shade50,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(_error!,
                    style: const TextStyle(color: Colors.red, fontSize: 13)),
              ),
            if (_step == 1) ...[
              const Text(
                  'We will send a 6-digit verification code to your registered email address.'),
              const SizedBox(height: 16),
            ] else if (_step == 2) ...[
              const Text('Enter the 6-digit OTP code sent to your email:'),
              const SizedBox(height: 12),
              TextField(
                controller: _otpCtrl,
                keyboardType: TextInputType.number,
                maxLength: 6,
                textAlign: TextAlign.center,
                style:
                    const TextStyle(fontSize: 20, letterSpacing: 6, fontWeight: FontWeight.bold),
                decoration: const InputDecoration(border: OutlineInputBorder()),
              ),
            ] else ...[
              TextField(
                controller: _newPasswordCtrl,
                obscureText: true,
                decoration: const InputDecoration(
                    labelText: 'New Password', border: OutlineInputBorder()),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _confirmPasswordCtrl,
                obscureText: true,
                decoration: const InputDecoration(
                    labelText: 'Confirm New Password',
                    border: OutlineInputBorder()),
              ),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        if (_step == 1)
          ElevatedButton(
            onPressed: _isLoading ? null : _sendOtp,
            style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.primary,
                foregroundColor: Colors.white),
            child: Text(_isLoading ? 'Sending...' : 'Send OTP'),
          )
        else if (_step == 2)
          ElevatedButton(
            onPressed: _isLoading ? null : _verifyOtp,
            style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.primary,
                foregroundColor: Colors.white),
            child: Text(_isLoading ? 'Verifying...' : 'Verify OTP'),
          )
        else
          ElevatedButton(
            onPressed: _isLoading ? null : _submitNewPassword,
            style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.primary,
                foregroundColor: Colors.white),
            child: Text(_isLoading ? 'Updating...' : 'Update Password'),
          ),
      ],
    );
  }
}
