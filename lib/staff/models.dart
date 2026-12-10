import '../api/api_client.dart';
import '../l10n/l10n.dart';

class Option {
  const Option(this.code, this.english);
  final String code;

  /// The English label, as the server sends it.
  final String english;

  /// Shown in the chosen language.
  String get label => t(english);
}

/// Picker lists. The server sends them (officer_outreach_options); these
/// copies of the same codes are used when the phone is offline.
class OutreachOptions {
  const OutreachOptions({
    required this.activities,
    required this.transport,
    required this.outcomes,
    this.maxAmount = 1000000,
    this.maxAgeDays = 31,
  });

  final List<Option> activities;
  final List<Option> transport;
  final List<Option> outcomes;
  final int maxAmount;
  final int maxAgeDays;

  static const fallback = OutreachOptions(
    activities: [
      Option('client_visit', 'Client visit'),
      Option('startup_visit', 'Startup visit'),
      Option('recruitment', 'Recruiting new clients'),
      Option('loan_follow_up', 'Loan application follow-up'),
      Option('repayment_follow_up', 'Repayment follow-up'),
      Option('training', 'Training or group meeting'),
      Option('eso_meeting', 'Meeting with an ESO'),
      Option('other', 'Other'),
    ],
    transport: [
      Option('boda', 'Boda boda'),
      Option('taxi', 'Taxi (matatu)'),
      Option('bus', 'Bus'),
      Option('special_hire', 'Special hire'),
      Option('own_vehicle', 'Own vehicle (fuel)'),
      Option('walk', 'Walked'),
      Option('other', 'Other'),
    ],
    outcomes: [
      Option('met', 'Met the client or startup'),
      Option('not_available', 'They were not available'),
      Option('application_started', 'Loan application started'),
      Option('repayment_collected', 'Repayment collected or confirmed'),
      Option('recruited', 'New client or startup recruited'),
      Option('training_held', 'Training or meeting held'),
      Option('other', 'Other'),
    ],
  );

  factory OutreachOptions.fromJson(Map<String, dynamic> j) {
    List<Option> list(dynamic v, List<Option> fb) {
      if (v is! List || v.isEmpty) return fb;
      return [
        for (final o in v)
          if (o is Map) Option(asString(o['code']), asString(o['label'])),
      ];
    }

    return OutreachOptions(
      activities: list(j['activities'], fallback.activities),
      transport: list(j['transport'], fallback.transport),
      outcomes: list(j['outcomes'], fallback.outcomes),
      maxAmount: asInt(j['max_amount'], fallback.maxAmount),
      maxAgeDays: asInt(j['max_age_days'], fallback.maxAgeDays),
    );
  }

  String label(List<Option> list, String? code) {
    if (code == null || code.isEmpty) return '';
    for (final o in list) {
      if (o.code == code) return o.label;
    }
    return code;
  }

  String activityLabel(String? c) => label(activities, c);
  String transportLabel(String? c) => label(transport, c);
  String outcomeLabel(String? c) => label(outcomes, c);

  /// Same rule as the server: free travel is only for these.
  static const zeroAmountTransport = {'walk', 'own_vehicle', 'other'};
}

/// A client or startup the officer can link a plan item or trip to.
class Subject {
  const Subject({required this.type, required this.id, required this.name, this.detail = '', this.district = ''});
  final String type; // client | startup
  final int id;
  final String name;
  final String detail;
  final String district;

  factory Subject.fromJson(Map<String, dynamic> j) => Subject(
    type: asString(j['type']),
    id: asInt(j['id']),
    name: asString(j['name']),
    detail: asString(j['detail']),
    district: asString(j['district']),
  );

  String get typeLabel => type == 'startup' ? t('Startup') : t('Client');
}

class PlanItem {
  PlanItem({
    this.id,
    required this.plannedDate,
    required this.location,
    required this.activity,
    this.subject,
    this.target = '',
    this.notes = '',
    this.tripCount = 0,
  });

  int? id;
  DateTime plannedDate;
  String location;
  String activity;
  Subject? subject;
  String target;
  String notes;
  int tripCount;

