import 'dart:async';
import 'package:flutter/material.dart';
import 'package:google_mobile_ads/google_mobile_ads.dart';
import '../services/ad_service.dart';

class BannerAdWidget extends StatefulWidget {
  final String adUnitId;
  final bool showImmediately;

  const BannerAdWidget({
    super.key,
    required this.adUnitId,
    this.showImmediately = true,
  });

  @override
  State<BannerAdWidget> createState() => _BannerAdWidgetState();
}

class _BannerAdWidgetState extends State<BannerAdWidget> {
  BannerAd? _bannerAd;
  bool _isReady = false;
  bool _isDismissed = false;
  bool _shouldShow = false;
  Timer? _periodicTimer;

  static const Duration _interval = Duration(minutes: 1);

  @override
  void initState() {
    super.initState();

    if (widget.showImmediately) {
      _shouldShow = true;
    }

    _loadAd();

    _periodicTimer = Timer.periodic(_interval, (_) {
      if (!mounted) return;
      setState(() {
        _isReady = false;
        _isDismissed = false;  
        _shouldShow = true;
      });
      _loadAd();             
    });
  }

  void _loadAd() {
    _bannerAd?.dispose();
    final ad = AdService.instance.createBannerAd(
      adUnitId: widget.adUnitId,
      listener: BannerAdListener(
        onAdLoaded: (_) {
          if (mounted) setState(() => _isReady = true);
          debugPrint('✅ BannerAd loaded');
        },
        onAdFailedToLoad: (ad, error) {
          debugPrint('❌ BannerAd failed: $error');
          ad.dispose();
        },
      ),
    );
    ad.load();
    _bannerAd = ad;
  }

  void _onDismiss() {
    setState(() => _isDismissed = true);
  }

  @override
  void dispose() {
    _periodicTimer?.cancel();
    _bannerAd?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!_isReady || _bannerAd == null || _isDismissed || !_shouldShow) {
      return const SizedBox.shrink();
    }

    final adHeight = _bannerAd!.size.height.toDouble();
    final bottomPadding = MediaQuery.of(context).padding.bottom;

    return Padding(
      padding: EdgeInsets.fromLTRB(16, 0, 16, bottomPadding + 12),
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Container(
            width: double.infinity,
            height: adHeight,
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(16),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withOpacity(0.18),
                  blurRadius: 16,
                  spreadRadius: 1,
                  offset: const Offset(0, 4),
                ),
              ],
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(16),
              child: ColoredBox(
                color: Colors.white,
                child: AdWidget(ad: _bannerAd!),
              ),
            ),
          ),
          Positioned(
            top: -8,
            right: -8,
            child: GestureDetector(
              onTap: _onDismiss,
              child: Container(
                width: 22,
                height: 22,
                decoration: BoxDecoration(
                  color: const Color(0xFF374151),
                  shape: BoxShape.circle,
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withOpacity(0.25),
                      blurRadius: 4,
                      offset: const Offset(0, 1),
                    ),
                  ],
                ),
                child: const Icon(Icons.close, size: 13, color: Colors.white),
              ),
            ),
          ),
        ],
      ),
    );
  }
}