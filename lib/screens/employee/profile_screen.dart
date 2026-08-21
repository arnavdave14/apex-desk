import 'dart:typed_data';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/legacy.dart' show StateNotifierProvider;
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:file_picker/file_picker.dart';

import '../../theme/app_colors.dart';
import '../../animations/fade_slide_transition.dart';
import '../../animations/hover_scale_wrapper.dart';
import '../../providers/auth_provider.dart';
import '../../providers/profile_provider.dart';
import '../admin/admin_profile_screen.dart';

class ProfilePage extends ConsumerStatefulWidget {
  final String userRole;
  const ProfilePage({super.key, required this.userRole});

  @override
  ConsumerState<ProfilePage> createState() => _ProfilePageState();
}

class _ProfilePageState extends ConsumerState<ProfilePage> {
  // Returns the provider appropriate for this role — zero data leakage.
  StateNotifierProvider<ProfileNotifier, ProfileData> get _provider =>
      widget.userRole.toLowerCase().contains('admin')
          ? adminProfileProvider
          : employeeProfileProvider;
  late TextEditingController _nameCtrl;
  late TextEditingController _emailCtrl;
  late TextEditingController _phoneCtrl;
  late TextEditingController _positionCtrl;
  late TextEditingController _bioCtrl;

  // Social Links
  late TextEditingController _twitterCtrl;
  late TextEditingController _instagramCtrl;
  late TextEditingController _linkedInCtrl;
  late TextEditingController _githubCtrl;

  // Skills
  List<String> _skills = [];
  final TextEditingController _skillInputCtrl = TextEditingController();

  String? _imagePath;
  Uint8List? _imageBytes;

  bool _hasUnsavedChanges = false;

  @override
  void initState() {
    super.initState();
    final profile = ref.read(_provider);
    final currentUser = ref.read(currentUserProvider).asData?.value;
    final initialName = (currentUser != null && currentUser.name.trim().isNotEmpty)
        ? currentUser.name.trim()
        : profile.name;
    final initialEmail = (currentUser != null && currentUser.email.trim().isNotEmpty)
        ? currentUser.email.trim()
        : profile.email;
    _nameCtrl = TextEditingController(text: initialName);
    _emailCtrl = TextEditingController(text: initialEmail);
    _phoneCtrl = TextEditingController(text: profile.phone);
    _positionCtrl = TextEditingController(text: profile.position);
    _bioCtrl = TextEditingController(text: profile.bio);

    _twitterCtrl = TextEditingController(
      text: profile.socialLinks['twitter'] ?? '',
    );
    _instagramCtrl = TextEditingController(
      text: profile.socialLinks['instagram'] ?? '',
    );
    _linkedInCtrl = TextEditingController(
      text: profile.socialLinks['linkedin'] ?? '',
    );
    _githubCtrl = TextEditingController(
      text: profile.socialLinks['github'] ?? '',
    );

    _skills = List.from(profile.skills);

    _imagePath = profile.imagePath;
    _imageBytes = profile.imageBytes;

    // Add listeners to mark as unsaved
    void markUnsaved() {
      if (!_hasUnsavedChanges) setState(() => _hasUnsavedChanges = true);
    }

    _nameCtrl.addListener(markUnsaved);
    _emailCtrl.addListener(markUnsaved);
    _phoneCtrl.addListener(markUnsaved);
    _positionCtrl.addListener(markUnsaved);
    _bioCtrl.addListener(markUnsaved);
    _twitterCtrl.addListener(markUnsaved);
    _instagramCtrl.addListener(markUnsaved);
    _linkedInCtrl.addListener(markUnsaved);
    _githubCtrl.addListener(markUnsaved);
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _emailCtrl.dispose();
    _phoneCtrl.dispose();
    _positionCtrl.dispose();
    _bioCtrl.dispose();
    _twitterCtrl.dispose();
    _instagramCtrl.dispose();
    _linkedInCtrl.dispose();
    _githubCtrl.dispose();
    _skillInputCtrl.dispose();
    super.dispose();
  }

  Future<void> _pickImage() async {
    final result = await FilePicker.pickFiles(
      type: FileType.image,
      withData: true,
    );
    if (!mounted) return;

    if (result != null) {
      setState(() {
        _imagePath = result.files.single.path;
        _imageBytes = result.files.single.bytes;
        _hasUnsavedChanges = true;
      });
    }
  }