  factory PlanItem.fromJson(Map<String, dynamic> j) {
    final type = asString(j['subject_type']);
    final sid = asIntOrNull(j['subject_id']);
    return PlanItem(
      id: asInt(j['id']),
      plannedDate: parseDate(asString(j['planned_date'])) ?? DateTime.now(),
      location: asString(j['location']),
      activity: asString(j['activity']),
      subject: type.isNotEmpty && sid != null ? Subject(type: type, id: sid, name: asString(j['subject_name'])) : null,
      target: asString(j['target']),
      notes: asString(j['notes']),
      tripCount: asInt(j['trip_count']),
    );
  }

  Map<String, dynamic> toJson() => {
    if (id != null) 'id': id,
    'planned_date': formatDate(plannedDate),
    'location': location,
    'activity': activity,
    'subject_type': subject?.type ?? '',
    'subject_id': subject?.id ?? 0,
    'target': target,
    'notes': notes,
  };

  PlanItem copy() => PlanItem(
    id: id,
    plannedDate: plannedDate,
    location: location,
    activity: activity,
    subject: subject,
    target: target,
    notes: notes,
    tripCount: tripCount,
  );
}

class Plan {
  Plan({required this.id, required this.weekStart, this.notes = '', required this.items});
  final int id;
  final DateTime weekStart;
  final String notes;
  final List<PlanItem> items;

  factory Plan.fromJson(Map<String, dynamic> j) => Plan(
    id: asInt(j['id']),
    weekStart: parseDate(asString(j['week_start'])) ?? mondayOf(DateTime.now()),
    notes: asString(j['notes']),
    items: [
      for (final i in (j['items'] as List? ?? const []))
        if (i is Map) PlanItem.fromJson(i.cast<String, dynamic>()),
    ],
  );
}

class WeekPlan {
  const WeekPlan({required this.weekStart, required this.editable, this.plan});
  final DateTime weekStart;
  final bool editable;
  final Plan? plan;
}

class TravelLog {
  const TravelLog({
    required this.id,
    required this.clientKey,
    required this.tripAt,
    required this.amount,
    required this.transport,
    required this.destination,
    this.purpose = '',
    this.planItemId,
    this.planItemLabel = '',
    this.subjectType,
    this.subjectName,
    this.outcome,
    this.outcomeNotes = '',
  });

  final int id;
  final String clientKey;
  final DateTime tripAt;
  final int amount;
  final String transport;
  final String destination;
  final String purpose;
  final int? planItemId;
  final String planItemLabel;
  final String? subjectType;
  final String? subjectName;
  final String? outcome;
  final String outcomeNotes;

  factory TravelLog.fromJson(Map<String, dynamic> j) {
    final type = asString(j['subject_type']);
    final outcome = asString(j['outcome']);
    final itemDate = parseDate(asString(j['plan_item_date']));
    return TravelLog(
      id: asInt(j['id']),
      clientKey: asString(j['client_key']),
      tripAt: parseDateTime(asString(j['trip_at'])) ?? DateTime.now(),
      amount: asInt(j['amount']),
      transport: asString(j['transport']),
      destination: asString(j['destination']),
      purpose: asString(j['purpose']),
      planItemId: asIntOrNull(j['plan_item_id']),
      planItemLabel: itemDate == null ? '' : '${shortDay(itemDate)} · ${asString(j['plan_item_location'])}',
      subjectType: type.isEmpty ? null : type,
      subjectName: type.isEmpty ? null : asString(j['subject_name']),
      outcome: outcome.isEmpty ? null : outcome,
      outcomeNotes: asString(j['outcome_notes']),
    );
  }
}

class TravelLogPage {
  const TravelLogPage({required this.logs, required this.hasMore, required this.tripCount, required this.totalAmount});
  final List<TravelLog> logs;
  final bool hasMore;
  final int tripCount;
  final int totalAmount;
}

/* ------------------------------------------------------------ dates ---- */
// Uganda has one time zone (EAT, no daylight saving); the phone's local time
// is sent as-is, as the server expects.

DateTime dateOnly(DateTime d) => DateTime(d.year, d.month, d.day);

DateTime mondayOf(DateTime d) => dateOnly(d).subtract(Duration(days: d.weekday - DateTime.monday));

String _two(int n) => n.toString().padLeft(2, '0');

String formatDate(DateTime d) => '${d.year}-${_two(d.month)}-${_two(d.day)}';

String formatDateTime(DateTime d) => '${formatDate(d)} ${_two(d.hour)}:${_two(d.minute)}';

