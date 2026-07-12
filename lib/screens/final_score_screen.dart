import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'dart:math';
import 'quiz_models.dart';
import '../services/api_service.dart';
import '../widgets/chat_widget.dart';
import '../services/chat_service.dart';
import '../services/audio_service.dart';
import '../widgets/interstitial_ad_widget.dart';
import '../services/websocket_service.dart';

Color _hexToColor(String hex) {
  final h = hex.replaceAll('#', '');
  return Color(int.parse('FF$h', radix: 16));
}

const _kRed = Color(0xFFFF0000);
const _kNavy = Color(0xFF1E1B4B);
const _kBlue201 = Color(0xFF201658);
const _kGray = Color(0xFFF3F4F6);

class FinalScoreScreen extends StatefulWidget {
  final GameResultData resultData;

  const FinalScoreScreen({super.key, required this.resultData});

  @override
  State<FinalScoreScreen> createState() => _FinalScoreScreenState();
}

class _FinalScoreScreenState extends State<FinalScoreScreen>
    with TickerProviderStateMixin {
  late bool _isHost;

  late List<PlayerFinalScore> _sorted;

  bool _showCelebration = true;
  bool _showMain = false;
  bool _isLeaving = false;
  bool _isShowingLeaveDialog = false;
  String? _leaveError;
  int _adCountdown = 0;
  bool _showCountdown = false;
  String? _successMessage;
  StreamSubscription<WsEvent>? _wsSub;

  late List<_ConfettiParticle> _particles;
  late List<_SparkleParticle> _sparkles;

  late AnimationController _celebFadeCtrl;
  late AnimationController _emojiSpinCtrl;
  late AnimationController _celebTextCtrl;
  late AnimationController _confettiCtrl;
  late AnimationController _mainFadeCtrl;
  late AnimationController _podiumRiseCtrl;
  late AnimationController _avatarPopCtrl;
  late AnimationController _rankListCtrl;
  late AnimationController _btnCtrl;
  late AnimationController _crownBounceCtrl;
  late AnimationController _pulseRingCtrl;
  late AnimationController _glowCtrl;
  late AnimationController _scoreCtrl;
  late AnimationController _successToastCtrl;

  late Animation<Offset> _successToastSlide;
  late Animation<double> _successToastFade;
  late Animation<double> _celebFade;
  late Animation<double> _emojiSpin;
  late Animation<double> _mainFade;
  late Animation<double> _podium1Rise;
  late Animation<double> _podium2Rise;
  late Animation<double> _podium3Rise;
  late Animation<double> _avatar1Pop;
  late Animation<double> _avatar2Pop;
  late Animation<double> _avatar3Pop;
  late Animation<double> _crownBounce;
  late Animation<double> _pulseRing;
  late Animation<double> _glow;
  late Animation<int> _score1Anim;
  late Animation<int> _score2Anim;
  late Animation<int> _score3Anim;

  final Random _rand = Random();
  final GlobalKey<ChatWidgetState> _chatKey = GlobalKey();

  @override
  void initState() {
    super.initState();

    _isHost = widget.resultData.isHost;

    // ✅ Data nyata dari GameScreen
    _sorted = widget.resultData.sorted.map((p) => p.toFinalScore()).toList();

    _generateParticles();
    _initAnimations();
    _startSequence();
    _subscribeToChat();
    InterstitialAdWidget.instance.init();
  }

  Future<void> _playAgain() async {
    InterstitialAdWidget.instance.showAd(
      onAfterAd: () async {
        AudioService.instance.playLobbyMusic();
        try {
          await ApiService.resetRoom(roomCode: widget.resultData.roomCode);
        } catch (e) {
          debugPrint('resetRoom error: $e');
        }
        if (!mounted) return;
        Navigator.pushReplacementNamed(
          context,
          '/lobby',
          arguments: {
            'room_code': widget.resultData.roomCode,
            'username': widget.resultData.myUsername,
            'is_host': _isHost, // ← ganti dari widget.resultData.isHost
            'player_id': widget.resultData.myPlayerId,
          },
        );
      },
      onCountdownTick: (seconds) {
        if (mounted)
          setState(() {
            _adCountdown = seconds;
            _showCountdown = seconds > 0;
          });
      },
    );
  }

  Future<void> _leaveRoom() async {
    InterstitialAdWidget.instance.showAd(
      onAfterAd: () async {
        setState(() => _isLeaving = true);
        try {
          await ApiService.leaveRoom(
            roomCode: widget.resultData.roomCode,
            playerId: widget.resultData.myPlayerId,
          );
          WebSocketService.instance.unsubscribeCurrentRoom();
          WebSocketService.instance.disconnect();
          if (!mounted) return;
          Navigator.pushReplacementNamed(context, '/');
        } catch (e) {
          if (!mounted) return;
          setState(() {
            _isLeaving = false;
            _leaveError = e.toString().replaceAll('Exception: ', '');
          });
          Future.delayed(const Duration(seconds: 4), () {
            if (mounted) setState(() => _leaveError = null);
          });
        }
      },
      onCountdownTick: (seconds) {
        if (mounted)
          setState(() {
            _adCountdown = seconds;
            _showCountdown = seconds > 0;
          });
      },
    );
  }

  Future<void> _onBackPressed() async {
    if (_isShowingLeaveDialog || _isLeaving) return;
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
              style: TextStyle(color: _kRed, fontWeight: FontWeight.w700),
            ),
          ),
        ],
      ),
    );

    _isShowingLeaveDialog = false;

    if (shouldLeave == true) {
      await _leaveRoom();
    }
  }

  void _subscribeToChat() {
    _wsSub = WebSocketService.instance.events.listen((e) {
      if (!mounted) return;

      if (e.event == 'ChatMessageSent') {
        final sender = (e.data['username'] as String?) ?? '';
        final message = (e.data['message'] as String?) ?? '';
        if (sender != widget.resultData.myUsername) {
          ChatService.instance.addIncomingMessage(
            ChatMessage(
              sender: sender,
              text: message,
              isMe: false,
              time: DateTime.now(),
            ),
          );
        }
      } else if (e.event == 'PlayerLeft' || e.event == 'PlayerOffline') {
        // Host bisa keluar dari FinalScoreScreen lewat tombol/back HP —
        // backend sudah reassign host baru, kita cuma perlu update _isHost
        // lokal biar 'Main Lagi' membawa status host yang benar ke lobby.
        final newHostId = e.data['new_host_id'] as int?;

        if (newHostId != null &&
            newHostId == widget.resultData.myPlayerId &&
            !_isHost) {
          setState(() => _isHost = true);
          _showSuccess('Host sebelumnya keluar. Kamu sekarang menjadi Host!');
        }
      }
    });

    WebSocketService.instance.connect(widget.resultData.roomCode);
  }

  void _generateParticles() {
    _particles = List.generate(
      60,
      (_) => _ConfettiParticle(
        x: _rand.nextDouble(),
        delay: _rand.nextDouble() * 2.0,
        color: [
          const Color(0xFFFFD700),
          _kRed,
          const Color(0xFF4ECDC4),
          const Color(0xFF45B7D1),
          const Color(0xFFFFA07A),
          const Color(0xFFB347D1),
        ][_rand.nextInt(6)],
        size: 6 + _rand.nextDouble() * 8,
        rotSpeed: _rand.nextDouble() * 4 - 2,
        xDrift: (_rand.nextDouble() - 0.5) * 0.3,
      ),
    );

    _sparkles = List.generate(
      20,
      (_) => _SparkleParticle(
        x: _rand.nextDouble(),
        y: _rand.nextDouble(),
        delay: _rand.nextDouble() * 1.5,
        size: 4 + _rand.nextDouble() * 8,
      ),
    );
  }

  void _initAnimations() {
    _celebFadeCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 3000),
    );
    _celebFade = CurvedAnimation(parent: _celebFadeCtrl, curve: Curves.easeOut);

    _emojiSpinCtrl = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 3),
    )..repeat();
    _emojiSpin = Tween<double>(begin: 0, end: 1).animate(_emojiSpinCtrl);

    _celebTextCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1200),
    );

    _confettiCtrl = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 3),
    )..repeat();

    _mainFadeCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 600),
    );
    _mainFade = CurvedAnimation(parent: _mainFadeCtrl, curve: Curves.easeOut);

    _podiumRiseCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1200),
    );
    _podium2Rise = CurvedAnimation(
      parent: _podiumRiseCtrl,
      curve: const Interval(0.0, 0.6, curve: Curves.easeOutCubic),
    );
    _podium3Rise = CurvedAnimation(
      parent: _podiumRiseCtrl,
      curve: const Interval(0.1, 0.65, curve: Curves.easeOutCubic),
    );
    _podium1Rise = CurvedAnimation(
      parent: _podiumRiseCtrl,
      curve: const Interval(0.35, 1.0, curve: Curves.easeOutBack),
    );

    _avatarPopCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 800),
    );
    _avatar2Pop = CurvedAnimation(
      parent: _avatarPopCtrl,
      curve: const Interval(0.0, 0.5, curve: Curves.elasticOut),
    );
    _avatar3Pop = CurvedAnimation(
      parent: _avatarPopCtrl,
      curve: const Interval(0.1, 0.6, curve: Curves.elasticOut),
    );
    _avatar1Pop = CurvedAnimation(
      parent: _avatarPopCtrl,
      curve: const Interval(0.4, 1.0, curve: Curves.elasticOut),
    );

    _rankListCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 800),
    );
    _btnCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 500),
    );

    _crownBounceCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1500),
    )..repeat(reverse: true);
    _crownBounce = Tween<double>(begin: 0, end: -10).animate(
      CurvedAnimation(parent: _crownBounceCtrl, curve: Curves.easeInOut),
    );

    _pulseRingCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1200),
    )..repeat(reverse: true);
    _pulseRing = Tween<double>(
      begin: 1.0,
      end: 1.15,
    ).animate(CurvedAnimation(parent: _pulseRingCtrl, curve: Curves.easeInOut));

    _glowCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2000),
    )..repeat(reverse: true);
    _glow = Tween<double>(
      begin: 0.3,
      end: 0.8,
    ).animate(CurvedAnimation(parent: _glowCtrl, curve: Curves.easeInOut));

    // ✅ Score counter dari skor nyata
    _scoreCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2500),
    );
    _score1Anim = IntTween(
      begin: 0,
      end: _sorted.isNotEmpty ? _sorted[0].score : 0,
    ).animate(CurvedAnimation(parent: _scoreCtrl, curve: Curves.easeOut));
    _score2Anim = IntTween(
      begin: 0,
      end: _sorted.length > 1 ? _sorted[1].score : 0,
    ).animate(CurvedAnimation(parent: _scoreCtrl, curve: Curves.easeOut));
    _score3Anim = IntTween(
      begin: 0,
      end: _sorted.length > 2 ? _sorted[2].score : 0,
    ).animate(CurvedAnimation(parent: _scoreCtrl, curve: Curves.easeOut));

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
  }

  void _showSuccess(String msg) {
    if (!mounted) return;
    setState(() => _successMessage = msg);
    _successToastCtrl.forward(from: 0);
    Future.delayed(const Duration(seconds: 4), () {
      if (!mounted) return;
      _successToastCtrl.reverse().then((_) {
        if (mounted) setState(() => _successMessage = null);
      });
    });
  }

  void _startSequence() async {
    await Future.delayed(const Duration(milliseconds: 100));
    if (!mounted) return;
    _celebFadeCtrl.forward();
    _celebTextCtrl.forward();
    HapticFeedback.heavyImpact();

    await Future.delayed(const Duration(milliseconds: 3000));
    if (!mounted) return;
    await _celebFadeCtrl.reverse();
    if (!mounted) return;
    setState(() {
      _showCelebration = false;
      _showMain = true;
    });

    _mainFadeCtrl.forward();
    await Future.delayed(const Duration(milliseconds: 200));
    if (!mounted) return;
    _podiumRiseCtrl.forward();

    await Future.delayed(const Duration(milliseconds: 600));
    if (!mounted) return;
    _avatarPopCtrl.forward();
    _scoreCtrl.forward();
    AudioService.instance.scoreSound();

    await Future.delayed(const Duration(milliseconds: 500));
    if (!mounted) return;
    _rankListCtrl.forward();

    await Future.delayed(const Duration(milliseconds: 400));
    if (!mounted) return;
    _btnCtrl.forward();
  }

  @override
  void dispose() {
    InterstitialAdWidget.instance.dispose();
    _wsSub?.cancel();
    _celebFadeCtrl.dispose();
    _emojiSpinCtrl.dispose();
    _celebTextCtrl.dispose();
    _confettiCtrl.dispose();
    _mainFadeCtrl.dispose();
    _podiumRiseCtrl.dispose();
    _avatarPopCtrl.dispose();
    _rankListCtrl.dispose();
    _btnCtrl.dispose();
    _crownBounceCtrl.dispose();
    _pulseRingCtrl.dispose();
    _glowCtrl.dispose();
    _scoreCtrl.dispose();
    _successToastCtrl.dispose();
    super.dispose();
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
          backgroundColor: _kGray,
          body: Stack(
            children: [
              _buildBackground(),
              if (_showMain)
                FadeTransition(
                  opacity: _mainFade,
                  child: _buildMainContent(context),
                ),
              if (!_showCelebration)
                ChatWidget(
                  key: _chatKey,
                  username: widget.resultData.myUsername,
                  playerNames: widget.resultData.players
                      .map((p) => p.username)
                      .toList(),
                  roomCode: widget.resultData.roomCode,
                  currentUsername: widget.resultData.myUsername,
                  accentColor: const Color(0xFF201658),
                ),
              if (_showCelebration)
                FadeTransition(opacity: _celebFade, child: _buildCelebration()),

              if (_isLeaving)
                Container(
                  color: Colors.black.withOpacity(0.5),
                  child: const Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        CircularProgressIndicator(color: Colors.white),
                        SizedBox(height: 16),
                        Text(
                          'Keluar dari room...',
                          style: TextStyle(color: Colors.white, fontSize: 16),
                        ),
                      ],
                    ),
                  ),
                ),

              if (_leaveError != null)
                Positioned(
                  top: MediaQuery.of(context).padding.top + 20,
                  left: 20,
                  right: 20,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 12,
                    ),
                    decoration: BoxDecoration(
                      color: const Color(0xFFEF4444),
                      borderRadius: BorderRadius.circular(12),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withOpacity(0.2),
                          blurRadius: 8,
                          offset: const Offset(0, 4),
                        ),
                      ],
                    ),
                    child: Text(
                      _leaveError!,
                      style: const TextStyle(color: Colors.white, fontSize: 13),
                      textAlign: TextAlign.center,
                    ),
                  ),
                ),
              if (_successMessage != null) _buildSuccessToast(),
            ],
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
                    _successMessage ?? '',
                    style: const TextStyle(color: Colors.white, fontSize: 13),
                  ),
                ),
                const SizedBox(width: 8),
                GestureDetector(
                  onTap: () => setState(() => _successMessage = null),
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

  Widget _buildBackground() {
    return Container(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [_kRed, _kRed, _kGray, _kGray],
          stops: [0.0, 0.10, 0.40, 1.0],
        ),
      ),
    );
  }

  // ── Celebration overlay ───────────────────────────────────────
  Widget _buildCelebration() {
    return Container(
      color: Colors.black.withOpacity(0.60),
      child: Stack(
        children: [
          IgnorePointer(
            child: AnimatedBuilder(
              animation: _confettiCtrl,
              builder: (_, __) => CustomPaint(
                painter: _ConfettiPainter(
                  particles: _particles,
                  progress: _confettiCtrl.value,
                ),
                size: Size.infinite,
              ),
            ),
          ),
          IgnorePointer(
            child: AnimatedBuilder(
              animation: _confettiCtrl,
              builder: (_, __) => CustomPaint(
                painter: _SparklePainter(
                  particles: _sparkles,
                  progress: _confettiCtrl.value,
                ),
                size: Size.infinite,
              ),
            ),
          ),
          Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                AnimatedBuilder(
                  animation: _emojiSpin,
                  builder: (_, __) => Transform.rotate(
                    angle: _emojiSpin.value * 2 * pi,
                    child: const Text('🎉', style: TextStyle(fontSize: 96)),
                  ),
                ),
                const SizedBox(height: 24),
                SlideTransition(
                  position:
                      Tween<Offset>(
                        begin: const Offset(0, 0.5),
                        end: Offset.zero,
                      ).animate(
                        CurvedAnimation(
                          parent: _celebTextCtrl,
                          curve: const Interval(
                            0.0,
                            0.6,
                            curve: Curves.easeOutBack,
                          ),
                        ),
                      ),
                  child: FadeTransition(
                    opacity: CurvedAnimation(
                      parent: _celebTextCtrl,
                      curve: const Interval(0.0, 0.5, curve: Curves.easeOut),
                    ),
                    child: const Text(
                      'Game Selesai!',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 52,
                        fontWeight: FontWeight.w800,
                        letterSpacing: -1,
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                SlideTransition(
                  position:
                      Tween<Offset>(
                        begin: const Offset(0, -0.5),
                        end: Offset.zero,
                      ).animate(
                        CurvedAnimation(
                          parent: _celebTextCtrl,
                          curve: const Interval(
                            0.4,
                            1.0,
                            curve: Curves.easeOut,
                          ),
                        ),
                      ),
                  child: FadeTransition(
                    opacity: CurvedAnimation(
                      parent: _celebTextCtrl,
                      curve: const Interval(0.4, 1.0, curve: Curves.easeOut),
                    ),
                    child: const Text(
                      'Menghitung Skor...',
                      style: TextStyle(
                        color: Color(0xFFFBBF24),
                        fontSize: 26,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // ── Main content ──────────────────────────────────────────────
  Widget _buildMainContent(BuildContext context) {
    return SafeArea(
      child: SingleChildScrollView(
        child: Column(
          children: [
            const Padding(
              padding: EdgeInsets.fromLTRB(16, 20, 16, 12),
              child: Text(
                'Leaderboard',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 24,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: _buildPodium(),
            ),
            const SizedBox(height: 8),
            _buildRankingSection(context),
          ],
        ),
      ),
    );
  }

  Widget _buildPodium() {
    final p1 = _sorted.isNotEmpty ? _sorted[0] : null;
    final p2 = _sorted.length > 1 ? _sorted[1] : null;
    final p3 = _sorted.length > 2 ? _sorted[2] : null;

    return Row(
      crossAxisAlignment: CrossAxisAlignment.end,
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        SlideTransition(
          position:
              Tween<Offset>(
                begin: const Offset(-1.5, 0),
                end: Offset.zero,
              ).animate(
                CurvedAnimation(
                  parent: _podiumRiseCtrl,
                  curve: const Interval(0.0, 0.6, curve: Curves.easeOutCubic),
                ),
              ),
          child: FadeTransition(
            opacity: _podium2Rise,
            child: _buildPodiumColumn(
              player: p2,
              rank: 2,
              height: 140,
              avatarSize: 48,
              fontSize: 64,
              avatarAnim: _avatar2Pop,
              isFirst: false,
              showCrown: false,
            ),
          ),
        ),
        ScaleTransition(
          scale: Tween<double>(begin: 0.0, end: 1.0).animate(_podium1Rise),
          child: FadeTransition(
            opacity: _podium1Rise,
            child: _buildPodiumColumn(
              player: p1,
              rank: 1,
              height: 180,
              avatarSize: 56,
              fontSize: 80,
              avatarAnim: _avatar1Pop,
              isFirst: true,
              showCrown: true,
            ),
          ),
        ),
        SlideTransition(
          position: Tween<Offset>(begin: const Offset(1.5, 0), end: Offset.zero)
              .animate(
                CurvedAnimation(
                  parent: _podiumRiseCtrl,
                  curve: const Interval(0.1, 0.65, curve: Curves.easeOutCubic),
                ),
              ),
          child: FadeTransition(
            opacity: _podium3Rise,
            child: _buildPodiumColumn(
              player: p3,
              rank: 3,
              height: 120,
              avatarSize: 48,
              fontSize: 52,
              avatarAnim: _avatar3Pop,
              isFirst: false,
              showCrown: false,
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildPodiumColumn({
    required PlayerFinalScore? player,
    required int rank,
    required double height,
    required double avatarSize,
    required double fontSize,
    required Animation<double> avatarAnim,
    required bool isFirst,
    required bool showCrown,
  }) {
    final scoreAnim = rank == 1
        ? _score1Anim
        : rank == 2
        ? _score2Anim
        : _score3Anim;
    final name = player?.username ?? 'Kosong';

    return SizedBox(
      width: isFirst ? 110 : 100,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (showCrown)
            AnimatedBuilder(
              animation: _crownBounce,
              builder: (_, __) => Transform.translate(
                offset: Offset(0, _crownBounce.value),
                child: const Text('👑', style: TextStyle(fontSize: 28)),
              ),
            )
          else
            const SizedBox(height: 36),

          ScaleTransition(
            scale: avatarAnim,
            child: AnimatedBuilder(
              animation: _pulseRingCtrl,
              builder: (_, child) => Transform.scale(
                scale: isFirst ? _pulseRing.value : 1.0,
                child: child,
              ),
              child: Container(
                width: avatarSize,
                height: avatarSize,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: player != null
                      ? _hexToColor(player.colorAvatar)
                      : const Color(0xFF9FD6FF),
                  border: isFirst
                      ? Border.all(color: const Color(0xFFFBBF24), width: 3)
                      : null,
                  boxShadow: isFirst
                      ? [
                          BoxShadow(
                            color: const Color(0xFFFBBF24).withOpacity(0.5),
                            blurRadius: 16,
                            spreadRadius: 2,
                          ),
                        ]
                      : [
                          BoxShadow(
                            color: Colors.black.withOpacity(0.2),
                            blurRadius: 8,
                          ),
                        ],
                ),
                child: Center(
                  child: Text(
                    name.substring(0, 1).toUpperCase(),
                    style: TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.w700,
                      fontSize: isFirst ? 22 : 18,
                    ),
                  ),
                ),
              ),
            ),
          ),

          const SizedBox(height: 6),
          Text(
            name,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            textAlign: TextAlign.center,
            style: TextStyle(
              color: Colors.white,
              fontSize: isFirst ? 16 : 14,
              fontWeight: isFirst ? FontWeight.w800 : FontWeight.w500,
            ),
          ),
          const SizedBox(height: 4),

          AnimatedBuilder(
            animation: scoreAnim,
            builder: (_, __) =>
                _buildScoreBadge('${scoreAnim.value} Poin', isFirst),
          ),
          const SizedBox(height: 6),

          AnimatedBuilder(
            animation: _glowCtrl,
            builder: (_, child) => Container(
              decoration: BoxDecoration(
                borderRadius: const BorderRadius.vertical(
                  top: Radius.circular(16),
                ),
                boxShadow: isFirst
                    ? [
                        BoxShadow(
                          color: _kRed.withOpacity(_glow.value),
                          blurRadius: 20,
                          spreadRadius: 4,
                        ),
                      ]
                    : [],
              ),
              child: child,
            ),
            child: Container(
              height: height,
              decoration: BoxDecoration(
                borderRadius: const BorderRadius.vertical(
                  top: Radius.circular(16),
                ),
                gradient: rank == 1
                    ? const LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [
                          _kRed,
                          _kRed,
                          Color(0xFFF3F4F6),
                          Color(0xFFF3F4F6),
                        ],
                        stops: [0.0, 0.40, 0.80, 1.0],
                      )
                    : null,
                color: rank != 1 ? _kRed : null,
              ),
              child: Center(
                child: Text(
                  '$rank',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: fontSize,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildScoreBadge(String text, bool isFirst) {
    return AnimatedBuilder(
      animation: _glowCtrl,
      builder: (_, __) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        decoration: BoxDecoration(
          color: _kNavy,
          borderRadius: BorderRadius.circular(99),
          boxShadow: isFirst
              ? [
                  BoxShadow(
                    color: const Color(
                      0xFFFBBF24,
                    ).withOpacity(_glow.value * 0.6),
                    blurRadius: 10,
                    spreadRadius: 1,
                  ),
                ]
              : [],
        ),
        child: Text(
          text,
          style: const TextStyle(
            color: Colors.white,
            fontSize: 11,
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
    );
  }

  // ── Rankings list (rank 4+) ───────────────────────────────────
  Widget _buildRankingSection(BuildContext context) {
    final extras = _sorted.length > 3
        ? _sorted.sublist(3)
        : <PlayerFinalScore>[];
    final myUsername = widget.resultData.myUsername;
    final myRank = _sorted.indexWhere((p) => p.username == myUsername);
    final showMyScore = myRank >= 3;

    return Column(
      children: [
        if (showMyScore) _buildMyScoreBanner(myUsername, myRank),
        Container(
          margin: EdgeInsets.zero,
          constraints: const BoxConstraints(minHeight: 440),
          decoration: BoxDecoration(
            color: _kRed,
            borderRadius: BorderRadius.circular(24),
            border: Border.all(color: _kNavy, width: 8),
          ),
          padding: const EdgeInsets.all(16),
          child: extras.isEmpty
              ? const Center(
                  child: Padding(
                    padding: EdgeInsets.symmetric(vertical: 32),
                    child: Text(
                      'Tidak ada pemain lain',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 16,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ),
                )
              : Column(
                  children: extras.asMap().entries.map((e) {
                    final i = e.key + 3;
                    return _AnimatedRankTile(
                      rank: i + 1,
                      player: e.value,
                      parentCtrl: _rankListCtrl,
                      delayFraction: (i - 3) * 0.15,
                      isMe: e.value.username == myUsername,
                    );
                  }).toList(),
                ),
        ),
        SlideTransition(
          position: Tween<Offset>(begin: const Offset(0, 0.5), end: Offset.zero)
              .animate(
                CurvedAnimation(parent: _btnCtrl, curve: Curves.easeOutCubic),
              ),
          child: FadeTransition(
            opacity: _btnCtrl,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 20, 16, 32),
              child: Row(
                children: [
                  Expanded(
                    child: _ShineButton(
                      label: 'Main Lagi',
                      color: Colors.green.shade500,
                      onTap: _playAgain,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: _ShineButton(
                      label: 'Keluar Room',
                      color: _kBlue201,
                      onTap: _leaveRoom,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildMyScoreBanner(String username, int rank) {
    final myScore = _sorted[rank].score;
    return Container(
      margin: const EdgeInsets.fromLTRB(16, 0, 16, 8),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      decoration: BoxDecoration(
        color: _kNavy,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFFBBF24), width: 2),
      ),
      child: Row(
        children: [
          const Text('⭐', style: TextStyle(fontSize: 20)),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Hasil Kamu',
                  style: TextStyle(color: Colors.grey[300], fontSize: 11),
                ),
                Text(
                  username,
                  style: const TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.w700,
                    fontSize: 14,
                  ),
                ),
              ],
            ),
          ),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(
                'Rank #${rank + 1}',
                style: const TextStyle(
                  color: Color(0xFFFBBF24),
                  fontWeight: FontWeight.w700,
                  fontSize: 13,
                ),
              ),
              Text(
                '$myScore Poin',
                style: const TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.w600,
                  fontSize: 12,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

// ──────────────────────────────────────────────────────────────
// ANIMATED RANK TILE
// ──────────────────────────────────────────────────────────────
class _AnimatedRankTile extends StatefulWidget {
  final int rank;
  final PlayerFinalScore player; // ✅ dari quiz_models.dart
  final AnimationController parentCtrl;
  final double delayFraction;
  final bool isMe;

  const _AnimatedRankTile({
    required this.rank,
    required this.player,
    required this.parentCtrl,
    required this.delayFraction,
    this.isMe = false,
  });

  @override
  State<_AnimatedRankTile> createState() => _AnimatedRankTileState();
}

class _AnimatedRankTileState extends State<_AnimatedRankTile> {
  late Animation<Offset> _slide;
  late Animation<double> _fade;

  @override
  void initState() {
    super.initState();
    final start = widget.delayFraction.clamp(0.0, 0.8);
    final end = (start + 0.4).clamp(0.0, 1.0);
    _slide = Tween<Offset>(begin: const Offset(1.0, 0), end: Offset.zero)
        .animate(
          CurvedAnimation(
            parent: widget.parentCtrl,
            curve: Interval(start, end, curve: Curves.easeOutCubic),
          ),
        );
    _fade = CurvedAnimation(
      parent: widget.parentCtrl,
      curve: Interval(start, end, curve: Curves.easeOut),
    );
  }

  @override
  Widget build(BuildContext context) {
    return SlideTransition(
      position: _slide,
      child: FadeTransition(
        opacity: _fade,
        child: Container(
          margin: const EdgeInsets.only(bottom: 10),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(16),
            border: widget.isMe
                ? Border.all(color: const Color(0xFFFBBF24), width: 2)
                : null,
            boxShadow: [
              BoxShadow(
                color: Colors.black.withOpacity(0.08),
                blurRadius: 6,
                offset: const Offset(0, 2),
              ),
            ],
          ),
          child: Row(
            children: [
              Container(
                width: 32,
                height: 32,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: Colors.grey[100],
                ),
                child: Center(
                  child: Text(
                    '${widget.rank}',
                    style: const TextStyle(
                      color: Color(0xFF4B5563),
                      fontWeight: FontWeight.w700,
                      fontSize: 13,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: _hexToColor(widget.player.colorAvatar),
                ),
                child: Center(
                  child: Text(
                    widget.player.username.substring(0, 1).toUpperCase(),
                    style: const TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.w700,
                      fontSize: 16,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            widget.player.username,
                            style: const TextStyle(
                              color: Color(0xFF111827),
                              fontWeight: FontWeight.w700,
                              fontSize: 14,
                            ),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        if (widget.isMe) ...[
                          const SizedBox(width: 6),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 6,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: const Color(0xFFFBBF24),
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: const Text(
                              'Kamu',
                              style: TextStyle(
                                color: Colors.white,
                                fontSize: 10,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                    Text(
                      '${widget.player.score} Poin',
                      style: const TextStyle(
                        color: Color(0xFF6B7280),
                        fontSize: 12,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ──────────────────────────────────────────────────────────────
// SHINE BUTTON
// ──────────────────────────────────────────────────────────────
class _ShineButton extends StatefulWidget {
  final String label;
  final Color color;
  final VoidCallback onTap;
  const _ShineButton({
    required this.label,
    required this.color,
    required this.onTap,
  });

  @override
  State<_ShineButton> createState() => _ShineButtonState();
}

class _ShineButtonState extends State<_ShineButton>
    with SingleTickerProviderStateMixin {
  late AnimationController _ctrl;
  late Animation<double> _shine;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 2),
    )..repeat();
    _shine = Tween<double>(
      begin: -1.5,
      end: 2.5,
    ).animate(CurvedAnimation(parent: _ctrl, curve: Curves.easeInOut));
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: widget.onTap,
      child: AnimatedBuilder(
        animation: _shine,
        builder: (_, __) => ClipRRect(
          borderRadius: BorderRadius.circular(16),
          child: Container(
            padding: const EdgeInsets.symmetric(vertical: 18),
            decoration: BoxDecoration(
              color: widget.color,
              borderRadius: BorderRadius.circular(16),
              boxShadow: [
                BoxShadow(
                  color: widget.color.withOpacity(0.45),
                  blurRadius: 16,
                  offset: const Offset(0, 6),
                ),
              ],
            ),
            child: Stack(
              alignment: Alignment.center,
              children: [
                Text(
                  widget.label,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                Positioned.fill(
                  child: CustomPaint(
                    painter: _ShinePainter(progress: _shine.value),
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

class _ShinePainter extends CustomPainter {
  final double progress;
  const _ShinePainter({required this.progress});

  @override
  void paint(Canvas canvas, Size size) {
    if (progress < -0.5 || progress > 2.0) return;
    final x = progress * size.width;
    final paint = Paint()
      ..shader = LinearGradient(
        colors: [
          Colors.transparent,
          Colors.white.withOpacity(0.25),
          Colors.transparent,
        ],
        stops: const [0, 0.5, 1],
        begin: Alignment.centerLeft,
        end: Alignment.centerRight,
      ).createShader(Rect.fromLTWH(x - 60, 0, 120, size.height));
    canvas.drawRect(Rect.fromLTWH(x - 60, 0, 120, size.height), paint);
  }

  @override
  bool shouldRepaint(_ShinePainter old) => old.progress != progress;
}

// ──────────────────────────────────────────────────────────────
// CONFETTI & SPARKLE PAINTERS
// ──────────────────────────────────────────────────────────────
class _ConfettiParticle {
  final double x, delay, size, rotSpeed, xDrift;
  final Color color;
  const _ConfettiParticle({
    required this.x,
    required this.delay,
    required this.size,
    required this.rotSpeed,
    required this.xDrift,
    required this.color,
  });
}

class _ConfettiPainter extends CustomPainter {
  final List<_ConfettiParticle> particles;
  final double progress;
  const _ConfettiPainter({required this.particles, required this.progress});

  @override
  void paint(Canvas canvas, Size size) {
    for (final p in particles) {
      final t = ((progress - p.delay / 3) * 1.5).clamp(0.0, 1.0);
      if (t <= 0) continue;
      final y = t * (size.height + 20) - 10;
      final x = p.x * size.width + sin(t * pi * 4) * 20 * p.xDrift;
      final op = t < 0.8 ? 1.0 : (1 - (t - 0.8) / 0.2);
      final paint = Paint()..color = p.color.withOpacity(op.clamp(0, 1));
      canvas.save();
      canvas.translate(x, y);
      canvas.rotate(t * pi * 2 * p.rotSpeed);
      canvas.drawRect(
        Rect.fromCenter(
          center: Offset.zero,
          width: p.size,
          height: p.size * 0.6,
        ),
        paint,
      );
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(_ConfettiPainter old) => old.progress != progress;
}

class _SparkleParticle {
  final double x, y, delay, size;
  const _SparkleParticle({
    required this.x,
    required this.y,
    required this.delay,
    required this.size,
  });
}

class _SparklePainter extends CustomPainter {
  final List<_SparkleParticle> particles;
  final double progress;
  const _SparklePainter({required this.particles, required this.progress});

  @override
  void paint(Canvas canvas, Size size) {
    for (final p in particles) {
      final t = ((progress - p.delay / 3) % 1.0).clamp(0.0, 1.0);
      final opacity = sin(t * pi).clamp(0.0, 1.0);
      final scale = 0.5 + sin(t * pi) * 0.5;
      final paint = Paint()..color = Colors.yellow.withOpacity(opacity * 0.8);
      final cx = p.x * size.width;
      final cy = p.y * size.height;
      final r = p.size * scale;
      for (int i = 0; i < 4; i++) {
        final angle = i * pi / 2;
        canvas.drawLine(
          Offset(cx + cos(angle) * r * 0.3, cy + sin(angle) * r * 0.3),
          Offset(cx + cos(angle) * r, cy + sin(angle) * r),
          paint..strokeWidth = 2,
        );
      }
    }
  }

  @override
  bool shouldRepaint(_SparklePainter old) => old.progress != progress;
}
