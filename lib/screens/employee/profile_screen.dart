import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/legacy.dart' show StateNotifierProvider;
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:font_awesome_flutter/font_awesome_flutter.dart';
import 'package:file_picker/file_picker.dart';

import '../../providers/auth_provider.dart';
import '../../providers/profile_provider.dart';
import '../../utils/form_validators.dart';

class ProfilePage extends ConsumerStatefulWidget {
  final String userRole;
  const ProfilePage({super.key, required this.userRole});

  @override
  ConsumerState<ProfilePage> createState() => _ProfilePageState();
}

class _ProfilePageState extends ConsumerState<ProfilePage> {
  final _formKey = GlobalKey<FormState>();

  StateNotifierProvider<ProfileNotifier, ProfileData> get _provider =>
      widget.userRole.toLowerCase().contains('admin')
          ? adminProfileProvider
          : employeeProfileProvider;

  // Personal
  late TextEditingController _nameCtrl;
  late TextEditingController _emailCtrl;
  late TextEditingController _phoneCtrl;
  late TextEditingController _emergencyPhoneCtrl;
  late TextEditingController _addressCtrl;
  late TextEditingController _bioCtrl;

  // Professional
  late TextEditingController _positionCtrl;
  late TextEditingController _departmentCtrl;
  late TextEditingController _employeeIdCtrl;
  late TextEditingController _joiningDateCtrl;

  // Financial & KYC
  late TextEditingController _panCtrl;
  late TextEditingController _aadhaarCtrl;
  late TextEditingController _bankAccountCtrl;
  late TextEditingController _ifscCtrl;

  // Social Links
  late TextEditingController _twitterCtrl;
  late TextEditingController _instagramCtrl;
  late TextEditingController _linkedInCtrl;
  late TextEditingController _githubCtrl;

  // Skills
  List<String> _skills = [];
  final TextEditingController _skillInputCtrl = TextEditingController();

  // Security / Password
  final TextEditingController _currentPasswordCtrl = TextEditingController();
  final TextEditingController _newPasswordCtrl = TextEditingController();
  final TextEditingController _confirmPasswordCtrl = TextEditingController();

  Uint8List? _imageBytes;
  String? _imagePath;

  bool _hasUnsavedChanges = false;
  bool _isSaving = false;
  int _selectedTab = 0; // 0: Personal, 1: Professional, 2: Financial, 3: Skills & Social, 4: Security

