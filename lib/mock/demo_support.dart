import '../models/chat_message_model.dart';

class DemoSupportData {
  static List<ChatMessageModel> getSampleChatMessages(String conversationId) {
    final now = DateTime.now();
    return [
      ChatMessageModel(
        id: 'msg_1',
        senderId: 'EMP002',
        senderName: 'Priya Verma (HR)',
        receiverId: conversationId,
        text: 'Hello! Welcome to ApexDesk Help Desk. How can we assist you today?',
        timestamp: now.subtract(const Duration(hours: 3)),
        deliveryStatus: DeliveryStatus.read,
      ),
      ChatMessageModel(
        id: 'msg_2',
        senderId: 'EMP001',
        senderName: 'Aarav Sharma',
        receiverId: conversationId,
        text: 'Hi Priya, I wanted to confirm if the biometric punch-in from the mobile client syncs automatically with the desktop dashboard.',
        timestamp: now.subtract(const Duration(hours: 2, minutes: 45)),
        deliveryStatus: DeliveryStatus.read,
      ),
      ChatMessageModel(
        id: 'msg_3',
        senderId: 'EMP002',
        senderName: 'Priya Verma (HR)',
        receiverId: conversationId,
        text: 'Yes Aarav! All punch-in logs from both the mobile app and ZKTeco hardware sync in real-time to the SQLite local database.',
        timestamp: now.subtract(const Duration(hours: 2, minutes: 30)),
        deliveryStatus: DeliveryStatus.read,
      ),
      ChatMessageModel(
        id: 'msg_4',
        senderId: 'EMP001',
        senderName: 'Aarav Sharma',
        receiverId: conversationId,
        text: 'Awesome, thanks! Also, where can I download my Form 16 statement for tax filing?',
        timestamp: now.subtract(const Duration(hours: 1, minutes: 15)),
        deliveryStatus: DeliveryStatus.read,
      ),
      ChatMessageModel(
        id: 'msg_5',
        senderId: 'EMP009',
        senderName: 'Pooja Singh (Finance)',
        receiverId: conversationId,
        text: 'Hi Aarav, Form 16 has been uploaded to your Documents tab under "Tax & Forms". You can download the PDF directly!',
        timestamp: now.subtract(const Duration(minutes: 40)),
        deliveryStatus: DeliveryStatus.read,
      ),
    ];
  }
}
