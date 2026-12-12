import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../audio/speaker_button.dart';
import '../api/api_client.dart';
import '../auth/user.dart';
import '../l10n/l10n.dart';
import '../services.dart';
import '../theme.dart';
import '../ui/common.dart';
import 'models.dart';
import 'subject_picker.dart';
import 'trip_queue.dart';

/// Checks a trip before sending, with the same rules as the server.
/// Returns field => message; empty when the trip is fine.
Map<String, String> validateTrip({
  required String amountText,
  required String? transport,
  required String destination,
  required DateTime tripAt,
  required DateTime now,
  required OutreachOptions options,
}) {
  final errors = <String, String>{};
  final digits = amountText.replaceAll(RegExp(r'[,\s]'), '');
  final amount = RegExp(r'^\d{1,7}$').hasMatch(digits) ? int.parse(digits) : null;
  if (transport == null || transport.isEmpty) errors['transport'] = t('Choose how you travelled.');
  if (amount == null) {
    errors['amount'] = digits.isEmpty ? t('Enter the amount you paid.') : t('Enter whole shillings, numbers only.');
  } else if (amount > options.maxAmount) {
    errors['amount'] = t('The amount must be at most {amount}.', {'amount': ugx(options.maxAmount)});
  } else if (amount == 0 && !OutreachOptions.zeroAmountTransport.contains(transport)) {
    errors['amount'] = t('Enter what you paid.');
  }
  if (destination.trim().isEmpty) errors['destination'] = t('Enter where you went.');
  if (tripAt.isAfter(now.add(const Duration(minutes: 15)))) {
    errors['trip_at'] = t('The trip time cannot be in the future.');
  } else if (tripAt.isBefore(now.subtract(Duration(days: options.maxAgeDays)))) {
    errors['trip_at'] = t('Trips older than {days} days cannot be logged here. Tell your supervisor.', {'days': options.maxAgeDays});
  }
  return errors;
}

/// The quick trip entry: amount, transport, where, and (optionally) which
/// planned activity, client or startup and outcome. Meant to take about 30
/// seconds. No receipt is needed.
class TripFormScreen extends StatefulWidget {
  const TripFormScreen({super.key, required this.user, this.retry, this.subject, this.place = '', this.clock = DateTime.now});

  final AppUser user;

  /// Opened from My clients: the trip is to this client, at [place].
  final Subject? subject;
  final String place;

  /// A pending trip the server refused, opened to be fixed and sent again.
  final PendingTrip? retry;
  final DateTime Function() clock;

  @override
  State<TripFormScreen> createState() => _TripFormScreenState();
}

class _TripFormScreenState extends State<TripFormScreen> {
  static const _quickAmounts = [1000, 2000, 3000, 5000, 10000];

  late final String _clientKey;
  final _amount = TextEditingController();
  final _destination = TextEditingController();
  final _purpose = TextEditingController();
  final _outcomeNotes = TextEditingController();

  OutreachOptions _options = OutreachOptions.fallback;
  List<PlanItem> _todayItems = [];
  bool _planLoaded = false;

  String? _transport = 'boda';
  late DateTime _tripAt;
  bool _timeChanged = false;
  PlanItem? _planItem;
  int? _planItemId;
  Subject? _subject;
  String? _outcome;
  bool _showDetails = false;

