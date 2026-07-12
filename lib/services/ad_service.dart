import 'package:flutter/foundation.dart';
import 'package:google_mobile_ads/google_mobile_ads.dart';

class AdService {
  AdService._();
  static final AdService instance = AdService._();

  static const String _bannerCreateRoomAdUnitId =
      'ca-app-pub-2408166027765645/9133825967'; // ← ID banner Create Room (sudah ada)

  static const String _bannerJoinRoomAdUnitId =
      'ca-app-pub-2408166027765645/2487727803'; // ← ganti dengan ID banner Join Room yang baru

  static const String _nativeAdUnitId =
      'ca-app-pub-2408166027765645/9864910559';

    static const String _interstitialAdUnitId =
      'ca-app-pub-2408166027765645/1934028185';

  String get bannerCreateRoomAdUnitId => _bannerCreateRoomAdUnitId;
  String get bannerJoinRoomAdUnitId => _bannerJoinRoomAdUnitId;
  String get nativeAdUnitId => _nativeAdUnitId;
  String get interstitialAdUnitId => _interstitialAdUnitId;

  Future<void> initialize() async {
    await MobileAds.instance.initialize();
    debugPrint('✅ AdService initialized');
  }

  BannerAd createBannerAd({
    required BannerAdListener listener,
    required String adUnitId, 
    AdSize size = AdSize.banner,
  }) {
    return BannerAd(
      adUnitId: adUnitId,
      size: size,
      request: const AdRequest(),
      listener: listener,
    );
  }
}