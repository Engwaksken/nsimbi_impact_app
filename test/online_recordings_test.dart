import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:nsimbi_impact/audio/online_recordings.dart';
import 'package:nsimbi_impact/audio/prompts.dart';
import 'package:nsimbi_impact/audio/voice_guide.dart';
import 'package:nsimbi_impact/l10n/l10n.dart';

import 'voice_guide_test.dart' show RecordingSpeaker;

/// Stands in for voice_guide.php.
class FakeSite {
  Map<String, Map<String, String>> list = {'lg': {}, 'sw': {}};
  bool offline = false;

  /// Set to make recordings arrive only when completed.
  Completer<void>? slow;
  final asked = <String>[];

  Future<List<int>?> get(Uri uri) async {
    final file = uri.queryParameters['file'];
    asked.add(file ?? 'list');
    if (offline) throw const SocketException('no internet');
    if (file == null) return utf8.encode(jsonEncode(list));
    await slow?.future;
    return list.values.any((l) => l.containsValue(file)) ? [...ascii.encode('RIFF'), ...List.filled(60, 1)] : null;
  }
}

void main() {
  late Directory dir;
  late FakeSite site;
  late RecordingSpeaker speaker;
  final sw = {for (final e in spokenPrompts.entries) e.key: translationIn(AppLanguage.sw, e.value)!};

  setUp(() {
    dir = Directory.systemTemp.createTempSync('voice');
    site = FakeSite()..list['sw'] = {sw['done']!: 'sw_done_1.wav', sw['help']!: 'sw_help_1.wav'};
    speaker = RecordingSpeaker();
  });
  tearDown(() => dir.deleteSync(recursive: true));

  // Roomy by default, so a busy test machine is not taken for a slow network;
  // the slow-download tests pass a short one.
  OnlineRecordings online({Duration patience = const Duration(seconds: 3)}) =>
      OnlineRecordings(Uri.parse('https://site.test/voice_guide.php'), get: site.get, folder: () async => dir, patience: patience);
  const short = Duration(milliseconds: 300);
  VoiceGuide guide(OnlineRecordings o) => VoiceGuide(speaker, null, const {}, o);

  test('downloads the language once, then plays it without internet', () async {
    final o = online();
    final voice = guide(o);
    // Turned on and spoken at once: waits for the list rather than using the phone's voice.
    await voice.toggle();
    await voice.prompt('done', language: AppLanguage.sw);
    expect(speaker.spoken.last, 'file: sw_done_1.wav');
    // The rest of the language comes in the background, each file once.
    await o.prefetch(AppLanguage.sw);
    await voice.prompt('done', language: AppLanguage.sw);
    expect(site.asked, ['list', 'sw_done_1.wav', 'sw_help_1.wav']);

    site.offline = true;
    final later = online();
    await later.refresh();
    final again = guide(later)..on = true;
    await again.prompt('done', language: AppLanguage.sw);
    expect(speaker.spoken.last, 'file: sw_done_1.wav');
    await again.prompt('help', language: AppLanguage.sw);
    expect(speaker.spoken.last, 'file: sw_help_1.wav', reason: 'downloaded before it was needed');
    await again.prompt('fname', language: AppLanguage.lg);
    expect(speaker.spoken.last, 'clip: fname_luganda.wav', reason: 'never recorded on the website');
    await again.prompt('done', language: AppLanguage.en);
    expect(speaker.spoken.last, startsWith('en: '));
  });

  test('a failed download stops the background downloads until the next prompt', () async {
    final o = online();
    await o.refresh();
    site.offline = true;
    await o.prefetch(AppLanguage.sw);
    expect(site.asked, ['list', 'sw_done_1.wav'], reason: 'stopped at the first failure');
    site.offline = false;
    final voice = guide(o)..on = true;
    await voice.prompt('help', language: AppLanguage.sw);
    await o.prefetch(AppLanguage.sw);
    expect(dir.listSync().map((f) => f.uri.pathSegments.last), containsAll(['sw_done_1.wav', 'sw_help_1.wav']));
    final before = site.asked.length;
    await o.prefetch(AppLanguage.sw);
    expect(site.asked.length, before, reason: 'nothing more to fetch');
  });

  test('nothing is fetched while the guide is off', () async {
    final voice = guide(online());
    await voice.load();
    await voice.prompt('done', language: AppLanguage.sw);
    expect(site.asked, isEmpty);
    expect(speaker.spoken, isEmpty);
  });

  test('a slow download is not waited for long, and is used next time', () async {
    site.slow = Completer();
    final o = online(patience: short);
    await o.refresh();
    final voice = guide(o)..on = true;
    await voice.prompt('done', language: AppLanguage.sw);
    expect(speaker.spoken.last, 'sw: ${sw['done']}');
    final watch = Stopwatch()..start();
    await voice.prompt('help', language: AppLanguage.sw);
    expect(watch.elapsedMilliseconds, lessThan(250), reason: 'known to be slow: no waiting');
    expect(speaker.spoken.last, 'sw: ${sw['help']}');
    site.slow!.complete();
    await Future<void>.delayed(const Duration(milliseconds: 100));
    await voice.prompt('done', language: AppLanguage.sw);
    expect(speaker.spoken.last, 'file: sw_done_1.wav');
  });

  test('a recording that arrives late does not talk over something newer, or after leaving', () async {
    site.slow = Completer();
    final o = online(patience: short);
    await o.refresh();
    final voice = guide(o)..on = true;
    final first = voice.prompt('done', language: AppLanguage.sw);
    await voice.prompt('fname', language: AppLanguage.lg);
    final left = voice.prompt('help', language: AppLanguage.sw);
    await voice.hush(onlyIf: 'help');
    site.slow!.complete();
    expect(await first, isTrue);
    expect(await left, isTrue);
    expect(speaker.spoken, ['clip: fname_luganda.wav']);
  });

  test('a new recording replaces the old one, and switching off removes them', () async {
    final o = online();
    final voice = guide(o)..on = true;
    await o.refresh();
    await voice.prompt('done', language: AppLanguage.sw);
    site.list['sw'] = {sw['done']!: 'sw_done_2.wav'};
    await o.refresh();
    expect(File('${dir.path}/sw_done_1.wav').existsSync(), isFalse);
    await voice.prompt('done', language: AppLanguage.sw);
    expect(speaker.spoken.last, 'file: sw_done_2.wav');
    site.list['sw'] = {};
    await o.refresh();
    expect(File('${dir.path}/sw_done_2.wav').existsSync(), isFalse);
    await voice.prompt('done', language: AppLanguage.sw);
    expect(speaker.spoken.last, 'sw: ${sw['done']}');
  });

  test('answers that are not the list are ignored, and file names cannot leave the folder', () async {
    for (final text in ['<html>Sign in to Wi-Fi</html>', '[]', '{"lg": [], "sw": {}}']) {
      final o = OnlineRecordings(Uri.parse('https://site.test/'), get: (_) async => utf8.encode(text), folder: () async => dir);
      await o.refresh();
      expect(await o.find(AppLanguage.sw, sw['done']!), isNull);
      expect(File('${dir.path}/list.json').existsSync(), isFalse, reason: text);
    }
    site.list['sw'] = {sw['done']!: '../evil.wav'};
    final o = online();
    await o.refresh();
    expect(await o.find(AppLanguage.sw, sw['done']!), isNull);
    expect(site.asked, ['list']);
  });
}
