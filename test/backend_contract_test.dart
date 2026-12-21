// Runs the app's real API code against a running backend.
// Skipped unless BACKEND_URL is set. The database must hold the fixtures
// made by tests/outreach_api_test.php, tests/startup_eso_api_test.php and
// tests/change_password_test.php in the backend repo (run them first), e.g.:
//   flutter test test/backend_contract_test.dart --dart-define=BACKEND_URL=http://127.0.0.1:8098/api.php
import 'package:flutter_test/flutter_test.dart';
import 'package:nsimbi_impact/api/api_client.dart';
import 'package:nsimbi_impact/auth/auth_controller.dart';
import 'package:nsimbi_impact/auth/session_store.dart';
import 'package:nsimbi_impact/auth/user.dart';
import 'package:nsimbi_impact/staff/models.dart';
import 'package:nsimbi_impact/staff/outreach_api.dart';
import 'package:nsimbi_impact/staff/trip_queue.dart';
import 'package:nsimbi_impact/startup/startup_api.dart';
import 'package:nsimbi_impact/startup/models.dart';
import 'package:nsimbi_impact/client/models.dart' show asMap, asMapList;
import 'package:nsimbi_impact/client/photo_source.dart';
import 'package:nsimbi_impact/register/register_api.dart';

import 'fakes.dart' show FakePhotoSource;

const backendUrl = String.fromEnvironment('BACKEND_URL');

