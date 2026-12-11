import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nsimbi_impact/app.dart';
import 'package:nsimbi_impact/register/register_api.dart';
import 'package:nsimbi_impact/ui/district_field.dart';

import 'client_features_test.dart' show scrollTo;
import 'fakes.dart';

const _options = {
  'genders': ['Female', 'Male'],
  'business_types': ['Retail Shop', 'Tailoring', 'Other'],
  'business_periods': ['1 – 6 Months', '1 – 6 Years'],
  'revenue_ranges': ['10,000 – 50,000', '50,000 – 100,000'],
  'districts': ['Kampala', 'Wakiso'],
  'password_min_length': 8,
  'min_age': 18,
  'max_age': 100,
};

final _opts = RegisterOptions.fromJson(Map<String, dynamic>.from(_options));

Future<TestRig> openSignUp(WidgetTester tester, {void Function(FakeBackend b)? setup}) async {
  final rig = TestRig();
  rig.backend.handlers['register_options'] = (_) => FakeBackend.ok(Map<String, dynamic>.from(_options));
  setup?.call(rig.backend);
  rig.services.auth.start();
  await tester.pumpWidget(NsimbiApp(services: rig.services));
  await tester.pumpAndSettle();
  await tester.tap(find.byKey(const Key('sign-up')));
  await tester.pumpAndSettle();
  await tester.tap(find.byKey(const Key('consent-check')));
  await tester.pump();
  await tester.tap(find.byKey(const Key('consent-agree')));
  await tester.pumpAndSettle();
  return rig;
}

Future<void> enter(WidgetTester tester, String field, String text) async {
  final f = find.byKey(Key('reg-$field'));
  await scrollTo(tester, f, 'register-list');
  await tester.enterText(f, text);
  await tester.pump();
}

Future<void> choose(WidgetTester tester, String field, String item) async {
  final f = find.byKey(Key('reg-$field'));
  await scrollTo(tester, f, 'register-list');
  await tester.tap(f);
  await tester.pumpAndSettle();
  await tester.tap(find.text(item).last);
  await tester.pumpAndSettle();
}

Future<void> tapButton(WidgetTester tester, String key) async {
  await scrollTo(tester, find.byKey(Key(key)), 'register-list');
  await tester.tap(find.byKey(Key(key)));
  await tester.pumpAndSettle();
}

Future<void> fillStep1(WidgetTester tester) async {
  await enter(tester, 'fname', 'Amina');
  await enter(tester, 'lname', 'Nakato');
  await enter(tester, 'username', 'amina_n');
  await choose(tester, 'gender', 'Female');
  await enter(tester, 'dob', '15-06-1990');
  await enter(tester, 'phone', '0772 123456');
}

Future<void> fillStep2(WidgetTester tester) async {
  await enter(tester, 'business_name', 'Amina Shop');
  await choose(tester, 'business_type', 'Retail Shop');
  await enter(tester, 'location', 'Nansana');
  await enter(tester, 'district', 'Wakiso');
  await choose(tester, 'business_period', '1 – 6 Years');
  await choose(tester, 'amount_last', '10,000 – 50,000');
  await choose(tester, 'amount_this', '50,000 – 100,000');
  await enter(tester, 'nok_name', 'Sara');
  await enter(tester, 'nok_tel', '0701000000');
  await enter(tester, 'nok_rel', 'Sister');
  await enter(tester, 'nin', 'cm 1234 5678 abcd');
}

Future<void> addPhotos(WidgetTester tester) async {
  for (final f in ['image_url', 'id_front', 'id_back', 'business_front', 'business_inside']) {
    final camera = find.byKey(Key('$f-photo-camera'));
    await scrollTo(tester, camera, 'register-list');
    await tester.tap(camera);
    await tester.pumpAndSettle();
  }
  await enter(tester, 'password', 'Secret-pass1');
  await enter(tester, 'confirm', 'Secret-pass1');
}

