import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nsimbi_impact/app.dart';
import 'package:nsimbi_impact/auth/session_store.dart';
import 'package:nsimbi_impact/auth/user.dart';

import 'fakes.dart';

Future<TestRig> startApp(WidgetTester tester, {StoredSession? session, void Function(FakeBackend b)? setup}) async {
  final rig = TestRig(session: session);
  setup?.call(rig.backend);
  rig.services.auth.start();
  await tester.pumpWidget(NsimbiApp(services: rig.services));
  await tester.pumpAndSettle();
  return rig;
}

Future<void> signIn(WidgetTester tester) async {
  await tester.enterText(find.byKey(const Key('login-field')), 'someone');
  await tester.enterText(find.byKey(const Key('password-field')), 'secret');
  await tester.tap(find.byKey(const Key('sign-in')));
  await tester.pumpAndSettle();
  // Members see the welcome screen first (tested in start_screens_test).
  final welcome = find.byKey(const Key('welcome-continue'));
  if (welcome.evaluate().isNotEmpty) {
    await tester.tap(welcome);
    await tester.pumpAndSettle();
  }
}

void clientData(FakeBackend b) {
  b.handlers['get_client'] = (_) => FakeBackend.ok({'fname': 'Amina', 'loan_status': 'OUTSTANDING', 'loan_balance': 120000, 'loan_limit': 500000, 'credit_score': 7});
  b.handlers['get_loans'] = (_) => FakeBackend.json(200, {'status': 'success', 'loans': []});
}

