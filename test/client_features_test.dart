import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nsimbi_impact/api/api_client.dart';
import 'package:nsimbi_impact/app.dart';
import 'package:nsimbi_impact/auth/session_store.dart';
import 'package:nsimbi_impact/auth/user.dart';
import 'package:nsimbi_impact/client/client_api.dart';
import 'package:nsimbi_impact/client/models.dart';
import 'package:nsimbi_impact/client/photo_source.dart';

import 'fakes.dart';

final _clientSession = StoredSession('tok-3', AppUser.fromJson(FakeBackend.user(3, 3, 'client', 'Amina')));

Map<String, dynamic> _client(String status, {int balance = 0, Map<String, dynamic>? offer, int pending = 0}) => {
      'loan_id': 41,
      'fname': 'Amina',
      'loan_status': status,
      'loan_balance': balance,
      'loan_limit': 500000,
      'credit_score': 7,
      'credit_score_exact': 7.4,
      'monthly_installment': 60000,
      'pending_payment_total': pending,
      'offer': offer,
    };

const _product = {
  'id': 5, 'name': 'Business Loan', 'description': '', 'term_label': '3 months', 'interest_rate': 5,
  'minimum_amount': 50000, 'maximum_amount': 2000000, 'processing_fee': 10000, 'penalty_note': '', 'repayment_frequency': 'monthly',
};

Future<TestRig> openClient(WidgetTester tester, Map<String, dynamic> client, {void Function(FakeBackend b)? setup}) async {
  final rig = TestRig(session: _clientSession);
  final b = rig.backend;
  b.loginAs(3, 3, 'client', 'Amina');
  b.handlers['get_client'] = (_) => FakeBackend.ok(client);
  b.handlers['get_loans'] = (_) => FakeBackend.json(200, {'status': 'success', 'loans': []});
  setup?.call(b);
  rig.services.auth.start();
  await tester.pumpWidget(NsimbiApp(services: rig.services));
  await tester.pumpAndSettle();
  return rig;
}

Future<void> scrollTo(WidgetTester tester, Finder target, String listKey) async {
  // Close the keyboard, as a person would, so the focused field stops pulling itself into view.
  FocusManager.instance.primaryFocus?.unfocus();
  await tester.pumpAndSettle();
  await tester.scrollUntilVisible(target, 200,
      scrollable: find.descendant(of: find.byKey(Key(listKey)), matching: find.byType(Scrollable)).first);
  // Built and on screen: now bring it fully into view.
  await tester.ensureVisible(target);
  await tester.pumpAndSettle();
}

/// Taps something on the member home, scrolling to it first (the home is
/// taller than the test screen, and the bottom bar covers its foot).
Future<void> tapHome(WidgetTester tester, String key) async {
  await scrollTo(tester, find.byKey(Key(key)), 'client-home-list');
  // Bring it to the middle, clear of the bottom bar.
  Scrollable.ensureVisible(tester.element(find.byKey(Key(key))), alignment: 0.5);
  await tester.pumpAndSettle();
  await tester.tap(find.byKey(Key(key)));
  await tester.pumpAndSettle();
}

