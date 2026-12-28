import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nsimbi_impact/startup/models.dart';

import 'fakes.dart';
import 'role_ui_test.dart' show startApp, signIn;

Map<String, dynamic> startupData({bool approved = true, bool canApply = false, List<Map<String, dynamic>>? loans}) => {
  'startup': {
    'company_name': 'Alpha Ltd',
    'ceo_name': 'Grace Namuli',
    'phone': '0772 000111',
    'email': 'alpha@example.test',
    'company_location': 'Ntinda',
    'district': 'Kampala',
    'status': approved ? 'active' : 'pending',
    'approved': approved,
    'can_apply': canApply,
  },
  'loans':
      loans ??
      [
        {
          'id': 41, 'loan_type': 'standard', 'type_label': 'Standard loan', 'amount': 500000, 'interest_rate': 12, 'months': 3,
          'paid': 200000, 'pending_payments': 50000, 'balance': 360000, 'due_date': '2026-11-20', 'applied_on': '2026-08-01',
          'status': 'OVERDUE', 'can_pay': true, 'rejection_reason': '',
        },
        {
          'id': 12, 'loan_type': 'lpo', 'type_label': 'LPO financing', 'amount': 100000, 'interest_rate': 10, 'months': 1,
          'paid': 110000, 'pending_payments': 0, 'balance': 0, 'due_date': '', 'applied_on': '2025-01-01',
          'status': 'CLEARED', 'can_pay': false, 'rejection_reason': '',
        },
      ],
  'payments': [
    {'id': 7, 'loan_id': 41, 'amount': 50000, 'date': '2026-12-01', 'status': 'PENDING', 'review_note': ''},
    {'id': 6, 'loan_id': 41, 'amount': 30000, 'date': '2026-11-01', 'status': 'REJECTED', 'review_note': 'Slip unreadable'},
    {'id': 5, 'loan_id': 41, 'amount': 200000, 'date': '2026-10-01', 'status': 'APPROVED', 'review_note': ''},
  ],
  'loan_types': [
    {'code': 'standard', 'label': 'Standard loan', 'document': '', 'hint': 'Working capital or another purpose. Attachments are optional.'},
    {'code': 'lpo', 'label': 'LPO financing', 'document': 'Local Purchase Order (LPO)', 'hint': 'Attach the LPO the business received from its buyer.'},
    {'code': 'asset', 'label': 'Asset financing', 'document': 'Supplier invoice or pro-forma', 'hint': 'x'},
  ],
  'periods': [
    for (var m = 1; m <= 36; m++) {'months': m, 'rate': m == 1 ? 10 : (m <= 6 ? 12 : 2.8 * m)},
  ],
  'payment_methods': [],
  'districts': ['Gulu', 'Kampala', 'Wakiso'],
};

Map<String, dynamic> esoData() => {
  'eso': {'name': 'Hub Uganda'},
  'startups': [
    {
      'id': 3, 'company_name': 'Beta Ltd', 'ceo_name': 'Joel', 'phone': '0700 111222', 'location': 'Gulu town', 'district': 'Gulu',
      'sector': 'Shea', 'status': 'pending', 'review_note': '', 'registered_on': '2026-12-01',
    },
    {
      'id': 2, 'company_name': 'Gamma Ltd', 'ceo_name': 'Ann', 'phone': '', 'location': 'Lira', 'district': '', 'sector': '',
      'status': 'rejected', 'review_note': 'NIN does not match the ID', 'registered_on': '2026-10-01',
    },
  ],
  'document_types': [
    {'code': 'startup_national_id', 'label': 'National ID of the founder / CEO', 'required': true, 'hint': 'Optional.'},
    {'code': 'startup_authority', 'label': 'Proof you may borrow for this business', 'required': true, 'hint': 'Optional.'},
    {'code': 'startup_tin', 'label': 'URA TIN certificate', 'required': false, 'hint': 'Optional.'},
  ],
  'districts': ['Gulu', 'Kampala'],
  'password_min_length': 8,
};

Future<void> scrollTo(WidgetTester tester, Key key, {String list = 'startup-apply-list'}) async {
  await tester.scrollUntilVisible(find.byKey(key), 200, scrollable: find.descendant(of: find.byKey(Key(list)), matching: find.byType(Scrollable)).first);
  await tester.pumpAndSettle();
}

