import 'dart:io';

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';

import '../l10n/l10n.dart';
import 'clips.dart';

/// Plays a recorded prompt from assets/audio.
abstract class ClipPlayer {
  Future<void> play(String asset);
  Future<void> stop();
}

class DeviceClipPlayer implements ClipPlayer {
  final _player = AudioPlayer();

  @override
  Future<void> play(String asset) async {
    try {
      await _player.stop();
      await _player.play(AssetSource('audio/$asset'));
    } catch (_) {
      // A prompt that cannot play is skipped; the screen still works.
    }
  }

  @override
  Future<void> stop() async {
    try {
      await _player.stop();
    } catch (_) {}
  }
}

/// No sound (tests, and anything built without a player).
class SilentClipPlayer implements ClipPlayer {
  @override
  Future<void> play(String asset) async {}
  @override
  Future<void> stop() async {}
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

/// The recorded prompt for [key] in [language]: that language's recording,
/// otherwise English (as the existing app did), otherwise none.
String? clipFor(String key, AppLanguage language) {
  final clips = recordedClips[key];
  if (clips == null) return null;
  return clips[language.name] ?? clips['en'];
}

/// Spoken help, as in the existing app: off until the person turns the
/// speaker on, then each screen and field says what it is for, in the
/// chosen language. The choice is remembered on the phone.
class VoiceGuide extends ChangeNotifier {
  VoiceGuide(this._player, [this._store]);
  final ClipPlayer _player;
  final SpeakerStore? _store;

  bool on = false;

  /// The prompts asked for, newest last (for tests and debugging).
  final List<String> played = [];

  Future<void> load() async {
    on = await _store?.read() ?? false;
    notifyListeners();
  }

  /// Turns the guide on or off. When turned on, [intro] is played, so the
  /// person hears straight away what the screen is for.
  Future<void> toggle({String? intro}) async {
    on = !on;
    notifyListeners();
    await _store?.write(on);
    if (on && intro != null) {
      await prompt(intro);
    } else if (!on) {
      await _player.stop();
    }
  }

  /// Plays the prompt for [key] when the guide is on and a recording exists.
  Future<void> prompt(String key, {AppLanguage? language}) async {
    if (!on) return;
    final clip = clipFor(key, language ?? currentLanguage);
    if (clip == null) return;
    played.add(clip);
    await _player.play(clip);
  }
}
