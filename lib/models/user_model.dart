class UserModel {
  final String uid;
  final String email;
  final String name;
  final String role; // 'Admin' or 'Employee'
  final String? profileImageUrl;
  final String? phone;
  final String? designation;
  final String? department;
  final String? employeeId;
  final int maxConcurrentSessions;
  final bool notificationAlerts;
  final bool emailNotifications;
  final bool attendanceAlerts;
  final bool leaveAlerts;
  final String? lastLoginAt;
  final String? dob;
  final String? about;
  final String? joiningDate;
  final String? education;
  final String? experience;
  final List<String> skills;
  final bool requireOtpLogin;
  final String? socialLinkedin;
  final String? socialGithub;
  final String? socialInstagram;
  final String? passwordUpdatedAt;
  final String? passwordStatus;
  final String? status;
  final String? shiftType;
  final double? targetHours;

  UserModel({
    required this.uid,
    required this.email,
    required this.name,
    required this.role,
    this.profileImageUrl,
    this.phone,
    this.designation,
    this.department,
    this.employeeId,
    this.maxConcurrentSessions = 2,
    this.notificationAlerts = true,
    this.emailNotifications = true,
    this.attendanceAlerts = true,
    this.leaveAlerts = true,
    this.lastLoginAt,
    this.dob,
    this.about,
    this.joiningDate,
    this.education,
    this.experience,
    this.skills = const [],
    this.requireOtpLogin = true,
    this.socialLinkedin,
    this.socialGithub,
    this.socialInstagram,
    this.passwordUpdatedAt,
    this.passwordStatus,
    this.status = 'Active',
    this.shiftType = 'FULL_TIME',
    this.targetHours = 8.0,
  });

  String get firstName {
    final clean = name.trim();
    if (clean.isEmpty) {
      return role.toUpperCase() == 'ADMIN' ? 'Admin' : 'User';
    }
    final raw = clean.split(RegExp(r'\s+')).first;
    if (raw.isEmpty) return 'Admin';
    return raw[0].toUpperCase() + raw.substring(1);
  }

  String get initials {
    final clean = name.trim();
    if (clean.isEmpty) return 'A';
    final parts =
        clean.split(RegExp(r'\s+')).where((p) => p.isNotEmpty).toList();
    if (parts.isEmpty) return 'A';
    if (parts.length == 1) return parts[0][0].toUpperCase();
    return (parts[0][0] + parts[1][0]).toUpperCase();
  }

  String get initial => initials;
  String get id => uid;

  factory UserModel.fromMap(Map<String, dynamic> data, String documentId) {
    List<String> parsedSkills = [];
    final rawSkills = data['skills'];
    if (rawSkills is List) {
      parsedSkills = rawSkills.map((e) => e.toString()).toList();
    } else if (rawSkills is String && rawSkills.trim().isNotEmpty) {
      try {
        parsedSkills = rawSkills
            .split(',')
            .map((e) => e.trim())
            .where((e) => e.isNotEmpty)
            .toList();
      } catch (_) {}
    }

    final String rawName =
        (data['name'] != null && data['name'].toString().trim().isNotEmpty)
            ? data['name'].toString()
            : (data['full_name']?.toString() ?? '');

    return UserModel(
      uid: documentId,
      email: data['email'] ?? '',
      name: rawName,
      role: data['role'] ?? 'Employee',
      profileImageUrl: data['profileImageUrl'] ?? data['profile_image_url'],
      phone: data['phone'],
      designation: data['designation'],
      department: data['department'],
      employeeId: data['employee_id'] ?? data['employeeId'],
      maxConcurrentSessions: data['max_concurrent_sessions'] ?? 2,
      notificationAlerts: data['notification_alerts'] ?? true,
      emailNotifications: data['email_notifications'] ?? true,
      attendanceAlerts: data['attendance_alerts'] ?? true,
      leaveAlerts: data['leave_alerts'] ?? true,
      lastLoginAt: data['last_login_at'],
      dob: (data['dob'] ?? data['date_of_birth'] ?? data['dateOfBirth'])?.toString().trim().isNotEmpty == true
          ? (data['dob'] ?? data['date_of_birth'] ?? data['dateOfBirth']).toString().trim()
          : null,
      about: data['about'],
      joiningDate: (data['joining_date'] ?? data['joiningDate'] ?? data['created_at'])?.toString().trim().isNotEmpty == true
          ? (data['joining_date'] ?? data['joiningDate'] ?? data['created_at']).toString().trim()
          : null,
      education: data['education'],
      experience: data['experience'],
      skills: parsedSkills,
      requireOtpLogin:
          data['require_otp_login'] ?? data['requireOtpLogin'] ?? true,
      socialLinkedin: data['social_linkedin'] ?? data['socialLinkedin'],
      socialGithub: data['social_github'] ?? data['socialGithub'],
      socialInstagram: data['social_instagram'] ?? data['socialInstagram'],
      passwordUpdatedAt: data['password_updated_at']?.toString() ??
          data['passwordUpdatedAt']?.toString(),
      passwordStatus: data['password_status']?.toString() ??
          data['passwordStatus']?.toString(),
      status: data['status']?.toString() ?? 'Active',
      shiftType: data['shift_type']?.toString() ??
          data['shiftType']?.toString() ??
          'FULL_TIME',
      targetHours: (data['target_hours'] ?? data['targetHours'] ?? 8.0) is num
          ? (data['target_hours'] ?? data['targetHours'] ?? 8.0).toDouble()
          : 8.0,
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'email': email,
      'name': name,
      'role': role,
      'profileImageUrl': profileImageUrl,
      'phone': phone,
      'designation': designation,
      'department': department,
      'employee_id': employeeId,
      'max_concurrent_sessions': maxConcurrentSessions,
      'notification_alerts': notificationAlerts,
      'email_notifications': emailNotifications,
      'attendance_alerts': attendanceAlerts,
      'leave_alerts': leaveAlerts,
      'last_login_at': lastLoginAt,
      'dob': dob,
      'about': about,
      'joining_date': joiningDate,
      'education': education,
      'experience': experience,
      'skills': skills.join(','),
      'require_otp_login': requireOtpLogin,
      'social_linkedin': socialLinkedin,
      'social_github': socialGithub,
      'social_instagram': socialInstagram,
      'password_updated_at': passwordUpdatedAt,
      'password_status': passwordStatus,
      'status': status,
      'shift_type': shiftType,
      'target_hours': targetHours,
    };
  }

  UserModel copyWith({
    String? uid,
    String? email,
    String? name,
    String? role,
    String? profileImageUrl,
    String? phone,
    String? designation,
    String? department,
    String? employeeId,
    int? maxConcurrentSessions,
    bool? notificationAlerts,
    bool? emailNotifications,
    bool? attendanceAlerts,
    bool? leaveAlerts,
    String? lastLoginAt,
    String? dob,
    String? about,
    String? joiningDate,
    String? education,
    String? experience,
    List<String>? skills,
    bool? requireOtpLogin,
    String? socialLinkedin,
    String? socialGithub,
    String? socialInstagram,
    String? passwordUpdatedAt,
    String? passwordStatus,
    String? status,
    String? shiftType,
    double? targetHours,
  }) {
    return UserModel(
      uid: uid ?? this.uid,
      email: email ?? this.email,
      name: name ?? this.name,
      role: role ?? this.role,
      profileImageUrl: profileImageUrl ?? this.profileImageUrl,
      phone: phone ?? this.phone,
      designation: designation ?? this.designation,
      department: department ?? this.department,
      employeeId: employeeId ?? this.employeeId,
      maxConcurrentSessions:
          maxConcurrentSessions ?? this.maxConcurrentSessions,
      notificationAlerts: notificationAlerts ?? this.notificationAlerts,
      emailNotifications: emailNotifications ?? this.emailNotifications,
      attendanceAlerts: attendanceAlerts ?? this.attendanceAlerts,
      leaveAlerts: leaveAlerts ?? this.leaveAlerts,
      lastLoginAt: lastLoginAt ?? this.lastLoginAt,
      dob: dob ?? this.dob,
      about: about ?? this.about,
      joiningDate: joiningDate ?? this.joiningDate,
      education: education ?? this.education,
      experience: experience ?? this.experience,
      skills: skills ?? this.skills,
      requireOtpLogin: requireOtpLogin ?? this.requireOtpLogin,
      socialLinkedin: socialLinkedin ?? this.socialLinkedin,
      socialGithub: socialGithub ?? this.socialGithub,
      socialInstagram: socialInstagram ?? this.socialInstagram,
      passwordUpdatedAt: passwordUpdatedAt ?? this.passwordUpdatedAt,
      passwordStatus: passwordStatus ?? this.passwordStatus,
      status: status ?? this.status,
      shiftType: shiftType ?? this.shiftType,
      targetHours: targetHours ?? this.targetHours,
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is UserModel &&
          runtimeType == other.runtimeType &&
          uid == other.uid &&
          email == other.email &&
          name == other.name &&
          role == other.role &&
          profileImageUrl == other.profileImageUrl &&
          phone == other.phone &&
          designation == other.designation &&
          department == other.department &&
          employeeId == other.employeeId;

  @override
  int get hashCode => Object.hash(
        uid,
        email,
        name,
        role,
        profileImageUrl,
        phone,
        designation,
        department,
        employeeId,
      );
}
