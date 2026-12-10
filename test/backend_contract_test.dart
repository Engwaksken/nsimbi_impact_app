// Runs the app's real API code against a running backend.
// Skipped unless BACKEND_URL is set. The database must hold the fixtures
// made by tests/outreach_api_test.php in the backend repo, e.g.:
//   flutter test test/backend_contract_test.dart --dart-define=BACKEND_URL=http://127.0.0.1:8098/api.php
import 'package:flutter_test/flutter_test.dart';
import 'package:nsimbi_impact/api/api_client.dart';
import 'package:nsimbi_impact/auth/auth_controller.dart';
import 'package:nsimbi_impact/auth/session_store.dart';
import 'package:nsimbi_impact/auth/user.dart';
import 'package:nsimbi_impact/staff/models.dart';
import 'package:nsimbi_impact/staff/outreach_api.dart';
import 'package:nsimbi_impact/staff/trip_queue.dart';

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
}