  void _addSkill(String skill) {
    if (skill.trim().isNotEmpty && !_skills.contains(skill.trim())) {
      setState(() {
        _skills.add(skill.trim());
        _hasUnsavedChanges = true;
      });
    }
    _skillInputCtrl.clear();
  }

  void _removeSkill(String skill) {
    setState(() {
      _skills.remove(skill);
      _hasUnsavedChanges = true;
    });
  }

  void _saveChanges() {
    final updated = ref.read(_provider).copyWith(
      name: _nameCtrl.text.trim(),
      email: _emailCtrl.text.trim(),
      phone: _phoneCtrl.text.trim(),
      position: _positionCtrl.text.trim(),
      bio: _bioCtrl.text.trim(),
      imagePath: _imagePath,
      imageBytes: _imageBytes,
      skills: _skills,
      socialLinks: {
        'twitter': _twitterCtrl.text.trim(),
        'instagram': _instagramCtrl.text.trim(),
        'linkedin': _linkedInCtrl.text.trim(),
        'github': _githubCtrl.text.trim(),
      },
    );

    ref.read(_provider.notifier).updateProfile(updated);

    if (widget.userRole.toLowerCase().contains('admin')) {
      ref.read(adminProfileProvider.notifier).updateProfile(updated);
    } else {
      ref.read(employeeProfileProvider.notifier).updateProfile(updated);
    }

    setState(() => _hasUnsavedChanges = false);

    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Profile updated successfully!'),
        backgroundColor: AppColors.success,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (widget.userRole.toLowerCase().contains('admin')) {
      return const AdminProfileScreen();
    }
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Scaffold(
      backgroundColor: Colors.transparent,
      body: Stack(
        children: [
          SingleChildScrollView(
            padding: const EdgeInsets.only(
              left: 32,
              right: 32,
              top: 32,
              bottom: 100,
            ),
            child: FadeSlideTransition(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Header Title
                  Row(
                    children: [
                      HoverScaleWrapper(
                        scaleOffset: 0.1,
                        onTap: () => Navigator.pop(context),
                        child: Container(
                          padding: const EdgeInsets.all(10),
                          decoration: BoxDecoration(
                            color: isDark
                                ? Colors.white12
                                : Colors.black.withValues(alpha: 0.05),
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Icon(
                            LucideIcons.arrowLeft,
                            size: 20,
                            color: isDark
                                ? Colors.white
                                : AppColors.textPrimaryLight,
                          ),
                        ),
                      ),
                      const SizedBox(width: 16),
                      Text(
                        "My Profile",
                        style: Theme.of(context).textTheme.headlineMedium
                            ?.copyWith(
                              fontWeight: FontWeight.bold,
                              color: isDark
                                  ? Colors.white
                                  : AppColors.textPrimaryLight,
                            ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 32),

                  // Main Content Layout
                  LayoutBuilder(
                    builder: (context, constraints) {
                      final isDesktop = constraints.maxWidth > 900;

                      if (isDesktop) {
                        return Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(flex: 5, child: _buildLeftColumn(isDark)),
                            const SizedBox(width: 32),
                            Expanded(flex: 7, child: _buildRightColumn(isDark)),
                          ],
                        );
                      }

                      return Column(
                        children: [
                          _buildLeftColumn(isDark),
                          const SizedBox(height: 32),
                          _buildRightColumn(isDark),
                        ],
                      );
                    },
                  ),
                ],
              ),
            ),
          ),

          // Sticky Bottom Action Bar
          if (_hasUnsavedChanges)
            Positioned(
              bottom: 24,
              left: 32,
              right: 32,
              child: FadeSlideTransition(
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 24,
                    vertical: 16,
                  ),
                  decoration: BoxDecoration(
                    color: isDark ? AppColors.surfaceDark : Colors.white,
                    borderRadius: BorderRadius.circular(20),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.2),
                        blurRadius: 20,
                        offset: const Offset(0, 10),
                      ),
                    ],
                    border: Border.all(
                      color: isDark
                          ? Colors.white12
                          : Colors.grey.withValues(alpha: 0.2),
                    ),
                  ),
                  child: Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(8),
                        decoration: BoxDecoration(
                          color: AppColors.warning.withValues(alpha: 0.1),
                          shape: BoxShape.circle,
                        ),
                        child: const Icon(
                          LucideIcons.alertCircle,
                          color: AppColors.warning,
                          size: 20,
                        ),
                      ),
                      const SizedBox(width: 16),
                      Expanded(
                        child: Text(
                          "You have unsaved changes.",
                          style: TextStyle(
                            fontWeight: FontWeight.w600,
                            color: isDark
                                ? Colors.white
                                : AppColors.textPrimaryLight,
                          ),
                        ),
                      ),
                      TextButton(
                        onPressed: () {
                          // Reset all controllers from the provider snapshot
                          final profile = ref.read(_provider);
                          _nameCtrl.text = profile.name;
                          _emailCtrl.text = profile.email;
                          _phoneCtrl.text = profile.phone;
                          _positionCtrl.text = profile.position;
                          _bioCtrl.text = profile.bio;
                          _twitterCtrl.text =
                              profile.socialLinks['twitter'] ?? '';
                          _instagramCtrl.text =
                              profile.socialLinks['instagram'] ?? '';
                          _linkedInCtrl.text =
                              profile.socialLinks['linkedin'] ?? '';
                          _githubCtrl.text =
                              profile.socialLinks['github'] ?? '';
                          setState(() {
                            _skills = List.from(profile.skills);
                            _imagePath = profile.imagePath;
                            _imageBytes = profile.imageBytes;
                            _hasUnsavedChanges = false;
                          });
                        },
                        child: const Text(
                          "Cancel",
                          style: TextStyle(color: Colors.grey),
                        ),
                      ),
                      const SizedBox(width: 12),
                      ElevatedButton.icon(
                        onPressed: _saveChanges,
                        icon: const Icon(LucideIcons.save, size: 16),
                        label: const Text("Save Changes"),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: AppColors.primary,
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 20,
                            vertical: 12,
                          ),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  // --- LEFT COLUMN ---
  Widget _buildLeftColumn(bool isDark) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _buildProfileHeaderCard(isDark),
        const SizedBox(height: 32),
        _buildPersonalInfoCard(isDark),
      ],
    );
  }

  Widget _buildProfileHeaderCard(bool isDark) {
    return Container(
      decoration: _cardDecoration(isDark),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Top Banner
          Container(
            height: 120,
            decoration: const BoxDecoration(
              borderRadius: BorderRadius.only(
                topLeft: Radius.circular(16),
                topRight: Radius.circular(16),
              ),
              gradient: LinearGradient(
                colors: [
                  Color(0xFF8B5CF6),
                  Color(0xFFF43F5E),
                  Color(0xFFFBBF24),
                ],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
            ),
            child: Stack(
              children: [
                Positioned(
                  top: 16,
                  right: 16,
                  child: HoverScaleWrapper(
                    scaleOffset: 0.1,
                    onTap: () {},
                    child: Container(
                      padding: const EdgeInsets.all(8),
                      decoration: const BoxDecoration(
                        color: Colors.white24,
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(
                        LucideIcons.pencil,
                        color: Colors.white,
                        size: 16,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),

          // Profile Avatar overlapping banner
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 24),
            child: Transform.translate(
              offset: const Offset(0, -40),
              child: Stack(
                children: [
                  Container(
                    width: 100,
                    height: 100,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: isDark ? AppColors.surfaceDark : Colors.white,
                      border: Border.all(
                        color: isDark ? AppColors.surfaceDark : Colors.white,
                        width: 4,
                      ),
                      image: _imageBytes != null
                          ? DecorationImage(
                              image: MemoryImage(_imageBytes!),
                              fit: BoxFit.cover,
                            )
                          : _imagePath != null
                          ? DecorationImage(
                              image: FileImage(File(_imagePath!)),
                              fit: BoxFit.cover,
                            )
                          : null,
                    ),
                    child: _imageBytes == null && _imagePath == null
                        ? const Icon(
                            LucideIcons.user,
                            size: 40,
                            color: AppColors.primary,
                          )
                        : null,
                  ),
                ],
              ),
            ),
          ),

          // Info and actions
          Padding(
            padding: const EdgeInsets.only(left: 24, right: 24, bottom: 24),
            child: Transform.translate(
              offset: const Offset(0, -20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    ref.watch(_provider).name.isEmpty
                        ? "Your Name"
                        : ref.watch(_provider).name,
                    style: const TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 20,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    widget.userRole == 'Admin'
                        ? 'System Administrator'
                        : (ref.watch(_provider).position.isEmpty
                              ? 'Senior Developer'
                              : ref.watch(_provider).position),
                    style: TextStyle(
                      color: isDark ? Colors.grey[400] : Colors.grey[600],
                      fontSize: 14,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                  const SizedBox(height: 16),
                  const Text(
                    "Your Photo",
                    style: TextStyle(fontWeight: FontWeight.bold, fontSize: 18),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    "This will be displayed on your profile",
                    style: TextStyle(
                      color: isDark ? Colors.grey[400] : Colors.grey[600],
                      fontSize: 13,
                    ),
                  ),
                  const SizedBox(height: 24),
                  Row(
                    children: [
                      OutlinedButton(
                        onPressed: _pickImage,
                        style: OutlinedButton.styleFrom(
                          foregroundColor: isDark
                              ? Colors.white
                              : AppColors.primary,
                          side: BorderSide(
                            color: isDark
                                ? Colors.white30
                                : AppColors.primary.withValues(alpha: 0.5),
                          ),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(10),
                          ),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 20,
                            vertical: 12,
                          ),
                        ),
                        child: const Text("Upload New"),
                      ),
                      const SizedBox(width: 12),
                      ElevatedButton(
                        onPressed: _saveChanges,
                        style: ElevatedButton.styleFrom(
                          backgroundColor: AppColors.primary,
                          foregroundColor: Colors.white,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(10),
                          ),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 24,
                            vertical: 12,
                          ),
                        ),
                        child: const Text("Save"),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildPersonalInfoCard(bool isDark) {
    return Container(
      padding: const EdgeInsets.all(24),
      decoration: _cardDecoration(isDark),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            "Personal information",
            style: TextStyle(fontWeight: FontWeight.bold, fontSize: 18),
          ),
          const SizedBox(height: 24),
          _buildFormInput(
            controller: _nameCtrl,
            label: "Full Name",
            icon: LucideIcons.userCircle,
            isDark: isDark,
          ),
          const SizedBox(height: 20),
          _buildFormInput(
            controller: _emailCtrl,
            label: "Email address",
            icon: LucideIcons.mail,
            isDark: isDark,
          ),
          const SizedBox(height: 20),
          _buildFormInput(
            controller: _phoneCtrl,
            label: "Mobile number",
            icon: LucideIcons.phone,
            isDark: isDark,
            prefixText: "🇮🇳 +91", // Add a subtle country code indicator
          ),
          const SizedBox(height: 20),
          _buildFormInput(
            controller: _positionCtrl,
            label: "Role",
            icon: LucideIcons.briefcase,
            isDark: isDark,
            readOnly:
                true, // Assuming this is an employee view where roles are fixed by admin
          ),
        ],
      ),
    );
  }

  // --- RIGHT COLUMN ---
  Widget _buildRightColumn(bool isDark) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _buildBioCard(isDark),
        const SizedBox(height: 24),
        widget.userRole == 'Admin'
            ? _buildRolePermissionsCard(isDark)
            : _buildSkillsCard(isDark),
        const SizedBox(height: 24),
        _buildSocialLinksCard(isDark),
        if (widget.userRole == 'Admin') ...[
          const SizedBox(height: 24),
          _buildSecuritySettingsCard(isDark),
        ],
      ],
    );
  }

  Widget _buildSecuritySettingsCard(bool isDark) {
    return Container(
      padding: const EdgeInsets.all(24),
      decoration: _cardDecoration(isDark),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            "Security Settings",
            style: TextStyle(fontWeight: FontWeight.bold, fontSize: 18),
          ),
          const SizedBox(height: 20),
          Material(
            color: Colors.transparent,
            child: ListTile(
              contentPadding: EdgeInsets.zero,
              leading: Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: AppColors.primary.withValues(alpha: 0.1),
                  shape: BoxShape.circle,
                ),
                child: const Icon(LucideIcons.lock, color: AppColors.primary),
              ),
              title: const Text(
                "Change Password",
                style: TextStyle(fontWeight: FontWeight.w600),
              ),
              subtitle: const Text("Update your account password"),
              trailing: const Icon(LucideIcons.chevronRight),
              onTap: () {},
            ),
          ),
          const Divider(height: 32),
          Material(
            color: Colors.transparent,
            child: ListTile(
              contentPadding: EdgeInsets.zero,
              leading: Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: AppColors.success.withValues(alpha: 0.1),
                  shape: BoxShape.circle,
                ),
                child: const Icon(
                  LucideIcons.shieldCheck,
                  color: AppColors.success,
                ),
              ),
              title: const Text(
                "Two-Factor Authentication (2FA)",
                style: TextStyle(fontWeight: FontWeight.w600),
              ),
              subtitle: const Text("Secure your account with 2FA"),
              trailing: Switch(value: true, onChanged: (v) {}),
              onTap: () {},
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildRolePermissionsCard(bool isDark) {
    final badges = [
      'Super Admin',
      'Full Access',
      'Payroll Management',
      'Employee Admin',
    ];
    return Container(
      padding: const EdgeInsets.all(24),
      decoration: _cardDecoration(isDark),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            "Role & Permissions",
            style: TextStyle(fontWeight: FontWeight.bold, fontSize: 18),
          ),
          const SizedBox(height: 20),
          Wrap(
            spacing: 8,
            runSpacing: 12,
            children: badges.map((badge) {
              return Chip(
                label: Text(badge),
                labelStyle: const TextStyle(
                  color: AppColors.primary,
                  fontWeight: FontWeight.w600,
                  fontSize: 13,
                ),
                backgroundColor: AppColors.primary.withValues(alpha: 0.1),
                side: BorderSide.none,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(8),
                ),
              );
            }).toList(),
          ),
        ],
      ),
    );
  }

  Widget _buildBioCard(bool isDark) {
    return Container(
      padding: const EdgeInsets.all(24),
      decoration: _cardDecoration(isDark),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            "Bio",
            style: TextStyle(fontWeight: FontWeight.bold, fontSize: 18),
          ),
          const SizedBox(height: 16),
          _buildFormInput(
            controller: _bioCtrl,
            label: "",
            icon: null,
            isDark: isDark,
            maxLines: 5,
            hintText:
                "Hey, I'm a product designer specialized in user interface designs...",
          ),
        ],
      ),
    );
  }

  Widget _buildSkillsCard(bool isDark) {
    return Container(
      padding: const EdgeInsets.all(24),
      decoration: _cardDecoration(isDark),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            "Industry / Interests",
            style: TextStyle(fontWeight: FontWeight.bold, fontSize: 18),
          ),
          const SizedBox(height: 20),
          Wrap(
            spacing: 8,
            runSpacing: 12,
            children: _skills.map((skill) {
              return Chip(
                label: Text(skill),
                labelStyle: const TextStyle(
                  color: AppColors.primary,
                  fontWeight: FontWeight.w600,
                  fontSize: 13,
                ),
                backgroundColor: AppColors.primary.withValues(alpha: 0.1),
                side: BorderSide.none,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(8),
                ),
                deleteIcon: const Icon(
                  LucideIcons.x,
                  size: 14,
                  color: AppColors.primary,
                ),
                onDeleted: () => _removeSkill(skill),
              );
            }).toList(),
          ),
          const SizedBox(height: 20),

          // Add More Field
          Row(
            children: [
              Expanded(
                child: _buildFormInput(
                  controller: _skillInputCtrl,
                  label: "",
                  icon: LucideIcons.tag,
                  isDark: isDark,
                  hintText: "Add a new skill...",
                  onSubmitted: _addSkill,
                ),
              ),
              const SizedBox(width: 12),
              OutlinedButton.icon(
                onPressed: () => _addSkill(_skillInputCtrl.text),
                icon: const Icon(LucideIcons.plus, size: 16),
                label: const Text("Add"),
                style: OutlinedButton.styleFrom(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 16,
                  ),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                  side: BorderSide(
                    color: isDark
                        ? Colors.white12
                        : Colors.grey.withValues(alpha: 0.2),
                  ),
                  foregroundColor: isDark
                      ? Colors.white
                      : AppColors.textPrimaryLight,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildSocialLinksCard(bool isDark) {
    return Container(
      padding: const EdgeInsets.all(24),
      decoration: _cardDecoration(isDark),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            "Social Media accounts",
            style: TextStyle(fontWeight: FontWeight.bold, fontSize: 18),
          ),
          const SizedBox(height: 24),
          _buildFormInput(
            controller: _twitterCtrl,
            label: "",
            icon: LucideIcons.link,
            isDark: isDark,
            hintText: "https://twitter.com/...",
          ),
          const SizedBox(height: 16),
          _buildFormInput(
            controller: _instagramCtrl,
            label: "",
            icon: LucideIcons.link,
            isDark: isDark,
            hintText: "https://instagram.com/...",
          ),
          const SizedBox(height: 16),
          _buildFormInput(
            controller: _linkedInCtrl,
            label: "",
            icon: LucideIcons.link,
            isDark: isDark,
            hintText: "https://linkedin.com/in/...",
          ),
          const SizedBox(height: 16),
          _buildFormInput(
            controller: _githubCtrl,
            label: "",
            icon: LucideIcons.link,
            isDark: isDark,
            hintText: "https://github.com/...",
          ),
        ],
      ),
    );
  }

  // --- HELPER WIDGETS ---

  BoxDecoration _cardDecoration(bool isDark) {
    return BoxDecoration(
      color: isDark ? AppColors.surfaceDark : Colors.white,
      borderRadius: BorderRadius.circular(16),
      border: Border.all(
        color: isDark ? Colors.white12 : Colors.grey.withValues(alpha: 0.2),
      ),
    );
  }

  Widget _buildFormInput({
    required TextEditingController controller,
    required String label,
    required IconData? icon,
    required bool isDark,
    int maxLines = 1,
    String? hintText,
    String? prefixText,
    bool readOnly = false,
    Function(String)? onSubmitted,
  }) {
    final bgColor = isDark
        ? Colors.white.withValues(alpha: 0.03)
        : Colors.grey.withValues(alpha: 0.05);
    final borderColor = isDark
        ? Colors.white12
        : Colors.grey.withValues(alpha: 0.2);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (label.isNotEmpty) ...[
          Text(
            label,
            style: TextStyle(
              fontWeight: FontWeight.w600,
              fontSize: 13,
              color: isDark ? Colors.grey[400] : Colors.grey[700],
            ),
          ),
          const SizedBox(height: 8),
        ],
        Container(
          decoration: BoxDecoration(
            color: readOnly ? bgColor.withValues(alpha: 0.01) : bgColor,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: borderColor),
          ),
          child: Row(
            crossAxisAlignment: maxLines > 1
                ? CrossAxisAlignment.start
                : CrossAxisAlignment.center,
            children: [
              if (icon != null)
                Padding(
                  padding: EdgeInsets.only(
                    left: 16,
                    top: maxLines > 1 ? 16 : 0,
                    right: 8,
                  ),
                  child: Icon(
                    icon,
                    size: 18,
                    color: isDark ? Colors.grey[500] : Colors.grey[600],
                  ),
                ),
              if (icon == null && prefixText == null) const SizedBox(width: 16),

              if (prefixText != null)
                Padding(
                  padding: const EdgeInsets.only(left: 16, right: 8),
                  child: Row(
                    children: [
                      Text(
                        prefixText,
                        style: TextStyle(
                          color: isDark ? Colors.white : Colors.black87,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Icon(
                        LucideIcons.chevronDown,
                        size: 14,
                        color: isDark ? Colors.white54 : Colors.black54,
                      ),
                      const SizedBox(width: 8),
                      Container(height: 20, width: 1, color: borderColor),
                      const SizedBox(width: 8),
                    ],
                  ),
                ),

              Expanded(
                child: TextField(
                  controller: controller,
                  maxLines: maxLines,
                  readOnly: readOnly,
                  onSubmitted: onSubmitted,
                  style: TextStyle(
                    fontSize: 14,
                    color: readOnly
                        ? (isDark ? Colors.grey[400] : Colors.grey[600])
                        : (isDark ? Colors.white : Colors.black87),
                  ),
                  decoration: InputDecoration(
                    hintText: hintText,
                    hintStyle: TextStyle(
                      color: isDark ? Colors.white24 : Colors.black26,
                      fontSize: 14,
                    ),
                    border: InputBorder.none,
                    contentPadding: EdgeInsets.symmetric(
                      vertical: 16,
                      horizontal: (icon == null && prefixText == null) ? 0 : 8,
                    ),
                    isDense: true,
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
