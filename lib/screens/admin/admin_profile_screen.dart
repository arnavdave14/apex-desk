import 'dart:io';
import 'dart:typed_data';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:font_awesome_flutter/font_awesome_flutter.dart';
import 'package:file_picker/file_picker.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../models/user_model.dart';
import '../../providers/auth_provider.dart';
import '../../providers/employees_provider.dart';
import '../../widgets/dialogs/employee_profile_modal.dart';

class AdminProfileScreen extends ConsumerStatefulWidget {
  const AdminProfileScreen({super.key});

  @override
  ConsumerState<AdminProfileScreen> createState() => _AdminProfileScreenState();
}

class _AdminProfileScreenState extends ConsumerState<AdminProfileScreen> {
  static const _kAccent = Color(0xFF6366F1);

  bool _isSaving = false;
  bool _isEditingPersonal = false;
  bool _isEditingProfessional = false;
  bool _isEditingSocial = false;
  bool _isUploadingPhoto = false;

  // Personal Info Controllers
  late TextEditingController _fullNameCtrl;
  late TextEditingController _emailCtrl;
  late TextEditingController _phoneCtrl;
  late TextEditingController _dobCtrl;
  late TextEditingController _aboutCtrl;

  // Professional Info Controllers
  late TextEditingController _designationCtrl;
  late TextEditingController _departmentCtrl;
  late TextEditingController _employeeIdCtrl;
  late TextEditingController _joiningDateCtrl;
  late TextEditingController _educationCtrl;
  late TextEditingController _experienceCtrl;
  late TextEditingController _newSkillCtrl;

  // Social Links Controllers
  late TextEditingController _socialLinkedinCtrl;
  late TextEditingController _socialGithubCtrl;
  late TextEditingController _socialInstagramCtrl;

  // State values
  String? _profileImageUrl;
  int _maxConcurrentSessions = 2;
  int _activeSessionsCount = 1;
  String _lastLoginAt = 'Just now';
  bool _requireOtpLogin = true;
  List<String> _skillsList = [];

  @override
  void initState() {
    super.initState();
    _fullNameCtrl = TextEditingController();
    _emailCtrl = TextEditingController();
    _phoneCtrl = TextEditingController();
    _dobCtrl = TextEditingController();
    _aboutCtrl = TextEditingController();

    _designationCtrl = TextEditingController();
    _departmentCtrl = TextEditingController();
    _employeeIdCtrl = TextEditingController();
    _joiningDateCtrl = TextEditingController();
    _educationCtrl = TextEditingController();
    _experienceCtrl = TextEditingController();
    _newSkillCtrl = TextEditingController();

    _socialLinkedinCtrl = TextEditingController();
    _socialGithubCtrl = TextEditingController();
    _socialInstagramCtrl = TextEditingController();

    _fullNameCtrl.addListener(() {
      final nameText = _fullNameCtrl.text.trim();
      if (nameText.isNotEmpty) {
        final current = ref.read(currentUserProvider).asData?.value;
        if (current == null || current.name != nameText) {
          final updated = (current ?? UserModel(uid: 'admin_1', email: _emailCtrl.text.trim(), name: nameText, role: 'ADMIN')).copyWith(
            name: nameText,
          );
          ref.read(currentUserProvider.notifier).updateUserLocally(updated);
        }
      }
    });

    WidgetsBinding.instance.addPostFrameCallback((_) {
      _loadProfileData();
    });
  }

