import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nsimbi_impact/app.dart';
import 'package:nsimbi_impact/auth/session_store.dart';
import 'package:nsimbi_impact/auth/user.dart';
import 'package:nsimbi_impact/l10n/l10n.dart';

import 'fakes.dart';
import 'client_features_test.dart' show tapHome;
import 'staff_loans_test.dart' show openStaff, staffMember, tapApply;
import 'backoffice_test.dart' show backOfficeData;
import 'my_clients_test.dart' show rows;
import 'register_test.dart' show fillStep1, fillStep2, openSignUp, tapButton;
import 'role_ui_test.dart' show startApp;
import 'startup_eso_test.dart' show esoData, startupData;

/// Luganda and Kiswahili are often longer than the English. Opens every screen
/// one tap (and from the tabs, two taps) from each home on a small phone, in
/// each language, and reports anything that does not fit.
const _small = Size(360, 640);

Map<String, dynamic> _client(String status) => {
  'unread_notifications': 120, 'loan_id': 41, 'fname': 'Amina', 'loan_status': status, 'loan_balance': status == 'OVERDUE' ? 230000 : 0,
  'loan_limit': 500000, 'approved_amount': 345000, 'monthly_installment': 115000, 'credit_score': 7,
  'pending_payment_total': status == 'OVERDUE' ? 50000 : 0, 'due_date': '2026-12-01', 'next_payment': '2026-12-20',
  if (status == 'OFFERED')
    'offer': {
      'loan_id': 41, 'product_name': 'Business Loan', 'requested_amount': 300000, 'approved_amount': 200000, 'principal': 200000,
      'interest_rate': 5, 'total_interest': 30000, 'processing_fee': 10000, 'net_disbursement': 190000, 'total_repayment': 230000,
      'installments': 3, 'installment_amount': 76700, 'installment_unit': 'monthly', 'term_label': '3 months', 'late_rate': 5, 'status': 'OFFERED',
    },
};

void _member(FakeBackend b, String status) {
  b.loginAs(3, 3, 'client', 'Amina');
  b.handlers['get_client'] = (_) => FakeBackend.ok(_client(status));
  b.handlers['get_loans'] = (_) => FakeBackend.json(200, {
    'status': 'success',
    'loans': [
      for (final s in ['OVERDUE', 'CLEARED'])
        {
          'loan_id': s.length, 'loan_amount': 300000, 'interest': 45000, 'interest_rate': 5, 'sur_charge': 5000, 'approved_amount': 345000,
          'loan_balance': s == 'OVERDUE' ? 230000 : 0, 'loan_period': 3, 'loan_period_unit': 'months', 'loan_start_date': '2026-10-01',
          'due_date': '2027-01-01', 'next_payment': '2026-12-20', 'loan_status': s, 'monthly_installment': 115000,
        },
    ],
  });
  b.handlers['get_notifications'] = (_) => FakeBackend.ok({
    'notifications': [
      {
        'id': 1, 'loan_id': 41, 'event': 'payment_due', 'title': 'Loan payment due on 24 Jan 2027', 'is_new': true,
        'body': 'UGX 497,467 for loan #41 is due on 24 Jan 2027.', 'created_at': '2027-01-17 08:00:00',
      },
    ],
  });
  b.handlers['get_book_summary'] = (_) => FakeBackend.ok({'period': 'today', 'money_in': 1500000, 'money_out': 2900000});
  b.handlers['get_book_entries'] = (_) => FakeBackend.ok({
    'entries': [
      for (final t in ['sale', 'purchase', 'expense'])
        {'id': t.length, 'type': t, 'item_name': 'Maize flour', 'quantity': 2, 'unit': 'bags', 'amount': 1400000, 'entry_date': '2026-12-12 10:00:00'},
    ],
    'has_more': true,
  });
}

typedef _Home = ({String name, int role, String audience, void Function(FakeBackend b) setup});

final _homes = <_Home>[
  for (final s in ['OVERDUE', 'OFFERED', 'NONE']) (name: 'client $s', role: 3, audience: 'client', setup: (b) => _member(b, s)),
  for (final ok in [true, false])
    (
      name: 'startup ${ok ? 'approved' : 'waiting'}', role: 5, audience: 'startup',
      setup: (b) => b.handlers['startup_get'] = (_) => FakeBackend.ok(startupData(approved: ok, canApply: ok)),
    ),
  (name: 'eso', role: 7, audience: 'eso', setup: (b) => b.handlers['eso_get'] = (_) => FakeBackend.ok(esoData())),
  (name: 'admin', role: 1, audience: 'back_office', setup: backOfficeData),
  (
    name: 'officer', role: 2, audience: 'staff',
    setup: (b) {
      b.emptyOfficerData();
      b.handlers['officer_my_clients'] = (_) =>
          FakeBackend.ok({'clients': rows, 'counts': {'all': 4, 'owing': 2, 'overdue': 1}, 'offset': 0, 'has_more': true});
    },
  ),
];

