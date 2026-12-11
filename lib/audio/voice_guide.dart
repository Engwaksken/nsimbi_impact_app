import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_tts/flutter_tts.dart';
import 'package:path_provider/path_provider.dart';

import '../l10n/l10n.dart';
import 'prompts.dart';

/// Reads text aloud with the phone's own text-to-speech voice.
abstract class TextSpeaker {
  /// Whether the phone has a voice for [language].
  Future<bool> hasVoice(AppLanguage language);

  /// Stops anything being said and says [text] in [language]'s voice.
  Future<void> speak(String text, AppLanguage language);

  Future<void> stop();
}

/// The phone's text-to-speech engine, with a woman's voice where the phone
/// has one. Luganda has no voice on phones yet, so the guide speaks English
/// for it (VoiceGuide.say).
class DeviceSpeaker implements TextSpeaker {
  final _tts = FlutterTts();
  final _voices = <AppLanguage, Map<String, String>?>{};
  List<Map<String, String>>? _all;

  Future<List<Map<String, String>>> _allVoices() async {
    if (_all != null) return _all!;
    try {
      final raw = await _tts.getVoices;
      _all = [
        if (raw is List)
          for (final v in raw)
            if (v is Map) {for (final e in v.entries) '${e.key}': '${e.value}'},
      ];
    } catch (_) {
      _all = const [];
    }
    return _all!;
  }

  Future<Map<String, String>?> _voice(AppLanguage language) async {
    if (_voices.containsKey(language)) return _voices[language];
    return _voices[language] = pickVoice(await _allVoices(), language);
  }

  @override
  Future<bool> hasVoice(AppLanguage language) async => await _voice(language) != null;

  @override
  Future<void> speak(String text, AppLanguage language) async {
    try {
      await _tts.stop();
      final voice = await _voice(language);
      if (voice != null) {
        await _tts.setVoice({'name': voice['name']!, 'locale': voice['locale']!});
      } else {
        // The voice list was not available: let the engine pick for the language.
        await _tts.setLanguage(voiceLocales[language]!.first);
      }
      await _tts.setSpeechRate(0.45); // a little slower than normal, for clarity
      await _tts.speak(text);
    } catch (_) {
      // Nothing is said; the screen still works.
    }
  }

  @override
  Future<void> stop() async {
    try {
      await _tts.stop();
    } catch (_) {}
  }
}

/// No sound (tests, and anything built without a speaker).
class SilentSpeaker implements TextSpeaker {
  @override
  Future<bool> hasVoice(AppLanguage language) async => language == AppLanguage.en;
  @override
  Future<void> speak(String text, AppLanguage language) async {}
  @override
  Future<void> stop() async {}
}

/// Locales to look for, best first.
const voiceLocales = <AppLanguage, List<String>>{
  AppLanguage.en: ['en-US', 'en-GB', 'en-AU', 'en-IN', 'en'],
  AppLanguage.sw: ['sw-KE', 'sw-TZ', 'sw'],
  AppLanguage.lg: ['lg-UG', 'lg'],
};

// Google text-to-speech voice codes (as in "en-us-x-sfg-local"): women, men.
const _femaleCodes = {'sfg', 'iob', 'iog', 'tpc', 'tpf', 'gba', 'gbc', 'gbg', 'afh', 'aua', 'auc', 'ena', 'enc', 'ahp'};
const _maleCodes = {'iol', 'iom', 'tpd', 'gbb', 'gbd', 'rjs', 'aub', 'aud', 'end', 'ene'};

