import 'package:dialogen_frontend/services/audio_service.dart';
import 'package:dialogen_frontend/services/uuid_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_svg/flutter_svg.dart';
import '../services/api_service.dart';
import '../widgets/chat_widget.dart';
import 'dart:async';
import '../services/chat_service.dart';
import '../services/websocket_service.dart';

Color hexToColor(String hex) {
  final h = hex.replaceAll('#', '');
  return Color(int.parse('FF$h', radix: 16));
}

// Model data player
class PlayerModel {
  final int id;
  final String username;
  final bool isHost;
  final bool isOnline;
  final String colorAvatar; // ← baru
  final int lobbyPosition;

  const PlayerModel({
    required this.id,
    required this.username,
    required this.isHost,
    this.isOnline = true,
    this.colorAvatar = '#FFB4B4',
    this.lobbyPosition = 0,
  });

  // Buat dari JSON response Laravel
  factory PlayerModel.fromJson(Map<String, dynamic> json) {
    return PlayerModel(
      id: (json['id'] as int?) ?? 0,
      username: json['username'] as String,
      isHost: (json['is_host'] as bool?) ?? false,
      colorAvatar: (json['color_avatar'] as String?) ?? '#FFB4B4',
      lobbyPosition: (json['lobby_position'] as int?) ?? 0,
      isOnline: json['is_online'] ?? false,
    );
  }
}

class GameSettings {
  String mode;
  String timeLimit;

  GameSettings({this.mode = 'Bahasa Jawa', this.timeLimit = '2'});
}

class LobbyScreen extends StatefulWidget {
  const LobbyScreen({super.key});

  @override
  State<LobbyScreen> createState() => _LobbyScreenState();
}