  Map<String, String> _errors = {};
  String? _formError;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    final retry = widget.retry;
    if (retry != null) {
      // Same client_key: the server stored nothing for it, and if it did, it
      // returns that trip instead of storing a second one.
      final p = retry.payload;
      _clientKey = retry.clientKey;
      _amount.text = asString(p['amount']);
      _transport = asString(p['transport']).isEmpty ? null : asString(p['transport']);
      _destination.text = asString(p['destination']);
      _purpose.text = asString(p['purpose']);
      _outcome = asString(p['outcome']).isEmpty ? null : asString(p['outcome']);
      _outcomeNotes.text = asString(p['outcome_notes']);
      _tripAt = retry.tripAt;
      _timeChanged = true;
      _planItemId = asIntOrNull(p['plan_item_id']);
      final st = asString(p['subject_type']);
      final sid = asIntOrNull(p['subject_id']);
      if (st.isNotEmpty && sid != null) {
        _subject = Subject(type: st, id: sid, name: asString(p['subject_name']));
      }
      _errors = Map.of(retry.fieldErrors);
      _formError = retry.error;
      _showDetails = true;
    } else {
      _clientKey = newClientKey();
      _tripAt = widget.clock();
      _subject = widget.subject;
      _destination.text = widget.place;
    }
    WidgetsBinding.instance.addPostFrameCallback((_) => _loadHelpers());
  }

  @override
  void dispose() {
    _amount.dispose();
    _destination.dispose();
    _purpose.dispose();
    _outcomeNotes.dispose();
    super.dispose();
  }

  /// Picker labels and today's plan. Both are optional: offline, the form
  /// still works with the built-in lists.
  Future<void> _loadHelpers() async {
    final outreach = ServicesScope.of(context).outreach;
    try {
      final o = await outreach.options();
      if (mounted) setState(() => _options = o);
    } on NetworkException {
      // Built-in lists.
    } on ApiException catch (e) {
      if (mounted && (e.isUnauthorized || e.isForbidden)) describeError(context, e);
      return;
    }
    try {
      final today = dateOnly(widget.clock());
      final week = await outreach.getPlan(today);
      if (!mounted) return;
      setState(() {
        _todayItems = (week.plan?.items ?? []).where((i) => dateOnly(i.plannedDate) == today).toList();
        if (_planItemId != null) {
          _planItem = week.plan?.items.where((i) => i.id == _planItemId).firstOrNull;
        }
        _planLoaded = true;
      });
    } catch (_) {
      if (mounted) setState(() => _planLoaded = true);
    }
  }

  void _choosePlanItem(PlanItem? item) {
    setState(() {
      _planItem = item;
      _planItemId = item?.id;
      if (item != null) {
        if (_destination.text.trim().isEmpty) _destination.text = item.location;
        _subject ??= item.subject;
        if (_purpose.text.trim().isEmpty) _purpose.text = _options.activityLabel(item.activity);
      }
    });
  }

  Future<void> _pickTime() async {
    final now = widget.clock();
    final date = await showDatePicker(
      context: context,
      initialDate: _tripAt.isAfter(now) ? now : _tripAt,
      firstDate: now.subtract(Duration(days: _options.maxAgeDays)),
      lastDate: now,
      helpText: t('Day of the trip'),
    );
    if (date == null || !mounted) return;
    final time = await showTimePicker(context: context, initialTime: TimeOfDay.fromDateTime(_tripAt), helpText: t('Time of the trip'));
    if (time == null) return;
    setState(() {
      _tripAt = DateTime(date.year, date.month, date.day, time.hour, time.minute);
      _timeChanged = true;
      _errors.remove('trip_at');
    });
  }

  Map<String, dynamic> _payload() {
    final amount = int.parse(_amount.text.replaceAll(RegExp(r'[,\s]'), ''));
    return {
      'client_key': _clientKey,
      'trip_at': formatDateTime(_tripAt),
      'amount': amount,
      'transport': _transport,
      'destination': _destination.text.trim(),
      'purpose': _purpose.text.trim(),
      'plan_item_id': _planItemId,
      'subject_type': _subject?.type ?? '',
      'subject_id': _subject?.id,
      // Kept only on the phone, to show the name while the trip is pending.
      'subject_name': _subject?.name ?? '',
      'outcome': _outcome ?? '',
      'outcome_notes': _outcomeNotes.text.trim(),
    };
  }

  Future<void> _save() async {
    if (_saving) return;
    final now = widget.clock();
    // "Now" means when Save is pressed, unless the officer chose a time.
    if (!_timeChanged) _tripAt = now;
    final errors = validateTrip(
      amountText: _amount.text,
      transport: _transport,
      destination: _destination.text,
      tripAt: _tripAt,
      now: now,
      options: _options,
    );
    setState(() {
      _errors = errors;
      _formError = errors.isEmpty ? null : t('Please check the highlighted fields.');
    });
    if (errors.isNotEmpty) return;

    setState(() => _saving = true);
    final s = ServicesScope.of(context);
    final trip = PendingTrip(ownerId: widget.user.id, payload: _payload(), savedAt: DateTime.now());
    final result = await s.trips.submit(s.outreach, trip);
    if (!mounted) return;
    setState(() => _saving = false);

    switch (result.outcome) {
      case SendOutcome.saved:
        _done(saved: true, log: result.log);
      case SendOutcome.offline:
      case SendOutcome.failed:
        _done(saved: false, reason: result.error);
      case SendOutcome.rejected:
        // Nothing was stored on the server; fix it here instead of the queue.
        await s.trips.remove(_clientKey);
        setState(() {
          _errors = Map.of(result.fieldErrors);
          _formError = result.error;
          if (_errors.keys.any((k) => const ['subject', 'plan_item_id', 'outcome', 'purpose', 'outcome_notes'].contains(k))) {
            _showDetails = true;
          }
        });
      case SendOutcome.signedOut:
        // The trip stays pending on the phone for this officer.
        s.auth.sessionRejected(result.authError!);
    }
  }

  void _done({required bool saved, TravelLog? log, String? reason}) {
    Navigator.pushReplacement(
      context,
      MaterialPageRoute(
        builder: (_) => TripSavedScreen(
          user: widget.user,
          saved: saved,
          amount: int.parse(_amount.text.replaceAll(RegExp(r'[,\s]'), '')),
          transport: _options.transportLabel(_transport),
          destination: _destination.text.trim(),
          tripAt: _tripAt,
          reason: reason,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final now = widget.clock();
    return Scaffold(
      appBar: AppBar(title: Text(widget.retry == null ? t('Log a trip') : t('Fix and send trip')), actions: const [SpeakerButton(intro: 'trip_form')]),
      body: SafeArea(
        child: ListView(
          key: const Key('trip-form-list'),
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 32),
          children: [
            if (_formError != null) ...[MessageBox(text: _formError!), const SizedBox(height: 12)],

            // Amount
            TextField(
              key: const Key('trip-amount'),
              controller: _amount,
              autofocus: widget.retry == null,
              keyboardType: TextInputType.number,
              inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9,]'))],
              style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w700),
              decoration: InputDecoration(labelText: t('Amount paid'), prefixText: 'UGX ', errorText: _errors['amount']),
              onChanged: (_) => setState(() => _errors.remove('amount')),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 4,
              children: [
                for (final a in _quickAmounts)
                  ActionChip(
                    label: Text(ugx(a).replaceFirst('UGX ', '')),
                    onPressed: () => setState(() {
                      _amount.text = a.toString();
                      _errors.remove('amount');
                    }),
                  ),
              ],
            ),

            const SectionTitle('HOW DID YOU TRAVEL?'),
            Wrap(
              spacing: 8,
              runSpacing: 4,
              children: [
                for (final t in _options.transport)
                  ChoiceChip(
                    key: Key('transport-${t.code}'),
                    label: Text(t.label),
                    selected: _transport == t.code,
                    onSelected: (_) => setState(() {
                      _transport = t.code;
                      _errors.remove('transport');
                      _errors.remove('amount');
                    }),
                  ),
              ],
            ),
            if (_errors['transport'] != null) _FieldError(_errors['transport']!),

            if (_todayItems.isNotEmpty) ...[
              const SectionTitle("TODAY'S PLAN"),
              Wrap(
                spacing: 8,
                runSpacing: 4,
                children: [
                  for (final item in _todayItems)
                    ChoiceChip(
                      label: Text('${item.location} · ${_options.activityLabel(item.activity)}'),
                      selected: _planItemId == item.id,
                      onSelected: (on) => _choosePlanItem(on ? item : null),
                    ),
                ],
              ),
            ] else if (_planLoaded && _planItemId == null && widget.retry == null)
              Padding(
                padding: EdgeInsets.only(top: 12),
                child: Text(t('Nothing planned for today. You can still log the trip.'), style: TextStyle(color: Brand.muted)),
              ),

            const SectionTitle('WHERE DID YOU GO?'),
            TextField(
              key: const Key('trip-destination'),
              controller: _destination,
              textCapitalization: TextCapitalization.words,
              maxLength: 150,
              decoration: InputDecoration(
                labelText: t('Place'),
                hintText: t('e.g. Nakawa market'),
                errorText: _errors['destination'],
                counterText: '',
              ),
              onChanged: (_) => setState(() => _errors.remove('destination')),
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                const Icon(Icons.schedule, color: Brand.muted),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    _timeChanged ? '${shortDay(_tripAt)}, ${timeOfDay(_tripAt)}' : 'Now (${timeOfDay(now)})',
                    style: const TextStyle(fontSize: 16),
                  ),
                ),
                TextButton(onPressed: _pickTime, child: Text(t('Change'))),
              ],
            ),
            if (_errors['trip_at'] != null) _FieldError(_errors['trip_at']!),

            const SizedBox(height: 6),
            Card(
              child: Column(
                children: [
                  ListTile(
                    title: Text(t('Who and what happened'), style: TextStyle(fontWeight: FontWeight.w600)),
                    subtitle: Text(_detailsSummary()),
                    trailing: Icon(_showDetails ? Icons.expand_less : Icons.expand_more),
                    onTap: () => setState(() => _showDetails = !_showDetails),
                  ),
                  if (_showDetails) Padding(padding: const EdgeInsets.fromLTRB(16, 0, 16, 16), child: _details()),
                ],
              ),
            ),

            const SizedBox(height: 24),
            FilledButton(
              key: const Key('trip-save'),
              onPressed: _saving ? null : _save,
              child: _saving
                  ? const SizedBox(height: 22, width: 22, child: CircularProgressIndicator(strokeWidth: 2.5, color: Colors.white))
                  : Text(t('Save trip')),
            ),
          ],
        ),
      ),
    );
  }

  String _detailsSummary() {
    final parts = <String>[
      if (_subject != null) '${_subject!.typeLabel}: ${_subject!.name}',
      if (_planItem != null) t('Planned: {item}', {'item': _planItem!.location}),
      if (_outcome != null) _options.outcomeLabel(_outcome),
    ];
    return parts.isEmpty ? t('Optional: client or startup, purpose, outcome') : parts.join(' · ');
  }

  Widget _details() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        OutlinedButton.icon(
          icon: const Icon(Icons.person_search),
          label: Text(_subject == null ? t('Choose client or startup') : '${_subject!.typeLabel}: ${_subject!.name}'),
          onPressed: () async {
            final s = await pickSubject(context);
            if (s != null) {
              setState(() {
                _subject = s;
                _errors.remove('subject');
              });
            }
          },
        ),
        if (_subject != null)
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton(onPressed: () => setState(() => _subject = null), child: Text(t('Remove client or startup'))),
          ),
        if (_errors['subject'] != null) _FieldError(_errors['subject']!),
        if (_errors['plan_item_id'] != null) _FieldError(_errors['plan_item_id']!),
        const SizedBox(height: 12),
        TextField(
          controller: _purpose,
          maxLength: 255,
          decoration: InputDecoration(labelText: t('Purpose (optional)'), errorText: _errors['purpose'], counterText: ''),
        ),
        const SizedBox(height: 4),
        Text(t('Outcome'), style: TextStyle(fontWeight: FontWeight.w600)),
        const SizedBox(height: 6),
        Wrap(
          spacing: 8,
          runSpacing: 4,
          children: [
            for (final o in _options.outcomes)
              ChoiceChip(
                label: Text(o.label),
                selected: _outcome == o.code,
                onSelected: (on) => setState(() => _outcome = on ? o.code : null),
              ),
          ],
        ),
        if (_errors['outcome'] != null) _FieldError(_errors['outcome']!),
        const SizedBox(height: 10),
        TextField(
          controller: _outcomeNotes,
          minLines: 2,
          maxLines: 4,
          maxLength: 1000,
          decoration: InputDecoration(labelText: t('Notes on the outcome (optional)'), counterText: ''),
        ),
      ],
    );
  }
}

