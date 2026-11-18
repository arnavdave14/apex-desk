import 'package:intl/intl.dart';

class ProjectMessageModel {
  final int id;
  final int projectId;
  final int? senderId;
  final String senderName;
  final String? senderEmployeeId;
  final String senderRole; // ADMIN, EMPLOYEE, SYSTEM
  final String message;
  final String messageType; // TEXT, IMAGE, FILE, SYSTEM_UPDATE
  final String? attachmentUrl;
  final String? attachmentName;
  final String? attachmentSize;
  final int? replyToId;
  final String? replyToText;
  final String? replyToSender;
  final bool isEdited;
  final bool isDeleted;
  final bool isRead;
  final bool isPinned;
  final DateTime? pinnedAt;
  final String? pinnedByName;
  final Map<String, List<String>> reactions;
  final List<String> userReactions;
  final DateTime createdAt;
  final DateTime? updatedAt;
  final bool isSending;
  final bool sendFailed;

  const ProjectMessageModel({
    required this.id,
    required this.projectId,
    this.senderId,
    required this.senderName,
    this.senderEmployeeId,
    this.senderRole = 'EMPLOYEE',
    required this.message,
    this.messageType = 'TEXT',
    this.attachmentUrl,
    this.attachmentName,
    this.attachmentSize,
    this.replyToId,
    this.replyToText,
    this.replyToSender,
    this.isEdited = false,
    this.isDeleted = false,
    this.isRead = false,
    this.isPinned = false,
    this.pinnedAt,
    this.pinnedByName,
    this.reactions = const {},
    this.userReactions = const [],
    required this.createdAt,
    this.updatedAt,
    this.isSending = false,
    this.sendFailed = false,
  });

  bool isMe(int? currentUserId, String? currentEmpId, [String? currentUserName]) {
    if (currentUserId != null && senderId != null && senderId == currentUserId) {
      return true;
    }
    if (currentEmpId != null &&
        currentEmpId.isNotEmpty &&
        senderEmployeeId != null &&
        senderEmployeeId!.isNotEmpty &&
        senderEmployeeId == currentEmpId) {
      return true;
    }
    if (currentUserName != null &&
        currentUserName.isNotEmpty &&
        senderName.isNotEmpty &&
        senderName.toLowerCase().trim() == currentUserName.toLowerCase().trim()) {
      return true;
    }
    return false;
  }

  bool get isAdmin => senderRole.toUpperCase() == 'ADMIN';
  bool get isSystem =>
      senderRole.toUpperCase() == 'SYSTEM' ||
      messageType.toUpperCase() == 'SYSTEM_UPDATE';

  String get formattedTime =>
      DateFormat('h:mm a').format(createdAt.toLocal());

  String get formattedDate =>
      DateFormat('dd MMM yyyy').format(createdAt.toLocal());

  ProjectMessageModel copyWith({
    int? id,
    int? projectId,
    int? senderId,
    String? senderName,
    String? senderEmployeeId,
    String? senderRole,
    String? message,
    String? messageType,
    String? attachmentUrl,
    String? attachmentName,
    String? attachmentSize,
    int? replyToId,
    String? replyToText,
    String? replyToSender,
    bool? isEdited,
    bool? isDeleted,
    bool? isRead,
    bool? isPinned,
    DateTime? pinnedAt,
    String? pinnedByName,
    Map<String, List<String>>? reactions,
    List<String>? userReactions,
    DateTime? createdAt,
    DateTime? updatedAt,
    bool? isSending,
    bool? sendFailed,
  }) {
    return ProjectMessageModel(
      id: id ?? this.id,
      projectId: projectId ?? this.projectId,
      senderId: senderId ?? this.senderId,
      senderName: senderName ?? this.senderName,
      senderEmployeeId: senderEmployeeId ?? this.senderEmployeeId,
      senderRole: senderRole ?? this.senderRole,
      message: message ?? this.message,
      messageType: messageType ?? this.messageType,
      attachmentUrl: attachmentUrl ?? this.attachmentUrl,
      attachmentName: attachmentName ?? this.attachmentName,
      attachmentSize: attachmentSize ?? this.attachmentSize,
      replyToId: replyToId ?? this.replyToId,
      replyToText: replyToText ?? this.replyToText,
      replyToSender: replyToSender ?? this.replyToSender,
      isEdited: isEdited ?? this.isEdited,
      isDeleted: isDeleted ?? this.isDeleted,
      isRead: isRead ?? this.isRead,
      isPinned: isPinned ?? this.isPinned,
      pinnedAt: pinnedAt ?? this.pinnedAt,
      pinnedByName: pinnedByName ?? this.pinnedByName,
      reactions: reactions ?? this.reactions,
      userReactions: userReactions ?? this.userReactions,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      isSending: isSending ?? this.isSending,
      sendFailed: sendFailed ?? this.sendFailed,
    );
  }

  factory ProjectMessageModel.fromJson(Map<String, dynamic> json) {
    Map<String, List<String>> parsedReactions = {};
    if (json['reactions'] is Map) {
      (json['reactions'] as Map).forEach((k, v) {
        if (v is List) {
          parsedReactions[k.toString()] = v.map((e) => e.toString()).toList();
        }
      });
    }

    List<String> parsedUserReactions = [];
    if (json['user_reactions'] is List) {
      parsedUserReactions = (json['user_reactions'] as List)
          .map((e) => e.toString())
          .toList();
    }

    return ProjectMessageModel(
      id: (json['id'] as num?)?.toInt() ?? 0,
      projectId: (json['project_id'] as num?)?.toInt() ?? 0,
      senderId: (json['sender_id'] as num?)?.toInt(),
      senderName: json['sender_name']?.toString() ?? 'User',
      senderEmployeeId: json['sender_employee_id']?.toString(),
      senderRole: json['sender_role']?.toString() ?? 'EMPLOYEE',
      message: json['message']?.toString() ?? '',
      messageType: json['message_type']?.toString() ?? 'TEXT',
      attachmentUrl: json['attachment_url']?.toString(),
      attachmentName: json['attachment_name']?.toString(),
      attachmentSize: json['attachment_size']?.toString(),
      replyToId: (json['reply_to_id'] as num?)?.toInt(),
      replyToText: json['reply_to_text']?.toString(),
      replyToSender: json['reply_to_sender']?.toString(),
      isEdited: json['is_edited'] as bool? ?? false,
      isDeleted: json['is_deleted'] as bool? ?? false,
      isRead: json['is_read'] as bool? ?? false,
      isPinned: json['is_pinned'] as bool? ?? false,
      pinnedAt: json['pinned_at'] != null
          ? DateTime.tryParse(json['pinned_at'].toString())
          : null,
      pinnedByName: json['pinned_by_name']?.toString(),
      reactions: parsedReactions,
      userReactions: parsedUserReactions,
      createdAt: DateTime.tryParse(json['created_at']?.toString() ?? '') ??
          DateTime.now(),
      updatedAt: json['updated_at'] != null
          ? DateTime.tryParse(json['updated_at'].toString())
          : null,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'message': message,
      'message_type': messageType,
      if (attachmentUrl != null) 'attachment_url': attachmentUrl,
      if (attachmentName != null) 'attachment_name': attachmentName,
      if (attachmentSize != null) 'attachment_size': attachmentSize,
      if (replyToId != null) 'reply_to_id': replyToId,
      if (replyToText != null) 'reply_to_text': replyToText,
      if (replyToSender != null) 'reply_to_sender': replyToSender,
    };
  }
}
