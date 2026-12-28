import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nsimbi_impact/app.dart';
import 'package:nsimbi_impact/auth/session_store.dart';
import 'package:nsimbi_impact/auth/user.dart';
import 'package:nsimbi_impact/staff/models.dart';

import 'fakes.dart';

Map<String, dynamic> row(String type, int id, String name, String status,
        {int balance = 0, String due = '', int days = 0, String phone = '', String business = '', String place = ''}) =>
    {
      'type': type, 'id': id, 'name': name, 'phone': phone, 'business': business, 'place': place,
      'loan_status': status, 'balance': balance, 'due_date': due, 'days_overdue': days,
    };

final rows = [
  row('client', 20, 'Amina Nakato', 'OVERDUE', balance: 120000, due: '2026-11-30', days: 10, phone: '0772 123456', business: 'Amina Shop', place: 'Nakawa, Kampala'),
  row('startup', 7, 'Green Startup', 'OUTSTANDING', balance: 50000, due: '2026-12-15', place: 'Ntinda'),
  row('client', 21, 'Grace Auma', 'PENDING'),
  row('client', 22, 'Joy Atim', 'NONE', phone: '0700 000001'),
];

Future<TestRig> openMyClients(WidgetTester tester, {void Function(FakeBackend b)? setup}) async {
  final rig = TestRig(session: StoredSession('t', AppUser.fromJson(FakeBackend.user(10, 2, 'staff', 'Ruth'))));
  rig.backend.emptyOfficerData();
  rig.backend.handlers['whoami'] = (_) => FakeBackend.ok(FakeBackend.user(10, 2, 'staff', 'Ruth'));
  rig.backend.handlers['officer_my_clients'] = (req) {
    final filter = req.body['filter'];
    final q = (req.body['q'] as String? ?? '').toLowerCase();
    final list = rows.where((r) {
      if (filter == 'overdue' && r['loan_status'] != 'OVERDUE') return false;
      if (filter == 'owing' && !['OVERDUE', 'OUTSTANDING'].contains(r['loan_status'])) return false;
      return q.isEmpty || (r['name'] as String).toLowerCase().contains(q);
    }).toList();
    return FakeBackend.ok({'clients': list, 'counts': {'all': 4, 'owing': 2, 'overdue': 1}, 'offset': 0, 'has_more': false});
  };
  setup?.call(rig.backend);
  rig.services.auth.start();
  await tester.pumpWidget(NsimbiApp(services: rig.services));
  await tester.pumpAndSettle();
  await tester.tap(find.byKey(const Key('my-clients')));
  await tester.pumpAndSettle();
  return rig;
}