/// Back to the top of a form (scrollTo only scrolls down).
Future<void> toTop(WidgetTester tester, String list) async {
  await tester.drag(find.byKey(Key(list)), const Offset(0, 10000));
  await tester.pumpAndSettle();
}

Future<void> tapKey(WidgetTester tester, String key, {String list = 'startup-apply-list'}) async {
  await scrollTo(tester, Key(key), list: list);
  await tester.tap(find.byKey(Key(key)));
  await tester.pumpAndSettle();
}

Future<void> enter(WidgetTester tester, String key, String text, {String list = 'startup-apply-list'}) async {
  await scrollTo(tester, Key(key), list: list);
  await tester.enterText(find.byKey(Key(key)), text);
  await tester.pumpAndSettle();
}

void main() {
  group('startup', () {
    Future<TestRig> start(WidgetTester tester, Map<String, dynamic> data) => startApp(tester, setup: (b) {
      b.loginAs(40, 5, 'startup', 'Grace');
      b.handlers['startup_get'] = (_) => FakeBackend.ok(data);
    });

    testWidgets('home shows the loan, balance, payments waiting and only startup actions', (tester) async {
      final rig = await start(tester, startupData());
      await signIn(tester);
      expect(find.text('Alpha Ltd'), findsOneWidget);
      expect(find.text('Overdue'), findsWidgets);
      expect(find.text('Balance UGX 360,000'), findsOneWidget);
      expect(find.byKey(const Key('startup-pending')), findsOneWidget);
      expect(find.byKey(const Key('action-startup-pay')), findsOneWidget);
      expect(find.byKey(const Key('action-startup-apply')), findsNothing);
      await tester.scrollUntilVisible(find.byKey(const Key('startup-payment-6')), 200);
      expect(find.textContaining('Slip unreadable'), findsOneWidget);
      expect(find.text('Not accepted'), findsOneWidget);
      // Only the startup's own action: no member, officer or ESO requests.
      expect(rig.backend.requests.map((r) => r.action).toSet(), {'login', 'startup_get'});
    });

    testWidgets('the next payment and what is late are shown when the server sends them', (tester) async {
      final account = startupData();
      (account['loans'] as List).first
        ..['due_date'] = '2027-02-24'
        ..['next_payment'] = '2027-01-24'
        ..['late_amount'] = 120000;
      await start(tester, account);
      await signIn(tester);
      expect(find.text('Next Payment: 24 Jan 2027'), findsOneWidget);
      expect(find.text('Overdue: UGX 120,000'), findsOneWidget);
      expect(find.text('Final Due Date: 24 Feb 2027'), findsOneWidget);
    });

    testWidgets('not yet approved: told so, and cannot apply', (tester) async {
      await start(tester, startupData(approved: false, loans: []));
      await signIn(tester);
      expect(find.textContaining('waiting for approval'), findsOneWidget);
      expect(find.byKey(const Key('action-startup-apply')), findsNothing);
      expect(find.text('No loans yet.'), findsOneWidget);
    });

    testWidgets('pay sends startup_pay_loan for the current loan with the slip', (tester) async {
      final rig = await start(tester, startupData());
      rig.backend.handlers['startup_pay_loan'] = (_) => FakeBackend.json(201, {'status': 'success', 'message': 'Payment sent with your slip.'});
      await signIn(tester);
      await tester.tap(find.byKey(const Key('action-startup-pay')));
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const Key('pay-amount')), '40,000');
      await tapKey(tester, 'photo-camera', list: 'pay-form-list');
      await tapKey(tester, 'pay-send', list: 'pay-form-list');
      final sent = rig.backend.sent('startup_pay_loan').single.body;
      expect(sent['loan_id'], 41);
      expect(sent['amount'], 40000);
      expect(sent['slip_base64'], isNotEmpty);
      expect(sent.keys, isNot(contains('client_id')));
      expect(rig.backend.sent('pay_loan'), isEmpty);
      expect(find.text('Payment sent with your slip.'), findsOneWidget);
    });

    testWidgets('apply: LPO needs its photo; the application carries type, period and photos', (tester) async {
      final rig = await start(tester, startupData(canApply: true, loans: []));
      rig.backend.handlers['startup_request_loan'] = (_) =>
          FakeBackend.json(201, {'status': 'success', 'message': 'Your application was sent.', 'data': {'loan_id': 90}});
      await signIn(tester);
      await tester.tap(find.byKey(const Key('action-startup-apply')));
      await tester.pumpAndSettle();

      await tapKey(tester, 'startup-type-lpo');
      await enter(tester, 'startup-apply-amount', '1,200,000');
      await tapKey(tester, 'startup-apply-period');
      await tester.tap(find.text('3 months · 12% interest').last);
      await tester.pumpAndSettle();
      expect(find.textContaining('UGX 1,344,000 to repay'), findsOneWidget);
      await enter(tester, 'startup-apply-party', 'Buyer Ltd');
      await tapKey(tester, 'startup-apply-send');
      expect(find.text('Please check the highlighted fields.'), findsOneWidget);
      // The form is long and built lazily: scroll down to each message in turn.
      final list = find.descendant(of: find.byKey(const Key('startup-apply-list')), matching: find.byType(Scrollable)).first;
      for (final message in [
        'Tell us the reason for the loan.',
        'Tell us the growth or impact you expect from the loan.',
        'Tell us if you have any other loans right now.',
      ]) {
        await tester.scrollUntilVisible(find.text(message), 200, scrollable: list);
        expect(find.text(message), findsOneWidget);
      }
      await scrollTo(tester, const Key('startup-apply-send'));
      expect(find.textContaining('Attach a photo of the Local Purchase Order (LPO).'), findsOneWidget);
      expect(find.textContaining('Please confirm'), findsOneWidget);
      expect(rig.backend.sent('startup_request_loan'), isEmpty);

      await tapKey(tester, 'attach-photo-gallery');
      expect(find.byKey(const Key('startup-attachment-0')), findsOneWidget);
      await toTop(tester, 'startup-apply-list');
      await enter(tester, 'startup-apply-notes', 'Order of 40 chairs');
      await enter(tester, 'startup-apply-impact', 'Deliver the order and win a second buyer');
      await tapKey(tester, 'startup-apply-other-loans-yes');
      await enter(tester, 'startup-apply-other-loans-details', 'Stanbic, 8M left, 900k a month');
      await tapKey(tester, 'startup-apply-confirm');
      await tapKey(tester, 'startup-apply-send');
      final sent = rig.backend.sent('startup_request_loan').single.body;
      expect(sent['notes'], 'Order of 40 chairs');
      expect(sent['expected_impact'], 'Deliver the order and win a second buyer');
      expect(sent['has_existing_loans'], 'yes');
      expect(sent['existing_loans_details'], 'Stanbic, 8M left, 900k a month');
      expect(sent['loan_type'], 'lpo');
      expect(sent['amount'], 1200000);
      expect(sent['months'], 3);
      expect(sent['financing_party'], 'Buyer Ltd');
      expect((sent['attachments'] as List).single, containsPair('file_name', 'slip.png'));
      expect(find.text('Application sent'), findsWidgets);
    });

    testWidgets("the server's refusal is shown, nothing is claimed sent", (tester) async {
      final rig = await start(tester, startupData(canApply: true, loans: []));
      rig.backend.handlers['startup_request_loan'] = (_) =>
          FakeBackend.json(422, {'status': 'error', 'message': 'You already have an open loan or application (#41, PENDING).'});
      await signIn(tester);
      await tester.tap(find.byKey(const Key('action-startup-apply')));
      await tester.pumpAndSettle();
      await enter(tester, 'startup-apply-amount', '200000');
      await tapKey(tester, 'startup-apply-period');
      await tester.tap(find.text('3 months · 12% interest').last);
      await tester.pumpAndSettle();
      await enter(tester, 'startup-apply-notes', 'Working capital');
      await enter(tester, 'startup-apply-impact', 'Grow monthly sales');
      await tapKey(tester, 'startup-apply-other-loans-no');
      await tapKey(tester, 'startup-apply-confirm');
      await tapKey(tester, 'startup-apply-send');
      expect(find.textContaining('already have an open loan'), findsOneWidget);
      expect(find.text('Application sent'), findsNothing);
    });

    testWidgets('contact details: checked, and only the four contact fields are sent', (tester) async {
      final rig = await start(tester, startupData());
      rig.backend.handlers['startup_update_contact'] = (_) => FakeBackend.ok({});
      await signIn(tester);
      await tester.tap(find.byKey(const Key('action-startup-contact')));
      await tester.pumpAndSettle();
      expect(find.text('Grace Namuli'), findsOneWidget);
      await tester.enterText(find.byKey(const Key('startup-contact-email')), 'not-an-email');
      await tester.enterText(find.byKey(const Key('startup-contact-district')), 'Atlantis');
      await tester.tap(find.byKey(const Key('startup-contact-save')));
      await tester.pumpAndSettle();
      expect(find.text('Enter a valid email address.'), findsOneWidget);
      expect(find.text('Choose a district from the list.'), findsOneWidget);
      expect(rig.backend.sent('startup_update_contact'), isEmpty);

      await tester.enterText(find.byKey(const Key('startup-contact-email')), 'new@alpha.test');
      await tester.enterText(find.byKey(const Key('startup-contact-district')), 'Wak');
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('district-option-Wakiso')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('startup-contact-save')));
      await tester.pumpAndSettle();
      final sent = rig.backend.sent('startup_update_contact').single.body;
      expect(sent..remove('action'), {'phone': '0772 000111', 'email': 'new@alpha.test', 'company_location': 'Ntinda', 'district': 'Wakiso'});
    });
  });

  group('ESO', () {
    Future<TestRig> start(WidgetTester tester) => startApp(tester, setup: (b) {
      b.loginAs(50, 7, 'eso', 'Hub');
      b.handlers['eso_get'] = (_) => FakeBackend.ok(esoData());
    });

    testWidgets('lists its startups with status, and nothing about loans', (tester) async {
      final rig = await start(tester);
      await signIn(tester);
      expect(find.text('Hub Uganda'), findsOneWidget);
      expect(find.text('Beta Ltd'), findsOneWidget);
      expect(find.text('Waiting for approval'), findsOneWidget);
      expect(find.text('NIN does not match the ID'), findsOneWidget);
      expect(find.textContaining('UGX'), findsNothing);
      expect(find.textContaining('Balance'), findsNothing);
      expect(rig.backend.requests.map((r) => r.action).toSet(), {'login', 'eso_get'});
    });

    testWidgets('register a startup: checked first, then sent with documents', (tester) async {
      final rig = await start(tester);
      rig.backend.handlers['eso_add_startup'] = (_) => FakeBackend.json(201, {
        'status': 'success',
        'message': 'The startup was registered. Our team will review it.',
        'data': {'startup_id': 9},
      });
      await signIn(tester);
      await tester.tap(find.byKey(const Key('eso-add-startup')));
      await tester.pumpAndSettle();
      const list = 'eso-form-list';
      await tapKey(tester, 'eso-form-send', list: list);
      expect(rig.backend.sent('eso_add_startup'), isEmpty);
      expect(find.text("Enter the startup's name."), findsOneWidget);
      await scrollTo(tester, const Key('doc-startup_national_id-photo-camera'), list: list);
      expect(find.text('Attach this document.'), findsWidgets);
      await toTop(tester, list);

      final values = {
        'company_name': 'Delta Ltd', 'company_location': 'Gulu town', 'description': 'Shea butter',
        'ceo_name': 'Jane Founder', 'phone': '0772 123987', 'email': 'jane@delta.test', 'ceo_nin': 'cf12345678901a',
        'username': 'deltaltd', 'password': 'Long-pass-9', 'password_confirm': 'Long-pass-9',
      };
      for (final e in values.entries) {
        await enter(tester, 'eso-form-${e.key}', e.value, list: list);
      }
      await tapKey(tester, 'doc-startup_national_id-photo-gallery', list: list);
      await tapKey(tester, 'doc-startup_authority-photo-camera', list: list);
      await tapKey(tester, 'eso-form-send', list: list);

      final sent = rig.backend.sent('eso_add_startup').single.body;
      expect(sent['company_name'], 'Delta Ltd');
      expect(sent['ceo_nin'], 'CF12345678901A');
      expect(sent['password'], 'Long-pass-9');
      expect((sent['documents'] as Map).keys, {'startup_national_id', 'startup_authority'});
      expect(sent.keys, isNot(contains('eso_id')));
      expect(find.text('Startup registered'), findsWidgets);
    });

    testWidgets("the server's field errors show on the fields", (tester) async {
      final rig = await start(tester);
      rig.backend.handlers['eso_add_startup'] = (_) => FakeBackend.json(422, {
        'status': 'error',
        'message': 'Please check the highlighted fields.',
        'errors': {'username': 'That username is already taken.'},
      });
      await signIn(tester);
      await tester.tap(find.byKey(const Key('eso-add-startup')));
      await tester.pumpAndSettle();
      const list = 'eso-form-list';
      final values = {
        'company_name': 'Delta Ltd', 'company_location': 'Gulu', 'description': 'Shea', 'ceo_name': 'Jane', 'phone': '0772 123987',
        'email': 'jane@delta.test', 'ceo_nin': 'CF12345678901A', 'username': 'taken', 'password': 'Long-pass-9', 'password_confirm': 'Long-pass-9',
      };
      for (final e in values.entries) {
        await enter(tester, 'eso-form-${e.key}', e.value, list: list);
      }
      await tapKey(tester, 'doc-startup_national_id-photo-gallery', list: list);
      await tapKey(tester, 'doc-startup_authority-photo-gallery', list: list);
      await tapKey(tester, 'eso-form-send', list: list);
      expect(rig.backend.sent('eso_add_startup'), hasLength(1));
      await scrollTo(tester, const Key('eso-form-username'), list: list);
      expect(find.text('That username is already taken.'), findsOneWidget);
      expect(find.text('Startup registered'), findsNothing);
    });
  });

  group('checks', () {
    test('loan rules match the server', () {
      final lpo = FinancingType({'code': 'lpo', 'label': 'LPO financing', 'document': 'Local Purchase Order (LPO)', 'hint': ''});
      const p = LoanPeriod(3, 12);
      const r = 'Stock', i = 'More sales';
      expect(validateStartupLoan(amountText: '999', period: p, type: lpo, attachments: 1, reason: r, impact: i), contains('amount'));
      expect(validateStartupLoan(amountText: '5000', period: null, type: lpo, attachments: 1, reason: r, impact: i), contains('months'));
      expect(validateStartupLoan(amountText: '5000', period: p, type: lpo, attachments: 0, reason: r, impact: i), contains('attachments'));
      expect(validateStartupLoan(amountText: '5000', period: p, type: lpo, attachments: 6, reason: r, impact: i), contains('attachments'));
      expect(validateStartupLoan(amountText: '5000', period: p, type: lpo, attachments: 1, reason: ' ', impact: i), contains('notes'));
      expect(validateStartupLoan(amountText: '5000', period: p, type: lpo, attachments: 1, reason: r, impact: ''), contains('expected_impact'));
      expect(validateStartupLoan(amountText: '5,000', period: p, type: lpo, attachments: 1, reason: r, impact: i), isEmpty);
      expect(p.interestOn(100000), 12000);
    });

    test('ESO form rules match startup_application_read', () {
      Map<String, String> ok() => {
        'company_name': 'A', 'ceo_name': 'B', 'company_location': 'C', 'description': 'D', 'ceo_nin': 'CM12345678901X',
        'phone': '0772123456', 'email': 'a@b.co', 'username': 'abc', 'password': 'abcdefgh', 'password_confirm': 'abcdefgh',
      };
      expect(validateEsoStartup(ok(), passwordMin: 8, districts: const []), isEmpty);
      expect(validateEsoStartup(ok()..['ceo_nin'] = 'AB12345678901X', passwordMin: 8, districts: const []), contains('ceo_nin'));
      expect(validateEsoStartup(ok()..['tin'] = '123', passwordMin: 8, districts: const []), contains('tin'));
      expect(validateEsoStartup(ok()..['password_confirm'] = 'x', passwordMin: 8, districts: const []), contains('password_confirm'));
      expect(validateEsoStartup(ok()..['username'] = 'a b', passwordMin: 8, districts: const []), contains('username'));
      expect(validateEsoStartup(ok()..['year_started'] = '1900', passwordMin: 8, districts: const []), contains('year_started'));
    });
  });
}