class _LobbyScreenState extends State<LobbyScreen>
    with TickerProviderStateMixin {
  // ── State ──
  bool _isLoading = false; // loading aksi (start/leave)
  bool _isLoadingRoom = true;
  String? _status;
  String? _error;
  String? _success;

  // Data dari arguments (dikirim dari CreateRoomScreen)
  bool _isHost = false;
  bool _questionsReady = false;
  String _roomCode = '';
  String _username = '';
  int _playerId = 0;

  bool _isShowingLeaveDialog = false;
  StreamSubscription<WsEvent>? _wsSub;

  int _maxPlayers = 4;
  final GameSettings _gameSettings = GameSettings();

  List<Map<String, dynamic>> _lobbyQuestions = []; // ← baru
  List<PlayerModel> _players = [];

  static const _validLanguages = [
    'Bahasa Jawa',
    'Bahasa Sunda',
    'Bahasa Minangkabau',
    'Bahasa Bali',
    'Bahasa Bugis',
  ];

  String _resolveValidMode(String? category) {
    if (category != null && _validLanguages.contains(category)) {
      return category;
    }
    return _validLanguages.first; // fallback aman ke 'Bahasa Jawa'
  }

  String getTimeLabel(String value) {
    switch (value) {
      case '1':
        return '5 detik';
      case '2':
        return '15 detik';
      case '3':
        return '30 detik';
      default:
        return '$value detik';
    }
  }

  final GlobalKey<ChatWidgetState> _chatKey = GlobalKey();

  // ── Animasi ──
  late AnimationController _fadeInCtrl;
  late AnimationController _errorToastCtrl;
  late Animation<double> _fadeIn;
  late Animation<Offset> _toastSlide;
  late Animation<double> _toastFade;
  late AnimationController _spinCtrl;
  late AnimationController _successToastCtrl;
  late Animation<Offset> _successToastSlide;
  late Animation<double> _successToastFade;

  // Flag agar didChangeDependencies tidak load ulang
  bool _argsLoaded = false;

  @override
  void initState() {
    super.initState();

    _fadeInCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 600),
    );
    _fadeIn = CurvedAnimation(parent: _fadeInCtrl, curve: Curves.easeOut);
    _fadeInCtrl.forward();

    _errorToastCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 500),
    );

    _successToastCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 500),
    );
    _successToastSlide =
        Tween<Offset>(begin: const Offset(1.5, 0), end: Offset.zero).animate(
          CurvedAnimation(parent: _successToastCtrl, curve: Curves.easeOut),
        );
    _successToastFade = CurvedAnimation(
      parent: _successToastCtrl,
      curve: Curves.easeOut,
    );

    _toastSlide = Tween<Offset>(
      begin: const Offset(1.5, 0),
      end: Offset.zero,
    ).animate(CurvedAnimation(parent: _errorToastCtrl, curve: Curves.easeOut));
    _toastFade = CurvedAnimation(
      parent: _errorToastCtrl,
      curve: Curves.easeOut,
    );

    _spinCtrl = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 1),
    )..repeat();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();

    // Ambil arguments dari Navigator — hanya sekali
    if (!_argsLoaded) {
      _argsLoaded = true;

      final args = ModalRoute.of(context)?.settings.arguments;
      if (args is Map) {
        _isHost = (args['is_host'] as bool?) ?? false;
        _roomCode = (args['room_code'] as String?) ?? '';
        ChatService.instance.initRoom(_roomCode);
        _username = (args['username'] as String?) ?? '';
        _playerId = (args['player_id'] as int?) ?? 0;
      }

      AudioService.instance.playLobbyMusic();

      if (_roomCode.isNotEmpty) {
        _loadRoom();
      } else {
        // Tidak ada room_code → kembali ke home
        setState(() => _isLoadingRoom = false);
        _showError('Room tidak ditemukan, kembali ke halaman utama...');
        Future.delayed(const Duration(seconds: 2), () {
          if (mounted) Navigator.pushReplacementNamed(context, '/');
        });
      }
    }
  }

  @override
  void dispose() {
    _fadeInCtrl.dispose();
    _errorToastCtrl.dispose();
    _successToastCtrl.dispose();
    _spinCtrl.dispose();
    _wsSub?.cancel();
    super.dispose();
  }

  Future<void> _loadRoom() async {
    setState(() => _isLoadingRoom = true);

    try {
      // =============================
      // Ambil data room pertama kali
      // =============================
      var data = await ApiService.getRoom(_roomCode);
      debugPrint("questions_ready dari API = ${data['questions_ready']}");

      final rawPlayers = (data['players'] as List<dynamic>?) ?? [];
      final uuid = await UuidService.getOrCreate();

      if (!mounted) return;

      setState(() {
        _maxPlayers = (data['max_players'] as int?) ?? 4;
        _gameSettings.mode = _resolveValidMode(data['category'] as String?);
        _gameSettings.timeLimit = (data['time_limit'] as String?) ?? '2';
        _questionsReady = _parseBool(data['questions_ready']);
        final rawQuestions = data['questions'] as List<dynamic>?;
        if (rawQuestions != null && rawQuestions.isNotEmpty) {
          _lobbyQuestions = rawQuestions
              .map((q) => Map<String, dynamic>.from(q as Map))
              .toList();
        }
        _players = rawPlayers
            .map((p) => PlayerModel.fromJson(p as Map<String, dynamic>))
            .toList();
      });
      _wsSub ??= WebSocketService.instance.events.listen(_handleWsEvent);
      await WebSocketService.instance.connect(_roomCode);
      await ApiService.rejoinRoom(
        roomCode: _roomCode,
        username: _username,
        uuid: uuid,
      );
      data = await ApiService.getRoom(_roomCode);

      final latestPlayers = (data['players'] as List<dynamic>?) ?? [];

      if (!mounted) return;

      setState(() {
        _maxPlayers = (data['max_players'] as int?) ?? _maxPlayers;
        _gameSettings.mode = _resolveValidMode(data['category'] as String?);
        _gameSettings.timeLimit =
            (data['time_limit'] as String?) ?? _gameSettings.timeLimit;
        _questionsReady = _parseBool(data['questions_ready']);
        final rawQ = data['questions'] as List<dynamic>?;
        if (rawQ != null && rawQ.isNotEmpty) {
          _lobbyQuestions = rawQ
              .map((q) => Map<String, dynamic>.from(q as Map))
              .toList();
        }

        _players = latestPlayers
            .map((p) => PlayerModel.fromJson(p as Map<String, dynamic>))
            .toList();

        _isLoadingRoom = false;
      });
    } catch (e) {
      if (!mounted) return;

      setState(() {
        _isLoadingRoom = false;
      });

      _showError(
        'Gagal memuat room: ${e.toString().replaceAll("Exception: ", "")}',
      );
    }
  }

  bool _parseBool(dynamic val) {
    if (val is bool) return val;
    if (val is int) return val == 1;
    return false;
  }

  void _handleWsEvent(WsEvent e) {
    final event = e.event;
    final data = e.data;

    debugPrint('Event: $event');

    switch (event) {
      case 'PlayerJoined':
        final rawPlayers = data['all_players'] as List<dynamic>? ?? [];

        setState(() {
          _players = rawPlayers
              .map((p) => PlayerModel.fromJson(Map<String, dynamic>.from(p)))
              .toList();
        });
        break;

      case 'SettingsUpdated':
        setState(() {
          _gameSettings.mode = _resolveValidMode(data['category'] as String?);
          _gameSettings.timeLimit =
              (data['time_limit'] as String?) ?? _gameSettings.timeLimit;
          _maxPlayers = (data['max_players'] as int?) ?? _maxPlayers;
          _questionsReady = _parseBool(data['questions_ready']);

          final rawQuestions = data['questions'] as List<dynamic>?;
          if (rawQuestions != null && rawQuestions.isNotEmpty) {
            _lobbyQuestions = rawQuestions
                .map((q) => Map<String, dynamic>.from(q as Map))
                .toList();
          }
        });
        break;

      case 'PlayerLeft':
        final rawPlayers = (data['all_players'] as List<dynamic>?) ?? [];
        final newHostId = data['new_host_id'] as int?;

        if (!mounted) return;

        if (newHostId != null && newHostId == _playerId) {
          setState(() {
            _isHost = true;
            _players = rawPlayers
                .map((p) => PlayerModel.fromJson(p as Map<String, dynamic>))
                .toList();
          });
          _showSuccess('Kamu sekarang menjadi Host!');
        } else {
          setState(() {
            _players = rawPlayers
                .map((p) => PlayerModel.fromJson(p as Map<String, dynamic>))
                .toList();
          });
        }
        break;

      case 'ChatMessageSent':
        final sender = (data['username'] as String?) ?? '';
        final message = (data['message'] as String?) ?? '';

        if (sender != _username) {
          _chatKey.currentState?.receiveMessage(sender, message);
        }
        break;

      case 'GameStarted':
        _navigateToGame(data);
        break;

      case 'PlayerOffline':
        final rawPlayers = data['all_players'] as List<dynamic>? ?? [];
        final newHostId = data['new_host_id'] as int?;

        if (newHostId != null && newHostId == _playerId) {
          _isHost = true;
          _showSuccess('Kamu sekarang menjadi Host!');
        }

        setState(() {
          _players = rawPlayers
              .map((p) => PlayerModel.fromJson(Map<String, dynamic>.from(p)))
              .toList();
        });
        break;

      case 'PlayerKicked':
        final kickedId = data['kicked_player_id'] as int?;

        if (kickedId != null && kickedId == _playerId) {
          _handleBeingKicked();
          return;
        }

        final rawPlayers = data['all_players'] as List<dynamic>? ?? [];
        setState(() {
          _players = rawPlayers
              .map((p) => PlayerModel.fromJson(Map<String, dynamic>.from(p)))
              .toList();
        });
        break;
    }
  }

  void _showError(String msg) {
    if (!mounted) return;
    setState(() => _error = msg);
    _errorToastCtrl.forward(from: 0);
    Future.delayed(const Duration(seconds: 5), () {
      if (!mounted) return;
      _errorToastCtrl.reverse().then((_) {
        if (mounted) setState(() => _error = null);
      });
    });
  }

  void _showSuccess(String msg) {
    if (!mounted) return;
    setState(() => _success = msg);
    _successToastCtrl.forward(from: 0);
    Future.delayed(const Duration(seconds: 4), () {
      if (!mounted) return;
      _successToastCtrl.reverse().then((_) {
        if (mounted) setState(() => _success = null);
      });
    });
  }

  void _copyRoomCode() {
    Clipboard.setData(ClipboardData(text: _roomCode));
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Room code disalin!'),
        duration: Duration(seconds: 2),
      ),
    );
  }

  void _increaseMaxPlayers() {
    if (_maxPlayers < 10) {
      _broadcastSettings(maxPlayers: _maxPlayers + 1);
    }
  }

  void _decreaseMaxPlayers() {
    if (_maxPlayers > _players.length && _maxPlayers > 2) {
      _broadcastSettings(maxPlayers: _maxPlayers - 1);
    }
  }

  Future<void> _handleStartGame() async {
    if (_players.length < 2) return;
    setState(() {
      _isLoading = true;
      _status = 'Starting game...';
    });
    try {
      await ApiService.startGame(roomCode: _roomCode);
      // Host tidak perlu navigate manual — event WS GameStarted
      // akan diterima oleh host juga dan trigger _navigateToGame()
    } catch (e) {
      _showError(e.toString().replaceAll('Exception: ', ''));
      if (mounted) setState(() => _isLoading = false);
    }
    // _isLoading sengaja TIDAK di-reset di finally,
    // biar overlay tetap tampil sampai navigate
  }

  Future<void> _handleLeaveRoom() async {
    setState(() {
      _isLoading = true;
      _status = 'Leaving room...';
    });
    try {
      await ApiService.leaveRoom(roomCode: _roomCode, playerId: _playerId);
      WebSocketService.instance.unsubscribeCurrentRoom();
      WebSocketService.instance.disconnect();
      if (mounted) Navigator.pushReplacementNamed(context, '/');
    } catch (e) {
      _showError(e.toString().replaceAll('Exception: ', ''));
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _handleKickPlayer(PlayerModel player) async {
    final confirm = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: const Text(
          'Keluarkan Player?',
          style: TextStyle(fontWeight: FontWeight.w700),
        ),
        content: Text('${player.username} akan dikeluarkan dari room ini.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Batal'),
          ),
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text(
              'Ya, Keluarkan',
              style: TextStyle(
                color: Color(0xFFFF0000),
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
      ),
    );

    if (confirm != true) return;

    try {
      await ApiService.kickPlayer(
        roomCode: _roomCode,
        requesterId: _playerId,
        targetId: player.id,
      );
      // list player bakal ke-update otomatis lewat event WS PlayerKicked
    } catch (e) {
      _showError(e.toString().replaceAll('Exception: ', ''));
    }
  }

  Future<void> _handleBeingKicked() async {
    if (!mounted) return;
    WebSocketService.instance.unsubscribeCurrentRoom();
    WebSocketService.instance.disconnect();

    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: const Text(
          'Dikeluarkan dari Room',
          style: TextStyle(fontWeight: FontWeight.w700),
        ),
        content: const Text('Host telah mengeluarkanmu dari room ini.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('OK'),
          ),
        ],
      ),
    );

    if (mounted) Navigator.pushReplacementNamed(context, '/');
  }

  Future<void> _onBackPressed() async {
    if (_isShowingLeaveDialog || _isLoading) return;
    _isShowingLeaveDialog = true;

    final shouldLeave = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: const Text(
          'Keluar dari Room?',
          style: TextStyle(fontWeight: FontWeight.w700),
        ),
        content: const Text(
          'Kamu akan meninggalkan room ini dan kembali ke halaman utama.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Batal'),
          ),
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text(
              'Ya, Keluar',
              style: TextStyle(
                color: Color(0xFFFF0000),
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
      ),
    );

    _isShowingLeaveDialog = false;

    if (shouldLeave == true) {
      await _handleLeaveRoom();
    }
  }

  void _broadcastSettings({int? maxPlayers}) {
    if (!_isHost) return;
    ApiService.updateRoomSettings(
      roomCode: _roomCode,
      category: _gameSettings.mode,
      timeLimit: _gameSettings.timeLimit,
      maxPlayers: maxPlayers ?? _maxPlayers,
    );
  }

  void _navigateToGame(Map<String, dynamic> data) {
    AudioService.instance.playGameMusic();

    // Soal dari GameStarted event (paling fresh),
    // fallback ke _lobbyQuestions kalau ada
    final rawQuestions = data['questions'] as List<dynamic>?;
    final questions = rawQuestions != null && rawQuestions.isNotEmpty
        ? rawQuestions.map((q) => Map<String, dynamic>.from(q as Map)).toList()
        : _lobbyQuestions;

    Navigator.pushReplacementNamed(
      context,
      '/game',
      arguments: {
        'username': _username,
        'is_host': _isHost,
        'room_code': _roomCode,
        'category': data['category'] ?? _gameSettings.mode,
        'time_limit': data['time_limit'] ?? _gameSettings.timeLimit,
        'player_id': _playerId,
        'questions': questions, // ← baru
        'players': _players
            .map(
              (p) => {
                'username': p.username,
                'is_host': p.isHost,
                'color_avatar': p.colorAvatar,
                'lobby_position': p.lobbyPosition,
              },
            )
            .toList(),
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, result) {
        if (didPop) return;
        _onBackPressed();
      },
      child: AnnotatedRegion<SystemUiOverlayStyle>(
        value: SystemUiOverlayStyle.light,
        child: Scaffold(
          backgroundColor: Colors.transparent,
          body: Stack(
            children: [
              _buildBackground(),
              FadeTransition(opacity: _fadeIn, child: _buildBody()),
              ChatWidget(
                key: _chatKey,
                username: _username,
                playerNames: _players.map((p) => p.username).toList(),
                roomCode: _roomCode,
                currentUsername: _username,
              ),
              if (_isLoading || _isLoadingRoom)
                _LoadingOverlay(
                  status: _isLoadingRoom ? 'Memuat room...' : _status,
                ),
              if (_error != null) _buildErrorToast(),
              if (_success != null) _buildSuccessToast(),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildBackground() {
    return Container(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            Color(0xFFFF0000),
            Color(0xFFFF0000),
            Color(0xFFFFFFFF),
            Color(0xFFFFFFFF),
          ],
          stops: [0.0, 0.02, 0.20, 1.0],
        ),
      ),
    );
  }

  Widget _buildBody() {
    return SafeArea(
      child: Column(
        children: [
          _buildHeader(),
          Expanded(
            child: SingleChildScrollView(
              physics: const ClampingScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(0, 0, 0, 16),
              child: Column(
                children: [
                  _buildPlayerList(),
                  const SizedBox(height: 8),
                  _buildSidebar(),
                  const SizedBox(height: 8),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    child: _buildLeaveButton(),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildHeader() {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(
            _isHost ? 'Lobby Host' : 'Lobby Player',
            style: const TextStyle(
              color: Colors.white,
              fontSize: 20,
              fontWeight: FontWeight.w700,
            ),
          ),
          Row(
            children: [
              Container(
                width: 33,
                height: 33,
                decoration: const BoxDecoration(
                  color: Color.fromARGB(255, 252, 162, 171),
                  shape: BoxShape.circle,
                ),
                child: SvgPicture.asset(
                  'assets/image/cube.svg',
                  fit: BoxFit.contain,
                ),
              ),
              const SizedBox(width: 8),
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Kode Room',
                    style: TextStyle(color: Colors.white, fontSize: 12),
                  ),
                  Text(
                    _roomCode.isEmpty ? '------' : _roomCode,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ),
              if (_isHost) ...[
                const SizedBox(width: 8),
                GestureDetector(
                  onTap: _copyRoomCode,
                  child: Container(
                    padding: const EdgeInsets.all(6),
                    decoration: BoxDecoration(
                      color: Colors.white.withOpacity(0.20),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: const Icon(
                      Icons.copy_rounded,
                      color: Colors.white,
                      size: 18,
                    ),
                  ),
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildPlayerList() {
    final onlinePlayers = _players.where((p) => p.isOnline).length;
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: const BorderRadius.only(
          topLeft: Radius.circular(16),
          topRight: Radius.circular(16),
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.08),
            blurRadius: 16,
            offset: const Offset(0, -4),
          ),
        ],
      ),
      padding: const EdgeInsets.all(12),
      child: Column(
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Text(
                'Dashboard Player',
                style: TextStyle(
                  color: Colors.black,
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(width: 8),
              Text(
                '$onlinePlayers/$_maxPlayers',
                style: TextStyle(color: Colors.grey[600], fontSize: 13),
              ),
            ],
          ),
          const SizedBox(height: 12),
          ConstrainedBox(
            constraints: BoxConstraints(
              maxHeight: MediaQuery.of(context).size.height * 0.38,
            ),
            child: _isLoadingRoom
                // Saat loading pertama kali: tampilkan skeleton
                ? ListView.builder(
                    shrinkWrap: true,
                    physics: const ClampingScrollPhysics(),
                    itemCount: _maxPlayers,
                    itemBuilder: (_, i) => _buildSkeletonSlot(),
                  )
                : ListView(
                    shrinkWrap: true,
                    physics: const ClampingScrollPhysics(),
                    children: [
                      ..._players.map((p) => _buildPlayerTile(p)),
                      ...List.generate(
                        (_maxPlayers - _players.length).clamp(0, _maxPlayers),
                        (i) => _buildEmptySlot(i),
                      ),
                    ],
                  ),
          ),
        ],
      ),
    );
  }

  // Skeleton placeholder saat loading
  Widget _buildSkeletonSlot() {
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
      decoration: BoxDecoration(
        color: Colors.grey[200],
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        children: [
          Container(
            width: 48,
            height: 48,
            decoration: const BoxDecoration(
              color: Colors.white,
              shape: BoxShape.circle,
            ),
          ),
          const SizedBox(width: 12),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(width: 100, height: 12, color: Colors.white),
              const SizedBox(height: 6),
              Container(width: 60, height: 10, color: Colors.white),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildPlayerTile(PlayerModel player) {
    final isReady = player.isOnline;
    final canKick = _isHost && !player.isHost;

    return Stack(
      clipBehavior: Clip.none,
      children: [
        Container(
          margin: const EdgeInsets.only(bottom: 8),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          decoration: BoxDecoration(
            color: const Color(0xFFFF0000),
            borderRadius: BorderRadius.circular(12),
            boxShadow: [
              BoxShadow(
                color: const Color(0xFFFF0000).withOpacity(0.25),
                blurRadius: 10,
                offset: const Offset(0, 3),
              ),
            ],
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Row(
                children: [
                  Stack(
                    clipBehavior: Clip.none,
                    children: [
                      Container(
                        width: 48,
                        height: 48,
                        decoration: BoxDecoration(
                          color: hexToColor(player.colorAvatar),
                          shape: BoxShape.circle,
                          boxShadow: [
                            BoxShadow(
                              color: Colors.black.withOpacity(0.15),
                              blurRadius: 4,
                            ),
                          ],
                        ),
                        child: Center(
                          child: Text(
                            player.username.substring(0, 1).toUpperCase(),
                            style: const TextStyle(
                              color: Colors.black,
                              fontWeight: FontWeight.w700,
                              fontSize: 18,
                            ),
                          ),
                        ),
                      ),
                      Positioned(
                        bottom: -2,
                        right: -2,
                        child: Container(
                          width: 20,
                          height: 20,
                          decoration: BoxDecoration(
                            color: player.isHost
                                ? const Color(0xFFFBBF24)
                                : const Color(0xFF4ADE80),
                            shape: BoxShape.circle,
                            border: Border.all(color: Colors.white, width: 2),
                          ),
                          child: Icon(
                            player.isHost
                                ? Icons.star_rounded
                                : Icons.check_rounded,
                            color: Colors.white,
                            size: 11,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(width: 12),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        player.username,
                        style: const TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.w500,
                          fontSize: 14,
                        ),
                      ),
                      Text(
                        player.isHost ? 'Host' : 'Player',
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 12,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
              // ── Status: loading spinner atau online dot ──
              Row(
                children: [
                  if (!isReady) ...[
                    SizedBox(
                      width: 14,
                      height: 14,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white.withOpacity(0.8),
                      ),
                    ),
                    const SizedBox(width: 6),
                    Text(
                      'Loading...',
                      style: TextStyle(
                        color: Colors.white.withOpacity(0.8),
                        fontSize: 12,
                      ),
                    ),
                  ] else ...[
                    _PulseDot(),
                    const SizedBox(width: 6),
                    const Text(
                      'Online',
                      style: TextStyle(color: Colors.white, fontSize: 12),
                    ),
                  ],
                ],
              ),
            ],
          ),
        ),
        if (canKick)
          Positioned(
            top: -6,
            right: -6,
            child: GestureDetector(
              onTap: () => _handleKickPlayer(player),
              child: Container(
                width: 22,
                height: 22,
                decoration: BoxDecoration(
                  color: Colors.white,
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: const Color(0xFFFF0000),
                    width: 1.5,
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withOpacity(0.15),
                      blurRadius: 4,
                    ),
                  ],
                ),
                child: const Icon(
                  Icons.close_rounded,
                  color: Color(0xFFFF0000),
                  size: 14,
                ),
              ),
            ),
          ),
      ],
    );
  }

  Widget _buildEmptySlot(int index) {
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.symmetric(vertical: 16),
      decoration: BoxDecoration(
        color: const Color(0xFFFF0000).withOpacity(0.08),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.black.withOpacity(0.20), width: 2),
      ),
      child: const Center(
        child: Text(
          'Menunggu Player...',
          style: TextStyle(color: Color(0xFF9CA3AF), fontSize: 14),
        ),
      ),
    );
  }

  Widget _buildSidebar() {
    debugPrint("_questionsReady = $_questionsReady");
    if (_isHost) {
      final allOnline =
          _players.isNotEmpty && _players.every((p) => p.isOnline);
      return Column(
        children: [
          _buildGameSettings(),
          const SizedBox(height: 8),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: _buildStartButton(),
          ),
          if (!_questionsReady)
            const Padding(
              padding: EdgeInsets.only(top: 6),
              child: Text(
                'Menyiapkan soal...',
                style: TextStyle(color: Color(0xFFEF4444), fontSize: 13),
              ),
            )
          else if (_players.length < 2)
            const Padding(
              padding: EdgeInsets.only(top: 6),
              child: Text(
                'Setidaknya 2 player diperlukan',
                style: TextStyle(color: Color(0xFFEF4444), fontSize: 13),
              ),
            )
          else if (!allOnline)
            const Padding(
              padding: EdgeInsets.only(top: 6),
              child: Text(
                'Menunggu semua player siap...',
                style: TextStyle(color: Color(0xFFEF4444), fontSize: 13),
              ),
            ),
        ],
      );
    } else {
      return Column(
        children: [
          _buildRoomInfo(),
          const SizedBox(height: 8),
          _buildWaitingCard(),
        ],
      );
    }
  }

  Widget _buildGameSettings() {
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 16),
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.black.withOpacity(0.85), width: 1),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.10),
            blurRadius: 14,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Game Settings',
            style: TextStyle(
              color: Colors.black,
              fontSize: 18,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 16),
          const Text(
            'Kategori Bahasa',
            style: TextStyle(color: Colors.black, fontSize: 13),
          ),
          const SizedBox(height: 4),
          _buildDropdown(
            value: _gameSettings.mode,
            items: _validLanguages,
            onChanged: (val) {
              setState(() => _gameSettings.mode = val!);
              _broadcastSettings();
            },
            bgColor: const Color(0xFF201658),
            textColor: Colors.white,
          ),
          const SizedBox(height: 16),
          const Text(
            'Waktu Permainan',
            style: TextStyle(color: Colors.black, fontSize: 13),
          ),
          const SizedBox(height: 4),
          _buildDropdown(
            value: _gameSettings.timeLimit,
            items: const ['1', '2', '3'],
            labels: const ['5 detik', '15 detik', '30 detik'],
            onChanged: (val) {
              setState(() => _gameSettings.timeLimit = val!);
              _broadcastSettings();
            },
            bgColor: const Color(0xFFE5E7EB),
            textColor: Colors.black,
          ),
          const SizedBox(height: 16),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text(
                'Jumlah Player',
                style: TextStyle(color: Colors.black, fontSize: 13),
              ),
              Text(
                'Maks. 10 player',
                style: TextStyle(color: Colors.grey[500], fontSize: 11.5),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              GestureDetector(
                onTap: _maxPlayers > _players.length && _maxPlayers > 2
                    ? _decreaseMaxPlayers
                    : null,
                child: Container(
                  width: 32,
                  height: 32,
                  decoration: BoxDecoration(
                    color: (_maxPlayers > _players.length && _maxPlayers > 2)
                        ? Colors.grey[400]?.withOpacity(0.20)
                        : Colors.grey[200],
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Icon(
                    Icons.remove,
                    size: 16,
                    color: (_maxPlayers > _players.length && _maxPlayers > 2)
                        ? Colors.black
                        : Colors.grey[400],
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Column(
                  children: [
                    Text(
                      '$_maxPlayers',
                      style: const TextStyle(
                        color: Colors.black,
                        fontWeight: FontWeight.w700,
                        fontSize: 18,
                      ),
                    ),
                    Text(
                      'dari 10',
                      style: TextStyle(color: Colors.grey[400], fontSize: 10),
                    ),
                  ],
                ),
              ),
              GestureDetector(
                onTap: _maxPlayers < 10 ? _increaseMaxPlayers : null,
                child: Container(
                  width: 32,
                  height: 32,
                  decoration: BoxDecoration(
                    color: _maxPlayers < 10
                        ? const Color(0xFF201658)
                        : Colors.grey[300],
                    borderRadius: BorderRadius.circular(8),
                    boxShadow: _maxPlayers < 10
                        ? [
                            BoxShadow(
                              color: const Color(0xFF201658).withOpacity(0.3),
                              blurRadius: 6,
                              offset: const Offset(0, 2),
                            ),
                          ]
                        : null,
                  ),
                  child: Icon(
                    Icons.add,
                    size: 16,
                    color: _maxPlayers < 10 ? Colors.white : Colors.grey[500],
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildDropdown({
    required String value,
    required List<String> items,
    List<String>? labels,
    required ValueChanged<String?> onChanged,
    required Color bgColor,
    required Color textColor,
  }) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 2),
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: Colors.black.withOpacity(0.20)),
      ),
      child: DropdownButtonHideUnderline(
        child: DropdownButton<String>(
          value: value,
          dropdownColor: bgColor,
          style: TextStyle(color: textColor, fontSize: 14),
          icon: Icon(Icons.keyboard_arrow_down, color: textColor),
          isExpanded: true,
          items: items.asMap().entries.map((e) {
            final label = labels != null ? labels[e.key] : e.value;
            return DropdownMenuItem(
              value: e.value,
              child: Text(label, style: TextStyle(color: textColor)),
            );
          }).toList(),
          onChanged: onChanged,
        ),
      ),
    );
  }

  Widget _buildStartButton() {
    final onlinePlayers = _players.where((p) => p.isOnline).length;
    final allOnline = _players.isNotEmpty && _players.every((p) => p.isOnline);
    final canStart = onlinePlayers >= 2 && allOnline && _questionsReady;
    return SizedBox(
      width: double.infinity,
      child: ElevatedButton(
        onPressed: (canStart && !_isLoading) ? _handleStartGame : null,
        style: ElevatedButton.styleFrom(
          backgroundColor: const Color(0xFF201658),
          disabledBackgroundColor: Colors.grey[500],
          padding: const EdgeInsets.symmetric(vertical: 14),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
          elevation: canStart ? 4 : 0,
          shadowColor: const Color(0xFF201658).withOpacity(0.4),
        ),
        child: const Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Text(
              'Mulai Game',
              style: TextStyle(
                color: Colors.white,
                fontSize: 17,
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildRoomInfo() {
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 16),
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.black.withOpacity(0.85), width: 1),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.10),
            blurRadius: 14,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Informasi Room',
            style: TextStyle(
              color: Colors.black,
              fontSize: 18,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 8),
          _buildInfoRow('Kode Room', _roomCode),
          _buildInfoRow(
            'Kategori Bahasa',
            _gameSettings.mode.isEmpty ? 'Bahasa Jawa' : _gameSettings.mode,
          ),
          _buildInfoRow(
            'Waktu Permainan',
            _gameSettings.timeLimit == 'unlimited'
                ? 'Tidak Terbatas'
                : getTimeLabel(_gameSettings.timeLimit),
          ),
          _buildInfoRow('Jumlah Player', '${_players.length}/$_maxPlayers'),
        ],
      ),
    );
  }

  Widget _buildInfoRow(String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(
            label,
            style: const TextStyle(color: Colors.black, fontSize: 13),
          ),
          Text(
            value,
            style: const TextStyle(
              color: Colors.black,
              fontWeight: FontWeight.w500,
              fontSize: 13,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildWaitingCard() {
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 15),
      padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 70),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.black.withOpacity(0.85), width: 1),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.10),
            blurRadius: 14,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Column(
        children: [
          SizedBox(
            width: 72,
            height: 72,
            child: Stack(
              alignment: Alignment.center,
              children: [
                // ── Lingkaran latar (track) ──
                SizedBox(
                  width: 72,
                  height: 72,
                  child: CircularProgressIndicator(
                    value: 1.0, // penuh = track statis
                    strokeWidth: 5,
                    color: Colors.grey.shade200,
                  ),
                ),
                // ── Arc berputar ──
                SizedBox(
                  width: 72,
                  height: 72,
                  child: RotationTransition(
                    turns: _spinCtrl,
                    child: CircularProgressIndicator(
                      value: 0.25, // panjang arc ¼ lingkaran
                      strokeWidth: 5,
                      strokeCap: StrokeCap.round,
                      color: const Color.fromARGB(255, 48, 34, 130),
                    ),
                  ),
                ),
                // ── Icon jam di tengah ──
                const Icon(
                  Icons.hourglass_top_rounded,
                  color: Color.fromARGB(255, 48, 34, 130),
                  size: 26,
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          const Text(
            'Menunggu host memulai permainan...',
            textAlign: TextAlign.center,
            style: TextStyle(color: Colors.black, fontSize: 14),
          ),
        ],
      ),
    );
  }

  Widget _buildLeaveButton() {
    return SizedBox(
      width: double.infinity,
      child: ElevatedButton(
        onPressed: _isLoading ? null : _handleLeaveRoom,
        style: ElevatedButton.styleFrom(
          backgroundColor: const Color(0xFFFF0000),
          disabledBackgroundColor: Colors.grey[400],
          padding: const EdgeInsets.symmetric(vertical: 14),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
          elevation: 3,
          shadowColor: const Color(0xFFFF0000).withOpacity(0.35),
        ),
        child: const Text(
          'Keluar Room',
          style: TextStyle(
            color: Colors.white,
            fontSize: 17,
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
    );
  }

  Widget _buildErrorToast() {
    return Positioned(
      top: MediaQuery.of(context).padding.top + 20,
      right: 20,
      child: SlideTransition(
        position: _toastSlide,
        child: FadeTransition(
          opacity: _toastFade,
          child: Container(
            constraints: const BoxConstraints(maxWidth: 280),
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
            decoration: BoxDecoration(
              color: const Color(0xFFEF4444),
              borderRadius: BorderRadius.circular(10),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withOpacity(0.25),
                  blurRadius: 12,
                  offset: const Offset(0, 4),
                ),
              ],
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Flexible(
                  child: Text(
                    _error ?? '',
                    style: const TextStyle(color: Colors.white, fontSize: 13),
                  ),
                ),
                const SizedBox(width: 8),
                GestureDetector(
                  onTap: () => setState(() => _error = null),
                  child: const Text(
                    '×',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 18,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildSuccessToast() {
    return Positioned(
      top: MediaQuery.of(context).padding.top + 20,
      right: 20,
      child: SlideTransition(
        position: _successToastSlide,
        child: FadeTransition(
          opacity: _successToastFade,
          child: Container(
            constraints: const BoxConstraints(maxWidth: 280),
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
            decoration: BoxDecoration(
              color: const Color(0xFF22C55E),
              borderRadius: BorderRadius.circular(10),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withOpacity(0.25),
                  blurRadius: 12,
                  offset: const Offset(0, 4),
                ),
              ],
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(
                  Icons.check_circle_rounded,
                  color: Colors.white,
                  size: 16,
                ),
                const SizedBox(width: 8),
                Flexible(
                  child: Text(
                    _success ?? '',
                    style: const TextStyle(color: Colors.white, fontSize: 13),
                  ),
                ),
                const SizedBox(width: 8),
                GestureDetector(
                  onTap: () => setState(() => _success = null),
                  child: const Text(
                    '×',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 18,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

// ── Pulse dot ──
class _PulseDot extends StatefulWidget {
  @override
  State<_PulseDot> createState() => _PulseDotState();
}

class _PulseDotState extends State<_PulseDot>
    with SingleTickerProviderStateMixin {
  late AnimationController _ctrl;
  late Animation<double> _anim;
  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1000),
    )..repeat(reverse: true);
    _anim = Tween<double>(
      begin: 0.4,
      end: 1.0,
    ).animate(CurvedAnimation(parent: _ctrl, curve: Curves.easeInOut));
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return FadeTransition(
      opacity: _anim,
      child: Container(
        width: 8,
        height: 8,
        decoration: const BoxDecoration(
          color: Color(0xFF4ADE80),
          shape: BoxShape.circle,
        ),
      ),
    );
  }
}

// ── Pulsing Mic Icon ──
class _PulsingMicIcon extends StatefulWidget {
  const _PulsingMicIcon();

  @override
  State<_PulsingMicIcon> createState() => _PulsingMicIconState();
}

class _PulsingMicIconState extends State<_PulsingMicIcon>
    with SingleTickerProviderStateMixin {
  late AnimationController _ctrl;
  late Animation<double> _scaleAnim;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 600),
    )..repeat(reverse: true);
    _scaleAnim = Tween<double>(
      begin: 1.0,
      end: 1.35,
    ).animate(CurvedAnimation(parent: _ctrl, curve: Curves.easeInOut));
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _scaleAnim,
      builder: (_, child) {
        return Stack(
          alignment: Alignment.center,
          children: [
            // Lingkaran pulsing di belakang icon
            Transform.scale(
              scale: _scaleAnim.value,
              child: Container(
                width: 18,
                height: 18,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: Colors.white.withOpacity(
                    0.25 * (1.35 - _scaleAnim.value) / 0.35,
                  ),
                ),
              ),
            ),
            // Icon mic
            child!,
          ],
        );
      },
      child: const Icon(Icons.mic_rounded, color: Colors.white, size: 14),
    );
  }
}

// ── Loading Overlay ──
class _LoadingOverlay extends StatefulWidget {
  final String? status;
  const _LoadingOverlay({this.status});
  @override
  State<_LoadingOverlay> createState() => _LoadingOverlayState();
}

class _LoadingOverlayState extends State<_LoadingOverlay>
    with SingleTickerProviderStateMixin {
  late AnimationController _ctrl;
  late Animation<double> _scale, _fade;
  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 300),
    )..forward();
    _scale = Tween<double>(
      begin: 0.85,
      end: 1.0,
    ).animate(CurvedAnimation(parent: _ctrl, curve: Curves.easeOut));
    _fade = CurvedAnimation(parent: _ctrl, curve: Curves.easeOut);
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return FadeTransition(
      opacity: _fade,
      child: Container(
        color: Colors.black.withOpacity(0.50),
        child: Center(
          child: ScaleTransition(
            scale: _scale,
            child: Container(
              padding: const EdgeInsets.all(24),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  SizedBox(
                    width: 48,
                    height: 48,
                    child: CircularProgressIndicator(
                      strokeWidth: 3,
                      color: const Color(0xFF3B82F6),
                      backgroundColor: Colors.grey[200],
                    ),
                  ),
                  const SizedBox(height: 12),
                  Text(
                    widget.status ?? 'Loading...',
                    style: const TextStyle(
                      color: Color(0xFF374151),
                      fontSize: 14,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