  @override
  void dispose() {
    _fullNameCtrl.dispose();
    _emailCtrl.dispose();
    _phoneCtrl.dispose();
    _dobCtrl.dispose();
    _aboutCtrl.dispose();

    _designationCtrl.dispose();
    _departmentCtrl.dispose();
    _employeeIdCtrl.dispose();
    _joiningDateCtrl.dispose();
    _educationCtrl.dispose();
    _experienceCtrl.dispose();
    _newSkillCtrl.dispose();

    _socialLinkedinCtrl.dispose();
    _socialGithubCtrl.dispose();
    _socialInstagramCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadProfileData() async {
    final authService = ref.read(authServiceProvider);

    try {
      final user = await ref.read(currentUserProvider.notifier).fetchCurrentUser(silent: true);
      final profileData = await authService.getAdminProfile();

      if (mounted) {
        setState(() {
          _fullNameCtrl.text = profileData['full_name'] ?? user?.name ?? 'Admin User';
          _emailCtrl.text = profileData['email'] ?? user?.email ?? '';
          _phoneCtrl.text = profileData['phone'] ?? user?.phone ?? '';
          _dobCtrl.text = profileData['dob'] ?? user?.dob ?? '';
          _aboutCtrl.text = profileData['about'] ?? user?.about ?? '';

          _designationCtrl.text = profileData['designation'] ?? user?.designation ?? 'Super Administrator';
          _departmentCtrl.text = profileData['department'] ?? user?.department ?? 'Executive Management';
          _employeeIdCtrl.text = profileData['employee_id'] ?? user?.employeeId ?? 'ADM-001';
          _joiningDateCtrl.text = profileData['joining_date'] ?? user?.joiningDate ?? 'Jan 15, 2023';
          _educationCtrl.text = profileData['education'] ?? user?.education ?? 'M.S. Computer Science';
          _experienceCtrl.text = profileData['experience'] ?? user?.experience ?? '8+ Years';

          _socialLinkedinCtrl.text = profileData['social_linkedin'] ?? user?.socialLinkedin ?? '';
          _socialGithubCtrl.text = profileData['social_github'] ?? user?.socialGithub ?? '';
          _socialInstagramCtrl.text = profileData['social_instagram'] ?? user?.socialInstagram ?? '';

          _profileImageUrl = profileData['profile_image_url'] ?? user?.profileImageUrl;
          _maxConcurrentSessions = profileData['max_concurrent_sessions'] ?? user?.maxConcurrentSessions ?? 2;
          _activeSessionsCount = profileData['active_sessions_count'] ?? 1;
          _lastLoginAt = profileData['last_login_at'] ?? 'Just now';
          _requireOtpLogin = profileData['require_otp_login'] ?? user?.requireOtpLogin ?? true;

          // Skills
          final rawSkills = profileData['skills'] ?? user?.skills;
          if (rawSkills is List) {
            _skillsList = rawSkills.map((e) => e.toString()).toList();
          } else if (rawSkills is String && rawSkills.trim().isNotEmpty) {
            _skillsList = rawSkills.split(',').map((e) => e.trim()).where((e) => e.isNotEmpty).toList();
          } else {
            _skillsList = ['Management', 'Strategy', 'FastAPI', 'Flutter', 'PostgreSQL'];
          }
          // Sync Riverpod state so header greeting and navbar display updated name instantly
          final nameText = _fullNameCtrl.text.trim();
          if (nameText.isNotEmpty) {
            final currentUser = ref.read(currentUserProvider).asData?.value;
            final updatedUser = (currentUser ?? UserModel(uid: 'admin_1', email: _emailCtrl.text.trim(), name: nameText, role: 'ADMIN')).copyWith(
              name: nameText,
              email: _emailCtrl.text.trim(),
              phone: _phoneCtrl.text.trim(),
              profileImageUrl: _profileImageUrl,
            );
            ref.read(currentUserProvider.notifier).updateUserLocally(updatedUser);
          }
        });
      }
    } catch (e) {
      debugPrint("Error loading admin profile: $e");
    }
  }

  Future<void> _saveProfileChanges({String? successMsg}) async {
    if (_fullNameCtrl.text.trim().isEmpty || _emailCtrl.text.trim().isEmpty) {
      _showSnackBar('Name and Email cannot be empty.', isError: true);
      return;
    }

    setState(() => _isSaving = true);
    try {
      final authService = ref.read(authServiceProvider);
      await authService.updateAdminProfile(
        fullName: _fullNameCtrl.text.trim(),
        email: _emailCtrl.text.trim(),
        phone: _phoneCtrl.text.trim(),
        profileImageUrl: _profileImageUrl,
        designation: _designationCtrl.text.trim(),
        department: _departmentCtrl.text.trim(),
        employeeId: _employeeIdCtrl.text.trim(),
        dob: _dobCtrl.text.trim(),
        about: _aboutCtrl.text.trim(),
        joiningDate: _joiningDateCtrl.text.trim(),
        education: _educationCtrl.text.trim(),
        experience: _experienceCtrl.text.trim(),
        skills: _skillsList,
        requireOtpLogin: _requireOtpLogin,
        socialLinkedin: _socialLinkedinCtrl.text.trim(),
        socialGithub: _socialGithubCtrl.text.trim(),
        socialInstagram: _socialInstagramCtrl.text.trim(),
      );

      // Instantly update Riverpod currentUserProvider state locally
      final nameText = _fullNameCtrl.text.trim();
      final currentUser = ref.read(currentUserProvider).asData?.value;
      final updatedUser = (currentUser ?? UserModel(uid: 'admin_1', email: _emailCtrl.text.trim(), name: nameText, role: 'ADMIN')).copyWith(
        name: nameText,
        email: _emailCtrl.text.trim(),
        phone: _phoneCtrl.text.trim(),
        profileImageUrl: _profileImageUrl,
      );
      ref.read(currentUserProvider.notifier).updateUserLocally(updatedUser);

      // Refresh global app state so navbar & profile header update immediately from backend
      await ref.read(currentUserProvider.notifier).fetchCurrentUser();

      setState(() {
        _isEditingPersonal = false;
        _isEditingProfessional = false;
        _isEditingSocial = false;
        _isSaving = false;
      });

      _showSnackBar(successMsg ?? 'Profile updated successfully!');
    } catch (e) {
      setState(() => _isSaving = false);
      _showSnackBar(e.toString().replaceAll('Exception: ', ''), isError: true);
    }
  }

  Future<void> _pickAndUploadPhoto() async {
    try {
      final result = await FilePicker.pickFiles(
        type: FileType.custom,
        allowedExtensions: ['jpg', 'jpeg', 'png', 'gif', 'webp', 'bmp'],
        withData: true,
      );
      if (result != null && result.files.isNotEmpty) {
        final file = result.files.single;
        setState(() => _isUploadingPhoto = true);

        Uint8List? fileBytes = file.bytes;
        if (fileBytes == null || fileBytes.isEmpty) {
          if (file.path != null && file.path!.isNotEmpty) {
            fileBytes = await File(file.path!).readAsBytes();
          }
        }

        final authService = ref.read(authServiceProvider);
        final uploadedUrl = await authService.uploadAdminProfileImage(
          bytes: fileBytes,
          filePath: file.path,
          filename: file.name,
        );

        if (uploadedUrl != null && uploadedUrl.isNotEmpty) {
          setState(() {
            _profileImageUrl = uploadedUrl;
            _isUploadingPhoto = false;
          });

          // Sync Riverpod state immediately for top navbar avatar
          final current = ref.read(currentUserProvider).asData?.value;
          final updatedUser = (current ?? UserModel(uid: 'admin_1', email: _emailCtrl.text.trim(), name: _fullNameCtrl.text.trim(), role: 'ADMIN')).copyWith(
            profileImageUrl: uploadedUrl,
          );
          ref.read(currentUserProvider.notifier).updateUserLocally(updatedUser);

          // Save profile so it's permanently stored in PostgreSQL / DB
          await _saveProfileChanges(successMsg: 'Profile photo updated successfully!');
        } else {
          setState(() => _isUploadingPhoto = false);
          _showSnackBar('Could not upload profile photo.', isError: true);
        }
      }
    } catch (e) {
      setState(() => _isUploadingPhoto = false);
      _showSnackBar('Photo upload failed: ${e.toString().replaceAll('Exception: ', '')}', isError: true);
    }
  }

  void _addSkillChip() {
    final text = _newSkillCtrl.text.trim();
    if (text.isEmpty) return;
    if (_skillsList.any((s) => s.toLowerCase() == text.toLowerCase())) {
      _showSnackBar('Skill already exists.', isError: true);
      return;
    }
    setState(() {
      _skillsList.add(text);
      _newSkillCtrl.clear();
    });
  }

  void _removeSkillChip(String skill) {
    setState(() {
      _skillsList.remove(skill);
    });
  }

  Future<void> _updateConcurrentSessions(int newLimit) async {
    try {
      await ref.read(authServiceProvider).updateConcurrentSessions(newLimit);
      setState(() => _maxConcurrentSessions = newLimit);
      _showSnackBar('Maximum concurrent sessions set to $newLimit.');
    } catch (e) {
      _showSnackBar(e.toString().replaceAll('Exception: ', ''), isError: true);
    }
  }

  Future<void> _toggleOtpLoginSetting(bool value) async {
    setState(() => _requireOtpLogin = value);
    await _saveProfileChanges(
      successMsg: value ? 'Login OTP Verification Enabled' : 'Login OTP Verification Disabled',
    );
  }

  Future<void> _selectDob() async {
    if (!_isEditingPersonal) return;
    DateTime initialDate = DateTime(1995, 1, 1);
    final rawText = _dobCtrl.text.trim();
    if (rawText.isNotEmpty) {
      try {
        initialDate = DateFormat('d MMM yyyy').parse(rawText);
      } catch (_) {
        final parsed = DateTime.tryParse(rawText);
        if (parsed != null) initialDate = parsed;
      }
    }
    if (initialDate.isAfter(DateTime.now())) {
      initialDate = DateTime.now();
    }

    final picked = await showDatePicker(
      context: context,
      initialDate: initialDate,
      firstDate: DateTime(1940),
      lastDate: DateTime.now(),
    );

    if (picked != null) {
      setState(() {
        _dobCtrl.text = DateFormat('d MMM yyyy').format(picked);
      });
    }
  }

  Future<void> _selectJoiningDate() async {
    if (!_isEditingProfessional) return;
    DateTime initialDate = DateTime.now();
    final rawText = _joiningDateCtrl.text.trim();
    if (rawText.isNotEmpty) {
      try {
        initialDate = DateFormat('d MMM yyyy').parse(rawText);
      } catch (_) {
        final parsed = DateTime.tryParse(rawText);
        if (parsed != null) initialDate = parsed;
      }
    }

    final picked = await showDatePicker(
      context: context,
      initialDate: initialDate,
      firstDate: DateTime(2000),
      lastDate: DateTime(2035),
    );

    if (picked != null) {
      setState(() {
        _joiningDateCtrl.text = DateFormat('d MMM yyyy').format(picked);
      });
    }
  }

  Future<void> _revokeOtherSessions() async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Sign out other sessions?'),
        content: const Text(
          'This will revoke all active logins for your admin account on other devices. Current session will remain active.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFFEF4444)),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Sign Out Others', style: TextStyle(color: Colors.white)),
          ),
        ],
      ),
    );

    if (confirm == true) {
      try {
        final count = await ref.read(authServiceProvider).revokeOtherAdminSessions();
        setState(() => _activeSessionsCount = 1);
        _showSnackBar('Successfully signed out $count other session(s).');
      } catch (e) {
        _showSnackBar(e.toString().replaceAll('Exception: ', ''), isError: true);
      }
    }
  }

  void _openChangePasswordDialog() {
    showDialog(
      context: context,
      builder: (context) => _ChangePasswordModal(
        onSuccess: () => _showSnackBar('Password changed successfully. Other sessions revoked.'),
      ),
    );
  }

  void _downloadMyData() {
    final user = ref.read(currentUserProvider).asData?.value;
    final exportMap = {
      "account": {
        "full_name": _fullNameCtrl.text,
        "email": _emailCtrl.text,
        "phone": _phoneCtrl.text,
        "role": user?.role ?? "ADMIN",
        "employee_id": _employeeIdCtrl.text,
        "last_login": _lastLoginAt,
      },
      "personal": {
        "dob": _dobCtrl.text,
        "about": _aboutCtrl.text,
      },
      "professional": {
        "designation": _designationCtrl.text,
        "department": _departmentCtrl.text,
        "joining_date": _joiningDateCtrl.text,
        "education": _educationCtrl.text,
        "experience": _experienceCtrl.text,
        "skills": _skillsList,
      },
      "social": {
        "linkedin": _socialLinkedinCtrl.text,
        "github": _socialGithubCtrl.text,
        "instagram": _socialInstagramCtrl.text,
      },
      "exported_at": DateTime.now().toIso8601String(),
    };

    final jsonStr = const JsonEncoder.withIndent('  ').convert(exportMap);
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Row(
          children: [
            Icon(LucideIcons.download, color: _kAccent),
            SizedBox(width: 8),
            Text('My Account Data Export'),
          ],
        ),
        content: SizedBox(
          width: 500,
          height: 300,
          child: SelectableText(
            jsonStr,
            style: const TextStyle(fontFamily: 'monospace', fontSize: 12),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Close'),
          ),
          ElevatedButton.icon(
            style: ElevatedButton.styleFrom(backgroundColor: _kAccent),
            onPressed: () {
              Navigator.pop(ctx);
              _showSnackBar('Account data copied / exported successfully!');
            },
            icon: const Icon(LucideIcons.check, size: 16, color: Colors.white),
            label: const Text('Copy Data', style: TextStyle(color: Colors.white)),
          ),
        ],
      ),
    );
  }

  void _openManageSessionsModal() {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Row(
          children: [
            Icon(LucideIcons.shieldCheck, color: _kAccent),
            SizedBox(width: 8),
            Text('Active Sessions Manager'),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            ListTile(
              leading: const Icon(LucideIcons.laptop, color: Color(0xFF10B981)),
              title: const Text('Current Windows Desktop Session'),
              subtitle: Text('IP: 127.0.0.1 • Last Active: $_lastLoginAt'),
              trailing: const Chip(
                label: Text('Current Device', style: TextStyle(fontSize: 10, color: Colors.white)),
                backgroundColor: Color(0xFF10B981),
              ),
            ),
            const SizedBox(height: 8),
            Text(
              'Max allowed concurrent sessions: $_maxConcurrentSessions',
              style: const TextStyle(fontSize: 13, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 4),
            Text(
              'Active session count: $_activeSessionsCount',
              style: const TextStyle(fontSize: 12, color: Colors.grey),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Close'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFFEF4444)),
            onPressed: () {
              Navigator.pop(ctx);
              _revokeOtherSessions();
            },
            child: const Text('Sign Out Other Devices', style: TextStyle(color: Colors.white)),
          ),
        ],
      ),
    );
  }

  void _openTwoStepGuideModal() {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Row(
          children: [
            Icon(LucideIcons.lock, color: _kAccent),
            SizedBox(width: 8),
            Text('Two-Step Login Verification Guide'),
          ],
        ),
        content: SizedBox(
          width: 480,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'How OTP Verification Works:',
                style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
              ),
              SizedBox(height: 8),
              Text(
                '1. When Login Verification is ON, after entering your password, a 6-digit One-Time Password (OTP) will be dispatched to your registered email.\n\n'
                '2. When Login Verification is OFF, you can sign in directly with your password without an OTP step.\n\n'
                '3. The setting is stored securely in PostgreSQL and enforced on every login attempt.',
                style: TextStyle(fontSize: 13, height: 1.4),
              ),
            ],
          ),
        ),
        actions: [
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: _kAccent),
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Got It', style: TextStyle(color: Colors.white)),
          ),
        ],
      ),
    );
  }

  Future<void> _launchExternalUrl(String? urlStr) async {
    if (urlStr == null || urlStr.trim().isEmpty) return;
    var raw = urlStr.trim();
    if (!raw.startsWith('http://') && !raw.startsWith('https://')) {
      raw = 'https://$raw';
    }
    final uri = Uri.tryParse(raw);
    if (uri != null && await canLaunchUrl(uri)) {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    } else {
      _showSnackBar('Invalid URL format', isError: true);
    }
  }

  void _showSnackBar(String msg, {bool isError = false}) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(msg),
        backgroundColor:
            isError ? const Color(0xFFEF4444) : const Color(0xFF10B981),
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      ),
    );
  }

  Color _getUserAvatarColor(String name) {
    final colors = [
      const Color(0xFF6366F1),
      const Color(0xFF8B5CF6),
      const Color(0xFFEC4899),
      const Color(0xFF10B981),
      const Color(0xFFF59E0B),
      const Color(0xFF3B82F6),
      const Color(0xFF06B6D4),
    ];
    if (name.isEmpty) return colors[0];
    return colors[name.codeUnits.reduce((a, b) => a + b) % colors.length];
  }  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final currentUser = ref.watch(currentUserProvider).asData?.value;
    final employees = ref.watch(employeesProvider);

    final bgCard = isDark ? const Color(0xFF1E293B) : Colors.white;
    final borderCol = isDark ? const Color(0xFF334155) : const Color(0xFFE2E8F0);
    final textPrimary = isDark ? Colors.white : const Color(0xFF0F172A);
    final textSecondary = isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B);

    final fullName = _fullNameCtrl.text.isNotEmpty
        ? _fullNameCtrl.text
        : (currentUser?.name ?? 'Admin');
    final avatarInitial = currentUser?.initial ??
        (fullName.isNotEmpty ? fullName[0].toUpperCase() : 'A');
    final avatarColor = _getUserAvatarColor(fullName);
    final effectiveProfileImage = _profileImageUrl ?? currentUser?.profileImageUrl;

    final isDesktop = MediaQuery.of(context).size.width >= 950;

    return Scaffold(
      backgroundColor: isDark ? const Color(0xFF0F172A) : const Color(0xFFF8FAFC),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(24.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // ==================================================
            // 1. PROFILE HEADER / IDENTITY CARD
            // ==================================================
            _buildHeaderCard(
              isDark: isDark,
              bgCard: bgCard,
              borderCol: borderCol,
              textPrimary: textPrimary,
              textSecondary: textSecondary,
              fullName: fullName,
              avatarInitial: avatarInitial,
              avatarColor: avatarColor,
              effectiveProfileImage: effectiveProfileImage,
            ),
            const SizedBox(height: 24),

            // ==================================================
            // 2. MAIN LAYOUT (2-COLUMN DESKTOP / STACKED MOBILE)
            // ==================================================
            if (isDesktop)
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // LEFT COLUMN (60% Width)
                  Expanded(
                    flex: 6,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        _buildPersonalInformationCard(isDark, bgCard, borderCol, textPrimary, textSecondary),
                        const SizedBox(height: 20),
                        _buildProfessionalInformationCard(isDark, bgCard, borderCol, textPrimary, textSecondary),
                        const SizedBox(height: 20),
                        _buildSocialProfilesCard(isDark, bgCard, borderCol, textPrimary, textSecondary),
                      ],
                    ),
                  ),
                  const SizedBox(width: 24),

                  // RIGHT COLUMN (40% Width)
                  Expanded(
                    flex: 4,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        _buildSecurityCard(isDark, bgCard, borderCol, textPrimary, textSecondary),
                        const SizedBox(height: 20),
                        _buildQuickSocialLaunchCard(isDark, bgCard, borderCol, textPrimary, textSecondary),
                        const SizedBox(height: 20),
                        _buildAdminAccessLevelCard(isDark, bgCard, borderCol, textPrimary, textSecondary),
                        const SizedBox(height: 20),
                        _buildQuickActionsCard(isDark, bgCard, borderCol, textPrimary, textSecondary),
                      ],
                    ),
                  ),
                ],
              )
            else
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _buildPersonalInformationCard(isDark, bgCard, borderCol, textPrimary, textSecondary),
                  const SizedBox(height: 20),
                  _buildProfessionalInformationCard(isDark, bgCard, borderCol, textPrimary, textSecondary),
                  const SizedBox(height: 20),
                  _buildSocialProfilesCard(isDark, bgCard, borderCol, textPrimary, textSecondary),
                  const SizedBox(height: 20),
                  _buildSecurityCard(isDark, bgCard, borderCol, textPrimary, textSecondary),
                  const SizedBox(height: 20),
                  _buildQuickSocialLaunchCard(isDark, bgCard, borderCol, textPrimary, textSecondary),
                  const SizedBox(height: 20),
                  _buildAdminAccessLevelCard(isDark, bgCard, borderCol, textPrimary, textSecondary),
                  const SizedBox(height: 20),
                  _buildQuickActionsCard(isDark, bgCard, borderCol, textPrimary, textSecondary),
                ],
              ),

            const SizedBox(height: 24),

            // ==================================================
            // 3. TEAM DIRECTORY (FULL WIDTH SECTION)
            // ==================================================
            _buildTeamDirectoryCard(isDark, bgCard, borderCol, textPrimary, textSecondary, employees),
          ],
        ),
      ),
    );
  }

  Widget _buildHeaderCard({
    required bool isDark,
    required Color bgCard,
    required Color borderCol,
    required Color textPrimary,
    required Color textSecondary,
    required String fullName,
    required String avatarInitial,
    required Color avatarColor,
    required String? effectiveProfileImage,
  }) {
    return Container(
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        color: bgCard,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: borderCol),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: isDark ? 0.3 : 0.04),
            blurRadius: 16,
            offset: const Offset(0, 4),
          )
        ],
      ),
      child: Column(
        children: [
          Row(
            children: [
              // Dual-ring Avatar & Edit Icon Overlay
              Stack(
                children: [
                  Container(
                    padding: const EdgeInsets.all(4),
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: _kAccent.withValues(alpha: 0.25),
                        width: 2.5,
                      ),
                    ),
                    child: Container(
                      padding: const EdgeInsets.all(3),
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: _kAccent.withValues(alpha: 0.6),
                          width: 1.5,
                        ),
                      ),
                      child: ClipOval(
                        child: SizedBox(
                          width: 80,
                          height: 80,
                          child: (effectiveProfileImage != null && effectiveProfileImage.isNotEmpty)
                              ? Image.network(
                                  effectiveProfileImage,
                                  fit: BoxFit.cover,
                                  errorBuilder: (context, error, stackTrace) => Container(
                                    color: avatarColor,
                                    alignment: Alignment.center,
                                    child: Text(
                                      avatarInitial,
                                      style: const TextStyle(
                                        color: Colors.white,
                                        fontSize: 32,
                                        fontWeight: FontWeight.bold,
                                      ),
                                    ),
                                  ),
                                )
                              : Container(
                                  color: avatarColor,
                                  alignment: Alignment.center,
                                  child: Text(
                                    avatarInitial,
                                    style: const TextStyle(
                                      color: Colors.white,
                                      fontSize: 32,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                ),
                        ),
                      ),
                    ),
                  ),
                  Positioned(
                    bottom: 2,
                    right: 2,
                    child: InkWell(
                      onTap: _isUploadingPhoto ? null : _pickAndUploadPhoto,
                      borderRadius: BorderRadius.circular(20),
                      child: Container(
                        padding: const EdgeInsets.all(7),
                        decoration: BoxDecoration(
                          color: _kAccent,
                          shape: BoxShape.circle,
                          boxShadow: [
                            BoxShadow(
                              color: Colors.black.withValues(alpha: 0.2),
                              blurRadius: 4,
                              offset: const Offset(0, 2),
                            ),
                          ],
                        ),
                        child: _isUploadingPhoto
                            ? const SizedBox(
                                width: 14,
                                height: 14,
                                child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                              )
                            : const Icon(LucideIcons.camera, size: 14, color: Colors.white),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(width: 20),

              // User Title & Status Information
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Text(
                          fullName,
                          style: TextStyle(
                            fontSize: 22,
                            fontWeight: FontWeight.bold,
                            color: textPrimary,
                          ),
                        ),
                        const SizedBox(width: 10),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
                          decoration: BoxDecoration(
                            color: const Color(0xFF10B981).withValues(alpha: 0.15),
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(color: const Color(0xFF10B981).withValues(alpha: 0.3)),
                          ),
                          child: const Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              CircleAvatar(radius: 3, backgroundColor: Color(0xFF10B981)),
                              SizedBox(width: 6),
                              Text(
                                'Active',
                                style: TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.bold,
                                  color: Color(0xFF10B981),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),

                    Text(
                      _designationCtrl.text.isNotEmpty ? _designationCtrl.text : 'Super Administrator',
                      style: const TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                        color: _kAccent,
                      ),
                    ),
                    const SizedBox(height: 6),

                    Row(
                      children: [
                        Icon(LucideIcons.mail, size: 14, color: textSecondary),
                        const SizedBox(width: 6),
                        Text(_emailCtrl.text, style: TextStyle(fontSize: 13, color: textSecondary)),
                        const SizedBox(width: 16),
                        Icon(LucideIcons.clock, size: 14, color: textSecondary),
                        const SizedBox(width: 6),
                        Text('Last Login: $_lastLoginAt', style: TextStyle(fontSize: 13, color: textSecondary)),
                      ],
                    ),
                  ],
                ),
              ),

              // Global Save Changes Button
              if (_isEditingPersonal || _isEditingProfessional || _isEditingSocial)
                ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: _kAccent,
                    padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                  ),
                  onPressed: _isSaving ? null : () => _saveProfileChanges(),
                  icon: _isSaving
                      ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                      : const Icon(LucideIcons.save, size: 16, color: Colors.white),
                  label: Text(_isSaving ? 'Saving...' : 'Save All Changes', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
                ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildPersonalInformationCard(
    bool isDark,
    Color bgCard,
    Color borderCol,
    Color textPrimary,
    Color textSecondary,
  ) {
    return _buildCardContainer(
      isDark: isDark,
      bgCard: bgCard,
      borderCol: borderCol,
      title: 'Personal Information',
      icon: LucideIcons.userCheck,
      action: TextButton.icon(
        onPressed: () {
          if (_isEditingPersonal) {
            _saveProfileChanges();
          } else {
            setState(() => _isEditingPersonal = true);
          }
        },
        icon: Icon(_isEditingPersonal ? LucideIcons.check : LucideIcons.pencil, size: 14, color: _kAccent),
        label: Text(_isEditingPersonal ? 'Save' : 'Edit', style: const TextStyle(color: _kAccent, fontWeight: FontWeight.bold)),
      ),
      child: Column(
        children: [
          Row(
            children: [
              Expanded(
                child: _buildFormField(
                  'Full Name',
                  _fullNameCtrl,
                  enabled: _isEditingPersonal,
                  textPrimary: textPrimary,
                  textSecondary: textSecondary,
                  borderCol: borderCol,
                ),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: _buildFormField(
                  'Email Address',
                  _emailCtrl,
                  enabled: _isEditingPersonal,
                  textPrimary: textPrimary,
                  textSecondary: textSecondary,
                  borderCol: borderCol,
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(
                child: _buildFormField(
                  'Mobile Number',
                  _phoneCtrl,
                  enabled: _isEditingPersonal,
                  textPrimary: textPrimary,
                  textSecondary: textSecondary,
                  borderCol: borderCol,
                ),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: _buildFormField(
                  'Date of Birth',
                  _dobCtrl,
                  enabled: _isEditingPersonal,
                  readOnly: true,
                  onTap: _selectDob,
                  hint: 'e.g. 15 Aug 1992',
                  textPrimary: textPrimary,
                  textSecondary: textSecondary,
                  borderCol: borderCol,
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          _buildDescriptionField(
            'About / Description',
            _aboutCtrl,
            enabled: _isEditingPersonal,
            hint: 'Brief description about yourself...',
            textPrimary: textPrimary,
            textSecondary: textSecondary,
            borderCol: borderCol,
          ),
        ],
      ),
    );
  }

  Widget _buildProfessionalInformationCard(
    bool isDark,
    Color bgCard,
    Color borderCol,
    Color textPrimary,
    Color textSecondary,
  ) {
    return _buildCardContainer(
      isDark: isDark,
      bgCard: bgCard,
      borderCol: borderCol,
      title: 'Professional Information',
      icon: LucideIcons.briefcase,
      action: TextButton.icon(
        onPressed: () {
          if (_isEditingProfessional) {
            _saveProfileChanges();
          } else {
            setState(() => _isEditingProfessional = true);
          }
        },
        icon: Icon(_isEditingProfessional ? LucideIcons.check : LucideIcons.pencil, size: 14, color: _kAccent),
        label: Text(_isEditingProfessional ? 'Save' : 'Edit', style: const TextStyle(color: _kAccent, fontWeight: FontWeight.bold)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: _buildFormField(
                  'Designation',
                  _designationCtrl,
                  enabled: _isEditingProfessional,
                  textPrimary: textPrimary,
                  textSecondary: textSecondary,
                  borderCol: borderCol,
                ),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: _buildDropdownField(
                  label: 'Department',
                  controller: _departmentCtrl,
                  options: ['Engineering', 'IT', 'HR', 'Finance', 'Sales', 'Marketing', 'Operations', 'Other'],
                  enabled: _isEditingProfessional,
                  textPrimary: textPrimary,
                  textSecondary: textSecondary,
                  borderCol: borderCol,
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(
                child: _buildFormField(
                  'Employee ID',
                  _employeeIdCtrl,
                  enabled: false,
                  textPrimary: textPrimary,
                  textSecondary: textSecondary,
                  borderCol: borderCol,
                ),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: _buildFormField(
                  'Joining Date',
                  _joiningDateCtrl,
                  enabled: _isEditingProfessional,
                  readOnly: true,
                  onTap: _selectJoiningDate,
                  hint: 'e.g. 15 Aug 2026',
                  textPrimary: textPrimary,
                  textSecondary: textSecondary,
                  borderCol: borderCol,
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(
                child: _buildDropdownField(
                  label: 'Education',
                  controller: _educationCtrl,
                  options: ['10th', '12th', 'Diploma', 'B.Tech / B.E.', 'BCA / MCA', 'M.Tech', 'MBA', 'Other'],
                  enabled: _isEditingProfessional,
                  textPrimary: textPrimary,
                  textSecondary: textSecondary,
                  borderCol: borderCol,
                ),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: _buildDropdownField(
                  label: 'Experience',
                  controller: _experienceCtrl,
                  options: ['Fresher', '0–1 Years', '1–3 Years', '3–5 Years', '5–10 Years', '10+ Years'],
                  enabled: _isEditingProfessional,
                  textPrimary: textPrimary,
                  textSecondary: textSecondary,
                  borderCol: borderCol,
                ),
              ),
            ],
          ),
          const SizedBox(height: 20),

          // SKILLS CHIP EDITOR SECTION
          Text('Skills & Expertise', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: textSecondary)),
          const SizedBox(height: 8),

          // Add Skill Input Row
          Row(
            children: [
              Expanded(
                child: Focus(
                  child: Builder(
                    builder: (fCtx) {
                      final isFocused = Focus.of(fCtx).hasFocus;
                      return AnimatedContainer(
                        duration: const Duration(milliseconds: 150),
                        height: 44,
                        decoration: BoxDecoration(
                          color: isDark ? const Color(0xFF1E293B) : const Color(0xFFF8FAFC),
                          borderRadius: BorderRadius.circular(22),
                          border: Border.all(
                            color: isFocused ? _kAccent : borderCol,
                            width: isFocused ? 1.5 : 1,
                          ),
                        ),
                        padding: const EdgeInsets.symmetric(horizontal: 16),
                        alignment: Alignment.center,
                        child: TextField(
                          controller: _newSkillCtrl,
                          textAlignVertical: TextAlignVertical.center,
                          onSubmitted: (_) => _addSkillChip(),
                          style: TextStyle(fontSize: 13, color: textPrimary, fontWeight: FontWeight.w500),
                          decoration: InputDecoration(
                            hintText: 'Add a skill and press Enter...',
                            hintStyle: TextStyle(fontSize: 12.5, color: textSecondary.withValues(alpha: 0.5)),
                            border: InputBorder.none,
                            enabledBorder: InputBorder.none,
                            focusedBorder: InputBorder.none,
                            disabledBorder: InputBorder.none,
                            errorBorder: InputBorder.none,
                            focusedErrorBorder: InputBorder.none,
                            fillColor: Colors.transparent,
                            filled: false,
                            isDense: true,
                            contentPadding: EdgeInsets.zero,
                          ),
                        ),
                      );
                    },
                  ),
                ),
              ),
              const SizedBox(width: 10),
              ElevatedButton(
                style: ElevatedButton.styleFrom(
                  backgroundColor: _kAccent,
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
                ),
                onPressed: _addSkillChip,
                child: const Icon(LucideIcons.plus, size: 16, color: Colors.white),
              ),
            ],
          ),
          const SizedBox(height: 12),

          // Chips Container
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: _skillsList.map((skill) {
              return AnimatedContainer(
                duration: const Duration(milliseconds: 200),
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                decoration: BoxDecoration(
                  color: _kAccent.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: _kAccent.withValues(alpha: 0.3)),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      skill,
                      style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: _kAccent),
                    ),
                    const SizedBox(width: 6),
                    InkWell(
                      onTap: () => _removeSkillChip(skill),
                      borderRadius: BorderRadius.circular(10),
                      child: const Icon(LucideIcons.x, size: 14, color: _kAccent),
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

  Widget _buildSocialProfilesCard(
    bool isDark,
    Color bgCard,
    Color borderCol,
    Color textPrimary,
    Color textSecondary,
  ) {
    return _buildCardContainer(
      isDark: isDark,
      bgCard: bgCard,
      borderCol: borderCol,
      title: 'Social Profiles',
      icon: LucideIcons.link,
      action: TextButton.icon(
        onPressed: () {
          if (_isEditingSocial) {
            _saveProfileChanges();
          } else {
            setState(() => _isEditingSocial = true);
          }
        },
        icon: Icon(_isEditingSocial ? LucideIcons.check : LucideIcons.pencil, size: 14, color: _kAccent),
        label: Text(_isEditingSocial ? 'Save' : 'Edit', style: const TextStyle(color: _kAccent, fontWeight: FontWeight.bold)),
      ),
      child: Column(
        children: [
          _buildSocialInputRow(
            label: 'LinkedIn Profile',
            icon: 'assets/images/linkedin.png',
            iconColor: const Color(0xFF0A66C2),
            controller: _socialLinkedinCtrl,
            enabled: _isEditingSocial,
            textPrimary: textPrimary,
            textSecondary: textSecondary,
            borderCol: borderCol,
            isDark: isDark,
          ),
          const SizedBox(height: 12),
          _buildSocialInputRow(
            label: 'GitHub Profile',
            icon: 'assets/images/github.png',
            iconColor: isDark ? Colors.white : Colors.black87,
            controller: _socialGithubCtrl,
            enabled: _isEditingSocial,
            textPrimary: textPrimary,
            textSecondary: textSecondary,
            borderCol: borderCol,
            isDark: isDark,
          ),
          const SizedBox(height: 12),
          _buildSocialInputRow(
            label: 'Instagram Profile',
            icon: 'assets/images/instagram.png',
            iconColor: const Color(0xFFE4405F),
            controller: _socialInstagramCtrl,
            enabled: _isEditingSocial,
            textPrimary: textPrimary,
            textSecondary: textSecondary,
            borderCol: borderCol,
            isDark: isDark,
          ),
        ],
      ),
    );
  }

  Widget _buildSecurityCard(
    bool isDark,
    Color bgCard,
    Color borderCol,
    Color textPrimary,
    Color textSecondary,
  ) {
    return _buildCardContainer(
      isDark: isDark,
      bgCard: bgCard,
      borderCol: borderCol,
      title: 'Security & Auth',
      icon: LucideIcons.shieldAlert,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Change Password Button
          SizedBox(
            width: double.infinity,
            child: OutlinedButton.icon(
              style: OutlinedButton.styleFrom(
                padding: const EdgeInsets.symmetric(vertical: 12),
                side: BorderSide(color: borderCol),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
              ),
              onPressed: _openChangePasswordDialog,
              icon: const Icon(LucideIcons.key, size: 16, color: _kAccent),
              label: const Text('Change Password', style: TextStyle(color: _kAccent, fontWeight: FontWeight.bold)),
            ),
          ),
          const SizedBox(height: 16),
          Divider(color: borderCol),
          const SizedBox(height: 12),

          // OTP Login Verification Switch
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Login Verification (OTP)', style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: textPrimary)),
                    const SizedBox(height: 2),
                    Text('Require OTP code during sign-in', style: TextStyle(fontSize: 11, color: textSecondary)),
                  ],
                ),
              ),
              Switch(
                value: _requireOtpLogin,
                activeThumbColor: _kAccent,
                onChanged: _toggleOtpLoginSetting,
              ),
            ],
          ),
          const SizedBox(height: 16),
          Divider(color: borderCol),
          const SizedBox(height: 12),

          // Concurrent Sessions Control
          Text('Maximum Concurrent Sessions', style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: textPrimary)),
          const SizedBox(height: 4),
          Text('Active sessions on other devices: $_activeSessionsCount', style: TextStyle(fontSize: 11, color: textSecondary)),
          const SizedBox(height: 10),

          Row(
            children: [
              Expanded(
                child: DropdownButtonFormField<int>(
                  initialValue: _maxConcurrentSessions,
                  decoration: InputDecoration(
                    contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(8), borderSide: BorderSide(color: borderCol)),
                  ),
                  items: [1, 2, 3, 4, 5].map((val) {
                    return DropdownMenuItem<int>(
                      value: val,
                      child: Text('$val Session${val > 1 ? "s" : ""}'),
                    );
                  }).toList(),
                  onChanged: (val) {
                    if (val != null) _updateConcurrentSessions(val);
                  },
                ),
              ),
              const SizedBox(width: 10),
              ElevatedButton(
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFFEF4444),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
                ),
                onPressed: _revokeOtherSessions,
                child: const Text('Sign Out Others', style: TextStyle(fontSize: 11, color: Colors.white, fontWeight: FontWeight.bold)),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildQuickSocialLaunchCard(
    bool isDark,
    Color bgCard,
    Color borderCol,
    Color textPrimary,
    Color textSecondary,
  ) {
    return _buildCardContainer(
      isDark: isDark,
      bgCard: bgCard,
      borderCol: borderCol,
      title: 'Quick Social Launch',
      icon: LucideIcons.externalLink,
      action: Text('Tap icon to visit', style: TextStyle(fontSize: 11, color: textSecondary)),
      child: Column(
        children: [
          _buildCircularSocialLaunchItem(
            platform: 'LinkedIn',
            assetPath: 'assets/images/linkedin.png',
            urlStr: _socialLinkedinCtrl.text,
            isDark: isDark,
            textPrimary: textPrimary,
            textSecondary: textSecondary,
            borderCol: borderCol,
            onTap: () => _launchExternalUrl(_socialLinkedinCtrl.text),
          ),
          _buildCircularSocialLaunchItem(
            platform: 'GitHub',
            assetPath: 'assets/images/github.png',
            urlStr: _socialGithubCtrl.text,
            isDark: isDark,
            textPrimary: textPrimary,
            textSecondary: textSecondary,
            borderCol: borderCol,
            onTap: () => _launchExternalUrl(_socialGithubCtrl.text),
          ),
          _buildCircularSocialLaunchItem(
            platform: 'Instagram',
            assetPath: 'assets/images/instagram.png',
            urlStr: _socialInstagramCtrl.text,
            isDark: isDark,
            textPrimary: textPrimary,
            textSecondary: textSecondary,
            borderCol: borderCol,
            onTap: () => _launchExternalUrl(_socialInstagramCtrl.text),
          ),
        ],
      ),
    );
  }

  Widget _buildAdminAccessLevelCard(
    bool isDark,
    Color bgCard,
    Color borderCol,
    Color textPrimary,
    Color textSecondary,
  ) {
    return _buildCardContainer(
      isDark: isDark,
      bgCard: bgCard,
      borderCol: borderCol,
      title: 'Admin Access Level',
      icon: LucideIcons.shieldCheck,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text('Role:', style: TextStyle(fontSize: 12, color: textSecondary)),
              const Text('Super Administrator', style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: _kAccent)),
            ],
          ),
          const SizedBox(height: 6),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text('Access Level:', style: TextStyle(fontSize: 12, color: textSecondary)),
              const Text('Full Administrative Control', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: Color(0xFF10B981))),
            ],
          ),
          const SizedBox(height: 14),
          Text('Permissions Overview (Read-only)', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: textSecondary)),
          const SizedBox(height: 8),

          _buildPermissionGroup('CORE', ['Employees', 'Attendance', 'Leave Requests'], _kAccent),
          const SizedBox(height: 6),
          _buildPermissionGroup('BUSINESS', ['Leads', 'Projects', 'Payments'], const Color(0xFF3B82F6)),
          const SizedBox(height: 6),
          _buildPermissionGroup('ADMIN', ['Reports', 'Settings', 'Notifications'], const Color(0xFF10B981)),
        ],
      ),
    );
  }

  Widget _buildQuickActionsCard(
    bool isDark,
    Color bgCard,
    Color borderCol,
    Color textPrimary,
    Color textSecondary,
  ) {
    return _buildCardContainer(
      isDark: isDark,
      bgCard: bgCard,
      borderCol: borderCol,
      title: 'Quick Actions',
      icon: LucideIcons.zap,
      child: Column(
        children: [
          _buildQuickActionButton(
            icon: LucideIcons.download,
            label: 'Download My Data',
            subtitle: 'Export complete account & profile data',
            onTap: _downloadMyData,
            textPrimary: textPrimary,
            textSecondary: textSecondary,
            borderCol: borderCol,
          ),
          const SizedBox(height: 10),
          _buildQuickActionButton(
            icon: LucideIcons.laptop,
            label: 'Manage Active Sessions',
            subtitle: 'View devices and sign out other logins',
            onTap: _openManageSessionsModal,
            textPrimary: textPrimary,
            textSecondary: textSecondary,
            borderCol: borderCol,
          ),
          const SizedBox(height: 10),
          _buildQuickActionButton(
            icon: LucideIcons.helpCircle,
            label: 'Two-Step Login Guide',
            subtitle: 'Learn how OTP verification secures your account',
            onTap: _openTwoStepGuideModal,
            textPrimary: textPrimary,
            textSecondary: textSecondary,
            borderCol: borderCol,
          ),
        ],
      ),
    );
  }

  Widget _buildTeamDirectoryCard(
    bool isDark,
    Color bgCard,
    Color borderCol,
    Color textPrimary,
    Color textSecondary,
    List dynamicEmployees,
  ) {
    return _buildCardContainer(
      isDark: isDark,
      bgCard: bgCard,
      borderCol: borderCol,
      title: 'Team Directory',
      icon: LucideIcons.users,
      action: TextButton(
        onPressed: () => context.go('/admin/employees'),
        child: const Text('View All', style: TextStyle(color: _kAccent, fontWeight: FontWeight.bold)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (dynamicEmployees.isEmpty)
            const Padding(
              padding: EdgeInsets.all(12.0),
              child: Text('No employees found in system.'),
            )
          else
            SizedBox(
              height: 125,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                itemCount: dynamicEmployees.take(12).length,
                separatorBuilder: (_, __) => const SizedBox(width: 16),
                itemBuilder: (ctx, idx) {
                  final emp = dynamicEmployees[idx];
                  final avatarColor = _getUserAvatarColor(emp.name);
                  final initials = emp.name.isNotEmpty ? emp.name[0].toUpperCase() : 'E';

                  return InkWell(
                    onTap: () {
                      showDialog(
                        context: context,
                        builder: (_) => EmployeeProfileModal(
                          user: UserModel(
                            uid: emp.id,
                            email: emp.email,
                            name: emp.name,
                            role: emp.role,
                            phone: emp.phone,
                            designation: emp.designation,
                            department: emp.department,
                            employeeId: emp.employeeId,
                          ),
                        ),
                      );
                    },
                    borderRadius: BorderRadius.circular(14),
                    child: Container(
                      width: 125,
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
                      decoration: BoxDecoration(
                        color: isDark ? const Color(0xFF0F172A).withValues(alpha: 0.6) : const Color(0xFFF8FAFC),
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: borderCol),
                      ),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          CircleAvatar(
                            radius: 22,
                            backgroundColor: avatarColor,
                            child: Text(
                              initials,
                              style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 16),
                            ),
                          ),
                          const SizedBox(height: 8),
                          Text(
                            emp.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            textAlign: TextAlign.center,
                            style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: textPrimary),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            emp.designation.isNotEmpty ? emp.designation : emp.role,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            textAlign: TextAlign.center,
                            style: TextStyle(fontSize: 10, color: textSecondary),
                          ),
                        ],
                      ),
                    ),
                  );
                },
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildCardContainer({
    required bool isDark,
    required Color bgCard,
    required Color borderCol,
    required String title,
    required IconData icon,
    required Widget child,
    Widget? action,
  }) {
    return Container(
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        color: bgCard,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: borderCol),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: isDark ? 0.3 : 0.03),
            blurRadius: 12,
            offset: const Offset(0, 3),
          )
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, size: 18, color: _kAccent),
              const SizedBox(width: 8),
              Text(
                title,
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.bold,
                  color: isDark ? Colors.white : const Color(0xFF0F172A),
                ),
              ),
              const Spacer(),
              if (action != null) action,
            ],
          ),
          const SizedBox(height: 16),
          child,
        ],
      ),
    );
  }

  IconData _getPrefixIconForLabel(String label) {
    final lower = label.toLowerCase();
    if (lower.contains('name')) return LucideIcons.user;
    if (lower.contains('email')) return LucideIcons.mail;
    if (lower.contains('phone') || lower.contains('mobile')) return LucideIcons.phone;
    if (lower.contains('birth') || lower.contains('dob')) return LucideIcons.calendar;
    if (lower.contains('designation') || lower.contains('role')) return LucideIcons.briefcase;
    if (lower.contains('department')) return LucideIcons.building;
    if (lower.contains('joining')) return LucideIcons.calendarDays;
    if (lower.contains('education')) return LucideIcons.graduationCap;
    if (lower.contains('experience')) return LucideIcons.clock;
    if (lower.contains('about') || lower.contains('description')) return LucideIcons.fileText;
    if (lower.contains('id')) return LucideIcons.contact;
    return LucideIcons.edit3;
  }

  Widget _buildFormField(
    String label,
    TextEditingController controller, {
    bool enabled = true,
    bool readOnly = false,
    VoidCallback? onTap,
    String? hint,
    required Color textPrimary,
    required Color textSecondary,
    required Color borderCol,
  }) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final prefixIcon = _getPrefixIconForLabel(label);

    final fillBg = isDark ? const Color(0xFF1E293B) : const Color(0xFFF8FAFC);
    final fieldBorderCol = isDark ? const Color(0xFF334155) : const Color(0xFFE2E8F0);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Icon(prefixIcon, size: 14, color: enabled ? _kAccent : textSecondary),
            const SizedBox(width: 6),
            Text(
              label,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.bold,
                color: textSecondary,
                letterSpacing: 0.2,
              ),
            ),
          ],
        ),
        const SizedBox(height: 6),
        Focus(
          child: Builder(
            builder: (fCtx) {
              final isFocused = Focus.of(fCtx).hasFocus;
              return InkWell(
                onTap: onTap,
                borderRadius: BorderRadius.circular(24),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 150),
                  height: 48,
                  decoration: BoxDecoration(
                    color: fillBg,
                    borderRadius: BorderRadius.circular(24),
                    border: Border.all(
                      color: isFocused
                          ? _kAccent
                          : (enabled ? fieldBorderCol : fieldBorderCol.withValues(alpha: 0.5)),
                      width: isFocused ? 1.5 : 1,
                    ),
                  ),
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      Expanded(
                        child: TextField(
                          controller: controller,
                          enabled: enabled && !readOnly,
                          readOnly: readOnly,
                          onTap: onTap,
                          textAlignVertical: TextAlignVertical.center,
                          style: TextStyle(
                            fontSize: 13,
                            color: enabled ? textPrimary : textSecondary,
                            fontWeight: FontWeight.w600,
                          ),
                          decoration: InputDecoration(
                            hintText: hint,
                            hintStyle: TextStyle(
                              fontSize: 13,
                              color: textSecondary.withValues(alpha: 0.5),
                              fontWeight: FontWeight.normal,
                            ),
                            border: InputBorder.none,
                            enabledBorder: InputBorder.none,
                            focusedBorder: InputBorder.none,
                            disabledBorder: InputBorder.none,
                            errorBorder: InputBorder.none,
                            focusedErrorBorder: InputBorder.none,
                            fillColor: Colors.transparent,
                            filled: false,
                            isDense: true,
                            contentPadding: EdgeInsets.zero,
                          ),
                        ),
                      ),
                      if (readOnly && onTap != null)
                        Icon(
                          prefixIcon,
                          size: 16,
                          color: enabled ? _kAccent : textSecondary.withValues(alpha: 0.5),
                        ),
                    ],
                  ),
                ),
              );
            },
          ),
        ),
      ],
    );
  }

  Widget _buildDescriptionField(
    String label,
    TextEditingController controller, {
    bool enabled = true,
    String? hint,
    required Color textPrimary,
    required Color textSecondary,
    required Color borderCol,
  }) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final prefixIcon = _getPrefixIconForLabel(label);

    final fillBg = isDark ? const Color(0xFF1E293B) : const Color(0xFFF8FAFC);
    final fieldBorderCol = isDark ? const Color(0xFF334155) : const Color(0xFFE2E8F0);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Icon(prefixIcon, size: 14, color: enabled ? _kAccent : textSecondary),
            const SizedBox(width: 6),
            Text(
              label,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.bold,
                color: textSecondary,
                letterSpacing: 0.2,
              ),
            ),
          ],
        ),
        const SizedBox(height: 6),
        Focus(
          child: Builder(
            builder: (fCtx) {
              final isFocused = Focus.of(fCtx).hasFocus;
              return AnimatedContainer(
                duration: const Duration(milliseconds: 150),
                height: 110,
                decoration: BoxDecoration(
                  color: fillBg,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(
                    color: isFocused
                        ? _kAccent
                        : (enabled ? fieldBorderCol : fieldBorderCol.withValues(alpha: 0.5)),
                    width: isFocused ? 1.5 : 1,
                  ),
                ),
                padding: const EdgeInsets.all(14),
                child: TextField(
                  controller: controller,
                  enabled: enabled,
                  maxLines: null,
                  expands: true,
                  textAlignVertical: TextAlignVertical.top,
                  style: TextStyle(
                    fontSize: 13,
                    color: enabled ? textPrimary : textSecondary,
                    fontWeight: FontWeight.w500,
                  ),
                  decoration: InputDecoration(
                    hintText: hint ?? 'Brief description about yourself...',
                    hintStyle: TextStyle(
                      fontSize: 13,
                      color: textSecondary.withValues(alpha: 0.5),
                      fontWeight: FontWeight.normal,
                    ),
                    border: InputBorder.none,
                    enabledBorder: InputBorder.none,
                    focusedBorder: InputBorder.none,
                    disabledBorder: InputBorder.none,
                    errorBorder: InputBorder.none,
                    focusedErrorBorder: InputBorder.none,
                    fillColor: Colors.transparent,
                    filled: false,
                    isDense: true,
                    contentPadding: EdgeInsets.zero,
                  ),
                ),
              );
            },
          ),
        ),
      ],
    );
  }

  Widget _buildDropdownField({
    required String label,
    required TextEditingController controller,
    required List<String> options,
    required bool enabled,
    required Color textPrimary,
    required Color textSecondary,
    required Color borderCol,
  }) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final prefixIcon = _getPrefixIconForLabel(label);

    final fillBg = isDark ? const Color(0xFF1E293B) : const Color(0xFFF8FAFC);
    final fieldBorderCol = isDark ? const Color(0xFF334155) : const Color(0xFFE2E8F0);

    final currentVal = controller.text.trim();
    final allOptions = [...options];
    if (currentVal.isNotEmpty && !allOptions.contains(currentVal)) {
      allOptions.insert(0, currentVal);
    }
    final selectedValue = currentVal.isNotEmpty && allOptions.contains(currentVal)
        ? currentVal
        : (allOptions.isNotEmpty ? allOptions.first : null);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Icon(prefixIcon, size: 14, color: enabled ? _kAccent : textSecondary),
            const SizedBox(width: 6),
            Text(
              label,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.bold,
                color: textSecondary,
                letterSpacing: 0.2,
              ),
            ),
          ],
        ),
        const SizedBox(height: 6),
        Focus(
          child: Builder(
            builder: (fCtx) {
              final isFocused = Focus.of(fCtx).hasFocus;
              return AnimatedContainer(
                duration: const Duration(milliseconds: 150),
                height: 48,
                decoration: BoxDecoration(
                  color: fillBg,
                  borderRadius: BorderRadius.circular(24),
                  border: Border.all(
                    color: isFocused
                        ? _kAccent
                        : (enabled ? fieldBorderCol : fieldBorderCol.withValues(alpha: 0.5)),
                    width: isFocused ? 1.5 : 1,
                  ),
                ),
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: DropdownButtonHideUnderline(
                  child: DropdownButton<String>(
                    value: selectedValue,
                    isExpanded: true,
                    icon: Icon(
                      LucideIcons.chevronDown,
                      size: 16,
                      color: enabled ? _kAccent : textSecondary.withValues(alpha: 0.5),
                    ),
                    dropdownColor: isDark ? const Color(0xFF1E293B) : Colors.white,
                    borderRadius: BorderRadius.circular(16),
                    style: TextStyle(
                      fontSize: 13,
                      color: enabled ? textPrimary : textSecondary,
                      fontWeight: FontWeight.w600,
                    ),
                    onChanged: enabled
                        ? (newVal) {
                            if (newVal != null) {
                              setState(() {
                                controller.text = newVal;
                              });
                            }
                          }
                        : null,
                    items: allOptions.map((opt) {
                      return DropdownMenuItem<String>(
                        value: opt,
                        child: Text(opt),
                      );
                    }).toList(),
                  ),
                ),
              );
            },
          ),
        ),
      ],
    );
  }

  Widget _buildCircularSocialLaunchItem({
    required String platform,
    required String assetPath,
    required String urlStr,
    required bool isDark,
    required Color textPrimary,
    required Color textSecondary,
    required Color borderCol,
    required VoidCallback onTap,
  }) {
    String cleanUrl = urlStr.trim();
    if (cleanUrl.startsWith('https://')) cleanUrl = cleanUrl.substring(8);
    if (cleanUrl.startsWith('http://')) cleanUrl = cleanUrl.substring(7);
    if (cleanUrl.startsWith('www.')) cleanUrl = cleanUrl.substring(4);
    final bool hasLink = cleanUrl.isNotEmpty;
    if (!hasLink) cleanUrl = 'Not set';

    return Padding(
      padding: const EdgeInsets.only(bottom: 10.0),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          decoration: BoxDecoration(
            color: isDark
                ? const Color(0xFF0F172A).withValues(alpha: 0.5)
                : const Color(0xFFF8FAFC),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: borderCol),
          ),
          child: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(9),
                decoration: BoxDecoration(
                  color: isDark ? const Color(0xFF1E293B) : Colors.white,
                  shape: BoxShape.circle,
                  border: Border.all(color: borderCol),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: isDark ? 0.2 : 0.05),
                      blurRadius: 6,
                      offset: const Offset(0, 2),
                    )
                  ],
                ),
                child: Image.asset(assetPath, width: 20, height: 20),
              ),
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
                        color: textPrimary,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      cleanUrl,
                      style: TextStyle(
                        fontSize: 11,
                        color: hasLink ? _kAccent : textSecondary,
                        fontWeight: hasLink ? FontWeight.w600 : FontWeight.normal,
                      ),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
              Icon(
                LucideIcons.arrowUpRight,
                size: 16,
                color: hasLink ? _kAccent : textSecondary.withValues(alpha: 0.4),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildSocialInputRow({
    required String label,
    required dynamic icon,
    required Color iconColor,
    required TextEditingController controller,
    required bool enabled,
    required Color textPrimary,
    required Color textSecondary,
    required Color borderCol,
    required bool isDark,
  }) {
    final hasUrl = controller.text.trim().isNotEmpty;
    final fillBg = isDark ? const Color(0xFF1E293B) : const Color(0xFFF8FAFC);
    final fieldBorderCol = isDark ? const Color(0xFF334155) : const Color(0xFFE2E8F0);

    return Row(
      children: [
        if (icon is String)
          Image.asset(icon, width: 20, height: 20)
        else if (icon is IconData)
          Icon(icon, size: 18, color: iconColor)
        else
          FaIcon(icon, size: 18, color: iconColor),
        const SizedBox(width: 10),
        SizedBox(
          width: 120,
          child: Text(label, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: textPrimary)),
        ),
        Expanded(
          child: Focus(
            child: Builder(
              builder: (fCtx) {
                final isFocused = Focus.of(fCtx).hasFocus;
                return AnimatedContainer(
                  duration: const Duration(milliseconds: 150),
                  height: 44,
                  decoration: BoxDecoration(
                    color: fillBg,
                    borderRadius: BorderRadius.circular(22),
                    border: Border.all(
                      color: isFocused
                          ? _kAccent
                          : (enabled ? fieldBorderCol : fieldBorderCol.withValues(alpha: 0.5)),
                      width: isFocused ? 1.5 : 1,
                    ),
                  ),
                  padding: const EdgeInsets.symmetric(horizontal: 14),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      Expanded(
                        child: TextField(
                          controller: controller,
                          enabled: enabled,
                          textAlignVertical: TextAlignVertical.center,
                          style: TextStyle(fontSize: 12.5, color: textPrimary, fontWeight: FontWeight.w500),
                          decoration: InputDecoration(
                            hintText: 'https://...',
                            hintStyle: TextStyle(fontSize: 12, color: textSecondary.withValues(alpha: 0.5)),
                            border: InputBorder.none,
                            enabledBorder: InputBorder.none,
                            focusedBorder: InputBorder.none,
                            disabledBorder: InputBorder.none,
                            errorBorder: InputBorder.none,
                            focusedErrorBorder: InputBorder.none,
                            fillColor: Colors.transparent,
                            filled: false,
                            isDense: true,
                            contentPadding: EdgeInsets.zero,
                          ),
                        ),
                      ),
                      if (hasUrl)
                        IconButton(
                          icon: const Icon(LucideIcons.arrowUpRight, size: 14, color: _kAccent),
                          onPressed: () => _launchExternalUrl(controller.text),
                          tooltip: 'Visit link',
                          padding: EdgeInsets.zero,
                          constraints: const BoxConstraints(),
                        ),
                    ],
                  ),
                );
              },
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildPermissionGroup(String title, List<String> items, Color accent) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: 80,
          child: Text(title, style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: accent)),
        ),
        Expanded(
          child: Wrap(
            spacing: 6,
            runSpacing: 4,
            children: items.map((it) => Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                    color: accent.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text(it, style: TextStyle(fontSize: 10, fontWeight: FontWeight.w600, color: accent)),
                )).toList(),
          ),
        ),
      ],
    );
  }

  Widget _buildQuickActionButton({
    required IconData icon,
    required String label,
    required String subtitle,
    required VoidCallback onTap,
    required Color textPrimary,
    required Color textSecondary,
    required Color borderCol,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(10),
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: borderCol),
        ),
        child: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: _kAccent.withValues(alpha: 0.1),
                shape: BoxShape.circle,
              ),
              child: Icon(icon, size: 16, color: _kAccent),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(label, style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: textPrimary)),
                  Text(subtitle, style: TextStyle(fontSize: 11, color: textSecondary)),
                ],
              ),
            ),
            Icon(LucideIcons.chevronRight, size: 16, color: textSecondary),
          ],
        ),
      ),
    );
  }
}

