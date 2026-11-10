import 'dart:async';
import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:web_socket_channel/web_socket_channel.dart';

class WebSocketService {
  WebSocketChannel? _channel;
  StreamController<dynamic>? _controller;

  // Change this to your actual WebSocket server URL if needed.
  // For Android emulator it's 10.0.2.2, for iOS/Desktop it's 127.0.0.1
  final String _baseUrl = 'ws://127.0.0.1:8000/ws';

  void connect({String? customUrl}) {
    if (_channel != null) return;
    
    final url = customUrl ?? _baseUrl;
    _channel = WebSocketChannel.connect(Uri.parse(url));
    _controller = StreamController<dynamic>.broadcast();

    _channel!.stream.listen(
      (data) {
        if (_controller != null && !_controller!.isClosed) {
          try {
            _controller!.add(jsonDecode(data));
          } catch (e) {
            _controller!.add(data); // Add raw data if not JSON
          }
        }
      },
      onError: (error) {
        debugPrint('WebSocket error: $error');
      },
      onDone: () {
        debugPrint('WebSocket connection closed');
        _channel = null;
      },
    );
  }

  void disconnect() {
    _channel?.sink.close();
    _channel = null;
    _controller?.close();
    _controller = null;
  }

  Stream<dynamic> get stream {
    if (_controller == null) {
      return const Stream.empty();
    }
    return _controller!.stream;
  }

  void sendMessage(dynamic message) {
    if (_channel != null) {
      if (message is Map || message is List) {
        _channel!.sink.add(jsonEncode(message));
      } else {
        _channel!.sink.add(message);
      }
    } else {
      debugPrint('WebSocket is not connected.');
    }
  }
}

// Singleton instance
final webSocketService = WebSocketService();
