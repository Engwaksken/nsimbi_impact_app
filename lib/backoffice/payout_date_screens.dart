import 'dart:async';

import 'package:flutter/material.dart';

import '../audio/speaker_button.dart';
import '../l10n/l10n.dart';
import '../services.dart';
import '../staff/models.dart' show formatDate, parseDate, shortDate, ugx;
import '../theme.dart';
import '../ui/common.dart';
import 'backoffice_api.dart';
import 'payout_screens.dart' show PaidOnField;
import 'widgets.dart';

String _day(String date) {
  final d = parseDate(date);
  return d == null ? '' : shortDate(d);
}

/// Loans and top-ups already paid out, to correct a wrong payout date.
class PaidOutScreen extends StatefulWidget {
  const PaidOutScreen({super.key});

  @override
  State<PaidOutScreen> createState() => _PaidOutScreenState();
}

class _PaidOutScreenState extends State<PaidOutScreen> {
  final _search = TextEditingController();
  Timer? _debounce;
  List<PaidOut>? _rows;
  String? _error;
  bool _loading = true;

  /// Answers to older requests (an earlier search) are ignored.
  int _request = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _search.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    _debounce?.cancel();
    final request = ++_request;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final rows = await ServicesScope.of(context).backOffice.paidOut(_search.text);
      if (mounted && request == _request) setState(() => _rows = rows);
    } catch (e) {
      if (mounted && request == _request) setState(() => _error = describeError(context, e));
    } finally {
      if (mounted && request == _request) setState(() => _loading = false);
    }
  }

  Widget _tile(PaidOut p) => BoTile(
    key: Key('${p.topup ? 'paid-topup' : 'paid-loan'}-${p.id}'),
    title: p.borrower,
    amount: ugx(p.amount),
    lines: [
      p.topup
          ? t('Top-up on loan #{id}', {'id': p.loanId})
          : [t('Loan #{id}', {'id': p.id}), clientTypeLabel(p.clientType)].where((s) => s.isNotEmpty).join(' · '),
      t('Paid out {date}', {'date': _day(p.paidOn)}),
    ],
    onTap: () => openBoAction(context, CorrectPayoutDateScreen(payout: p), _load),
  );

  @override
  Widget build(BuildContext context) {
    final rows = _rows;
    final loans = [...?rows?.where((p) => !p.topup)];
    final topups = [...?rows?.where((p) => p.topup)];
    return Scaffold(
      appBar: AppBar(title: Text(t('Correct payout dates')), actions: const [SpeakerButton(intro: 'bo_dates')]),
      body: RefreshIndicator(
        onRefresh: _load,
        child: ListView(
          key: const Key('bo-list'),
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
          children: [
            TextField(
              key: const Key('paid-search'),
              controller: _search,
              textInputAction: TextInputAction.search,
              onChanged: (_) {
                _debounce?.cancel();
                _debounce = Timer(const Duration(milliseconds: 400), _load);
              },
              onSubmitted: (_) => _load(),
              decoration: InputDecoration(prefixIcon: const Icon(Icons.search), hintText: t('Loan number, name, business or phone')),
            ),
            const SizedBox(height: 8),
            Text(t('The latest payouts are shown. Search to find an older one.'), style: const TextStyle(color: Brand.muted, fontSize: 13)),
            const SizedBox(height: 12),
            if (_error != null) ...[
              MessageBox(
                text: _error!,
                action: TextButton(onPressed: _load, child: Text(t('Try again'))),
              ),
              const SizedBox(height: 12),
            ],
            if (_loading && rows == null) const Loading(),
            if (!_loading && _error == null && rows != null && rows.isEmpty)
              Padding(
                padding: const EdgeInsets.all(24),
                child: Text(t('No recorded payout found.'), key: const Key('bo-empty'), textAlign: TextAlign.center),
              ),
            if (loans.isNotEmpty) const SectionTitle('Loans'),
            for (final p in loans) _tile(p),
            if (topups.isNotEmpty) const SectionTitle('Top-ups'),
            for (final p in topups) _tile(p),
          ],
        ),
      ),
    );
  }
}

