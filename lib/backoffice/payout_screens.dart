import 'package:flutter/material.dart';

import '../audio/speaker_button.dart';
import '../l10n/l10n.dart';
import '../services.dart';
import '../staff/models.dart' show formatDate, parseDate, shortDate, ugx;
import '../theme.dart';
import '../ui/common.dart';
import 'backoffice_api.dart';
import 'widgets.dart';

/// Approved loans and top-ups whose money is still to be sent.
class DisbursementsScreen extends StatelessWidget {
  const DisbursementsScreen({super.key});

  @override
  Widget build(BuildContext context) => BoLoadPage<Disbursements>(
    title: t('Pay out loans'),
    intro: 'bo_payouts',
    empty: t('No approved loans or top-ups are waiting to be paid out.'),
    load: (c) => ServicesScope.of(c).backOffice.disbursements(),
    build: (context, d, reload) => [
      if (d.loans.isNotEmpty) const SectionTitle('Loans'),
      for (final l in d.loans)
        BoTile(
          key: Key('payout-${l.id}'),
          title: l.borrower,
          amount: ugx(l.netPayout),
          lines: [
            [t('Loan #{id}', {'id': l.id}), clientTypeLabel(l.clientType), l.term].where((s) => s.isNotEmpty).join(' · '),
            l.processingFee > 0 ? t('Loan {amount} less the {fee} fee', {'amount': ugx(l.amount), 'fee': ugx(l.processingFee)}) : '',
          ],
          onTap: () => openBoAction(
            context,
            DisburseScreen(
              id: l.id,
              topup: false,
              borrower: l.borrower,
              methods: d.methods,
              facts: [
                (t('Send'), ugx(l.netPayout)),
                (t('Loan'), '${ugx(l.amount)} · ${l.term}'),
                (t('Processing fee'), l.processingFee > 0 ? ugx(l.processingFee) : ''),
                (t('Phone'), l.phone),
                (t('Applied'), l.appliedOn),
                (t('Pay to'), l.payTo),
              ],
              amount: l.netPayout,
              requestedOn: l.appliedOn,
              takesDate: d.takesDate,
            ),
            reload,
          ),
        ),
      if (d.topups.isNotEmpty) const SectionTitle('Top-ups'),
      for (final tp in d.topups)
        BoTile(
          key: Key('topup-${tp.id}'),
          title: tp.borrower,
          amount: ugx(tp.amount),
          lines: [t('Top-up on loan #{id}', {'id': tp.loanId}), t('Balance now {amount}', {'amount': ugx(tp.currentBalance)})],
          onTap: () => openBoAction(
            context,
            DisburseScreen(
              id: tp.id,
              topup: true,
              borrower: tp.borrower,
              methods: d.methods,
              facts: [
                (t('Send'), ugx(tp.amount)),
                (t('Added to loan'), '#${tp.loanId}'),
                (t('Balance now'), ugx(tp.currentBalance)),
                (t('Phone'), tp.phone),
                (t('Requested'), tp.requestedOn),
              ],
              amount: tp.amount,
              requestedOn: tp.requestedOn,
              takesDate: d.takesDate,
            ),
            reload,
          ),
        ),
    ],
  );
}

/// The day the money was sent. Days before the request can be picked only after
/// ticking that the loan or top-up was entered late ([late] null hides the tick).
class PaidOnField extends StatelessWidget {
  const PaidOnField({
    super.key,
    required this.buttonKey,
    required this.empty,
    required this.date,
    required this.requestedOn,
    required this.late,
    required this.topup,
    required this.onChanged,
  });

  final Key buttonKey;

  /// Shown while no date is picked.
  final String empty;
  final DateTime? date;
  final String requestedOn;
  final bool? late;
  final bool topup;

  /// Null while sending.
  final void Function(DateTime? date, bool late)? onChanged;

  DateTime _first(DateTime now, bool late) {
    if (late) return DateTime(2000);
    final asked = parseDate(requestedOn) ?? DateTime(now.year - 3);
    return asked.isAfter(now) ? now : asked;
  }

