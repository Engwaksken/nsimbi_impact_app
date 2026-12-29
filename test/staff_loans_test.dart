import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nsimbi_impact/api/api_client.dart';
import 'package:nsimbi_impact/app.dart';
import 'package:nsimbi_impact/auth/session_store.dart';
import 'package:nsimbi_impact/auth/user.dart';
import 'package:nsimbi_impact/client/models.dart';

import 'backoffice_test.dart' show caps, pendingLoans, summary;
import 'client_features_test.dart' show scrollTo, tapHome;
import 'fakes.dart';

/// Staff members: a salary loan and a business loan on one account.

Map<String, dynamic> staffMember({String status = 'NONE', bool canApply = true, int open = 0, String kind = '', String purpose = ''}) => {
  'loan_id': 61, 'fname': 'Moses', 'lname': 'Member', 'account_type': 'staff', 'can_apply': canApply, 'open_loans': open,
  'loan_kind': kind, 'loan_purpose': purpose, 'loan_status': status, 'loan_balance': status == 'OUTSTANDING' ? 330000 : 0,
  'approved_amount': 345000, 'monthly_installment': 110000, 'nin': 'CM800', 'business_name': 'Moses Boutique',
};

Map<String, dynamic> _product(int id, String name) => {
  'id': id, 'name': name, 'description': '', 'term_label': '3 months', 'interest_rate': 5,
  'minimum_amount': 10000, 'maximum_amount': 0, 'processing_fee': 0, 'penalty_note': '', 'repayment_frequency': 'monthly',
};

Map<String, dynamic> _terms({bool salaryOpen = true, Map<String, String> business = const {}}) => {
  'products': [_product(1, 'Staff Quick')],
  'fee_note': '',
  'staff': {
    'kinds': [
      {'purpose': 'salary', 'label': 'Salary loan', 'open': salaryOpen, 'limit': 1000000, 'products': [_product(1, 'Staff Quick')]},
      {'purpose': 'business', 'label': 'Business loan', 'open': true, 'limit': 0, 'products': [_product(2, 'Shop Growth')]},
    ],
    'business': business,
    'business_types': ['Farming', 'Retail shop'],
    'business_periods': ['1 - 2 years'],
    'business_sales': ['100,000 - 500,000', '500,000 - 1M'],
    'phone': '0701000222', 'bank_name': '', 'bank_account': '',
  },
};

Future<TestRig> openStaff(WidgetTester tester, Map<String, dynamic> me, {Map<String, dynamic>? terms, List<Map<String, dynamic>> loans = const []}) async {
  final rig = TestRig(session: StoredSession('tok-11', AppUser.fromJson(FakeBackend.user(11, 4, 'client', 'Moses'))));
  final b = rig.backend;
  b.loginAs(11, 4, 'client', 'Moses');
  b.handlers['get_client'] = (_) => FakeBackend.ok(me);
  b.handlers['get_loans'] = (_) => FakeBackend.json(200, {'status': 'success', 'loans': loans});
  b.handlers['get_loan_terms'] = (_) => FakeBackend.ok(terms ?? _terms());
  b.handlers['request_loan'] = (_) => FakeBackend.json(200, {'status': 'success', 'message': 'Application sent.', 'data': {'loan_id': 9}});
  rig.services.auth.start();
  await tester.pumpWidget(NsimbiApp(services: rig.services));
  await tester.pumpAndSettle();
  return rig;
}

Future<void> tapApply(WidgetTester tester, String key) async {
  await scrollTo(tester, find.byKey(Key(key)), 'apply-list');
  await tester.tap(find.byKey(Key(key)));
  await tester.pumpAndSettle();
}

Future<void> _type(WidgetTester tester, String key, String text) async {
  await scrollTo(tester, find.byKey(Key(key)), 'apply-list');
  await tester.enterText(find.byKey(Key(key)), text);
}

Future<void> _choose(WidgetTester tester, String key, String item) async {
  await tapApply(tester, key);
  await tester.tap(find.text(item).last);
  await tester.pumpAndSettle();
}

Future<void> _story(WidgetTester tester, String amount) async {
  await _type(tester, 'apply-amount', amount);
  await _type(tester, 'apply-reason', 'Stock');
  await _type(tester, 'apply-impact', 'Growth');
  await tapApply(tester, 'apply-other-loans-no');
}

