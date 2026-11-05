import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:font_awesome_flutter/font_awesome_flutter.dart';
import 'package:file_picker/file_picker.dart';
import 'package:intl/intl.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../models/user_model.dart';
import '../../providers/auth_provider.dart';
import '../../providers/profile_provider.dart';
import '../../services/api_config.dart';
import '../../theme/app_colors.dart';
import '../../utils/form_validators.dart';

class ProfilePage extends ConsumerStatefulWidget {
  final String userRole;
  const ProfilePage({super.key, required this.userRole});

  @override
  ConsumerState<ProfilePage> createState() => _ProfilePageState();
}

class _ProfilePageState extends ConsumerState<ProfilePage> {
  final _formKey = GlobalKey<FormState>();

  // Personal
  late final TextEditingController _nameCtrl;
  late final TextEditingController _phoneCtrl;
  late final TextEditingController _dobCtrl;
  late final TextEditingController _aboutCtrl;

  // Social Links
  late final TextEditingController _linkedInCtrl;
  late final TextEditingController _githubCtrl;
  late final TextEditingController _instagramCtrl;

  // Skills
  List<String> _skills = [];
  final TextEditingController _skillInputCtrl = TextEditingController();

  bool _isInitialized = false;
  bool _isSaving = false;
  bool _isUploadingPhoto = false;

  @override
  void initState() {
    super.initState();
    _nameCtrl = TextEditingController();
    _phoneCtrl = TextEditingController();
    _dobCtrl = TextEditingController();
    _aboutCtrl = TextEditingController();

    _linkedInCtrl = TextEditingController();
    _githubCtrl = TextEditingController();
    _instagramCtrl = TextEditingController();

    // Listeners to update dirty state
    void onFieldChanged() {
      if (mounted) setState(() {});
    }

    _nameCtrl.addListener(onFieldChanged);
    _phoneCtrl.addListener(onFieldChanged);
    _dobCtrl.addListener(onFieldChanged);
    _aboutCtrl.addListener(onFieldChanged);
    _linkedInCtrl.addListener(onFieldChanged);
    _githubCtrl.addListener(onFieldChanged);
    _instagramCtrl.addListener(onFieldChanged);

    WidgetsBinding.instance.addPostFrameCallback((_) {
      ref.read(currentUserProvider.notifier).fetchCurrentUser(silent: true);
    });
  }

  void _initFromUser(UserModel user) {
    _nameCtrl.text = user.name;
    _phoneCtrl.text = user.phone ?? '';
    _dobCtrl.text = user.dob ?? '';
    _aboutCtrl.text = user.about ?? '';
    _linkedInCtrl.text = user.socialLinkedin ?? '';
    _githubCtrl.text = user.socialGithub ?? '';
    _instagramCtrl.text = user.socialInstagram ?? '';
    _skills = List<String>.from(user.skills);
    _isInitialized = true;
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _phoneCtrl.dispose();
    _dobCtrl.dispose();
    _aboutCtrl.dispose();
    _linkedInCtrl.dispose();
    _githubCtrl.dispose();
    _instagramCtrl.dispose();
    _skillInputCtrl.dispose();
    super.dispose();
  }

  bool _hasUnsavedChanges(UserModel? user) {
    if (user == null || !_isInitialized) return false;
    if (_nameCtrl.text.trim() != user.name.trim()) return true;
    if (_phoneCtrl.text.trim() != (user.phone ?? '').trim()) return true;
    if (_dobCtrl.text.trim() != (user.dob ?? '').trim()) return true;
    if (_aboutCtrl.text.trim() != (user.about ?? '').trim()) return true;
    if (_linkedInCtrl.text.trim() != (user.socialLinkedin ?? '').trim()) {
      return true;
    }
    if (_githubCtrl.text.trim() != (user.socialGithub ?? '').trim()) {
      return true;
    }
    if (_instagramCtrl.text.trim() != (user.socialInstagram ?? '').trim()) {
      return true;
    }
    if (!listEquals(_skills, user.skills)) return true;
    return false;
  }

  void _discardChanges(UserModel user) {
    _initFromUser(user);
    setState(() {});
  }

