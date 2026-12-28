import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nsimbi_impact/theme.dart';
import 'package:nsimbi_impact/app.dart';
import 'package:nsimbi_impact/auth/session_store.dart';
import 'package:nsimbi_impact/auth/user.dart';
import 'package:nsimbi_impact/client/help_tab.dart';
import 'package:nsimbi_impact/ui/account_actions.dart';

import 'client_features_test.dart' show scrollTo, tapHome;
import 'fakes.dart';
import 'role_ui_test.dart' show clientData;

final _session = StoredSession(
  'tok-3',
  AppUser.fromJson(FakeBackend.user(3, 3, 'client', 'Amina')),
);

Map<String, dynamic> _loan(
  int id,
  String status, {
  int amount = 300000,
  int balance = 0,
  int total = 345000,
}) => {
  'loan_id': id,
  'loan_amount': amount,
  'interest': 45000,
  'interest_rate': 5,
  'sur_charge': 0,
  'approved_amount': total,
  'loan_balance': balance,
  'loan_period': 3,
  'loan_period_unit': 'months',
  'loan_start_date': '2026-10-01',
  'due_date': '2027-01-01',
  'next_payment': '2026-12-20',
  'loan_status': status,
  'monthly_installment': 115000,
};

Future<TestRig> open(
  WidgetTester tester, {
  Map<String, dynamic>? client,
  List<Map<String, dynamic>> loans = const [],
}) async {
  final rig = TestRig(session: _session);
  rig.backend.loginAs(3, 3, 'client', 'Amina');
  rig.backend.handlers['get_client'] = (_) => FakeBackend.ok(
    client ??
        {
          'loan_id': 42,
          'fname': 'Amina',
          'loan_status': 'OUTSTANDING',
          'loan_balance': 230000,
          'loan_limit': 500000,
          'approved_amount': 345000,
          'monthly_installment': 115000,
        },
  );
  rig.backend.handlers['get_loans'] = (_) =>
      FakeBackend.json(200, {'status': 'success', 'loans': loans});
  rig.backend.handlers['get_book_summary'] = (_) =>
      FakeBackend.ok({'period': 'today', 'money_in': 0, 'money_out': 0});
  rig.backend.handlers['get_book_entries'] = (_) =>
      FakeBackend.ok({'entries': [], 'has_more': false});
  rig.services.auth.start();
  await tester.pumpWidget(NsimbiApp(services: rig.services));
  await tester.pumpAndSettle();
  return rig;
}

