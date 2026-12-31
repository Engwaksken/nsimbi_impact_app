import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nsimbi_impact/staff/models.dart' show shortDate;

import 'fakes.dart';
import 'role_ui_test.dart' show startApp, signIn;

Map<String, dynamic> caps({bool review = true, bool disburse = true, bool slips = true, bool checks = true}) => {
  'review_loans': review,
  'edit_loans': review,
  'review_topups': review,
  'disburse': disburse,
  'payment_slips': slips,
  'check_payouts': checks,
};

void summary(FakeBackend b, Map<String, dynamic> c, {int pending = 2, int toDisburse = 1, int slips = 0, int checks = 3}) {
  b.handlers['bo_summary'] = (_) => FakeBackend.ok({
    'caps': c,
    'counts': {
      'pending_loans': pending,
      'loans_to_edit': 5,
      'pending_topups': 1,
      'to_disburse': toDisburse,
      'payment_slips': slips,
      'payouts_to_check': checks,
    },
  });
}

void pendingLoans(FakeBackend b) {
  b.handlers['bo_pending_loans'] = (_) => FakeBackend.ok({
    'loans': [
      {
        'id': 21, 'borrower': 'Cara Client', 'client_type': 'customer', 'phone': '0772000111', 'status': 'PENDING',
        'applied_on': '2026-12-10', 'amount': 500000, 'requested_amount': 500000, 'system_amount': 400000, 'loan_limit': 800000,
        'term': '3 months', 'product': 'Three months', 'min_amount': 50000, 'max_amount': 1000000, 'reason': 'Stock for December',
        'expected_impact': 'More sales', 'info_status': '', 'info_request': '', 'info_response': '',
        'has_existing_loans': 'yes', 'existing_loans_details': 'SACCO, 200,000 left',
        'makes_offer': true, 'nin': 'CM900', 'nin_verified': false,
        'repayment_record': {
          'level': 'late', 'label': 'Late now',
          'text': 'Behind by UGX 100,000 on loan #12, 27 days late now. 1 of 2 payments due so far were late; the longest delay was 27 days.',
        },
      },
      {
        'id': 22, 'borrower': 'Moses Member', 'client_type': 'member', 'phone': '', 'status': 'INFO_PROVIDED',
        'applied_on': '2026-12-11', 'amount': 300000, 'requested_amount': 300000, 'system_amount': 0, 'loan_limit': 0,
        'term': '3 months', 'product': 'Three months', 'min_amount': 50000, 'max_amount': 1000000, 'reason': 'School fees',
        'expected_impact': '', 'info_status': 'provided', 'info_request': 'Payslip', 'info_response': 'Attached',
        'makes_offer': false, 'nin': '', 'nin_verified': true,
      },
    ],
    'officers': [
      {'id': 3, 'name': 'Esther Kayondo'},
      {'id': 4, 'name': 'Otto Officer'},
    ],
  });
  b.handlers['bo_review_loan'] = (req) => FakeBackend.json(200, {'status': 'success', 'message': 'Loan #${req.body['loan_id']} approved.', 'data': {}});
}

void editableLoans(FakeBackend b) {
  final products = [
    {'id': 1, 'name': 'Three months', 'min_amount': 50000, 'max_amount': 1000000, 'term': '3 months'},
    {'id': 2, 'name': 'Six months business loan', 'min_amount': 100000, 'max_amount': 3000000, 'term': '6 months'},
  ];
  b.handlers['bo_editable_loans'] = (_) => FakeBackend.ok({
    'loans': [
      {
        'id': 21, 'borrower': 'Cara Client', 'client_type': 'customer', 'phone': '0772000111', 'status': 'OFFERED', 'amount': 450000,
        'requested_amount': 500000, 'term': '3 months', 'product_id': 1, 'product': 'Three months', 'reason': 'Stock for December',
        'applied_on': '2026-12-10', 'makes_offer': true, 'products': products,
      },
      {
        'id': 40, 'borrower': 'Alpha Ltd', 'client_type': 'startup', 'phone': '', 'status': 'APPROVED', 'amount': 2000000,
        'requested_amount': 2000000, 'term': '6 months', 'product_id': 0, 'product': '', 'reason': 'Equipment',
        'applied_on': '2026-12-01', 'makes_offer': false, 'products': [],
      },
    ],
  });
  b.handlers['bo_edit_loan'] = (_) => FakeBackend.json(200, {
    'status': 'success',
    'message': 'Loan updated. The client has been sent the new offer to accept or reject.',
    'data': {'status': 'OFFERED', 'offered': true},
  });
}

