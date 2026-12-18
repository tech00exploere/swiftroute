import 'dart:async';
import 'dart:convert';
import 'dart:math';
import 'package:flutter/foundation.dart';
import 'package:web_socket_channel/web_socket_channel.dart';

class WebSocketManager {
  static final WebSocketManager _instance = WebSocketManager._internal();
  factory WebSocketManager() => _instance;

  WebSocketManager._internal();

  WebSocketChannel? _channel;
  StreamSubscription? _channelSub;
  Timer? _reconnectTimer;
  Timer? _pingTimer;
  bool _isConnected = false;
  bool _isConnecting = false;
  bool _shouldReconnect = false;
  int _reconnectAttempts = 0;

  String? _userId;
  String? _role;
  String? _token;

  final Set<String> _joinedRooms = {};
  final StreamController<Map<String, dynamic>> _messageController =
      StreamController<Map<String, dynamic>>.broadcast();
  final StreamController<bool> _connectionStateController =
      StreamController<bool>.broadcast();

  Stream<Map<String, dynamic>> get messages => _messageController.stream;
  Stream<bool> get connectionState => _connectionStateController.stream;
  bool get isConnected => _isConnected;

  String get _defaultBaseUrl {
    const customUrl = String.fromEnvironment('WS_URL', defaultValue: '');
    if (customUrl.isNotEmpty) return customUrl;
    return 'wss://swiftroute-0971.onrender.com/ws';
  }

  void connect({required String userId, required String role, String? token, String? initialRoom}) {
    final identityChanged = _userId != userId || _role != role || (token != null && _token != token);
    _userId = userId;
    _role = role;
    _shouldReconnect = true;
    if (token != null && token.isNotEmpty) {
      _token = token;
    }
    if (initialRoom != null && initialRoom.isNotEmpty) {
      _joinedRooms.add(initialRoom);
    }

    if (identityChanged && (_isConnected || _isConnecting)) {
      _reconnectTimer?.cancel();
      _pingTimer?.cancel();
      _channelSub?.cancel();
      _channel?.sink.close();
      _isConnected = false;
      _isConnecting = false;
    }

    _doConnect();
  }

  Future<void> _doConnect() async {
    if (_isConnected || _isConnecting || _userId == null || _token == null || _token!.isEmpty) return;
    _isConnecting = true;

    final baseUrl = _defaultBaseUrl;
    final initialRoomParam = _joinedRooms.isNotEmpty ? _joinedRooms.first : '';
    final queryParams = <String, String>{
      'token': _token!,
      if (initialRoomParam.isNotEmpty) 'room_id': initialRoomParam,
    };
    final uri = Uri.parse(baseUrl).replace(queryParameters: queryParams);

    try {
      final channel = WebSocketChannel.connect(uri);
      _channel = channel;
      await channel.ready;
      if (!_shouldReconnect || _channel != channel) {
        channel.sink.close();
        _isConnecting = false;
        return;
      }

      _isConnected = true;
      _isConnecting = false;
      _reconnectAttempts = 0;
      _connectionStateController.add(true);

      _startHeartbeat();

      for (final room in _joinedRooms) {
        send({'type': 'join_room', 'room_id': room});
      }

      _channelSub?.cancel();
      _channelSub = channel.stream.listen(
        (data) {
          try {
            final decoded = jsonDecode(data as String) as Map<String, dynamic>;
            _messageController.add(decoded);
          } catch (e) {
            debugPrint('Error decoding WS message: $e');
          }
        },
        onDone: _handleDisconnect,
        onError: (err) {
          debugPrint('WebSocket error: $err');
          _handleDisconnect();
        },
      );
    } catch (e) {
      _isConnecting = false;
      debugPrint('Failed to connect WebSocket: $e');
      _handleDisconnect();
    }
  }

  void _startHeartbeat() {
    _pingTimer?.cancel();
    _pingTimer = Timer.periodic(const Duration(seconds: 25), (_) {
      if (_isConnected) {
        send({'type': 'ping'});
      }
    });
  }

  void _handleDisconnect() {
    _isConnected = false;
    _isConnecting = false;
    _connectionStateController.add(false);
    _pingTimer?.cancel();
    _reconnectTimer?.cancel();

    if (!_shouldReconnect || _token == null || _token!.isEmpty) return;

    // Exponential backoff: 1s -> 2s -> 4s -> 8s -> max 30s
    final backoffSeconds = min(pow(2, _reconnectAttempts).toInt(), 30);
    _reconnectAttempts++;

    debugPrint('WebSocket disconnected. Retrying in ${backoffSeconds}s (attempt $_reconnectAttempts)');

    _reconnectTimer = Timer(Duration(seconds: backoffSeconds), () {
      _doConnect();
    });
  }

  void joinRoom(String roomId) {
    if (roomId.isEmpty) return;
    _joinedRooms.add(roomId);
    if (_isConnected) {
      send({'type': 'join_room', 'room_id': roomId});
    }
  }

  void leaveRoom(String roomId) {
    if (roomId.isEmpty) return;
    _joinedRooms.remove(roomId);
    if (_isConnected) {
      send({'type': 'leave_room', 'room_id': roomId});
    }
  }

  void sendGPSUpdate({
    required String orderId,
    required double lat,
    required double lng,
    double heading = 0.0,
  }) {
    send({
      'type': 'gps_update',
      'order_id': orderId,
      'lat': lat,
      'lng': lng,
      'heading': heading,
      'timestamp': DateTime.now().millisecondsSinceEpoch,
    });
  }

  void send(Map<String, dynamic> data) {
    if (_isConnected && _channel != null) {
      try {
        _channel!.sink.add(jsonEncode(data));
      } catch (e) {
        debugPrint('Error sending WS payload: $e');
      }
    }
  }

  void disconnect() {
    _shouldReconnect = false;
    _isConnecting = false;
    _pingTimer?.cancel();
    _reconnectTimer?.cancel();
    _channelSub?.cancel();
    _channel?.sink.close();
    _isConnected = false;
    _userId = null;
    _role = null;
    _token = null;
    _joinedRooms.clear();
    _connectionStateController.add(false);
  }

  void dispose() {
    _pingTimer?.cancel();
    _reconnectTimer?.cancel();
    _channel?.sink.close();
    _messageController.close();
    _connectionStateController.close();
  }
}