DateTime? parseDate(String s) {
  final m = RegExp(r'^(\d{4})-(\d{2})-(\d{2})').firstMatch(s.trim());
  if (m == null) return null;
  return DateTime(int.parse(m[1]!), int.parse(m[2]!), int.parse(m[3]!));
}

DateTime? parseDateTime(String s) {
  final m = RegExp(r'^(\d{4})-(\d{2})-(\d{2})[ T](\d{2}):(\d{2})').firstMatch(s.trim());
  if (m == null) return parseDate(s);
  return DateTime(int.parse(m[1]!), int.parse(m[2]!), int.parse(m[3]!), int.parse(m[4]!), int.parse(m[5]!));
}

const _days = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
const _months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
const monthNames = [
  'January',
  'February',
  'March',
  'April',
  'May',
  'June',
  'July',
  'August',
  'September',
  'October',
  'November',
  'December',
];

String shortDay(DateTime d) => '${_days[d.weekday - 1]} ${d.day} ${_months[d.month - 1]}';

String shortDate(DateTime d) => '${d.day} ${_months[d.month - 1]} ${d.year}';

String timeOfDay(DateTime d) => '${_two(d.hour)}:${_two(d.minute)}';

String weekLabel(DateTime monday) {
  final sunday = monday.add(const Duration(days: 6));
  return '${monday.day} ${_months[monday.month - 1]} – ${sunday.day} ${_months[sunday.month - 1]} ${sunday.year}';
}

/// "UGX 12,500"
String ugx(int amount) {
  final s = amount.abs().toString();
  final b = StringBuffer();
  for (var i = 0; i < s.length; i++) {
    if (i > 0 && (s.length - i) % 3 == 0) b.write(',');
    b.write(s[i]);
  }
  return 'UGX ${amount < 0 ? '-' : ''}$b';
}

/// One of the officer's own clients or startups, from officer_my_clients.
class MyClient {
  const MyClient({
    required this.type,
    required this.id,
    required this.name,
    this.phone = '',
    this.business = '',
    this.place = '',
    this.loanStatus = 'NONE',
    this.balance = 0,
    this.dueDate,
    this.daysOverdue = 0,
  });

  final String type; // client | startup
  final int id;
  final String name;
  final String phone;
  final String business;
  final String place;
  final String loanStatus;
  final int balance;
  final DateTime? dueDate;
  final int daysOverdue;

  factory MyClient.fromJson(Map<String, dynamic> j) => MyClient(
    type: asString(j['type']),
    id: asInt(j['id']),
    name: asString(j['name']),
    phone: asString(j['phone']),
    business: asString(j['business']),
    place: asString(j['place']),
    loanStatus: asString(j['loan_status']).toUpperCase(),
    balance: asInt(j['balance']),
    dueDate: parseDate(asString(j['due_date'])),
    daysOverdue: asInt(j['days_overdue']),
  );

  bool get overdue => loanStatus == 'OVERDUE';
  bool get owing => loanStatus == 'OUTSTANDING' || overdue;

  /// For the trip form and plans.
  Subject get subject => Subject(type: type, id: id, name: name, detail: business, district: place);

  /// The loan in an officer's words.
  String get loanLabel => switch (loanStatus) {
    'OVERDUE' => daysOverdue == 1
        ? t('1 day overdue · {amount}', {'amount': ugx(balance)})
        : t('{days} days overdue · {amount}', {'days': daysOverdue, 'amount': ugx(balance)}),
    'OUTSTANDING' => dueDate == null
        ? t('Owes {amount}', {'amount': ugx(balance)})
        : t('Owes {amount} · due {date}', {'amount': ugx(balance), 'date': shortDate(dueDate!)}),
    'PENDING' || 'INFO_PROVIDED' => t('Application being reviewed'),
    'INFO_REQUESTED' => t('Office asked for more information'),
    'OFFERED' => t('Offer sent, waiting for their answer'),
    'APPROVED' => t('Offer accepted, payout pending'),
    'CLEARED' => t('Last loan paid in full'),
    'REJECTED' => t('Last application not approved'),
    'DECLINED' => t('Declined the last offer'),
    _ => t('No loan'),
  };
}

class MyClientsPage {
  const MyClientsPage({required this.clients, required this.hasMore, this.all = 0, this.owing = 0, this.overdue = 0});
  final List<MyClient> clients;
  final bool hasMore;
  final int all;
  final int owing;
  final int overdue;
}