void main() {
  setUpAll(() async {
    // The test font is far wider than the phone's: measure with the real one.
    var dir = File(Platform.resolvedExecutable).parent;
    while (!Directory('${dir.path}/artifacts/material_fonts').existsSync() && dir.path != dir.parent.path) {
      dir = dir.parent;
    }
    for (final family in ['Roboto']) {
      final fonts = FontLoader(family);
      for (final w in ['regular', 'medium', 'bold']) {
        final f = Directory('${dir.path}/artifacts/material_fonts').listSync().whereType<File>().firstWhere((f) => f.path.toLowerCase().endsWith('roboto-$w.ttf'));
      fonts.addFont(Future.value(ByteData.sublistView(f.readAsBytesSync())));
      }
      await fonts.load();
    }
  });
  tearDown(() => debugSetLanguage(AppLanguage.en));

  for (final language in AppLanguage.values) {
    for (final home in _homes) {
      testWidgets('${home.name} fits a small phone in ${language.name}', (tester) async {
        tester.view.physicalSize = _small;
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        final problems = <String>{};
        final old = FlutterError.onError;
        var where = 'home';
        final visited = <String>[];
        FlutterError.onError = (d) => problems.add('$where: ${d.exceptionAsString().split('\n').first} ${_creator(d)}');

        Future<void> open() async {
          await tester.pumpWidget(const SizedBox());
          final rig = TestRig(session: StoredSession('t', AppUser.fromJson(FakeBackend.user(9, home.role, home.audience, 'Nalubega'))));
          rig.backend.loginAs(9, home.role, home.audience, 'Nalubega');
          home.setup(rig.backend);
          rig.languageStore.code = language.name;
          rig.services.auth.start();
          await rig.services.language.load();
          await tester.pumpWidget(NsimbiApp(services: rig.services));
          await tester.pumpAndSettle();
        }

        Future<void> look() async {
          problems.addAll(_cut(tester).map((s) => '$where: cut off "$s"'));
          // Down the page: lists build as they are scrolled.
          for (var i = 0; i < 8; i++) {
            final s = find.byType(Scrollable).hitTestable();
            final vertical = s.evaluate().where((e) => (e.widget as Scrollable).axis == Axis.vertical);
            if (vertical.isEmpty) return;
            await tester.drag(find.byWidget(vertical.first.widget), const Offset(0, -350), warnIfMissed: false);
            await tester.pumpAndSettle();
            problems.addAll(_cut(tester).map((s) => '$where: cut off "$s"'));
          }
        }

        await open();
        await look();
        final keys = _tappable(tester);
        await open();
        keys.addAll(_tappable(tester));
        for (final key in keys) {
          where = '$key';
          await open();
          Future<bool> tap(Key k) async {
            final f = find.byKey(k);
            if (f.evaluate().isEmpty) {
              final list = find.byType(Scrollable).hitTestable();
              if (list.evaluate().isEmpty) return false;
              for (var i = 0; i < 8 && f.evaluate().isEmpty; i++) {
                await tester.drag(list.first, const Offset(0, -300), warnIfMissed: false);
                await tester.pumpAndSettle();
              }
            }
            if (f.evaluate().isEmpty) return false;
            await Scrollable.ensureVisible(tester.element(f.first), alignment: 0.5);
            await tester.pumpAndSettle();
            await tester.tap(f.first, warnIfMissed: false);
            await tester.pumpAndSettle();
            return true;
          }

          if (!await tap(key)) continue;
          visited.add('$key');
          await look();
          final next = _tappable(tester).difference(keys);
          for (final k in next) {
            where = '$key > $k';
            await open();
            if (await tap(key) && await tap(k)) {
              visited.add(where);
              await look();
            }
          }
        }
        await tester.pumpWidget(const SizedBox());
        FlutterError.onError = old;
        // debugPrint('OPENED ${home.name} ${language.name}: $visited');
        expect(problems, isEmpty, reason: problems.join('\n'));
      });
    }
  }

  for (final language in AppLanguage.values) {
    Future<Set<String>> check(WidgetTester tester, Future<void> Function(Future<void> Function(String) look) visit) async {
      tester.view.physicalSize = _small;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      debugSetLanguage(language);
      final problems = <String>{};
      await visit((where) async {
        for (var i = 0; i < 12; i++) {
          problems.addAll(_cut(tester).map((s) => '$where: cut off "$s"'));
          final list = find.byType(ListView).hitTestable();
          if (list.evaluate().isEmpty) break;
          await tester.drag(list.first, const Offset(0, -300), warnIfMissed: false);
          await tester.pumpAndSettle();
        }
        // Back to the top: the form helpers only scroll down.
        final list = find.byType(ListView).hitTestable();
        if (list.evaluate().isEmpty) return;
        await tester.drag(list.first, const Offset(0, 10000), warnIfMissed: false);
        await tester.pumpAndSettle();
      });
      return problems;
    }

    testWidgets('sign-up fits a small phone in ${language.name}', (tester) async {
      final problems = await check(tester, (look) async {
        await openSignUp(tester);
        await tapButton(tester, 'reg-next');
        await look('sign-up 1 with errors');
        await fillStep1(tester);
        await tapButton(tester, 'reg-next');
        await tapButton(tester, 'reg-next');
        await look('sign-up 2 with errors');
        await fillStep2(tester);
        await tapButton(tester, 'reg-next');
        expect(find.text(t('Step {n} of 3', {'n': 3})), findsOneWidget);
        await look('sign-up 3');
      });
      expect(problems, isEmpty, reason: problems.join('\n'));
    });

    testWidgets('the staff loan form fits a small phone in ${language.name}', (tester) async {
      final problems = await check(tester, (look) async {
        final rig = await openStaff(tester, staffMember());
        await tapHome(tester, 'action-apply');
        await tapApply(tester, 'kind-business');
        await look('staff loan');
        await tapApply(tester, 'payout-bank');
        await tapApply(tester, 'apply-send');
        await look('staff loan errors');
        expect(rig.backend.sent('request_loan'), isEmpty);
      });
      expect(problems, isEmpty, reason: problems.join('\n'));
    });

    testWidgets('the plan and trips fit a small phone in ${language.name}', (tester) async {
      final problems = await check(tester, (look) async {
        final saved = StoredSession('t', AppUser.fromJson(FakeBackend.user(10, 2, 'staff')));
        for (final page in ["This week's plan", 'My trips']) {
          await tester.pumpWidget(const SizedBox());
          await startApp(tester, session: saved, setup: (b) {
            b.loginAs(10, 2, 'staff');
            b.emptyOfficerData();
          });
          await tester.scrollUntilVisible(find.text(t(page)), 100, scrollable: find.byType(Scrollable).first);
          await tester.tap(find.text(t(page)));
          await tester.pumpAndSettle();
          if (page == 'My trips') {
            await look(page);
            continue;
          }
          await tester.tap(find.byKey(const Key('plan-edit')));
          await tester.pumpAndSettle();
          await tester.tap(find.byKey(const Key('plan-save')));
          await tester.pumpAndSettle();
          await look('plan');
          await tester.ensureVisible(find.byKey(const Key('add-item')));
          await tester.tap(find.byKey(const Key('add-item')));
          await tester.pumpAndSettle();
          await look('planned visit');
        }
      });
      expect(problems, isEmpty, reason: problems.join('\n'));
    });
  }
}