void main() {
  testWidgets('signed out: sign-in form checks required fields', (tester) async {
    final rig = await startApp(tester);
    await tester.tap(find.byKey(const Key('sign-in')));
    await tester.pump();
    expect(find.text('Enter your email, phone number or username'), findsOneWidget);
    expect(find.text('Password is required'), findsOneWidget);
    expect(rig.backend.requests, isEmpty);
  });

  testWidgets('wrong password shows the server message', (tester) async {
    await startApp(tester, setup: (b) {
      b.handlers['login'] = (_) => FakeBackend.json(401, {'status': 'error', 'message': 'Invalid login details or password'});
    });
    await signIn(tester);
    expect(find.text('Invalid login details or password'), findsOneWidget);
  });

  testWidgets('no connection at sign-in is explained', (tester) async {
    final rig = await startApp(tester);
    rig.backend.offline = true;
    await signIn(tester);
    expect(find.textContaining('No connection'), findsOneWidget);
  });

  testWidgets('officer gets the staff home', (tester) async {
    final rig = await startApp(tester, setup: (b) {
      b.loginAs(10, 2, 'staff', 'Ruth');
      b.emptyOfficerData();
    });
    await signIn(tester);
    expect(find.byKey(const Key('log-trip')), findsOneWidget);
    expect(find.text("This week's plan"), findsOneWidget);
    expect(rig.store.session?.token, 'tok-10');
  });

  testWidgets('client sees own summary and no staff controls', (tester) async {
    final rig = await startApp(tester, setup: (b) {
      b.loginAs(20, 3, 'client', 'Amina');
      clientData(b);
    });
    await signIn(tester);
    expect(find.text('Welcome, Amina'), findsOneWidget);
    expect(find.text('UGX 120,000'), findsWidgets);
    expect(find.text('Balance to repay'), findsOneWidget);
    expect(find.byKey(const Key('log-trip')), findsNothing);
    expect(find.text("This week's plan"), findsNothing);
    expect(find.textContaining('travel'), findsNothing);
    expect(rig.backend.requests.where((r) => r.action.startsWith('officer_')), isEmpty);
  });

  testWidgets('staff borrower (role 4) gets the client experience', (tester) async {
    await startApp(tester, setup: (b) {
      b.loginAs(21, 4, 'client');
      clientData(b);
    });
    await signIn(tester);
    expect(find.byKey(const Key('client-greeting')), findsOneWidget);
    expect(find.byKey(const Key('log-trip')), findsNothing);
  });

  for (final role in [1, 6]) {
    testWidgets('role $role gets the back-office home', (tester) async {
      final rig = await startApp(tester, setup: (b) {
        b.loginAs(30, role, 'back_office');
        b.handlers['bo_summary'] = (_) => FakeBackend.ok({
          'caps': {'review_loans': role == 1, 'disburse': true, 'payment_slips': true, 'check_payouts': true},
          'counts': {'pending_loans': 0, 'to_disburse': 0, 'payment_slips': 0, 'payouts_to_check': 0},
        });
      });
      await signIn(tester);
      expect(find.byKey(const Key('bo-home')), findsOneWidget);
      expect(find.byKey(const Key('bo-reviews')), role == 1 ? findsOneWidget : findsNothing);
      expect(find.byKey(const Key('log-trip')), findsNothing);
      expect(find.byKey(const Key('client-greeting')), findsNothing);
      expect(rig.backend.requests.map((r) => r.action).toSet(), {'login', 'bo_summary'});
    });
  }

  testWidgets('a stored token the server rejects goes back to sign-in', (tester) async {
    final saved = StoredSession('old', AppUser.fromJson(FakeBackend.user(10, 2, 'staff')));
    final rig = await startApp(tester, session: saved, setup: (b) {
      b.handlers['whoami'] = (_) => FakeBackend.json(401, {'status': 'error', 'message': 'Invalid or expired token'});
    });
    expect(find.byKey(const Key('sign-in')), findsOneWidget);
    expect(find.textContaining('session has ended'), findsOneWidget);
    expect(rig.store.session, isNull);
  });

  testWidgets('an account whose role changed follows the server', (tester) async {
    final saved = StoredSession('t', AppUser.fromJson(FakeBackend.user(10, 2, 'staff')));
    await startApp(tester, session: saved, setup: (b) {
      b.handlers['whoami'] = (_) => FakeBackend.ok(FakeBackend.user(10, 6, 'back_office'));
    });
    expect(find.byKey(const Key('bo-home')), findsOneWidget);
    expect(find.byKey(const Key('log-trip')), findsNothing);
  });

  testWidgets('officer starting offline keeps the saved account and is told', (tester) async {
    final saved = StoredSession('t', AppUser.fromJson(FakeBackend.user(10, 2, 'staff', 'Ruth')));
    final rig = TestRig(session: saved)..backend.offline = true;
    rig.services.auth.start();
    await tester.pumpWidget(NsimbiApp(services: rig.services));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('log-trip')), findsOneWidget);
    expect(find.textContaining('You are offline'), findsOneWidget);
  });

  group('trip entry', () {
    Future<TestRig> openTripForm(WidgetTester tester) async {
      final saved = StoredSession('t', AppUser.fromJson(FakeBackend.user(10, 2, 'staff', 'Ruth')));
      final rig = await startApp(tester, session: saved, setup: (b) {
        b.loginAs(10, 2, 'staff', 'Ruth');
        b.emptyOfficerData();
        b.acceptTrips();
      });
      await tester.tap(find.byKey(const Key('log-trip')));
      await tester.pumpAndSettle();
      return rig;
    }

    Future<void> fillAndSave(WidgetTester tester) async {
      await tester.enterText(find.byKey(const Key('trip-amount')), '3000');
      await tester.enterText(find.byKey(const Key('trip-destination')), 'Nakawa market');
      await tester.scrollUntilVisible(find.byKey(const Key('trip-save')), 200, scrollable: find.descendant(of: find.byKey(const Key('trip-form-list')), matching: find.byType(Scrollable)).first);
      await tester.tap(find.byKey(const Key('trip-save')));
      await tester.pumpAndSettle();
    }

    testWidgets('empty form shows what is missing and sends nothing', (tester) async {
      final rig = await openTripForm(tester);
      await tester.scrollUntilVisible(find.byKey(const Key('trip-save')), 200, scrollable: find.descendant(of: find.byKey(const Key('trip-form-list')), matching: find.byType(Scrollable)).first);
      await tester.tap(find.byKey(const Key('trip-save')));
      await tester.pumpAndSettle();
      expect(find.text('Enter the amount you paid.'), findsOneWidget);
      expect(find.text('Enter where you went.'), findsOneWidget);
      expect(rig.backend.sent('officer_add_travel_log'), isEmpty);
    });

    testWidgets('online: confirmed as saved only after the server answers', (tester) async {
      final rig = await openTripForm(tester);
      await fillAndSave(tester);
      expect(find.text('Saved'), findsOneWidget);
      expect(find.text('Pending sync'), findsNothing);
      final sent = rig.backend.sent('officer_add_travel_log').single.body;
      expect(sent['amount'], 3000);
      expect(sent['transport'], 'boda');
      expect(sent.containsKey('officer_id'), isFalse);
      expect(sent['client_key'], isNotEmpty);
      expect(rig.services.trips.forOwner(10), isEmpty);
    });

    testWidgets('offline: clearly labelled pending sync, kept on the phone', (tester) async {
      final rig = await openTripForm(tester);
      rig.backend.offline = true;
      await fillAndSave(tester);
      expect(find.text('Saved on this phone'), findsOneWidget);
      expect(find.text('Pending sync'), findsWidgets);
      expect(find.text('Saved'), findsNothing);
      expect(rig.services.trips.forOwner(10), hasLength(1));
    });

    testWidgets('server field errors appear on the form', (tester) async {
      final rig = await openTripForm(tester);
      rig.backend.handlers['officer_add_travel_log'] = (_) => FakeBackend.json(422, {
            'status': 'error',
            'message': 'Please check the highlighted fields.',
            'errors': {'destination': 'Destination is not allowed.'},
          });
      await fillAndSave(tester);
      expect(find.text('Destination is not allowed.'), findsOneWidget);
      expect(find.text('Saved'), findsNothing);
      // Nothing was stored on the server, so nothing is left pending either.
      expect(rig.services.trips.forOwner(10), isEmpty);
    });
  });

  testWidgets('weekly plan: the week is shown and a plan can be started', (tester) async {
    final saved = StoredSession('t', AppUser.fromJson(FakeBackend.user(10, 2, 'staff')));
    await startApp(tester, session: saved, setup: (b) {
      b.loginAs(10, 2, 'staff');
      b.emptyOfficerData();
    });
    await tester.tap(find.text("This week's plan"));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('plan-week')), findsOneWidget);
    expect(find.text('This week'), findsOneWidget);
    expect(find.byKey(const Key('plan-edit')), findsOneWidget);
    await tester.tap(find.byKey(const Key('plan-edit')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('plan-save')));
    await tester.pumpAndSettle();
    expect(find.text('Add at least one planned day.'), findsOneWidget);
  });
}