  @override
  void initState() {
    super.initState();
    final profile = ref.read(_provider);
    final currentUser = ref.read(currentUserProvider).asData?.value;

    final initialName =
        (currentUser != null && currentUser.name.trim().isNotEmpty)
            ? currentUser.name.trim()
            : profile.name;
    final initialEmail =
        (currentUser != null && currentUser.email.trim().isNotEmpty)
            ? currentUser.email.trim()
            : profile.email;

    _nameCtrl = TextEditingController(text: initialName);
    _emailCtrl = TextEditingController(text: initialEmail);
    _phoneCtrl = TextEditingController(text: profile.phone);
    _emergencyPhoneCtrl = TextEditingController(text: profile.emergencyPhone);
    _addressCtrl = TextEditingController(text: profile.address);
    _bioCtrl = TextEditingController(text: profile.bio);

    _positionCtrl = TextEditingController(text: profile.position);
    _departmentCtrl = TextEditingController(text: profile.department);
    _employeeIdCtrl = TextEditingController(text: profile.employeeId);
    _joiningDateCtrl = TextEditingController(text: profile.joiningDate);

    _panCtrl = TextEditingController(text: profile.pan);
    _aadhaarCtrl = TextEditingController(text: profile.aadhaar);
    _bankAccountCtrl = TextEditingController(text: profile.bankAccount);
    _ifscCtrl = TextEditingController(text: profile.ifsc);

    _twitterCtrl =
        TextEditingController(text: profile.socialLinks['twitter'] ?? '');
    _instagramCtrl =
        TextEditingController(text: profile.socialLinks['instagram'] ?? '');
    _linkedInCtrl =
        TextEditingController(text: profile.socialLinks['linkedin'] ?? '');
    _githubCtrl =
        TextEditingController(text: profile.socialLinks['github'] ?? '');

    _skills = List.from(profile.skills);
    _imagePath = profile.imagePath;
    _imageBytes = profile.imageBytes;

    void markUnsaved() {
      if (!_hasUnsavedChanges) setState(() => _hasUnsavedChanges = true);
    }

    _nameCtrl.addListener(markUnsaved);
    _emailCtrl.addListener(markUnsaved);
    _phoneCtrl.addListener(markUnsaved);
    _emergencyPhoneCtrl.addListener(markUnsaved);
    _addressCtrl.addListener(markUnsaved);
    _bioCtrl.addListener(markUnsaved);
    _positionCtrl.addListener(markUnsaved);
    _departmentCtrl.addListener(markUnsaved);
    _employeeIdCtrl.addListener(markUnsaved);
    _joiningDateCtrl.addListener(markUnsaved);
    _panCtrl.addListener(markUnsaved);
    _aadhaarCtrl.addListener(markUnsaved);
    _bankAccountCtrl.addListener(markUnsaved);
    _ifscCtrl.addListener(markUnsaved);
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
    _emergencyPhoneCtrl.dispose();
    _addressCtrl.dispose();
    _bioCtrl.dispose();
    _positionCtrl.dispose();
    _departmentCtrl.dispose();
    _employeeIdCtrl.dispose();
    _joiningDateCtrl.dispose();
    _panCtrl.dispose();
    _aadhaarCtrl.dispose();
    _bankAccountCtrl.dispose();
    _ifscCtrl.dispose();
    _twitterCtrl.dispose();
    _instagramCtrl.dispose();
    _linkedInCtrl.dispose();
    _githubCtrl.dispose();
    _skillInputCtrl.dispose();
    _currentPasswordCtrl.dispose();
    _newPasswordCtrl.dispose();
    _confirmPasswordCtrl.dispose();
    super.dispose();
  }

