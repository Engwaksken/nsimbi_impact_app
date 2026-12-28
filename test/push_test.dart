import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nsimbi_impact/app.dart';
import 'package:nsimbi_impact/auth/session_store.dart';
import 'package:nsimbi_impact/auth/user.dart';
import 'package:nsimbi_impact/notifications/push_messaging.dart';

import 'fakes.dart';

/// Opens the app signed in with this role, on a phone that has notifications.
Future<TestRig> openAs(int role, String audience, {bool on = true, bool accept = true, Future<void> Function(TestRig)? settle}) async {
  final rig = TestRig(session: StoredSession('t', AppUser.fromJson(FakeBackend.user(9, role, audience))));
  rig.push.on = on;
  rig.backend.loginAs(9, role, audience);
  if (accept) {
    for (final a in ['push_register', 'push_unregister']) {
      rig.backend.handlers[a] = (_) => FakeBackend.ok({});
    }
  }
  final started = rig.services.auth.start();
  if (settle != null) {
    await settle(rig);
  } else {
    await started;
    await pumpEventQueue();
  }
  return rig;
}

void main() {
  test('clients, members and startups are registered; staff are not', () async {
    for (final (role, audience) in [(3, 'client'), (4, 'client'), (5, 'startup')]) {
      final rig = await openAs(role, audience);
      final sent = rig.backend.sent('push_register').single;
      expect(sent.body['token'], 'phone-code-1');
      expect(sent.headers['Authorization'], 'Bearer t');
      expect(rig.push.asked, 1);
    }
    for (final (role, audience) in [(1, 'back_office'), (2, 'staff'), (7, 'eso')]) {
      final rig = await openAs(role, audience);
      expect(rig.backend.sent('push_register'), isEmpty);
      expect(rig.push.asked, 0);
    }
  });

  test('a new phone code is sent to the server', () async {
    final rig = await openAs(3, 'client');
    rig.push.changes.add('phone-code-2');
    await pumpEventQueue();
    expect(rig.backend.sent('push_register').last.body['token'], 'phone-code-2');
  });

  test('signing out removes the phone while still signed in', () async {
    final rig = await openAs(3, 'client');
    await rig.services.auth.signOut();
    final sent = rig.backend.sent('push_unregister').single;
    expect(sent.body['token'], 'phone-code-1');
    expect(sent.headers['Authorization'], 'Bearer t');
    expect(rig.push.deleted, isFalse);
    expect(rig.store.session, isNull);
  });

  test('signing out with no signal still works, and stops the notifications', () async {
    final rig = await openAs(3, 'client');
    rig.backend.offline = true;
    await rig.services.auth.signOut();
    expect(rig.push.deleted, isTrue);
    expect(rig.store.session, isNull);
  });

  test('no notifications on this phone, or an older server: the app carries on', () async {
    final off = await openAs(3, 'client', on: false);
    expect(off.backend.sent('push_register'), isEmpty);
    final old = await openAs(3, 'client', accept: false);
    await old.services.auth.signOut();
    expect(old.store.session, isNull);
  });

  testWidgets('a reminder that arrives while the app is open is shown', (tester) async {
    final rig = await openAs(3, 'client', settle: (rig) async {
      await tester.pumpWidget(NsimbiApp(services: rig.services));
      await tester.pumpAndSettle();
    });
    rig.push.notes.add(const PushNote('Loan payment due tomorrow', 'UGX 100,000 for loan #5 is due.'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.byKey(const Key('push-note')), findsOneWidget);
    expect(find.text('Loan payment due tomorrow'), findsOneWidget);
  });
}
