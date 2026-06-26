import 'dart:async';
import 'dart:convert';
import 'dart:math';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:web_socket_channel/web_socket_channel.dart';
import '../services/api_service.dart';
import 'quiz_models.dart';
import 'final_score_screen.dart';
import '../widgets/chat_widget.dart';
import '../services/chat_service.dart';
import '../services/audio_service.dart';

Color _hexToColor(String hex) {
  final h = hex.replaceAll('#', '');
  return Color(int.parse('FF$h', radix: 16));
}

class QuizData {
  final String question;
  final List<String> options;
  final int correctAnswer;
  final String region;

  const QuizData({
    required this.question,
    required this.options,
    required this.correctAnswer,
    this.region = '',
  });

  static QuizData empty() =>
      const QuizData(question: '', options: [], correctAnswer: 0);
}

const _kIndigo900 = Color(0xFF1E1B4B);
const _kRed = Color(0xFFEF4444);
const _kGray100 = Color(0xFFF3F4F6);
const _kGreen = Color(0xFF10B981);

class GameScreen extends StatefulWidget {
  const GameScreen({super.key});

  @override
  State<GameScreen> createState() => _GameScreenState();
}

class _GameScreenState extends State<GameScreen> with TickerProviderStateMixin {
  // ── Args dari lobby ──
  String _myUsername = '';
  String _roomCode = '';
  bool _isHost = false;
  bool _argsLoaded = false;

  // ── State ──
  bool _isLoadingQuestion = true;
  bool _showPointsPopup = false;
  bool _showScoreboard = false;
  bool _showAnswerReveal = false;

  int _currentQuestion = 1;
  int _timeLeft = 15;
  int _timePerQuestion = 15;
  int _myScore = 0;
  int _pointsEarned = 0;
  int _correctAnswersCount = 0;
  int _countdownToNext = 5;
  int? _selectedAnswer;
  int _myPlayerId = 0;

  static const int _totalQuestions = 10;

  QuizData _quizData = QuizData.empty();

  // ── Players — diisi dari args lobby ──
  List<PlayerResult> _playerResults = [];
  Map<String, int> _prevRankMap = {}; // username → rank sebelumnya
  Map<String, int> _rankChangeMap = {};
  Map<String, int> _rankBeforeAnswer = {};