// ==================================================
// CHANGE PASSWORD MODAL (METHOD 1 & METHOD 2)
// ==================================================
class _ChangePasswordModal extends ConsumerStatefulWidget {
  final VoidCallback onSuccess;
  const _ChangePasswordModal({required this.onSuccess});

  @override
  ConsumerState<_ChangePasswordModal> createState() => _ChangePasswordModalState();
}

class _ChangePasswordModalState extends ConsumerState<_ChangePasswordModal> {
  static const _kAccent = Color(0xFF6366F1);
  int _selectedMethod = 0; // 0 = Password, 1 = OTP

  final _currentPasswordCtrl = TextEditingController();
  final _newPasswordCtrl = TextEditingController();
  final _confirmPasswordCtrl = TextEditingController();
  final _otpCtrl = TextEditingController();

  bool _isSendingOtp = false;
  bool _otpSent = false;
  bool _isSubmitting = false;
  String? _errorMsg;

  @override
  void dispose() {
    _currentPasswordCtrl.dispose();
    _newPasswordCtrl.dispose();
    _confirmPasswordCtrl.dispose();
    _otpCtrl.dispose();
    super.dispose();
  }

  Future<void> _requestOtp() async {
    setState(() {
      _isSendingOtp = true;
      _errorMsg = null;
    });

    try {
      final authService = ref.read(authServiceProvider);
      final res = await authService.requestAdminPasswordOtp();
      setState(() {
        _isSendingOtp = false;
        _otpSent = true;
      });
      if (res['dev_otp'] != null) {
        _otpCtrl.text = res['dev_otp'].toString();
      }
    } catch (e) {
      setState(() {
        _isSendingOtp = false;
        _errorMsg = e.toString().replaceAll('Exception: ', '');
      });
    }
  }

