import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_tts/flutter_tts.dart';

/// Text to speech by the phone's own voices, a little slower than usual.
class Mouth {
  // Made on the first tap: starting the voices takes the phone a moment.
  late final _tts = FlutterTts();
  Future<void>? _ready;
  ValueChanged<String>? _over;

  Future<void> _prepare() async {
    if (defaultTargetPlatform == TargetPlatform.android) {
      // Some phones come with voices of their own in a few languages only.
      const google = 'com.google.android.tts';
      final engines = await _tts.getEngines;
      if (engines is List && engines.contains(google)) {
        await _tts.setEngine(google).timeout(const Duration(seconds: 5));
      }
    } else if (defaultTargetPlatform == TargetPlatform.iOS) {
      // Also with the ringer off: they asked to hear it.
      await _tts.setIosAudioCategory(IosTextToSpeechAudioCategory.playback, [
        IosTextToSpeechAudioCategoryOptions.duckOthers,
      ]);
    }
    await _tts.setSpeechRate(0.4);
    await _tts.awaitSpeakCompletion(true);
    _tts.setErrorHandler((_) => _finish(_failed));
  }

  static const _failed =
      'Your phone could not say it. Check your connection and try again.';

  /// Says [words] with the first of [tags] the phone has a voice for. Whoever
  /// was speaking stops. [onOver] comes once, with '' or what went wrong.
  Future<void> say(
    String words, {
    required String language,
    required List<String> tags,
    required ValueChanged<String> onOver,
  }) async {
    _finish('');
    _over = onOver;
    try {
      await (_ready ??= _prepare());
      String? voice;
      for (final tag in tags) {
        if (await _tts.isLanguageAvailable(tag) == true) {
          voice = tag;
          break;
        }
      }
      if (_over != onOver) return;
      if (voice == null) {
        return _finish(
          'Your phone has no $language voice. You can add one in its settings, under text-to-speech.',
        );
      }
      await _tts.stop();
      await _tts.setLanguage(voice);
      if (_over != onOver) return;
      final said = await _tts.speak(words).timeout(const Duration(seconds: 15));
      if (_over == onOver) _finish(said == 1 ? '' : _failed);
    } catch (_) {
      _ready = null;
      if (_over == onOver) _finish(_failed);
    }
  }

  Future<void> stop() async {
    _finish('');
    if (_ready != null) await _tts.stop();
  }

  void _finish(String problem) {
    final over = _over;
    _over = null;
    over?.call(problem);
  }
}

final mouthProvider = Provider<Mouth>((ref) => Mouth());