void main() {
  group('rules', () {
    test('shillings parse with or without commas', () {
      expect(parseShillings('150,000'), 150000);
      expect(parseShillings(' 2500 '), 2500);
      expect(parseShillings('12.5'), isNull);
      expect(parseShillings(''), isNull);
    });

    test('loan amount must fit the product', () {
      final p = LoanProduct.fromJson(Map<String, dynamic>.from(_product));
      expect(validateLoanAmount('100000', null), 'Choose a loan.');
      expect(validateLoanAmount('', p), contains('Enter the amount'));
      expect(validateLoanAmount('20000', p), contains('starts at UGX 50,000'));
      expect(validateLoanAmount('3,000,000', p), contains('at most UGX 2,000,000'));
      expect(validateLoanAmount('300000', p), isNull);
      expect(validateLoanStory(' ', 'More sales').keys, ['loan_reason']);
      expect(validateLoanStory('Stock', '').keys, ['expected_impact']);
      expect(validateLoanStory('Stock', 'More sales'), isEmpty);
      expect(validateOtherLoans(null, '').keys, ['has_existing_loans']);
      expect(validateOtherLoans('yes', ' ').keys, ['existing_loans_details']);
      expect(validateOtherLoans('yes', 'Bank'), isEmpty);
      expect(validateOtherLoans('no', ''), isEmpty);
      expect(otherLoansPayload('no', 'ignored'), {'has_existing_loans': 'no', 'existing_loans_details': ''});
    });

    test('payment needs an amount within the balance and a slip', () {
      expect(validatePayment(amountText: '', balance: 100, hasSlip: true, slipBytes: 10), contains('amount'));
      expect(validatePayment(amountText: '200', balance: 100, hasSlip: true, slipBytes: 10)['amount'], contains('more than your balance'));
      expect(validatePayment(amountText: '50', balance: 100, hasSlip: false, slipBytes: 0), contains('slip'));
      expect(validatePayment(amountText: '50', balance: 100, hasSlip: true, slipBytes: paymentSlipMaxBytes + 1)['slip'], contains('too large'));
      expect(validatePayment(amountText: '50', balance: 100, hasSlip: true, slipBytes: 10), isEmpty);
    });

    test('book lines need a type, what and amount', () {
      expect(validateBookEntry(type: 'sale', itemName: 'Sugar', amountText: '15000', quantityText: '3'), isEmpty);
      final e = validateBookEntry(type: 'gift', itemName: ' ', amountText: '0', quantityText: 'x');
      expect(e.keys, containsAll(['type', 'item_name', 'amount', 'quantity']));
    });

    test('what a client can do depends on the loan status', () {
      expect(LoanStatus.canApply('NONE'), isTrue);
      expect(LoanStatus.canApply('CLEARED'), isTrue);
      expect(LoanStatus.canApply('PENDING'), isFalse);
      expect(LoanStatus.canApply('OUTSTANDING'), isFalse);
      expect(LoanStatus.canPay('OVERDUE', 1000), isTrue);
      expect(LoanStatus.canPay('PENDING', 1000), isFalse, reason: 'a pending application owes nothing yet');
      expect(LoanStatus.canPay('OUTSTANDING', 0), isFalse);
    });

    test('offer schedule reads naturally', () {
      expect(LoanOffer(const {'installments': 3, 'installment_amount': 70000, 'installment_unit': 'monthly'}).scheduleLabel,
          '3 payments of UGX 70,000, one each month');
      expect(LoanOffer(const {'installments': 1, 'total_repayment': 210000, 'term_label': '1 month'}).scheduleLabel,
          'UGX 210,000 at the end of 1 month');
    });
  });

  group('home actions', () {
    testWidgets('active loan: pay, not apply; pending payments shown', (tester) async {
      final rig = await openClient(tester, _client('OUTSTANDING', balance: 180000, pending: 60000));
      expect(find.byKey(const Key('action-pay')), findsOneWidget);
      expect(find.text('UGX 180,000'), findsOneWidget);
      expect(find.text('Waiting for confirmation: UGX 60,000'), findsOneWidget);
      // Apply is always on the home, as in the existing app, but explains instead of opening.
      await tapHome(tester, 'action-apply');
      expect(find.textContaining('clear your active loan'), findsOneWidget);
      expect(rig.backend.sent('get_loan_terms'), isEmpty);
    });

    testWidgets('no loan: apply only', (tester) async {
      await openClient(tester, _client('NONE'));
      expect(find.byKey(const Key('action-apply')), findsOneWidget);
      expect(find.byKey(const Key('action-pay')), findsNothing);
    });

    testWidgets('pending application: no balance, no pay, no apply', (tester) async {
      final rig = await openClient(tester, _client('PENDING', balance: 210000));
      expect(find.byKey(const Key('action-pay')), findsNothing);
      expect(find.textContaining('Balance'), findsNothing);
      await tapHome(tester, 'action-apply');
      expect(find.textContaining('being reviewed'), findsWidgets);
      expect(rig.backend.sent('get_loan_terms'), isEmpty);
    });

    testWidgets('client never sees staff navigation', (tester) async {
      await openClient(tester, _client('NONE'));
      expect(find.text('Plan'), findsNothing);
      expect(find.text('Trips'), findsNothing);
      expect(find.byKey(const Key('tab-books')), findsOneWidget);
    });
  });

  group('pay loan', () {
    testWidgets('slip is required before anything is sent', (tester) async {
      final rig = await openClient(tester, _client('OUTSTANDING', balance: 180000));
      await tapHome(tester, 'action-pay');
      await tester.enterText(find.byKey(const Key('pay-amount')), '60000');
      await scrollTo(tester, find.byKey(const Key('pay-send')), 'pay-form-list');
      await tester.tap(find.byKey(const Key('pay-send')));
      await tester.pumpAndSettle();
      expect(find.textContaining('Add a photo of your payment slip'), findsOneWidget);
      expect(rig.backend.sent('pay_loan'), isEmpty);
    });

    testWidgets('sends amount, method and slip; shows it is waiting for review', (tester) async {
      final rig = await openClient(tester, _client('OUTSTANDING', balance: 180000), setup: (b) {
        b.handlers['pay_loan'] = (_) => FakeBackend.json(200, {
              'status': 'success',
              'message': 'Payment of UGX 60,000 sent. A loan officer will check your slip and update your balance.',
              'payment_status': 'PENDING',
            });
      });
      await tapHome(tester, 'action-pay');
      await tester.tap(find.text('Use instalment UGX 60,000'));
      await tester.tap(find.byKey(const Key('pay-method-bank_transfer')));
      await tester.enterText(find.byKey(const Key('pay-reference')), 'TX123');
      await scrollTo(tester, find.byKey(const Key('photo-gallery')), 'pay-form-list');
      await tester.tap(find.byKey(const Key('photo-gallery')));
      await tester.pumpAndSettle();
      expect(rig.photos.requests, [false]);
      await scrollTo(tester, find.byKey(const Key('pay-send')), 'pay-form-list');
      await tester.tap(find.byKey(const Key('pay-send')));
      await tester.pumpAndSettle();

      final sent = rig.backend.sent('pay_loan').single.body;
      expect(sent['loan_id'], 41);
      expect(sent['amount'], 60000);
      expect(sent['payment_method'], 'bank_transfer');
      expect(sent['reference'], 'TX123');
      expect(base64Decode(sent['slip_base64'] as String), rig.photos.next!.bytes);
      expect(sent.containsKey('client_id'), isFalse);
      expect(sent.containsKey('user_id'), isFalse);
      expect(find.text('Payment sent for review'), findsWidgets);
      expect(find.textContaining('will check your slip'), findsOneWidget);

      await tester.tap(find.byKey(const Key('done-ok')));
      await tester.pumpAndSettle();
      expect(rig.backend.sent('get_client').length, 2, reason: 'home refreshes after paying');
    });

    testWidgets('lost connection says the payment may have arrived', (tester) async {
      final rig = await openClient(tester, _client('OUTSTANDING', balance: 180000));
      await tapHome(tester, 'action-pay');
      await tester.enterText(find.byKey(const Key('pay-amount')), '50000');
      await scrollTo(tester, find.byKey(const Key('photo-camera')), 'pay-form-list');
      await tester.tap(find.byKey(const Key('photo-camera')));
      await tester.pumpAndSettle();
      rig.backend.offline = true;
      await scrollTo(tester, find.byKey(const Key('pay-send')), 'pay-form-list');
      await tester.tap(find.byKey(const Key('pay-send')));
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(find.textContaining('may or may not have been received'), -200,
          scrollable: find.descendant(of: find.byKey(const Key('pay-form-list')), matching: find.byType(Scrollable)).first);
      expect(find.textContaining('may or may not have been received'), findsOneWidget);
      expect(find.text('Payment sent for review'), findsNothing);
    });
  });

  group('apply and offer', () {
    testWidgets('apply checks the product range and asks the reason and impact, then sends them', (tester) async {
      final rig = await openClient(tester, _client('NONE'), setup: (b) {
        b.handlers['get_loan_terms'] = (_) => FakeBackend.ok({'products': [_product], 'fee_note': 'A fee is taken.'});
        b.handlers['request_loan'] = (_) => FakeBackend.json(200, {'status': 'success', 'message': 'Application sent. We will review it.'});
      });
      await tapHome(tester, 'action-apply');
      expect(find.text('Business Loan'), findsOneWidget);
      await tester.enterText(find.byKey(const Key('apply-amount')), '20000');
      await scrollTo(tester, find.byKey(const Key('apply-send')), 'apply-list');
      await tester.tap(find.byKey(const Key('apply-send')));
      await tester.pumpAndSettle();
      await tester.drag(find.byKey(const Key('apply-list')), const Offset(0, 10000)); // back up to the amount
      await tester.pumpAndSettle();
      expect(find.textContaining('starts at UGX 50,000'), findsOneWidget);
      expect(rig.backend.sent('request_loan'), isEmpty);

      await tester.enterText(find.byKey(const Key('apply-amount')), '300,000');
      await scrollTo(tester, find.byKey(const Key('apply-send')), 'apply-list');
      await tester.tap(find.byKey(const Key('apply-send')));
      await tester.pumpAndSettle();
      await tester.drag(find.byKey(const Key('apply-list')), const Offset(0, 10000));
      await tester.pumpAndSettle();
      for (final message in [
        'Tell us the reason for the loan.',
        'Tell us the growth or impact you expect from the loan.',
        'Tell us if you have any other loans right now.',
      ]) {
        await scrollTo(tester, find.text(message), 'apply-list');
        expect(find.text(message), findsOneWidget);
      }
      expect(find.byKey(const Key('apply-other-loans-details')), findsNothing);
      expect(rig.backend.sent('request_loan'), isEmpty);

      await tester.enterText(find.byKey(const Key('apply-reason')), 'Buy more stock');
      await tester.enterText(find.byKey(const Key('apply-impact')), 'Double weekly sales');
      // Yes needs the details.
      await scrollTo(tester, find.byKey(const Key('apply-other-loans-yes')), 'apply-list');
      await tester.tap(find.byKey(const Key('apply-other-loans-yes')));
      await tester.pumpAndSettle();
      await scrollTo(tester, find.byKey(const Key('apply-send')), 'apply-list');
      await tester.tap(find.byKey(const Key('apply-send')));
      await tester.pumpAndSettle();
      expect(find.text('Tell us who you owe, how much is left and what you pay each month.'), findsOneWidget);
      expect(rig.backend.sent('request_loan'), isEmpty);

      await scrollTo(tester, find.byKey(const Key('apply-other-loans-details')), 'apply-list');
      await tester.enterText(find.byKey(const Key('apply-other-loans-details')), 'SACCO, 500,000 left');
      await scrollTo(tester, find.byKey(const Key('apply-send')), 'apply-list');
      await tester.tap(find.byKey(const Key('apply-send')));
      await tester.pumpAndSettle();
      final body = rig.backend.sent('request_loan').single.body;
      expect(body, {
        'action': 'request_loan',
        'product_id': 5,
        'amount': 300000,
        'loan_reason': 'Buy more stock',
        'expected_impact': 'Double weekly sales',
        'has_existing_loans': 'yes',
        'existing_loans_details': 'SACCO, 500,000 left',
      });
      expect(find.text('Application sent'), findsWidgets);
    });

    testWidgets('server refusal is shown as sent', (tester) async {
      await openClient(tester, _client('NONE'), setup: (b) {
        b.handlers['get_loan_terms'] = (_) => FakeBackend.ok({'products': [_product]});
        b.handlers['request_loan'] = (_) => FakeBackend.json(422, {'status': 'error', 'message': 'Your loan application is still being reviewed.'});
      });
      await tapHome(tester, 'action-apply');
      await tester.enterText(find.byKey(const Key('apply-amount')), '100000');
      await tester.enterText(find.byKey(const Key('apply-reason')), 'Buy more stock');
      await tester.enterText(find.byKey(const Key('apply-impact')), 'Double weekly sales');
      await scrollTo(tester, find.byKey(const Key('apply-other-loans-no')), 'apply-list');
      await tester.tap(find.byKey(const Key('apply-other-loans-no')));
      await tester.pumpAndSettle();
      await scrollTo(tester, find.byKey(const Key('apply-send')), 'apply-list');
      await tester.tap(find.byKey(const Key('apply-send')));
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(find.text('Your loan application is still being reviewed.'), -200,
          scrollable: find.descendant(of: find.byKey(const Key('apply-list')), matching: find.byType(Scrollable)).first);
      expect(find.text('Your loan application is still being reviewed.'), findsOneWidget);
    });

    testWidgets('accepting an offer asks first, then sends the decision', (tester) async {
      final offer = {
        'loan_id': 41, 'requested_amount': 400000, 'approved_amount': 300000, 'processing_fee': 10000, 'net_disbursement': 290000,
        'interest': 45000, 'total_repayment': 345000, 'installments': 3, 'installment_amount': 115000, 'installment_unit': 'monthly',
        'term_label': '3 months', 'interest_rate': 5, 'penalty_rate': 0,
      };
      final rig = await openClient(tester, _client('OFFERED', offer: offer), setup: (b) {
        b.handlers['respond_loan_offer'] = (_) => FakeBackend.json(200, {'status': 'success', 'message': 'Offer accepted.'});
      });
      // The offer pops up on the home, as in the existing app.
      await tester.tap(find.byKey(const Key('offer-dialog-open')));
      await tester.pumpAndSettle();
      expect(find.text('UGX 300,000'), findsOneWidget);
      expect(find.text('You asked for UGX 400,000'), findsOneWidget);
      await tester.tap(find.byKey(const Key('offer-accept')));
      await tester.pumpAndSettle();
      expect(find.textContaining('You will receive UGX 290,000 and repay UGX 345,000'), findsOneWidget);
      expect(rig.backend.sent('respond_loan_offer'), isEmpty);
      await tester.tap(find.byKey(const Key('offer-confirm')));
      await tester.pumpAndSettle();
      expect(rig.backend.sent('respond_loan_offer').single.body, {'action': 'respond_loan_offer', 'loan_id': 41, 'decision': 'accept'});
      expect(find.text('Offer accepted'), findsWidgets);
    });

    Map<String, dynamic> declinable(bool takesRequested) => {
          'loan_id': 42, 'requested_amount': 400000, 'approved_amount': 300000, 'processing_fee': 10000, 'net_disbursement': 290000,
          'interest': 45000, 'total_repayment': 345000, 'installments': 3, 'installment_amount': 115000, 'installment_unit': 'monthly',
          'term_label': '3 months', 'interest_rate': 5, 'penalty_rate': 0, 'decline_takes_requested': takesRequested,
        };

    testWidgets('declining a lower offer says the amount asked for is sent instead', (tester) async {
      final rig = await openClient(tester, _client('OFFERED', offer: declinable(true)), setup: (b) {
        b.handlers['respond_loan_offer'] = (_) => FakeBackend.json(200, {'status': 'success', 'message': 'Offer rejected. We will send the amount you asked for: UGX 390,000 after the processing fee.'});
      });
      await tester.tap(find.byKey(const Key('offer-dialog-open')));
      await tester.pumpAndSettle();
      await scrollTo(tester, find.byKey(const Key('offer-decline-note')), 'offer-list');
      expect(find.byKey(const Key('offer-decline-note')), findsOneWidget);
      await tester.tap(find.byKey(const Key('offer-decline')));
      await tester.pumpAndSettle();
      expect(find.text('We will send the amount you asked for instead, up to the most you qualify for.'), findsOneWidget);
      await tester.tap(find.byKey(const Key('offer-confirm')));
      await tester.pumpAndSettle();
      expect(rig.backend.sent('respond_loan_offer').single.body, {'action': 'respond_loan_offer', 'loan_id': 42, 'decision': 'reject'});
      expect(find.textContaining('We will send the amount you asked for'), findsWidgets);
    });

    testWidgets('declining otherwise says the request is closed', (tester) async {
      await openClient(tester, _client('OFFERED', offer: declinable(false)));
      await tester.tap(find.byKey(const Key('offer-dialog-open')));
      await tester.pumpAndSettle();
      await scrollTo(tester, find.byKey(const Key('offer-decline')), 'offer-list');
      expect(find.byKey(const Key('offer-decline-note')), findsNothing);
      await tester.tap(find.byKey(const Key('offer-decline')));
      await tester.pumpAndSettle();
      expect(find.text('The offer will be closed. You can apply again later.'), findsOneWidget);
    });
  });

  group('books', () {
    void books(FakeBackend b) {
      b.handlers['get_book_summary'] = (_) => FakeBackend.ok({'period': 'today', 'money_in': 45000, 'money_out': 20000});
      b.handlers['get_book_entries'] = (_) => FakeBackend.ok({'entries': [], 'has_more': false});
    }

    testWidgets('typed words become lines the client checks before saving', (tester) async {
      final rig = await openClient(tester, _client('NONE'), setup: (b) {
        books(b);
        b.handlers['parse_book_input'] = (_) => FakeBackend.ok({
              'book_input_id': 9,
              'entries': [
                {'id': 101, 'type': 'sale', 'item_name': 'Sugar', 'quantity': 3, 'unit': 'bags', 'amount': 15000, 'entry_date': '2026-12-10 09:00:00', 'status': 'draft'},
                {'id': 102, 'type': 'expense', 'item_name': 'Rent', 'quantity': null, 'unit': null, 'amount': 0, 'entry_date': '2026-12-10 09:00:00', 'status': 'draft'},
              ],
            });
        b.handlers['confirm_book_entries'] = (req) => FakeBackend.ok({'book_input_id': 9, 'entries': req.body['entries']});
      });
      await tester.tap(find.byKey(const Key('tab-books')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('books-net')), findsOneWidget);
      expect(find.text('UGX 25,000'), findsOneWidget);

      await tester.enterText(find.byKey(const Key('books-input')), 'sold 3 bags of sugar 15000 and paid rent');
      await tester.tap(find.byKey(const Key('books-read')));
      await tester.pumpAndSettle();
      expect(find.text('Check before saving'), findsOneWidget);

      await scrollTo(tester, find.byKey(const Key('review-save')), 'review-list');
      await tester.tap(find.byKey(const Key('review-save')));
      await tester.pumpAndSettle();
      expect(rig.backend.sent('confirm_book_entries'), isEmpty, reason: 'rent has no amount yet');

      await tester.scrollUntilVisible(find.byKey(const Key('draft-1-amount')), -200,
          scrollable: find.descendant(of: find.byKey(const Key('review-list')), matching: find.byType(Scrollable)).first);
      await tester.enterText(find.byKey(const Key('draft-1-amount')), '50,000');
      await scrollTo(tester, find.byKey(const Key('review-save')), 'review-list');
      await tester.tap(find.byKey(const Key('review-save')));
      await tester.pumpAndSettle();

      final sent = rig.backend.sent('confirm_book_entries').single.body;
      expect(sent['book_input_id'], 9);
      final entries = (sent['entries'] as List).cast<Map<String, dynamic>>();
      expect(entries[0], containsPair('id', 101));
      expect(entries[0], containsPair('quantity', 3.0));
      expect(entries[1], containsPair('amount', 50000));
      expect(entries[1], containsPair('type', 'expense'));
      expect(find.text('Check before saving'), findsNothing);
      expect(rig.backend.sent('get_book_entries').length, 2, reason: 'list reloads after saving');
    });

    testWidgets('speaking fills the box in the chosen language; nothing is sent until the client reads it', (tester) async {
      final rig = await openClient(tester, _client('NONE'), setup: (b) {
        books(b);
        b.handlers['parse_book_input'] = (_) => FakeBackend.ok({
              'book_input_id': 12,
              'entries': [
                {'id': 201, 'type': 'sale', 'item_name': 'Omuceere', 'amount': 20000, 'entry_date': '2026-12-10 09:00:00'},
              ],
            });
      });
      rig.speech.next = 'natunze omuceere 20000';
      await tester.tap(find.byKey(const Key('tab-books')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('books-lang-lg')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('books-speak')));
      await tester.pumpAndSettle();
      expect(rig.speech.locales, ['lg-UG']);
      expect(find.text('natunze omuceere 20000'), findsOneWidget);
      expect(rig.backend.sent('parse_book_input'), isEmpty);

      await tester.tap(find.byKey(const Key('books-read')));
      await tester.pumpAndSettle();
      final body = rig.backend.sent('parse_book_input').single.body;
      expect(body['raw_text'], 'natunze omuceere 20000');
      expect(body['language'], 'lg');
      expect(find.text('Check before saving'), findsOneWidget);
    });

    testWidgets('nothing heard: says so and suggests English for other languages', (tester) async {
      final rig = await openClient(tester, _client('NONE'), setup: books);
      rig.speech.next = null;
      await tester.tap(find.byKey(const Key('tab-books')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('books-lang-sw')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('books-speak')));
      await tester.pumpAndSettle();
      expect(rig.speech.locales, ['sw-KE']);
      expect(find.textContaining('Swahili speech may not be available'), findsOneWidget);
    });

    testWidgets('no mic button when the phone has no speech recogniser', (tester) async {
      final rig = TestRig(session: _clientSession);
      rig.speech.isAvailable = false;
      rig.backend.loginAs(3, 3, 'client', 'Amina');
      rig.backend.handlers['get_client'] = (_) => FakeBackend.ok(_client('NONE'));
      rig.backend.handlers['get_loans'] = (_) => FakeBackend.json(200, {'status': 'success', 'loans': []});
      books(rig.backend);
      rig.services.auth.start();
      await tester.pumpWidget(NsimbiApp(services: rig.services));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('tab-books')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('books-speak')), findsNothing);
      expect(find.byKey(const Key('books-input')), findsOneWidget);
    });

    testWidgets('discarding throws the drafts away on the server', (tester) async {
      final rig = await openClient(tester, _client('NONE'), setup: (b) {
        books(b);
        b.handlers['parse_book_input'] = (_) => FakeBackend.ok({
              'book_input_id': 9,
              'entries': [
                {'id': 101, 'type': 'sale', 'item_name': 'Sugar', 'amount': 15000, 'entry_date': '2026-12-10 09:00:00'},
              ],
            });
        b.handlers['reject_book_input'] = (_) => FakeBackend.ok({});
      });
      await tester.tap(find.byKey(const Key('tab-books')));
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const Key('books-input')), 'sold sugar 15000');
      await tester.tap(find.byKey(const Key('books-read')));
      await tester.pumpAndSettle();
      await scrollTo(tester, find.byKey(const Key('review-discard')), 'review-list');
      await tester.tap(find.byKey(const Key('review-discard')));
      await tester.pumpAndSettle();
      expect(rig.backend.sent('reject_book_input').single.body['book_input_id'], 9);
      expect(rig.backend.sent('confirm_book_entries'), isEmpty);
    });

    testWidgets('server message is shown when the words cannot be read', (tester) async {
      await openClient(tester, _client('NONE'), setup: (b) {
        books(b);
        b.handlers['parse_book_input'] = (_) =>
            FakeBackend.json(429, {'status': 'error', 'success': false, 'message': 'The bookkeeping assistant is busy. Please try again in a minute.'});
      });
      await tester.tap(find.byKey(const Key('tab-books')));
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const Key('books-input')), 'sold sugar');
      await tester.tap(find.byKey(const Key('books-read')));
      await tester.pumpAndSettle();
      expect(find.textContaining('assistant is busy'), findsOneWidget);
    });
  });

  group('credit', () {
    testWidgets('shows score and uploads a document photo by type', (tester) async {
      final rig = await openClient(tester, _client('NONE'), setup: (b) {
        b.handlers['get_credit_evidence'] = (_) => FakeBackend.ok({
              'credit_score': 6.5,
              'loan_limit': 400000,
              'limit_note': '',
              'document_types': [
                {'doc_type': 'utility_bill', 'label': 'Water / Electricity Bill', 'hint': 'Six months of bills.'},
              ],
              'documents': [
                {'id': 1, 'doc_type': 'utility_bill', 'doc_label': 'Water / Electricity Bill', 'status': 'rejected', 'status_text': 'Not accepted', 'review_note': 'Too blurry', 'uploaded_at': '2026-12-01 10:00:00'},
              ],
            });
        b.handlers['upload_credit_evidence'] = (_) => FakeBackend.json(200, {'status': 'success', 'message': 'Received. Staff will check it.'});
      });
      await tapHome(tester, 'tab-credit');
      expect(find.text('6.5 / 10'), findsOneWidget);
      expect(find.textContaining('Too blurry'), findsOneWidget);

      await tester.tap(find.byKey(const Key('upload-utility_bill')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('upload-send')));
      await tester.pumpAndSettle();
      expect(find.text('Take or choose a photo of the document.'), findsOneWidget);
      expect(rig.backend.sent('upload_credit_evidence'), isEmpty);

      rig.photos.next = PickedPhoto(Uint8List.fromList([1, 2, 3]), 'bill.jpg');
      await tester.tap(find.byKey(const Key('photo-camera')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('upload-send')));
      await tester.pumpAndSettle();
      final body = rig.backend.sent('upload_credit_evidence').single.body;
      expect(body['doc_type'], 'utility_bill');
      expect(body['file_name'], 'bill.jpg');
      expect(base64Decode(body['file_base64'] as String), [1, 2, 3]);
      expect(find.text('Received. Staff will check it.'), findsOneWidget);

      await tester.tap(find.byKey(const Key('upload-done')));
      await tester.pumpAndSettle();
      expect(rig.backend.sent('get_credit_evidence').length, 2, reason: 'list reloads after upload');
    });
  });

  group('my details', () {
    Map<String, dynamic> withContact() => {
          ..._client('NONE'),
          'lname': 'K', 'phone': '0772123456', 'email': 'amina@example.test', 'district': 'Wakiso', 'location': 'Nansana',
          'nok_name': 'Sara', 'nok_tel': '0701000000', 'nok_rel': 'Sister', 'nin': 'CM900', 'business_name': 'Amina Shop', 'business_type': 'retail',
        };

    testWidgets('sends contact fields only, never name, NIN or business', (tester) async {
      final rig = await openClient(tester, withContact(), setup: (b) {
        b.handlers['update_client_contact'] = (req) => FakeBackend.ok(Map<String, dynamic>.from(req.body)..remove('action'));
      });
      await tester.tap(find.byKey(const Key('tab-profile')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('action-profile')));
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const Key('profile-location')), 'Kireka');
      await scrollTo(tester, find.text('CM900'), 'profile-list');
      expect(find.text('CM900'), findsOneWidget, reason: 'NIN shown read-only');
      expect(find.byKey(const Key('profile-nin')), findsNothing);
      await scrollTo(tester, find.byKey(const Key('profile-save')), 'profile-list');
      await tester.tap(find.byKey(const Key('profile-save')));
      await tester.pumpAndSettle();

      final body = rig.backend.sent('update_client_contact').single.body;
      expect(body.keys.toSet(), {'action', ...contactFields});
      expect(body['location'], 'Kireka');
      expect(body['phone'], '0772123456');
      expect(rig.backend.sent('update_client'), isEmpty);
      expect(find.byKey(const Key('profile-tab-list')), findsOneWidget, reason: 'back on the profile tab');
      expect(rig.backend.sent('get_client').length, 2);
    });

    testWidgets('checks the phone first and shows server field errors', (tester) async {
      final rig = await openClient(tester, withContact(), setup: (b) {
        b.handlers['update_client_contact'] = (_) => FakeBackend.json(422, {
              'status': 'error', 'message': 'Please check the highlighted fields.',
              'errors': {'email': 'Another account uses this email address.'},
            });
      });
      await tester.tap(find.byKey(const Key('tab-profile')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('action-profile')));
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const Key('profile-phone')), '12');
      await scrollTo(tester, find.byKey(const Key('profile-save')), 'profile-list');
      await tester.tap(find.byKey(const Key('profile-save')));
      await tester.pumpAndSettle();
      expect(rig.backend.sent('update_client_contact'), isEmpty);
      await tester.scrollUntilVisible(find.textContaining('valid phone number'), -200,
          scrollable: find.descendant(of: find.byKey(const Key('profile-list')), matching: find.byType(Scrollable)).first);
      expect(find.textContaining('valid phone number'), findsOneWidget);

      await tester.enterText(find.byKey(const Key('profile-phone')), '0772 123 456');
      await scrollTo(tester, find.byKey(const Key('profile-save')), 'profile-list');
      await tester.tap(find.byKey(const Key('profile-save')));
      await tester.pumpAndSettle();
      expect(rig.backend.sent('update_client_contact'), hasLength(1));
      await tester.scrollUntilVisible(find.text('Another account uses this email address.'), -200,
          scrollable: find.descendant(of: find.byKey(const Key('profile-list')), matching: find.byType(Scrollable)).first);
      expect(find.text('Another account uses this email address.'), findsOneWidget);
    });
  });

  testWidgets('my details: an older server without the action gets a plain message', (tester) async {
    await openClient(tester, {..._client('NONE'), 'phone': '0772123456'});
    await tester.tap(find.byKey(const Key('tab-profile')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('action-profile')));
    await tester.pumpAndSettle();
    await scrollTo(tester, find.byKey(const Key('profile-save')), 'profile-list');
    await tester.tap(find.byKey(const Key('profile-save')));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.textContaining('not available yet'), -200,
        scrollable: find.descendant(of: find.byKey(const Key('profile-list')), matching: find.byType(Scrollable)).first);
    expect(find.textContaining('not available yet'), findsOneWidget);
  });

  test('contact validation', () {
    expect(validateContact({'phone': '+256 772 123456'}), isEmpty);
    expect(validateContact({'phone': ''}), contains('phone'));
    expect(validateContact({'phone': '0772123456', 'email': 'nope'}), contains('email'));
    expect(validateContact({'phone': '0772123456', 'nok_tel': 'abc'}), contains('nok_tel'));
  });

  test('uploads are allowed longer than normal calls', () {
    expect(ClientApi.uploadTimeout, greaterThan(ApiClient(endpoint: Uri.parse('https://x.invalid/')).timeout));
  });
}
