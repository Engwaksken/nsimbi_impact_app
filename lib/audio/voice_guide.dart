import 'dart:async';
import 'dart:io';

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_tts/flutter_tts.dart';
import 'package:path_provider/path_provider.dart';

import '../l10n/l10n.dart';
import 'luganda_clips.dart';
import 'online_recordings.dart';
import 'prompts.dart';
import 'recordings.dart';

/// Reads text aloud with the phone's own text-to-speech voice.
abstract class TextSpeaker {
  /// Whether the phone has a voice for [language], or can download one.
  Future<bool> hasVoice(AppLanguage language);

  /// Stops anything being said and says [text] in [language]'s voice.
  /// [english] is said instead if that voice cannot be used. False when the
  /// phone could not speak.
  Future<bool> speak(String text, AppLanguage language, {String? english});

  /// Stops anything being said and plays a recording from assets/audio.
  Future<bool> playClip(String file);

  /// Stops anything being said and plays a recording kept on the phone.
  Future<bool> playFile(String path);

  Future<void> stop();
}

/// The phone's text-to-speech engine, with a woman's voice where the phone
/// has one, and the recordings. Android lists the Swahili voice before it is
/// on the phone; asking for it downloads it, after which it works offline.
class DeviceSpeaker implements TextSpeaker {
  DeviceSpeaker() {
    // A chosen voice can fail while speaking: not downloaded yet, or it needs
    // internet.
    _tts.setErrorHandler((_) => _failed());
  }

  final _tts = FlutterTts();
  final _voices = <AppLanguage, Map<String, String>?>{};
  List<Map<String, String>>? _all;

  /// Made when first needed: most people never play a recording.
  AudioPlayer? _player;

  /// What to do if the voice fails: try again (the download takes a few
  /// seconds), then say the English with the phone's own default voice.
  ({String text, AppLanguage language, String english, int triesLeft})? _retry;

  /// Counts requests, so a slow one does not talk over a newer one.
  int _latest = 0;
  bool _iosReady = false;

  /// The speech engine can fail to start and then never answer, so calls are
  /// not waited for without end. Slow phones need over 10 seconds to start it
  /// after the app opens; once it has answered, it is quick.
  bool _started = false;
  Duration get _patience => Duration(seconds: _started ? 6 : 40);

  Future<void> _failed() async {
    final r = _retry;
    _retry = null;
    if (r == null) return;
    final mine = _latest;
    try {
      if (r.triesLeft > 0) {
        await Future<void>.delayed(const Duration(seconds: 5));
        if (mine != _latest) return; // something else was said meanwhile
        await _say(r.text, r.language, r.english, r.triesLeft - 1);
      } else {
        await _tts.setLanguage('en-US').timeout(_patience);
        await _tts.speak(r.english).timeout(_patience);
      }
    } catch (_) {}
  }

  /// iPhones: speak even when the ring switch is on silent.
  Future<void> _prepareIos() async {
    if (_iosReady || !Platform.isIOS) return;
    _iosReady = true;
    await _tts.setSharedInstance(true);
    await _tts.setIosAudioCategory(IosTextToSpeechAudioCategory.playback, [IosTextToSpeechAudioCategoryOptions.duckOthers]);
  }

  Future<List<Map<String, String>>> _allVoices() async {
    if (_all != null) return _all!;
    try {
      final raw = await _tts.getVoices.timeout(_patience);
      final found = [
        if (raw is List)
          for (final v in raw)
            if (v is Map) {for (final e in v.entries) '${e.key}': '${e.value}'},
      ];
      // An empty list means the engine was not ready: ask again next time.
      if (found.isNotEmpty) _all = found;
      return found;
    } catch (_) {
      return const [];
    }
  }

  Future<Map<String, String>?> _voice(AppLanguage language) async {
    if (_voices.containsKey(language)) return _voices[language];
    final voice = pickVoice(await _allVoices(), language);
    // Not remembered while it is still to be downloaded: look again next time.
    if (_all != null && !_missing(voice)) _voices[language] = voice;
    return voice;
  }