  Future<void> _pick(BuildContext context) async {
    final now = DateTime.now();
    final d = await showDatePicker(
      context: context,
      firstDate: _first(now, late ?? false),
      lastDate: now,
      initialDate: date ?? now,
    );
    if (d != null) onChanged?.call(d, late ?? false);
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      OutlinedButton.icon(
        key: buttonKey,
        onPressed: onChanged == null ? null : () => _pick(context),
        icon: const Icon(Icons.event),
        label: Text(date == null ? empty : shortDate(date!)),
      ),
      if (late != null)
        CheckboxListTile(
          key: const Key('entered-late'),
          value: late,
          contentPadding: EdgeInsets.zero,
          title: Text(topup ? t('The top-up was entered here after it was paid out') : t('The loan was entered here after it was paid out')),
          subtitle: Text(t('Tick this to pick a date before the request.')),
          onChanged: onChanged == null
              ? null
              : (v) {
                  final on = v ?? false;
                  // Unticked: a date before the request is no longer allowed.
                  final tooEarly = !on && date != null && date!.isBefore(_first(DateTime.now(), false));
                  onChanged!(tooEarly ? null : date, on);
                },
        ),
    ],
  );
}

/// Records that the money for a loan or top-up was sent.
class DisburseScreen extends StatefulWidget {
  const DisburseScreen({
    super.key,
    required this.id,
    required this.topup,
    required this.borrower,
    required this.methods,
    required this.facts,
    required this.amount,
    required this.requestedOn,
    required this.takesDate,
  });

  final int id;
  final bool topup;
  final String borrower;
  final List<BoChoice> methods;
  final List<(String, String)> facts;
  final int amount;
  final String requestedOn;
  final bool takesDate;

  @override
  State<DisburseScreen> createState() => _DisburseScreenState();
}

class _DisburseScreenState extends State<DisburseScreen> {
  String? _method;

  /// Null for today.
  DateTime? _paidOn;
  bool _late = false;
  final _reference = TextEditingController();
  final _notes = TextEditingController();
  bool _sending = false;
  String? _error;

  @override
  void dispose() {
    _reference.dispose();
    _notes.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    if (_method == null) {
      setState(() => _error = t('Choose how the money was sent.'));
      return;
    }
    final api = ServicesScope.of(context).backOffice;
    final about = {'amount': ugx(widget.amount), 'name': widget.borrower};
    // Today is sent as no date, so the server records the time as well.
    final paidOn = _paidOn == null || formatDate(_paidOn!) == formatDate(DateTime.now()) ? null : _paidOn;
    final String message;
    if (paidOn == null) {
      message = widget.topup
          ? t('{amount} was sent to {name}. It is added to their loan.', about)
          : t('{amount} was sent to {name}. Their repayment period starts today.', about);
    } else {
      about['date'] = shortDate(paidOn);
      message = widget.topup
          ? t('{amount} was sent to {name} on {date}. It is added to their loan.', about)
          : t('{amount} was sent to {name} on {date}. Their repayment period starts on that date.', about);
    }
    final ok = await boConfirm(
      context,
      title: t('Record this payout?'),
      message: message,
      action: t('Yes, it was sent'),
    );
    if (!ok || !mounted) return;
    setState(() {
      _sending = true;
      _error = null;
    });
    try {
      final message = await api.disburse(
        id: widget.id,
        topup: widget.topup,
        method: _method!,
        reference: _reference.text,
        notes: _notes.text,
        paidOn: paidOn == null ? null : formatDate(paidOn),
        enteredLate: _late,
      );
      if (mounted) Navigator.pop(context, message);
    } catch (e) {
      if (mounted) setState(() => _error = describeError(context, e));
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: Text(widget.topup ? t('Pay out top-up #{id}', {'id': widget.id}) : t('Pay out loan #{id}', {'id': widget.id})),
      actions: const [SpeakerButton(intro: 'bo_disburse')],
    ),
    body: ListView(
      key: const Key('disburse-form'),
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 40),
      children: [
        Text(widget.borrower, style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w700)),
        const SizedBox(height: 12),
        BoFacts(widget.facts),
        if (widget.takesDate) ...[
          const SectionTitle('Date paid out'),
          PaidOnField(
            buttonKey: const Key('disburse-date'),
            empty: t('Today'),
            date: _paidOn,
            requestedOn: widget.requestedOn,
            late: _late,
            topup: widget.topup,
            onChanged: _sending ? null : (d, late) => setState(() {
              _paidOn = d;
              _late = late;
            }),
          ),
        ],
        const SectionTitle('How was it sent?'),
        BoMethodChips(
          methods: [for (final m in widget.methods) (m.code, m.label)],
          selected: _method,
          onSelected: _sending ? null : (m) => setState(() => _method = m),
        ),
        const SizedBox(height: 16),
        TextField(
          key: const Key('disburse-reference'),
          controller: _reference,
          decoration: InputDecoration(labelText: t('Transaction reference (optional)')),
        ),
        const SizedBox(height: 12),
        TextField(controller: _notes, maxLines: 2, decoration: InputDecoration(labelText: t('Notes (optional)'))),
        if (_error != null) ...[const SizedBox(height: 12), MessageBox(text: _error!)],
        const SizedBox(height: 16),
        BoSendButton(
          key: const Key('disburse-send'),
          label: t('Record payout'),
          icon: Icons.send_to_mobile,
          sending: _sending,
          onPressed: _send,
        ),
      ],
    ),
  );
}

