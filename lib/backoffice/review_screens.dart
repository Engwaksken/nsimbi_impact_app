import 'package:flutter/material.dart';

import '../audio/speaker_button.dart';
import '../l10n/l10n.dart';
import '../services.dart';
import '../staff/models.dart' show ugx;
import '../theme.dart';
import '../ui/common.dart';
import 'backoffice_api.dart';
import 'widgets.dart';

/// Loan requests waiting for an admin: oldest first.
class PendingLoansScreen extends StatelessWidget {
  const PendingLoansScreen({super.key});

  @override
  Widget build(BuildContext context) => BoLoadPage<PendingLoans>(
    title: t('Loans to review'),
    intro: 'bo_reviews',
    empty: t('No loan requests are waiting for review.'),
    load: (c) => ServicesScope.of(c).backOffice.pendingLoans(),
    build: (context, d, reload) => [
      for (final l in d.loans)
        BoTile(
          key: Key('review-${l.id}'),
          title: l.borrower,
          amount: ugx(l.requestedAmount),
          lines: [
            [t('Loan #{id}', {'id': l.id}), clientTypeLabel(l.clientType, l.loanPurpose), l.appliedOn].where((s) => s.isNotEmpty).join(' · '),
            [l.product, l.term].where((s) => s.isNotEmpty).join(' · '),
          ],
          badge: l.infoRequested
              ? t('Waiting for information')
              : l.status == 'INFO_PROVIDED'
              ? t('Information sent')
              : null,
          repayment: l.repayment,
          onTap: () => openBoAction(context, LoanReviewScreen(loan: l, officers: d.officers), reload),
        ),
    ],
  );
}

enum _Decision { approve, info, reject }

/// One loan request: its details, then approve, ask for information or reject.
class LoanReviewScreen extends StatefulWidget {
  const LoanReviewScreen({super.key, required this.loan, required this.officers});
  final PendingLoan loan;
  final List<Officer> officers;

  @override
  State<LoanReviewScreen> createState() => _LoanReviewScreenState();
}

class _LoanReviewScreenState extends State<LoanReviewScreen> {
  _Decision? _decision;
  String _offerChoice = 'requested';
  final _custom = TextEditingController();
  final _comments = TextEditingController();
  final _reason = TextEditingController();
  final _details = TextEditingController();
  final _ninRef = TextEditingController();
  bool _ninChecked = false;
  int? _officerId;
  bool _sending = false;
  String? _error;

  @override
  void dispose() {
    for (final c in [_custom, _comments, _reason, _details, _ninRef]) {
      c.dispose();
    }
    super.dispose();
  }

  PendingLoan get _loan => widget.loan;

  int? get _offerAmount => switch (_offerChoice) {
    'system' => _loan.systemAmount,
    'custom' => parseAmount(_custom.text),
    _ => _loan.requestedAmount,
  };

  /// A message when the form is not ready to send, else null.
  String? _check() {
    switch (_decision) {
      case _Decision.approve:
        if (_loan.makesOffer) {
          final amount = _offerAmount;
          if (amount == null || amount < 10000) return t('Enter the amount to offer (at least UGX 10,000).');
          if (_loan.minAmount > 0 && amount < _loan.minAmount) return t('{product} starts at {amount}.', {'product': _loan.product, 'amount': ugx(_loan.minAmount)});
          if (_loan.maxAmount > 0 && amount > _loan.maxAmount) return t('{product} allows at most {amount}.', {'product': _loan.product, 'amount': ugx(_loan.maxAmount)});
          if (!_loan.ninVerified && !_ninChecked) return t('Check the client\'s NIN before sending an offer.');
        }
      case _Decision.info:
        if (_officerId == null) return t('Choose the loan officer who will follow up.');
        if (_details.text.trim().isEmpty) return t('Say what information is needed.');
      case _Decision.reject:
        if (_reason.text.trim().isEmpty) return t('Give the client a reason.');
      case null:
        return null;
    }
    return null;
  }