  @override
  Future<bool> hasVoice(AppLanguage language) async => await _voice(language) != null;

  @override
  Future<bool> speak(String text, AppLanguage language, {String? english}) async {
    _latest++;
    _retry = null;
    await _player?.stop();
    return _say(text, language, english ?? text, 2);
  }

  Future<bool> _say(String text, AppLanguage language, String english, int triesLeft) async {
    final mine = _latest;
    bool replaced() => mine != _latest;
    try {
      await _prepareIos();
      await _tts.stop().timeout(_patience);
      _started = true;
      final voice = await _voice(language);
      if (replaced()) return true;
      final chosen = voice != null && await _tts.setVoice({'name': voice['name']!, 'locale': voice['locale']!}).timeout(_patience) == 1;
      // No voice list, or the voice is gone: let the engine pick for the language.
      if (!chosen) await _tts.setLanguage(voiceLocales[language]!.first).timeout(_patience);
      await _tts.setSpeechRate(0.45).timeout(_patience); // a little slower than normal, for clarity
      if (replaced()) return true;
      _retry = (text: text, language: language, english: english, triesLeft: _missing(voice) ? triesLeft : 0);
      return await _tts.speak(text).timeout(_patience) == 1;
    } catch (_) {
      return false; // the screen still works; the speaker button says so
    }
  }

  @override
  Future<bool> playClip(String file) => _play(AssetSource('audio/$file'));

  @override
  Future<bool> playFile(String path) => _play(DeviceFileSource(path, mimeType: 'audio/wav'));

  Future<bool> _play(Source sound) async {
    final mine = ++_latest;
    _retry = null;
    try {
      // A recording does not need the speech engine: do not wait for it to start.
      if (_started) await _tts.stop().timeout(_patience);
      final player = _player ??= AudioPlayer();
      await player.stop();
      if (mine != _latest) return true;
      await player.play(sound).timeout(_patience);
      return true;
    } catch (_) {
      return false;
    }
  }

  @override
  Future<void> stop() async {
    _latest++;
    _retry = null;
    try {
      await _player?.stop();
      await _tts.stop().timeout(_patience);
    } catch (_) {}
  }
}

/// No sound (tests, and anything built without a speaker).
class SilentSpeaker implements TextSpeaker {
  @override
  Future<bool> hasVoice(AppLanguage language) async => language == AppLanguage.en;
  @override
  Future<bool> speak(String text, AppLanguage language, {String? english}) async => true;
  @override
  Future<bool> playClip(String file) async => true;
  @override
  Future<bool> playFile(String path) async => true;
  @override
  Future<void> stop() async {}
}

