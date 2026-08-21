import 'package:flutter_riverpod/legacy.dart'
    show StateNotifier, StateNotifierProvider;
import 'dart:typed_data';

class ProfileData {
  final String name;
  final String email;
  final String phone;
  final String position;
  final String bio;
  final String? imagePath;
  final Uint8List? imageBytes;
  final List<String> skills;
  final Map<String, String> socialLinks;

  const ProfileData({
    this.name = '',
    this.email = '',
    this.phone = '',
    this.position = '',
    this.bio = '',
    this.imagePath,
    this.imageBytes,
    this.skills = const [],
    this.socialLinks = const {
      'twitter': '',
      'instagram': '',
      'linkedin': '',
      'github': '',
    },
  });

  ProfileData copyWith({
    String? name,
    String? email,
    String? phone,
    String? position,
    String? bio,
    String? imagePath,
    Uint8List? imageBytes,
    List<String>? skills,
    Map<String, String>? socialLinks,
  }) {
    return ProfileData(
      name: name ?? this.name,
      email: email ?? this.email,
      phone: phone ?? this.phone,
      position: position ?? this.position,
      bio: bio ?? this.bio,
      imagePath: imagePath ?? this.imagePath,
      imageBytes: imageBytes ?? this.imageBytes,
      skills: skills ?? this.skills,
      socialLinks: socialLinks ?? this.socialLinks,
    );
  }
}

class ProfileNotifier extends StateNotifier<ProfileData> {
  ProfileNotifier(super.initial);

  void updateProfile(ProfileData data) {
    state = data;
  }
}

// ── Admin profile: isolated dataset for Administrator role ─────────────────────
final adminProfileProvider =
    StateNotifierProvider<ProfileNotifier, ProfileData>((ref) {
      return ProfileNotifier(
        const ProfileData(
          name: 'Admin',
          email: 'admin@example.com',
          phone: '',
          position: 'Administrator',
          bio: 'System Administrator',
          skills: ['Administration', 'Security', 'Management'],
          socialLinks: {
            'twitter': '',
            'linkedin': '',
            'github': '',
            'instagram': '',
          },
        ),
      );
    });

// ── Employee profile: isolated dataset for Employee role ──────────────────────
final employeeProfileProvider =
    StateNotifierProvider<ProfileNotifier, ProfileData>((ref) {
      return ProfileNotifier(
        const ProfileData(
          name: 'Aarav Sharma',
          email: 'aarav.sharma@apexdesk.io',
          phone: '+91 98260 11201',
          position: 'Senior Software Engineer',
          bio: 'Senior Flutter Desktop & Full Stack engineer leading offline SQLite architecture and core client modules at ApexDesk Technologies.',
          skills: ['Flutter & Dart', 'SQLite Desktop', 'REST & Sockets', 'Riverpod', 'UI/UX Design'],
          socialLinks: {
            'twitter': 'https://twitter.com/aarav_dev',
            'linkedin': 'https://linkedin.com/in/aarav-sharma-tech',
            'github': 'https://github.com/aaravsharma',
            'instagram': 'https://instagram.com/aarav_codes',
          },
        ),
      );
    });

// ── Legacy alias kept for widgets not yet migrated (points to employee) ───────
final profileProvider = employeeProfileProvider;
