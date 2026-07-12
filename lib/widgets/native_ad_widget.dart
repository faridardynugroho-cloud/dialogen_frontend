import 'dart:async';
import 'package:flutter/material.dart';
import 'package:google_mobile_ads/google_mobile_ads.dart';
import '../services/ad_service.dart';

class NativeAdWidget extends StatefulWidget {
  final bool showImmediately;

  const NativeAdWidget({
    super.key,
    this.showImmediately = false,
  });

  @override
  State<NativeAdWidget> createState() => _NativeAdWidgetState();
}

class _NativeAdWidgetState extends State<NativeAdWidget> {
  NativeAd? _nativeAd;
  bool _isReady = false;
  bool _isDismissed = false;
  bool _shouldShow = false;
  Timer? _periodicTimer;

  static const Duration _interval = Duration(minutes: 2);

  @override
  void initState() {
    super.initState();

    if (widget.showImmediately) {
      _shouldShow = true;
    }

    _loadAd();

    // Timer jalan terus setiap 2 menit, tidak peduli user dismiss atau tidak
    _periodicTimer = Timer.periodic(_interval, (_) {
      if (!mounted) return;
      setState(() {
        _isReady = false;
        _isDismissed = false;  // reset dismiss agar iklan muncul lagi
        _shouldShow = true;
      });
      _loadAd();              // load iklan baru
    });
  }

  void _loadAd() {
    _nativeAd?.dispose();
    final ad = NativeAd(
      adUnitId: AdService.instance.nativeAdUnitId,
      listener: NativeAdListener(
        onAdLoaded: (_) {
          if (mounted) setState(() => _isReady = true);
          debugPrint('✅ NativeAd loaded');
        },
        onAdFailedToLoad: (ad, error) {
          debugPrint('❌ NativeAd failed: $error');
          ad.dispose();
        },
      ),
      request: const AdRequest(),
      nativeTemplateStyle: NativeTemplateStyle(
        templateType: TemplateType.medium,
        mainBackgroundColor: Colors.white,
        cornerRadius: 16,
        callToActionTextStyle: NativeTemplateTextStyle(
          textColor: Colors.white,
          backgroundColor: const Color(0xFF201658),
          style: NativeTemplateFontStyle.bold,
          size: 14,
        ),
        primaryTextStyle: NativeTemplateTextStyle(
          textColor: Colors.black,
          backgroundColor: Colors.white,
          style: NativeTemplateFontStyle.bold,
          size: 14,
        ),
        secondaryTextStyle: NativeTemplateTextStyle(
          textColor: const Color(0xFF6B7280),
          backgroundColor: Colors.white,
          style: NativeTemplateFontStyle.normal,
          size: 12,
        ),
        tertiaryTextStyle: NativeTemplateTextStyle(
          textColor: const Color(0xFF6B7280),
          backgroundColor: Colors.white,
          style: NativeTemplateFontStyle.normal,
          size: 12,
        ),
      ),
    )..load();
    _nativeAd = ad;
  }

  void _onDismiss() {
    // Hanya sembunyikan tampilan, timer tetap jalan
    setState(() => _isDismissed = true);
  }

  @override
  void dispose() {
    _periodicTimer?.cancel();
    _nativeAd?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!_isReady || _nativeAd == null || _isDismissed || !_shouldShow) {
      return const SizedBox.shrink();
    }

    return Positioned.fill(
      child: Stack(
        children: [
          Positioned.fill(
            child: GestureDetector(
              onTap: _onDismiss,
              child: Container(
                color: Colors.black.withOpacity(0.45),
              ),
            ),
          ),
          Center(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 24),
              child: Stack(
                clipBehavior: Clip.none,
                children: [
                  Container(
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(16),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withOpacity(0.25),
                          blurRadius: 24,
                          spreadRadius: 2,
                          offset: const Offset(0, 8),
                        ),
                      ],
                    ),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(16),
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(
                          minHeight: 80,
                          maxHeight: 280,
                        ),
                        child: AdWidget(ad: _nativeAd!),
                      ),
                    ),
                  ),
                  Positioned(
                    top: -10,
                    right: -10,
                    child: GestureDetector(
                      onTap: _onDismiss,
                      child: Container(
                        width: 24,
                        height: 24,
                        decoration: BoxDecoration(
                          color: const Color(0xFF374151),
                          shape: BoxShape.circle,
                          boxShadow: [
                            BoxShadow(
                              color: Colors.black.withOpacity(0.30),
                              blurRadius: 6,
                              offset: const Offset(0, 2),
                            ),
                          ],
                        ),
                        child: const Icon(
                          Icons.close,
                          size: 14,
                          color: Colors.white,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}