  // ── WebSocket ──
  WebSocketChannel? _wsChannel;
  Timer? _pingTimer;
  Timer? _reconnectTimer;
  bool _isConnecting = false;
  DateTime? _questionStartTime;
  Timer? _timerTicker;
  bool _timeUpCalled = false;
  final GlobalKey<ChatWidgetState> _chatKey = GlobalKey();

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_argsLoaded) return;
    _argsLoaded = true;

    final args = ModalRoute.of(context)?.settings.arguments;
    if (args is Map) {
      _myUsername = (args['username'] as String?) ?? '';
      _roomCode = (args['room_code'] as String?) ?? '';
      _isHost = (args['is_host'] as bool?) ?? false;
      _myPlayerId = (args['player_id'] as int?) ?? 0;
      final rawTimeLimit = (args['time_limit'] ?? '2').toString();
      _timePerQuestion = switch (rawTimeLimit) {
        '1' => 5,
        '2' => 15,
        '3' => 30,
        _ => 15,
      };

      // Inisialisasi _playerResults dari daftar player lobby
      final rawPlayers = (args['players'] as List<dynamic>?) ?? [];
      _playerResults = rawPlayers.map((p) {
        final m = p as Map<String, dynamic>;
        return PlayerResult(
          username: (m['username'] as String?) ?? '',
          score: 0,
          lastChange: 0,
          colorAvatar: (m['color_avatar'] as String?) ?? '#FFB4B4', // ← baru
          lobbyPosition: (m['lobby_position'] as int?) ?? 0,
        );
      }).toList();

      final alreadyInList = _playerResults.any(
        (p) =>
            p.username.trim().toLowerCase() == _myUsername.trim().toLowerCase(),
      );
      if (!alreadyInList && _myUsername.isNotEmpty) {
        _playerResults.add(
          PlayerResult(username: _myUsername, score: 0, lastChange: 0),
        );
      }
    }

    _initAnimations();
    _subscribeToRoom();
    Future.delayed(const Duration(seconds: 1), _loadDummyQuestion);
  }

  Future<void> _subscribeToRoom() async {
    if (_isConnecting || _roomCode.isEmpty) return;
    _isConnecting = true;

    try {
      final wsUrl = Uri(
        scheme: 'wss',
        host: 'sadly-unblended-stooge.ngrok-free.dev',
        path: '/app/5u3vaknnu3frlupnrnay',
        queryParameters: {
          'protocol': '7',
          'client': 'flutter',
          'version': '1.0',
          'flash': 'false',
        },
      );

      _wsChannel?.sink.close();
      _wsChannel = WebSocketChannel.connect(wsUrl);

      _wsChannel!.stream.listen(
        (msg) => _handleWsMessage(msg as String),
        onError: (_) => _scheduleReconnect(),
        onDone: () => _scheduleReconnect(),
      );

      await Future.delayed(const Duration(milliseconds: 800));

      _wsChannel!.sink.add(
        jsonEncode({
          'event': 'pusher:subscribe',
          'data': {'channel': 'room.$_roomCode'},
        }),
      );
    } catch (_) {
      _scheduleReconnect();
    } finally {
      _isConnecting = false;
    }
  }

  void _scheduleReconnect() {
    if (!mounted) return;
    _reconnectTimer?.cancel();
    _reconnectTimer = Timer(const Duration(seconds: 3), () {
      if (mounted) _subscribeToRoom();
    });
  }

  // Ganti seluruh method _handleWsMessage dengan ini:
  void _handleWsMessage(String raw) {
    final json = jsonDecode(raw) as Map<String, dynamic>;
    final event = json['event'] as String?;

    if (event == 'pusher:connection_established') {
      _wsChannel?.sink.add(
        jsonEncode({
          'event': 'pusher:subscribe',
          'data': {'channel': 'room.$_roomCode'},
        }),
      );
      _pingTimer?.cancel();
      _pingTimer = Timer.periodic(const Duration(seconds: 25), (_) {
        _wsChannel?.sink.add(jsonEncode({'event': 'pusher:ping', 'data': {}}));
      });
      return;
    }

    if (event == 'pusher:pong') return;

    final rawData = json['data'];
    final data = rawData is String
        ? jsonDecode(rawData) as Map<String, dynamic>
        : rawData as Map<String, dynamic>;

    if (event == 'ScoreUpdated') {
      final rawScores = (data['scores'] as List<dynamic>?) ?? [];
      if (!mounted) return;
      setState(() {
        for (final s in rawScores) {
          final sm = s as Map<String, dynamic>;
          final username = sm['username'] as String;
          final score = (sm['score'] as num).toInt();
          final idx = _playerResults.indexWhere((p) => p.username == username);
          if (idx != -1) {
            final oldScore = _playerResults[idx].score;
            _playerResults[idx].score = score;
            _playerResults[idx].lastChange = score > oldScore
                ? 1
                : score < oldScore
                ? -1
                : 0;
          }
        }
      });
    } else if (event == 'ChatMessageSent') {
      final sender = (data['username'] as String?) ?? '';
      final message = (data['message'] as String?) ?? '';
      if (sender != _myUsername) {
        _chatKey.currentState?.receiveMessage(sender, message);
      }
    }
  }

  // ─────────────────────────────────────────
  // LOAD QUESTION
  // ─────────────────────────────────────────
  void _loadDummyQuestion() {
    if (!mounted) return;
    setState(() {
      _quizData = const QuizData(
        question: 'Apa arti kata "Sregep" dalam Bahasa Jawa?',
        options: ['Malas', 'Rajin', 'Tidur', 'Makan'],
        correctAnswer: 1,
        region: 'Javanese (Jawa)',
      );
      _isLoadingQuestion = false;
      _timeLeft = _timePerQuestion;
    });
    AudioService.instance.resumeGameMusic();
    _startTimer();
  }

  void _startTimer() {
    _timeUpCalled = false;
    _timerTicker?.cancel();

    int displayTime = 15;
    bool _timeSoundPlayed = false;
    final int tickMs = ((_timePerQuestion / 15) * 1000).round();

    setState(() => _timeLeft = displayTime);

    _timerTicker = Timer.periodic(Duration(milliseconds: tickMs), (_) {
      if (!mounted) return;

      displayTime--;
      setState(() => _timeLeft = displayTime);

      if (displayTime <= 5 && displayTime > 0 && !_timeSoundPlayed) {
        _timeSoundPlayed = true;
        AudioService.instance.timeSound();
      }

      if (displayTime <= 0 && !_timeUpCalled) {
        _timeUpCalled = true;
        _timerTicker?.cancel();
        setState(() => _timeLeft = 0);
        _handleTimeUp();
      }
    });
  }

  void _handleTimeUp() {
    AudioService.instance.pauseGameMusic();
    debugPrint(
      '=== _playerResults: ${_playerResults.map((p) => "${p.username}:${p.score}").toList()}',
    );
    debugPrint('=== _myUsername: $_myUsername');
    debugPrint('=== _roomCode: $_roomCode');
    final sortedBefore = List<PlayerResult>.from(_playerResults)
      ..sort((a, b) {
        final scoreCmp = b.score.compareTo(a.score);
        if (scoreCmp != 0) return scoreCmp;
        final prevA = _prevRankMap[a.username] ?? 999;
        final prevB = _prevRankMap[b.username] ?? 999;
        return prevA.compareTo(prevB);
      });
    for (int i = 0; i < sortedBefore.length; i++) {
      _prevRankMap[sortedBefore[i].username] = i;
    }

    if (!mounted) return;
    _selectedAnswer ??= -1;
    final isCorrect = _selectedAnswer == _quizData.correctAnswer;
    if (!isCorrect) _pointsEarned = 0;

    setState(() => _showAnswerReveal = true);
    isCorrect ? HapticFeedback.mediumImpact() : HapticFeedback.heavyImpact();

    if (isCorrect) {
      AudioService.instance.correctSound();
    } else {
      AudioService.instance.wrongSound();
    }

    Future.delayed(const Duration(milliseconds: 1500), () {
      if (!mounted) return;

      setState(() {
        _showAnswerReveal = false;
        _showPointsPopup = true;
        if (isCorrect) {
          _correctAnswersCount++;
          _myScore += _pointsEarned;
          _updateMyScoreLocal(_myScore);
        }
      });

      if (isCorrect) {
        AudioService.instance.pointCorrectSound();
      } else {
        AudioService.instance.pointIncorrectSound();
      }

      // ── Submit skor ke backend → broadcast ScoreUpdated ke semua ──
      if (_roomCode.isNotEmpty && _myUsername.isNotEmpty) {
        final before = List<PlayerResult>.from(_playerResults)
          ..sort((a, b) {
            final scoreCmp = b.score.compareTo(a.score);
            if (scoreCmp != 0) return scoreCmp;
            final prevA = _prevRankMap[a.username] ?? 999;
            final prevB = _prevRankMap[b.username] ?? 999;
            return prevA.compareTo(prevB);
          });

        _rankBeforeAnswer.clear();

        for (int i = 0; i < before.length; i++) {
          _rankBeforeAnswer[before[i].username] = i;
        }

        ApiService.submitScore(
          roomCode: _roomCode,
          username: _myUsername,
          score: _myScore,
          questionNumber: _currentQuestion,
        );
      }

      if (isCorrect) {
        _bounceCtrl.forward(from: 0);
        _generateConfetti();
      } else {
        _shakeCtrl.forward(from: 0);
        _generateRain();
      }
      _scorePopCtrl.forward(from: 0);

      Future.delayed(const Duration(milliseconds: 2500), () async {
        if (!mounted) return;
        setState(() => _showPointsPopup = false);
        _confettiParticles.clear();
        _rainParticles.clear();

        if (_currentQuestion >= _totalQuestions) {
          await Future.delayed(const Duration(milliseconds: 500));
          if (!mounted) return;
          _navigateToFinalScore();
        } else {
          setState(() => _showScoreboard = true);
          _scoreBoardCtrl.forward(from: 0);
          _startCountdown();
        }
      });
    });
  }

  void _updateMyScoreLocal(int newScore) {
    final idx = _playerResults.indexWhere((p) => p.username == _myUsername);
    if (idx != -1) _playerResults[idx].score = newScore;
  }

  void _computeRankChanges() {
    final sorted = List<PlayerResult>.from(_playerResults)
      ..sort((a, b) {
        final scoreCmp = b.score.compareTo(a.score);
        if (scoreCmp != 0) return scoreCmp;

        final prevA = _prevRankMap[a.username] ?? 999;
        final prevB = _prevRankMap[b.username] ?? 999;

        return prevA.compareTo(prevB);
      });

    for (int i = 0; i < sorted.length; i++) {
      final origIdx = _playerResults.indexWhere(
        (p) => p.username == sorted[i].username,
      );

      if (origIdx != -1) {
        _playerResults[origIdx].finalRank = i;
      }
    }
  }

  // SESUDAH
  void _navigateToFinalScore() {
    if (!mounted) return;

    ApiService.setPlayerOffline(
      roomCode: _roomCode,
      playerId: _myPlayerId,
    ).catchError((e) {
      debugPrint("setPlayerOffline error: $e");
    });

    if (_isHost) {
      ApiService.finishGame(roomCode: _roomCode).catchError((e) {
        debugPrint("finishGame error: $e");
      });
    }

    _updateMyScoreLocal(_myScore);
    _computeRankChanges();

    final resultData = GameResultData(
      players: _playerResults,
      isHost: _isHost,
      myCorrectAnswers: _correctAnswersCount,
      totalQuestions: _totalQuestions,
      myUsername: _myUsername,
      roomCode: _roomCode,
      myPlayerId: _myPlayerId,
    );

    Navigator.of(context).pushReplacement(
      PageRouteBuilder(
        pageBuilder: (_, anim, __) => FinalScoreScreen(resultData: resultData),
        transitionsBuilder: (_, anim, __, child) => FadeTransition(
          opacity: CurvedAnimation(parent: anim, curve: Curves.easeOut),
          child: child,
        ),
        transitionDuration: const Duration(milliseconds: 400),
      ),
    );
  }

  void _startCountdown() {
    final sortedAfter = List<PlayerResult>.from(_playerResults)
      ..sort((a, b) {
        final scoreCmp = b.score.compareTo(a.score);
        if (scoreCmp != 0) return scoreCmp;
        final prevA = _prevRankMap[a.username] ?? 999;
        final prevB = _prevRankMap[b.username] ?? 999;
        return prevA.compareTo(prevB);
      });
    _rankChangeMap = {};
    for (int i = 0; i < sortedAfter.length; i++) {
      final username = sortedAfter[i].username;
      final prevRank = _prevRankMap[username] ?? i;
      if (i < prevRank) {
        _rankChangeMap[username] = 1; // naik
      } else if (i > prevRank) {
        _rankChangeMap[username] = -1; // turun
      } else {
        _rankChangeMap[username] = 0;
      }
    }

    final myRankChange = _rankChangeMap[_myUsername] ?? 0;
    if (myRankChange > 0) {
      AudioService.instance.rankingUp();
    } else if (myRankChange < 0) {
      AudioService.instance.rankingDown();
    }
    setState(() => _countdownToNext = 5);
    Future.doWhile(() async {
      await Future.delayed(const Duration(seconds: 1));
      if (!mounted) return false;
      setState(() => _countdownToNext--);
      if (_countdownToNext <= 0) {
        setState(() => _showScoreboard = false);
        _scoreBoardCtrl.reverse();
        _nextQuestion();
        return false;
      }
      return true;
    });
  }

  void _nextQuestion() {
    if (!mounted) return;
    _timerTicker?.cancel();
    _rankChangeMap = {};
    setState(() {
      _currentQuestion++;
      _selectedAnswer = null;
      _timeLeft = _timePerQuestion;
      _isLoadingQuestion = true;
      _showAnswerReveal = false;
    });
    Future.delayed(const Duration(milliseconds: 800), _loadDummyQuestion);
  }

  void _selectAnswer(int index) {
    if (_timeLeft == 0 || _showAnswerReveal)
      return; // ← hapus cek _selectedAnswer != null
    HapticFeedback.selectionClick();
    setState(() => _selectedAnswer = index);

    final isCorrect = index == _quizData.correctAnswer;
    _pointsEarned = isCorrect ? (_timeLeft + 1).clamp(1, 16) : 0;
  }

  // ── Animation controllers ──
  late AnimationController _fadeInCtrl;
  late AnimationController _timerPulseCtrl;
  late AnimationController _scoreBoardCtrl;
  late AnimationController _popupCtrl;
  late AnimationController _shakeCtrl;
  late AnimationController _bounceCtrl;
  late AnimationController _scorePopCtrl;

  late Animation<double> _fadeIn;
  late Animation<double> _timerPulse;
  late Animation<double> _scoreBoardSlide;
  late Animation<double> _popupScale;
  late Animation<double> _shakeAnim;
  late Animation<double> _bounceAnim;
  late Animation<double> _scorePop;

  List<_Particle> _confettiParticles = [];
  List<_Particle> _rainParticles = [];

  void _initAnimations() {
    _fadeInCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 600),
    );
    _fadeIn = CurvedAnimation(parent: _fadeInCtrl, curve: Curves.easeOut);
    _fadeInCtrl.forward();

    _timerPulseCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 600),
    )..repeat(reverse: true);
    _timerPulse = Tween<double>(begin: 1.0, end: 1.15).animate(
      CurvedAnimation(parent: _timerPulseCtrl, curve: Curves.easeInOut),
    );

    _scoreBoardCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 500),
    );
    _scoreBoardSlide = CurvedAnimation(
      parent: _scoreBoardCtrl,
      curve: Curves.easeOutCubic,
    );

    _popupCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 400),
    );
    _popupScale = CurvedAnimation(parent: _popupCtrl, curve: Curves.elasticOut);

    _shakeCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 500),
    );
    _shakeAnim = Tween<double>(begin: 0, end: 1).animate(_shakeCtrl);

    _bounceCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 800),
    );
    _bounceAnim = Tween<double>(
      begin: 0,
      end: 1,
    ).animate(CurvedAnimation(parent: _bounceCtrl, curve: Curves.elasticOut));

    _scorePopCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 500),
    );
    _scorePop = Tween<double>(
      begin: 0.5,
      end: 1.0,
    ).animate(CurvedAnimation(parent: _scorePopCtrl, curve: Curves.elasticOut));
    _scorePopCtrl.forward();
  }

  void _generateConfetti() {
    final rand = Random();
    _confettiParticles = List.generate(
      50,
      (_) => _Particle(
        x: rand.nextDouble(),
        delay: rand.nextDouble() * 0.5,
        color: [
          const Color(0xFFFFD700),
          _kRed,
          const Color(0xFF4ECDC4),
          const Color(0xFF45B7D1),
          const Color(0xFFFFA07A),
        ][rand.nextInt(5)],
        size: 6 + rand.nextDouble() * 6,
        speed: 0.3 + rand.nextDouble() * 0.7,
      ),
    );
    setState(() {});
  }

  void _generateRain() {
    final rand = Random();
    _rainParticles = List.generate(
      30,
      (_) => _Particle(
        x: rand.nextDouble(),
        delay: rand.nextDouble() * 0.3,
        color: const Color(0xFF3B82F6),
        size: 2,
        speed: 0.5 + rand.nextDouble() * 0.5,
      ),
    );
    setState(() {});
  }

  Color _buttonBg(int index) {
    if (_timeLeft == 0 || _showAnswerReveal) {
      if (index == _quizData.correctAnswer) return _kGreen;
      if (_selectedAnswer == index) return _kRed.withOpacity(0.85);
      return Colors.white;
    }
    if (_selectedAnswer == index) return _kIndigo900;
    return Colors.white;
  }

  // ── Ganti _buttonText ──
  Color _buttonText(int index) {
    if (_timeLeft == 0 || _showAnswerReveal) {
      if (index == _quizData.correctAnswer) return Colors.white;
      if (_selectedAnswer == index) return Colors.white;
      return Colors.grey.shade300;
    }
    if (_selectedAnswer == index) return Colors.white;
    return Colors.grey.shade800;
  }

  @override
  void dispose() {
    _timerTicker?.cancel();
    _pingTimer?.cancel();
    _reconnectTimer?.cancel();
    _wsChannel?.sink.close();
    _fadeInCtrl.dispose();
    _timerPulseCtrl.dispose();
    _scoreBoardCtrl.dispose();
    _popupCtrl.dispose();
    _shakeCtrl.dispose();
    _bounceCtrl.dispose();
    _scorePopCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: Scaffold(
        backgroundColor: _kGray100,
        body: Stack(
          children: [
            _buildBackground(),
            FadeTransition(opacity: _fadeIn, child: _buildMainGame(context)),
            ChatWidget(
              key: _chatKey,
              username: _myUsername,
              playerNames: _playerResults.map((p) => p.username).toList(),
              roomCode: _roomCode,
              currentUsername: _myUsername,
              fabBottomOffset: 30,
            ),
            if (_isLoadingQuestion) _buildLoadingOverlay(),
            if (_showPointsPopup) _buildPointsPopup(),
            if (_confettiParticles.isNotEmpty) _buildConfetti(),
            if (_rainParticles.isNotEmpty) _buildRain(),
            if (_showScoreboard) _buildScoreboard(),
          ],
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
          colors: [_kRed, _kRed, _kGray100, _kGray100],
          stops: [0.0, 0.10, 0.40, 1.0],
        ),
      ),
    );
  }

  Widget _buildMainGame(BuildContext context) {
    if (_showScoreboard) return const SizedBox.shrink();
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(16, 24, 16, 32),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 448),
            child: Column(
              children: [
                _buildQuestionCard(),
                const SizedBox(height: 140),
                _buildAnswerButtons(),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildQuestionCard() {
    return Stack(
      clipBehavior: Clip.none,
      children: [
        Container(
          width: double.infinity,
          constraints: const BoxConstraints(minHeight: 200),
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(
            color: _kIndigo900,
            borderRadius: BorderRadius.circular(24),
            border: Border.all(color: Colors.white, width: 4),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withOpacity(0.25),
                blurRadius: 20,
                offset: const Offset(0, 8),
              ),
            ],
          ),
          child: Column(
            children: [
              const Text(
                'Skor Kamu',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 20,
                  fontWeight: FontWeight.w500,
                ),
              ),
              AnimatedSwitcher(
                duration: const Duration(milliseconds: 300),
                transitionBuilder: (child, anim) =>
                    ScaleTransition(scale: anim, child: child),
                child: Text(
                  '$_myScore',
                  key: ValueKey(
                    _myScore,
                  ), // ← key wajib ada supaya AnimatedSwitcher tahu nilai berubah
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 25,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              const SizedBox(height: 4),
            ],
          ),
        ),
        Positioned(
          left: 12,
          right: 12,
          bottom: -100,
          child: _buildWhiteQuestionBox(),
        ),
      ],
    );
  }

  Widget _buildWhiteQuestionBox() {
    final isUrgent = _timeLeft <= 5 && _timeLeft > 0;
    return Stack(
      clipBehavior: Clip.none,
      alignment: Alignment.topCenter,
      children: [
        Container(
          width: double.infinity,
          padding: const EdgeInsets.fromLTRB(20, 40, 20, 20),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(24),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withOpacity(0.12),
                blurRadius: 16,
                offset: const Offset(0, 4),
              ),
            ],
          ),
          child: Column(
            children: [
              Text(
                'Soal ke $_currentQuestion dari $_totalQuestions',
                style: const TextStyle(
                  color: _kRed,
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                'Soal dalam bahasa ${_quizData.region}',
                style: TextStyle(color: Colors.grey[400], fontSize: 12),
              ),
              const SizedBox(height: 12),
              Text(
                _quizData.question.isEmpty
                    ? 'Loading Soal...'
                    : _quizData.question,
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: Colors.grey[900],
                  fontSize: 20,
                  fontWeight: FontWeight.w700,
                  height: 1.4,
                ),
              ),
            ],
          ),
        ),
        Positioned(
          top: -28,
          child: AnimatedBuilder(
            animation: _timerPulseCtrl,
            builder: (_, child) => Transform.scale(
              scale: isUrgent ? _timerPulse.value : 1.0,
              child: child,
            ),
            child: Container(
              width: 56,
              height: 56,
              decoration: BoxDecoration(
                color: Colors.white,
                shape: BoxShape.circle,
                border: Border.all(
                  color: isUrgent ? Colors.red.shade700 : _kRed,
                  width: 6,
                ),
                boxShadow: [
                  if (isUrgent)
                    BoxShadow(
                      color: _kRed.withOpacity(0.5),
                      blurRadius: 12,
                      spreadRadius: 2,
                    ),
                ],
              ),
              child: Center(
                child: Text(
                  '$_timeLeft',
                  style: TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.w700,
                    color: isUrgent ? Colors.red.shade700 : Colors.black,
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildAnswerButtons() {
    if (_quizData.options.isEmpty) return const SizedBox.shrink();
    return Column(
      children: List.generate(_quizData.options.length, (i) {
        return Padding(
          padding: const EdgeInsets.only(bottom: 20),
          child: _buildAnswerButton(i),
        );
      }),
    );
  }

  Widget _buildAnswerButton(int index) {
    final timeUp = _timeLeft == 0;
    final isReveal = _showAnswerReveal;
    final isCorrect = index == _quizData.correctAnswer;
    final isSelected = _selectedAnswer == index;
    final isWrong = isSelected && !isCorrect && (timeUp || isReveal);
    final isRevealing = timeUp || isReveal;

    final shadowColor = isRevealing && isCorrect
        ? _kGreen
        : isRevealing && isSelected && !isCorrect
        ? _kRed
        : isSelected
        ? _kIndigo900
        : Colors.transparent;

    return AnimatedContainer(
      duration: const Duration(milliseconds: 300),
      curve: Curves.easeInOut,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(color: shadowColor, blurRadius: 10, spreadRadius: 1),
          BoxShadow(
            color: Colors.black.withOpacity(0.06),
            blurRadius: 4,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Material(
        color: _buttonBg(index),
        borderRadius: BorderRadius.circular(16),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: isRevealing ? null : () => _selectAnswer(index),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 300),
            curve: Curves.easeInOut,
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 18),
            decoration: BoxDecoration(borderRadius: BorderRadius.circular(16)),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Expanded(
                  child: Text(
                    _quizData.options[index],
                    style: TextStyle(
                      color: _buttonText(index),
                      fontSize: 15,
                      fontWeight: isSelected
                          ? FontWeight.w600
                          : FontWeight.w500,
                    ),
                  ),
                ),
                if (isRevealing && isCorrect)
                  const Padding(
                    padding: EdgeInsets.only(left: 8),
                    child: Icon(
                      Icons.check_rounded,
                      color: Colors.white,
                      size: 20,
                    ),
                  ),
                if (isWrong)
                  const Padding(
                    padding: EdgeInsets.only(left: 8),
                    child: Icon(
                      Icons.close_rounded,
                      color: Colors.white,
                      size: 20,
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildLoadingOverlay() {
    return Container(
      color: Colors.black.withOpacity(0.50),
      child: Center(
        child: Container(
          padding: const EdgeInsets.all(32),
          decoration: BoxDecoration(
            color: Colors.white.withOpacity(0.10),
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: Colors.white.withOpacity(0.20)),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              SizedBox(
                width: 56,
                height: 56,
                child: CircularProgressIndicator(
                  strokeWidth: 4,
                  color: Colors.white,
                  backgroundColor: Colors.white.withOpacity(0.20),
                ),
              ),
              const SizedBox(height: 16),
              Text(
                _isHost ? 'Memuat Soal...' : 'Menunggu host...',
                style: const TextStyle(color: Colors.white, fontSize: 16),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildPointsPopup() {
    final isCorrect = _pointsEarned > 0;
    return AnimatedBuilder(
      animation: isCorrect ? _bounceAnim : _shakeAnim,
      builder: (_, child) {
        double dx = 0;
        if (!isCorrect) dx = sin(_shakeAnim.value * pi * 6) * 10;
        double scale = 1.0;
        if (isCorrect) scale = 0.8 + _bounceAnim.value * 0.2;
        return Transform.translate(
          offset: Offset(dx, 0),
          child: Transform.scale(scale: scale, child: child),
        );
      },
      child: Container(
        color: Colors.black.withOpacity(0.30),
        child: Center(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Container(
              width: double.infinity,
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                color: _kRed,
                borderRadius: BorderRadius.circular(24),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withOpacity(0.3),
                    blurRadius: 24,
                    offset: const Offset(0, 8),
                  ),
                ],
              ),
              child: Container(
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: _kRed, width: 1),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withOpacity(0.15),
                      blurRadius: 16,
                    ),
                  ],
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(20),
                      decoration: const BoxDecoration(
                        color: Color(0xFFF9FAFB),
                        borderRadius: BorderRadius.vertical(
                          top: Radius.circular(20),
                        ),
                      ),
                      child: Column(
                        children: [
                          const Text(
                            'Skor yang didapat',
                            style: TextStyle(
                              color: Colors.black,
                              fontSize: 18,
                              fontWeight: FontWeight.w400,
                            ),
                          ),
                          const SizedBox(height: 8),
                          ScaleTransition(
                            scale: _scorePop,
                            child: Text(
                              '${isCorrect ? "+" : ""}$_pointsEarned Poin',
                              style: TextStyle(
                                fontSize: 48,
                                fontWeight: FontWeight.w700,
                                color: isCorrect
                                    ? Colors.green.shade500
                                    : _kRed,
                              ),
                            ),
                          ),
                          const SizedBox(height: 8),
                          Text(
                            'Jawaban Benar: $_correctAnswersCount / $_currentQuestion',
                            style: TextStyle(
                              color: Colors.grey[500],
                              fontSize: 13,
                            ),
                          ),
                        ],
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.all(20),
                      child: isCorrect
                          ? Column(
                              children: [
                                const Text(
                                  '✓ Jawaban Benar!',
                                  style: TextStyle(
                                    color: Color(0xFF16A34A),
                                    fontSize: 24,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  'Kerja bagus! Teruskan!',
                                  style: TextStyle(
                                    color: Colors.grey[600],
                                    fontSize: 13,
                                  ),
                                ),
                              ],
                            )
                          : Column(
                              children: [
                                const Text(
                                  '✗ Jawaban Salah',
                                  style: TextStyle(
                                    color: Color(0xFFDC2626),
                                    fontSize: 24,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  'Coba lagi lain kali!',
                                  style: TextStyle(
                                    color: Colors.grey[600],
                                    fontSize: 13,
                                  ),
                                ),
                              ],
                            ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildConfetti() {
    return IgnorePointer(
      child: _ParticleField(particles: _confettiParticles, isConfetti: true),
    );
  }

  Widget _buildRain() {
    return IgnorePointer(
      child: _ParticleField(particles: _rainParticles, isConfetti: false),
    );
  }

  Widget _buildScoreboard() {
    final sorted = List<PlayerResult>.from(_playerResults)
      ..sort((a, b) {
        final scoreCmp = b.score.compareTo(a.score);
        if (scoreCmp != 0) return scoreCmp;
        final prevA = _prevRankMap[a.username] ?? 999;
        final prevB = _prevRankMap[b.username] ?? 999;
        return prevA.compareTo(prevB);
      });

    return SlideTransition(
      position: Tween<Offset>(
        begin: const Offset(0, 1),
        end: Offset.zero,
      ).animate(_scoreBoardSlide),
      child: Container(
        color: Colors.black.withOpacity(0.80),
        child: SafeArea(
          child: Container(
            width: double.infinity,
            height: double.infinity,
            padding: const EdgeInsets.all(24),
            decoration: BoxDecoration(
              color: _kRed,
              borderRadius: BorderRadius.circular(24),
              border: Border.all(color: Colors.white.withOpacity(0.20)),
            ),
            child: Stack(
              children: [
                Positioned(
                  left: 0,
                  right: 0,
                  top: 60,
                  bottom: 50,
                  child: Image.asset(
                    'assets/image/Frame.png',
                    fit: BoxFit.contain,
                    opacity: const AlwaysStoppedAnimation(0.40),
                  ),
                ),
                Column(
                  children: [
                    const Text(
                      'Papan Skor',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 28,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 20),
                    Expanded(
                      child: ListView.builder(
                        itemCount: sorted.length,
                        itemBuilder: (_, i) => _ScoreboardTile(
                          key: ValueKey(sorted[i].username),
                          rank: i + 1,
                          player: sorted[i],
                          animationDelay: i * 80,
                          rankChange: _rankChangeMap[sorted[i].username] ?? 0,
                          isMe: sorted[i].username == _myUsername,
                        ),
                      ),
                    ),
                    const SizedBox(height: 16),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        const Text(
                          'Soal berikutnya dalam ',
                          style: TextStyle(color: Colors.white, fontSize: 16),
                        ),
                        Text(
                          '$_countdownToNext',
                          style: const TextStyle(
                            color: Color(0xFFFBBF24),
                            fontSize: 20,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const Text(
                          ' detik...',
                          style: TextStyle(color: Colors.white, fontSize: 16),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

// ──────────────────────────────────────────────────────────────
// SCOREBOARD TILE — dengan animasi naik/turun rank
// ──────────────────────────────────────────────────────────────
class _ScoreboardTile extends StatefulWidget {
  final int rank;
  final PlayerResult player;
  final int animationDelay;
  final bool isMe;
  final int rankChange;

  const _ScoreboardTile({
    super.key,
    required this.rank,
    required this.player,
    required this.animationDelay,
    required this.rankChange,
    this.isMe = false,
  });

  @override
  State<_ScoreboardTile> createState() => _ScoreboardTileState();
}

class _ScoreboardTileState extends State<_ScoreboardTile>
    with SingleTickerProviderStateMixin {
  late AnimationController _ctrl;
  late Animation<Offset> _slide;
  late Animation<double> _fade;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 600),
    );

    // Tile naik dari bawah kalau ranknya naik, dari atas kalau turun
    final beginOffset = widget.rankChange > 0
        ? const Offset(0, 0.8)
        : widget.rankChange < 0
        ? const Offset(0, -0.8)
        : const Offset(0.4, 0);

    _slide = Tween<Offset>(
      begin: beginOffset,
      end: Offset.zero,
    ).animate(CurvedAnimation(parent: _ctrl, curve: Curves.easeOutCubic));
    _fade = CurvedAnimation(parent: _ctrl, curve: Curves.easeOut);

    Future.delayed(Duration(milliseconds: widget.animationDelay), () {
      if (mounted) _ctrl.forward();
    });
  }

  @override
  void didUpdateWidget(_ScoreboardTile oldWidget) {
    super.didUpdateWidget(oldWidget);

    if (oldWidget.rankChange != widget.rankChange ||
        oldWidget.rank != widget.rank) {
      final beginOffset = widget.rankChange > 0
          ? const Offset(0, 0.8)
          : widget.rankChange < 0
          ? const Offset(0, -0.8)
          : const Offset(0.4, 0);

      setState(() {
        _slide = Tween<Offset>(
          begin: beginOffset,
          end: Offset.zero,
        ).animate(CurvedAnimation(parent: _ctrl, curve: Curves.easeOutCubic));
      });

      _ctrl.forward(from: 0);
    }
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return SlideTransition(
      position: _slide,
      child: FadeTransition(
        opacity: _fade,
        child: Container(
          margin: const EdgeInsets.only(bottom: 10),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
          decoration: BoxDecoration(
            color: widget.isMe
                ? const Color(0xFFFFF7ED) // highlight diri sendiri
                : Colors.white,
            borderRadius: BorderRadius.circular(12),
            border: widget.isMe
                ? Border.all(color: const Color(0xFFFBBF24), width: 1.5)
                : null,
          ),
          child: Row(
            children: [
              // Rank circle
              Container(
                width: 32,
                height: 32,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(color: Colors.grey.shade400),
                  color: Colors.white,
                ),
                child: Center(
                  child: Text(
                    '${widget.rank}',
                    style: const TextStyle(
                      color: Colors.black,
                      fontWeight: FontWeight.w700,
                      fontSize: 14,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 4),
              // Avatar
              Container(
                width: 44,
                height: 44,
                margin: const EdgeInsets.symmetric(horizontal: 8),
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: _hexToColor(widget.player.colorAvatar),
                ),
                child: Center(
                  child: Text(
                    widget.player.username.substring(0, 1).toUpperCase(),
                    style: const TextStyle(
                      color: Colors.black,
                      fontWeight: FontWeight.w700,
                      fontSize: 18,
                    ),
                  ),
                ),
              ),
              // Nama & skor
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      widget.player.username,
                      style: const TextStyle(
                        color: Colors.black,
                        fontWeight: FontWeight.w500,
                        fontSize: 16,
                      ),
                    ),
                    Text(
                      '${widget.player.score} Poin',
                      style: TextStyle(color: Colors.grey[500], fontSize: 14),
                    ),
                  ],
                ),
              ),
              // Arrow — hanya muncul kalau ada perubahan rank
              if (widget.rankChange != 0)
                _RankChangeArrow(
                  key: ValueKey(
                    "${widget.player.username}_${widget.rankChange}",
                  ),
                  isUp: widget.rankChange > 0,
                  delay: widget.animationDelay + 200,
                ),
            ],
          ),
        ),
      ),
    );
  }
}

// ──────────────────────────────────────────────────────────────
// RANK CHANGE ARROW — segitiga clean naik/turun
// ──────────────────────────────────────────────────────────────
class _RankChangeArrow extends StatefulWidget {
  final bool isUp;
  final int delay;

  const _RankChangeArrow({
    required this.isUp,
    required this.delay,
    required ValueKey<String> key,
  });

  @override
  State<_RankChangeArrow> createState() => _RankChangeArrowState();
}

class _RankChangeArrowState extends State<_RankChangeArrow>
    with SingleTickerProviderStateMixin {
  late AnimationController _ctrl;
  late Animation<double> _scale;
  late Animation<double> _opacity;
  late Animation<double> _translateY;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 600),
    );

    // Scale: muncul kecil → overshoot → settle
    _scale = TweenSequence([
      TweenSequenceItem(tween: Tween(begin: 0.3, end: 1.3), weight: 50),
      TweenSequenceItem(tween: Tween(begin: 1.3, end: 0.9), weight: 25),
      TweenSequenceItem(tween: Tween(begin: 0.9, end: 1.0), weight: 25),
    ]).animate(CurvedAnimation(parent: _ctrl, curve: Curves.easeOut));

    // Translate: sedikit melayang ke arah naik/turun
    _translateY = TweenSequence([
      TweenSequenceItem(
        tween: Tween(
          begin: widget.isUp ? 8.0 : -8.0,
          end: widget.isUp ? -5.0 : 5.0,
        ),
        weight: 50,
      ),
      TweenSequenceItem(
        tween: Tween(begin: widget.isUp ? -5.0 : 5.0, end: 0.0),
        weight: 50,
      ),
    ]).animate(CurvedAnimation(parent: _ctrl, curve: Curves.easeOut));

    _opacity = Tween(begin: 0.0, end: 1.0).animate(
      CurvedAnimation(
        parent: _ctrl,
        curve: const Interval(0.0, 0.3, curve: Curves.easeOut),
      ),
    );

    Future.delayed(Duration(milliseconds: widget.delay), () {
      if (mounted) _ctrl.forward();
    });
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final color = widget.isUp
        ? const Color(0xFF22C55E) // hijau
        : const Color(0xFFEF4444); // merah

    return AnimatedBuilder(
      animation: _ctrl,
      builder: (_, __) => Opacity(
        opacity: _opacity.value,
        child: Transform.translate(
          offset: Offset(0, _translateY.value),
          child: Transform.scale(
            scale: _scale.value,
            child: CustomPaint(
              size: const Size(18, 14),
              painter: _ArrowPainter(isUp: widget.isUp, color: color),
            ),
          ),
        ),
      ),
    );
  }
}

class _ArrowPainter extends CustomPainter {
  final bool isUp;
  final Color color;

  const _ArrowPainter({required this.isUp, required this.color});

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.fill;

    final path = Path();
    if (isUp) {
      path.moveTo(size.width / 2, 0);
      path.lineTo(size.width, size.height);
      path.lineTo(0, size.height);
    } else {
      path.moveTo(0, 0);
      path.lineTo(size.width, 0);
      path.lineTo(size.width / 2, size.height);
    }
    path.close();
    canvas.drawPath(path, paint);
  }

  @override
  bool shouldRepaint(_ArrowPainter old) =>
      old.isUp != isUp || old.color != color;
}

class _BounceArrow extends StatefulWidget {
  final bool isUp;
  const _BounceArrow({required this.isUp});

  @override
  State<_BounceArrow> createState() => _BounceArrowState();
}

class _BounceArrowState extends State<_BounceArrow>
    with SingleTickerProviderStateMixin {
  late AnimationController _ctrl;
  late Animation<double> _anim;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 600),
    )..repeat(reverse: true);
    _anim = Tween<double>(
      begin: 0,
      end: widget.isUp ? -6 : 6,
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
      animation: _anim,
      builder: (_, __) => Transform.translate(
        offset: Offset(0, _anim.value),
        child: Text(
          widget.isUp ? '↑' : '↓',
          style: TextStyle(
            color: widget.isUp ? Colors.green.shade500 : Colors.red.shade500,
            fontSize: 28,
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
    );
  }
}

// ──────────────────────────────────────────────────────────────
// PARTICLE FIELD
// ──────────────────────────────────────────────────────────────
class _Particle {
  final double x, delay, size, speed;
  final Color color;
  const _Particle({
    required this.x,
    required this.delay,
    required this.color,
    required this.size,
    required this.speed,
  });
}

class _ParticleField extends StatefulWidget {
  final List<_Particle> particles;
  final bool isConfetti;
  const _ParticleField({required this.particles, required this.isConfetti});

  @override
  State<_ParticleField> createState() => _ParticleFieldState();
}

class _ParticleFieldState extends State<_ParticleField>
    with SingleTickerProviderStateMixin {
  late AnimationController _ctrl;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2000),
    )..forward();
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _ctrl,
      builder: (_, __) => CustomPaint(
        painter: _ParticlePainter(
          particles: widget.particles,
          progress: _ctrl.value,
          isConfetti: widget.isConfetti,
        ),
        size: Size.infinite,
      ),
    );
  }
}

class _ParticlePainter extends CustomPainter {
  final List<_Particle> particles;
  final double progress;
  final bool isConfetti;

  const _ParticlePainter({
    required this.particles,
    required this.progress,
    required this.isConfetti,
  });

  @override
  void paint(Canvas canvas, Size size) {
    for (final p in particles) {
      final t = ((progress - p.delay) / p.speed).clamp(0.0, 1.0);
      if (t <= 0) continue;
      final x = p.x * size.width;
      final y = t * size.height;
      final opacity = (1 - t).clamp(0.0, 1.0);
      final paint = Paint()
        ..color = p.color.withOpacity(opacity)
        ..style = PaintingStyle.fill;

      if (isConfetti) {
        canvas.save();
        canvas.translate(x, y);
        canvas.rotate(t * pi * 4);
        canvas.drawRect(
          Rect.fromCenter(center: Offset.zero, width: p.size, height: p.size),
          paint,
        );
        canvas.restore();
      } else {
        final rainPaint = Paint()
          ..color = p.color.withOpacity(opacity * 0.8)
          ..strokeWidth = p.size
          ..strokeCap = StrokeCap.round;
        canvas.drawLine(Offset(x, y - 20), Offset(x, y), rainPaint);
      }
    }
  }

  @override
  bool shouldRepaint(_ParticlePainter old) => old.progress != progress;
}
