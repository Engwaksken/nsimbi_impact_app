import 'package:flutter/material.dart';

import '../api/api_client.dart';
import '../services.dart';
import '../staff/models.dart' show ugx;
import '../theme.dart';
import '../ui/common.dart';
import 'models.dart';
import 'pay_screen.dart' show DoneScreen;

/// The offer staff made: what the client receives, what they repay and when.
/// Accepting or declining asks for confirmation first.
class OfferScreen extends StatefulWidget {
  const OfferScreen({super.key, required this.offer});
  final LoanOffer offer;

  @override
  State<OfferScreen> createState() => _OfferScreenState();
}

class _OfferScreenState extends State<OfferScreen> {
  bool _sending = false;
  String? _error;

  Future<void> _answer(bool accept) async {
    final o = widget.offer;
    final sure = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(accept ? 'Accept this loan?' : 'Decline this offer?'),
        content: Text(accept
            ? 'You will receive ${ugx(o.netDisbursement > 0 ? o.netDisbursement : o.approvedAmount)} and repay ${ugx(o.totalRepayment)}.'
            : 'The offer will be closed. You can apply again later.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Go back')),
          FilledButton(
            key: const Key('offer-confirm'),
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(accept ? 'Accept' : 'Decline'),
          ),
        ],
      ),
    );
    if (sure != true || !mounted) return;

    setState(() {
      _sending = true;
      _error = null;
    });
    try {
      final message = await ServicesScope.of(context).client.respondToOffer(loanId: o.loanId, accept: accept);
      if (!mounted) return;
      await Navigator.of(context).pushReplacement(MaterialPageRoute<bool>(
        builder: (_) => DoneScreen(
          title: accept ? 'Offer accepted' : 'Offer declined',
          message: message.isNotEmpty ? message : (accept ? 'Your loan is being sent to you.' : 'The offer is closed.'),
        ),
      ));
    } on NetworkException catch (e) {
      if (mounted) setState(() => _error = '${e.message} Go back and refresh to see whether your answer was received.');
    } catch (e) {
      if (mounted) setState(() => _error = describeError(context, e));
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  Widget _row(String label, String value, {bool strong = false}) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(child: Text(label, style: const TextStyle(color: Brand.muted))),
            const SizedBox(width: 12),
            Flexible(
              child: Text(value,
                  textAlign: TextAlign.end, style: TextStyle(fontWeight: strong ? FontWeight.w800 : FontWeight.w600, fontSize: strong ? 17 : 15)),
            ),
          ],
        ),
      );

  @override
  Widget build(BuildContext context) {
    final o = widget.offer;
    return Scaffold(
      appBar: AppBar(title: const Text('Your loan offer')),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          if (_error != null) ...[MessageBox(text: _error!), const SizedBox(height: 12)],
          Card(
            color: Brand.blueTint,
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('We can lend you', style: TextStyle(color: Brand.muted)),
                  Text(ugx(o.approvedAmount), key: const Key('offer-amount'), style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w800, color: Brand.blue)),
                  if (o.requestedAmount > 0 && o.requestedAmount != o.approvedAmount) Text('You asked for ${ugx(o.requestedAmount)}'),
                ],
              ),
            ),
          ),
          const SizedBox(height: 8),
          Card(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              child: Column(
                children: [
                  if (o.processingFee > 0) _row('Processing fee', '- ${ugx(o.processingFee)}'),
                  if (o.netDisbursement > 0) _row('Sent to you', ugx(o.netDisbursement), strong: true),
                  const Divider(),
                  if (o.termLabel.isNotEmpty) _row('Loan period', o.termLabel),
                  if (o.interestRate > 0) _row('Interest', o.rateLabel),
                  _row('Interest total', ugx(o.interest)),
                  _row('You repay in total', ugx(o.totalRepayment), strong: true),
                  _row('Repayments', o.scheduleLabel),
                  if (o.penaltyRate > 0) _row('If you pay late', '${o.penaltyRate.toStringAsFixed(o.penaltyRate == o.penaltyRate.roundToDouble() ? 0 : 1)}% of the unpaid balance for every 30 days overdue'),
                ],
              ),
            ),
          ),
          const SizedBox(height: 20),
          FilledButton(
            key: const Key('offer-accept'),
            onPressed: _sending ? null : () => _answer(true),
            child: _sending
                ? const SizedBox(height: 22, width: 22, child: CircularProgressIndicator(strokeWidth: 2.5, color: Colors.white))
                : const Text('Accept offer'),
          ),
          const SizedBox(height: 8),
          OutlinedButton(key: const Key('offer-decline'), onPressed: _sending ? null : () => _answer(false), child: const Text('Decline')),
        ],
      ),
    );
  }
}
