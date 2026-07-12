import 'dart:async';
import 'package:flutter/material.dart';
import 'package:google_mobile_ads/google_mobile_ads.dart';
import '../services/ad_service.dart';

class InterstitialAdWidget {
  InterstitialAdWidget._();
  static final InterstitialAdWidget instance = InterstitialAdWidget._();

  InterstitialAd? _ad;
  bool _isReady = false;
  bool _isFirstShow = true;
  Timer? _countdownTimer;
  Timer? _reloadTimer;
  int _secondsRemaining = 0;

  static const Duration _interval = Duration(minutes: 5);

  /// Panggil saat FinalScoreScreen dibuka
  void init() {
    _isFirstShow = true;
    _loadAd();
  }

  void _loadAd() {
    InterstitialAd.load(
      adUnitId: AdService.instance.interstitialAdUnitId,
      request: const AdRequest(),
      adLoadCallback: InterstitialAdLoadCallback(
        onAdLoaded: (ad) {
          _ad = ad;
          _isReady = true;
          debugPrint('✅ InterstitialAd loaded');
        },
        onAdFailedToLoad: (error) {
          _isReady = false;
          debugPrint('❌ InterstitialAd failed: $error');
        },
      ),
    );
  }

  /// Tampilkan iklan + jalankan callback setelah iklan selesai/skip
  void showAd({
    required VoidCallback onAfterAd,
    required void Function(int seconds) onCountdownTick,
  }) {
    if (!_isReady || _ad == null) {
      onAfterAd();
      return;
    }

    _ad!.fullScreenContentCallback = FullScreenContentCallback(
      onAdDismissedFullScreenContent: (ad) {
        ad.dispose();
        _ad = null;
        _isReady = false;
        onAfterAd();
        _startIntervalTimer(onCountdownTick: onCountdownTick);
      },
      onAdFailedToShowFullScreenContent: (ad, error) {
        ad.dispose();
        _ad = null;
        _isReady = false;
        onAfterAd();
        _startIntervalTimer(onCountdownTick: onCountdownTick);
      },
      onAdShowedFullScreenContent: (_) {
        debugPrint('✅ InterstitialAd shown');
      },
    );

    _isFirstShow = false;
    _ad!.show();
  }

  void _startIntervalTimer({required void Function(int seconds) onCountdownTick}) {
    _countdownTimer?.cancel();
    _reloadTimer?.cancel();
    _secondsRemaining = _interval.inSeconds;

    // Countdown UI tiap detik
    _countdownTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (_secondsRemaining > 0) {
        _secondsRemaining--;
        onCountdownTick(_secondsRemaining);
      } else {
        _countdownTimer?.cancel();
      }
    });

    // Reload iklan setelah 2 menit
    _reloadTimer = Timer(_interval, () {
      _loadAd();
    });
  }

  int get secondsRemaining => _secondsRemaining;

  void dispose() {
    _countdownTimer?.cancel();
    _reloadTimer?.cancel();
    _ad?.dispose();
    _ad = null;
    _isReady = false;
  }
}