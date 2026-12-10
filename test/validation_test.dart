import 'package:flutter_test/flutter_test.dart';
import 'package:nsimbi_impact/auth/user.dart';
import 'package:nsimbi_impact/staff/models.dart';
import 'package:nsimbi_impact/staff/plan_edit_screen.dart';
import 'package:nsimbi_impact/staff/trip_form_screen.dart';

void main() {
  final now = DateTime(2026, 12, 10, 12);
  Map<String, String> v({String amount = '5000', String? transport = 'boda', String dest = 'Nakawa', DateTime? at}) => validateTrip(
        amountText: amount,
        transport: transport,
        destination: dest,
        tripAt: at ?? now,
        now: now,
        options: OutreachOptions.fallback,
      );

  group('trip form', () {
    test('a normal trip passes', () => expect(v(), isEmpty));
    test('amount is required', () => expect(v(amount: ''), contains('amount')));
    test('amounts with commas are fine', () => expect(v(amount: '12,500'), isEmpty));
    test('decimals are refused', () => expect(v(amount: '12.5'), contains('amount')));
    test('over the limit is refused', () => expect(v(amount: '1000001'), contains('amount')));
    test('zero needs walking, own vehicle or other', () {
      expect(v(amount: '0'), contains('amount'));
      expect(v(amount: '0', transport: 'walk'), isEmpty);
    });
    test('transport is required', () => expect(v(transport: null), contains('transport')));
    test('destination is required', () => expect(v(dest: '  '), contains('destination')));
    test('future trips are refused', () => expect(v(at: now.add(const Duration(hours: 1))), contains('trip_at')));
    test('a few minutes of clock drift is allowed', () => expect(v(at: now.add(const Duration(minutes: 10))), isEmpty));
    test('trips over a month old are refused', () => expect(v(at: now.subtract(const Duration(days: 32))), contains('trip_at')));
    test('no receipt field exists', () => expect(v().keys, isNot(contains('receipt'))));
  });

  group('plan items', () {
    final monday = DateTime(2026, 12, 7);
    test('a complete item passes', () {
      expect(validatePlanItem(PlanItem(plannedDate: DateTime(2026, 12, 9), location: 'Nakawa', activity: 'client_visit'), monday), isEmpty);
    });
    test('day outside the week, no place, no activity', () {
      final e = validatePlanItem(PlanItem(plannedDate: DateTime(2026, 12, 14), location: ' ', activity: ''), monday);
      expect(e.keys, containsAll(['planned_date', 'location', 'activity']));
    });
  });

  group('dates and money', () {
    test('mondayOf', () {
      expect(mondayOf(DateTime(2026, 12, 10, 15)), DateTime(2026, 12, 7));
      expect(mondayOf(DateTime(2026, 12, 13)), DateTime(2026, 12, 7));
      expect(mondayOf(DateTime(2026, 12, 7)), DateTime(2026, 12, 7));
    });
    test('formats', () {
      expect(formatDateTime(DateTime(2026, 1, 2, 3, 4)), '2026-01-02 03:04');
      expect(ugx(1234567), 'UGX 1,234,567');
      expect(ugx(500), 'UGX 500');
    });
  });

  group('audience', () {
    test('server value wins', () => expect(audienceFrom('client', 2), Audience.client));
    test('role fallback matches the backend', () {
      expect(audienceFrom(null, 2), Audience.staff);
      expect(audienceFrom(null, 3), Audience.client);
      expect(audienceFrom(null, 4), Audience.client);
      expect(audienceFrom(null, 5), Audience.startup);
      expect(audienceFrom(null, 7), Audience.eso);
      expect(audienceFrom(null, 1), Audience.backOffice);
      expect(audienceFrom(null, 6), Audience.backOffice);
      expect(audienceFrom(null, 99), Audience.unknown);
    });
  });
}
