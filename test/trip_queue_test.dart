import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:nsimbi_impact/staff/trip_queue.dart';

import 'fakes.dart';

PendingTrip trip(int owner, {String? key, int amount = 5000}) => PendingTrip(
      ownerId: owner,
      savedAt: DateTime(2026, 12, 10, 9),
      payload: {
        'client_key': key ?? newClientKey(),
        'trip_at': '2026-12-10 09:00',
        'amount': amount,
        'transport': 'boda',
        'destination': 'Nakawa',
      },
    );

void main() {
  test('client keys are random version-4 UUIDs', () {
    final a = newClientKey();
    final b = newClientKey();
    expect(a, matches(RegExp(r'^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$')));
    expect(a, isNot(b));
  });

  test('a trip the server confirms is removed from the phone', () async {
    final rig = TestRig()..backend.acceptTrips();
    final r = await rig.services.trips.submit(rig.services.outreach, trip(1));
    expect(r.outcome, SendOutcome.saved);
    expect(rig.services.trips.forOwner(1), isEmpty);
    expect(rig.backend.storedTrips, hasLength(1));
  });

  test('offline: kept as pending, then sent once with the same key', () async {
    final rig = TestRig()..backend.acceptTrips();
    final t = trip(1);
    rig.backend.offline = true;
    final r = await rig.services.trips.submit(rig.services.outreach, t);
    expect(r.outcome, SendOutcome.offline);
    expect(rig.services.trips.forOwner(1).single.state, PendingState.waiting);

    rig.backend.offline = false;
    final s = await rig.services.trips.sync(rig.services.outreach, 1);
    expect(s.saved, 1);
    expect(rig.services.trips.forOwner(1), isEmpty);
    final sentKeys = rig.backend.sent('officer_add_travel_log').map((q) => q.body['client_key']).toSet();
    expect(sentKeys, {t.clientKey});
  });

  test('a request that reached the server but timed out is not stored twice', () async {
    final rig = TestRig()..backend.acceptTrips();
    final store = rig.backend.handlers['officer_add_travel_log']!;
    var answerLost = true;
    rig.backend.handlers['officer_add_travel_log'] = (req) {
      final res = store(req); // the server stores the trip...
      if (answerLost) {
        answerLost = false;
        throw const SocketException('connection reset'); // ...but the answer never arrives
      }
      return res;
    };
    final t = trip(1);
    final first = await rig.services.trips.submit(rig.services.outreach, t);
    expect(first.outcome, SendOutcome.offline);
    expect(rig.services.trips.forOwner(1).single.state, PendingState.waiting);

    final s = await rig.services.trips.sync(rig.services.outreach, 1);
    expect(s.saved, 1);
    expect(rig.backend.sent('officer_add_travel_log'), hasLength(2));
    expect(rig.backend.storedTrips, hasLength(1));
    expect(rig.services.trips.forOwner(1), isEmpty);
  });

  test('a duplicate answer from the server counts as saved', () async {
    final rig = TestRig()..backend.acceptTrips();
    final t = trip(1);
    rig.backend.storedTrips[t.clientKey] = t.payload; // already on the server
    final r = await rig.services.trips.submit(rig.services.outreach, t);
    expect(r.outcome, SendOutcome.saved);
    expect(rig.backend.storedTrips, hasLength(1));
  });

  test('refused by the server (422): kept, marked for fixing, not resent', () async {
    final rig = TestRig();
    rig.backend.handlers['officer_add_travel_log'] = (_) => FakeBackend.json(422, {
          'status': 'error',
          'message': 'Please check the highlighted fields.',
          'errors': {'trip_at': 'Trips older than 31 days cannot be logged here.'},
        });
    rig.backend.offline = true;
    await rig.services.trips.submit(rig.services.outreach, trip(1));
    rig.backend.offline = false;
    await rig.services.trips.sync(rig.services.outreach, 1);
    final p = rig.services.trips.forOwner(1).single;
    expect(p.state, PendingState.rejected);
    expect(p.fieldErrors['trip_at'], contains('31 days'));
    final before = rig.backend.sent('officer_add_travel_log').length;
    await rig.services.trips.sync(rig.services.outreach, 1);
    expect(rig.backend.sent('officer_add_travel_log').length, before);
  });

  test('session refused (401): sync stops and trips are kept', () async {
    final rig = TestRig();
    rig.backend.handlers['officer_add_travel_log'] = (_) => FakeBackend.json(401, {'status': 'error', 'message': 'Invalid or expired token'});
    rig.backend.offline = true;
    await rig.services.trips.submit(rig.services.outreach, trip(1));
    await rig.services.trips.submit(rig.services.outreach, trip(1));
    rig.backend.offline = false;
    final s = await rig.services.trips.sync(rig.services.outreach, 1);
    expect(s.stoppedBy?.outcome, SendOutcome.signedOut);
    expect(rig.backend.sent('officer_add_travel_log').length, 3); // 2 offline attempts + 1
    expect(rig.services.trips.forOwner(1), hasLength(2));
  });

  test("only the signed-in officer's trips are sent", () async {
    final rig = TestRig()..backend.acceptTrips();
    rig.backend.offline = true;
    await rig.services.trips.submit(rig.services.outreach, trip(1));
    await rig.services.trips.submit(rig.services.outreach, trip(2));
    rig.backend.offline = false;
    await rig.services.trips.sync(rig.services.outreach, 2);
    expect(rig.services.trips.forOwner(1), hasLength(1));
    expect(rig.services.trips.forOwner(2), isEmpty);
  });

  test('pending trips survive an app restart', () async {
    final rig = TestRig();
    rig.backend.offline = true;
    final t = trip(1, amount: 7000);
    await rig.services.trips.submit(rig.services.outreach, t);
    final restarted = TripQueue(rig.queueStorage);
    await restarted.load();
    final p = restarted.forOwner(1).single;
    expect(p.clientKey, t.clientKey);
    expect(p.amount, 7000);
    expect(jsonDecode(rig.queueStorage.contents!), isA<List>());
  });
}
