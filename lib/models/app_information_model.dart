class AppInformationModel {
  final String id;
  final String companyName;
  final String subtitle;
  final String description;
  final String version;
  final bool isServerOnline;
  final String email;
  final String phone;
  final String address;
  final String aboutText;
  final String? termsUrl;
  final String? privacyUrl;

  const AppInformationModel({
    required this.id,
    required this.companyName,
    required this.subtitle,
    required this.description,
    required this.version,
    required this.isServerOnline,
    required this.email,
    required this.phone,
    required this.address,
    required this.aboutText,
    this.termsUrl,
    this.privacyUrl,
  });

  factory AppInformationModel.fromMap(Map<String, dynamic> map) {
    return AppInformationModel(
      id: map['id'] ?? 'default_info',
      companyName: map['companyName'] ?? 'ApexDesk Technologies',
      subtitle: map['subtitle'] ?? 'Smart Enterprise Desktop Suite',
      description:
          map['description'] ??
          'Production-ready Office Management System running 100% offline with SQLite.',
      version: map['version'] ?? 'v2.5.0-Release',
      isServerOnline: (map['isServerOnline'] is int)
          ? map['isServerOnline'] == 1
          : (map['isServerOnline'] ?? true),
      email: map['email'] ?? 'support@apexdesk.io',
      phone: map['phone'] ?? '+1 (800) 555-0199',
      address:
          map['address'] ??
          '100 Technology Plaza, Suite 400, San Francisco, CA',
      aboutText:
          map['aboutText'] ??
          'ApexDesk is a high-performance Windows desktop application built with Flutter and SQLite.',
      termsUrl: map['termsUrl'],
      privacyUrl: map['privacyUrl'],
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'companyName': companyName,
      'subtitle': subtitle,
      'description': description,
      'version': version,
      'isServerOnline': isServerOnline ? 1 : 0,
      'email': email,
      'phone': phone,
      'address': address,
      'aboutText': aboutText,
      'termsUrl': termsUrl,
      'privacyUrl': privacyUrl,
    };
  }

  AppInformationModel copyWith({
    String? id,
    String? companyName,
    String? subtitle,
    String? description,
    String? version,
    bool? isServerOnline,
    String? email,
    String? phone,
    String? address,
    String? aboutText,
    String? termsUrl,
    String? privacyUrl,
  }) {
    return AppInformationModel(
      id: id ?? this.id,
      companyName: companyName ?? this.companyName,
      subtitle: subtitle ?? this.subtitle,
      description: description ?? this.description,
      version: version ?? this.version,
      isServerOnline: isServerOnline ?? this.isServerOnline,
      email: email ?? this.email,
      phone: phone ?? this.phone,
      address: address ?? this.address,
      aboutText: aboutText ?? this.aboutText,
      termsUrl: termsUrl ?? this.termsUrl,
      privacyUrl: privacyUrl ?? this.privacyUrl,
    );
  }
}

class FaqItemModel {
  final String id;
  final String question;
  final String answer;
  final String category;
  final int sortOrder;
  final bool isVisible;

  const FaqItemModel({
    required this.id,
    required this.question,
    required this.answer,
    required this.category,
    this.sortOrder = 0,
    this.isVisible = true,
  });

  factory FaqItemModel.fromMap(Map<String, dynamic> map) {
    return FaqItemModel(
      id: map['id'] ?? '',
      question: map['question'] ?? '',
      answer: map['answer'] ?? '',
      category: map['category'] ?? 'General',
      sortOrder: map['sortOrder'] ?? 0,
      isVisible: (map['isVisible'] is int)
          ? map['isVisible'] == 1
          : (map['isVisible'] ?? true),
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'question': question,
      'answer': answer,
      'category': category,
      'sortOrder': sortOrder,
      'isVisible': isVisible ? 1 : 0,
    };
  }
}

class KeyboardShortcutModel {
  final String id;
  final String keyCombination;
  final String description;
  final String category;
  final bool isVisible;

  const KeyboardShortcutModel({
    required this.id,
    required this.keyCombination,
    required this.description,
    required this.category,
    this.isVisible = true,
  });

  factory KeyboardShortcutModel.fromMap(Map<String, dynamic> map) {
    return KeyboardShortcutModel(
      id: map['id'] ?? '',
      keyCombination: map['keyCombination'] ?? '',
      description: map['description'] ?? '',
      category: map['category'] ?? 'General',
      isVisible: (map['isVisible'] is int)
          ? map['isVisible'] == 1
          : (map['isVisible'] ?? true),
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'keyCombination': keyCombination,
      'description': description,
      'category': category,
      'isVisible': isVisible ? 1 : 0,
    };
  }
}

class HelpArticleModel {
  final String id;
  final String title;
  final String content;
  final String category;
  final bool isVisible;

  const HelpArticleModel({
    required this.id,
    required this.title,
    required this.content,
    required this.category,
    this.isVisible = true,
  });

  factory HelpArticleModel.fromMap(Map<String, dynamic> map) {
    return HelpArticleModel(
      id: map['id'] ?? '',
      title: map['title'] ?? '',
      content: map['content'] ?? '',
      category: map['category'] ?? 'Overview',
      isVisible: (map['isVisible'] is int)
          ? map['isVisible'] == 1
          : (map['isVisible'] ?? true),
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'title': title,
      'content': content,
      'category': category,
      'isVisible': isVisible ? 1 : 0,
    };
  }
}

class SupportTicketModel {
  final String id;
  final String userId;
  final String userEmail;
  final String subject;
  final String description;
  final String status;
  final String createdAt;

  const SupportTicketModel({
    required this.id,
    required this.userId,
    required this.userEmail,
    required this.subject,
    required this.description,
    this.status = 'Open',
    required this.createdAt,
  });

  factory SupportTicketModel.fromMap(Map<String, dynamic> map) {
    return SupportTicketModel(
      id: map['id'] ?? '',
      userId: map['userId'] ?? '',
      userEmail: map['userEmail'] ?? '',
      subject: map['subject'] ?? '',
      description: map['description'] ?? '',
      status: map['status'] ?? 'Open',
      createdAt: map['createdAt'] ?? DateTime.now().toIso8601String(),
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'userId': userId,
      'userEmail': userEmail,
      'subject': subject,
      'description': description,
      'status': status,
      'createdAt': createdAt,
    };
  }
}

class UserFeedbackModel {
  final String id;
  final String userId;
  final String userName;
  final int rating;
  final String category;
  final String comment;
  final String createdAt;
  final String status;

  const UserFeedbackModel({
    required this.id,
    required this.userId,
    required this.userName,
    this.rating = 5,
    required this.category,
    required this.comment,
    required this.createdAt,
    this.status = 'New',
  });

  factory UserFeedbackModel.fromMap(Map<String, dynamic> map) {
    return UserFeedbackModel(
      id: map['id'] ?? '',
      userId: map['userId'] ?? '',
      userName: map['userName'] ?? '',
      rating: map['rating'] ?? 5,
      category: map['category'] ?? 'General',
      comment: map['comment'] ?? '',
      createdAt: map['createdAt'] ?? DateTime.now().toIso8601String(),
      status: map['status'] ?? 'New',
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'userId': userId,
      'userName': userName,
      'rating': rating,
      'category': category,
      'comment': comment,
      'createdAt': createdAt,
      'status': status,
    };
  }
}