void main() {
  final skip = backendUrl.isEmpty ? 'Set BACKEND_URL to run against a backend' : null;

  Future<(ApiClient, AuthController)> signIn(String login) async {
    final api = ApiClient(endpoint: Uri.parse(backendUrl));
    final auth = AuthController(api: api, store: MemorySessionStore());
    await auth.signIn(login, 'Test-pass-1');
    return (api, auth);
  }

  test('officer: audience, options, plan, trips and idempotent retry', () async {
    final (api, auth) = await signIn('officera_test');
    expect(auth.user!.audience, Audience.staff);
    final outreach = OutreachApi(api);

    final options = await outreach.options();
    expect(options.transport.map((o) => o.code), contains('boda'));

    final week = await outreach.getPlan(DateTime.now());
    expect(week.weekStart, mondayOf(DateTime.now()));
    expect(week.plan, isNotNull, reason: 'the PHP test leaves a plan for this week');
    final item = week.plan!.items.first;

    final subjects = await outreach.searchSubjects('');
    expect(subjects.map((s) => s.name), contains('ClientC Test'));
    expect(subjects.map((s) => s.name), isNot(contains('ClientD Test')));

    final queue = TripQueue(MemoryQueueStorage());
    final key = newClientKey();
    final payload = {
      'client_key': key,
      'trip_at': formatDateTime(DateTime.now().subtract(const Duration(minutes: 5))),
      'amount': 4000,
      'transport': 'taxi',
      'destination': 'Contract test',
      'plan_item_id': item.id,
      'subject_type': '',
      'subject_id': null,
      'outcome': 'met',
    };
    final before = await outreach.travelLogs(from: mondayOf(DateTime.now()).subtract(const Duration(days: 40)), to: DateTime.now());
    final r = await queue.submit(outreach, PendingTrip(ownerId: auth.user!.id, payload: payload, savedAt: DateTime.now()));
    expect(r.outcome, SendOutcome.saved);
    expect(r.log!.amount, 4000);
    expect(r.log!.planItemId, item.id);

    // Retry with the same key: the server returns the same trip.
    final again = await outreach.addTravelLog({...payload, 'amount': 9999});
    expect(again.duplicate, isTrue);
    expect(again.log.id, r.log!.id);
    expect(again.log.amount, 4000);

    final after = await outreach.travelLogs(from: mondayOf(DateTime.now()).subtract(const Duration(days: 40)), to: DateTime.now());
    expect(after.tripCount, before.tripCount + 1);
    expect(after.totalAmount, before.totalAmount + 4000);
  }, skip: skip);

  test('officer: server validation errors reach the app by field', () async {
    final (api, _) = await signIn('officera_test');
    try {
      await OutreachApi(api).addTravelLog({'client_key': newClientKey(), 'amount': 0, 'transport': 'boda'});
      fail('expected a validation error');
    } on ApiException catch (e) {
      expect(e.isValidation, isTrue);
      expect(e.fieldErrors.keys, containsAll(['trip_at', 'amount', 'destination']));
    }
  }, skip: skip);

  test('officer: creating a second plan for the week is a conflict with its id', () async {
    final (api, _) = await signIn('officera_test');
    final outreach = OutreachApi(api);
    final week = await outreach.getPlan(DateTime.now());
    try {
      await outreach.savePlan(
        weekStart: week.weekStart,
        notes: '',
        items: [PlanItem(plannedDate: week.weekStart, location: 'X', activity: 'other')],
      );
      fail('expected a conflict');
    } on ApiException catch (e) {
      expect(e.isConflict, isTrue);
      expect(asInt(e.data?['plan_id']), week.plan!.id);
    }
  }, skip: skip);

  test('officer: my clients reads the real list (fixtures from the PHP test)', () async {
    final (api, _) = await signIn('officera_test');
    final page = await OutreachApi(api).myClients();
    expect((page.all, page.owing, page.overdue), (4, 2, 1));
    final first = page.clients.first;
    expect(first.name, 'ClientC Test');
    expect(first.overdue, isTrue);
    expect(first.daysOverdue, 10);
    expect(first.loanLabel, '10 days overdue · UGX 120,000');
    expect(page.clients.map((c) => c.name), isNot(contains('ClientD Test')));
    final startup = page.clients.firstWhere((c) => c.type == 'startup');
    expect(startup.subject.id, greaterThan(0));
    expect((await OutreachApi(api).myClients(filter: 'overdue')).clients.map((c) => c.name), ['ClientC Test']);

    final (clientApi, _) = await signIn('clientc_test');
    await expectLater(OutreachApi(clientApi).myClients(), throwsA(isA<ApiException>().having((e) => e.isForbidden, '403', true)));
  }, skip: skip);

  test('client, startup and ESO cannot use officer actions', () async {
    for (final (login, audience) in [('clientc_test', Audience.client), ('startupu_test', Audience.startup), ('esou_test', Audience.eso)]) {
      final (api, auth) = await signIn(login);
      expect(auth.user!.audience, audience);
      await expectLater(OutreachApi(api).getPlan(DateTime.now()), throwsA(isA<ApiException>().having((e) => e.isForbidden, '403', true)));
      await expectLater(
        OutreachApi(api).addTravelLog({'client_key': newClientKey()}),
        throwsA(isA<ApiException>().having((e) => e.isForbidden, '403', true)),
      );
    }
  }, skip: skip);

  Matcher apiError(int code) => throwsA(isA<ApiException>().having((e) => e.statusCode, 'status', code));

  test('startup: its own loans, the website rules, contact details', () async {
    final (api, auth) = await signIn('startupa_se_test');
    expect(auth.user!.audience, Audience.startup);
    final startup = StartupApi(api);
    final d = await startup.load();
    expect(d.companyName, 'Alpha Ltd');
    expect(d.approved, isTrue);
    expect(d.loans.first.status, 'PENDING', reason: 'the PHP test leaves an LPO application');
    expect(d.loans.first.loanType, 'lpo');
    expect(d.loans.map((l) => l.typeLabel), everyElement(isNotEmpty));
    expect(d.canApply, isFalse);
    expect(d.inReview?.id, d.loans.first.id);
    expect(d.periods, hasLength(36));
    expect(d.periods[11].rate, closeTo(33.6, 0.001));
    expect(d.financingTypes.map((f) => f.code), ['standard', 'lpo', 'asset']);
    expect(d.districts, contains('Wakiso'));

    // One open application at a time, as on the website.
    await expectLater(
      startup.requestLoan(amount: 200000, months: 3, loanType: 'standard', financingParty: '', notes: '', expectedImpact: '', hasOtherLoans: null, attachments: const []),
      apiError(422),
    );
    // Nothing is owed on the pending application, so there is nothing to pay.
    await expectLater(
      startup.payLoan(loanId: d.loans.first.id, amount: 1000, method: 'mobile_money', reference: '', slip: PickedPhoto(FakePhotoSource.onePixelPng, 'slip.png')),
      apiError(422),
    );
    final values = {for (final f in startupContactFields) f: asString(d.profile[f])};
    await startup.updateContact(values);
    expect((await startup.load()).profile['email'], values['email']);

    await expectLater(EsoApi(api).load(), apiError(403));
  }, skip: skip);

  test('ESO: only its own startups, no loan information, the form is checked', () async {
    final (api, auth) = await signIn('esox_se_test');
    expect(auth.user!.audience, Audience.eso);
    final eso = EsoApi(api);
    final d = await eso.load();
    expect(d.name, 'ESO X');
    expect(d.startups.map((s) => s.companyName), containsAll(['Alpha Ltd', 'App Registered Ltd']));
    expect(d.startups.map((s) => s.companyName), isNot(contains('Beta Ltd')));
    expect(d.documentTypes.where((x) => x.required).map((x) => x.code), ['startup_national_id', 'startup_authority']);
    expect(d.passwordMinLength, 8);

    final raw = await api.call('eso_get');
    final keys = {for (final s in asMapList(asMap(raw['data'])['startups'])) ...s.keys};
    expect(keys.where((k) => k.contains('loan') || k.contains('balance') || k.contains('amount')), isEmpty);

    try {
      await eso.addStartup({'company_name': 'Contract Ltd'}, const {});
      fail('an incomplete registration must be refused');
    } on ApiException catch (e) {
      expect(e.statusCode, 422);
      expect(e.fieldErrors.keys, containsAll(['ceo_name', 'ceo_nin', 'username', 'password', 'doc_startup_national_id']));
    }

    await expectLater(StartupApi(api).load(), apiError(403));
  }, skip: skip);

  test('change password: wrong current refused, then changed and back', () async {
    // tests/change_password_test.php leaves rules_pw_test with this password.
    final api = ApiClient(endpoint: Uri.parse(backendUrl));
    final auth = AuthController(api: api, store: MemorySessionStore());
    await auth.signIn('rules_pw_test', 'Long-enough-1');
    try {
      await api.call('change_password', {'current_password': 'nope-nope', 'new_password': 'Contract-pass-2', 'confirm_password': 'Contract-pass-2'});
      fail('a wrong current password must be refused');
    } on ApiException catch (e) {
      expect(e.statusCode, 422);
      expect(e.fieldErrors.keys, ['current_password']);
    }
    await api.call('change_password', {'current_password': 'Long-enough-1', 'new_password': 'Contract-pass-2', 'confirm_password': 'Contract-pass-2'});
    final again = AuthController(api: ApiClient(endpoint: Uri.parse(backendUrl)), store: MemorySessionStore());
    await again.signIn('rules_pw_test', 'Contract-pass-2');
    expect(again.user, isNotNull);
    await api.call('change_password', {'current_password': 'Contract-pass-2', 'new_password': 'Long-enough-1', 'confirm_password': 'Long-enough-1'});
  }, skip: skip);

  test('sign-up: the choices load, and a refusal comes back by field without creating anything', () async {
    final reg = RegisterApi(ApiClient(endpoint: Uri.parse(backendUrl)));
    final o = await reg.options();
    expect(o.passwordMinLength, 8);
    expect(o.districts, contains('Wakiso'));
    expect(o.businessTypes, contains('Retail Shop'));
    expect(o.revenueRanges, isNotEmpty);

    final fields = {
      'fname': 'Contract', 'lname': 'Test', 'username': 'reg_test_contract', 'gender': 'Female', 'dob': '15-06-1990',
      'phone': '+256772900417', 'business_name': 'Shop', 'business_type': o.businessTypes.first, 'location': 'Nansana',
      'district': 'Wakiso', 'business_period': o.businessPeriods.first, 'amount_last': o.revenueRanges.first,
      'amount_this': o.revenueRanges.first, 'nok_name': 'Sara', 'nok_tel': '+256701000000', 'nok_rel': 'Sister',
      'nin': 'CM12345678ABCD', 'password': 'short12',
    };
    await expectLater(
      reg.register(fields, {}),
      throwsA(isA<ApiException>().having((e) => e.fieldErrors.keys, 'fields', contains('password'))),
    );
    await expectLater(
      reg.register({...fields, 'password': 'Secret-pass1'}, {}),
      throwsA(isA<ApiException>().having((e) => e.fieldErrors.keys, 'fields', contains('id_front'))),
      reason: 'photos are required; nothing is saved',
    );
  }, skip: skip);
}