void main() {
  testWidgets('member has the five tabs of the existing app', (tester) async {
    final rig = await open(tester);
    for (final k in [
      'tab-home',
      'tab-loans',
      'tab-books',
      'tab-help',
      'tab-profile',
    ]) {
      expect(find.byKey(Key(k)), findsOneWidget, reason: k);
    }
    expect(find.text('Welcome, Amina'), findsOneWidget);
    // Signing in loads the account and loans only; Books loads when opened.
    expect(rig.backend.sent('get_book_summary'), isEmpty);
  });

  testWidgets(
    'loan history: totals, badges, pay only on the owing loan, details',
    (tester) async {
      await open(
        tester,
        loans: [
          _loan(42, 'OUTSTANDING', balance: 230000),
          _loan(30, 'CLEARED', amount: 200000, total: 230000),
          _loan(50, 'PENDING', amount: 100000, balance: 115000, total: 115000),
        ],
      );
      await tester.tap(find.byKey(const Key('tab-loans')));
      await tester.pumpAndSettle();
      final summary = find.byKey(const Key('loans-summary'));
      expect(
        find.descendant(of: summary, matching: find.text('3')),
        findsOneWidget,
        reason: 'total',
      );
      expect(
        find.descendant(of: summary, matching: find.text('1')),
        findsNWidgets(2),
        reason: 'one cleared, one owing',
      );
      expect(find.byKey(const Key('loan-pay-42')), findsOneWidget);
      await scrollTo(tester, find.byKey(const Key('loan-50')), 'loans-list');
      expect(
        find.byKey(const Key('loan-pay-50')),
        findsNothing,
        reason: 'a pending application owes nothing yet',
      );
      expect(
        find.descendant(
          of: find.byKey(const Key('loan-50')),
          matching: find.text('Pending approval'),
        ),
        findsOneWidget,
      );
      expect(find.text('CLEARED'), findsOneWidget);

      await scrollTo(tester, find.byKey(const Key('loan-42')), 'loans-list');
      await tester.tap(find.text('LOAN AMOUNT').first);
      await tester.pumpAndSettle();
      expect(find.text('Loan Details'), findsOneWidget);
      expect(find.text('Loan #42'), findsOneWidget);
      expect(
        find.text('UGX 115,000'),
        findsNWidgets(2),
        reason: 'instalment, and amount paid so far',
      );
      expect(
        find.text('UGX 230,000'),
        findsWidgets,
        reason: 'balance remaining',
      );
      await scrollTo(
        tester,
        find.byKey(const Key('details-pay')),
        'loan-details-list',
      );
      expect(find.byKey(const Key('details-pay')), findsOneWidget);
    },
  );

  testWidgets('no loans yet: an empty state with apply', (tester) async {
    await open(
      tester,
      client: {'fname': 'Amina', 'loan_status': 'NONE', 'loan_limit': 500000},
    );
    await tester.tap(find.byKey(const Key('tab-loans')));
    await tester.pumpAndSettle();
    expect(find.text('No Loan History Found'), findsOneWidget);
    expect(find.byKey(const Key('loans-apply')), findsOneWidget);
  });

  testWidgets('home, loans and my loan show the next installment, not the final due date', (tester) async {
    final loan = {
      ..._loan(42, 'OUTSTANDING', balance: 230000),
      'due_date': '2027-02-24',
      'next_payment': '2027-01-24',
      'next_payment_amount': 172500,
      'late_amount': 57500,
    };
    await open(tester, client: {'fname': 'Amina', ...loan}, loans: [loan]);
    final date = find.byKey(const Key('next-payment-date'));
    await tester.ensureVisible(date);
    expect(tester.widget<Text>(date).data, '24 Jan 2027');
    expect(find.text('Next Payment'), findsOneWidget);
    expect(find.text('UGX 172,500'), findsOneWidget, reason: 'more than one installment, so the amount is shown');
    expect(find.text('Overdue: UGX 57,500'), findsOneWidget);
    expect(find.text('Overdue - please pay'), findsOneWidget);

    await tapHome(tester, 'action-my-loan');
    expect(find.text('24 Jan 2027'), findsOneWidget);
    expect(find.text('24 Feb 2027'), findsOneWidget);
    expect(find.text('UGX 57,500'), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('tab-loans')));
    await tester.pumpAndSettle();
    expect(find.text('Due: 24 Jan 2027'), findsOneWidget);
    await tester.tap(find.text('LOAN AMOUNT').first);
    await tester.pumpAndSettle();
    expect(find.text('Final Due Date'), findsOneWidget);
    expect(find.text('24 Feb 2027'), findsOneWidget);
    expect(find.text('24 Jan 2027'), findsOneWidget);
  });

  testWidgets('the bell counts what is new and opens the notifications', (tester) async {
    final rig = await open(tester, client: {'fname': 'Amina', 'loan_status': 'NONE', 'unread_notifications': 2});
    final bell = find.byKey(const Key('notifications'));
    expect(find.descendant(of: bell, matching: find.text('2')), findsOneWidget);
    rig.backend.handlers['get_notifications'] = (_) => FakeBackend.ok({
      'notifications': [
        {'id': 9, 'title': 'Loan payment due on 24 Jan 2027', 'body': 'UGX 497,467 is due.', 'created_at': '2027-01-17 08:05:00', 'is_new': true},
        {'id': 8, 'title': 'Payment confirmed', 'body': 'Thank you.', 'created_at': '2027-01-02 10:00:00', 'is_new': false},
      ],
    });
    rig.backend.handlers['get_client'] = (_) => FakeBackend.ok({'fname': 'Amina', 'loan_status': 'NONE', 'unread_notifications': 0});
    await tester.tap(bell);
    await tester.pumpAndSettle();
    expect(find.text('Loan payment due on 24 Jan 2027'), findsOneWidget);
    expect(find.text('Payment confirmed'), findsOneWidget);
    expect(find.text('17 Jan 2027, 08:05'), findsOneWidget);
    expect(find.text('New'), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.descendant(of: bell, matching: find.text('2')), findsNothing, reason: 'they have been read');
  });

  testWidgets('a long notification is short until it is tapped', (tester) async {
    final rig = await open(tester, client: {'fname': 'Amina', 'loan_status': 'NONE', 'unread_notifications': 0});
    const full = 'Hello Amina, this is your weekly reminder.\n\nOpen My Books.';
    rig.backend.handlers['get_notifications'] = (_) => FakeBackend.ok({
      'notifications': [
        {'id': 5, 'title': 'Record your sales this week', 'body': full, 'created_at': '2026-12-28 08:01:00', 'is_new': true},
        {'id': 4, 'title': 'Payment confirmed', 'body': 'Thank you.', 'created_at': '2026-12-27 08:01:00', 'is_new': false},
      ],
    });
    await tester.tap(find.byKey(const Key('notifications')));
    await tester.pumpAndSettle();
    const short = 'Hello Amina, this is your weekly reminder. Open My Books.';
    expect(tester.widget<Text>(find.text(short)).maxLines, 2);
    expect(find.byIcon(Icons.expand_more), findsOneWidget, reason: 'only the long one opens');
    await tester.tap(find.byKey(const Key('notification-5')));
    await tester.pumpAndSettle();
    expect(find.text(full), findsOneWidget);
    await tester.tap(find.byKey(const Key('notification-5')));
    await tester.pumpAndSettle();
    expect(find.text(short), findsOneWidget);
  });

  testWidgets('no notifications, a failure, and an older server without them', (tester) async {
    final rig = await open(tester, client: {'fname': 'Amina', 'loan_status': 'NONE', 'unread_notifications': 0});
    rig.backend.handlers['get_notifications'] = (_) => FakeBackend.json(500, {'status': 'error', 'message': 'Something went wrong. Please try again.'});
    await tester.tap(find.byKey(const Key('notifications')));
    await tester.pumpAndSettle();
    expect(find.text('Something went wrong. Please try again.'), findsOneWidget);
    rig.backend.handlers['get_notifications'] = (_) => FakeBackend.ok({'notifications': []});
    await tester.tap(find.text('Retry'));
    await tester.pumpAndSettle();
    expect(find.text('No notifications yet'), findsOneWidget);
    rig.backend.handlers['get_client'] = (_) => FakeBackend.ok({'fname': 'Amina', 'loan_status': 'NONE'});
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('notifications')), findsNothing);
  });

  testWidgets('one installment due, or an older server: just the date', (tester) async {
    final loan = {..._loan(42, 'OUTSTANDING', balance: 230000), 'fname': 'Amina'};
    await open(tester, client: {...loan, 'next_payment_amount': 115001, 'late_amount': 0});
    expect(find.byKey(const Key('next-payment-date')), findsOneWidget);
    expect(find.byKey(const Key('next-payment-amount')), findsNothing);
    expect(find.byKey(const Key('late-amount')), findsNothing);
  });

  testWidgets('my loan shows the status and how to get more, never the loan limit', (
    tester,
  ) async {
    // The fake still sends loan_limit (500,000), as an older server did.
    await open(tester);
    expect(find.text('UGX 500,000'), findsNothing, reason: 'the loan limit is for staff only');
    await tapHome(tester, 'action-my-loan');
    expect(find.byKey(const Key('my-loan-status')), findsOneWidget);
    expect(find.text('Active loan'), findsOneWidget);
    expect(find.text('Loan limit'), findsNothing);
    expect(find.text('UGX 500,000'), findsNothing, reason: 'the loan limit is for staff only');
    expect(find.text('How to Get a Bigger Loan'), findsOneWidget);
    expect(
      find.byKey(const Key('my-loan-apply')),
      findsNothing,
      reason: 'cannot apply with an active loan',
    );
  });

  testWidgets(
    'help: numbers open the dialler; when it cannot, the number is copied',
    (tester) async {
      final rig = await open(tester);
      await tester.tap(find.byKey(const Key('tab-help')));
      await tester.pumpAndSettle();
      expect(find.text(nsimbiEmail), findsOneWidget);
      await tester.tap(find.byKey(const Key('help-call-1')));
      await tester.pumpAndSettle();
      expect(rig.dialer.dialled, [nsimbiPhones[1]]);

      rig.dialer.canDial = false;
      String? copied;
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        (call) async {
          if (call.method == 'Clipboard.setData') {
            copied = (call.arguments as Map)['text'] as String?;
          }
          return null;
        },
      );
      addTearDown(
        () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          SystemChannels.platform,
          null,
        ),
      );
      await tester.tap(find.byKey(const Key('help-call-0')));
      await tester.pumpAndSettle();
      expect(find.textContaining('Number copied'), findsOneWidget);
      expect(copied, nsimbiPhones[0]);
    },
  );

  testWidgets('speak to record opens Books and starts listening', (
    tester,
  ) async {
    final rig = await open(tester);
    rig.speech.next = 'sold sugar 15000';
    await tapHome(tester, 'action-speak');
    expect(find.byKey(const Key('books-input')), findsOneWidget);
    expect(rig.speech.locales, hasLength(1));
    expect(find.text('sold sugar 15000'), findsOneWidget);
    expect(
      rig.backend.sent('parse_book_input'),
      isEmpty,
      reason: 'the client checks the words first',
    );
  });

  testWidgets('log out is at the top of the home and asks first', (tester) async {
    final rig = await open(tester);
    final logout = find.byKey(const Key('logout'));
    expect(logout, findsOneWidget);
    expect(tester.getTopLeft(logout).dy, lessThan(120), reason: 'in the top bar, not at the bottom of the page');
    await tester.drag(find.byKey(const Key('client-home-list')), const Offset(0, -400));
    await tester.pumpAndSettle();
    expect(tester.getTopLeft(logout).dy, lessThan(120), reason: 'stays in the bar when the page scrolls');

    await tester.tap(logout);
    await tester.pumpAndSettle();
    expect(find.text('Log out?'), findsOneWidget);
    await tester.tap(find.byKey(const Key('logout-cancel')));
    await tester.pumpAndSettle();
    expect(rig.store.session, isNotNull, reason: 'cancel keeps you signed in');

    await tester.tap(logout);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('logout-confirm')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('sign-in')), findsOneWidget);
    expect(rig.store.session, isNull);
  });

  testWidgets("the phone's back button on an opened screen goes back, not out of the app", (tester) async {
    var exits = 0;
    final realExit = BackToExit.exitApp;
    BackToExit.exitApp = () async => exits++;
    addTearDown(() => BackToExit.exitApp = realExit);
    await open(tester);

    await tester.tap(find.byKey(const Key('change-password')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('client-greeting')), findsNothing);
    expect(await tester.binding.handlePopRoute(), isTrue);
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('client-greeting')), findsOneWidget);
    expect(exits, 0);
  });

  testWidgets("the phone's back button goes to Home, then asks before closing the app", (tester) async {
    var exits = 0;
    final realExit = BackToExit.exitApp;
    BackToExit.exitApp = () async => exits++;
    addTearDown(() => BackToExit.exitApp = realExit);
    await open(tester);

    await tester.tap(find.byKey(const Key('tab-help')));
    await tester.pumpAndSettle();
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('client-greeting')), findsOneWidget, reason: 'back from a tab shows Home');
    expect(exits, 0);

    await tester.binding.handlePopRoute();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300)); // the message slides in
    expect(find.text('Press back again to exit'), findsOneWidget);
    expect(exits, 0, reason: 'one press does not close the app');

    await tester.binding.handlePopRoute();
    await tester.pump();
    expect(exits, 1, reason: 'a second press soon after closes it');
  });

  testWidgets(
    'profile shows sections read-only, with Edit for contact details',
    (tester) async {
      await open(
        tester,
        client: {
          'fname': 'Amina',
          'lname': 'K',
          'username': 'amina',
          'loan_status': 'NONE',
          'loan_limit': 500000,
          'phone': '0772123456',
          'nin': 'CM900',
          'business_name': 'Amina Shop',
          'bank_name': 'Centenary',
          'nok_name': 'Sara',
        },
      );
      await tester.tap(find.byKey(const Key('tab-profile')));
      await tester.pumpAndSettle();
      expect(find.text('Amina K'), findsOneWidget);
      expect(find.text('CM900'), findsOneWidget);
      await scrollTo(tester, find.text('Centenary'), 'profile-tab-list');
      expect(find.text('Centenary'), findsOneWidget);
      expect(
        find.byType(TextField),
        findsNothing,
        reason: 'nothing is edited on the tab itself',
      );
      expect(find.byKey(const Key('action-profile')), findsOneWidget);
    },
  );

  testWidgets('back: Android is always told the app handles it, and sign-in asks for a second press', (tester) async {
    var exits = 0;
    final realExit = BackToExit.exitApp;
    BackToExit.exitApp = () async => exits++;
    addTearDown(() => BackToExit.exitApp = realExit);
    final told = <Object?>[];
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'SystemNavigator.setFrameworkHandlesBack') told.add(call.arguments);
      return null;
    });
    addTearDown(() => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, null));

    final rig = TestRig();
    rig.services.auth.start();
    await tester.pumpWidget(NsimbiApp(services: rig.services));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('sign-up')));
    await tester.pumpAndSettle();
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('login-field')), findsOneWidget);
    expect(told, isNotEmpty);
    expect(told, everyElement(isTrue));

    await tester.binding.handlePopRoute();
    await tester.pump();
    await tester.pump();
    expect(find.byKey(const Key('press-back-again')), findsOneWidget);
    expect(exits, 0);
    await tester.binding.handlePopRoute();
    await tester.pump();
    expect(exits, 1);
  });

  testWidgets('each tab has a back arrow that goes Home', (tester) async {
    final session = StoredSession('tok', AppUser.fromJson(FakeBackend.user(20, 3, 'client', 'Amina')));
    final rig = TestRig(session: session);
    rig.backend.loginAs(20, 3, 'client', 'Amina');
    clientData(rig.backend);
    rig.services.auth.start();
    await tester.pumpWidget(NsimbiApp(services: rig.services));
    await tester.pumpAndSettle();
    for (final tab in ['loans', 'books', 'help', 'profile']) {
      await tester.tap(find.byKey(Key('tab-$tab')));
      await tester.pumpAndSettle();
      await tester.tap(find.byType(BackButton));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('client-greeting')), findsOneWidget, reason: tab);
    }
  });

  testWidgets('choices can be read: white on blue when chosen, dark on white when not', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: buildTheme(),
        home: Scaffold(
          body: Column(
            children: [
              ChoiceChip(label: const Text('Sale'), selected: true, onSelected: (_) {}),
              ChoiceChip(label: const Text('Stock bought'), selected: false, onSelected: (_) {}),
            ],
          ),
        ),
      ),
    );
    Color? textColor(String s) => DefaultTextStyle.of(tester.element(find.text(s))).style.color;
    expect(textColor('Sale'), Colors.white);
    expect(textColor('Stock bought'), Brand.ink);
  });
}
