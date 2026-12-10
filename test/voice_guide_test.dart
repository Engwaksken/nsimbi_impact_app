import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nsimbi_impact/app.dart';
import 'package:nsimbi_impact/audio/clips.dart';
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

class RecordingPlayer implements ClipPlayer {
  final played = <String>[];
  int stops = 0;
  @override
  Future<void> play(String asset) async => played.add(asset);
  @override
  Future<void> stop() async => stops++;
}

void main() {
  tearDown(() => debugSetLanguage(AppLanguage.en));

  test('every prompt points at a clip that is in assets/audio', () {
    final files = Directory('assets/audio').listSync().map((f) => f.uri.pathSegments.last).toSet();
    for (final e in recordedClips.entries) {
      for (final clip in e.value.values) {
        expect(files, contains(clip), reason: '${e.key}: $clip');
      }
    }
    expect(File('pubspec.yaml').readAsStringSync(), contains('assets/audio/'));
  });

  test('Luganda and Swahili use their own recording, else English, else nothing', () {
    expect(clipFor('fname', AppLanguage.lg), 'fname_luganda.wav');
    expect(clipFor('fname', AppLanguage.sw), 'first_name_swahili.mp3');
    expect(clipFor('business_name', AppLanguage.sw), 'business_name.mp3', reason: 'no Swahili recording: English');
    expect(clipFor('amount_this', AppLanguage.en), isNull, reason: 'the old app played the last-week clip here');
    expect(clipFor('amount_this', AppLanguage.lg), 'this_week_luganda.wav');
    expect(clipFor('no_such_prompt', AppLanguage.en), isNull);
  });

  test('off by default; turning on plays the intro and is remembered; off stops', () async {
    final store = MemorySpeakerStore();
    final player = RecordingPlayer();
    final voice = VoiceGuide(player, store);
    await voice.load();
    expect(voice.on, isFalse);
    await voice.prompt('fname');
    expect(player.played, isEmpty, reason: 'silent until turned on');

    await voice.toggle(intro: 'services');
    expect(store.on, isTrue);
    expect(player.played, ['services.mp3']);

    final again = VoiceGuide(RecordingPlayer(), store);
    await again.load();
    expect(again.on, isTrue, reason: 'remembered on the phone');

    await voice.toggle();
    expect(store.on, isFalse);
    expect(player.stops, 1);
  });

  testWidgets('sign-in: the speaker turns the guide on, then fields speak in the chosen language', (tester) async {
    final rig = TestRig();
    rig.services.auth.start();
    await tester.pumpWidget(NsimbiApp(services: rig.services));
    await tester.pumpAndSettle();
    final voice = rig.services.voice;

    await tester.tap(find.byKey(const Key('login-field')));
    await tester.pump();
    expect(voice.played, isEmpty, reason: 'off until the speaker is tapped');

    await tester.tap(find.byKey(const Key('speaker')));
    await tester.pump();
    expect(voice.on, isTrue);
    await tester.tap(find.byKey(const Key('password-field')));
    await tester.pump();
    expect(voice.played.last, 'your_password.mp3');

    await tester.tap(find.byKey(const Key('language-lg')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('login-field')));
    await tester.pump();
    expect(voice.played.last, 'username_luganda.wav');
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
    expect(rig.services.voice.played.last, 'consent_checkbox.mp3');
    await tester.tap(find.byKey(const Key('consent-check')));
    await tester.pump();
    expect(rig.services.voice.played.last, 'agree_btn.mp3');
  });

  testWidgets('the member home says what it offers when it opens, if the guide is on', (tester) async {
    final session = StoredSession('tok', AppUser.fromJson(FakeBackend.user(20, 3, 'client', 'Amina')));
    final rig = TestRig(session: session);
    rig.backend.loginAs(20, 3, 'client', 'Amina');
    clientData(rig.backend);
    rig.services.voice.on = true;
    debugSetLanguage(AppLanguage.sw);
    rig.services.auth.start();
    await tester.pumpWidget(NsimbiApp(services: rig.services));
    await tester.pumpAndSettle();
    expect(rig.services.voice.played, ['services_swahili.mp3']);
  });
}