/// Corrects one payout date. The balance never changes.
class CorrectPayoutDateScreen extends StatefulWidget {
  const CorrectPayoutDateScreen({super.key, required this.payout});
  final PaidOut payout;

  @override
  State<CorrectPayoutDateScreen> createState() => _CorrectPayoutDateScreenState();
}

class _CorrectPayoutDateScreenState extends State<CorrectPayoutDateScreen> {
  late DateTime? _date = parseDate(widget.payout.paidOn);

  /// Already on when the recorded date is before the request.
  late bool _late = widget.payout.requestedOn.isNotEmpty && widget.payout.paidOn.compareTo(widget.payout.requestedOn) < 0;
  bool _moveDue = false;
  final _reason = TextEditingController();
  bool _sending = false;
  String? _error;

  @override
  void dispose() {
    _reason.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    final p = widget.payout;
    final date = _date;
    if (date == null || (formatDate(date) == p.paidOn && !_moveDue)) {
      setState(() => _error = t('Choose the correct date.'));
      return;
    }
    if (_reason.text.trim().length < 5) {
      setState(() => _error = t('Give the reason for the change.'));
      return;
    }
    final api = ServicesScope.of(context).backOffice;
    final ok = await boConfirm(
      context,
      title: t('Change the payout date?'),
      message: _moveDue
          ? t('The payout date becomes {date} and the due date moves with it. If the new due date has passed, the loan becomes overdue and late penalties can be charged.', {'date': shortDate(date)})
          : t('The payout date becomes {date}. The balance and due date stay the same.', {'date': shortDate(date)}),
      action: t('Save'),
    );
    if (!ok || !mounted) return;
    setState(() {
      _sending = true;
      _error = null;
    });
    try {
      final message = await api.correctPayoutDate(p, date: formatDate(date), reason: _reason.text, enteredLate: _late, moveDue: _moveDue);
      if (mounted) Navigator.pop(context, message);
    } catch (e) {
      if (mounted) setState(() => _error = describeError(context, e));
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.payout;
    return Scaffold(
      appBar: AppBar(
        title: Text(p.topup ? t('Top-up on loan #{id}', {'id': p.loanId}) : t('Loan #{id}', {'id': p.id})),
        actions: const [SpeakerButton(intro: 'bo_date')],
      ),
      body: ListView(
        key: const Key('correct-form'),
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 40),
        children: [
          Text(p.borrower, style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w700)),
          const SizedBox(height: 12),
          BoFacts([
            (t('Amount'), ugx(p.amount)),
            (t('Requested'), _day(p.requestedOn)),
            (t('Date paid out'), _day(p.paidOn)),
            (t('Due date'), _day(p.dueOn)),
          ]),
          const SectionTitle('Correct date'),
          PaidOnField(
            buttonKey: const Key('correct-date'),
            empty: t('Choose the date'),
            date: _date,
            requestedOn: p.requestedOn,
            late: _late,
            topup: p.topup,
            onChanged: _sending
                ? null
                : (d, late) => setState(() {
                    _date = d;
                    _late = late;
                  }),
          ),
          if (p.canMoveDue)
            CheckboxListTile(
              key: const Key('correct-move-due'),
              value: _moveDue,
              contentPadding: EdgeInsets.zero,
              title: Text(t('Also move the due date')),
              subtitle: Text(t('It becomes the new payout date plus the loan period.')),
              onChanged: _sending ? null : (v) => setState(() => _moveDue = v ?? false),
            ),
          const SizedBox(height: 12),
          TextField(
            key: const Key('correct-reason'),
            controller: _reason,
            maxLines: 2,
            maxLength: 500,
            decoration: InputDecoration(
              labelText: t('Reason'),
              helperText: t('Kept in the loan\'s history. The client is not told.'),
              helperMaxLines: 2,
            ),
          ),
          if (_error != null) ...[const SizedBox(height: 12), MessageBox(text: _error!)],
          const SizedBox(height: 16),
          BoSendButton(key: const Key('correct-send'), label: t('Save date'), sending: _sending, onPressed: _send),
        ],
      ),
    );
  }
}