  Future<void> _submitPasswordChange() async {
    final newPw = _newPasswordCtrl.text.trim();
    final confirmPw = _confirmPasswordCtrl.text.trim();

    if (newPw.length < 6) {
      setState(() => _errorMsg = 'New password must be at least 6 characters.');
      return;
    }
    if (newPw != confirmPw) {
      setState(() => _errorMsg = 'Passwords do not match.');
      return;
    }

    setState(() {
      _isSubmitting = true;
      _errorMsg = null;
    });

    try {
      final authService = ref.read(authServiceProvider);

      if (_selectedMethod == 0) {
        // Method 1: Current Password
        if (_currentPasswordCtrl.text.trim().isEmpty) {
          throw Exception('Current password is required.');
        }
        await authService.changeAdminPassword(
          currentPassword: _currentPasswordCtrl.text.trim(),
          newPassword: newPw,
        );
      } else {
        // Method 2: OTP Verification
        if (_otpCtrl.text.trim().isEmpty) {
          throw Exception('OTP code is required.');
        }
        await authService.verifyOtpAndResetAdminPassword(
          otp: _otpCtrl.text.trim(),
          newPassword: newPw,
        );
      }

      if (mounted) {
        Navigator.pop(context);
        widget.onSuccess();
      }
    } catch (e) {
      setState(() {
        _isSubmitting = false;
        _errorMsg = e.toString().replaceAll('Exception: ', '');
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final textPrimary = isDark ? Colors.white : const Color(0xFF0F172A);

    return Dialog(
      backgroundColor: isDark ? const Color(0xFF1E293B) : Colors.white,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: Container(
        width: 440,
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(LucideIcons.key, color: _kAccent, size: 20),
                const SizedBox(width: 8),
                Text('Change Admin Password', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: textPrimary)),
                const Spacer(),
                IconButton(icon: const Icon(LucideIcons.x, size: 18), onPressed: () => Navigator.pop(context)),
              ],
            ),
            const SizedBox(height: 16),

            // Method Selector Toggle
            Row(
              children: [
                Expanded(
                  child: ChoiceChip(
                    label: const Center(child: Text('Current Password')),
                    selected: _selectedMethod == 0,
                    selectedColor: _kAccent.withValues(alpha: 0.2),
                    onSelected: (val) => setState(() => _selectedMethod = 0),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: ChoiceChip(
                    label: const Center(child: Text('Email OTP')),
                    selected: _selectedMethod == 1,
                    selectedColor: _kAccent.withValues(alpha: 0.2),
                    onSelected: (val) => setState(() => _selectedMethod = 1),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),

            if (_errorMsg != null) ...[
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(color: const Color(0xFFEF4444).withValues(alpha: 0.15), borderRadius: BorderRadius.circular(8)),
                child: Text(_errorMsg!, style: const TextStyle(color: Color(0xFFEF4444), fontSize: 12)),
              ),
              const SizedBox(height: 12),
            ],

            if (_selectedMethod == 0) ...[
              TextField(
                controller: _currentPasswordCtrl,
                obscureText: true,
                decoration: InputDecoration(
                  labelText: 'Current Password',
                  contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
                ),
              ),
              const SizedBox(height: 12),
            ] else ...[
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _otpCtrl,
                      decoration: InputDecoration(
                        labelText: 'Enter 6-Digit OTP',
                        contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  ElevatedButton(
                    style: ElevatedButton.styleFrom(backgroundColor: _kAccent, padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 14)),
                    onPressed: _isSendingOtp ? null : _requestOtp,
                    child: _isSendingOtp
                        ? const SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                        : Text(_otpSent ? 'Resend OTP' : 'Send OTP', style: const TextStyle(color: Colors.white, fontSize: 12)),
                  ),
                ],
              ),
              const SizedBox(height: 12),
            ],

            TextField(
              controller: _newPasswordCtrl,
              obscureText: true,
              decoration: InputDecoration(
                labelText: 'New Password',
                contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _confirmPasswordCtrl,
              obscureText: true,
              decoration: InputDecoration(
                labelText: 'Confirm New Password',
                contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
              ),
            ),
            const SizedBox(height: 20),

            SizedBox(
              width: double.infinity,
              child: ElevatedButton(
                style: ElevatedButton.styleFrom(
                  backgroundColor: _kAccent,
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                ),
                onPressed: _isSubmitting ? null : _submitPasswordChange,
                child: _isSubmitting
                    ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                    : const Text('Update Password', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