/// Loans being repaid with no record of their money being sent.
class PayoutChecksScreen extends StatelessWidget {
  const PayoutChecksScreen({super.key});

  @override
  Widget build(BuildContext context) => BoLoadPage<PayoutChecks>(
    title: t('Payouts to check'),
    intro: 'bo_checks',
    empty: t('Every loan being repaid has its payout recorded.'),
    load: (c) => ServicesScope.of(c).backOffice.payoutChecks(),
    build: (context, d, reload) => [
      if (d.loans.isNotEmpty)
        Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: MessageBox(
            kind: MessageKind.info,
            text: t('These loans are being repaid, but nobody recorded sending the money. Record when it was sent, or move the loan back to be paid out.'),
          ),
        ),
      for (final l in d.loans)
        BoTile(
          key: Key('check-${l.id}'),
          title: l.borrower,
          amount: ugx(l.amount),
          lines: [
            [t('Loan #{id}', {'id': l.id}), clientTypeLabel(l.clientType)].where((s) => s.isNotEmpty).join(' · '),
            l.approvedOn.isNotEmpty ? t('Approved {date}', {'date': l.approvedOn}) : '',
          ],
          badge: l.hasPayment ? t('Has repayments') : null,
          onTap: () => openBoAction(context, PayoutCheckScreen(loan: l, methods: d.methods, takesEarlyDate: d.takesEarlyDate), reload),
        ),
    ],
  );
}

class PayoutCheckScreen extends StatefulWidget {
  const PayoutCheckScreen({super.key, required this.loan, required this.methods, required this.takesEarlyDate});
  final UnrecordedPayout loan;
  final List<BoChoice> methods;
  final bool takesEarlyDate;

  @override
  State<PayoutCheckScreen> createState() => _PayoutCheckScreenState();
}

class _PayoutCheckScreenState extends State<PayoutCheckScreen> {
  bool _sent = true;
  DateTime? _date;
  bool _late = false;
  String? _method;
  final _reference = TextEditingController();
  final _notes = TextEditingController();
  final _reason = TextEditingController();
  bool _sending = false;
  String? _error;