bool _missing(Map<String, String>? voice) => (voice?['features'] ?? '').contains('notInstalled');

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
/// none. Prefers one already on the phone (asking for another downloads it),
/// then one that works offline (the others are silent without
/// internet), then a woman's voice, then the earlier locale in [voiceLocales].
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
    final rank = localeRank(v['locale']!);
    if (rank == null) continue;
    final score = [_missing(v) ? 0 : 1, v['network_required'] == '1' ? 0 : 1, gender(v), -rank];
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
  VoiceGuide(this._speaker, [this._store, this._recordings = recordings, this._online]);
  final TextSpeaker _speaker;
  final SpeakerStore? _store;
  final Map<AppLanguage, Map<String, String>> _recordings;

  /// Recordings made on the website, or null (tests).
  final OnlineRecordings? _online;

  /// Counts what was asked for, so that a recording still being downloaded
  /// does not talk over something newer.
  int _asked = 0;

  bool on = false;

  /// The prompt said last (a key in spokenPrompts), or null for other text.
  String? _saying;

  /// What was said, newest last.
  final List<SpokenLine> said = [];

  Future<void> load() async {
    on = await _store?.read() ?? false;
    if (on) _getReady();
    notifyListeners();
  }

  /// Turns the guide on or off. When turned on, [intro] is said, so the
  /// person hears straight away what the screen is for. False when the phone
  /// could not say it.
  Future<bool> toggle({String? intro}) async {
    on = !on;
    _asked++;
    if (on) _getReady();
    notifyListeners();
    await _store?.write(on);
    if (on && intro != null) return prompt(intro);
    if (!on) await _speaker.stop();
    return true;
  }

  /// Fetches the list of website recordings, then the recordings of the
  /// chosen language, in the background.
  void _getReady() {
    final online = _online;
    if (online == null) return;
    unawaited(online.refresh().then((_) => online.prefetch(currentLanguage)));
  }

  /// Stops talking. With [onlyIf], only when that prompt was the last one.
  Future<void> hush({String? onlyIf}) async {
    if (!on || (onlyIf != null && onlyIf != _saying)) return;
    _asked++;
    await _speaker.stop();
  }

  /// Says the prompt for [key] (see spokenPrompts) when the guide is on.
  Future<bool> prompt(String key, {AppLanguage? language}) async {
    final english = spokenPrompts[key];
    if (english == null) return true;
    final lang = language ?? currentLanguage;
    _saying = key;
    final answer = await _sayDownloaded(lang, english);
    if (answer != null) return answer;
    final clip = lang == AppLanguage.lg && _recording(lang, english) == null ? lugandaClips[key] : null;
    if (on && clip != null) {
      said.add(SpokenLine(clip, AppLanguage.lg));
      if (await _speaker.playClip(clip)) return true;
    }
    return _sayOffline(lang, english);
  }

  /// Plays the recording made on the website. Null when there is none, so
  /// something else should say it; true also when no longer wanted.
  Future<bool?> _sayDownloaded(AppLanguage lang, String english) async {
    final mine = ++_asked;
    final words = translationIn(lang, english);
    if (!on || _online == null || lang == AppLanguage.en || words == null) return null;
    // A language chosen since the guide was turned on, or a download that failed.
    unawaited(_online.prefetch(lang));
    final path = await _online.find(lang, words);
    if (mine != _asked) return true;
    if (path == null) return null;
    said.add(SpokenLine(path.split('/').last, lang));
    return await _speaker.playFile(path) ? true : null;
  }

  /// The recording of [english] in [lang]. Found by the translated words, so
  /// one made before the translation was changed is not played.
  String? _recording(AppLanguage lang, String english) => _recordings[lang]?[translationIn(lang, english)];

  /// Says [english] when the guide is on: the recording made on the website
  /// for that language if there is one, else the recording that came with the
  /// app, else its translation in that language's
  /// voice when both exist, otherwise the English in an English voice. Phones
  /// have no Luganda voice; the Swahili one reads Luganda, which is spelled and
  /// sounded much the same way.
  Future<bool> say(String english, {AppLanguage? language}) async {
    if (!on) return true;
    _saying = null;
    final lang = language ?? currentLanguage;
    return await _sayDownloaded(lang, english) ?? await _sayOffline(lang, english);
  }

  Future<bool> _sayOffline(AppLanguage lang, String english) async {
    if (!on) return true;
    final recording = _recording(lang, english);
    if (recording != null) {
      said.add(SpokenLine(recording, lang));
      if (await _speaker.playClip(recording)) return true;
    }
    var line = SpokenLine(english, AppLanguage.en);
    if (lang != AppLanguage.en) {
      final translated = translationIn(lang, english);
      if (translated != null) {
        if (await _speaker.hasVoice(lang)) {
          line = SpokenLine(translated, lang);
        } else if (lang == AppLanguage.lg && await _speaker.hasVoice(AppLanguage.sw)) {
          line = SpokenLine(_lugandaForSwahiliVoice(translated), AppLanguage.sw);
        }
      }
    }
    said.add(line);
    return _speaker.speak(line.text, line.language, english: english);
  }

  /// Letters and joins the Swahili voice does not know.
  static String _lugandaForSwahiliVoice(String s) =>
      s.replaceAll(RegExp("[’']"), '').replaceAll('ŋŋ', "ng'").replaceAll('ŋ', "ng'").replaceAll('Ŋ', "Ng'");
}