  Future<void> _pickAndUploadAvatar() async {
    try {
      final result = await FilePicker.pickFiles(
        type: FileType.custom,
        allowedExtensions: ['jpg', 'jpeg', 'png', 'webp'],
      );
      if (result.isNotEmpty) {
        final file = result.first;
        final bytes = await file.readAsBytes();
        setState(() => _isUploadingPhoto = true);

        final authService = ref.read(authServiceProvider);
        final updatedUser = await authService.uploadProfileAvatar(
          bytes: bytes,
          filePath: file.path,
          filename: file.name,
        );

        ref.read(currentUserProvider.notifier).updateUserLocally(updatedUser);

        if (mounted) {
          setState(() => _isUploadingPhoto = false);
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Row(
                children: [
                  Icon(LucideIcons.checkCircle2, color: Colors.white, size: 20),
                  SizedBox(width: 10),
                  Text('Profile photo updated successfully!'),
                ],
              ),
              backgroundColor: Color(0xFF10B981),
            ),
          );
        }
      }
    } catch (e) {
      if (mounted) {
        setState(() => _isUploadingPhoto = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(e.toString().replaceAll('Exception: ', '')),
            backgroundColor: const Color(0xFFEF4444),
          ),
        );
      }
    }
  }

  Future<void> _saveChanges() async {
    if (!_formKey.currentState!.validate()) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Please correct the validation errors before saving.'),
          backgroundColor: Color(0xFFEF4444),
        ),
      );
      return;
    }

    setState(() => _isSaving = true);

    try {
      final authService = ref.read(authServiceProvider);
      final updatedUser = await authService.updateEmployeeProfile(
        name: _nameCtrl.text.trim(),
        phone: _phoneCtrl.text.trim(),
        about: _aboutCtrl.text.trim(),
        dob: _dobCtrl.text.trim(),
        skills: _skills,
        socialLinkedin: _linkedInCtrl.text.trim(),
        socialGithub: _githubCtrl.text.trim(),
        socialInstagram: _instagramCtrl.text.trim(),
      );

      ref.read(currentUserProvider.notifier).updateUserLocally(updatedUser);
      ref.read(employeeProfileProvider.notifier).updateProfile(
            ProfileData(
              name: updatedUser.name,
              email: updatedUser.email,
              phone: updatedUser.phone ?? '',
              position: updatedUser.designation ?? '',
              bio: updatedUser.about ?? '',
              department: updatedUser.department ?? '',
              employeeId: updatedUser.employeeId ?? '',
              joiningDate: updatedUser.joiningDate ?? '',
              skills: updatedUser.skills,
              socialLinks: {
                'linkedin': updatedUser.socialLinkedin ?? '',
                'github': updatedUser.socialGithub ?? '',
                'instagram': updatedUser.socialInstagram ?? '',
              },
            ),
          );

      if (mounted) {
        setState(() {
          _isSaving = false;
          _initFromUser(updatedUser);
        });

        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Row(
              children: [
                Icon(LucideIcons.checkCircle2, color: Colors.white, size: 20),
                SizedBox(width: 10),
                Text('Profile changes saved successfully!'),
              ],
            ),
            backgroundColor: Color(0xFF10B981),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        setState(() => _isSaving = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(e.toString().replaceAll('Exception: ', '')),
            backgroundColor: const Color(0xFFEF4444),
          ),
        );
      }
    }
  }

  Future<void> _pickDateOfBirth() async {
    DateTime initialDate = DateTime(1998, 1, 1);
    if (_dobCtrl.text.trim().isNotEmpty) {
      final parsed = DateTime.tryParse(_dobCtrl.text.trim());
      if (parsed != null) initialDate = parsed;
    }
    final picked = await showDatePicker(
      context: context,
      initialDate: initialDate,
      firstDate: DateTime(1950),
      lastDate: DateTime.now(),
      builder: (context, child) {
        final isDark = Theme.of(context).brightness == Brightness.dark;
        return Theme(
          data: Theme.of(context).copyWith(
            colorScheme: isDark
                ? const ColorScheme.dark(
                    primary: Color(0xFF6366F1),
                    surface: Color(0xFF1E293B),
                  )
                : const ColorScheme.light(
                    primary: Color(0xFF6366F1),
                    surface: Colors.white,
                  ),
          ),
          child: child!,
        );
      },
    );
    if (picked != null) {
      setState(() {
        _dobCtrl.text = DateFormat('dd MMM yyyy').format(picked);
      });
    }
  }

  Future<void> _launchUrl(String? urlStr) async {
    if (urlStr == null || urlStr.trim().isEmpty) return;
    var raw = urlStr.trim();
    if (!raw.startsWith('http://') && !raw.startsWith('https://')) {
      raw = 'https://$raw';
    }
    final uri = Uri.tryParse(raw);
    if (uri != null && await canLaunchUrl(uri)) {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    }
  }

  void _showChangePasswordDialog() {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final currPassCtrl = TextEditingController();
    final newPassCtrl = TextEditingController();
    final confirmPassCtrl = TextEditingController();
    final dialogFormKey = GlobalKey<FormState>();
    bool isUpdating = false;

    showDialog(
      context: context,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (context, setDialogState) {
            return AlertDialog(
              backgroundColor: isDark ? const Color(0xFF1E293B) : Colors.white,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(20),
              ),
              titlePadding: const EdgeInsets.fromLTRB(20, 20, 20, 0),
              contentPadding: const EdgeInsets.fromLTRB(20, 10, 20, 14),
              actionsPadding: const EdgeInsets.fromLTRB(20, 0, 20, 18),
              title: Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(7),
                    decoration: BoxDecoration(
                      color: const Color(0xFF6366F1).withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(9),
                    ),
                    child: const Icon(
                      LucideIcons.keyRound,
                      color: Color(0xFF6366F1),
                      size: 18,
                    ),
                  ),
                  const SizedBox(width: 10),
                  const Text(
                    'Change Password',
                    style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                  ),
                ],
              ),
              content: SizedBox(
                width: 380,
                child: Form(
                  key: dialogFormKey,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Update your account password. All other active sessions will be revoked for security.',
                        style: TextStyle(
                          fontSize: 12.0,
                          height: 1.35,
                          color:
                              isDark ? Colors.white60 : const Color(0xFF64748B),
                        ),
                      ),
                      const SizedBox(height: 14),
                      _buildDialogField(
                        label: 'Current Password *',
                        controller: currPassCtrl,
                        icon: LucideIcons.lock,
                        obscureText: true,
                        validator: (v) => v == null || v.isEmpty
                            ? 'Current password is required'
                            : null,
                        isDark: isDark,
                      ),
                      const SizedBox(height: 10),
                      _buildDialogField(
                        label: 'New Password * (Min 6 chars)',
                        controller: newPassCtrl,
                        icon: LucideIcons.key,
                        obscureText: true,
                        validator: (v) {
                          if (v == null || v.isEmpty) {
                            return 'New password is required';
                          }
                          if (v.length < 6) {
                            return 'Must be at least 6 characters';
                          }
                          return null;
                        },
                        isDark: isDark,
                      ),
                      const SizedBox(height: 10),
                      _buildDialogField(
                        label: 'Confirm New Password *',
                        controller: confirmPassCtrl,
                        icon: LucideIcons.key,
                        obscureText: true,
                        validator: (v) {
                          if (v != newPassCtrl.text) {
                            return 'Passwords do not match';
                          }
                          return null;
                        },
                        isDark: isDark,
                      ),
                    ],
                  ),
                ),
              ),
              actions: [
                TextButton(
                  onPressed: isUpdating ? null : () => Navigator.of(ctx).pop(),
                  style: TextButton.styleFrom(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 8,
                    ),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(20),
                    ),
                    textStyle: const TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                  child: const Text('Cancel'),
                ),
                OutlinedButton(
                  onPressed: isUpdating
                      ? null
                      : () async {
                          if (!dialogFormKey.currentState!.validate()) return;
                          setDialogState(() => isUpdating = true);
                          final messenger = ScaffoldMessenger.of(context);

                          try {
                            final authService = ref.read(authServiceProvider);
                            await authService.changeEmployeePassword(
                              currentPassword: currPassCtrl.text,
                              newPassword: newPassCtrl.text,
                            );

                            await ref
                                .read(currentUserProvider.notifier)
                                .fetchCurrentUser(silent: true);

                            if (ctx.mounted) {
                              Navigator.of(ctx).pop();
                            }
                            messenger.showSnackBar(
                              const SnackBar(
                                content: Row(
                                  children: [
                                    Icon(
                                      LucideIcons.checkCircle2,
                                      color: Colors.white,
                                      size: 20,
                                    ),
                                    SizedBox(width: 10),
                                    Text('Password updated successfully!'),
                                  ],
                                ),
                                backgroundColor: Color(0xFF10B981),
                              ),
                            );
                          } catch (e) {
                            if (ctx.mounted) {
                              setDialogState(() => isUpdating = false);
                            }
                            messenger.showSnackBar(
                              SnackBar(
                                content: Text(
                                  e.toString().replaceAll('Exception: ', ''),
                                ),
                                backgroundColor: const Color(0xFFEF4444),
                              ),
                            );
                          }
                        },
                  style: OutlinedButton.styleFrom(
                    foregroundColor: const Color(0xFF6366F1),
                    backgroundColor: Colors.transparent,
                    side: const BorderSide(
                      color: Color(0xFF6366F1),
                      width: 1.2,
                    ),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(20),
                    ),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 18,
                      vertical: 9,
                    ),
                    textStyle: const TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  child: isUpdating
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Color(0xFF6366F1),
                          ),
                        )
                      : const Text('Update Password'),
                ),
              ],
            );
          },
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final currentUserAsync = ref.watch(currentUserProvider);
    final user = currentUserAsync.asData?.value;

    if (!_isInitialized && user != null) {
      _initFromUser(user);
    }

    if (user == null && currentUserAsync.isLoading) {
      return Scaffold(
        backgroundColor:
            isDark ? const Color(0xFF0F172A) : const Color(0xFFF8FAFC),
        body: const Center(
          child: CircularProgressIndicator(color: Color(0xFF6366F1)),
        ),
      );
    }

    final isDirty = _hasUnsavedChanges(user);

    return Scaffold(
      backgroundColor:
          isDark ? const Color(0xFF0F172A) : const Color(0xFFF8FAFC),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1100),
          child: SingleChildScrollView(
            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 24),
            child: Form(
              key: _formKey,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // 1. Profile Header
                  _buildHeaderBanner(user, isDark),
                  const SizedBox(height: 24),

                  // Action Bar (Save / Discard) if changes exist
                  if (isDirty) ...[
                    _buildDirtyActionBar(user!, isDark),
                    const SizedBox(height: 20),
                  ],

                  // 2. Main Profile Content (Single Page with visual group headings)
                  _buildProfileContainer(user, isDark),
                  const SizedBox(height: 48),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  // ── HEADER BANNER ──────────────────────────────────────────────────────────

  Widget _buildHeaderBanner(UserModel? user, bool isDark) {
    final avatarUrl = user?.profileImageUrl;
    final displayName =
        _nameCtrl.text.isNotEmpty ? _nameCtrl.text : (user?.name ?? 'Employee');
    final position =
        user?.designation?.isNotEmpty == true ? user!.designation! : 'Staff';
    final department =
        user?.department?.isNotEmpty == true ? user!.department! : 'General';
    final empId = user?.employeeId?.isNotEmpty == true
        ? user!.employeeId!
        : (user != null ? 'EMP-${user.uid}' : '—');
    final email = user?.email ?? '';

    return Container(
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(20),
        color: isDark ? const Color(0xFF1E293B) : Colors.white,
        border: Border.all(
          color: isDark ? const Color(0xFF334155) : const Color(0xFFE2E8F0),
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.04),
            blurRadius: 16,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          // Avatar + Hover Camera Overlay
          Stack(
            children: [
              Container(
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: const Color(0xFF6366F1).withValues(alpha: 0.3),
                    width: 2.5,
                  ),
                ),
                child: CircleAvatar(
                  radius: 46,
                  backgroundColor:
                      const Color(0xFF6366F1).withValues(alpha: 0.15),
                  backgroundImage: avatarUrl != null && avatarUrl.isNotEmpty
                      ? NetworkImage(
                          avatarUrl.startsWith('http')
                              ? avatarUrl
                              : '${ApiConfig.baseUrl}$avatarUrl',
                        )
                      : null,
                  child: avatarUrl == null || avatarUrl.isEmpty
                      ? Text(
                          displayName.isNotEmpty
                              ? displayName[0].toUpperCase()
                              : 'E',
                          style: const TextStyle(
                            fontSize: 34,
                            fontWeight: FontWeight.bold,
                            color: Color(0xFF6366F1),
                          ),
                        )
                      : null,
                ),
              ),
              Positioned(
                bottom: 2,
                right: 2,
                child: MouseRegion(
                  cursor: SystemMouseCursors.click,
                  child: GestureDetector(
                    onTap: _isUploadingPhoto ? null : _pickAndUploadAvatar,
                    child: Container(
                      padding: const EdgeInsets.all(7),
                      decoration: const BoxDecoration(
                        color: Color(0xFF6366F1),
                        shape: BoxShape.circle,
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
                          : const Icon(
                              LucideIcons.camera,
                              size: 15,
                              color: Colors.white,
                            ),
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(width: 24),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Wrap(
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: 12,
                  runSpacing: 6,
                  children: [
                    Text(
                      displayName,
                      style: TextStyle(
                        fontSize: 22,
                        fontWeight: FontWeight.bold,
                        color: isDark ? Colors.white : const Color(0xFF0F172A),
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: const Color(0xFF6366F1).withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(
                          color: const Color(0xFF6366F1).withValues(alpha: 0.3),
                        ),
                      ),
                      child: Text(
                        widget.userRole,
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: Color(0xFF6366F1),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                Text(
                  '$position • $department',
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w500,
                    color: isDark ? Colors.white70 : const Color(0xFF64748B),
                  ),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 18,
                  runSpacing: 6,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          LucideIcons.mail,
                          size: 14,
                          color: isDark ? Colors.white54 : Colors.black45,
                        ),
                        const SizedBox(width: 6),
                        Text(
                          email,
                          style: TextStyle(
                            fontSize: 13,
                            color: isDark
                                ? Colors.white60
                                : const Color(0xFF475569),
                          ),
                        ),
                      ],
                    ),
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(
                          LucideIcons.badgeCheck,
                          size: 14,
                          color: Color(0xFF10B981),
                        ),
                        const SizedBox(width: 5),
                        Text(
                          'ID: $empId',
                          style: const TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                            color: Color(0xFF10B981),
                          ),
                        ),
                      ],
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

  // ── DIRTY ACTION BAR ───────────────────────────────────────────────────────

  Widget _buildDirtyActionBar(UserModel user, bool isDark) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF1E293B) : const Color(0xFFEEF2FF),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: const Color(0xFF6366F1).withValues(alpha: 0.35),
        ),
      ),
      child: Row(
        children: [
          const Icon(
            LucideIcons.alertCircle,
            color: Color(0xFF6366F1),
            size: 18,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              'You have unsaved changes in your profile.',
              style: TextStyle(
                fontSize: 13.5,
                fontWeight: FontWeight.w500,
                color: isDark ? Colors.white : const Color(0xFF1E1B4B),
              ),
            ),
          ),
          OutlinedButton(
            onPressed: _isSaving ? null : () => _discardChanges(user),
            style: OutlinedButton.styleFrom(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              side: BorderSide(
                color: isDark
                    ? Colors.white.withValues(alpha: 0.15)
                    : const Color(0xFFCBD5E1),
              ),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(999),
              ),
            ),
            child: const Text('Discard'),
          ),
          const SizedBox(width: 10),
          ElevatedButton(
            onPressed: _isSaving ? null : _saveChanges,
            style: ElevatedButton.styleFrom(
              backgroundColor: isDark
                  ? const Color(0xFF0F172A)
                  : const Color(0xFFF1F5F9),
              foregroundColor:
                  isDark ? AppColors.primaryLight : AppColors.primary,
              side: BorderSide(
                color: isDark
                    ? const Color(0xFF334155)
                    : const Color(0xFFE2E8F0),
              ),
              padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(999),
              ),
              elevation: 0,
            ),
            child: _isSaving
                ? SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: isDark ? AppColors.primaryLight : AppColors.primary,
                    ),
                  )
                : Text(
                    'Save Changes',
                    style: TextStyle(
                      fontWeight: FontWeight.bold,
                      color: isDark ? AppColors.primaryLight : AppColors.primary,
                    ),
                  ),
          ),
        ],
      ),
    );
  }

  // ── MAIN PROFILE CONTAINER ─────────────────────────────────────────────────

  Widget _buildProfileContainer(UserModel? user, bool isDark) {
    return Container(
      padding: const EdgeInsets.all(28),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(20),
        color: isDark ? const Color(0xFF1E293B) : Colors.white,
        border: Border.all(
          color: isDark ? const Color(0xFF334155) : const Color(0xFFE2E8F0),
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.03),
            blurRadius: 16,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // ── GROUP 1: PERSONAL DETAILS ──────────────────────────────────────
          _buildGroupHeader(
            title: 'PERSONAL DETAILS',
            subtitle: 'Update your editable contact information and bio',
            isDark: isDark,
          ),
          const SizedBox(height: 16),
          LayoutBuilder(
            builder: (context, constraints) {
              final isWide = constraints.maxWidth >= 600;
              return Column(
                children: [
                  if (isWide)
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: _ProfileField(
                            label: 'Full Name *',
                            controller: _nameCtrl,
                            icon: LucideIcons.user,
                            validator: FormValidators.validateName,
                            isDark: isDark,
                          ),
                        ),
                        const SizedBox(width: 16),
                        Expanded(
                          child: _ProfileField(
                            label: 'Email Address (System ID)',
                            value: user?.email ?? '—',
                            icon: LucideIcons.mail,
                            isReadOnly: true,
                            isDark: isDark,
                          ),
                        ),
                      ],
                    )
                  else ...[
                    _ProfileField(
                      label: 'Full Name *',
                      controller: _nameCtrl,
                      icon: LucideIcons.user,
                      validator: FormValidators.validateName,
                      isDark: isDark,
                    ),
                    const SizedBox(height: 12),
                    _ProfileField(
                      label: 'Email Address (System ID)',
                      value: user?.email ?? '—',
                      icon: LucideIcons.mail,
                      isReadOnly: true,
                      isDark: isDark,
                    ),
                  ],
                  const SizedBox(height: 12),
                  if (isWide)
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: _ProfileField(
                            label: 'Phone Number',
                            controller: _phoneCtrl,
                            icon: LucideIcons.phone,
                            validator: (v) {
                              if (v != null && v.trim().isNotEmpty) {
                                return FormValidators.validatePhone(v);
                              }
                              return null;
                            },
                            isDark: isDark,
                          ),
                        ),
                        const SizedBox(width: 16),
                        Expanded(
                          child: _ProfileField(
                            label: 'Date of Birth',
                            controller: _dobCtrl,
                            icon: LucideIcons.calendar,
                            isDark: isDark,
                            onTap: _pickDateOfBirth,
                            suffixIcon: IconButton(
                              icon: const Icon(LucideIcons.calendar, size: 16),
                              color: const Color(0xFF6366F1),
                              tooltip: 'Select Date of Birth',
                              onPressed: _pickDateOfBirth,
                              padding: EdgeInsets.zero,
                              constraints: const BoxConstraints(
                                  minWidth: 28, minHeight: 28),
                              splashRadius: 16,
                            ),
                          ),
                        ),
                      ],
                    )
                  else ...[
                    _ProfileField(
                      label: 'Phone Number',
                      controller: _phoneCtrl,
                      icon: LucideIcons.phone,
                      validator: (v) {
                        if (v != null && v.trim().isNotEmpty) {
                          return FormValidators.validatePhone(v);
                        }
                        return null;
                      },
                      isDark: isDark,
                    ),
                    const SizedBox(height: 12),
                    _ProfileField(
                      label: 'Date of Birth',
                      controller: _dobCtrl,
                      icon: LucideIcons.calendar,
                      isDark: isDark,
                      onTap: _pickDateOfBirth,
                      suffixIcon: IconButton(
                        icon: const Icon(LucideIcons.calendar, size: 16),
                        color: const Color(0xFF6366F1),
                        tooltip: 'Select Date of Birth',
                        onPressed: _pickDateOfBirth,
                        padding: EdgeInsets.zero,
                        constraints:
                            const BoxConstraints(minWidth: 28, minHeight: 28),
                        splashRadius: 16,
                      ),
                    ),
                  ],
                  const SizedBox(height: 12),
                  _ProfileField(
                    label: 'About / Professional Bio',
                    controller: _aboutCtrl,
                    icon: LucideIcons.fileText,
                    maxLines: 3,
                    isDark: isDark,
                  ),
                ],
              );
            },
          ),
          const SizedBox(height: 24),
          Divider(
            color: isDark ? const Color(0xFF334155) : const Color(0xFFE2E8F0),
          ),
          const SizedBox(height: 20),

          // ── GROUP 2: EMPLOYMENT DETAILS ────────────────────────────────────
          _buildGroupHeader(
            title: 'EMPLOYMENT DETAILS',
            subtitle: 'Company-assigned administrative information (Read-Only)',
            isDark: isDark,
          ),
          const SizedBox(height: 16),
          LayoutBuilder(
            builder: (context, constraints) {
              final isWide = constraints.maxWidth >= 600;
              final empId = user?.employeeId?.isNotEmpty == true
                  ? user!.employeeId!
                  : (user != null ? 'EMP-${user.uid}' : '—');
              final position = user?.designation?.isNotEmpty == true
                  ? user!.designation!
                  : 'Staff';
              final department = user?.department?.isNotEmpty == true
                  ? user!.department!
                  : 'General';
              final rawJoining = user?.joiningDate;
              String displayJoining = '—';
              if (rawJoining != null && rawJoining.trim().isNotEmpty) {
                final dt = DateTime.tryParse(rawJoining.trim());
                displayJoining = dt != null
                    ? DateFormat('dd MMM yyyy').format(dt)
                    : rawJoining.trim();
              }
              final status =
                  user?.status?.isNotEmpty == true ? user!.status! : 'Active';
              final isInactive = status.toLowerCase() == 'inactive';
              final isOnLeave = status.toLowerCase() == 'on leave';
              final statusColor = isInactive
                  ? const Color(0xFFEF4444)
                  : isOnLeave
                      ? const Color(0xFFF59E0B)
                      : const Color(0xFF10B981);
              final u = user;
              final shiftInfo = (u != null && u.shiftType != null)
                  ? '${u.shiftType == "FULL_TIME" ? "Standard" : u.shiftType} (${u.targetHours ?? 8.0} Hours)'
                  : 'Standard (8.0 Hours)';

              if (isWide) {
                return Column(
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: _ProfileField(
                            label: 'Employee ID',
                            value: empId,
                            icon: LucideIcons.badgeCheck,
                            isReadOnly: true,
                            isDark: isDark,
                          ),
                        ),
                        const SizedBox(width: 16),
                        Expanded(
                          child: _ProfileField(
                            label: 'Designation / Title',
                            value: position,
                            icon: LucideIcons.briefcase,
                            isReadOnly: true,
                            isDark: isDark,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: _ProfileField(
                            label: 'Department',
                            value: department,
                            icon: LucideIcons.building,
                            isReadOnly: true,
                            isDark: isDark,
                          ),
                        ),
                        const SizedBox(width: 16),
                        Expanded(
                          child: _ProfileField(
                            label: 'Date of Joining',
                            value: displayJoining,
                            icon: LucideIcons.calendarDays,
                            isReadOnly: true,
                            isDark: isDark,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: _ProfileField(
                            label: 'Employment Status',
                            value: status,
                            icon: LucideIcons.activity,
                            badgeColor: statusColor,
                            isReadOnly: true,
                            isDark: isDark,
                          ),
                        ),
                        const SizedBox(width: 16),
                        Expanded(
                          child: _ProfileField(
                            label: 'Shift / Work Info',
                            value: shiftInfo,
                            icon: LucideIcons.clock,
                            isReadOnly: true,
                            isDark: isDark,
                          ),
                        ),
                      ],
                    ),
                  ],
                );
              } else {
                return Column(
                  children: [
                    _ProfileField(
                      label: 'Employee ID',
                      value: empId,
                      icon: LucideIcons.badgeCheck,
                      isReadOnly: true,
                      isDark: isDark,
                    ),
                    const SizedBox(height: 12),
                    _ProfileField(
                      label: 'Designation / Title',
                      value: position,
                      icon: LucideIcons.briefcase,
                      isReadOnly: true,
                      isDark: isDark,
                    ),
                    const SizedBox(height: 12),
                    _ProfileField(
                      label: 'Department',
                      value: department,
                      icon: LucideIcons.building,
                      isReadOnly: true,
                      isDark: isDark,
                    ),
                    const SizedBox(height: 12),
                    _ProfileField(
                      label: 'Date of Joining',
                      value: displayJoining,
                      icon: LucideIcons.calendarDays,
                      isReadOnly: true,
                      isDark: isDark,
                    ),
                    const SizedBox(height: 12),
                    _ProfileField(
                      label: 'Employment Status',
                      value: status,
                      icon: LucideIcons.activity,
                      badgeColor: statusColor,
                      isReadOnly: true,
                      isDark: isDark,
                    ),
                    const SizedBox(height: 12),
                    _ProfileField(
                      label: 'Shift / Work Info',
                      value: shiftInfo,
                      icon: LucideIcons.clock,
                      isReadOnly: true,
                      isDark: isDark,
                    ),
                  ],
                );
              }
            },
          ),
          const SizedBox(height: 24),
          Divider(
            color: isDark ? const Color(0xFF334155) : const Color(0xFFE2E8F0),
          ),
          const SizedBox(height: 20),

          // ── GROUP 3: EDUCATION & SKILLS ────────────────────────────────────
          _buildGroupHeader(
            title: 'EDUCATION & SKILLS',
            subtitle: 'Professional qualifications and technical competencies',
            isDark: isDark,
          ),
          const SizedBox(height: 16),
          if (user?.education?.isNotEmpty == true) ...[
            _ProfileField(
              label: 'Education',
              value: user!.education!,
              icon: LucideIcons.graduationCap,
              isReadOnly: true,
              isDark: isDark,
            ),
            const SizedBox(height: 14),
          ],

          // Skills Chips & Input
          Text(
            'Core Skills',
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w600,
              color: isDark ? Colors.white70 : const Color(0xFF334155),
            ),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: SizedBox(
                  height: _kProfileFieldHeight,
                  child: TextField(
                    controller: _skillInputCtrl,
                    style: TextStyle(
                      fontSize: 13.0,
                      color: isDark ? Colors.white : const Color(0xFF0F172A),
                    ),
                    decoration: InputDecoration(
                      hintText:
                          'Enter skill (e.g. Flutter, Python, PostgreSQL)',
                      hintStyle: TextStyle(
                        fontSize: 13.0,
                        color:
                            isDark ? Colors.white38 : const Color(0xFF94A3B8),
                      ),
                      filled: false,
                      fillColor: Colors.transparent,
                      hoverColor: Colors.transparent,
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 10,
                      ),
                      border: OutlineInputBorder(
                        borderRadius:
                            BorderRadius.circular(_kProfileFieldRadius),
                        borderSide: BorderSide(
                          color: isDark
                              ? const Color(0xFF334155)
                              : const Color(0xFFE2E8F0),
                        ),
                      ),
                      enabledBorder: OutlineInputBorder(
                        borderRadius:
                            BorderRadius.circular(_kProfileFieldRadius),
                        borderSide: BorderSide(
                          color: isDark
                              ? const Color(0xFF334155)
                              : const Color(0xFFE2E8F0),
                        ),
                      ),
                      focusedBorder: OutlineInputBorder(
                        borderRadius:
                            BorderRadius.circular(_kProfileFieldRadius),
                        borderSide: const BorderSide(
                          color: Color(0xFF6366F1),
                          width: 1.5,
                        ),
                      ),
                    ),
                    onSubmitted: (val) {
                      if (val.trim().isNotEmpty &&
                          !_skills.contains(val.trim())) {
                        setState(() {
                          _skills.add(val.trim());
                          _skillInputCtrl.clear();
                        });
                      }
                    },
                  ),
                ),
              ),
              const SizedBox(width: 12),
              _ProfileActionButton(
                onPressed: () {
                  final val = _skillInputCtrl.text.trim();
                  if (val.isNotEmpty && !_skills.contains(val)) {
                    setState(() {
                      _skills.add(val);
                      _skillInputCtrl.clear();
                    });
                  }
                },
                icon: LucideIcons.plus,
                label: 'Add',
                isDark: isDark,
              ),
            ],
          ),
          const SizedBox(height: 12),
          if (_skills.isEmpty)
            Text(
              'No skills added yet.',
              style: TextStyle(
                fontSize: 13,
                color: isDark ? Colors.white38 : const Color(0xFF94A3B8),
                fontStyle: FontStyle.italic,
              ),
            )
          else
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: _skills.map((skill) {
                return Chip(
                  label: Text(skill),
                  deleteIcon: const Icon(LucideIcons.x, size: 14),
                  onDeleted: () {
                    setState(() {
                      _skills.remove(skill);
                    });
                  },
                  backgroundColor:
                      const Color(0xFF6366F1).withValues(alpha: 0.12),
                  labelStyle: const TextStyle(
                    color: Color(0xFF6366F1),
                    fontWeight: FontWeight.w600,
                    fontSize: 12.5,
                  ),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(20),
                    side: BorderSide(
                      color: const Color(0xFF6366F1).withValues(alpha: 0.25),
                    ),
                  ),
                );
              }).toList(),
            ),
          const SizedBox(height: 24),
          Divider(
            color: isDark ? const Color(0xFF334155) : const Color(0xFFE2E8F0),
          ),
          const SizedBox(height: 20),

          // ── GROUP 4: SOCIAL PROFILES ───────────────────────────────────────
          _buildGroupHeader(
            title: 'SOCIAL PROFILES',
            subtitle:
                'Public profiles and portfolios (click launch icon to test)',
            isDark: isDark,
          ),
          const SizedBox(height: 16),
          LayoutBuilder(
            builder: (context, constraints) {
              final isWide = constraints.maxWidth >= 600;
              if (isWide) {
                return Column(
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: _ProfileField(
                            label: 'LinkedIn Profile URL',
                            controller: _linkedInCtrl,
                            icon: FontAwesomeIcons.linkedin,
                            hintText: 'https://linkedin.com/in/...',
                            isDark: isDark,
                            validator: (v) {
                              if (v != null && v.trim().isNotEmpty) {
                                return FormValidators.validateUrl(v,
                                    fieldName: 'LinkedIn Profile URL');
                              }
                              return null;
                            },
                            suffixIcon: _linkedInCtrl.text.trim().isNotEmpty
                                ? IconButton(
                                    icon: const Icon(LucideIcons.externalLink,
                                        size: 15),
                                    color: const Color(0xFF6366F1),
                                    tooltip: 'Open URL in browser',
                                    onPressed: () =>
                                        _launchUrl(_linkedInCtrl.text),
                                    padding: EdgeInsets.zero,
                                    constraints: const BoxConstraints(
                                        minWidth: 28, minHeight: 28),
                                    splashRadius: 16,
                                  )
                                : null,
                          ),
                        ),
                        const SizedBox(width: 16),
                        Expanded(
                          child: _ProfileField(
                            label: 'GitHub Profile URL',
                            controller: _githubCtrl,
                            icon: FontAwesomeIcons.github,
                            hintText: 'https://github.com/...',
                            isDark: isDark,
                            validator: (v) {
                              if (v != null && v.trim().isNotEmpty) {
                                return FormValidators.validateUrl(v,
                                    fieldName: 'GitHub Profile URL');
                              }
                              return null;
                            },
                            suffixIcon: _githubCtrl.text.trim().isNotEmpty
                                ? IconButton(
                                    icon: const Icon(LucideIcons.externalLink,
                                        size: 15),
                                    color: const Color(0xFF6366F1),
                                    tooltip: 'Open URL in browser',
                                    onPressed: () =>
                                        _launchUrl(_githubCtrl.text),
                                    padding: EdgeInsets.zero,
                                    constraints: const BoxConstraints(
                                        minWidth: 28, minHeight: 28),
                                    splashRadius: 16,
                                  )
                                : null,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: _ProfileField(
                            label: 'Instagram Profile URL',
                            controller: _instagramCtrl,
                            icon: FontAwesomeIcons.instagram,
                            hintText: 'https://instagram.com/...',
                            isDark: isDark,
                            validator: (v) {
                              if (v != null && v.trim().isNotEmpty) {
                                return FormValidators.validateUrl(v,
                                    fieldName: 'Instagram Profile URL');
                              }
                              return null;
                            },
                            suffixIcon: _instagramCtrl.text.trim().isNotEmpty
                                ? IconButton(
                                    icon: const Icon(LucideIcons.externalLink,
                                        size: 15),
                                    color: const Color(0xFF6366F1),
                                    tooltip: 'Open URL in browser',
                                    onPressed: () =>
                                        _launchUrl(_instagramCtrl.text),
                                    padding: EdgeInsets.zero,
                                    constraints: const BoxConstraints(
                                        minWidth: 28, minHeight: 28),
                                    splashRadius: 16,
                                  )
                                : null,
                          ),
                        ),
                        const SizedBox(width: 16),
                        const Spacer(),
                      ],
                    ),
                  ],
                );
              } else {
                return Column(
                  children: [
                    _ProfileField(
                      label: 'LinkedIn Profile URL',
                      controller: _linkedInCtrl,
                      icon: FontAwesomeIcons.linkedin,
                      hintText: 'https://linkedin.com/in/...',
                      isDark: isDark,
                      validator: (v) {
                        if (v != null && v.trim().isNotEmpty) {
                          return FormValidators.validateUrl(v,
                              fieldName: 'LinkedIn Profile URL');
                        }
                        return null;
                      },
                      suffixIcon: _linkedInCtrl.text.trim().isNotEmpty
                          ? IconButton(
                              icon: const Icon(LucideIcons.externalLink,
                                  size: 15),
                              color: const Color(0xFF6366F1),
                              tooltip: 'Open URL in browser',
                              onPressed: () => _launchUrl(_linkedInCtrl.text),
                              padding: EdgeInsets.zero,
                              constraints: const BoxConstraints(
                                  minWidth: 28, minHeight: 28),
                              splashRadius: 16,
                            )
                          : null,
                    ),
                    const SizedBox(height: 12),
                    _ProfileField(
                      label: 'GitHub Profile URL',
                      controller: _githubCtrl,
                      icon: FontAwesomeIcons.github,
                      hintText: 'https://github.com/...',
                      isDark: isDark,
                      validator: (v) {
                        if (v != null && v.trim().isNotEmpty) {
                          return FormValidators.validateUrl(v,
                              fieldName: 'GitHub Profile URL');
                        }
                        return null;
                      },
                      suffixIcon: _githubCtrl.text.trim().isNotEmpty
                          ? IconButton(
                              icon: const Icon(LucideIcons.externalLink,
                                  size: 15),
                              color: const Color(0xFF6366F1),
                              tooltip: 'Open URL in browser',
                              onPressed: () => _launchUrl(_githubCtrl.text),
                              padding: EdgeInsets.zero,
                              constraints: const BoxConstraints(
                                  minWidth: 28, minHeight: 28),
                              splashRadius: 16,
                            )
                          : null,
                    ),
                    const SizedBox(height: 12),
                    _ProfileField(
                      label: 'Instagram Profile URL',
                      controller: _instagramCtrl,
                      icon: FontAwesomeIcons.instagram,
                      hintText: 'https://instagram.com/...',
                      isDark: isDark,
                      validator: (v) {
                        if (v != null && v.trim().isNotEmpty) {
                          return FormValidators.validateUrl(v,
                              fieldName: 'Instagram Profile URL');
                        }
                        return null;
                      },
                      suffixIcon: _instagramCtrl.text.trim().isNotEmpty
                          ? IconButton(
                              icon: const Icon(LucideIcons.externalLink,
                                  size: 15),
                              color: const Color(0xFF6366F1),
                              tooltip: 'Open URL in browser',
                              onPressed: () => _launchUrl(_instagramCtrl.text),
                              padding: EdgeInsets.zero,
                              constraints: const BoxConstraints(
                                  minWidth: 28, minHeight: 28),
                              splashRadius: 16,
                            )
                          : null,
                    ),
                  ],
                );
              }
            },
          ),
          const SizedBox(height: 24),
          Divider(
            color: isDark ? const Color(0xFF334155) : const Color(0xFFE2E8F0),
          ),
          const SizedBox(height: 20),

          // ── GROUP 5: ACCOUNT DETAILS ───────────────────────────────────────
          _buildGroupHeader(
            title: 'ACCOUNT DETAILS',
            subtitle: 'Account security and credentials status',
            isDark: isDark,
          ),
          const SizedBox(height: 16),
          LayoutBuilder(
            builder: (context, constraints) {
              final isNarrow = constraints.maxWidth < 560;
              final lastChangedText = user?.passwordUpdatedAt != null
                  ? DateFormat('dd MMM yyyy, hh:mm a').format(
                      DateTime.tryParse(user!.passwordUpdatedAt!) ??
                          DateTime.now(),
                    )
                  : (user?.lastLoginAt != null
                      ? DateFormat('dd MMM yyyy, hh:mm a').format(
                          DateTime.tryParse(user!.lastLoginAt!) ??
                              DateTime.now(),
                        )
                      : 'Password configured');

              final content = Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: const Color(0xFF6366F1).withValues(alpha: 0.12),
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(
                      LucideIcons.shieldCheck,
                      color: Color(0xFF6366F1),
                      size: 20,
                    ),
                  ),
                  const SizedBox(width: 16),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'Password',
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          'Last changed: $lastChangedText',
                          style: TextStyle(
                            fontSize: 12,
                            color: isDark
                                ? Colors.white60
                                : const Color(0xFF64748B),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 16),
                  _ProfileActionButton(
                    onPressed: _showChangePasswordDialog,
                    icon: LucideIcons.keyRound,
                    label: 'Change Password',
                    isDark: isDark,
                  ),
                ],
              );

              return Container(
                padding: const EdgeInsets.all(18),
                decoration: BoxDecoration(
                  color: isDark
                      ? Colors.white.withValues(alpha: 0.02)
                      : Colors.transparent,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(
                    color: isDark
                        ? const Color(0xFF334155)
                        : const Color(0xFFE2E8F0),
                  ),
                ),
                child: isNarrow
                    ? Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Container(
                                padding: const EdgeInsets.all(10),
                                decoration: BoxDecoration(
                                  color: const Color(0xFF6366F1)
                                      .withValues(alpha: 0.12),
                                  shape: BoxShape.circle,
                                ),
                                child: const Icon(
                                  LucideIcons.shieldCheck,
                                  color: Color(0xFF6366F1),
                                  size: 20,
                                ),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    const Text(
                                      'Password',
                                      style: TextStyle(
                                        fontSize: 14,
                                        fontWeight: FontWeight.bold,
                                      ),
                                    ),
                                    const SizedBox(height: 2),
                                    Text(
                                      'Last changed: $lastChangedText',
                                      style: TextStyle(
                                        fontSize: 12,
                                        color: isDark
                                            ? Colors.white60
                                            : const Color(0xFF64748B),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 14),
                          SizedBox(
                            width: double.infinity,
                            child: _ProfileActionButton(
                              onPressed: _showChangePasswordDialog,
                              icon: LucideIcons.keyRound,
                              label: 'Change Password',
                              isDark: isDark,
                            ),
                          ),
                        ],
                      )
                    : content,
              );
            },
          ),
        ],
      ),
    );
  }

  // ── REUSABLE GROUP HEADER ──────────────────────────────────────────────────

  Widget _buildGroupHeader({
    required String title,
    required String subtitle,
    required bool isDark,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title,
          style: TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.w800,
            letterSpacing: 0.8,
            color: const Color(0xFF6366F1),
          ),
        ),
        const SizedBox(height: 3),
        Text(
          subtitle,
          style: TextStyle(
            fontSize: 12.5,
            color: isDark ? Colors.white60 : const Color(0xFF64748B),
          ),
        ),
      ],
    );
  }

  // ── REUSABLE DIALOG FIELD ──────────────────────────────────────────────────

  Widget _buildDialogField({
    required String label,
    required TextEditingController controller,
    required IconData icon,
    required bool isDark,
    String? Function(String?)? validator,
    bool obscureText = false,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: TextStyle(
            fontSize: 11.5,
            fontWeight: FontWeight.w600,
            color: isDark ? Colors.white70 : const Color(0xFF334155),
          ),
        ),
        const SizedBox(height: 5),
        TextFormField(
          controller: controller,
          validator: validator,
          obscureText: obscureText,
          cursorColor: const Color(0xFF6366F1),
          cursorWidth: 1.5,
          cursorRadius: const Radius.circular(1),
          style: TextStyle(
            color: isDark ? Colors.white : const Color(0xFF0F172A),
            fontSize: 13.0,
          ),
          decoration: InputDecoration(
            isDense: true,
            prefixIcon: Icon(icon, size: 16, color: const Color(0xFF6366F1)),
            prefixIconConstraints: const BoxConstraints(
              minWidth: 38,
              minHeight: 38,
            ),
            filled: false,
            fillColor: Colors.transparent,
            hoverColor: Colors.transparent,
            contentPadding: const EdgeInsets.symmetric(
              horizontal: 14,
              vertical: 9.5,
            ),
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(20),
              borderSide: BorderSide(
                color:
                    isDark ? const Color(0xFF334155) : const Color(0xFFE2E8F0),
              ),
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(20),
              borderSide: BorderSide(
                color:
                    isDark ? const Color(0xFF334155) : const Color(0xFFE2E8F0),
              ),
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(20),
              borderSide:
                  const BorderSide(color: Color(0xFF6366F1), width: 1.5),
            ),
            errorBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(20),
              borderSide:
                  const BorderSide(color: Color(0xFFEF4444), width: 1.2),
            ),
            focusedErrorBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(20),
              borderSide:
                  const BorderSide(color: Color(0xFFEF4444), width: 1.5),
            ),
            errorStyle: const TextStyle(
              fontSize: 10.5,
              height: 1.1,
            ),
          ),
        ),
      ],
    );
  }
}