  Future<void> _pickImage() async {
    final result = await FilePicker.pickFiles(type: FileType.image);
    if (result != null && result.files.isNotEmpty) {
      final file = result.files.first;
      setState(() {
        _imageBytes = file.bytes;
        _imagePath = file.path;
        _hasUnsavedChanges = true;
      });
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

    final updated = ProfileData(
      name: _nameCtrl.text.trim(),
      email: _emailCtrl.text.trim(),
      phone: _phoneCtrl.text.trim(),
      emergencyPhone: _emergencyPhoneCtrl.text.trim(),
      address: _addressCtrl.text.trim(),
      position: _positionCtrl.text.trim(),
      department: _departmentCtrl.text.trim(),
      employeeId: _employeeIdCtrl.text.trim(),
      joiningDate: _joiningDateCtrl.text.trim(),
      bio: _bioCtrl.text.trim(),
      pan: _panCtrl.text.trim().toUpperCase(),
      aadhaar: _aadhaarCtrl.text.trim(),
      bankAccount: _bankAccountCtrl.text.trim(),
      ifsc: _ifscCtrl.text.trim().toUpperCase(),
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

    await Future.delayed(const Duration(milliseconds: 600));
    ref.read(_provider.notifier).updateProfile(updated);

    if (mounted) {
      setState(() {
        _isSaving = false;
        _hasUnsavedChanges = false;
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
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Scaffold(
      backgroundColor: isDark ? const Color(0xFF0F172A) : const Color(0xFFF8FAFC),
      body: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 24),
        child: Form(
          key: _formKey,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _buildHeaderBanner(isDark),
              const SizedBox(height: 24),
              _buildTabSelector(isDark),
              const SizedBox(height: 24),
              _buildTabContent(isDark),
              const SizedBox(height: 80),
            ],
          ),
        ),
      ),
      bottomSheet: _hasUnsavedChanges ? _buildUnsavedFloatingBar() : null,
    );
  }

  Widget _buildHeaderBanner(bool isDark) {
    return Container(
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(20),
        gradient: LinearGradient(
          colors: isDark
              ? [const Color(0xFF1E293B), const Color(0xFF0F172A)]
              : [Colors.white, const Color(0xFFF1F5F9)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        border: Border.all(
          color: isDark ? const Color(0xFF334155) : const Color(0xFFE2E8F0),
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.05),
            blurRadius: 20,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: Row(
        children: [
          Stack(
            children: [
              CircleAvatar(
                radius: 44,
                backgroundColor: const Color(0xFF6366F1).withValues(alpha: 0.2),
                backgroundImage: _imageBytes != null
                    ? MemoryImage(_imageBytes!)
                    : null,
                child: _imageBytes == null
                    ? Text(
                        _nameCtrl.text.isNotEmpty
                            ? _nameCtrl.text[0].toUpperCase()
                            : 'E',
                        style: const TextStyle(
                          fontSize: 32,
                          fontWeight: FontWeight.bold,
                          color: Color(0xFF6366F1),
                        ),
                      )
                    : null,
              ),
              Positioned(
                bottom: 0,
                right: 0,
                child: GestureDetector(
                  onTap: _pickImage,
                  child: Container(
                    padding: const EdgeInsets.all(6),
                    decoration: const BoxDecoration(
                      color: Color(0xFF6366F1),
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(
                      LucideIcons.camera,
                      size: 16,
                      color: Colors.white,
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(width: 20),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Text(
                      _nameCtrl.text,
                      style: TextStyle(
                        fontSize: 22,
                        fontWeight: FontWeight.bold,
                        color: isDark ? Colors.white : const Color(0xFF0F172A),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                      decoration: BoxDecoration(
                        color: const Color(0xFF6366F1).withValues(alpha: 0.15),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: const Color(0xFF6366F1).withValues(alpha: 0.4)),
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
                const SizedBox(height: 4),
                Text(
                  '${_positionCtrl.text} • ${_departmentCtrl.text}',
                  style: TextStyle(
                    fontSize: 14,
                    color: isDark ? Colors.white70 : const Color(0xFF64748B),
                  ),
                ),
                const SizedBox(height: 6),
                Row(
                  children: [
                    Icon(LucideIcons.mail, size: 14, color: isDark ? Colors.white54 : Colors.black45),
                    const SizedBox(width: 6),
                    Text(
                      _emailCtrl.text,
                      style: TextStyle(
                        fontSize: 13,
                        color: isDark ? Colors.white60 : const Color(0xFF475569),
                      ),
                    ),
                    const SizedBox(width: 16),
                    Icon(LucideIcons.badgeCheck, size: 14, color: const Color(0xFF10B981)),
                    const SizedBox(width: 4),
                    Text(
                      'ID: ${_employeeIdCtrl.text}',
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
          ),
        ],
      ),
    );
  }

  Widget _buildTabSelector(bool isDark) {
    final tabs = [
      {'label': 'Personal Info', 'icon': LucideIcons.user},
      {'label': 'Job & Role', 'icon': LucideIcons.briefcase},
      {'label': 'KYC & Banking', 'icon': LucideIcons.creditCard},
      {'label': 'Skills & Social', 'icon': LucideIcons.code},
      {'label': 'Security', 'icon': LucideIcons.shieldCheck},
    ];

    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: List.generate(tabs.length, (index) {
          final isSelected = _selectedTab == index;
          return Padding(
            padding: const EdgeInsets.only(right: 12),
            child: ChoiceChip(
              avatar: Icon(
                tabs[index]['icon'] as IconData,
                size: 16,
                color: isSelected
                    ? Colors.white
                    : (isDark ? Colors.white60 : const Color(0xFF64748B)),
              ),
              label: Text(
                tabs[index]['label'] as String,
                style: TextStyle(
                  fontWeight: isSelected ? FontWeight.bold : FontWeight.w500,
                  color: isSelected
                      ? Colors.white
                      : (isDark ? Colors.white70 : const Color(0xFF334155)),
                ),
              ),
              selected: isSelected,
              selectedColor: const Color(0xFF6366F1),
              backgroundColor: isDark ? const Color(0xFF1E293B) : Colors.white,
              onSelected: (val) {
                if (val) setState(() => _selectedTab = index);
              },
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
                side: BorderSide(
                  color: isSelected
                      ? const Color(0xFF6366F1)
                      : (isDark ? const Color(0xFF334155) : const Color(0xFFE2E8F0)),
                ),
              ),
            ),
          );
        }),
      ),
    );
  }

  Widget _buildTabContent(bool isDark) {
    switch (_selectedTab) {
      case 0:
        return _buildPersonalTab(isDark);
      case 1:
        return _buildJobTab(isDark);
      case 2:
        return _buildKycTab(isDark);
      case 3:
        return _buildSkillsTab(isDark);
      case 4:
        return _buildSecurityTab(isDark);
      default:
        return const SizedBox.shrink();
    }
  }

  // ── TAB 1: Personal Info ───────────────────────────────────────────────────

  Widget _buildPersonalTab(bool isDark) {
    return _buildCardSection(
      title: 'Personal Information',
      subtitle: 'Manage your contact details and bio',
      isDark: isDark,
      children: [
        Row(
          children: [
            Expanded(
              child: _buildValidatedField(
                label: 'Full Name *',
                controller: _nameCtrl,
                icon: LucideIcons.user,
                validator: FormValidators.validateName,
                isDark: isDark,
              ),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: _buildValidatedField(
                label: 'Email Address *',
                controller: _emailCtrl,
                icon: LucideIcons.mail,
                validator: FormValidators.validateEmail,
                isDark: isDark,
              ),
            ),
          ],
        ),
        const SizedBox(height: 16),
        Row(
          children: [
            Expanded(
              child: _buildValidatedField(
                label: 'Phone Number (RegExp Validated) *',
                controller: _phoneCtrl,
                icon: LucideIcons.phone,
                validator: FormValidators.validatePhone,
                isDark: isDark,
              ),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: _buildValidatedField(
                label: 'Emergency Phone',
                controller: _emergencyPhoneCtrl,
                icon: LucideIcons.phoneCall,
                validator: FormValidators.validatePhone,
                isDark: isDark,
              ),
            ),
          ],
        ),
        const SizedBox(height: 16),
        _buildValidatedField(
          label: 'Residential Address',
          controller: _addressCtrl,
          icon: LucideIcons.mapPin,
          maxLines: 2,
          isDark: isDark,
        ),
        const SizedBox(height: 16),
        _buildValidatedField(
          label: 'About / Professional Bio',
          controller: _bioCtrl,
          icon: LucideIcons.fileText,
          maxLines: 3,
          isDark: isDark,
        ),
      ],
    );
  }

  // ── TAB 2: Job & Role ──────────────────────────────────────────────────────

  Widget _buildJobTab(bool isDark) {
    return _buildCardSection(
      title: 'Job & Employment Details',
      subtitle: 'Your designation, department, and ID details',
      isDark: isDark,
      children: [
        Row(
          children: [
            Expanded(
              child: _buildValidatedField(
                label: 'Employee ID',
                controller: _employeeIdCtrl,
                icon: LucideIcons.badgeCheck,
                isDark: isDark,
              ),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: _buildValidatedField(
                label: 'Designation / Title',
                controller: _positionCtrl,
                icon: LucideIcons.briefcase,
                validator: (val) => val == null || val.trim().isEmpty ? 'Required' : null,
                isDark: isDark,
              ),
            ),
          ],
        ),
        const SizedBox(height: 16),
        Row(
          children: [
            Expanded(
              child: _buildValidatedField(
                label: 'Department',
                controller: _departmentCtrl,
                icon: LucideIcons.building,
                isDark: isDark,
              ),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: _buildValidatedField(
                label: 'Date of Joining',
                controller: _joiningDateCtrl,
                icon: LucideIcons.calendar,
                isDark: isDark,
              ),
            ),
          ],
        ),
      ],
    );
  }

  // ── TAB 3: KYC & Financial ────────────────────────────────────────────────

  Widget _buildKycTab(bool isDark) {
    return _buildCardSection(
      title: 'KYC & Financial Information',
      subtitle: 'Bank account, PAN, and Aadhaar validation',
      isDark: isDark,
      children: [
        Row(
          children: [
            Expanded(
              child: _buildValidatedField(
                label: 'PAN Card Number (RegExp: ABCDE1234F)',
                controller: _panCtrl,
                icon: LucideIcons.creditCard,
                validator: FormValidators.validatePan,
                isDark: isDark,
              ),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: _buildValidatedField(
                label: 'Aadhaar Number (RegExp: 12 Digits)',
                controller: _aadhaarCtrl,
                icon: LucideIcons.shieldAlert,
                validator: FormValidators.validateAadhaar,
                isDark: isDark,
              ),
            ),
          ],
        ),
        const SizedBox(height: 16),
        Row(
          children: [
            Expanded(
              child: _buildValidatedField(
                label: 'Bank Account Number (RegExp: 9-18 Digits)',
                controller: _bankAccountCtrl,
                icon: LucideIcons.landmark,
                validator: FormValidators.validateBankAccount,
                isDark: isDark,
              ),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: _buildValidatedField(
                label: 'IFSC Code (RegExp: SBIN0001234)',
                controller: _ifscCtrl,
                icon: LucideIcons.building2,
                validator: FormValidators.validateIfsc,
                isDark: isDark,
              ),
            ),
          ],
        ),
      ],
    );
  }

  // ── TAB 4: Skills & Social ─────────────────────────────────────────────────

  Widget _buildSkillsTab(bool isDark) {
    return Column(
      children: [
        _buildCardSection(
          title: 'Technical Skills & Expertise',
          subtitle: 'Add or remove your core skills',
          isDark: isDark,
          children: [
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _skillInputCtrl,
                    decoration: InputDecoration(
                      hintText: 'Enter skill (e.g. Flutter, SQLite, Python)',
                      filled: true,
                      fillColor: isDark ? const Color(0xFF0F172A) : const Color(0xFFF8FAFC),
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                    ),
                    onSubmitted: (val) {
                      if (val.trim().isNotEmpty && !_skills.contains(val.trim())) {
                        setState(() {
                          _skills.add(val.trim());
                          _skillInputCtrl.clear();
                          _hasUnsavedChanges = true;
                        });
                      }
                    },
                  ),
                ),
                const SizedBox(width: 12),
                ElevatedButton.icon(
                  onPressed: () {
                    final val = _skillInputCtrl.text.trim();
                    if (val.isNotEmpty && !_skills.contains(val)) {
                      setState(() {
                        _skills.add(val);
                        _skillInputCtrl.clear();
                        _hasUnsavedChanges = true;
                      });
                    }
                  },
                  icon: const Icon(LucideIcons.plus, size: 18),
                  label: const Text('Add Skill'),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF6366F1),
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 16),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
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
                      _hasUnsavedChanges = true;
                    });
                  },
                  backgroundColor: const Color(0xFF6366F1).withValues(alpha: 0.15),
                  labelStyle: const TextStyle(color: Color(0xFF6366F1), fontWeight: FontWeight.w600),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
                );
              }).toList(),
            ),
          ],
        ),
        const SizedBox(height: 20),
        _buildCardSection(
          title: 'Social & Web Profiles',
          subtitle: 'RegExp validated profile URLs',
          isDark: isDark,
          children: [
            Row(
              children: [
                Expanded(
                  child: _buildValidatedField(
                    label: 'LinkedIn Profile URL',
                    controller: _linkedInCtrl,
                    icon: FontAwesomeIcons.linkedin,
                    validator: (v) => FormValidators.validateUrl(v, fieldName: 'LinkedIn URL'),
                    isDark: isDark,
                  ),
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: _buildValidatedField(
                    label: 'GitHub Profile URL',
                    controller: _githubCtrl,
                    icon: FontAwesomeIcons.github,
                    validator: (v) => FormValidators.validateUrl(v, fieldName: 'GitHub URL'),
                    isDark: isDark,
                  ),
                ),
              ],
            ),
          ],
        ),
      ],
    );
  }

  // ── TAB 5: Security ────────────────────────────────────────────────────────

  Widget _buildSecurityTab(bool isDark) {
    return _buildCardSection(
      title: 'Security & Change Password',
      subtitle: 'Update your account password with RegExp checks',
      isDark: isDark,
      children: [
        _buildValidatedField(
          label: 'Current Password',
          controller: _currentPasswordCtrl,
          icon: LucideIcons.lock,
          obscureText: true,
          isDark: isDark,
        ),
        const SizedBox(height: 16),
        Row(
          children: [
            Expanded(
              child: _buildValidatedField(
                label: 'New Password (RegExp: Min 8 chars, A-Z, 0-9)',
                controller: _newPasswordCtrl,
                icon: LucideIcons.keyRound,
                obscureText: true,
                validator: FormValidators.validatePassword,
                isDark: isDark,
              ),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: _buildValidatedField(
                label: 'Confirm New Password',
                controller: _confirmPasswordCtrl,
                icon: LucideIcons.keyRound,
                obscureText: true,
                validator: (val) {
                  if (val != _newPasswordCtrl.text) {
                    return 'Passwords do not match';
                  }
                  return null;
                },
                isDark: isDark,
              ),
            ),
          ],
        ),
      ],
    );
  }

  // ── Helper Reusable Widgets ────────────────────────────────────────────────

  Widget _buildCardSection({
    required String title,
    required String subtitle,
    required bool isDark,
    required List<Widget> children,
  }) {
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
            color: Colors.black.withValues(alpha: 0.03),
            blurRadius: 16,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.bold,
              color: isDark ? Colors.white : const Color(0xFF0F172A),
            ),
          ),
          const SizedBox(height: 4),
          Text(
            subtitle,
            style: TextStyle(
              fontSize: 13,
              color: isDark ? Colors.white60 : const Color(0xFF64748B),
            ),
          ),
          const Divider(height: 28),
          ...children,
        ],
      ),
    );
  }

  Widget _buildValidatedField({
    required String label,
    required TextEditingController controller,
    required dynamic icon,
    required bool isDark,
    String? Function(String?)? validator,
    int maxLines = 1,
    bool obscureText = false,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w600,
            color: isDark ? Colors.white70 : const Color(0xFF334155),
          ),
        ),
        const SizedBox(height: 6),
        TextFormField(
          controller: controller,
          validator: validator,
          maxLines: maxLines,
          obscureText: obscureText,
          style: TextStyle(
            color: isDark ? Colors.white : const Color(0xFF0F172A),
            fontSize: 14,
          ),
          decoration: InputDecoration(
            prefixIcon: icon is IconData
                ? Icon(icon, size: 18, color: const Color(0xFF6366F1))
                : FaIcon(icon, size: 18, color: const Color(0xFF6366F1)),
            filled: true,
            fillColor: isDark ? const Color(0xFF0F172A) : const Color(0xFFF8FAFC),
            contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: BorderSide(
                color: isDark ? const Color(0xFF334155) : const Color(0xFFCBD5E1),
              ),
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: BorderSide(
                color: isDark ? const Color(0xFF334155) : const Color(0xFFCBD5E1),
              ),
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: const BorderSide(color: Color(0xFF6366F1), width: 1.8),
            ),
            errorBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: const BorderSide(color: Color(0xFFEF4444), width: 1.5),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildUnsavedFloatingBar() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 14),
      decoration: BoxDecoration(
        color: const Color(0xFF0F172A),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.25),
            blurRadius: 20,
            offset: const Offset(0, -4),
          ),
        ],
      ),
      child: Row(
        children: [
          const Icon(LucideIcons.alertTriangle, color: Color(0xFFF59E0B), size: 20),
          const SizedBox(width: 12),
          const Text(
            'You have unsaved changes in your profile',
            style: TextStyle(color: Colors.white, fontWeight: FontWeight.w500),
          ),
          const Spacer(),
          ElevatedButton(
            onPressed: _isSaving ? null : _saveChanges,
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFF6366F1),
              foregroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
            ),
            child: _isSaving
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                  )
                : const Text('Save Changes'),
          ),
        ],
      ),
    );
  }
}
