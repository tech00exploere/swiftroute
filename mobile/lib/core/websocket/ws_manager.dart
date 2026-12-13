import 'dart:async';
import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:web_socket_channel/web_socket_channel.dart';

class WebSocketManager {
  WebSocketChannel? _channel;
  final String baseUrl;
  Timer? _reconnectTimer;
  bool _isConnected = false;

  final StreamController<Map<String, dynamic>> _messageController = StreamController.broadcast();
  Stream<Map<String, dynamic>> get messages => _messageController.stream;

  WebSocketManager({String? baseUrl})
      : baseUrl = baseUrl ?? (kIsWeb ? 'ws://localhost:8080/ws' : 'ws://10.0.2.2:8080/ws');

  void connect(String userId, String role, String roomId) {
    if (_isConnected) return;

    final uri = Uri.parse('$baseUrl?user_id=$userId&role=$role&room_id=$roomId');
    try {
      _channel = WebSocketChannel.connect(uri);
      _isConnected = true;

      _channel!.stream.listen(
        (data) {
          try {
            final decoded = jsonDecode(data);
            _messageController.add(decoded);
          } catch (_) {}
        },
        onDone: () => _handleDisconnect(userId, role, roomId),
        onError: (_) => _handleDisconnect(userId, role, roomId),
      );
    } catch (_) {
      _handleDisconnect(userId, role, roomId);
    }
  }

  void _handleDisconnect(String userId, String role, String roomId) {
    _isConnected = false;
    _reconnectTimer?.cancel();
    _reconnectTimer = Timer(const Duration(seconds: 3), () {
      connect(userId, role, roomId);
    });
  }

  void send(Map<String, dynamic> data) {
    if (_isConnected && _channel != null) {
      _channel!.sink.add(jsonEncode(data));
    }
  }

  void dispose() {
    _reconnectTimer?.cancel();
    _channel?.sink.close();
    _messageController.close();
  }
}