class _FieldError extends StatelessWidget {
  const _FieldError(this.text);
  final String text;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 6, left: 4),
    child: Text(text, style: const TextStyle(color: Brand.error, fontSize: 13)),
  );
}

/// Shown after Save: clearly says whether the server has the trip.
class TripSavedScreen extends StatelessWidget {
  const TripSavedScreen({
    super.key,
    required this.user,
    required this.saved,
    required this.amount,
    required this.transport,
    required this.destination,
    required this.tripAt,
    this.reason,
  });

  final AppUser user;
  final bool saved;
  final int amount;
  final String transport;
  final String destination;
  final DateTime tripAt;
  final String? reason;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(saved ? t('Trip saved') : t('Pending sync')), automaticallyImplyLeading: false, actions: [SpeakerButton(intro: saved ? 'trip_saved' : 'trip_waiting')]),
      body: ListView(
        padding: const EdgeInsets.all(24),
        children: [
          Icon(saved ? Icons.check_circle : Icons.cloud_upload_outlined, size: 72, color: saved ? Brand.greenDark : Brand.warning),
          const SizedBox(height: 12),
          Text(
            saved ? t('Saved') : t('Saved on this phone'),
            key: const Key('trip-result-title'),
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 8),
          Text(
            saved
                ? t('The office has your trip.')
                : [
                    reason != null ? t('Not on the server yet: {reason}', {'reason': reason}) : t('Not on the server yet.'),
                    t('It will be sent automatically when you are online. You can also tap "Send now" on the home screen.'),
                  ].join(' '),
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 16, color: Brand.muted),
          ),
          const SizedBox(height: 24),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(ugx(amount), style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w700)),
                  const SizedBox(height: 4),
                  Text('$transport to $destination', style: const TextStyle(fontSize: 16)),
                  Text('${shortDay(tripAt)}, ${timeOfDay(tripAt)}', style: const TextStyle(color: Brand.muted)),
                  if (!saved) const Padding(padding: EdgeInsets.only(top: 8), child: PendingChip()),
                ],
              ),
            ),
          ),
          const SizedBox(height: 24),
          FilledButton(
            key: const Key('log-another'),
            onPressed: () => Navigator.pushReplacement(context, MaterialPageRoute(builder: (_) => TripFormScreen(user: user))),
            child: Text(t('Log another trip')),
          ),
          const SizedBox(height: 10),
          OutlinedButton(onPressed: () => Navigator.pop(context), child: Text(t('Done'))),
        ],
      ),
    );
  }
}
