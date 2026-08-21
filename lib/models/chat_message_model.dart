import '../utils/firebase_stub.dart';

enum MessageType { text, image, file, document }

enum DeliveryStatus { sending, sent, delivered, read }

class ChatMessageModel {
  final String id;
  final String senderId;
  final String senderName;
  final String? senderAvatar;
  final String receiverId;
  final String text;
  final DateTime timestamp;
  final MessageType messageType;
  final DeliveryStatus deliveryStatus;
  final String? mediaUrl;
  final String? fileName;
  final String? fileSize;
  final String? replyToId;
  final String? replyToText;
  final String? replyToSenderName;
  final bool isEdited;

  const ChatMessageModel({
    required this.id,
    required this.senderId,
    required this.senderName,
    this.senderAvatar,
    required this.receiverId,
    required this.text,
    required this.timestamp,
    this.messageType = MessageType.text,
    this.deliveryStatus = DeliveryStatus.sent,
    this.mediaUrl,
    this.fileName,
    this.fileSize,
    this.replyToId,
    this.replyToText,
    this.replyToSenderName,
    this.isEdited = false,
  });

  bool get isMe => senderId != 'chatbot' && !senderId.startsWith('bot_');

  ChatMessageModel copyWith({
    String? id,
    String? senderId,
    String? senderName,
    String? senderAvatar,
    String? receiverId,
    String? text,
    DateTime? timestamp,
    MessageType? messageType,
    DeliveryStatus? deliveryStatus,
    String? mediaUrl,
    String? fileName,
    String? fileSize,
    String? replyToId,
    String? replyToText,
    String? replyToSenderName,
    bool? isEdited,
  }) {
    return ChatMessageModel(
      id: id ?? this.id,
      senderId: senderId ?? this.senderId,
      senderName: senderName ?? this.senderName,
      senderAvatar: senderAvatar ?? this.senderAvatar,
      receiverId: receiverId ?? this.receiverId,
      text: text ?? this.text,
      timestamp: timestamp ?? this.timestamp,
      messageType: messageType ?? this.messageType,
      deliveryStatus: deliveryStatus ?? this.deliveryStatus,
      mediaUrl: mediaUrl ?? this.mediaUrl,
      fileName: fileName ?? this.fileName,
      fileSize: fileSize ?? this.fileSize,
      replyToId: replyToId ?? this.replyToId,
      replyToText: replyToText ?? this.replyToText,
      replyToSenderName: replyToSenderName ?? this.replyToSenderName,
      isEdited: isEdited ?? this.isEdited,
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'senderId': senderId,
      'senderName': senderName,
      'senderAvatar': senderAvatar,
      'receiverId': receiverId,
      'text': text,
      'timestamp': timestamp.toIso8601String(),
      'messageType': messageType.name,
      'deliveryStatus': deliveryStatus.name,
      'mediaUrl': mediaUrl,
      'fileName': fileName,
      'fileSize': fileSize,
      'replyToId': replyToId,
      'replyToText': replyToText,
      'replyToSenderName': replyToSenderName,
      'isEdited': isEdited,
    };
  }

  factory ChatMessageModel.fromMap(Map<String, dynamic> map) {
    return ChatMessageModel(
      id: map['id'] ?? '',
      senderId: map['senderId'] ?? '',
      senderName: map['senderName'] ?? 'User',
      senderAvatar: map['senderAvatar'],
      receiverId: map['receiverId'] ?? '',
      text: map['text'] ?? '',
      timestamp: map['timestamp'] != null
          ? DateTime.tryParse(map['timestamp']) ?? DateTime.now()
          : DateTime.now(),
      messageType: MessageType.values.firstWhere(
        (e) => e.name == map['messageType'],
        orElse: () => MessageType.text,
      ),
      deliveryStatus: DeliveryStatus.values.firstWhere(
        (e) => e.name == map['deliveryStatus'],
        orElse: () => DeliveryStatus.sent,
      ),
      mediaUrl: map['mediaUrl'],
      fileName: map['fileName'],
      fileSize: map['fileSize'],
      replyToId: map['replyToId'],
      replyToText: map['replyToText'],
      replyToSenderName: map['replyToSenderName'],
      isEdited: map['isEdited'] ?? false,
    );
  }

  factory ChatMessageModel.fromFirestore(DocumentSnapshot doc) {
    final data = doc.data() as Map<String, dynamic>? ?? {};
    final ts = data['timestamp'];
    DateTime date = DateTime.now();
    if (ts is Timestamp) {
      date = ts.toDate();
    } else if (ts is String) {
      date = DateTime.tryParse(ts) ?? DateTime.now();
    }

    return ChatMessageModel(
      id: doc.id,
      senderId: data['senderId'] ?? '',
      senderName: data['senderName'] ?? 'User',
      senderAvatar: data['senderAvatar'],
      receiverId: data['receiverId'] ?? '',
      text: data['text'] ?? '',
      timestamp: date,
      messageType: MessageType.values.firstWhere(
        (e) => e.name == data['messageType'],
        orElse: () => MessageType.text,
      ),
      deliveryStatus: DeliveryStatus.values.firstWhere(
        (e) => e.name == data['deliveryStatus'],
        orElse: () => DeliveryStatus.sent,
      ),
      mediaUrl: data['mediaUrl'],
      fileName: data['fileName'],
      fileSize: data['fileSize'],
      replyToId: data['replyToId'],
      replyToText: data['replyToText'],
      replyToSenderName: data['replyToSenderName'],
      isEdited: data['isEdited'] ?? false,
    );
  }
}
