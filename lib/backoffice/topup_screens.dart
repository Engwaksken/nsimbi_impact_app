import 'package:flutter/material.dart';

import '../audio/speaker_button.dart';
import '../l10n/l10n.dart';
import '../services.dart';
import '../staff/models.dart' show ugx;
import '../theme.dart';
import '../ui/common.dart';
import 'backoffice_api.dart';
import 'widgets.dart';

/// Top-up requests waiting for an admin: oldest first.
class PendingTopupsScreen extends StatelessWidget {
  const PendingTopupsScreen({super.key});

  @override
  Widget build(BuildContext context) => BoLoadPage<PendingTopups>(
    title: t('Top-ups to review'),
    intro: 'bo_topups',
    empty: t('No top-up requests are waiting for review.'),
    load: (c) => ServicesScope.of(c).backOffice.pendingTopups(),
    build: (context, d, reload) => [
      for (final tp in d.topups)
        BoTile(
          key: Key('topup-review-${tp.id}'),
          title: tp.borrower,
          amount: ugx(tp.amount),
          lines: [
            [t('Top-up on loan #{id}', {'id': tp.loanId}), clientTypeLabel(tp.clientType), tp.requestedOn].where((s) => s.isNotEmpty).join(' · '),
            t('Balance now {amount}', {'amount': ugx(tp.currentBalance)}),
          ],
          badge: tp.status == 'INFO_PROVIDED' ? t('Information sent') : null,
          onTap: () => openBoAction(context, TopupReviewScreen(topup: tp, officers: d.officers), reload),
        ),
    ],
  );
}

enum _Decision { approve, info, reject }

/// One top-up request: approve it for payout, ask for information, or reject it.
class TopupReviewScreen extends StatefulWidget {
  const TopupReviewScreen({super.key, required this.topup, required this.officers});
  final TopupRequest topup;
  final List<Officer> officers;

  @override
  State<TopupReviewScreen> createState() => _TopupReviewScreenState();
}

class _TopupReviewScreenState extends State<TopupReviewScreen> {
  _Decision? _decision;
  final _comments = TextEditingController();
  final _reason = TextEditingController();
  final _details = TextEditingController();
  int? _officerId;
  bool _sending = false;
  String? _error;

  @override
  void dispose() {
    for (final c in [_comments, _reason, _details]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _send() async {
    final tp = widget.topup;
    final problem = switch (_decision!) {
      _Decision.approve => null,
      _Decision.info when _officerId == null => t('Choose the loan officer who will follow up.'),
      _Decision.info when _details.text.trim().isEmpty => t('Say what information is needed.'),
      _Decision.info => null,
      _Decision.reject when _reason.text.trim().isEmpty => t('Give the client a reason.'),
      _Decision.reject => null,
    };
    if (problem != null) {
      setState(() => _error = problem);
      return;
    }
    final api = ServicesScope.of(context).backOffice;
    final ok = await boConfirm(
      context,
      title: switch (_decision!) {
        _Decision.approve => t('Approve this top-up?'),
        _Decision.info => t('Ask for this information?'),
        _Decision.reject => t('Reject this top-up?'),
      },
      message: switch (_decision!) {
        _Decision.approve => t('{amount} for {name} will wait for the accountant to pay it out.', {'amount': ugx(tp.amount), 'name': tp.borrower}),
        _Decision.info => t('The loan officer will be told what is needed.'),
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
        _Decision.approve => await api.approveTopup(tp.id, comments: _comments.text),
        _Decision.info => await api.requestTopupInfo(tp.id, officerId: _officerId!, details: _details.text),
        _Decision.reject => await api.rejectTopup(tp.id, _reason.text),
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
    final tp = widget.topup;
    return Scaffold(
      appBar: AppBar(title: Text(t('Top-up #{id}', {'id': tp.id})), actions: const [SpeakerButton(intro: 'bo_topup')]),
      body: ListView(
        key: const Key('topup-form'),
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 40),
        children: [
          Text(tp.borrower, style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w700)),
          Text([clientTypeLabel(tp.clientType), tp.phone].where((s) => s.isNotEmpty).join(' · '), style: const TextStyle(color: Brand.muted)),
          const SizedBox(height: 12),
          BoFacts([
            (t('Top-up asked for'), ugx(tp.amount)),
            (t('Extra time'), tp.months > 0 ? (tp.months == 1 ? t('1 month') : t('{count} months', {'count': tp.months})) : ''),
            (t('Loan'), t('Loan #{id}', {'id': tp.loanId})),
            (t('Loan amount now'), ugx(tp.currentAmount)),
            (t('Balance now'), ugx(tp.currentBalance)),
            (t('Due'), tp.dueDate),
            (t('Requested'), tp.requestedOn),
            (t('Notes'), tp.notes),
            (t('Information asked for'), tp.infoRequest),
            (t('Officer\'s answer'), tp.officerResponse),
          ]),
          const SectionTitle('Your decision'),
          SegmentedButton<_Decision>(
            key: const Key('topup-decision'),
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
          ...switch (_decision) {
            _Decision.approve => [
              TextField(controller: _comments, maxLines: 3, decoration: InputDecoration(labelText: t('Message to the client (optional)'))),
            ],
            _Decision.info => [
              DropdownButtonFormField<int>(
                key: const Key('topup-officer'),
                initialValue: _officerId,
                isExpanded: true,
                decoration: InputDecoration(labelText: t('Loan officer to follow up')),
                items: [for (final o in widget.officers) DropdownMenuItem(value: o.id, child: Text(o.name))],
                onChanged: _sending ? null : (v) => setState(() => _officerId = v),
              ),
              const SizedBox(height: 12),
              TextField(
                key: const Key('topup-details'),
                controller: _details,
                maxLines: 4,
                decoration: InputDecoration(labelText: t('What information is needed?')),
              ),
            ],
            _Decision.reject => [
              TextField(
                key: const Key('topup-reason'),
                controller: _reason,
                maxLines: 4,
                decoration: InputDecoration(labelText: t('Reason (the client will see it)')),
              ),
            ],
            null => [Text(t('Choose what to do with this request.'), style: const TextStyle(color: Brand.muted))],
          },
          if (_error != null) ...[const SizedBox(height: 12), MessageBox(text: _error!)],
          if (_decision != null) ...[
            const SizedBox(height: 16),
            BoSendButton(
              key: const Key('topup-send'),
              label: switch (_decision!) {
                _Decision.approve => t('Approve top-up'),
                _Decision.info => t('Ask for information'),
                _Decision.reject => t('Reject top-up'),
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
}
