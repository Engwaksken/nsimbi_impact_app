import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nsimbi_impact/ui/change_password_screen.dart';

import 'fakes.dart';
import 'role_ui_test.dart' show startApp, signIn, clientData;
import 'startup_eso_test.dart' show startupData, esoData;

Future<void> fill(WidgetTester tester, String current, String next, String confirm) async {
  await tester.enterText(find.byKey(const Key('password-current_password')), current);
  await tester.enterText(find.byKey(const Key('password-new_password')), next);
  await tester.enterText(find.byKey(const Key('password-confirm_password')), confirm);
  await tester.tap(find.byKey(const Key('password-save')));
  await tester.pumpAndSettle();
}

void main() {
  // Every audience has the button.
  for (final c in [
    (role: 2, audience: 'staff', setup: (FakeBackend b) => b.emptyOfficerData()),
    (role: 3, audience: 'client', setup: clientData),
    (role: 5, audience: 'startup', setup: (FakeBackend b) => b.handlers['startup_get'] = (_) => FakeBackend.ok(startupData())),
    (role: 7, audience: 'eso', setup: (FakeBackend b) => b.handlers['eso_get'] = (_) => FakeBackend.ok(esoData())),
    (role: 6, audience: 'back_office', setup: (FakeBackend b) {}),
  ]) {
    testWidgets('${c.audience} can change their password', (tester) async {
      final rig = await startApp(tester, setup: (b) {
        b.loginAs(60, c.role, c.audience);
        c.setup(b);
        b.handlers['change_password'] = (_) => FakeBackend.json(200, {'status': 'success', 'message': 'Your password was changed.'});
      });
      await signIn(tester);
      await tester.tap(find.byKey(const Key('change-password')));
      await tester.pumpAndSettle();
      await fill(tester, 'Old-pass-1', 'New-pass-22', 'New-pass-22');
      final sent = rig.backend.sent('change_password').single.body;
      expect(sent..remove('action'), {'current_password': 'Old-pass-1', 'new_password': 'New-pass-22', 'confirm_password': 'New-pass-22'});
      expect(find.byKey(const Key('password-save')), findsNothing, reason: 'back on the home screen');
      expect(find.textContaining('Your password was changed'), findsOneWidget);
      expect(rig.services.auth.user, isNotNull, reason: 'still signed in');
    });
  }

  testWidgets('mistakes are shown before sending', (tester) async {
    final rig = await startApp(tester, setup: (b) => b.loginAs(60, 6, 'back_office'));
    await signIn(tester);
    await tester.tap(find.byKey(const Key('change-password')));
    await tester.pumpAndSettle();
    await fill(tester, '', 'short', 'short');
    expect(find.text('Enter your current password.'), findsOneWidget);
    expect(find.text('The new password needs at least 8 characters.'), findsOneWidget);
    await fill(tester, 'Old-pass-1', 'New-pass-22', 'New-pass-23');
    expect(find.text('The two new passwords are not the same.'), findsOneWidget);
    expect(rig.backend.sent('change_password'), isEmpty);
  });

  testWidgets('a wrong current password is shown on the field and keeps the session', (tester) async {
    final rig = await startApp(tester, setup: (b) {
      b.loginAs(60, 6, 'back_office');
      b.handlers['change_password'] = (_) => FakeBackend.json(422, {
        'status': 'error',
        'message': 'Please check the highlighted fields.',
        'errors': {'current_password': 'Your current password is incorrect.'},
      });
    });
    await signIn(tester);
    await tester.tap(find.byKey(const Key('change-password')));
    await tester.pumpAndSettle();
    await fill(tester, 'Wrong-pass', 'New-pass-22', 'New-pass-22');
    expect(find.text('Your current password is incorrect.'), findsOneWidget);
    expect(rig.services.auth.user, isNotNull);
  });

  testWidgets('too many tries: the server message is shown', (tester) async {
    await startApp(tester, setup: (b) {
      b.loginAs(60, 6, 'back_office');
      b.handlers['change_password'] = (_) =>
          FakeBackend.json(429, {'status': 'error', 'message': 'Too many wrong passwords. Please wait 15 minutes and try again.', 'errors': []});
    });
    await signIn(tester);
    await tester.tap(find.byKey(const Key('change-password')));
    await tester.pumpAndSettle();
    await fill(tester, 'Wrong-pass', 'New-pass-22', 'New-pass-22');
    expect(find.textContaining('Too many wrong passwords'), findsOneWidget);
  });

  test('rules match the server', () {
    expect(validatePasswordChange('a', 'abcdefgh', 'abcdefgh'), isEmpty);
    expect(validatePasswordChange('a', 'abcdefg', 'abcdefg'), contains('new_password'));
    expect(validatePasswordChange('a', 'a' * 73, 'a' * 73), contains('new_password'));
    expect(validatePasswordChange('abcdefgh', 'abcdefgh', 'abcdefgh'), contains('new_password'));
    expect(validatePasswordChange('a', 'abcdefgh', 'abcdefgX'), contains('confirm_password'));
  });
}
