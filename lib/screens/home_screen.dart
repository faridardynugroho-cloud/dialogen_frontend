import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../services/audio_service.dart';
import '../widgets/native_ad_widget.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> with TickerProviderStateMixin {
  bool _isLoading = false;
  String? _error;
  bool _showJoin = false;

  final TextEditingController _roomCodeCtrl = TextEditingController();
  final ScrollController _scrollCtrl = ScrollController();

  late AnimationController _fadeInCtrl;
  late AnimationController _joinPanelCtrl;
  late AnimationController _errorToastCtrl;

  late Animation<double> _fadeIn;
  late Animation<double> _joinOpacity;
  late Animation<Offset> _joinSlide;
  late Animation<Offset> _toastSlide;
  late Animation<double> _toastFade;
  late AnimationController _floatCtrl;
  late Animation<double> _floatY;
  late Animation<double> _floatRotate;

  @override
  void initState() {
    super.initState();

    _fadeInCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 900),
    );
    _fadeIn = CurvedAnimation(parent: _fadeInCtrl, curve: Curves.easeOut);

    _joinPanelCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 400),
    );
    _joinOpacity = CurvedAnimation(
      parent: _joinPanelCtrl,
      curve: Curves.easeInOut,
    );
    _joinSlide = Tween<Offset>(
      begin: const Offset(0, -0.15),
      end: Offset.zero,
    ).animate(CurvedAnimation(parent: _joinPanelCtrl, curve: Curves.easeInOut));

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

    _fadeInCtrl.forward();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      AudioService.instance.playMenuMusic();
    });

    _floatCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2800),
    )..repeat(reverse: true);

    _floatY = Tween<double>(
      begin: -8.0,
      end: 8.0,
    ).animate(CurvedAnimation(parent: _floatCtrl, curve: Curves.easeInOut));

    _floatRotate = Tween<double>(
      begin: -0.021,
      end: 0.021,
    ).animate(CurvedAnimation(parent: _floatCtrl, curve: Curves.easeInOut));
  }

  @override
  void dispose() {
    _fadeInCtrl.dispose();
    _joinPanelCtrl.dispose();
    _errorToastCtrl.dispose();
    _roomCodeCtrl.dispose();
    _scrollCtrl.dispose();
    _floatCtrl.dispose();
    super.dispose();
  }

  void _clickPrimary() {
    HapticFeedback.mediumImpact();
  }

  void _clickSecondary() {
    HapticFeedback.selectionClick();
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

  void _toggleJoin() {
    _clickSecondary();
    if (_isLoading) return;
    setState(() => _showJoin = !_showJoin);
    if (_showJoin) {
      _joinPanelCtrl.forward(from: 0);
      Future.delayed(const Duration(milliseconds: 450), () {
        if (_scrollCtrl.hasClients) {
          _scrollCtrl.animateTo(
            _scrollCtrl.position.maxScrollExtent,
            duration: const Duration(milliseconds: 300),
            curve: Curves.easeOut,
          );
        }
      });
    } else {
      _joinPanelCtrl.reverse();
    }
  }

  // Tidak hit API — CreateRoomScreen yang akan POST /api/rooms dengan username
  void _goCreate() {
    if (_isLoading) return;
    debugPrint('🔘 Button CREATE tapped');
    _clickPrimary();
    Future.delayed(const Duration(milliseconds: 200), () {
      if (!mounted) return;
      Navigator.pushNamed(context, '/create-room');
    });
  }

  // Tidak hit API — hanya validasi kode tidak kosong, lalu kirim ke JoinRoomScreen
  // JoinRoomScreen yang akan isi username lalu POST /api/rooms/{code}/join
  void _goJoin() {
    final code = _roomCodeCtrl.text.trim().toUpperCase();
    if (code.isEmpty) {
      _showError('Kode room tidak boleh kosong!');
      return;
    }
    if (_isLoading) return;
    _clickPrimary();
    Future.delayed(const Duration(milliseconds: 200), () {
      if (!mounted) return;
      Navigator.pushNamed(context, '/join-room', arguments: {'code': code});
    });
  }

  // ── Help Dialog ──────────────────────────────────────────────────────────
  void _showHelpDialog() {
    _clickSecondary();
    showDialog(
      context: context,
      barrierColor: Colors.black.withOpacity(0.55),
      builder: (ctx) => Dialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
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
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(
                      gradient: const LinearGradient(
                        colors: [Color(0xFFDC2626), Color(0xFF7C3AED)],
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                      ),
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(
                      Icons.help_outline_rounded,
                      color: Colors.white,
                      size: 22,
                    ),
                  ),
                  const SizedBox(width: 12),
                  const Expanded(
                    child: Text(
                      'Bantuan — DialoGen',
                      style: TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.w800,
                        color: Color(0xFF201658),
                      ),
                    ),
                  ),
                  GestureDetector(
                    onTap: () => Navigator.pop(ctx),
                    child: Container(
                      width: 30,
                      height: 30,
                      decoration: BoxDecoration(
                        color: const Color(0xFFF3F4F6),
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(
                        Icons.close,
                        size: 16,
                        color: Color(0xFF6B7280),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Container(
                height: 3,
                decoration: BoxDecoration(
                  gradient: const LinearGradient(
                    colors: [
                      Color(0xFFDC2626),
                      Color(0xFF7C3AED),
                      Color(0xFF201658),
                    ],
                  ),
                  borderRadius: BorderRadius.circular(99),
                ),
              ),
              const SizedBox(height: 18),
              _helpItem(
                icon: Icons.add_box_rounded,
                iconColor: const Color(0xFF201658),
                bgColor: const Color(0xFFEDE9FE),
                title: 'Buat Room',
                desc:
                    'Tekan "Buat Room" untuk membuat sesi quiz baru. Kode room unik akan dibuat otomatis dan bisa dibagikan ke peserta lain.',
              ),
              const SizedBox(height: 12),
              _helpItem(
                icon: Icons.login_rounded,
                iconColor: const Color(0xFFDC2626),
                bgColor: const Color(0xFFFFE4E4),
                title: 'Gabung Room',
                desc:
                    'Tekan "Gabung Room" lalu masukkan kode yang diberikan host. Kamu akan langsung masuk ke lobby untuk menunggu quiz dimulai.',
              ),
              const SizedBox(height: 12),
              _helpItem(
                icon: Icons.emoji_events_rounded,
                iconColor: const Color(0xFFD97706),
                bgColor: const Color(0xFFFEF3C7),
                title: 'Mulai Bermain',
                desc:
                    'Setelah semua peserta bergabung, host akan memulai sesi. Jawab setiap pertanyaan dengan cepat dan tepat untuk meraih skor tertinggi!',
              ),
              const SizedBox(height: 12),
              _helpItem(
                icon: Icons.language_rounded,
                iconColor: const Color(0xFF059669),
                bgColor: const Color(0xFFD1FAE5),
                title: 'Tentang DialoGen',
                desc:
                    'DialoGen adalah platform quiz interaktif untuk belajar dan menjelajahi kekayaan bahasa daerah Indonesia secara menyenangkan.',
              ),
              const SizedBox(height: 22),
              SizedBox(
                width: double.infinity,
                child: ElevatedButton(
                  onPressed: () => {_clickPrimary(), Navigator.pop(ctx)},
                  style:
                      ElevatedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(vertical: 14),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                        elevation: 0,
                        backgroundColor: Colors.transparent,
                        shadowColor: Colors.transparent,
                      ).copyWith(
                        backgroundColor: WidgetStateProperty.all(
                          Colors.transparent,
                        ),
                        overlayColor: WidgetStateProperty.all(
                          Colors.white.withOpacity(0.15),
                        ),
                      ),
                  child: Ink(
                    decoration: BoxDecoration(
                      gradient: const LinearGradient(
                        colors: [Color(0xFFDC2626), Color(0xFF201658)],
                        begin: Alignment.centerLeft,
                        end: Alignment.centerRight,
                      ),
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Container(
                      alignment: Alignment.center,
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      child: const Text(
                        'Mengerti, Ayo Mulai!',
                        style: TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.w700,
                          fontSize: 15,
                        ),
                      ),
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

  Widget _helpItem({
    required IconData icon,
    required Color iconColor,
    required Color bgColor,
    required String title,
    required String desc,
  }) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: 36,
          height: 36,
          decoration: BoxDecoration(
            color: bgColor,
            borderRadius: BorderRadius.circular(10),
          ),
          child: Icon(icon, color: iconColor, size: 18),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  color: Color(0xFF111827),
                ),
              ),
              const SizedBox(height: 3),
              Text(
                desc,
                style: const TextStyle(
                  fontSize: 12,
                  color: Color(0xFF6B7280),
                  height: 1.45,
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
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: Scaffold(
        backgroundColor: Colors.transparent,
        body: Stack(
          children: [
            _buildBackground(),
            FadeTransition(opacity: _fadeIn, child: _buildBody(context)),
            _buildMenuIcon(context),
            _buildSettingsIcon(context),
            if (_isLoading) const _LoadingOverlay(),
            if (_error != null) _buildErrorToast(context),
            const NativeAdWidget(showImmediately: true),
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
          colors: [
            Color(0xFFDC2626),
            Color(0xFFDC2626),
            Color(0xFFFFFFFF),
            Color(0xFFFFFFFF),
          ],
          stops: [0.0, 0.10, 0.40, 1.0],
        ),
      ),
    );
  }

  Widget _buildMenuIcon(BuildContext context) {
    final keyboardOpen = MediaQuery.of(context).viewInsets.bottom > 0;
    return Positioned(
      top: MediaQuery.of(context).padding.top,
      left: 0,
      child: GestureDetector(
        onTap: _showHelpDialog,
        child: Image.asset(
          'assets/image/iconmenu.png',
          width: 120,
          height: keyboardOpen ? 0 : null,
          fit: BoxFit.contain,
        ),
      ),
    );
  }

  Widget _buildSettingsIcon(BuildContext context) {
    final keyboardOpen = MediaQuery.of(context).viewInsets.bottom > 0;
    return Positioned(
      top: MediaQuery.of(context).padding.top + 20,
      right: 20,
      child: AnimatedOpacity(
        duration: const Duration(milliseconds: 200),
        opacity: keyboardOpen ? 0 : 1,
        child: GestureDetector(
          onTap: () {
            _clickSecondary();
            Navigator.pushNamed(context, '/settings');
          },
          child: Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              color: Colors.white.withOpacity(0.90),
              shape: BoxShape.circle,
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withOpacity(0.15),
                  blurRadius: 6,
                  offset: const Offset(0, 2),
                ),
              ],
            ),
            child: const Icon(
              Icons.settings_rounded,
              color: Color(0xFF201658),
              size: 24,
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildBody(BuildContext context) {
    final w = MediaQuery.of(context).size.width;
    final keyboardOpen = MediaQuery.of(context).viewInsets.bottom > 0;

    return SafeArea(
      child: Column(
        children: [
          AnimatedContainer(
            duration: const Duration(milliseconds: 250),
            curve: Curves.easeOut,
            height: keyboardOpen ? 0 : null,
            clipBehavior: Clip.hardEdge,
            decoration: const BoxDecoration(),
            child: _buildLogoSection(w),
          ),
          Expanded(
            child: SingleChildScrollView(
              controller: _scrollCtrl,
              physics: const ClampingScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(24, 16, 24, 40),
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 448),
                  child: _buildButtonSection(),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildLogoSection(double w) {
    return Padding(
      padding: const EdgeInsets.only(top: 120, bottom: 8),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          SizedBox(
            height: 240, // tinggi tetap, tidak lagi ikut rasio asli Frame.png
            child: Stack(
              alignment: Alignment.bottomCenter,
              clipBehavior: Clip.none,
              children: [
                // Frame.png — dianimasikan (float + rotate), sekarang di-contain dalam box tetap
                AnimatedBuilder(
                  animation: _floatCtrl,
                  builder: (_, child) {
                    return Transform.translate(
                      offset: Offset(0, _floatY.value),
                      child: Transform.rotate(
                        angle: _floatRotate.value,
                        child: child,
                      ),
                    );
                  },
                  child: Image.asset(
                    'assets/image/Frame.png',
                    fit: BoxFit.contain,
                  ),
                ),
                // dialogen.png — statis
                Positioned(
                  bottom: -30,
                  child: Image.asset(
                    'assets/image/dialogen.png',
                    width: 192,
                    fit: BoxFit.contain,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 40),
          RichText(
            textAlign: TextAlign.center,
            text: const TextSpan(
              style: TextStyle(color: Colors.black, fontSize: 20),
              children: [
                TextSpan(
                  text: 'Selamat datang di ',
                  style: TextStyle(fontWeight: FontWeight.w500),
                ),
                TextSpan(
                  text: 'DialoGen!',
                  style: TextStyle(fontWeight: FontWeight.w800),
                ),
              ],
            ),
          ),
          const SizedBox(height: 4),
          Text(
            'Bermain, Belajar, dan Jelajahi Bahasa Daerah dengan Menyenangkan!',
            textAlign: TextAlign.center,
            style: TextStyle(
              color: Colors.black.withOpacity(0.80),
              fontSize: 14,
              fontWeight: FontWeight.w500,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildButtonSection() {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        SizedBox(
          width: double.infinity,
          child: ElevatedButton(
            onPressed: _isLoading ? null : _goCreate,
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFF201658),
              disabledBackgroundColor: Colors.grey[400],
              padding: const EdgeInsets.symmetric(vertical: 18),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(16),
              ),
              elevation: 0,
            ),
            child: const Text(
              'Buat Room',
              style: TextStyle(
                color: Colors.white,
                fontSize: 18,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ),
        const SizedBox(height: 6),
        Text(
          'Buat ruang percakapan baru untuk memulai sesi.',
          textAlign: TextAlign.center,
          style: TextStyle(color: Colors.grey[800], fontSize: 13),
        ),
        const SizedBox(height: 16),

        // Divider
        Row(
          children: [
            Expanded(
              child: Container(
                height: 1,
                decoration: const BoxDecoration(
                  gradient: LinearGradient(
                    colors: [
                      Colors.transparent,
                      Color(0xFF9CA3AF),
                      Colors.transparent,
                    ],
                  ),
                ),
              ),
            ),
            const Padding(
              padding: EdgeInsets.symmetric(horizontal: 16),
              child: Text(
                'atau',
                style: TextStyle(
                  color: Color(0xFF1F2937),
                  fontSize: 14,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ),
            Expanded(
              child: Container(
                height: 1,
                decoration: const BoxDecoration(
                  gradient: LinearGradient(
                    colors: [
                      Colors.transparent,
                      Color(0xFF9CA3AF),
                      Colors.transparent,
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 16),

        SizedBox(
          width: double.infinity,
          child: ElevatedButton(
            onPressed: _isLoading ? null : _toggleJoin,
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFFFF0000),
              disabledBackgroundColor: Colors.grey[400],
              padding: const EdgeInsets.symmetric(vertical: 18),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(16),
              ),
              elevation: 0,
            ),
            child: const Text(
              'Gabung Room',
              style: TextStyle(
                color: Colors.white,
                fontSize: 18,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ),
        const SizedBox(height: 6),
        Text(
          'Masuk ke ruang percakapan yang sudah dibuat.',
          textAlign: TextAlign.center,
          style: TextStyle(color: Colors.grey[800], fontSize: 13),
        ),

        // Join Panel
        AnimatedBuilder(
          animation: _joinPanelCtrl,
          builder: (_, child) {
            if (!_showJoin && _joinPanelCtrl.isDismissed) {
              return const SizedBox.shrink();
            }
            return FadeTransition(
              opacity: _joinOpacity,
              child: SlideTransition(position: _joinSlide, child: child),
            );
          },
          child: Container(
            margin: const EdgeInsets.only(top: 16),
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [Color(0xFFEF4444), Colors.white],
              ),
              borderRadius: BorderRadius.circular(16),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withOpacity(0.20),
                  blurRadius: 5,
                  offset: const Offset(0, 4),
                ),
              ],
            ),
            child: Column(
              children: [
                TextField(
                  controller: _roomCodeCtrl,
                  enabled: !_isLoading,
                  textCapitalization: TextCapitalization.characters,
                  onTap: () {
                    Future.delayed(const Duration(milliseconds: 300), () {
                      if (_scrollCtrl.hasClients) {
                        _scrollCtrl.animateTo(
                          _scrollCtrl.position.maxScrollExtent,
                          duration: const Duration(milliseconds: 300),
                          curve: Curves.easeOut,
                        );
                      }
                    });
                  },
                  onSubmitted: (_) => _goJoin(),
                  style: const TextStyle(color: Colors.black),
                  decoration: InputDecoration(
                    hintText: 'Masukkan kode room...',
                    hintStyle: const TextStyle(color: Color(0xFF6B7280)),
                    filled: true,
                    fillColor: Colors.white,
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 12,
                    ),
                    suffixIcon: const Icon(
                      Icons.vpn_key_outlined,
                      color: Color(0xFF6B7280),
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: BorderSide(
                        color: Colors.black.withOpacity(0.30),
                        width: 2,
                      ),
                    ),
                    focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: const BorderSide(
                        color: Colors.black,
                        width: 2,
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton(
                    onPressed: _isLoading ? null : _goJoin,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFFFF0000),
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                      elevation: 0,
                    ),
                    child: const Text(
                      'Gabung Sekarang',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildErrorToast(BuildContext context) {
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
  final String? status;
  const _LoadingOverlay({this.status});

  @override
  State<_LoadingOverlay> createState() => _LoadingOverlayState();
}

class _LoadingOverlayState extends State<_LoadingOverlay>
    with SingleTickerProviderStateMixin {
  late AnimationController _ctrl;
  late Animation<double> _scale;
  late Animation<double> _fade;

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
                    widget.status ?? 'Menghubungkan ke Server...',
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