String _creator(FlutterErrorDetails d) => RegExp(r'\w+:file\S+').firstMatch(d.toString())?.group(0) ?? '';

/// Texts on screen that do not fit the lines they are given. Measured again in
/// Roboto, as styles that name no font are drawn in the wide test font here.
Set<String> _cut(WidgetTester tester) {
  final cut = <String>{};
  for (final r in tester.allRenderObjects.whereType<RenderParagraph>()) {
    if (!r.attached || !r.hasSize || !r.didExceedMaxLines) continue;
    final text = r.text.toPlainText();
    final painter = TextPainter(
      text: TextSpan(text: text, style: (r.text.style ?? const TextStyle()).copyWith(fontFamily: 'Roboto')),
      textDirection: TextDirection.ltr,
      maxLines: r.maxLines,
      textScaler: r.textScaler,
    )..layout(maxWidth: r.constraints.maxWidth);
    if (painter.didExceedMaxLines) cut.add(text);
    painter.dispose();
  }
  return cut;
}

/// Keys (of this app's own widgets) of what can be tapped now: anything named
/// that holds something tappable and is smaller than half the screen.
Set<Key> _tappable(WidgetTester tester) => {
  for (final e in find.byWidgetPredicate((w) => w.key is ValueKey<String>).evaluate())
    if (e.renderObject case final RenderBox box when box.hasSize && box.size.height < 300 && _inkIn(e)) e.widget.key!,
};

bool _inkIn(Element e) {
  if (e.widget case InkResponse(:final onTap) when onTap != null) return true;
  var found = false;
  e.visitChildren((c) => found = found || _inkIn(c));
  return found;
}