void main() {
  test('rules: business details only for a business loan, payout details always', () {
    expect(validateStaffLoan(purpose: 'salary', fields: const {'phone': '0701000222'}, method: payoutMobileMoney), isEmpty);
    expect(validateStaffLoan(purpose: 'salary', fields: const {}, method: null).keys, ['loan_method']);
    expect(validateStaffLoan(purpose: 'salary', fields: const {}, method: payoutBank).keys, ['bank_name', 'bank_account']);
    expect(validateStaffLoan(purpose: 'business', fields: const {'phone': '0701000222'}, method: payoutMobileMoney).keys, staffBusinessFields);
  });

  test('may apply: the server says for staff, the loan says for clients', () {
    expect(canApplyNow({'loan_status': 'OUTSTANDING', 'can_apply': true}), isTrue);
    expect(canApplyNow({'loan_status': 'NONE', 'can_apply': false}), isFalse);
    expect(canApplyNow({'loan_status': 'OUTSTANDING'}), isFalse);
    expect(canApplyNow({'loan_status': 'CLEARED'}), isTrue);
  });

  testWidgets('salary loan: the limit is checked, then it is sent without business details', (tester) async {
    final rig = await openStaff(tester, staffMember());
    expect(find.byKey(const Key('tab-credit')), findsNothing); // the credit score is for clients
    await tapHome(tester, 'action-apply');
    expect(find.byKey(const Key('apply-amount')), findsNothing); // choose the kind first
    await tapApply(tester, 'kind-salary');
    expect(find.text('Staff Quick'), findsOneWidget);
    expect(find.text('Shop Growth'), findsNothing);

    await _story(tester, '1,000,001');
    await tapApply(tester, 'apply-send');
    expect(rig.backend.sent('request_loan'), isEmpty);
    await scrollTo(tester, find.text('Choose how you want to receive the money.'), 'apply-list');
    await tapApply(tester, 'payout-mobile');
    expect(tester.widget<TextField>(find.byKey(const Key('apply-phone'))).controller!.text, '0701000222');
    await tester.drag(find.byKey(const Key('apply-list')), const Offset(0, 10000));
    await tester.pumpAndSettle();
    await scrollTo(tester, find.textContaining('The most you can request for a salary loan is'), 'apply-list');

    await _type(tester, 'apply-amount', '400,000');
    await tapApply(tester, 'apply-send');
    final body = rig.backend.sent('request_loan').single.body;
    expect(body['loan_purpose'], 'salary');
    expect(body['product_id'], 1);
    expect(body['amount'], 400000);
    expect(body['loan_method'], 'Mobile Money');
    expect(body['phone'], '0701000222');
    expect(body.containsKey('business_name'), isFalse);
    expect(body.containsKey('bank_account'), isFalse);
    expect(find.text('Application sent'), findsWidgets);
  });

  testWidgets('with a salary loan running, only a business loan can be chosen', (tester) async {
    final rig = await openStaff(
      tester,
      staffMember(status: 'OUTSTANDING', open: 1, kind: 'Salary loan', purpose: 'salary'),
      terms: _terms(salaryOpen: false),
    );
    expect(find.text('Salary loan · Loan balance'), findsOneWidget);
    await tapHome(tester, 'action-apply');
    expect(tester.widget<RadioListTile<String>>(find.byKey(const Key('kind-salary'))).enabled, isFalse);
    expect(find.text('Shop Growth'), findsOneWidget); // business is chosen already

    await _story(tester, '500000');
    await tapApply(tester, 'payout-bank');
    await tapApply(tester, 'apply-send');
    expect(rig.backend.sent('request_loan'), isEmpty);
    await tester.drag(find.byKey(const Key('apply-list')), const Offset(0, 10000));
    await tester.pumpAndSettle();
    await scrollTo(tester, find.text('Enter the name of the business.'), 'apply-list');

    await _type(tester, 'apply-business_name', 'Moses Boutique');
    await _choose(tester, 'apply-business_type', 'Retail shop');
    await _type(tester, 'apply-business_location', 'Nakawa');
    await _choose(tester, 'apply-business_period', '1 - 2 years');
    await _choose(tester, 'apply-business_sales_last', '500,000 - 1M');
    await _choose(tester, 'apply-business_sales_prev', '100,000 - 500,000');
    await _type(tester, 'apply-bank_name', 'Centenary');
    await _type(tester, 'apply-bank_account', '0012345');
    await tapApply(tester, 'apply-send');
    final body = rig.backend.sent('request_loan').single.body;
    expect({for (final f in ['loan_purpose', 'loan_method', 'bank_name', 'bank_account', ...staffBusinessFields]) f: body[f]}, {
      'loan_purpose': 'business', 'loan_method': 'Bank Transfer', 'bank_name': 'Centenary', 'bank_account': '0012345',
      'business_name': 'Moses Boutique', 'business_type': 'Retail shop', 'business_location': 'Nakawa', 'business_period': '1 - 2 years',
      'business_sales_last': '500,000 - 1M', 'business_sales_prev': '100,000 - 500,000',
    });
    expect(body['product_id'], 2);
    expect(body.containsKey('phone'), isFalse);
  });

  testWidgets('business details from last time are filled in', (tester) async {
    await openStaff(tester, staffMember(), terms: _terms(business: {'business_name': 'Moses Boutique', 'business_type': 'Bookshop', 'business_period': '1 - 2 years'}));
    await tapHome(tester, 'action-apply');
    await tapApply(tester, 'kind-business');
    await scrollTo(tester, find.text('Moses Boutique'), 'apply-list');
    await scrollTo(tester, find.text('Bookshop'), 'apply-list'); // kept though it is not on the list
    expect(tester.takeException(), isNull);
  });

  testWidgets('with both loans: apply explains, and home leads to both', (tester) async {
    await openStaff(
      tester,
      staffMember(status: 'OUTSTANDING', canApply: false, open: 2, kind: 'Salary loan', purpose: 'salary'),
      loans: [
        {'loan_id': 61, 'loan_kind': 'Salary loan', 'loan_purpose': 'salary', 'loan_status': 'OUTSTANDING', 'loan_amount': 300000, 'loan_balance': 330000, 'approved_amount': 345000},
        {'loan_id': 62, 'loan_kind': 'Business loan', 'loan_purpose': 'business', 'loan_status': 'OUTSTANDING', 'loan_amount': 500000, 'loan_balance': 550000, 'approved_amount': 575000},
      ],
    );
    await tapHome(tester, 'action-apply');
    expect(find.textContaining('You already have a salary loan and a business loan'), findsOneWidget);
    await tapHome(tester, 'action-open-loans');
    expect(find.text('Salary loan'), findsOneWidget);
    await scrollTo(tester, find.byKey(const Key('loan-pay-62')), 'loans-list');
    expect(find.text('Business loan'), findsOneWidget);
  });

  testWidgets('staff details are read-only in the profile', (tester) async {
    await openStaff(tester, staffMember());
    await tester.tap(find.byKey(const Key('tab-profile')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('action-profile')), findsNothing);
    await scrollTo(tester, find.text('To change your details, contact the Nsimbi office.'), 'profile-tab-list');
    expect(find.text('Next of Kin'), findsNothing);
  });

  testWidgets('admin review shows the business, its limit and the other open loan', (tester) async {
    final rig = TestRig(session: StoredSession('tok-1', AppUser.fromJson(FakeBackend.user(1, 1, 'back_office', 'Ada'))));
    final b = rig.backend;
    b.loginAs(1, 1, 'back_office', 'Ada');
    summary(b, caps());
    pendingLoans(b);
    final before = b.handlers['bo_pending_loans']!;
    b.handlers['bo_pending_loans'] = (req) {
      final base = RegExp(r'"client_type":"member"');
      final raw = before(req);
      return RawResponse(200, raw.body.replaceFirst(base,
          '"client_type":"member","loan_purpose":"business","other_open_loans":"#61 (salary loan, outstanding, balance UGX 330,000)",'
          '"business":[{"label":"Business name","value":"Moses Boutique"}]').replaceFirst('"loan_limit":0', '"loan_limit":825000'));
    };
    rig.services.auth.start();
    await tester.pumpWidget(NsimbiApp(services: rig.services));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('bo-reviews')));
    await tester.pumpAndSettle();
    expect(find.textContaining('Staff member - business'), findsOneWidget);
    await tester.tap(find.byKey(const Key('review-22')));
    await tester.pumpAndSettle();
    expect(find.textContaining('#61 (salary loan'), findsOneWidget);
    expect(find.text('UGX 825,000'), findsOneWidget);
    await tester.scrollUntilVisible(find.text('Moses Boutique'), 150,
        scrollable: find.descendant(of: find.byKey(const Key('review-form')), matching: find.byType(Scrollable)).first);
  });
}
