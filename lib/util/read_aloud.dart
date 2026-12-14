import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_tts/flutter_tts.dart';

/// Which word is being spoken: [part] is the index in the list passed to
/// [ReadAloud.speak]; [start] and [end] are character offsets in that part.
@immutable
class ReadAloudPosition {
  final Object id;
  final int part;
  final int start;
  final int end;

  const ReadAloudPosition(this.id, this.part, [this.start = 0, this.end = 0]);
}

/// The phone's text-to-speech engine. Replaced by a fake in tests.
abstract class SpeechEngine {
  /// Calls [onWord] with the start and end of each word as it is spoken.
  Future<void> setUp(void Function(int start, int end) onWord);

  /// Completes when [text] has been spoken or stopped. False if it failed.
  Future<bool> speak(String text);

  Future<void> stop();
}

class PhoneSpeechEngine implements SpeechEngine {
  final _tts = FlutterTts();

  @override
  Future<void> setUp(void Function(int start, int end) onWord) async {
    await _tts.awaitSpeakCompletion(true);
    if (defaultTargetPlatform == TargetPlatform.iOS) {
      // Speak even when the phone's silent switch is on.
      await _tts.setSharedInstance(true);
      await _tts.setIosAudioCategory(IosTextToSpeechAudioCategory.playback, [
        IosTextToSpeechAudioCategoryOptions.defaultToSpeaker,
      ]);
    }
    await _tts.setLanguage('en-US');
    final voice = ReadAloud.bestVoice(await _tts.getVoices);
    if (voice != null) await _tts.setVoice(voice);
    // A little slower and warmer than normal, which is easier for kids.
    await _tts.setSpeechRate(0.42);
    await _tts.setPitch(1.05);
    _tts.setProgressHandler((_, start, end, _) => onWord(start, end));
  }

  @override
  Future<bool> speak(String text) async => (await _tts.speak(text)) == 1;

  @override
  Future<void> stop() => _tts.stop();
}

/// Reads text aloud with the phone's own voice: free, offline, and private.
class ReadAloud {
  ReadAloud._();

  static final instance = ReadAloud._();

  static SpeechEngine _engine = PhoneSpeechEngine();
  static SpeechEngine get engine => _engine;

  /// Replaces the phone's voice, for tests.
  static set engine(SpeechEngine value) {
    _engine = value;
    instance._ready = null;
  }

  /// What is being read now, or null when quiet.
  final position = ValueNotifier<ReadAloudPosition?>(null);

  Future<void>? _ready;
  int _run = 0;

  Future<void> _setUp() => _ready ??= engine.setUp((start, end) {
    final now = position.value;
    if (now != null) {
      position.value = ReadAloudPosition(now.id, now.part, start, end);
    }
  });

  bool isReading(Object id) => position.value?.id == id;

  /// Reads [parts] one after another. Stops anything already being read.
  /// Returns false if the phone could not speak.
  Future<bool> speak(Object id, List<String> parts) async {
    await stop();
    final run = _run;
    try {
      await _setUp();
      for (var i = 0; i < parts.length; i++) {
        if (run != _run) return true;
        final text = parts[i].trim();
        if (text.isEmpty) continue;
        position.value = ReadAloudPosition(id, i);
        if (!await engine.speak(text)) {
          if (run == _run) position.value = null;
          return false;
        }
      }
    } catch (_) {
      _ready = null; // Try setting up again next time.
      if (run == _run) position.value = null;
      return false;
    }
    if (run == _run) position.value = null;
    return true;
  }

  Future<void> stop() async {
    _run++;
    if (position.value == null) return;
    position.value = null;
    try {
      await engine.stop();
    } catch (_) {
      // Nothing is playing.
    }
  }

  /// Stops only if [id] is the one being read, for example when its page
  /// closes.
  void stopIfReading(Object id) {
    if (isReading(id)) unawaited(stop());
  }

  /// Picks the most natural-sounding US English voice on the phone that
  /// works offline, or null to keep the phone's default.
  static Map<String, String>? bestVoice(dynamic voices) {
    if (voices is! List) return null;
    Map<String, String>? best;
    var bestScore = 0;
    for (final voice in voices) {
      if (voice is! Map) continue;
      final name = '${voice['name'] ?? ''}';
      final locale = '${voice['locale'] ?? ''}'.replaceAll('_', '-');
      if (name.isEmpty || locale.toLowerCase() != 'en-us') continue;
      final lower = name.toLowerCase();
      final quality = '${voice['quality'] ?? ''}'.toLowerCase();
      // Online-only voices go silent without internet.
      if ('${voice['network_required']}' == '1' ||
          '${voice['network_required']}' == 'true' ||
          lower.contains('network')) {
        continue;
      }
      var score = 1;
      if (quality.contains('premium')) {
        score = 5;
      } else if (quality.contains('enhanced') || quality == 'very high') {
        score = 4;
      } else if (quality == 'high') {
        score = 3;
      }
      // Apple's novelty voices are hard to understand.
      if (lower.contains('eloquence') ||
          RegExp(
            r'bubbles|bells|boing|cellos|organ|whisper|zarvox|trinoids|albert|bad news|good news|jester|superstar|wobble',
          ).hasMatch(lower)) {
        continue;
      }
      if (score > bestScore) {
        bestScore = score;
        best = {'name': name, 'locale': '${voice['locale']}'};
      }
    }
    // Only change the voice when it is better than an ordinary one.
    return bestScore > 1 ? best : null;
  }
}
