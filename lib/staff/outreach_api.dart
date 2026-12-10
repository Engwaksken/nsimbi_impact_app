import '../api/api_client.dart';
import 'models.dart';

/// The officer actions in docs/mobile-api-outreach.md (backend repo).
/// The server takes the officer from the token; no officer id is ever sent.
class OutreachApi {
  OutreachApi(this.api);
  final ApiClient api;

  Map<String, dynamic> _data(Map<String, dynamic> res) =>
      (res['data'] is Map) ? (res['data'] as Map).cast<String, dynamic>() : <String, dynamic>{};

  Future<OutreachOptions> options() async =>
      OutreachOptions.fromJson(_data(await api.call('officer_outreach_options')));

  Future<WeekPlan> getPlan(DateTime anyDayOfWeek) async {
    final d = _data(await api.call('officer_get_plan', {'week_start': formatDate(anyDayOfWeek)}));
    final plan = d['plan'];
    return WeekPlan(
      weekStart: parseDate(asString(d['week_start'])) ?? mondayOf(anyDayOfWeek),
      editable: d['editable'] == true,
      plan: plan is Map ? Plan.fromJson(plan.cast<String, dynamic>()) : null,
    );
  }

  /// Creates (planId null) or updates the week's plan. A create for a week
  /// that already has a plan throws ApiException 409 with data.plan_id.
  Future<Plan> savePlan({int? planId, required DateTime weekStart, required String notes, required List<PlanItem> items}) async {
    final d = _data(await api.call('officer_save_plan', {
      'plan_id': ?planId,
      'week_start': formatDate(weekStart),
      'notes': notes,
      'items': [for (final i in items) i.toJson()],
    }));
    return Plan.fromJson((d['plan'] as Map).cast<String, dynamic>());
  }

  Future<List<Subject>> searchSubjects(String q) async {
    final d = _data(await api.call('officer_search_subjects', {'q': q}));
    return [
      for (final r in (d['results'] as List? ?? const []))
        if (r is Map) Subject.fromJson(r.cast<String, dynamic>()),
    ];
  }

  /// The officer's own clients and startups with their current loan.
  /// [filter] is all, owing or overdue.
  Future<MyClientsPage> myClients({String q = '', String filter = 'all', int offset = 0}) async {
    final d = _data(await api.call('officer_my_clients', {'q': q, 'filter': filter, 'offset': offset}));
    final counts = (d['counts'] is Map) ? (d['counts'] as Map).cast<String, dynamic>() : const <String, dynamic>{};
    return MyClientsPage(
      clients: [
        for (final c in (d['clients'] as List? ?? const []))
          if (c is Map) MyClient.fromJson(c.cast<String, dynamic>()),
      ],
      hasMore: d['has_more'] == true,
      all: asInt(counts['all']),
      owing: asInt(counts['owing']),
      overdue: asInt(counts['overdue']),
    );
  }

  /// Sends one trip. Returns the stored trip; [duplicate] is true when the
  /// server already had this client_key (an earlier attempt got through).
  Future<({TravelLog log, bool duplicate})> addTravelLog(Map<String, dynamic> payload) async {
    final d = _data(await api.call('officer_add_travel_log', payload));
    return (log: TravelLog.fromJson((d['log'] as Map).cast<String, dynamic>()), duplicate: d['duplicate'] == true);
  }

  Future<TravelLogPage> travelLogs({required DateTime from, required DateTime to, int offset = 0}) async {
    final d = _data(await api.call('officer_get_travel_logs', {
      'from': formatDate(from),
      'to': formatDate(to),
      'offset': offset,
    }));
    return TravelLogPage(
      logs: [
        for (final l in (d['logs'] as List? ?? const []))
          if (l is Map) TravelLog.fromJson(l.cast<String, dynamic>()),
      ],
      hasMore: d['has_more'] == true,
      tripCount: asInt(d['trip_count']),
      totalAmount: asInt(d['total_amount']),
    );
  }
}
