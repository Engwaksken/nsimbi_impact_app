import 'package:flutter/material.dart';

import '../audio/speaker_button.dart';
import 'package:flutter/services.dart';

import '../api/api_client.dart';
import '../l10n/l10n.dart';
import '../services.dart';
import '../staff/models.dart' show ugx;
import '../theme.dart';
import '../ui/common.dart';
import 'models.dart';
import 'photo_field.dart';
import 'photo_source.dart';

/// Record a repayment the client has already made (mobile money, bank, cash)
/// and attach the slip. The server stores it as waiting for review; the
/// balance changes only when a loan officer approves the slip. Returns true
/// to the caller when the server accepted it.
typedef PaySubmit = Future<String> Function({required int amount, required String method, required String reference, required PickedPhoto slip});

class PayScreen extends StatefulWidget {
  const PayScreen({super.key, required this.loanId, required this.balance, this.pendingTotal = 0, this.installment = 0, this.submit});
  final int loanId;

  /// Sends the payment and returns the server's message. Defaults to the
  /// member's pay_loan; startups pass their own.
  final PaySubmit? submit;
  final int balance;
  final int pendingTotal;
  final int installment;

  @override
  State<PayScreen> createState() => _PayScreenState();
}

class _PayScreenState extends State<PayScreen> {
  final _amount = TextEditingController();
  final _reference = TextEditingController();
  String _method = PaymentMethod.all.first.value;
  PickedPhoto? _slip;
  Map<String, String> _errors = {};
  String? _formError;
  bool _uncertain = false;
  bool _sending = false;

  @override
  void dispose() {
    _amount.dispose();
    _reference.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    final errors = validatePayment(
      amountText: _amount.text,
      balance: widget.balance,
      hasSlip: _slip != null,
      slipBytes: _slip?.bytes.length ?? 0,
    );
    setState(() {
      _errors = errors;
      _formError = errors.isEmpty ? null : t('Please check the highlighted fields.');
      _uncertain = false;
    });
    if (errors.isNotEmpty) return;

    setState(() => _sending = true);
    final api = ServicesScope.of(context).client;
    try {
      final submit = widget.submit ??
          ({required int amount, required String method, required String reference, required PickedPhoto slip}) =>
              api.payLoan(loanId: widget.loanId, amount: amount, method: method, reference: reference, slip: slip);
      final message = await submit(
        amount: parseShillings(_amount.text)!,
        method: _method,
        reference: _reference.text,
        slip: _slip!,
      );
      if (!mounted) return;
      await Navigator.of(context).pushReplacement(
        MaterialPageRoute<bool>(
          builder: (_) => DoneScreen(
            title: t('Payment sent for review'),
            message: message.isNotEmpty ? message : t('A loan officer will check your slip and update your balance.'),
          ),
        ),
      );
    } on NetworkException catch (e) {
      // The upload may have reached the server before the line dropped.
      if (mounted) {
        setState(() {
          _formError =
              '${e.message} ${t('Your payment may or may not have been received. Pull down on the home screen to refresh: if it shows as waiting for review, do not send it again.')}';
          _uncertain = true;
        });
      }
    } catch (e) {
      if (mounted) setState(() => _formError = describeError(context, e));
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(t('Pay loan')), actions: const [SpeakerButton(intro: 'loan_payment')]),
      body: ListView(
        key: const Key('pay-form-list'),
        padding: const EdgeInsets.all(20),
        children: [
          MessageBox(
            kind: MessageKind.info,
            text: t('First pay by mobile money, bank or at the office. Then record it here with a photo of the slip or payment message.'),
          ),
          const SizedBox(height: 12),
          Text(
            t('Balance {amount}', {'amount': ugx(widget.balance)}),
            style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700, color: Brand.blue),
          ),
          if (widget.pendingTotal > 0)
            Text(
              t('{amount} already sent and waiting for review', {'amount': ugx(widget.pendingTotal)}),
              style: const TextStyle(color: Brand.warning),
            ),
          const SizedBox(height: 16),
          if (_formError != null) ...[
            MessageBox(text: _formError!, kind: _uncertain ? MessageKind.warning : MessageKind.error),
            const SizedBox(height: 12),
          ],
          SpokenField(prompt: 'pay_amount', child: TextField(
            key: const Key('pay-amount'),
            controller: _amount,
            enabled: !_sending,
            keyboardType: TextInputType.number,
            inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9,]'))],
            style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w700),
            decoration: InputDecoration(labelText: t('Amount you paid'), prefixText: 'UGX ', errorText: _errors['amount']),
            onChanged: (_) => setState(() => _errors.remove('amount')),
          )),
          if (widget.installment > 0 && widget.installment <= widget.balance)
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton(
                onPressed: _sending ? null : () => setState(() => _amount.text = '${widget.installment}'),
                child: Text(t('Use instalment {amount}', {'amount': ugx(widget.installment)})),
              ),
            ),
          const SizedBox(height: 12),
          Text(t('How did you pay?'), style: TextStyle(fontWeight: FontWeight.w600)),
          const SizedBox(height: 6),
          Wrap(
            spacing: 8,
            runSpacing: 4,
            children: [
              for (final m in PaymentMethod.all)
                ChoiceChip(
                  key: Key('pay-method-${m.value}'),
                  label: Text(m.label),
                  selected: _method == m.value,
                  onSelected: _sending ? null : (_) => setState(() => _method = m.value),
                ),
            ],
          ),
          const SizedBox(height: 12),
          SpokenField(prompt: 'pay_reference', child: TextField(
            key: const Key('pay-reference'),
            controller: _reference,
            enabled: !_sending,
            textCapitalization: TextCapitalization.characters,
            decoration: InputDecoration(
              labelText: t('Transaction ID (optional)'),
              helperText: t('From the mobile money message or bank slip'),
            ),
          )),
          const SizedBox(height: 16),
          SpokenTap(prompt: 'pay_slip', child: PhotoField(
            label: t('Payment slip'),
            hint: t('A clear photo of the slip, receipt or payment message.'),
            photo: _slip,
            enabled: !_sending,
            errorText: _errors['slip'],
            onChanged: (p) => setState(() {
              _slip = p;
              _errors.remove('slip');
            }),
          )),
          const SizedBox(height: 24),
          FilledButton(
            key: const Key('pay-send'),
            onPressed: _sending ? null : _send,
            child: _sending
                ? const SizedBox(height: 22, width: 22, child: CircularProgressIndicator(strokeWidth: 2.5, color: Colors.white))
                : Text(t('Send payment for review')),
          ),
        ],
      ),
    );
  }
}

/// A clear confirmation after the server accepted something.
class DoneScreen extends StatelessWidget {
  const DoneScreen({super.key, required this.title, required this.message});
  final String title;
  final String message;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        leading: BackButton(onPressed: () => Navigator.of(context).pop(true)),
        title: Text(title),
        actions: const [SpeakerButton(intro: 'done')],
      ),
      body: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const SizedBox(height: 24),
            const Icon(Icons.check_circle, color: Brand.greenDark, size: 72),
            const SizedBox(height: 16),
            Text(
              title,
              key: const Key('done-title'),
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 12),
            Text(message, key: const Key('done-message'), textAlign: TextAlign.center, style: const TextStyle(fontSize: 16)),
            const Spacer(),
            FilledButton(key: const Key('done-ok'), onPressed: () => Navigator.of(context).pop(true), child: Text(t('Done'))),
          ],
        ),
      ),
    );
  }
}