void pendingTopups(FakeBackend b) {
  b.handlers['bo_pending_topups'] = (_) => FakeBackend.ok({
    'topups': [
      {
        'id': 7, 'loan_id': 31, 'borrower': 'Moses Member', 'client_type': 'member', 'phone': '0700111222', 'status': 'INFO_PROVIDED',
        'amount': 150000, 'months': 2, 'current_amount': 1000000, 'current_balance': 960000, 'due_date': '2027-01-14',
        'requested_on': '2026-12-12', 'notes': 'More stock', 'info_request': 'Payslip', 'officer_response': 'Seen and attached',
      },
    ],
    'officers': [
      {'id': 3, 'name': 'Esther Kayondo'},
    ],
  });
  b.handlers['bo_review_topup'] = (_) => FakeBackend.json(200, {'status': 'success', 'message': 'Top-up request rejected.', 'data': null});
}

/// Every back-office list with one or two rows (for the layout check).
void backOfficeData(FakeBackend b) {
  summary(b, caps(), slips: 1);
  pendingLoans(b);
  editableLoans(b);
  pendingTopups(b);
  b.handlers['bo_disbursements'] = (_) => FakeBackend.ok({
    'loans': [
      {'id': 22, 'borrower': 'Moses Member Kizza', 'client_type': 'member', 'phone': '0700111222', 'amount': 3000000, 'processing_fee': 100000,
       'net_payout': 2900000, 'term': '12 months', 'pay_to': 'mobile_money MTN 0700111222'},
    ],
    'topups': [
      {'id': 5, 'loan_id': 31, 'borrower': 'Moses Member', 'client_type': 'member', 'phone': '', 'amount': 200000, 'months': 2, 'current_balance': 1060000},
    ],
    'methods': [
      {'code': 'cash', 'label': 'Cash'},
      {'code': 'bank_transfer', 'label': 'Bank Transfer'},
      {'code': 'mobile_money', 'label': 'Mobile Money'},
    ],
  });
  b.handlers['bo_payment_slips'] = (_) => FakeBackend.ok({
    'slips': [
      {'id': 41, 'loan_id': 31, 'borrower': 'Moses Member', 'client_type': 'member', 'phone': '', 'amount': 100000, 'loan_balance': 960000,
       'sent_on': '2026-12-12', 'method': 'Mobile Money', 'reference': 'TX9', 'has_slip': true},
    ],
  });
  b.handlers['bo_payouts'] = (_) => FakeBackend.ok({
    'loans': [
      {'id': 51, 'borrower': 'Moses Member', 'client_type': 'member', 'phone': '', 'amount': 100000, 'balance': 110000,
       'status': 'OUTSTANDING', 'approved_on': '2026-10-01', 'applied_on': '2026-10-01', 'has_payment': true},
    ],
    'methods': [
      {'code': 'bank_transfer', 'label': 'Bank Transfer'},
      {'code': 'mobile_money', 'label': 'Mobile Money'},
      {'code': 'cash', 'label': 'Cash'},
    ],
  });
}

Future<void> openTile(WidgetTester tester, String key) async {
  await tester.tap(find.byKey(Key(key)));
  await tester.pumpAndSettle();
}

Future<void> confirmDialog(WidgetTester tester) async {
  await tester.tap(find.byKey(const Key('bo-confirm')));
  await tester.pumpAndSettle();
}

/// Scrolls the open screen's list (built lazily) to [text], then taps it.
Future<void> tapTextVisible(WidgetTester tester, String text) async {
  final page = find.byWidgetPredicate((w) => w is Scrollable && w.axisDirection == AxisDirection.down).first;
  await tester.scrollUntilVisible(find.text(text), 150, scrollable: page);
  await tester.pumpAndSettle();
  await tester.tap(find.text(text));
  await tester.pumpAndSettle();
}

