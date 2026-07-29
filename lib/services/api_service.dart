import 'dart:convert';
import 'package:http/http.dart' as http;
import '../config/app_config.dart';

class RoomNotFoundException implements Exception {}

class ApiService {
  static const String _baseUrl = AppConfig.apiBaseUrl;

  static final _headers = {
    'Content-Type': 'application/json',
    'Accept': 'application/json',
  };

  // ── POST /api/rooms
  static Future<Map<String, dynamic>> createRoom({
    required String username,
    required String uuid,
  }) async {
    final res = await http.post(
      Uri.parse('$_baseUrl/rooms'),
      headers: _headers,
      body: jsonEncode({'username': username, 'uuid': uuid}),
    );
    _checkStatus(res);
    return jsonDecode(res.body) as Map<String, dynamic>;
  }

  // ── POST /api/rooms/{code}/join
  static Future<Map<String, dynamic>> joinRoom({
    required String roomCode,
    required String username,
    required bool isHost,
    required String uuid,
  }) async {
    final res = await http.post(
      Uri.parse('$_baseUrl/rooms/$roomCode/join'),
      headers: _headers,
      body: jsonEncode({'username': username, 'is_host': isHost, 'uuid': uuid}),
    );
    _checkStatus(res);
    return jsonDecode(res.body) as Map<String, dynamic>;
  }

  // ── GET /api/rooms/{code}
  static Future<Map<String, dynamic>> getRoom(String roomCode) async {
    final res = await http.get(
      Uri.parse('$_baseUrl/rooms/$roomCode'),
      headers: _headers,
    );
    _checkStatus(res);
    return jsonDecode(res.body) as Map<String, dynamic>;
  }

  // ── PATCH /api/rooms/{code}/settings
  static Future<void> updateRoomSettings({
    required String roomCode,
    required String category,
    required String timeLimit,
    required int maxPlayers,
  }) async {
    final res = await http.patch(
      Uri.parse('$_baseUrl/rooms/$roomCode/settings'),
      headers: _headers,
      body: jsonEncode({
        'category': category,
        'time_limit': timeLimit,
        'max_players': maxPlayers,
      }),
    );
    _checkStatus(res);
  }

  // ── DELETE /api/rooms/{code}/leave
  static Future<void> leaveRoom({
    required String roomCode,
    required int playerId,
  }) async {
    final res = await http.delete(
      Uri.parse('$_baseUrl/rooms/$roomCode/leave'),
      headers: _headers,
      body: jsonEncode({'player_id': playerId}),
    );
    _checkStatus(res);
  }

  // ── POST /api/rooms/{code}/chat
  static Future<void> sendChatMessage({
    required String roomCode,
    required String username,
    required String message,
  }) async {
    final res = await http.post(
      Uri.parse('$_baseUrl/rooms/$roomCode/chat'),
      headers: _headers,
      body: jsonEncode({'username': username, 'message': message}),
    );
    _checkStatus(res);
  }

  // ── POST /api/rooms/{code}/start
  static Future<void> startGame({required String roomCode}) async {
    final res = await http.post(
      Uri.parse('$_baseUrl/rooms/$roomCode/start'),
      headers: _headers,
    );
    _checkStatus(res);
  }

  // ── POST /api/rooms/{code}/score
  static Future<void> submitScore({
    required String roomCode,
    required String username,
    required int score,
    required int questionNumber,
  }) async {
    for (int attempt = 0; attempt < 2; attempt++) {
      try {
        final res = await http.post(
          Uri.parse('$_baseUrl/rooms/$roomCode/score'),
          headers: _headers,
          body: jsonEncode({
            'username': username,
            'score': score,
            'question_number': questionNumber,
          }),
        );
        _checkStatus(res);
        return;
      } catch (e) {
        if (attempt == 1) rethrow; // gagal 2x, lempar ke caller
        await Future.delayed(const Duration(milliseconds: 300));
      }
    }
  }

  static Future<void> rejoinRoom({
    required String roomCode,
    required String username,
    required String uuid,
  }) async {
    final res = await http.post(
      Uri.parse('$_baseUrl/rooms/$roomCode/rejoin'),
      headers: _headers,
      body: jsonEncode({'username': username, 'uuid': uuid}),
    );
    _checkStatus(res);
  }

  static Future<void> finishGame({required String roomCode}) async {
    final res = await http.post(
      Uri.parse('$_baseUrl/rooms/$roomCode/finish'),
      headers: _headers,
    );
    _checkStatus(res);
  }

  static Future<void> resetRoom({required String roomCode}) async {
    final res = await http.post(
      Uri.parse('$_baseUrl/rooms/$roomCode/reset'),
      headers: _headers,
    );
    _checkStatus(res);
  }

  static Future<void> setPlayerOffline({
    required String roomCode,
    required int playerId,
  }) async {
    final res = await http.post(
      Uri.parse('$_baseUrl/rooms/$roomCode/offline'),
      headers: _headers,
      body: jsonEncode({'player_id': playerId}),
    );

    _checkStatus(res);
  }

  static Future<bool> checkUsername({
    required String roomCode,
    required String username,
  }) async {
    final uri = Uri.parse(
      '$_baseUrl/rooms/$roomCode/check-username',
    ).replace(queryParameters: {'username': username});

    final response = await http.get(uri, headers: _headers);
    if (response.statusCode == 200) {
      final data = jsonDecode(response.body) as Map<String, dynamic>;
      return (data['available'] as bool?) ?? false;
    }
    if (response.statusCode == 404) {
      throw RoomNotFoundException();
    }
    return false;
  }

  // Tambah method baru
  static Future<List<Map<String, dynamic>>> getRoomQuestions({
    required String roomCode,
  }) async {
    final res = await http.get(
      Uri.parse('$_baseUrl/rooms/$roomCode/questions'),
      headers: _headers,
    );
    _checkStatus(res);

    final data = jsonDecode(res.body) as Map<String, dynamic>;
    final questions = (data['questions'] as List<dynamic>)
        .map((q) => q as Map<String, dynamic>)
        .toList();

    return questions;
  }

  static Future<int> nextQuestion({
    required String roomCode,
    required int questionIndex,
  }) async {
    final res = await http.post(
      Uri.parse('$_baseUrl/rooms/$roomCode/next-question'),
      headers: _headers,
      body: jsonEncode({'question_index': questionIndex}),
    );
    _checkStatus(res);
    final data = jsonDecode(res.body) as Map<String, dynamic>;
    return (data['server_time'] as num?)?.toInt() ??
        DateTime.now().millisecondsSinceEpoch;
  }

  static Future<void> kickPlayer({
    required String roomCode,
    required int requesterId,
    required int targetId,
  }) async {
    final res = await http.post(
      Uri.parse('$_baseUrl/rooms/$roomCode/kick'),
      headers: {'Content-Type': 'application/json'},
      body: jsonEncode({'requester_id': requesterId, 'target_id': targetId}),
    );

    if (res.statusCode != 200) {
      final body = jsonDecode(res.body);
      throw Exception(body['message'] ?? 'Gagal mengeluarkan player');
    }
  }

  // ── Helper: lempar exception kalau status bukan 2xx ──
  static void _checkStatus(http.Response res) {
    if (res.statusCode >= 400) {
      final body = jsonDecode(res.body);
      throw Exception(body['message'] ?? 'Server error ${res.statusCode}');
    }
  }
}
