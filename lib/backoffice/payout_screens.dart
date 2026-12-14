import 'package:flutter/material.dart';

import '../audio/speaker_button.dart';
import '../l10n/l10n.dart';
import '../services.dart';
import '../staff/models.dart' show formatDate, shortDate, ugx;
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
                (t('Pay to'), l.payTo),
              ],
              amount: l.netPayout,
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
              ],
              amount: tp.amount,
            ),
            reload,
          ),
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
  });

  final int id;
  final bool topup;
  final String borrower;
  final List<BoChoice> methods;
  final List<(String, String)> facts;
  final int amount;

  @override
  State<DisburseScreen> createState() => _DisburseScreenState();
}

class _DisburseScreenState extends State<DisburseScreen> {
  String? _method;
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
    final ok = await boConfirm(
      context,
      title: t('Record this payout?'),
      message: widget.topup
          ? t('{amount} was sent to {name}. It is added to their loan.', {'amount': ugx(widget.amount), 'name': widget.borrower})
          : t('{amount} was sent to {name}. Their repayment period starts today.', {'amount': ugx(widget.amount), 'name': widget.borrower}),
      action: t('Yes, it was sent'),
    );
    if (!ok || !mounted) return;
    setState(() {
      _sending = true;
      _error = null;
    });
    try {
      final message = await api.disburse(id: widget.id, topup: widget.topup, method: _method!, reference: _reference.text, notes: _notes.text);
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
          onTap: () => openBoAction(context, PayoutCheckScreen(loan: l, methods: d.methods), reload),
        ),
    ],
  );
}

class PayoutCheckScreen extends StatefulWidget {
  const PayoutCheckScreen({super.key, required this.loan, required this.methods});
  final UnrecordedPayout loan;
  final List<BoChoice> methods;

  @override
  State<PayoutCheckScreen> createState() => _PayoutCheckScreenState();
}

class _PayoutCheckScreenState extends State<PayoutCheckScreen> {
  bool _sent = true;
  DateTime? _date;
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

  Future<void> _pickDate() async {
    final now = DateTime.now();
    final first = DateTime.tryParse(widget.loan.appliedOn) ?? DateTime(now.year - 3);
    final d = await showDatePicker(
      context: context,
      firstDate: first.isAfter(now) ? now : first,
      lastDate: now,
      initialDate: _date ?? now,
    );
    if (d != null) setState(() => _date = d);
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
          ? await api.confirmPayout(l.id, date: formatDate(_date!), method: _method!, reference: _reference.text, notes: _notes.text)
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
            OutlinedButton.icon(
              key: const Key('check-date'),
              onPressed: _sending ? null : _pickDate,
              icon: const Icon(Icons.event),
              label: Text(_date == null ? t('Date it was sent') : shortDate(_date!)),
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