/// Scrolls the open screen's list (built lazily) to [key], then taps it.
Future<void> tapVisible(WidgetTester tester, String key) async {
  final page = find.byWidgetPredicate((w) => w is Scrollable && w.axisDirection == AxisDirection.down).first;
  await tester.scrollUntilVisible(find.byKey(Key(key)), 150, scrollable: page);
  await tester.pumpAndSettle();
  await tester.tap(find.byKey(Key(key)));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('an admin sees every job with what is waiting', (tester) async {
    await startApp(tester, setup: (b) {
      b.loginAs(1, 1, 'back_office', 'Ada');
      summary(b, caps());
    });
    await signIn(tester);
    expect(find.text('Hello, Ada'), findsOneWidget);
    for (final k in ['bo-reviews', 'bo-disburse', 'bo-slips', 'bo-checks']) {
      expect(find.byKey(Key(k)), findsOneWidget);
    }
    expect(find.byKey(const Key('bo-dates')), findsNothing, reason: 'this server cannot correct dates');
    expect(find.text('2 waiting'), findsOneWidget);
    expect(find.text('1 waiting'), findsNWidgets(2)); // top-ups and payouts
    expect(find.text('Nothing waiting'), findsOneWidget);
  });

  testWidgets('an admin edits a loan: the product limits are checked and the new product sent', (tester) async {
    final rig = await startApp(tester, setup: (b) {
      b.loginAs(1, 1, 'back_office');
      summary(b, caps());
      editableLoans(b);
    });
    await signIn(tester);
    expect(find.text('5 loans not yet paid out'), findsOneWidget);
    await openTile(tester, 'bo-edits');
    expect(find.text('Offer sent to the client'), findsOneWidget);
    await openTile(tester, 'edit-40');
    expect(find.byKey(const Key('edit-product')), findsNothing, reason: 'startup loans keep their terms');
    await tester.pageBack();
    await tester.pumpAndSettle();

    await openTile(tester, 'edit-21');
    expect(find.textContaining('the client gets a new offer'), findsOneWidget);
    await tester.enterText(find.byKey(const Key('edit-amount')), '2,000,000');
    await tapVisible(tester, 'edit-save');
    expect(find.text('Three months allows at most UGX 1,000,000.'), findsOneWidget);

    await tapVisible(tester, 'edit-product');
    await tester.tap(find.text('Six months business loan · 6 months').last);
    await tester.pumpAndSettle();
    await tapVisible(tester, 'edit-save');
    expect(find.textContaining('will be sent a new offer of UGX 2,000,000'), findsOneWidget);
    await confirmDialog(tester);
    final body = rig.backend.sent('bo_edit_loan').single.body;
    expect(body, containsPair('loan_id', 21));
    expect(body, containsPair('amount', 2000000));
    expect(body, containsPair('product_id', 2));
    expect(body, containsPair('reason', 'Stock for December'));
    expect(find.text('Loan updated. The client has been sent the new offer to accept or reject.'), findsOneWidget);
  });

  testWidgets('an admin reviews a top-up: rejecting needs a reason', (tester) async {
    final rig = await startApp(tester, setup: (b) {
      b.loginAs(1, 1, 'back_office');
      summary(b, caps());
      pendingTopups(b);
    });
    await signIn(tester);
    await openTile(tester, 'bo-topups');
    expect(find.text('Information sent'), findsOneWidget);
    await openTile(tester, 'topup-review-7');
    expect(find.text('Seen and attached'), findsOneWidget);
    await tester.scrollUntilVisible(find.byKey(const Key('topup-decision')), 150,
        scrollable: find.byWidgetPredicate((w) => w is Scrollable && w.axisDirection == AxisDirection.down).first);
    await tester.ensureVisible(find.byKey(const Key('topup-decision')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Reject'));
    await tester.pumpAndSettle();
    await tapVisible(tester, 'topup-send');
    expect(find.text('Give the client a reason.'), findsOneWidget);
    await tester.enterText(find.byKey(const Key('topup-reason')), 'Balance too high');
    await tapVisible(tester, 'topup-send');
    await confirmDialog(tester);
    final body = rig.backend.sent('bo_review_topup').single.body;
    expect(body, containsPair('topup_id', 7));
    expect(body, containsPair('decision', 'reject'));
    expect(body, containsPair('reason', 'Balance too high'));
    expect(find.text('Top-up request rejected.'), findsOneWidget);
  });

  testWidgets('reviewers see how the client has repaid before', (tester) async {
    await startApp(tester, setup: (b) {
      b.loginAs(1, 1, 'back_office');
      summary(b, caps());
      pendingLoans(b);
    });
    await signIn(tester);
    await openTile(tester, 'bo-reviews');
    expect(find.text('Late now'), findsOneWidget);
    await openTile(tester, 'review-21');
    expect(find.textContaining('27 days late now'), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();
    // A server that does not send the record yet: the page still opens.
    await openTile(tester, 'review-22');
    expect(find.byKey(const Key('repayment-record')), findsNothing);
  });

  testWidgets('an accountant does not review loans', (tester) async {
    await startApp(tester, setup: (b) {
      b.loginAs(2, 6, 'back_office');
      summary(b, caps(review: false));
    });
    await signIn(tester);
    expect(find.byKey(const Key('bo-reviews')), findsNothing);
    expect(find.byKey(const Key('bo-edits')), findsNothing);
    expect(find.byKey(const Key('bo-topups')), findsNothing);
    expect(find.byKey(const Key('bo-disburse')), findsOneWidget);
  });

  testWidgets('a customer offer needs the NIN checked, then sends the custom amount', (tester) async {
    final rig = await startApp(tester, setup: (b) {
      b.loginAs(1, 1, 'back_office');
      summary(b, caps());
      pendingLoans(b);
    });
    await signIn(tester);
    await openTile(tester, 'bo-reviews');
    expect(find.text('Cara Client'), findsOneWidget);
    expect(find.text('Waiting for information'), findsNothing);
    expect(find.text('Information sent'), findsOneWidget);

    await openTile(tester, 'review-21');
    expect(find.text('UGX 800,000'), findsOneWidget); // the loan limit, for staff
    expect(find.text('Yes: SACCO, 200,000 left'), findsOneWidget); // other loans the borrower has
    await tapTextVisible(tester, 'Approve');
    await tapVisible(tester, 'offer-custom');
    await tester.enterText(find.byKey(const Key('offer-amount')), '1,500,000');
    await tapVisible(tester, 'review-send');
    expect(find.text('Three months allows at most UGX 1,000,000.'), findsOneWidget);

    await tester.enterText(find.byKey(const Key('offer-amount')), '450,000');
    await tapVisible(tester, 'review-send');
    expect(find.text("Check the client's NIN before sending an offer."), findsOneWidget);
    expect(rig.backend.sent('bo_review_loan'), isEmpty);

    await tapVisible(tester, 'nin-checked');
    await tapVisible(tester, 'review-send');
    expect(find.textContaining('will be offered UGX 450,000'), findsOneWidget);
    await confirmDialog(tester);

    final body = rig.backend.sent('bo_review_loan').single.body;
    expect(body['loan_id'], 21);
    expect(body['decision'], 'approve');
    expect(body['offer_choice'], 'custom');
    expect(body['custom_amount'], 450000);
    expect(body['nin_verified'], true);
    // Back on the list, which is loaded again, with the server's message.
    expect(find.text('Loan #21 approved.'), findsOneWidget);
    expect(rig.backend.sent('bo_pending_loans').length, 2);
  });

  testWidgets('asking for information needs an officer and details; rejecting needs a reason', (tester) async {
    final rig = await startApp(tester, setup: (b) {
      b.loginAs(1, 1, 'back_office');
      summary(b, caps());
      pendingLoans(b);
    });
    await signIn(tester);
    await openTile(tester, 'bo-reviews');
    await openTile(tester, 'review-22');
    expect(find.text('Attached'), findsOneWidget);
    expect(find.text('Not asked'), findsOneWidget); // applied before the other-loans question

    await tapTextVisible(tester, 'Reject');
    await tapVisible(tester, 'review-send');
    expect(find.text('Give the client a reason.'), findsOneWidget);

    await tester.tap(find.text('Ask'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('info-details')), 'Bank statement');
    await tapVisible(tester, 'review-send');
    expect(find.text('Choose the loan officer who will follow up.'), findsOneWidget);
    await tester.tap(find.byKey(const Key('info-officer')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Otto Officer').last);
    await tester.pumpAndSettle();
    await tapVisible(tester, 'review-send');
    await confirmDialog(tester);
    final body = rig.backend.sent('bo_review_loan').single.body;
    expect(body, containsPair('decision', 'request_info'));
    expect(body, containsPair('officer_id', 4));
    expect(body, containsPair('info_details', 'Bank statement'));
  });

  testWidgets('a payout is recorded with its method; a server refusal is shown', (tester) async {
    var refuse = false;
    final rig = await startApp(tester, setup: (b) {
      b.loginAs(2, 6, 'back_office');
      summary(b, caps(review: false));
      b.handlers['bo_disbursements'] = (_) => FakeBackend.ok({
        'loans': [
          {'id': 22, 'borrower': 'Moses Member', 'client_type': 'member', 'phone': '0700111222', 'amount': 300000, 'processing_fee': 10000,
           'net_payout': 290000, 'term': '3 months', 'pay_to': 'mobile_money'},
        ],
        'topups': [
          {'id': 5, 'loan_id': 31, 'borrower': 'Moses Member', 'client_type': 'member', 'phone': '', 'amount': 200000, 'months': 2, 'current_balance': 1060000},
        ],
        'methods': [
          {'code': 'cash', 'label': 'Cash'},
          {'code': 'bank_transfer', 'label': 'Bank Transfer'},
          {'code': 'mobile_money', 'label': 'Mobile Money'},
        ],
      });
      b.handlers['bo_disburse'] = (req) => refuse
          ? FakeBackend.json(409, {'status': 'error', 'message': 'This loan is not awaiting disbursement', 'data': null})
          : FakeBackend.json(200, {'status': 'success', 'message': 'Loan #22 paid out. Reference: MM-1.', 'data': {}});
    });
    await signIn(tester);
    await openTile(tester, 'bo-disburse');
    expect(find.text('UGX 290,000'), findsOneWidget);
    expect(find.byKey(const Key('topup-5')), findsOneWidget);

    await openTile(tester, 'payout-22');
    expect(find.text('0700111222'), findsOneWidget);
    await tapVisible(tester, 'disburse-send');
    expect(find.text('Choose how the money was sent.'), findsOneWidget);

    await tapVisible(tester, 'method-mobile_money');
    await tester.enterText(find.byKey(const Key('disburse-reference')), 'MM-1');
    refuse = true;
    await tapVisible(tester, 'disburse-send');
    await confirmDialog(tester);
    expect(find.text('This loan is not awaiting disbursement'), findsOneWidget);
    expect(find.byKey(const Key('disburse-form')), findsOneWidget);

    refuse = false;
    await tapVisible(tester, 'disburse-send');
    await confirmDialog(tester);
    final body = rig.backend.sent('bo_disburse').last.body;
    expect(body, containsPair('kind', 'loan'));
    expect(body, containsPair('id', 22));
    expect(body, containsPair('method', 'mobile_money'));
    expect(body, containsPair('reference', 'MM-1'));
    // This server does not take a date: none is asked for or sent.
    expect(find.byKey(const Key('disburse-date')), findsNothing);
    expect(body.containsKey('paid_on'), isFalse);
    expect(find.text('Loan #22 paid out. Reference: MM-1.'), findsOneWidget);
  });

  testWidgets('a payout can be dated before the request once entered late is ticked', (tester) async {
    // Requested on the 10th of last month, paid out on the 5th.
    final now = DateTime.now();
    String two(int n) => n.toString().padLeft(2, '0');
    final month = DateTime(now.year, now.month - 1);
    final asked = '${month.year}-${two(month.month)}-10';
    final rig = await startApp(tester, setup: (b) {
      b.loginAs(2, 6, 'back_office');
      summary(b, caps(review: false));
      b.handlers['bo_disbursements'] = (_) => FakeBackend.ok({
        'loans': [
          {'id': 22, 'borrower': 'Moses Member', 'client_type': 'member', 'phone': '', 'amount': 300000, 'processing_fee': 0,
           'net_payout': 300000, 'term': '3 months', 'pay_to': '', 'applied_on': asked},
        ],
        'topups': [],
        'methods': [
          {'code': 'cash', 'label': 'Cash'},
        ],
        'paid_on': true,
      });
      b.handlers['bo_disburse'] = (_) => FakeBackend.json(200, {'status': 'success', 'message': 'Loan #22 paid out.', 'data': {}});
    });
    await signIn(tester);
    await openTile(tester, 'bo-disburse');
    await openTile(tester, 'payout-22');

    Future<void> pickFifth() async {
      await tapVisible(tester, 'disburse-date');
      await tester.tap(find.byTooltip('Previous month'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('5'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('OK'));
      await tester.pumpAndSettle();
    }

    expect(find.text('Today'), findsOneWidget);
    await pickFifth(); // before the request: the 5th cannot be tapped, so today is kept
    expect(find.text(shortDate(now)), findsOneWidget);
    await tapVisible(tester, 'entered-late');
    await pickFifth();
    expect(find.text('Today'), findsNothing);
    await tapVisible(tester, 'entered-late'); // unticked: the early date is dropped
    expect(find.text('Today'), findsOneWidget);
    await tapVisible(tester, 'entered-late');
    await pickFifth();
    await tapVisible(tester, 'method-cash');
    await tapVisible(tester, 'disburse-send');
    expect(find.textContaining('Their repayment period starts on that date.'), findsOneWidget);
    await confirmDialog(tester);
    final body = rig.backend.sent('bo_disburse').single.body;
    expect(body, containsPair('paid_on', '${month.year}-${two(month.month)}-05'));
    expect(body, containsPair('entered_late', true));
  });

  testWidgets('a wrong payout date is found and corrected, with a reason', (tester) async {
    final rig = await startApp(tester, setup: (b) {
      b.loginAs(1, 1, 'back_office');
      summary(b, {...caps(), 'correct_payouts': true});
      b.handlers['bo_paid_out'] = (_) => FakeBackend.ok({
        'loans': [
          {'id': 54, 'loan_id': 54, 'borrower': 'Moses Member', 'client_type': 'member', 'amount': 100000, 'paid_on': '2026-03-20',
           'requested_on': '2026-03-10', 'due_on': '2026-06-20', 'can_move_due': true},
        ],
        'topups': [
          {'id': 7, 'loan_id': 54, 'borrower': 'Moses Member', 'client_type': 'member', 'amount': 50000, 'paid_on': '2026-04-20',
           'requested_on': '2026-04-10', 'due_on': '2026-06-20', 'can_move_due': false},
        ],
      });
      b.handlers['bo_correct_payout_date'] = (_) => FakeBackend.json(200, {'status': 'success', 'message': 'Loan #54: payout date saved.', 'data': {}});
    });
    await signIn(tester);
    await tester.scrollUntilVisible(find.byKey(const Key('bo-dates')), 200);
    await tester.pumpAndSettle();
    await openTile(tester, 'bo-dates');
    await tester.enterText(find.byKey(const Key('paid-search')), 'moses');
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pumpAndSettle();
    expect(rig.backend.sent('bo_paid_out').last.body, containsPair('q', 'moses'));

    await openTile(tester, 'paid-topup-7');
    expect(find.byKey(const Key('correct-move-due')), findsNothing, reason: 'a top-up does not set the due date');
    await tester.pageBack();
    await tester.pumpAndSettle();

    await openTile(tester, 'paid-loan-54');
    await tapVisible(tester, 'correct-send');
    expect(find.text('Choose the correct date.'), findsOneWidget);
    await tapVisible(tester, 'correct-date');
    await tester.tap(find.text('12'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();
    await tapVisible(tester, 'correct-send');
    expect(find.text('Give the reason for the change.'), findsOneWidget);
    await tester.enterText(find.byKey(const Key('correct-reason')), 'Bank statement');
    await tapVisible(tester, 'correct-send');
    expect(find.textContaining('The balance and due date stay the same.'), findsOneWidget);
    await confirmDialog(tester);
    final body = rig.backend.sent('bo_correct_payout_date').single.body;
    expect(body, containsPair('kind', 'loan'));
    expect(body, containsPair('id', 54));
    expect(body, containsPair('date', '2026-03-12'));
    expect(body, containsPair('was', '2026-03-20'));
    expect(body, containsPair('entered_late', false));
    expect(body.containsKey('move_due'), isFalse);
    expect(find.text('Loan #54: payout date saved.'), findsOneWidget);
  });

  testWidgets('a slip is approved at the amount it shows, or rejected with a reason', (tester) async {
    final rig = await startApp(tester, setup: (b) {
      b.loginAs(2, 6, 'back_office');
      summary(b, caps(review: false), slips: 1);
      b.handlers['bo_payment_slips'] = (_) => FakeBackend.ok({
        'slips': [
          {'id': 41, 'loan_id': 31, 'borrower': 'Moses Member', 'client_type': 'member', 'phone': '', 'amount': 100000, 'loan_balance': 960000,
           'sent_on': '2026-12-12', 'method': 'Mobile Money', 'reference': 'TX9', 'has_slip': true},
        ],
      });
      b.handlers['bo_payment_slip_file'] = (_) => FakeBackend.ok({'mime': 'application/pdf', 'base64': 'JVBERi0='});
      b.handlers['bo_review_slip'] = (_) => FakeBackend.json(200, {'status': 'success', 'message': 'Payment approved.', 'data': {}});
    });
    await signIn(tester);
    await openTile(tester, 'bo-slips');
    await openTile(tester, 'slip-41');
    await tapVisible(tester, 'slip-show');
    expect(find.text('This slip is a PDF. Open it on the website.'), findsOneWidget);

    await tapVisible(tester, 'slip-reject');
    expect(find.text('Give the client a reason for rejecting the payment.'), findsOneWidget);
    expect(rig.backend.sent('bo_review_slip'), isEmpty);

    await tester.enterText(find.byKey(const Key('slip-amount')), '90,000');
    await tapVisible(tester, 'slip-approve');
    expect(find.text('UGX 90,000 comes off loan #31.'), findsOneWidget);
    await confirmDialog(tester);
    final body = rig.backend.sent('bo_review_slip').single.body;
    expect(body, containsPair('decision', 'approve'));
    expect(body, containsPair('approved_amount', 90000));
    expect(find.text('Payment approved.'), findsOneWidget);
  });

  testWidgets('a loan with repayments cannot be moved back; another can, with a reason', (tester) async {
    final rig = await startApp(tester, setup: (b) {
      b.loginAs(2, 6, 'back_office');
      summary(b, caps(review: false));
      b.handlers['bo_payouts'] = (_) => FakeBackend.ok({
        'loans': [
          {'id': 51, 'borrower': 'Moses Member', 'client_type': 'member', 'phone': '', 'amount': 100000, 'balance': 110000,
           'status': 'OUTSTANDING', 'approved_on': '2026-10-01', 'applied_on': '2026-10-01', 'has_payment': true},
          {'id': 52, 'borrower': 'Cara Client', 'client_type': 'customer', 'phone': '', 'amount': 100000, 'balance': 110000,
           'status': 'OUTSTANDING', 'approved_on': '2026-10-01', 'applied_on': '2026-10-01', 'has_payment': false},
        ],
        'methods': [
          {'code': 'cash', 'label': 'Cash'},
        ],
      });
      b.handlers['bo_answer_payout'] = (_) => FakeBackend.json(200, {'status': 'success', 'message': 'Moved back.', 'data': {}});
    });
    await signIn(tester);
    await openTile(tester, 'bo-checks');
    expect(find.text('Has repayments'), findsOneWidget);

    await openTile(tester, 'check-51');
    expect(find.text('This loan has repayments, so it cannot be moved back.'), findsOneWidget);
    await tester.tap(find.text('No'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('check-reason')), findsNothing);
    await tapVisible(tester, 'check-send');
    expect(find.text('Enter the date the money was sent and how it was sent.'), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();

    await openTile(tester, 'check-52');
    await tester.tap(find.text('No'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('check-reason')), 'Bank shows no transfer');
    await tapVisible(tester, 'check-send');
    await confirmDialog(tester);
    final body = rig.backend.sent('bo_answer_payout').single.body;
    expect(body, containsPair('loan_id', 52));
    expect(body, containsPair('decision', 'move_back'));
    expect(body, containsPair('reason', 'Bank shows no transfer'));
  });

  testWidgets('Esther sees office work on her officer home; other officers do not', (tester) async {
    await startApp(tester, setup: (b) {
      b.loginAs(3, 2, 'staff', 'Esther');
      summary(b, caps(review: false, slips: false));
    });
    await signIn(tester);
    expect(find.byKey(const Key('log-trip')), findsOneWidget);
    await tester.scrollUntilVisible(find.byKey(const Key('bo-disburse')), 200);
    expect(find.byKey(const Key('bo-checks')), findsOneWidget);
    expect(find.byKey(const Key('bo-slips')), findsNothing);
  });

  testWidgets('an officer the server refuses sees no office work and stays signed in', (tester) async {
    final rig = await startApp(tester, setup: (b) {
      b.loginAs(4, 2, 'staff', 'Otto');
      b.handlers['bo_summary'] = (_) => FakeBackend.json(403, {'status': 'error', 'message': 'This account cannot use this feature.'});
    });
    await signIn(tester);
    expect(find.byKey(const Key('log-trip')), findsOneWidget);
    expect(find.text('OFFICE WORK'), findsNothing);
    expect(rig.services.auth.user, isNotNull);
  });
}