  Future<void> _send() async {
    final problem = _check();
    if (problem != null) {
      setState(() => _error = problem);
      return;
    }
    final api = ServicesScope.of(context).backOffice;
    final ok = await boConfirm(
      context,
      title: switch (_decision!) {
        _Decision.approve => _loan.makesOffer ? t('Send this offer?') : t('Approve this loan?'),
        _Decision.info => t('Ask for this information?'),
        _Decision.reject => t('Reject this loan?'),
      },
      message: switch (_decision!) {
        _Decision.approve when _loan.makesOffer => t('{name} will be offered {amount} and asked to accept or reject it.', {
          'name': _loan.borrower,
          'amount': ugx(_offerAmount!),
        }),
        _Decision.approve => t('{name}\'s loan of {amount} will wait for the accountant to pay it out.', {
          'name': _loan.borrower,
          'amount': ugx(_loan.requestedAmount),
        }),
        _Decision.info => t('The client and the loan officer will be told what is needed.'),
        _Decision.reject => t('The client will be told the reason.'),
      },
      action: t('Yes, send'),
    );
    if (!ok || !mounted) return;
    setState(() {
      _sending = true;
      _error = null;
    });
    try {
      final message = switch (_decision!) {
        _Decision.approve => await api.approveLoan(
          _loan.id,
          offerChoice: _loan.makesOffer ? _offerChoice : 'requested',
          customAmount: _loan.makesOffer && _offerChoice == 'custom' ? _offerAmount : null,
          ninVerified: _ninChecked,
          ninReference: _ninRef.text,
          comments: _comments.text,
        ),
        _Decision.info => await api.requestInfo(_loan.id, officerId: _officerId!, details: _details.text),
        _Decision.reject => await api.rejectLoan(_loan.id, _reason.text),
      };
      if (mounted) Navigator.pop(context, message);
    } catch (e) {
      if (mounted) setState(() => _error = describeError(context, e));
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = _loan;
    return Scaffold(
      appBar: AppBar(title: Text(t('Loan #{id}', {'id': l.id})), actions: const [SpeakerButton(intro: 'bo_review')]),
      body: ListView(
        key: const Key('review-form'),
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 40),
        children: [
          Text(l.borrower, style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w700)),
          Text([clientTypeLabel(l.clientType, l.loanPurpose), l.phone].where((s) => s.isNotEmpty).join(' · '), style: const TextStyle(color: Brand.muted)),
          const SizedBox(height: 12),
          if (l.otherOpenLoans.isNotEmpty) ...[
            MessageBox(
              key: const Key('other-open-loans'),
              kind: MessageKind.warning,
              text: '${t('Has another open loan')}: ${l.otherOpenLoans}',
            ),
            const SizedBox(height: 8),
          ],
          if (l.repayment != null) ...[RepaymentCard(l.repayment!), const SizedBox(height: 8)],
          BoFacts([
            (t('Amount asked for'), ugx(l.requestedAmount)),
            if (l.makesOffer || l.loanPurpose.isNotEmpty) (t('Loan limit'), l.loanLimit > 0 ? ugx(l.loanLimit) : t('Not set')),
            (t('Loan'), [l.product, l.term].where((s) => s.isNotEmpty).join(' · ')),
            (t('Applied'), l.appliedOn),
            (t('Reason for the loan'), l.reason),
            (t('Expected impact'), l.expectedImpact),
            (
              t('Other loans right now'),
              switch (l.hasOtherLoans) {
                'yes' => [t('Yes'), l.otherLoansDetails].where((s) => s.isNotEmpty).join(': '),
                'no' => t('No'),
                _ => t('Not asked'),
              },
            ),
            (t('Information asked for'), l.infoRequest),
            (t('Client\'s answer'), l.infoResponse),
          ]),
          if (l.business.isNotEmpty) ...[const SectionTitle('Business'), BoFacts(l.business)],
          const SectionTitle('Your decision'),
          SegmentedButton<_Decision>(
            key: const Key('review-decision'),
            emptySelectionAllowed: true,
            showSelectedIcon: false,
            segments: [
              ButtonSegment(value: _Decision.approve, label: Text(t('Approve')), icon: const Icon(Icons.check)),
              ButtonSegment(value: _Decision.info, label: Text(t('Ask')), icon: const Icon(Icons.help_outline)),
              ButtonSegment(value: _Decision.reject, label: Text(t('Reject')), icon: const Icon(Icons.close)),
            ],
            selected: {?_decision},
            onSelectionChanged: _sending
                ? null
                : (s) => setState(() {
                    _decision = s.isEmpty ? null : s.first;
                    _error = null;
                  }),
          ),
          const SizedBox(height: 16),
          ..._form(),
          if (_error != null) ...[const SizedBox(height: 12), MessageBox(text: _error!)],
          if (_decision != null) ...[
            const SizedBox(height: 16),
            BoSendButton(
              key: const Key('review-send'),
              label: switch (_decision!) {
                _Decision.approve => l.makesOffer ? t('Send offer') : t('Approve loan'),
                _Decision.info => t('Ask for information'),
                _Decision.reject => t('Reject loan'),
              },
              danger: _decision == _Decision.reject,
              sending: _sending,
              onPressed: _send,
            ),
          ],
        ],
      ),
    );
  }

  List<Widget> _form() {
    final l = _loan;
    switch (_decision) {
      case _Decision.approve:
        return [
          if (l.makesOffer) ...[
            Text(t('Amount to offer'), style: const TextStyle(fontWeight: FontWeight.w600)),
            RadioGroup<String>(
              groupValue: _offerChoice,
              onChanged: (v) => setState(() {
                if (v != null && !_sending) _offerChoice = v;
                _error = null;
              }),
              child: Column(
                children: [
                  RadioListTile<String>(
                    key: const Key('offer-requested'),
                    value: 'requested',
                    title: Text(t('What they asked for: {amount}', {'amount': ugx(l.requestedAmount)})),
                  ),
                  if (l.systemAmount > 0)
                    RadioListTile<String>(
                      key: const Key('offer-system'),
                      value: 'system',
                      title: Text(t('What the system suggests: {amount}', {'amount': ugx(l.systemAmount)})),
                    ),
                  RadioListTile<String>(key: const Key('offer-custom'), value: 'custom', title: Text(t('Another amount'))),
                ],
              ),
            ),
            if (_offerChoice == 'custom')
              TextField(
                key: const Key('offer-amount'),
                controller: _custom,
                keyboardType: TextInputType.number,
                decoration: InputDecoration(labelText: t('Amount (UGX)'), prefixIcon: const Icon(Icons.payments_outlined)),
              ),
            if (!l.ninVerified) ...[
              const SizedBox(height: 8),
              CheckboxListTile(
                key: const Key('nin-checked'),
                value: _ninChecked,
                contentPadding: EdgeInsets.zero,
                title: Text(t('I checked the client\'s NIN')),
                subtitle: Text(l.nin.isNotEmpty ? l.nin : t('No NIN on file')),
                onChanged: _sending ? null : (v) => setState(() => _ninChecked = v ?? false),
              ),
              if (_ninChecked)
                TextField(
                  controller: _ninRef,
                  decoration: InputDecoration(labelText: t('Check reference (optional)')),
                ),
            ],
            const SizedBox(height: 12),
          ] else
            MessageBox(
              kind: MessageKind.info,
              text: t('This loan has no offer step: once approved it waits for the accountant to pay it out.'),
            ),
          const SizedBox(height: 12),
          TextField(
            controller: _comments,
            maxLines: 3,
            decoration: InputDecoration(labelText: t('Message to the client (optional)')),
          ),
        ];
      case _Decision.info:
        return [
          DropdownButtonFormField<int>(
            key: const Key('info-officer'),
            initialValue: _officerId,
            isExpanded: true,
            decoration: InputDecoration(labelText: t('Loan officer to follow up')),
            items: [for (final o in widget.officers) DropdownMenuItem(value: o.id, child: Text(o.name))],
            onChanged: _sending ? null : (v) => setState(() => _officerId = v),
          ),
          const SizedBox(height: 12),
          TextField(
            key: const Key('info-details'),
            controller: _details,
            maxLines: 4,
            decoration: InputDecoration(labelText: t('What information is needed?')),
          ),
        ];
      case _Decision.reject:
        return [
          TextField(
            key: const Key('reject-reason'),
            controller: _reason,
            maxLines: 4,
            decoration: InputDecoration(labelText: t('Reason (the client will see it)')),
          ),
        ];
      case null:
        return [Text(t('Choose what to do with this request.'), style: const TextStyle(color: Brand.muted))];
    }
  }
}
