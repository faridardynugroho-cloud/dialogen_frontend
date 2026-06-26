import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:just_audio/just_audio.dart';

class AudioService with WidgetsBindingObserver {
  AudioService._() {
    WidgetsBinding.instance.addObserver(this);
  }

  static final AudioService instance = AudioService._();

  final AudioPlayer _bgPlayer = AudioPlayer();
  final AudioPlayer _sfxPlayer = AudioPlayer();
  final AudioPlayer _clickPlayer = AudioPlayer();

  bool _appInForeground = true;
  bool _wasPlaying = false;

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.hidden ||
        state == AppLifecycleState.detached) {
      _appInForeground = false;
      _pauseAll();
    } else if (state == AppLifecycleState.resumed) {
      _appInForeground = true;
      if (_wasPlaying) {
        _bgPlayer.play();
        _wasPlaying = false;
      }
    }
  }

  void _pauseAll() {
    if (_bgPlayer.playing) {
      _wasPlaying = true;
    }
    _bgPlayer.pause();
    _sfxPlayer.pause();
    _clickPlayer.pause();
  }

  Future<void> playMenuMusic() async {
    try {
      await _bgPlayer.stop();
      await _bgPlayer.setVolume(1.0);
      await _bgPlayer.setAsset('assets/audio/backsound game.mp3');
      await _bgPlayer.setLoopMode(LoopMode.one);
      if (_appInForeground) await _bgPlayer.play();
    } catch (e) {
      debugPrint('❌ playMenuMusic error: $e');
    }
  }

  Future<void> playLobbyMusic() async {
    try {
      if (_bgPlayer.playing) {
        await _bgPlayer.setVolume(0.35);
        return;
      }
      await _bgPlayer.setVolume(0.35);
      await _bgPlayer.setAsset('assets/audio/backsound game.mp3');
      await _bgPlayer.setLoopMode(LoopMode.one);
      if (_appInForeground) await _bgPlayer.play();
    } catch (e) {
      debugPrint('❌ playLobbyMusic error: $e');
    }
  }

  Future<void> playGameMusic() async {
    try {
      await _bgPlayer.stop();
      await _bgPlayer.setVolume(1.0);
      await _bgPlayer.setAsset('assets/audio/sound playing game.mp3');
      await _bgPlayer.setLoopMode(LoopMode.one);
      if (_appInForeground) await _bgPlayer.play();
    } catch (e) {
      debugPrint('❌ playGameMusic error: $e');
    }
  }

  /// KLIK BUTTON
  Future<void> playButtonClick1() async {
    if (!_appInForeground) return;
    try {
      await _clickPlayer.stop();
      await _clickPlayer.setAsset('assets/audio/klik button1.mp3');
      await _clickPlayer.play();
    } catch (e) {
      debugPrint('❌ playButtonClick error: $e');
    }
  }

  Future<void> playButtonClick2() async {
    if (!_appInForeground) return;
    try {
      await _clickPlayer.stop();
      await _clickPlayer.setAsset('assets/audio/klik button2.mp3');
      await _clickPlayer.play();
    } catch (e) {
      debugPrint('❌ playButtonClick error: $e');
    }
  }

  Future<void> pointCorrectSound() async {
    if (!_appInForeground) return;
    try {
      await _sfxPlayer.stop();
      await _sfxPlayer.setAsset('assets/audio/poin correct answer.mp3');
      await _sfxPlayer.play();
    } catch (e) {
      debugPrint('❌ pointCorrectSound error: $e');
    }
  }

  Future<void> pointIncorrectSound() async {
    if (!_appInForeground) return;
    try {
      await _sfxPlayer.stop();
      await _sfxPlayer.setAsset('assets/audio/poin incorrect answer.mp3');
      await _sfxPlayer.play();
    } catch (e) {
      debugPrint('❌ pointIncorrectSound error: $e');
    }
  }

  Future<void> pauseGameMusic() async {
    await _bgPlayer.pause();
  }

  Future<void> resumeGameMusic() async {
    if (!_appInForeground) return;
    await _bgPlayer.play();
  }

  Future<void> stopMusic() async {
    await _bgPlayer.stop();
  }

  Future<void> pauseMenuMusic() async {
    await _bgPlayer.pause();
  }

  Future<void> resumeMenuMusic() async {
    if (!_appInForeground) return;
    await _bgPlayer.play();
  }

  Future<void> correctSound() async {
    if (!_appInForeground) return;
    await pauseGameMusic();
    await _sfxPlayer.stop();
    await _sfxPlayer.setAsset('assets/audio/sound answer correct.mp3');
    await _sfxPlayer.play();
  }

  Future<void> wrongSound() async {
    if (!_appInForeground) return;
    await pauseGameMusic();
    await _sfxPlayer.stop();
    await _sfxPlayer.setAsset('assets/audio/sound answer incorrect.mp3');
    await _sfxPlayer.play();
  }

  Future<void> timeSound() async {
    if (!_appInForeground) return;
    await _bgPlayer.setVolume(0.3);
    await _sfxPlayer.setAsset('assets/audio/sound time game.mp3');
    await _sfxPlayer.play();
    _sfxPlayer.playerStateStream.listen((state) {
      if (state.processingState == ProcessingState.completed) {
        _bgPlayer.setVolume(1.0);
      }
    });
  }

  Future<void> rankingUp() async {
    if (!_appInForeground) return;
    await _sfxPlayer.stop();
    await _sfxPlayer.setAsset('assets/audio/sound rangking up.mp3');
    await _sfxPlayer.play();
  }

  Future<void> rankingDown() async {
    if (!_appInForeground) return;
    await _sfxPlayer.stop();
    await _sfxPlayer.setAsset('assets/audio/sound rangking down.mp3');
    await _sfxPlayer.play();
  }

  Future<void> scoreSound() async {
    if (!_appInForeground) return;
    await _sfxPlayer.stop();
    await _sfxPlayer.setAsset('assets/audio/sound calculation score.mp3');
    await _sfxPlayer.play();
  }

  Future<void> gameOverSound() async {
    if (!_appInForeground) return;
    try {
      await _sfxPlayer.stop();
      await _sfxPlayer.setAsset('assets/audio/sound game over.mp3');
      await _sfxPlayer.play();
    } catch (e) {
      debugPrint('❌ gameOverSound error: $e');
    }
  }

  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _bgPlayer.dispose();
    _sfxPlayer.dispose();
    _clickPlayer.dispose();
  }
}