void main() {
  group('rules', () {
    test('Uganda phone numbers in the usual forms', () {
      expect(normaliseUgPhone('0772 123456'), '+256772123456');
      expect(normaliseUgPhone('+256 772-123-456'), '+256772123456');
      expect(normaliseUgPhone('256772123456'), '+256772123456');
      expect(normaliseUgPhone('772123456'), '+256772123456');
      expect(normaliseUgPhone('07721234'), isNull);
      expect(normaliseUgPhone('+254772123456'), isNull);
    });

    test('NIN is 14 letters and numbers, typed any way', () {
      expect(normaliseNin(' cm 1234 5678 abcd '), 'CM12345678ABCD');
      final ok = validateRegisterStep2({'nin': 'cm12345678abcd'}, options: _opts);
      expect(ok.containsKey('nin'), isFalse);
      expect(validateRegisterStep2({'nin': 'CM1234'}, options: _opts), contains('nin'));
      expect(validateRegisterStep2({'nin': 'CM12345678AB-D'}, options: _opts), contains('nin'));
    });

    test('members must be 18 to 100', () {
      final today = DateTime(2026, 12, 10);
      Map<String, String> check(DateTime d) => validateRegisterStep1({}, dob: d, options: _opts, today: today);
      expect(check(DateTime(2008, 12, 10)).containsKey('dob'), isFalse, reason: '18 today');
      expect(check(DateTime(2008, 12, 11)), contains('dob'), reason: '18 tomorrow');
      expect(check(DateTime(1926, 12, 11)).containsKey('dob'), isFalse);
      expect(check(DateTime(1925, 12, 9)), contains('dob'));
    });

    test('district must come from the list', () {
      expect(validateRegisterStep2({'district': 'wakiso'}, options: _opts).containsKey('district'), isFalse);
      expect(validateRegisterStep2({'district': 'Atlantis'}, options: _opts), contains('district'));
    });

    test('password: the server minimum, at most 72 bytes, typed twice', () {
      Map<String, String> check(String p, String c) =>
          validateRegisterStep3(photos: {}, password: p, confirm: c, options: _opts);
      expect(check('short12', 'short12'), contains('password'));
      expect(check('a' * 73, 'a' * 73), contains('password'));
      expect(check('Secret-pass1', 'Secret-pass2'), contains('confirm'));
      expect(check('Secret-pass1', 'Secret-pass1').keys.toSet(), {'image_url', 'id_front', 'id_back', 'business_front', 'business_inside'},
          reason: 'only the photos are missing; the licence is optional');
    });
  });

  testWidgets('consent must be ticked before the form opens', (tester) async {
    final rig = TestRig();
    rig.backend.handlers['register_options'] = (_) => FakeBackend.ok(Map<String, dynamic>.from(_options));
    rig.services.auth.start();
    await tester.pumpWidget(NsimbiApp(services: rig.services));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('sign-up')));
    await tester.pumpAndSettle();
    expect(find.text('Data Consent Inform'), findsOneWidget);
    await tester.tap(find.byKey(const Key('consent-agree')));
    await tester.pumpAndSettle();
    expect(find.text('Please agree first to continue.'), findsOneWidget);
    expect(find.byKey(const Key('register-list')), findsNothing);
    expect(rig.backend.requests, isEmpty, reason: 'nothing is sent before agreeing');
  });

  testWidgets('three steps, checked one at a time, then one add_client with everything', (tester) async {
    final rig = await openSignUp(tester, setup: (b) {
      b.handlers['add_client'] = (_) => FakeBackend.json(200, {'status': 'success', 'message': 'Client registered successfully'});
    });
    expect(find.text('Step 1 of 3'), findsOneWidget);

    await tapButton(tester, 'reg-next');
    expect(find.text('First name is required'), findsOneWidget);
    expect(find.text('Step 1 of 3'), findsOneWidget);

    await fillStep1(tester);
    await tapButton(tester, 'reg-next');
    expect(find.text('Step 2 of 3'), findsOneWidget);

    await fillStep2(tester);
    await tapButton(tester, 'reg-next');
    expect(find.text('Step 3 of 3'), findsOneWidget);

    await tapButton(tester, 'reg-submit');
    expect(find.text('Please add this photo.'), findsWidgets);
    expect(rig.backend.sent('add_client'), isEmpty);

    await addPhotos(tester);
    expect(rig.photos.options.first, (front: true, maxSize: registrationPhotoSize), reason: 'selfie camera');
    expect(rig.photos.options[1].front, isFalse);
    await tapButton(tester, 'reg-submit');

    final req = rig.backend.sent('add_client').single;
    final body = req.body;
    expect(body['fname'], 'Amina');
    expect(body['username'], 'amina_n');
    expect(body['gender'], 'Female');
    expect(body['dob'], '15-06-1990');
    expect(body['phone'], '+256772123456');
    expect(body['nok_tel'], '+256701000000');
    expect(body['nin'], 'CM12345678ABCD');
    expect(body['district'], 'Wakiso');
    expect(body['amount_last'], '10,000 – 50,000');
    expect(body['business_period'], '1 – 6 Years');
    expect(body['password'], 'Secret-pass1');
    expect(body['business_photos'], '1');
    expect(base64Decode(body['id_front'] as String), FakePhotoSource.onePixelPng);
    expect(body.containsKey('license'), isFalse, reason: 'no licence photo was added');
    expect(req.headers.containsKey('Authorization'), isFalse);

    expect(find.text('Registration Successful'), findsOneWidget);
    await tester.tap(find.byKey(const Key('reg-done')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('sign-in')), findsOneWidget);
    final login = tester.widget<TextField>(find.descendant(of: find.byKey(const Key('login-field')), matching: find.byType(TextField)));
    expect(login.controller!.text, 'amina_n', reason: 'the new username is ready to sign in');
  });

  testWidgets('a server refusal opens the step with the field', (tester) async {
    await openSignUp(tester, setup: (b) {
      b.handlers['add_client'] = (_) => FakeBackend.json(409, {'status': 'error', 'message': 'NIN already exists'});
    });
    await fillStep1(tester);
    await tapButton(tester, 'reg-next');
    await fillStep2(tester);
    await tapButton(tester, 'reg-next');
    await addPhotos(tester);
    await tapButton(tester, 'reg-submit');
    expect(find.text('Step 2 of 3'), findsOneWidget);
    expect(find.text('NIN already exists'), findsWidgets);
    expect(find.text('Registration Successful'), findsNothing);
  });

  testWidgets('lost connection: says the account may exist; a duplicate next time says to sign in', (tester) async {
    late TestRig rig;
    rig = await openSignUp(tester, setup: (b) {
      b.handlers['add_client'] = (_) => FakeBackend.json(409, {'status': 'error', 'message': 'This username is already taken. Please choose another one.'});
    });
    await fillStep1(tester);
    await tapButton(tester, 'reg-next');
    await fillStep2(tester);
    await tapButton(tester, 'reg-next');
    await addPhotos(tester);
    rig.backend.offline = true;
    await tapButton(tester, 'reg-submit');
    expect(find.textContaining('could not confirm your registration'), findsOneWidget);
    expect(find.text('Registration Successful'), findsNothing);

    rig.backend.offline = false;
    await tapButton(tester, 'reg-submit');
    expect(find.text('Step 1 of 3'), findsOneWidget);
    expect(find.textContaining('probably created on the first try'), findsOneWidget);
  });

  testWidgets('the form needs the server choices; retry when they did not load', (tester) async {
    var fail = true;
    final rig = TestRig();
    rig.backend.handlers['register_options'] = (_) => fail
        ? FakeBackend.json(500, {'status': 'error', 'message': 'Something went wrong. Please try again.'})
        : FakeBackend.ok(Map<String, dynamic>.from(_options));
    rig.services.auth.start();
    await tester.pumpWidget(NsimbiApp(services: rig.services));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('sign-up')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('consent-check')));
    await tester.pump();
    await tester.tap(find.byKey(const Key('consent-agree')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('register-list')), findsNothing);
    fail = false;
    await tester.tap(find.text('Retry'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('register-list')), findsOneWidget);
  });

  testWidgets('back from step 2 keeps what was typed', (tester) async {
    await openSignUp(tester);
    await fillStep1(tester);
    await tapButton(tester, 'reg-next');
    await tester.tap(find.byTooltip('Back'));
    await tester.pumpAndSettle();
    expect(find.text('Step 1 of 3'), findsOneWidget);
    expect(find.text('amina_n'), findsOneWidget);
  });

  testWidgets('gender starts as Female and can be changed', (tester) async {
    final rig = await openSignUp(tester, setup: (b) {
      b.handlers['add_client'] = (_) => FakeBackend.json(200, {'status': 'success', 'message': 'ok'});
    });
    expect(find.descendant(of: find.byKey(const Key('reg-gender')), matching: find.text('Female')), findsOneWidget);

    // Not touching the gender field still passes step 1.
    await enter(tester, 'fname', 'Amina');
    await enter(tester, 'lname', 'Nakato');
    await enter(tester, 'username', 'amina_n');
    await enter(tester, 'dob', '15-06-1990');
    await enter(tester, 'phone', '0772 123456');
    await tapButton(tester, 'reg-next');
    expect(find.text('Step 2 of 3'), findsOneWidget);
    expect(rig.backend.sent('add_client'), isEmpty);

    await tester.tap(find.byTooltip('Back'));
    await tester.pumpAndSettle();
    await choose(tester, 'gender', 'Male');
    expect(find.descendant(of: find.byKey(const Key('reg-gender')), matching: find.text('Male')), findsOneWidget);
  });

  testWidgets('districts: tapping lists them all, typing narrows, the list button opens a searchable list', (tester) async {
    await openSignUp(tester);
    await fillStep1(tester);
    await tapButton(tester, 'reg-next');

    final field = find.byKey(const Key('reg-district'));
    await scrollTo(tester, field, 'register-list');
    await tester.tap(field);
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('district-option-Kampala')), findsOneWidget, reason: 'all districts before typing');
    expect(find.byKey(const Key('district-option-Wakiso')), findsOneWidget);

    await tester.enterText(field, 'wak');
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('district-option-Kampala')), findsNothing);
    await tester.tap(find.byKey(const Key('district-option-Wakiso')));
    await tester.pumpAndSettle();
    expect(find.descendant(of: field, matching: find.text('Wakiso')), findsOneWidget);

    await tester.tap(find.byKey(const Key('district-list')));
    await tester.pumpAndSettle();
    expect(find.text('2 districts'), findsOneWidget);
    expect(find.byIcon(Icons.check), findsOneWidget, reason: 'the chosen district is ticked');
    await tester.enterText(find.byKey(const Key('district-search')), 'kam');
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('district-pick-Wakiso')), findsNothing);
    await tester.tap(find.byKey(const Key('district-pick-Kampala')));
    await tester.pumpAndSettle();
    expect(find.descendant(of: field, matching: find.text('Kampala')), findsOneWidget);
  });

  test('districts are matched by start first, then anywhere, A to Z', () {
    final all = ['Wakiso', 'Kampala', 'Abim', 'Kasese', 'Mukono'];
    expect(matchDistricts(all, ''), ['Abim', 'Kampala', 'Kasese', 'Mukono', 'Wakiso']);
    expect(matchDistricts(all, 'k'), ['Kampala', 'Kasese', 'Mukono', 'Wakiso']);
    expect(matchDistricts(all, ' KAS '), ['Kasese']);
    expect(matchDistricts(all, 'zzz'), isEmpty);
  });
}
