import 'dart:async';

import 'package:dialogen_frontend/services/audio_service.dart';
import 'package:dialogen_frontend/services/uuid_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_svg/flutter_svg.dart';
import '../services/api_service.dart';
import '../widgets/banner_ad_widget.dart';
import '../services/ad_service.dart';

class JoinRoomScreen extends StatefulWidget {
  const JoinRoomScreen({super.key});
  @override
  State<JoinRoomScreen> createState() => _JoinRoomScreenState();
}

class _JoinRoomScreenState extends State<JoinRoomScreen>
    with TickerProviderStateMixin {
  bool _isLoading = false;
  String? _status;
  String? _error;
  String _room = '';
  final TextEditingController _usernameCtrl = TextEditingController();
  bool _usernameHasText = false;
  bool? _usernameAvailable;
  Timer? _debounceTimer;
  bool _isCheckingUsername = false;

  late AnimationController _fadeInCtrl;
  late AnimationController _slideUpCtrl;
  late AnimationController _errorToastCtrl;
  late AnimationController _floatCtrl;

  late Animation<double> _fadeIn;
  late Animation<double> _slideUpOpacity;
  late Animation<Offset> _slideUpOffset;
  late Animation<Offset> _toastSlide;
  late Animation<double> _toastFade;
  late Animation<double> _floatAnim;

  @override
  void initState() {
    super.initState();

    _fadeInCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1000),
    );
    _fadeIn = CurvedAnimation(parent: _fadeInCtrl, curve: Curves.easeOut);

    _slideUpCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 800),
    );
    _slideUpOpacity = CurvedAnimation(
      parent: _slideUpCtrl,
      curve: Curves.easeOut,
    );
    _slideUpOffset = Tween<Offset>(
      begin: const Offset(0, 0.08),
      end: Offset.zero,
    ).animate(CurvedAnimation(parent: _slideUpCtrl, curve: Curves.easeOut));

    _errorToastCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 500),
    );
    _toastSlide = Tween<Offset>(
      begin: const Offset(1.5, 0),
      end: Offset.zero,
    ).animate(CurvedAnimation(parent: _errorToastCtrl, curve: Curves.easeOut));
    _toastFade = CurvedAnimation(
      parent: _errorToastCtrl,
      curve: Curves.easeOut,
    );

    // ✅ FIX: Inisialisasi controller tanpa langsung repeat
    _floatCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 3000),
    );

    _floatAnim = Tween<double>(
      begin: 0,
      end: -8,
    ).animate(CurvedAnimation(parent: _floatCtrl, curve: Curves.easeInOut));

    // Baru jalankan repeat SETELAH _floatAnim siap
    _floatCtrl.repeat(reverse: true);

    _fadeInCtrl.forward();
    _slideUpCtrl.forward();

    _usernameCtrl.addListener(_onUsernameChanged);
  }

  void _onUsernameChanged() {
    final text = _usernameCtrl.text.trim();
    final hasText = text.isNotEmpty;

    if (hasText != _usernameHasText) {
      setState(() => _usernameHasText = hasText);
    }

    // Reset status dulu setiap ketik
    setState(() {
      _usernameAvailable = null;
      _isCheckingUsername = hasText;
    });

    _debounceTimer?.cancel();

    if (!hasText) return;

    // Tunggu 500ms setelah berhenti ketik baru cek ke server
    _debounceTimer = Timer(const Duration(milliseconds: 500), () async {
      if (!mounted) return;
      try {
        final result = await ApiService.checkUsername(
          roomCode: _room,
          username: text,
        );
        if (!mounted) return;
        if (_usernameCtrl.text.trim() == text) {
          setState(() {
            _usernameAvailable = result;
            _isCheckingUsername = false;
          });
        }
      } on RoomNotFoundException {
        if (!mounted) return;
        setState(() {
          _isCheckingUsername = false;
          _usernameAvailable = null;
        });
        _showError('Room tidak ditemukan');
        Future.delayed(const Duration(seconds: 2), () {
          if (mounted) Navigator.pushReplacementNamed(context, '/');
        });
      } catch (e) {
        if (!mounted) return;
        setState(() => _isCheckingUsername = false);
      }
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_room.isEmpty) {
      final args = ModalRoute.of(context)?.settings.arguments;
      if (args is Map && args['code'] != null) {
        setState(() => _room = args['code'] as String);
      } else {
        _showError('Kode room tidak ditemukan');
        Future.delayed(const Duration(seconds: 2), () {
          if (mounted) Navigator.pushReplacementNamed(context, '/');
        });
      }
    }
  }

  @override
  void dispose() {
    _debounceTimer?.cancel();
    _usernameCtrl.removeListener(_onUsernameChanged);
    _fadeInCtrl.dispose();
    _slideUpCtrl.dispose();
    _errorToastCtrl.dispose();
    _floatCtrl.dispose();
    _usernameCtrl.dispose();
    super.dispose();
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

  void _goBack() => Navigator.pushReplacementNamed(context, '/');

  Future<void> _goLobby() async {
    final username = _usernameCtrl.text.trim();
    final uuid = await UuidService.getOrCreate();
    if (username.isEmpty) {
      _showError('Username tidak boleh kosong!');
      return;
    }
    if (_isLoading) return;
    AudioService.instance.playButtonClick1();
    await Future.delayed(const Duration(milliseconds: 200));
    setState(() {
      _isLoading = true;
      _status = 'Bergabung ke room...';
    });
    try {
      final resultFuture = ApiService.joinRoom(
        roomCode: _room,
        username: username,
        isHost: false,
        uuid: uuid,
      );

      // Tunggu API dulu untuk dapat room_code yang valid
      final result = await resultFuture;
      if (!mounted) return;

      Navigator.pushReplacementNamed(
        context,
        '/lobby',
        arguments: {
          'room_code': result['room_code'] as String,
          'player_id': result['player_id'] as int,
          'is_host': false,
          'username': username,
        },
      );
    } catch (e) {
      _showError(e.toString());
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  void _showHelpDialog() {
    showDialog(
      context: context,
      barrierColor: Colors.black.withOpacity(0.5),
      builder: (ctx) => Dialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        backgroundColor: Colors.white,
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    width: 36,
                    height: 36,
                    decoration: BoxDecoration(
                      color: const Color(0xFFDC2626).withOpacity(0.10),
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(
                      Icons.help_outline_rounded,
                      color: Color(0xFFDC2626),
                      size: 20,
                    ),
                  ),
                  const SizedBox(width: 10),
                  const Text(
                    'Bantuan — Gabung Room',
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                      color: Color(0xFF201658),
                    ),
                  ),
                  const Spacer(),
                  GestureDetector(
                    onTap: () => Navigator.pop(ctx),
                    child: const Icon(
                      Icons.close,
                      size: 20,
                      color: Color(0xFF6B7280),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              _helpItem(
                Icons.grid_view_rounded,
                'Kode Room',
                'Kode room didapat dari host yang membuat sesi quiz. Pastikan kode yang ditampilkan di atas sudah benar sebelum melanjutkan.',
              ),
              const SizedBox(height: 12),
              _helpItem(
                Icons.person_outline,
                'Pilih Username',
                'Masukkan nama yang mudah dikenali. Username ini akan dilihat oleh host dan peserta lain selama sesi quiz berlangsung.',
              ),
              const SizedBox(height: 12),
              _helpItem(
                Icons.hourglass_empty_rounded,
                'Tunggu di Lobby',
                'Setelah bergabung, kamu akan masuk ke lobby. Quiz akan dimulai ketika host menekan tombol mulai.',
              ),
              const SizedBox(height: 20),
              SizedBox(
                width: double.infinity,
                child: ElevatedButton(
                  onPressed: () => Navigator.pop(ctx),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFFDC2626),
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                    elevation: 0,
                  ),
                  child: const Text(
                    'Mengerti',
                    style: TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _helpItem(IconData icon, String title, String desc) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: 32,
          height: 32,
          decoration: BoxDecoration(
            color: const Color(0xFF201658).withOpacity(0.08),
            borderRadius: BorderRadius.circular(8),
          ),
          child: Icon(icon, color: const Color(0xFF201658), size: 16),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: Color(0xFF111827),
                ),
              ),
              const SizedBox(height: 2),
              Text(
                desc,
                style: const TextStyle(
                  fontSize: 12,
                  color: Color(0xFF6B7280),
                  height: 1.4,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final topPadding = MediaQuery.of(context).padding.top;

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: Scaffold(
        backgroundColor: Colors.transparent,
        body: Stack(
          children: [
            _buildBg(),
            FadeTransition(opacity: _fadeIn, child: _buildBody(context)),
            Positioned(
              top: topPadding,
              left: 0,
              child: GestureDetector(
                onTap: _showHelpDialog,
                child: Image.asset(
                  'assets/image/iconmenu.png',
                  width: 120,
                  height: 120,
                  fit: BoxFit.contain,
                ),
              ),
            ),
            if (_isLoading)
              _LoadingOverlay(status: _status ?? 'Bergabung ke room...'),
            if (_error != null) _buildToast(context),
            Positioned(
              left: 0,
              right: 0,
              bottom: 0,
              child: BannerAdWidget(
                adUnitId: AdService.instance.bannerJoinRoomAdUnitId,
                showImmediately: true,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildBg() => Container(
    decoration: const BoxDecoration(
      gradient: LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [
          Color(0xFFDC2626),
          Color(0xFFDC2626),
          Color(0xFFFFFFFF),
          Color(0xFFFFFFFF),
        ],
        stops: [0.0, 0.02, 0.40, 1.0],
      ),
    ),
  );

  Widget _buildBody(BuildContext context) {
    final w = MediaQuery.of(context).size.width;
    final topPadding = MediaQuery.of(context).padding.top;

    return Column(
      children: [
        SizedBox(
          height: topPadding + 320,
          child: Align(
            alignment: Alignment.topCenter,
            child: Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: _buildLogoSection(w),
            ),
          ),
        ),
        Expanded(
          child: SingleChildScrollView(
            physics: const ClampingScrollPhysics(),
            padding: const EdgeInsets.fromLTRB(24, 20, 24, 48),
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 448),
                child: Column(
                  children: [
                    _buildRoomCard(),
                    const SizedBox(height: 16),
                    SlideTransition(
                      position: _slideUpOffset,
                      child: FadeTransition(
                        opacity: _slideUpOpacity,
                        child: _buildForm(),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildLogoSection(double w) {
    return Padding(
      padding: const EdgeInsets.only(top: 140, bottom: 8),
      child: SizedBox(
        height: 240,
        child: Stack(
          alignment: Alignment.bottomCenter,
          clipBehavior: Clip.none,
          children: [
            Image.asset('assets/image/Frame.png', fit: BoxFit.contain),
            Positioned(
              bottom: -20,
              child: Image.asset(
                'assets/image/dialogen.png',
                width: 192,
                fit: BoxFit.contain,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildRoomCard() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(
        color: const Color(0xFF201658),
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.50),
            blurRadius: 3,
            offset: const Offset(0, 5),
          ),
        ],
      ),
      child: Stack(
        children: [
          Row(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: Colors.white.withOpacity(0.20),
                  shape: BoxShape.circle,
                ),
                child: SvgPicture.asset(
                  'assets/image/cube.svg',
                  fit: BoxFit.contain,
                ),
              ),
              const SizedBox(width: 12),
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Kode Room',
                    style: TextStyle(
                      color: Colors.white.withOpacity(0.80),
                      fontSize: 14,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                  Text(
                    _room.isEmpty ? '------' : _room,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 20,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 1.5,
                    ),
                  ),
                ],
              ),
            ],
          ),
          Positioned(
            top: 0,
            right: 0,
            child: GestureDetector(
              onTap: _goBack,
              child: const SizedBox(
                width: 40,
                height: 40,
                child: Icon(Icons.close, color: Colors.white, size: 24),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildForm() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'Username',
          style: TextStyle(
            color: Colors.black,
            fontSize: 16,
            fontWeight: FontWeight.w500,
          ),
        ),
        const SizedBox(height: 4),
        TextField(
          controller: _usernameCtrl,
          enabled: !_isLoading,
          onSubmitted: (_) => _goLobby(),
          style: const TextStyle(color: Colors.black),
          decoration: InputDecoration(
            hintText: 'Username',
            hintStyle: const TextStyle(color: Color(0xFF6B7280)),
            filled: true,
            fillColor: const Color(0xFFEAEAEA),
            contentPadding: const EdgeInsets.symmetric(
              horizontal: 16,
              vertical: 16,
            ),
            prefixIcon: const Padding(
              padding: EdgeInsets.only(left: 16, right: 8),
              child: Icon(
                Icons.person_outline,
                color: Color(0xFF6B7280),
                size: 24,
              ),
            ),
            prefixIconConstraints: const BoxConstraints(minWidth: 48),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: BorderSide(
                color: Colors.black.withOpacity(0.30),
                width: 2,
              ),
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: const BorderSide(color: Color(0xFFFCA5A5), width: 2),
            ),
            disabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: BorderSide(
                color: Colors.black.withOpacity(0.15),
                width: 2,
              ),
            ),
          ),
        ),
        const SizedBox(height: 8),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              'Username akan ditampilkan kepada peserta lain',
              style: TextStyle(
                color: Colors.grey[800]?.withOpacity(0.70),
                fontSize: 11,
              ),
            ),
            if (_usernameHasText)
              _isCheckingUsername
                  ? const SizedBox(
                      width: 12,
                      height: 12,
                      child: CircularProgressIndicator(
                        strokeWidth: 1.5,
                        color: Color(0xFF6B7280),
                      ),
                    )
                  : _usernameAvailable == true
                  ? const Row(
                      children: [
                        Icon(Icons.check, color: Color(0xFF4ADE80), size: 14),
                        SizedBox(width: 2),
                        Text(
                          'Tersedia',
                          style: TextStyle(
                            color: Color(0xFF4ADE80),
                            fontSize: 11,
                          ),
                        ),
                      ],
                    )
                  : _usernameAvailable == false
                  ? const Row(
                      children: [
                        Icon(Icons.close, color: Color(0xFFEF4444), size: 14),
                        SizedBox(width: 2),
                        Text(
                          'Sudah dipakai',
                          style: TextStyle(
                            color: Color(0xFFEF4444),
                            fontSize: 11,
                          ),
                        ),
                      ],
                    )
                  : const SizedBox.shrink(),
          ],
        ),
        const SizedBox(height: 20),
        SizedBox(
          width: double.infinity,
          child: ElevatedButton(
            onPressed:
                (_usernameHasText && !_isLoading && _usernameAvailable == true)
                ? _goLobby
                : null,
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFFFF0000),
              disabledBackgroundColor: Colors.grey[400],
              padding: const EdgeInsets.symmetric(vertical: 18),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(16),
              ),
              elevation: 0,
            ),
            child: const Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(
                  'Bergabung ke Room',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 18,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                SizedBox(width: 8),
                Icon(Icons.login_rounded, color: Colors.white, size: 20),
              ],
            ),
          ),
        ),
        const SizedBox(height: 20),
        // ── Floating Info Box ──
        AnimatedBuilder(
          animation: _floatAnim,
          builder: (context, child) {
            return Transform.translate(
              offset: Offset(0, _floatAnim.value),
              child: child,
            );
          },
          child: Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: Colors.white.withOpacity(0.10),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: Colors.black.withOpacity(0.30)),
            ),
            child: const Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(Icons.info_outline, color: Color(0xFFFCD34D), size: 18),
                SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Pilih username yang mudah diingat dan unik. Username akan digunakan untuk identitas Anda dalam sesi quiz.',
                    style: TextStyle(color: Color(0xFF4B5563), fontSize: 11),
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildToast(BuildContext context) {
    return Positioned(
      top: MediaQuery.of(context).padding.top + 20,
      right: 20,
      child: SlideTransition(
        position: _toastSlide,
        child: FadeTransition(
          opacity: _toastFade,
          child: Container(
            constraints: const BoxConstraints(maxWidth: 280),
            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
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
            child: Text(
              _error ?? '',
              style: const TextStyle(
                color: Colors.white,
                fontSize: 14,
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _LoadingOverlay extends StatefulWidget {
  final String status;
  const _LoadingOverlay({required this.status});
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
      duration: const Duration(milliseconds: 400),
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
              padding: const EdgeInsets.all(32),
              decoration: BoxDecoration(
                color: Colors.white.withOpacity(0.10),
                borderRadius: BorderRadius.circular(20),
                border: Border.all(color: Colors.white.withOpacity(0.15)),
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
                    widget.status,
                    style: const TextStyle(color: Colors.white, fontSize: 16),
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