/// The voice to use for [language] from the phone's voice list (each with
/// "name" and "locale", and "gender" on iPhones), or null when there is
/// none. Prefers a woman's voice, then the earlier locale in [voiceLocales],
/// then one that works offline.
@visibleForTesting
Map<String, String>? pickVoice(List<Map<String, String>> voices, AppLanguage language) {
  final locales = [for (final l in voiceLocales[language]!) l.toLowerCase()];
  int? localeRank(String locale) {
    final l = locale.toLowerCase().replaceAll('_', '-');
    for (var i = 0; i < locales.length; i++) {
      if (l == locales[i] || l.startsWith('${locales[i]}-')) return i;
    }
    return null;
  }

  int gender(Map<String, String> v) {
    final g = (v['gender'] ?? '').toLowerCase();
    if (g.contains('female')) return 1;
    if (g.contains('male')) return -1;
    final name = (v['name'] ?? '').toLowerCase();
    if (name.contains('female')) return 1;
    if (RegExp(r'(^|[^e])male').hasMatch(name)) return -1;
    final code = RegExp(r'-x-([a-z]{3})').firstMatch(name)?.group(1);
    if (_femaleCodes.contains(code)) return 1;
    if (_maleCodes.contains(code)) return -1;
    return 0;
  }

  Map<String, String>? best;
  var bestScore = const <int>[];
  for (final v in voices) {
    if (v['name'] == null || v['locale'] == null) continue;
    if ((v['features'] ?? '').contains('notInstalled')) continue;
    final rank = localeRank(v['locale']!);
    if (rank == null) continue;
    final score = [gender(v), -rank, v['network_required'] == '1' ? 0 : 1];
    if (best == null || _compare(score, bestScore) > 0) {
      best = v;
      bestScore = score;
    }
  }
  return best;
}

int _compare(List<int> a, List<int> b) {
  for (var i = 0; i < a.length; i++) {
    if (a[i] != b[i]) return a[i].compareTo(b[i]);
  }
  return 0;
}

/// Remembers whether the voice guide is on.
abstract class SpeakerStore {
  Future<bool> read();
  Future<void> write(bool on);
}

class FileSpeakerStore implements SpeakerStore {
  Future<File> _file() async {
    final dir = await getApplicationSupportDirectory();
    return File('${dir.path}${Platform.pathSeparator}speaker.txt');
  }

  @override
  Future<bool> read() async {
    try {
      final f = await _file();
      return await f.exists() && (await f.readAsString()).trim() == '1';
    } catch (_) {
      return false;
    }
  }

  @override
  Future<void> write(bool on) async {
    try {
      await (await _file()).writeAsString(on ? '1' : '0', flush: true);
    } catch (_) {}
  }
}

/// What was said, for tests and debugging.
class SpokenLine {
  const SpokenLine(this.text, this.language);
  final String text;
  final AppLanguage language;
  @override
  String toString() => '${language.name}: $text';
}

/// Spoken help: off until the person turns the speaker on, then each screen
/// and field says what it is for, read aloud by the phone's voice in the
/// chosen language. The choice is remembered on the phone.
class VoiceGuide extends ChangeNotifier {
  VoiceGuide(this._speaker, [this._store]);
  final TextSpeaker _speaker;
  final SpeakerStore? _store;

  bool on = false;

  /// What was said, newest last.
  final List<SpokenLine> said = [];

  Future<void> load() async {
    on = await _store?.read() ?? false;
    notifyListeners();
  }

  /// Turns the guide on or off. When turned on, [intro] is said, so the
  /// person hears straight away what the screen is for.
  Future<void> toggle({String? intro}) async {
    on = !on;
    notifyListeners();
    await _store?.write(on);
    if (on && intro != null) {
      await prompt(intro);
    } else if (!on) {
      await _speaker.stop();
    }
  }

  /// Says the prompt for [key] (see spokenPrompts) when the guide is on.
  Future<void> prompt(String key, {AppLanguage? language}) async {
    final english = spokenPrompts[key];
    if (english == null) return;
    await say(english, language: language);
  }

  /// Says [english] when the guide is on: its translation in that language's
  /// voice when both exist, otherwise the English in an English voice.
  Future<void> say(String english, {AppLanguage? language}) async {
    if (!on) return;
    final lang = language ?? currentLanguage;
    var line = SpokenLine(english, AppLanguage.en);
    if (lang != AppLanguage.en) {
      final translated = translationIn(lang, english);
      if (translated != null && await _speaker.hasVoice(lang)) line = SpokenLine(translated, lang);
    }
    said.add(line);
    await _speaker.speak(line.text, line.language);
  }
}