// ── SHARED PROFILE FIELD CONSTANTS ───────────────────────────────────────────
const double _kProfileFieldHeight = 44.0;
const double _kProfileBioFieldHeight = 72.0;
const double _kProfileFieldRadius = 22.0;
const double _kProfileBioFieldRadius = 16.0;
const double _kProfileFieldHorizontalPadding = 16.0;
const double _kProfileIconSize = 16.0;

// ── SHARED COMPACT PROFILE ACTION BUTTON ─────────────────────────────────────
class _ProfileActionButton extends StatefulWidget {
  final VoidCallback? onPressed;
  final IconData icon;
  final String label;
  final bool isDark;

  const _ProfileActionButton({
    required this.onPressed,
    required this.icon,
    required this.label,
    required this.isDark,
  });

  @override
  State<_ProfileActionButton> createState() => _ProfileActionButtonState();
}

class _ProfileActionButtonState extends State<_ProfileActionButton> {
  bool _isHovered = false;
  bool _isPressed = false;

  @override
  Widget build(BuildContext context) {
    const primaryColor = Color(0xFF6366F1);

    final bgColor = widget.isDark
        ? (_isPressed
            ? primaryColor.withValues(alpha: 0.20)
            : (_isHovered
                ? primaryColor.withValues(alpha: 0.14)
                : primaryColor.withValues(alpha: 0.08)))
        : (_isPressed
            ? primaryColor.withValues(alpha: 0.14)
            : (_isHovered
                ? primaryColor.withValues(alpha: 0.08)
                : primaryColor.withValues(alpha: 0.04)));

    final borderColor = widget.isDark
        ? (_isHovered
            ? primaryColor.withValues(alpha: 0.45)
            : primaryColor.withValues(alpha: 0.25))
        : (_isHovered
            ? primaryColor.withValues(alpha: 0.50)
            : primaryColor.withValues(alpha: 0.28));

    return MouseRegion(
      cursor: widget.onPressed != null
          ? SystemMouseCursors.click
          : SystemMouseCursors.basic,
      onEnter: (_) => setState(() => _isHovered = true),
      onExit: (_) => setState(() {
        _isHovered = false;
        _isPressed = false;
      }),
      child: GestureDetector(
        onTapDown: (_) => setState(() => _isPressed = true),
        onTapUp: (_) => setState(() => _isPressed = false),
        onTapCancel: () => setState(() => _isPressed = false),
        onTap: widget.onPressed,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          curve: Curves.easeOut,
          height: _kProfileFieldHeight,
          padding: const EdgeInsets.symmetric(horizontal: 16),
          decoration: BoxDecoration(
            color: bgColor,
            borderRadius: BorderRadius.circular(_kProfileFieldRadius),
            border: Border.all(
              color: borderColor,
              width: 1.2,
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Icon(
                widget.icon,
                size: 16,
                color: primaryColor,
              ),
              const SizedBox(width: 6),
              Text(
                widget.label,
                style: const TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                  color: primaryColor,
                  letterSpacing: 0.2,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ── SHARED COMPACT PROFILE FIELD WIDGET ──────────────────────────────────────
class _ProfileField extends StatefulWidget {
  final String label;
  final TextEditingController? controller;
  final String? value;
  final dynamic icon;
  final bool isDark;
  final bool isReadOnly;
  final Color? badgeColor;
  final String? Function(String?)? validator;
  final Widget? suffixIcon;
  final int maxLines;
  final String? hintText;
  final VoidCallback? onTap;

  const _ProfileField({
    required this.label,
    this.controller,
    this.value,
    required this.icon,
    required this.isDark,
    this.isReadOnly = false,
    this.badgeColor,
    this.validator,
    this.suffixIcon,
    this.maxLines = 1,
    this.hintText,
    this.onTap,
  });

  @override
  State<_ProfileField> createState() => _ProfileFieldState();
}

class _ProfileFieldState extends State<_ProfileField> {
  bool _isHovered = false;
  bool _isFocused = false;
  late final FocusNode _focusNode;
  FormFieldState<String>? _fieldState;

  @override
  void initState() {
    super.initState();
    _focusNode = FocusNode();
    _focusNode.addListener(_onFocusChange);
    widget.controller?.addListener(_onControllerChange);
  }

  void _onFocusChange() {
    if (mounted && _isFocused != _focusNode.hasFocus) {
      setState(() {
        _isFocused = _focusNode.hasFocus;
      });
    }
  }

  void _onControllerChange() {
    if (widget.controller != null && _fieldState != null) {
      if (_fieldState!.value != widget.controller!.text) {
        _fieldState!.didChange(widget.controller!.text);
      }
    }
  }

  @override
  void didUpdateWidget(covariant _ProfileField oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      oldWidget.controller?.removeListener(_onControllerChange);
      widget.controller?.addListener(_onControllerChange);
    }
  }

  @override
  void dispose() {
    widget.controller?.removeListener(_onControllerChange);
    _focusNode.removeListener(_onFocusChange);
    _focusNode.dispose();
    super.dispose();
  }

  Widget _buildLeadingIcon() {
    const iconSize = _kProfileIconSize;
    const iconColor = Color(0xFF6366F1);
    final iconWidget = widget.icon is IconData
        ? Icon(widget.icon as IconData, size: iconSize, color: iconColor)
        : FaIcon(widget.icon, size: iconSize, color: iconColor);

    return SizedBox(
      width: 18,
      height: 18,
      child: Center(child: iconWidget),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (widget.isReadOnly) {
      return MouseRegion(
        cursor: SystemMouseCursors.basic,
        onEnter: (_) {
          if (!_isHovered) setState(() => _isHovered = true);
        },
        onExit: (_) {
          if (_isHovered) setState(() => _isHovered = false);
        },
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 120),
          curve: Curves.easeOutCubic,
          height: _kProfileFieldHeight,
          padding: const EdgeInsets.symmetric(
            horizontal: _kProfileFieldHorizontalPadding,
          ),
          decoration: BoxDecoration(
            color: Colors.transparent,
            borderRadius: BorderRadius.circular(_kProfileFieldRadius),
            border: Border.all(
              color: widget.isDark
                  ? (_isHovered
                      ? const Color(0xFF475569)
                      : const Color(0xFF334155))
                  : (_isHovered
                      ? const Color(0xFFCBD5E1)
                      : const Color(0xFFE2E8F0)),
              width: 1.0,
            ),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              _buildLeadingIcon(),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      widget.label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 10.5,
                        fontWeight: FontWeight.w500,
                        color: widget.isDark
                            ? Colors.white54
                            : const Color(0xFF64748B),
                        height: 1.1,
                      ),
                    ),
                    const SizedBox(height: 1),
                    if (widget.badgeColor != null)
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Container(
                            width: 6,
                            height: 6,
                            decoration: BoxDecoration(
                              color: widget.badgeColor,
                              shape: BoxShape.circle,
                            ),
                          ),
                          const SizedBox(width: 6),
                          Flexible(
                            child: Text(
                              widget.value ?? '—',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 13.0,
                                fontWeight: FontWeight.w600,
                                color: widget.badgeColor,
                                height: 1.15,
                              ),
                            ),
                          ),
                        ],
                      )
                    else
                      Text(
                        widget.value ?? '—',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 13.0,
                          fontWeight: FontWeight.w600,
                          color: widget.isDark
                              ? Colors.white
                              : const Color(0xFF0F172A),
                          height: 1.15,
                        ),
                      ),
                  ],
                ),
              ),
              Icon(
                LucideIcons.lock,
                size: 13,
                color: widget.isDark ? Colors.white24 : Colors.black26,
              ),
            ],
          ),
        ),
      );
    }

    final isMultiline = widget.maxLines > 1;
    final double fieldHeight =
        isMultiline ? _kProfileBioFieldHeight : _kProfileFieldHeight;
    final fieldRadius =
        isMultiline ? _kProfileBioFieldRadius : _kProfileFieldRadius;

    return FormField<String>(
      validator: widget.validator != null
          ? (_) => widget.validator!(widget.controller?.text)
          : null,
      initialValue: widget.controller?.text,
      builder: (FormFieldState<String> fieldState) {
        _fieldState = fieldState;
        final hasError = fieldState.hasError;

        final borderColor = hasError
            ? const Color(0xFFEF4444)
            : (_isFocused
                ? const Color(0xFF6366F1)
                : (_isHovered
                    ? (widget.isDark
                        ? const Color(0xFF475569)
                        : const Color(0xFFCBD5E1))
                    : (widget.isDark
                        ? const Color(0xFF334155)
                        : const Color(0xFFE2E8F0))));

        const bgColor = Colors.transparent;

        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            MouseRegion(
              cursor: widget.onTap != null
                  ? SystemMouseCursors.click
                  : SystemMouseCursors.text,
              onEnter: (_) {
                if (!_isHovered) setState(() => _isHovered = true);
              },
              onExit: (_) {
                if (_isHovered) setState(() => _isHovered = false);
              },
              child: GestureDetector(
                behavior: HitTestBehavior.translucent,
                onTapDown: (_) {
                  if (!_focusNode.hasFocus) {
                    _focusNode.requestFocus();
                  }
                },
                onTap: () {
                  if (!_focusNode.hasFocus) {
                    _focusNode.requestFocus();
                  }
                  widget.onTap?.call();
                },
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 120),
                  curve: Curves.easeOutCubic,
                  height: fieldHeight,
                  padding: const EdgeInsets.symmetric(
                    horizontal: _kProfileFieldHorizontalPadding,
                  ),
                  decoration: BoxDecoration(
                    color: bgColor,
                    borderRadius: BorderRadius.circular(fieldRadius),
                    border: Border.all(
                      color: borderColor,
                      width: (_isFocused || hasError) ? 1.3 : 1.0,
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: _isFocused
                            ? const Color(0xFF6366F1).withValues(alpha: 0.10)
                            : Colors.transparent,
                        blurRadius: _isFocused ? 4 : 0,
                        offset: const Offset(0, 1),
                      ),
                    ],
                  ),
                  child: Row(
                    crossAxisAlignment: isMultiline
                        ? CrossAxisAlignment.start
                        : CrossAxisAlignment.center,
                    children: [
                      Padding(
                        padding: EdgeInsets.only(top: isMultiline ? 8.0 : 0.0),
                        child: _buildLeadingIcon(),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          mainAxisAlignment: isMultiline
                              ? MainAxisAlignment.start
                              : MainAxisAlignment.center,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            if (isMultiline) const SizedBox(height: 6),
                            Text(
                              widget.label,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 10.5,
                                fontWeight: FontWeight.w500,
                                color: hasError
                                    ? const Color(0xFFEF4444)
                                    : (_isFocused
                                        ? const Color(0xFF6366F1)
                                        : (widget.isDark
                                            ? Colors.white54
                                            : const Color(0xFF64748B))),
                                height: 1.1,
                              ),
                            ),
                            const SizedBox(height: 1),
                            if (isMultiline)
                              Expanded(
                                child: TextField(
                                  controller: widget.controller,
                                  focusNode: _focusNode,
                                  maxLines: null,
                                  expands: true,
                                  textInputAction: TextInputAction.newline,
                                  cursorColor: const Color(0xFF6366F1),
                                  cursorWidth: 1.5,
                                  cursorRadius: const Radius.circular(1.0),
                                  onChanged: (val) {
                                    fieldState.didChange(val);
                                  },
                                  style: TextStyle(
                                    fontSize: 13.0,
                                    fontWeight: FontWeight.w500,
                                    color: widget.isDark
                                        ? Colors.white
                                        : const Color(0xFF0F172A),
                                    height: 1.2,
                                  ),
                                  decoration: InputDecoration(
                                    isDense: true,
                                    isCollapsed: true,
                                    filled: false,
                                    fillColor: Colors.transparent,
                                    hoverColor: Colors.transparent,
                                    contentPadding: EdgeInsets.zero,
                                    border: InputBorder.none,
                                    enabledBorder: InputBorder.none,
                                    focusedBorder: InputBorder.none,
                                    disabledBorder: InputBorder.none,
                                    errorBorder: InputBorder.none,
                                    hintText: widget.hintText,
                                    hintStyle: TextStyle(
                                      fontSize: 13.0,
                                      color: widget.isDark
                                          ? Colors.white38
                                          : const Color(0xFF94A3B8),
                                    ),
                                  ),
                                ),
                              )
                            else
                              TextField(
                                controller: widget.controller,
                                focusNode: _focusNode,
                                maxLines: 1,
                                textInputAction: TextInputAction.next,
                                cursorColor: const Color(0xFF6366F1),
                                cursorWidth: 1.5,
                                cursorRadius: const Radius.circular(1.0),
                                onSubmitted: (_) =>
                                    FocusScope.of(context).nextFocus(),
                                onChanged: (val) {
                                  fieldState.didChange(val);
                                },
                                style: TextStyle(
                                  fontSize: 13.0,
                                  fontWeight: FontWeight.w500,
                                  color: widget.isDark
                                      ? Colors.white
                                      : const Color(0xFF0F172A),
                                  height: 1.15,
                                ),
                                decoration: InputDecoration(
                                  isDense: true,
                                  isCollapsed: true,
                                  filled: false,
                                  fillColor: Colors.transparent,
                                  hoverColor: Colors.transparent,
                                  contentPadding: EdgeInsets.zero,
                                  border: InputBorder.none,
                                  enabledBorder: InputBorder.none,
                                  focusedBorder: InputBorder.none,
                                  disabledBorder: InputBorder.none,
                                  errorBorder: InputBorder.none,
                                  hintText: widget.hintText,
                                  hintStyle: TextStyle(
                                    fontSize: 13.0,
                                    color: widget.isDark
                                        ? Colors.white38
                                        : const Color(0xFF94A3B8),
                                  ),
                                ),
                              ),
                            if (isMultiline) const SizedBox(height: 6),
                          ],
                        ),
                      ),
                      if (widget.suffixIcon != null) ...[
                        const SizedBox(width: 6),
                        widget.suffixIcon!,
                      ],
                    ],
                  ),
                ),
              ),
            ),
            if (hasError)
              Padding(
                padding: const EdgeInsets.only(left: 16, top: 4),
                child: Text(
                  fieldState.errorText ?? '',
                  style: const TextStyle(
                    fontSize: 11,
                    color: Color(0xFFEF4444),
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
