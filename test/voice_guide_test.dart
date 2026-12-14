import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nsimbi_impact/app.dart';
import 'package:nsimbi_impact/audio/luganda_clips.dart';
import 'package:nsimbi_impact/audio/prompts.dart';
import 'package:nsimbi_impact/audio/recordings.dart';
import 'package:nsimbi_impact/audio/voice_guide.dart';
import 'package:nsimbi_impact/auth/session_store.dart';
import 'package:nsimbi_impact/auth/user.dart';
import 'package:nsimbi_impact/l10n/l10n.dart';

import 'fakes.dart';
import 'role_ui_test.dart' show clientData;

class MemorySpeakerStore implements SpeakerStore {
  bool on = false;
  @override
  Future<bool> read() async => on;
  @override
  Future<void> write(bool v) async => on = v;
}

/// A phone with English and Swahili voices (no Luganda, like real phones).
class RecordingSpeaker implements TextSpeaker {
  RecordingSpeaker({this.voices = const {AppLanguage.en, AppLanguage.sw}});
  final Set<AppLanguage> voices;
  final spoken = <String>[];

  /// False acts like a phone with no working speech engine.
  bool works = true;
  int stops = 0;
  @override
  Future<bool> hasVoice(AppLanguage language) async => voices.contains(language);
  @override
  Future<bool> playClip(String file) async {
    spoken.add('clip: $file');
    return works;
  }

  @override
  Future<bool> playFile(String path) async {
    spoken.add('file: ${path.split('/').last}');
    return works;
  }

  @override
  Future<bool> speak(String text, AppLanguage language, {String? english}) async {
    spoken.add('${language.name}: $text');
    return works;
  }

  @override
  Future<void> stop() async => stops++;
}

