import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nsimbi_impact/app.dart';
import 'package:nsimbi_impact/auth/first_run.dart';
import 'package:nsimbi_impact/auth/session_store.dart';
import 'package:nsimbi_impact/auth/user.dart';
import 'package:nsimbi_impact/services.dart';

import 'fakes.dart';
import 'role_ui_test.dart' show clientData;

/// A rig whose first-run store says the welcome picture was [introSeen].
(TestRig, MemoryFirstRunStore, Services) rigWith({bool introSeen = true, StoredSession? session}) {
  final rig = TestRig(session: session);
  final store = MemoryFirstRunStore(seen: introSeen);
  final services = Services(
    api: rig.api,
    auth: rig.services.auth,
    trips: rig.services.trips,
    photos: rig.photos,
    speech: rig.speech,
    language: rig.services.language,
    dialer: rig.dialer,
    firstRun: FirstRunController(store),
  );
  return (rig, store, services);
}

Future<void> signInAs(WidgetTester tester) async {
  await tester.enterText(find.byKey(const Key('login-field')), 'someone');
  await tester.enterText(find.byKey(const Key('password-field')), 'secret');
  await tester.tap(find.byKey(const Key('sign-in')));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('the splash shows while the saved sign-in is checked', (tester) async {
    final (rig, _, services) = rigWith();
    await services.firstRun.load();
    await tester.pumpWidget(NsimbiApp(services: services));
    expect(find.byKey(const Key('splash')), findsOneWidget);
    expect(find.text('Empowering Women in Business'), findsOneWidget);
    services.auth.start();
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('splash')), findsNothing);
    expect(find.byKey(const Key('sign-in')), findsOneWidget);
    expect(rig.backend.requests, isEmpty);
  });

  testWidgets('the welcome picture shows on the first run only', (tester) async {
    final (_, store, services) = rigWith(introSeen: false);
    await services.firstRun.load();
    services.auth.start();
    await tester.pumpWidget(NsimbiApp(services: services));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('intro')), findsOneWidget);
    expect(find.text('Welcome to Nsimbi Impact'), findsOneWidget);
    await tester.tap(find.byKey(const Key('intro-start')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('sign-in')), findsOneWidget);
    expect(store.seen, isTrue);

    // Next start: straight to sign-in.
    final again = FirstRunController(store);
    await again.load();
    expect(again.introSeen, isTrue);
  });

  testWidgets('a member sees the welcome after signing in, then the home', (tester) async {
    final (rig, _, services) = rigWith();
    rig.backend.loginAs(20, 3, 'client', 'Amina');
    clientData(rig.backend);
    await services.firstRun.load();
    services.auth.start();
    await tester.pumpWidget(NsimbiApp(services: services));
    await tester.pumpAndSettle();
    await signInAs(tester);
    expect(find.byKey(const Key('welcome')), findsOneWidget);
    expect(find.text('Welcome, Amina'), findsOneWidget);
    expect(find.text('What you can do'), findsOneWidget);
    expect(rig.backend.sent('get_client'), isEmpty, reason: 'the home loads after Click Here');
    await tester.tap(find.byKey(const Key('welcome-continue')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('client-greeting')), findsOneWidget);
  });

  testWidgets('no welcome when the app opens with a saved sign-in', (tester) async {
    final session = StoredSession('tok', AppUser.fromJson(FakeBackend.user(20, 3, 'client', 'Amina')));
    final (rig, _, services) = rigWith(session: session);
    rig.backend.loginAs(20, 3, 'client', 'Amina');
    clientData(rig.backend);
    await services.firstRun.load();
    services.auth.start();
    await tester.pumpWidget(NsimbiApp(services: services));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('welcome')), findsNothing);
    expect(find.byKey(const Key('client-greeting')), findsOneWidget);
  });

  testWidgets('staff go straight to their screens', (tester) async {
    final (rig, _, services) = rigWith();
    rig.backend.loginAs(10, 2, 'officer', 'Ken');
    rig.backend.handlers['officer_plan'] = (_) => FakeBackend.ok({'plan': null, 'days': []});
    await services.firstRun.load();
    services.auth.start();
    await tester.pumpWidget(NsimbiApp(services: services));
    await tester.pumpAndSettle();
    await signInAs(tester);
    expect(find.byKey(const Key('welcome')), findsNothing);
  });

  test('the splash waits at least the minimum time', () async {
    final rig = TestRig();
    final watch = Stopwatch()..start();
    await rig.services.auth.start(minimumSplash: const Duration(milliseconds: 150));
    expect(watch.elapsedMilliseconds, greaterThanOrEqualTo(140));
  });
}
