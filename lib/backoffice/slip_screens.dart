import 'package:flutter/material.dart';

import '../audio/speaker_button.dart';
import '../l10n/l10n.dart';
import '../services.dart';
import '../staff/models.dart' show ugx;
import '../ui/common.dart';
import 'backoffice_api.dart';
import 'widgets.dart';

/// Repayments clients sent with a slip, oldest first.
class PaymentSlipsScreen extends StatelessWidget {
  const PaymentSlipsScreen({super.key});

  @override
  Widget build(BuildContext context) => BoLoadPage<List<PaymentSlip>>(
    title: t('Payment slips'),
    intro: 'bo_slips',
    empty: t('No payments are waiting for review.'),
    load: (c) => ServicesScope.of(c).backOffice.paymentSlips(),
    build: (context, slips, reload) => [
      for (final s in slips)
        BoTile(
          key: Key('slip-${s.id}'),
          title: s.borrower,
          amount: ugx(s.amount),
          lines: [
            [t('Loan #{id}', {'id': s.loanId}), s.method, s.sentOn].where((v) => v.isNotEmpty).join(' · '),
            s.reference.isNotEmpty ? t('Reference {ref}', {'ref': s.reference}) : '',
          ],
          onTap: () => openBoAction(context, SlipReviewScreen(slip: s), reload),
        ),
    ],
  );
}

/// One payment: the slip, then approve (the balance goes down) or reject.
class SlipReviewScreen extends StatefulWidget {
  const SlipReviewScreen({super.key, required this.slip});
  final PaymentSlip slip;

  @override
  State<SlipReviewScreen> createState() => _SlipReviewScreenState();
}

class _SlipReviewScreenState extends State<SlipReviewScreen> {
  late final _amount = TextEditingController(text: '${widget.slip.amount}');
  final _note = TextEditingController();
  SlipFile? _file;
  bool _loadingFile = false;
  String? _fileError;
  bool _sending = false;
  String? _error;

  @override
  void dispose() {
    _amount.dispose();
    _note.dispose();
    super.dispose();
  }

  Future<void> _showSlip() async {
    setState(() {
      _loadingFile = true;
      _fileError = null;
    });
    try {
      final f = await ServicesScope.of(context).backOffice.slipFile(widget.slip.id);
      if (mounted) setState(() => _file = f);
    } catch (e) {
      if (mounted) setState(() => _fileError = describeError(context, e));
    } finally {
      if (mounted) setState(() => _loadingFile = false);
    }
  }

  Future<void> _decide(bool approve) async {
    final s = widget.slip;
    final amount = parseAmount(_amount.text);
    if (approve && (amount == null || amount <= 0)) {
      setState(() => _error = t('Enter the amount the slip shows.'));
      return;
    }
    if (!approve && _note.text.trim().isEmpty) {
      setState(() => _error = t('Give the client a reason for rejecting the payment.'));
      return;
    }
    final api = ServicesScope.of(context).backOffice;
    final ok = await boConfirm(
      context,
      title: approve ? t('Approve this payment?') : t('Reject this payment?'),
      message: approve
          ? t('{amount} comes off loan #{id}.', {'amount': ugx(amount!), 'id': s.loanId})
          : t('The client will be told the reason.'),
      action: approve ? t('Approve') : t('Reject'),
    );
    if (!ok || !mounted) return;
    setState(() {
      _sending = true;
      _error = null;
    });
    try {
      final message = approve
          ? await api.approveSlip(s.id, approvedAmount: amount == s.amount ? null : amount)
          : await api.rejectSlip(s.id, _note.text);
      if (mounted) Navigator.pop(context, message);
    } catch (e) {
      if (mounted) setState(() => _error = describeError(context, e));
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.slip;
    final f = _file;
    return Scaffold(
      appBar: AppBar(title: Text(t('Payment for loan #{id}', {'id': s.loanId})), actions: const [SpeakerButton(intro: 'bo_slip')]),
      body: ListView(
        key: const Key('slip-form'),
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 40),
        children: [
          Text(s.borrower, style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w700)),
          const SizedBox(height: 12),
          BoFacts([
            (t('Amount the client entered'), ugx(s.amount)),
            (t('Loan balance'), ugx(s.loanBalance)),
            (t('Method'), s.method),
            (t('Reference'), s.reference),
            (t('Sent'), s.sentOn),
            (t('Phone'), s.phone),
          ]),
          const SizedBox(height: 8),
          if (!s.hasSlip)
            MessageBox(kind: MessageKind.warning, text: t('No slip was attached.'))
          else if (f == null)
            OutlinedButton.icon(
              key: const Key('slip-show'),
              onPressed: _loadingFile ? null : _showSlip,
              icon: _loadingFile
                  ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                  : const Icon(Icons.image_outlined),
              label: Text(t('Show the slip')),
            )
          else if (f.isImage)
            ClipRRect(
              borderRadius: BorderRadius.circular(12),
              child: InteractiveViewer(child: Image.memory(f.bytes, key: const Key('slip-image'), fit: BoxFit.contain)),
            )
          else
            MessageBox(kind: MessageKind.info, text: t('This slip is a PDF. Open it on the website.')),
          if (_fileError != null) ...[const SizedBox(height: 8), MessageBox(text: _fileError!)],
          if (_error != null) ...[const SizedBox(height: 12), MessageBox(text: _error!)],
          const SectionTitle('Approve'),
          TextField(
            key: const Key('slip-amount'),
            controller: _amount,
            keyboardType: TextInputType.number,
            decoration: InputDecoration(
              labelText: t('Amount the slip shows (UGX)'),
              helperText: t('Change it if the slip shows a different amount.'),
            ),
          ),
          const SizedBox(height: 12),
          BoSendButton(key: const Key('slip-approve'), label: t('Approve payment'), sending: _sending, onPressed: () => _decide(true)),
          const SectionTitle('Or reject'),
          TextField(
            key: const Key('slip-note'),
            controller: _note,
            maxLines: 3,
            decoration: InputDecoration(labelText: t('Reason (the client will see it)')),
          ),
          const SizedBox(height: 12),
          BoSendButton(
            key: const Key('slip-reject'),
            label: t('Reject payment'),
            icon: Icons.close,
            danger: true,
            sending: _sending,
            onPressed: () => _decide(false),
          ),
        ],
      ),
    );
  }
}