void main() {
  tearDown(() => debugSetLanguage(AppLanguage.en));

  test('every prompt the screens use has something to say', () {
    final used = <String>{};
    final patterns = [
      RegExp(r"prompt: '(\w+)'"),
      RegExp(r"intro: '(\w+)'"),
      RegExp(r"_say\('(\w+)'\)"),
      RegExp(r"_(?:text|dropdown|photo)\('(\w+)'"), // sign-up fields speak their own key
    ];
    for (final f in Directory('lib').listSync(recursive: true).whereType<File>().where((f) => f.path.endsWith('.dart'))) {
      final src = f.readAsStringSync();
      for (final p in patterns) {
        used.addAll(p.allMatches(src).map((m) => m.group(1)!));
      }
    }
    expect(used, containsAll(['welcome', 'services', 'fname', 'loan_reason', 'expected_impact', 'apply']));
    for (final key in used) {
      expect(spokenPrompts[key], isNotNull, reason: 'no text for prompt "$key"');
    }
    expect(spokenPrompts.values, everyElement(isNotEmpty));
    for (final clip in lugandaClips.entries) {
      expect(spokenPrompts[clip.key], isNotNull, reason: clip.key);
      expect(File('assets/audio/${clip.value}').existsSync(), isTrue, reason: clip.value);
    }
    for (final key in spokenPrompts.keys) {
      final english = spokenPrompts[key]!;
      expect(translationIn(AppLanguage.sw, english), isNotNull, reason: 'no Swahili for "$key"');
      expect(lugandaClips[key] ?? translationIn(AppLanguage.lg, english), isNotNull, reason: 'no Luganda for "$key"');
    }
  });

  test('speaks the translation in its own voice, else the English', () async {
    final speaker = RecordingSpeaker();
    final voice = VoiceGuide(speaker, null, const {})..on = true;

    await voice.prompt('loan_reason', language: AppLanguage.sw);
    expect(speaker.spoken.last, 'sw: Tueleze sababu ya mkopo.');

    await voice.prompt('loan_reason', language: AppLanguage.lg);
    expect(speaker.spoken.last, 'sw: Tubuulire ensonga lwaki weetaaga loan.', reason: 'no Luganda voice: the Swahili one reads the Luganda');

    await voice.prompt('fname', language: AppLanguage.lg);
    expect(speaker.spoken.last, 'clip: fname_luganda.wav', reason: 'a Luganda recording is better');

    await voice.say('A phrase nobody has translated', language: AppLanguage.sw);
    expect(speaker.spoken.last, 'en: A phrase nobody has translated', reason: 'not translated yet');

    final noSwahili = RecordingSpeaker(voices: {AppLanguage.en});
    await (VoiceGuide(noSwahili, null, const {})..on = true).prompt('loan_reason', language: AppLanguage.sw);
    expect(noSwahili.spoken.last, 'en: Tell us the reason for the loan.', reason: 'phone without a Swahili voice');

    await voice.prompt('no_such_prompt');
    expect(speaker.spoken, hasLength(4));
  });

  test("the woman's recordings are played before anything else, unless the words have changed", () async {
    final swText = translationIn(AppLanguage.sw, spokenPrompts['done']!)!;
    final lgText = translationIn(AppLanguage.lg, spokenPrompts['fname']!)!;
    final made = {
      AppLanguage.sw: {swText: 'sw_done.mp3', 'Maneno ya zamani.': 'sw_old.mp3'},
      AppLanguage.lg: {lgText: 'lg_fname.mp3'},
    };
    final speaker = RecordingSpeaker();
    final voice = VoiceGuide(speaker, null, made)..on = true;
    await voice.prompt('done', language: AppLanguage.sw);
    expect(speaker.spoken.last, 'clip: sw_done.mp3');
    await voice.prompt('fname', language: AppLanguage.lg);
    expect(speaker.spoken.last, 'clip: lg_fname.mp3', reason: 'before the old app\'s recording');
    await voice.prompt('lname', language: AppLanguage.lg);
    expect(speaker.spoken.last, 'clip: lname_luganda.wav');
    await voice.prompt('help', language: AppLanguage.sw);
    expect(speaker.spoken.last, startsWith('sw: '), reason: 'not recorded: the phone reads it');

    speaker.works = false;
    await voice.prompt('done', language: AppLanguage.sw);
    expect(speaker.spoken.last, 'sw: $swText', reason: 'a recording that will not play');

    for (final files in recordings.values) {
      for (final f in files.values) {
        expect(File('assets/audio/$f').existsSync(), isTrue, reason: f);
      }
    }
  });

  test("a woman's voice is chosen where the phone has one", () {
    final android = [
      {'name': 'en-us-x-iom-local', 'locale': 'en-US', 'network_required': '0'},
      {'name': 'en-us-x-tpd-network', 'locale': 'en-US', 'network_required': '1'},
      {'name': 'en-us-x-sfg-network', 'locale': 'en-US', 'network_required': '1'},
      {'name': 'en-us-x-sfg-local', 'locale': 'en-US', 'network_required': '0'},
      {'name': 'en-gb-x-gbb-local', 'locale': 'en-GB', 'network_required': '0'},
      {'name': 'sw-ke-x-swb-local', 'locale': 'sw-KE', 'network_required': '0'},
      {'name': 'fr-fr-x-frc-local', 'locale': 'fr-FR', 'network_required': '0'},
    ];
    expect(pickVoice(android, AppLanguage.en)?['name'], 'en-us-x-sfg-local', reason: 'offline, then female');
    expect(
      pickVoice([
        {'name': 'en-us-x-sfg-network', 'locale': 'en-US', 'network_required': '1'},
        {'name': 'en-us-x-iom-local', 'locale': 'en-US', 'network_required': '0'},
      ], AppLanguage.en)?['name'],
      'en-us-x-iom-local',
      reason: 'an online voice is silent without internet',
    );
    expect(pickVoice(android, AppLanguage.sw)?['name'], 'sw-ke-x-swb-local');
    expect(pickVoice(android, AppLanguage.lg), isNull);

    final iphone = [
      {'name': 'Daniel', 'locale': 'en-GB', 'gender': 'male'},
      {'name': 'Samantha', 'locale': 'en-US', 'gender': 'female'},
    ];
    expect(pickVoice(iphone, AppLanguage.en)?['name'], 'Samantha');

    final onlyMen = [
      {'name': 'en-gb-x-rjs-local', 'locale': 'en-GB'},
      {'name': 'en-us-x-iol-local', 'locale': 'en-US'},
    ];
    expect(pickVoice(onlyMen, AppLanguage.en)?['name'], 'en-us-x-iol-local', reason: 'no woman: still speak');

    final notInstalled = [
      {'name': 'sw-ke-x-swb-local', 'locale': 'sw-KE', 'features': 'notInstalled'},
    ];
    expect(pickVoice(notInstalled, AppLanguage.sw), isNotNull, reason: 'asking for it downloads it');
  });

  test('off by default; turning on says the intro and is remembered; off stops', () async {
    final store = MemorySpeakerStore();
    final speaker = RecordingSpeaker();
    final voice = VoiceGuide(speaker, store, const {});
    await voice.load();
    expect(voice.on, isFalse);
    await voice.prompt('fname');
    expect(speaker.spoken, isEmpty, reason: 'silent until turned on');

    await voice.toggle(intro: 'services');
    expect(store.on, isTrue);
    expect(speaker.spoken, ['en: ${spokenPrompts['services']}']);

    final again = VoiceGuide(RecordingSpeaker(), store, const {});
    await again.load();
    expect(again.on, isTrue, reason: 'remembered on the phone');

    await voice.toggle();
    expect(store.on, isFalse);
    expect(speaker.stops, 1);
  });

  testWidgets('sign-in: the speaker turns the guide on, then fields speak in the chosen language', (tester) async {
    final speaker = RecordingSpeaker();
    final rig = TestRig(voice: VoiceGuide(speaker, null, const {}));
    rig.services.auth.start();
    await tester.pumpWidget(NsimbiApp(services: rig.services));
    await tester.pumpAndSettle();
    final voice = rig.services.voice;

    await tester.tap(find.byKey(const Key('login-field')));
    await tester.pump();
    expect(voice.said, isEmpty, reason: 'off until the speaker is tapped');

    await tester.tap(find.byKey(const Key('speaker')));
    await tester.pump();
    expect(voice.on, isTrue);
    await tester.tap(find.byKey(const Key('password-field')));
    await tester.pump();
    expect(speaker.spoken.last, 'en: Enter your password.');

    await tester.tap(find.byKey(const Key('language-lg')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('login-field')));
    await tester.pump();
    expect(speaker.spoken.last, 'clip: username_luganda.wav');

    await tester.tap(find.byKey(const Key('language-sw')));
    await tester.pumpAndSettle();
    expect(speaker.spoken.last, 'sw: ${translationIn(AppLanguage.sw, spokenPrompts['login']!)}', reason: 'read again in the new language');
  });

  testWidgets('consent: ticking and pressing agree without ticking each speak', (tester) async {
    final rig = TestRig();
    rig.services.voice.on = true;
    rig.services.auth.start();
    await tester.pumpWidget(NsimbiApp(services: rig.services));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('sign-up')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('consent-agree')));
    await tester.pump();
    expect(rig.services.voice.said.last.text, spokenPrompts['consent_checkbox']);
    await tester.tap(find.byKey(const Key('consent-check')));
    await tester.pump();
    expect(rig.services.voice.said.last.text, spokenPrompts['consent_agree']);
  });

  testWidgets('the member home says what it offers when it opens, if the guide is on', (tester) async {
    final session = StoredSession('tok', AppUser.fromJson(FakeBackend.user(20, 3, 'client', 'Amina')));
    final speaker = RecordingSpeaker();
    final rig = TestRig(session: session, voice: VoiceGuide(speaker, null, const {})..on = true);
    rig.backend.loginAs(20, 3, 'client', 'Amina');
    clientData(rig.backend);
    debugSetLanguage(AppLanguage.sw);
    rig.services.auth.start();
    await tester.pumpWidget(NsimbiApp(services: rig.services));
    await tester.pumpAndSettle();
    expect(speaker.spoken, ['sw: ${translationIn(AppLanguage.sw, spokenPrompts['services']!)}']);
    expect(speaker.spoken.single, startsWith('sw: Hapa unaweza kuomba mkopo'));
  });

  test('every screen with a top bar has a speaker button', () {
    final missing = <String>[];
    for (final f in Directory('lib').listSync(recursive: true).whereType<File>().where((f) => f.path.endsWith('.dart'))) {
      final src = f.readAsStringSync();
      for (final m in RegExp(r'appBar: AppBar\(').allMatches(src)) {
        final end = src.indexOf('body:', m.start);
        if (!src.substring(m.start, end).contains('SpeakerButton')) missing.add('${f.path}: ${src.substring(m.start, end).trim()}');
      }
    }
    expect(missing, isEmpty);
  });

  testWidgets('each member tab has the speaker button and says what it is for', (tester) async {
    final session = StoredSession('tok', AppUser.fromJson(FakeBackend.user(20, 3, 'client', 'Amina')));
    final speaker = RecordingSpeaker();
    final rig = TestRig(session: session, voice: VoiceGuide(speaker, null, const {})..on = true);
    rig.backend.loginAs(20, 3, 'client', 'Amina');
    clientData(rig.backend);
    rig.services.auth.start();
    await tester.pumpWidget(NsimbiApp(services: rig.services));
    await tester.pumpAndSettle();
    const tabs = {'loans': 'loan_history', 'books': 'books', 'help': 'help', 'profile': 'profile', 'home': 'services'};
    for (final tab in tabs.entries) {
      await tester.tap(find.byKey(Key('tab-${tab.key}')));
      await tester.pumpAndSettle();
      expect(speaker.spoken.last, 'en: ${spokenPrompts[tab.value]}');
      expect(find.byKey(const Key('speaker')), findsOneWidget, reason: tab.key);
      expect(find.byKey(const Key('logout')), findsOneWidget, reason: tab.key);
    }
    expect(speaker.spoken, hasLength(6), reason: 'once at the start, then once per tab');

    // A screen opened on top speaks, and stops when it is left.
    await tester.tap(find.byTooltip('Change password'));
    await tester.pumpAndSettle();
    expect(speaker.spoken.last, 'en: ${spokenPrompts['change_password']}');
    final stops = speaker.stops;
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(speaker.stops, stops + 1);
  });

  testWidgets('a phone that cannot speak says so when the guide is turned on', (tester) async {
    final speaker = RecordingSpeaker()..works = false;
    final rig = TestRig(voice: VoiceGuide(speaker, null, const {}));
    rig.services.auth.start();
    await tester.pumpWidget(NsimbiApp(services: rig.services));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('speaker')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('voice-failed')), findsOneWidget);

    speaker.works = true;
    await tester.tap(find.byKey(const Key('speaker'))); // off
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('speaker'))); // on
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('voice-on')), findsOneWidget);
    expect(speaker.spoken.last, 'en: ${spokenPrompts['login']}');
  });
}
