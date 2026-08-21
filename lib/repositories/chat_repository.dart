import 'dart:async';
import 'package:flutter/foundation.dart';
import '../models/chat_message_model.dart';

abstract class IChatRepository {
  Stream<List<ChatMessageModel>> getMessagesStream(String conversationId);
  Future<void> sendMessage(ChatMessageModel message);
  Future<void> editMessage(
    String conversationId,
    String messageId,
    String newText,
  );
  Future<void> deleteMessage(String conversationId, String messageId);
  Future<ChatMessageModel?> uploadAttachment({
    required String conversationId,
    required String senderId,
    required String senderName,
    required String fileName,
    required String fileSize,
    required MessageType type,
    String? localPath,
  });
}

class ChatRepository implements IChatRepository {
  final Map<String, StreamController<List<ChatMessageModel>>> _controllers = {};
  final List<ChatMessageModel> _inMemoryMessages = [];

  StreamController<List<ChatMessageModel>> _getController(
    String conversationId,
  ) {
    if (!_controllers.containsKey(conversationId) ||
        _controllers[conversationId]!.isClosed) {
      _controllers[conversationId] =
          StreamController<List<ChatMessageModel>>.broadcast();
    }
    return _controllers[conversationId]!;
  }

  Future<void> _refreshStream(String conversationId) async {
    try {
      final messages = _inMemoryMessages
          .where((m) => m.senderId == conversationId || m.receiverId == conversationId)
          .toList();
      
      messages.sort((a, b) => a.timestamp.compareTo(b.timestamp));
      _getController(conversationId).add(messages);
    } catch (e) {
      debugPrint("Error loading chat messages: $e");
    }
  }

  @override
  Stream<List<ChatMessageModel>> getMessagesStream(String conversationId) {
    _refreshStream(conversationId);
    return _getController(conversationId).stream;
  }

  @override
  Future<void> sendMessage(ChatMessageModel message) async {
    _inMemoryMessages.add(message);
    _refreshStream(message.receiverId);
    if (message.senderId.isNotEmpty) {
      _refreshStream(message.senderId);
    }
  }

  @override
  Future<void> editMessage(
    String conversationId,
    String messageId,
    String newText,
  ) async {
    final index = _inMemoryMessages.indexWhere((m) => m.id == messageId);
    if (index != -1) {
      final msg = _inMemoryMessages[index];
      _inMemoryMessages[index] = ChatMessageModel(
        id: msg.id,
        senderId: msg.senderId,
        senderName: msg.senderName,
        receiverId: msg.receiverId,
        text: newText,
        timestamp: msg.timestamp,
        messageType: msg.messageType,
        fileName: msg.fileName,
        fileSize: msg.fileSize,
        mediaUrl: msg.mediaUrl,
      );
      _refreshStream(conversationId);
    }
  }

  @override
  Future<void> deleteMessage(String conversationId, String messageId) async {
    _inMemoryMessages.removeWhere((m) => m.id == messageId);
    _refreshStream(conversationId);
  }

  @override
  Future<ChatMessageModel?> uploadAttachment({
    required String conversationId,
    required String senderId,
    required String senderName,
    required String fileName,
    required String fileSize,
    required MessageType type,
    String? localPath,
  }) async {
    final msg = ChatMessageModel(
      id: "msg_${DateTime.now().millisecondsSinceEpoch}",
      senderId: senderId,
      senderName: senderName,
      receiverId: conversationId,
      text: "Attachment: $fileName",
      timestamp: DateTime.now(),
      messageType: type,
      fileName: fileName,
      fileSize: fileSize,
      mediaUrl: localPath,
    );

    await sendMessage(msg);
    return msg;
  }
}
