import 'dart:async';
import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:web_socket_channel/web_socket_channel.dart';
import '../config/app_config.dart';

/// Event WS yang sudah didekode & dinormalisasi.
/// `data` selalu Map, walau payload aslinya String-encoded atau kosong.
class WsEvent {
  final String event;
  final Map<String, dynamic> data;
  const WsEvent(this.event, this.data);
}

class WebSocketService {
  WebSocketService._();
  static final WebSocketService instance = WebSocketService._();

  // ── Config — cukup ubah di sini kalau pindah host/appKey ──
  static const String _host = AppConfig.wsHost;
  static const String _appKey = AppConfig.reverbAppKey;
  static const Duration _pingInterval = Duration(seconds: 25);
  static const Duration _reconnectDelay = Duration(seconds: 3);

  WebSocketChannel? _channel;
  StreamSubscription? _channelSub;
  Timer? _pingTimer;
  Timer? _reconnectTimer;

  bool _isConnecting = false;
  bool _manuallyDisconnected = false;
  bool _subscribed = false;
  String? _currentRoomCode;

  final _eventController = StreamController<WsEvent>.broadcast();

  /// Stream event domain (PlayerJoined, ScoreUpdated, dst) — sudah bersih
  /// dari noise pusher:connection_established/ping/pong/subscription_succeeded.
  Stream<WsEvent> get events => _eventController.stream;

  bool get isConnected => _channel != null;
  bool get isSubscribed => _subscribed;
  String? get currentRoomCode => _currentRoomCode;

  /// Connect ke room tertentu. Kalau sudah connect ke room yang sama,
  /// tidak melakukan apa-apa (dipanggil ulang oleh screen berikutnya = aman).
  Future<void> connect(String roomCode) async {
    if (_currentRoomCode == roomCode && (_channel != null || _isConnecting)) {
      return;
    }
    _currentRoomCode = roomCode;
    _manuallyDisconnected = false;
    await _openConnection();
  }

  Future<void> _openConnection() async {
    if (_isConnecting || _currentRoomCode == null) return;
    _isConnecting = true;
    _subscribed = false;

    try {
      final uri = Uri(
        host: _host,
        port: AppConfig.wsPort,
        scheme: AppConfig.wsScheme,
        path: '/app/$_appKey',
        queryParameters: {
          'protocol': '7',
          'client': 'flutter',
          'version': '1.0',
          'flash': 'false',
        },
      );

      await _channelSub?.cancel();
      _channel?.sink.close();
      _channel = WebSocketChannel.connect(uri);

      _channelSub = _channel!.stream.listen(
        _handleRawMessage,
        onError: (e) {
          debugPrint('[WebSocketService] error: $e');
          _scheduleReconnect();
        },
        onDone: () {
          debugPrint('[WebSocketService] closed');
          _scheduleReconnect();
        },
      );

      debugPrint('[WebSocketService] connecting to room.$_currentRoomCode');
    } catch (e) {
      debugPrint('[WebSocketService] connect error: $e');
      _scheduleReconnect();
    } finally {
      _isConnecting = false;
    }
  }

  void _handleRawMessage(dynamic raw) {
    final decoded = jsonDecode(raw as String) as Map<String, dynamic>;
    final eventName = decoded['event'] as String? ?? '';

    if (eventName == 'pusher:connection_established') {
      debugPrint('[WebSocketService] connected ✓');
      _subscribeToCurrentRoom();
      _startPing();
      return;
    }

    if (eventName == 'pusher:pong') return;

    if (eventName == 'pusher_internal:subscription_succeeded') {
      _subscribed = true;
      debugPrint('[WebSocketService] subscribed room.$_currentRoomCode ✓');
      return;
    }

    final rawData = decoded['data'];
    Map<String, dynamic> data;
    if (rawData is String) {
      data = jsonDecode(rawData) as Map<String, dynamic>;
    } else if (rawData is Map) {
      data = Map<String, dynamic>.from(rawData);
    } else {
      data = const {};
    }

    _eventController.add(WsEvent(eventName, data));
  }

  void _subscribeToCurrentRoom() {
    if (_currentRoomCode == null) return;
    _send({
      'event': 'pusher:subscribe',
      'data': {'channel': 'room.$_currentRoomCode'},
    });
  }

  void _startPing() {
    _pingTimer?.cancel();
    _pingTimer = Timer.periodic(_pingInterval, (_) {
      _send({'event': 'pusher:ping', 'data': {}});
    });
  }

  void _scheduleReconnect() {
    _pingTimer?.cancel();
    if (_manuallyDisconnected || _currentRoomCode == null) return;
    _reconnectTimer?.cancel();
    _reconnectTimer = Timer(_reconnectDelay, () {
      debugPrint('[WebSocketService] reconnecting...');
      _openConnection();
    });
  }

  void _send(Map<String, dynamic> payload) {
    try {
      _channel?.sink.add(jsonEncode(payload));
    } catch (e) {
      debugPrint('[WebSocketService] send error: $e');
    }
  }

  /// Dipanggil saat player benar-benar keluar room (bukan pindah screen).
  void unsubscribeCurrentRoom() {
    if (_currentRoomCode == null) return;
    _send({
      'event': 'pusher:unsubscribe',
      'data': {'channel': 'room.$_currentRoomCode'},
    });
  }

  /// Tutup koneksi total. Panggil ini HANYA saat leave room / kembali ke Home,
  /// JANGAN dipanggil di dispose() screen biasa (Lobby→Game→FinalScore
  /// harus tetap pakai socket yang sama).
  void disconnect() {
    _manuallyDisconnected = true;
    _pingTimer?.cancel();
    _reconnectTimer?.cancel();
    _channelSub?.cancel();
    _channel?.sink.close();
    _channel = null;
    _currentRoomCode = null;
    _subscribed = false;
  }
}