  @override
  void dispose() {
    _reference.dispose();
    _notes.dispose();
    _reason.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    final l = widget.loan;
    if (_sent && (_date == null || _method == null)) {
      setState(() => _error = t('Enter the date the money was sent and how it was sent.'));
      return;
    }
    if (!_sent && _reason.text.trim().isEmpty) {
      setState(() => _error = t('Say how you know the money was not sent.'));
      return;
    }
    final api = ServicesScope.of(context).backOffice;
    final ok = await boConfirm(
      context,
      title: _sent ? t('Record this payout?') : t('Move this loan back?'),
      message: _sent
          ? t('The money for loan #{id} was sent on {date}.', {'id': l.id, 'date': shortDate(_date!)})
          : t('Loan #{id} goes back to the loans waiting to be paid out. Late penalties charged meanwhile are taken off.', {'id': l.id}),
      action: t('Yes'),
    );
    if (!ok || !mounted) return;
    setState(() {
      _sending = true;
      _error = null;
    });
    try {
      final message = _sent
          ? await api.confirmPayout(
              l.id,
              date: formatDate(_date!),
              method: _method!,
              reference: _reference.text,
              notes: _notes.text,
              enteredLate: _late,
            )
          : await api.movePayoutBack(l.id, _reason.text);
      if (mounted) Navigator.pop(context, message);
    } catch (e) {
      if (mounted) setState(() => _error = describeError(context, e));
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = widget.loan;
    return Scaffold(
      appBar: AppBar(title: Text(t('Loan #{id}', {'id': l.id})), actions: const [SpeakerButton(intro: 'bo_check')]),
      body: ListView(
        key: const Key('check-form'),
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 40),
        children: [
          Text(l.borrower, style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w700)),
          const SizedBox(height: 12),
          BoFacts([
            (t('Loan'), ugx(l.amount)),
            (t('Balance'), ugx(l.balance)),
            (t('Applied'), l.appliedOn),
            (t('Approved'), l.approvedOn),
            (t('Phone'), l.phone),
          ]),
          const SectionTitle('Was the money sent?'),
          SegmentedButton<bool>(
            key: const Key('check-sent'),
            showSelectedIcon: false,
            segments: [
              ButtonSegment(value: true, label: Text(t('Yes, it was sent'))),
              ButtonSegment(value: false, label: Text(t('No')), enabled: !l.hasPayment),
            ],
            selected: {_sent},
            onSelectionChanged: _sending ? null : (s) => setState(() {
              _sent = s.first;
              _error = null;
            }),
          ),
          if (l.hasPayment) ...[
            const SizedBox(height: 8),
            Text(t('This loan has repayments, so it cannot be moved back.'), style: const TextStyle(color: Brand.muted)),
          ],
          const SizedBox(height: 16),
          if (_sent) ...[
            PaidOnField(
              buttonKey: const Key('check-date'),
              empty: t('Date it was sent'),
              date: _date,
              requestedOn: l.appliedOn,
              late: widget.takesEarlyDate ? _late : null,
              topup: false,
              onChanged: _sending ? null : (d, late) => setState(() {
                _date = d;
                _late = late;
              }),
            ),
            const SizedBox(height: 12),
            BoMethodChips(
              methods: [for (final m in widget.methods) (m.code, m.label)],
              selected: _method,
              onSelected: _sending ? null : (m) => setState(() => _method = m),
            ),
            const SizedBox(height: 12),
            TextField(controller: _reference, decoration: InputDecoration(labelText: t('Transaction reference (optional)'))),
            const SizedBox(height: 12),
            TextField(controller: _notes, maxLines: 2, decoration: InputDecoration(labelText: t('Notes (optional)'))),
          ] else
            TextField(
              key: const Key('check-reason'),
              controller: _reason,
              maxLines: 3,
              decoration: InputDecoration(labelText: t('How do you know it was not sent?')),
            ),
          if (_error != null) ...[const SizedBox(height: 12), MessageBox(text: _error!)],
          const SizedBox(height: 16),
          BoSendButton(
            key: const Key('check-send'),
            label: _sent ? t('Record payout') : t('Move back'),
            sending: _sending,
            onPressed: _send,
          ),
        ],
      ),
    );
  }
}
