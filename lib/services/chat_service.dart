import 'dart:async';

class ChatMessage {
  final String sender;
  final String text;
  final bool isMe;
  final bool isSystem;
  final DateTime time;

  const ChatMessage({
    required this.sender,
    required this.text,
    required this.isMe,
    this.isSystem = false,
    required this.time,
  });
}

class ChatService {
  ChatService._();
  static final instance = ChatService._();

  String _currentRoomCode = '';
  final List<ChatMessage> _messages = [];
  final _controller = StreamController<List<ChatMessage>>.broadcast();
  final _incomingController = StreamController<ChatMessage>.broadcast();
  Stream<ChatMessage> get incomingStream => _incomingController.stream;

  List<ChatMessage> get messages => List.unmodifiable(_messages);
  Stream<List<ChatMessage>> get stream => _controller.stream;

  /// Panggil saat masuk lobby. Kalau room code sama, history dipertahankan.
  void initRoom(String roomCode) {
    if (_currentRoomCode != roomCode) {
      _currentRoomCode = roomCode;
      _messages.clear();
      _messages.add(
        ChatMessage(
          sender: 'System',
          text: 'Mulai percakapan dan obrolan di sini!',
          isMe: false,
          isSystem: true,
          time: DateTime.now(),
        ),
      );
      _notify();
    }
  }

  void addIncomingMessage(ChatMessage msg) {
  _messages.add(msg);
  _notify();
  _incomingController.add(msg); // ← trigger notif bubble
}

  void addMessage(ChatMessage msg) {
    _messages.add(msg);
    _notify();
  }

  void _notify() => _controller.add(List.unmodifiable(_messages));
}