void main() {
  test('loan lines in an officer\'s words', () {
    MyClient c(Map<String, dynamic> j) => MyClient.fromJson(j);
    expect(c(rows[0]).loanLabel, '10 days overdue · UGX 120,000');
    expect(c(rows[1]).loanLabel, 'Owes UGX 50,000 · due 15 Dec 2026');
    expect(c(rows[2]).loanLabel, 'Application being reviewed');
    expect(c(rows[3]).loanLabel, 'No loan');
    expect(c(row('client', 1, 'A', 'OVERDUE', balance: 1000, days: 1)).loanLabel, '1 day overdue · UGX 1,000');
  });

  testWidgets('lists the officer\'s clients with counts; asks for nothing but the list', (tester) async {
    final rig = await openMyClients(tester);
    expect(find.text('Amina Nakato'), findsOneWidget);
    expect(find.text('10 days overdue · UGX 120,000'), findsOneWidget);
    expect(find.text('Green Startup'), findsOneWidget);
    expect(find.text('All (4)'), findsOneWidget);
    expect(find.text('Overdue (1)'), findsOneWidget);
    final req = rig.backend.sent('officer_my_clients').single;
    expect(req.body.containsKey('officer_id'), isFalse);
    expect(req.body['filter'], 'all');
  });

  testWidgets('filters and search go to the server', (tester) async {
    final rig = await openMyClients(tester);
    await tester.tap(find.byKey(const Key('my-clients-filter-overdue')));
    await tester.pumpAndSettle();
    expect(rig.backend.sent('officer_my_clients').last.body['filter'], 'overdue');
    expect(find.text('Amina Nakato'), findsOneWidget);
    expect(find.text('Green Startup'), findsNothing);

    await tester.tap(find.byKey(const Key('my-clients-filter-all')));
    await tester.enterText(find.byKey(const Key('my-clients-search')), 'grace');
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pumpAndSettle();
    expect(rig.backend.sent('officer_my_clients').last.body['q'], 'grace');
    expect(find.text('Grace Auma'), findsOneWidget);
    expect(find.text('Amina Nakato'), findsNothing);

    await tester.enterText(find.byKey(const Key('my-clients-search')), 'nobody');
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pumpAndSettle();
    expect(find.text('No clients match.'), findsOneWidget);
  });

  testWidgets('call opens the dialer with the number', (tester) async {
    final rig = await openMyClients(tester);
    await tester.tap(find.byKey(const Key('my-client-client-20')));
    await tester.pumpAndSettle();
    expect(find.text('0772 123456'), findsOneWidget);
    await tester.tap(find.byKey(const Key('client-call')));
    await tester.pumpAndSettle();
    expect(rig.dialer.dialled, ['0772 123456']);
    expect(find.textContaining('Number copied'), findsNothing);
  });

  testWidgets('a phone that cannot dial copies the number instead', (tester) async {
    final rig = await openMyClients(tester);
    rig.dialer.canDial = false;
    String? copied;
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'Clipboard.setData') copied = (call.arguments as Map)['text'] as String?;
      return null;
    });
    addTearDown(() => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, null));
    await tester.tap(find.byKey(const Key('my-client-client-20')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('client-call')));
    await tester.pumpAndSettle();
    expect(find.text('Number copied: 0772 123456'), findsOneWidget);
    expect(copied, '0772 123456');
    expect(find.byKey(const Key('client-call')), findsNothing); // sheet closed so the message shows
  });

  testWidgets('no call button without a phone number', (tester) async {
    await openMyClients(tester);
    await tester.tap(find.byKey(const Key('my-client-startup-7')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('client-call')), findsNothing);
    expect(find.byKey(const Key('client-log-trip')), findsOneWidget);
  });

  testWidgets('log a trip to them: the form starts with the client and place', (tester) async {
    await openMyClients(tester);
    await tester.tap(find.byKey(const Key('my-client-client-20')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('client-log-trip')));
    await tester.pumpAndSettle();
    expect(find.text('Nakawa, Kampala'), findsOneWidget);
    expect(find.text('Client: Amina Nakato'), findsOneWidget);
  });

  testWidgets('the three dots on a client call them or log a trip', (tester) async {
    final rig = await openMyClients(tester);
    await tester.tap(find.byKey(const Key('client-menu-startup-7')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('action-view')), findsOneWidget);
    expect(find.byKey(const Key('action-call')), findsNothing, reason: 'no phone number');
    await tester.tapAt(const Offset(5, 5));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('client-menu-client-20')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('action-call')));
    await tester.pumpAndSettle();
    expect(rig.dialer.dialled, ['0772 123456']);

    await tester.tap(find.byKey(const Key('client-menu-client-20')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('action-log-trip')));
    await tester.pumpAndSettle();
    expect(find.text('Client: Amina Nakato'), findsOneWidget);
  });

  testWidgets('a failed load says why and can be retried', (tester) async {
    var fail = true;
    final rig = await openMyClients(tester, setup: (b) {
      final ok = b.handlers['officer_my_clients']!;
      b.handlers['officer_my_clients'] = (req) => fail ? FakeBackend.json(500, {'status': 'error', 'message': 'Something went wrong. Please try again.'}) : ok(req);
    });
    expect(find.text('Something went wrong. Please try again.'), findsOneWidget);
    fail = false;
    await tester.tap(find.text('Retry'));
    await tester.pumpAndSettle();
    expect(find.text('Amina Nakato'), findsOneWidget);
    expect(rig.backend.sent('officer_my_clients').length, 2);
  });
}
