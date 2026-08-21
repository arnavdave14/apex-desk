import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../models/chat_message_model.dart';
import '../repositories/chat_repository.dart';

final chatRepositoryProvider = Provider<ChatRepository>((ref) {
  return ChatRepository();
});

final chatMessagesStreamProvider =
    StreamProvider.family<List<ChatMessageModel>, String>((
      ref,
      conversationId,
    ) {
      final repository = ref.watch(chatRepositoryProvider);
      return repository.getMessagesStream(conversationId);
    });
