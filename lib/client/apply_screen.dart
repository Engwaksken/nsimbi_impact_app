import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../api/api_client.dart';
import '../audio/speaker_button.dart';
import '../l10n/l10n.dart';
import '../services.dart';
import '../staff/models.dart' show ugx;
import '../theme.dart';
import '../ui/common.dart';
import 'models.dart';
import 'other_loans_field.dart';
import 'pay_screen.dart' show DoneScreen;

/// Loan application: choose a loan product and the amount wanted. Staff
/// review it and send an offer, which the client then accepts or declines.
class ApplyScreen extends StatefulWidget {
  const ApplyScreen({super.key});

  /// Shown for guidance only; the server does not cap the request at it.

  @override
  State<ApplyScreen> createState() => _ApplyScreenState();
}

class _ApplyScreenState extends State<ApplyScreen> {
  final _amount = TextEditingController();
  final _reason = TextEditingController();
  final _impact = TextEditingController();
  final _otherLoans = TextEditingController();
  String? _hasOtherLoans;
  LoanTerms? _terms;
  LoanProduct? _product;
  String? _loadError;
  String? _amountError;
  Map<String, String> _storyErrors = const {};
  String? _formError;
  bool _sending = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  @override
  void dispose() {
    _amount.dispose();
    _reason.dispose();
    _impact.dispose();
    _otherLoans.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() => _loadError = null);
    try {
      final terms = await ServicesScope.of(context).client.loanTerms();
      if (!mounted) return;
      setState(() {
        _terms = terms;
        _product = terms.products.length == 1 ? terms.products.first : null;
      });
    } catch (e) {
      if (mounted) setState(() => _loadError = describeError(context, e));
    }
  }

  Future<void> _send() async {
    final error = validateLoanAmount(_amount.text, _product);
    final storyErrors = {
      ...validateLoanStory(_reason.text, _impact.text),
      ...validateOtherLoans(_hasOtherLoans, _otherLoans.text),
    };
    setState(() {
      _amountError = _product == null ? null : error;
      _storyErrors = storyErrors;
      _formError = error != null
          ? (_product == null ? error : t('Please check the amount.'))
          : (storyErrors.isEmpty ? null : t('Please check the highlighted fields.'));
    });
    if (error != null || storyErrors.isNotEmpty) return;

    setState(() => _sending = true);
    try {
      final message = await ServicesScope.of(context).client.requestLoan(
        productId: _product!.id,
        amount: parseShillings(_amount.text)!,
        loanReason: _reason.text,
        expectedImpact: _impact.text,
        hasOtherLoans: _hasOtherLoans,
        otherLoansDetails: _otherLoans.text,
      );
      if (!mounted) return;
      await Navigator.of(context).pushReplacement(
        MaterialPageRoute<bool>(
          builder: (_) => DoneScreen(
            title: t('Application sent'),
            message: message.isNotEmpty ? message : t('We will review it and send you an offer.'),
          ),
        ),
      );
    } on NetworkException catch (e) {
      if (mounted) {
        setState(
          () => _formError =
              '${e.message} ${t('Refresh the home screen before trying again: if it shows your application being reviewed, it was received.')}',
        );
      }
    } catch (e) {
      if (mounted) setState(() => _formError = describeError(context, e));
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final terms = _terms;
    return Scaffold(
      appBar: AppBar(title: Text(t('Apply for a loan')), actions: const [SpeakerButton(intro: 'apply')]),
      body: ListView(
        key: const Key('apply-list'),
        padding: const EdgeInsets.all(20),
        children: [
          if (_loadError != null)
            MessageBox(
              text: _loadError!,
              action: TextButton(onPressed: _load, child: Text(t('Retry'))),
            ),
          if (terms == null && _loadError == null) const Loading(),
          if (terms != null && terms.products.isEmpty)
            MessageBox(kind: MessageKind.info, text: t('No loans are open for applications right now. Please try again later.')),
          if (terms != null && terms.products.isNotEmpty) ...[
            if (_formError != null) ...[MessageBox(text: _formError!), const SizedBox(height: 12)],
            Text(t('Which loan?'), style: TextStyle(fontWeight: FontWeight.w600)),
            const SizedBox(height: 6),
            RadioGroup<int>(
              groupValue: _product?.id,
              onChanged: (id) {
                if (_sending || id == null) return;
                setState(() {
                  _product = terms.products.firstWhere((p) => p.id == id);
                  _amountError = null;
                  _formError = null;
                });
              },
              child: Column(
                children: [
                  for (final p in terms.products)
                    Card(
                      margin: const EdgeInsets.only(bottom: 10),
                      child: RadioListTile<int>(
                        key: Key('product-${p.id}'),
                        value: p.id,
                        title: Text(p.name, style: const TextStyle(fontWeight: FontWeight.w600)),
                        subtitle: Text(
                          [
                            '${p.termLabel} · ${p.rateLabel}',
                            p.rangeLabel,
                            if (p.processingFee > 0) t('Processing fee {amount}', {'amount': ugx(p.processingFee)}),
                            if (p.description.isNotEmpty) p.description,
                          ].join('\n'),
                        ),
                        isThreeLine: true,
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            SpokenField(
              prompt: 'loan_amount',
              child: TextField(
                key: const Key('apply-amount'),
                controller: _amount,
                enabled: !_sending,
                keyboardType: TextInputType.number,
                inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9,]'))],
                style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w700),
                decoration: InputDecoration(
                  labelText: t('How much do you want to borrow?'),
                  prefixText: 'UGX ',
                  errorText: _amountError,
                ),
                onChanged: (_) => setState(() => _amountError = null),
              ),
            ),
            const SizedBox(height: 12),
            SpokenField(
              prompt: 'loan_reason',
              child: TextField(
                key: const Key('apply-reason'),
                controller: _reason,
                enabled: !_sending,
                maxLength: 1000,
                minLines: 2,
                maxLines: 5,
                textCapitalization: TextCapitalization.sentences,
                decoration: InputDecoration(
                  labelText: t('Reason for the loan'),
                  hintText: t('e.g. Buy more stock for my shop'),
                  errorText: _storyErrors['loan_reason'],
                ),
                onChanged: (_) => setState(() => _storyErrors = Map.of(_storyErrors)..remove('loan_reason')),
              ),
            ),
            const SizedBox(height: 8),
            SpokenField(
              prompt: 'expected_impact',
              child: TextField(
                key: const Key('apply-impact'),
                controller: _impact,
                enabled: !_sending,
                maxLength: 1000,
                minLines: 2,
                maxLines: 5,
                textCapitalization: TextCapitalization.sentences,
                decoration: InputDecoration(
                  labelText: t('Expected growth or impact'),
                  helperText: t('If the loan is approved, what do you expect to achieve with it?'),
                  helperMaxLines: 2,
                  errorText: _storyErrors['expected_impact'],
                ),
                onChanged: (_) => setState(() => _storyErrors = Map.of(_storyErrors)..remove('expected_impact')),
              ),
            ),
            const SizedBox(height: 8),
            OtherLoansField(
              value: _hasOtherLoans,
              details: _otherLoans,
              enabled: !_sending,
              errors: _storyErrors,
              keyPrefix: 'apply-',
              onChanged: (v) => setState(() {
                _hasOtherLoans = v;
                _storyErrors = Map.of(_storyErrors)
                  ..remove('has_existing_loans')
                  ..remove('existing_loans_details');
              }),
            ),
            const SizedBox(height: 16),
            MessageBox(
              kind: MessageKind.info,
              text: [
                t(
                  'Staff will review your application and send you an offer with the exact amount, interest and repayments. You can accept or decline it.',
                ),
                if (terms.feeNote.isNotEmpty) terms.feeNote,
              ].join('\n\n'),
            ),
            const SizedBox(height: 20),
            FilledButton(
              key: const Key('apply-send'),
              onPressed: _sending ? null : _send,
              child: _sending
                  ? const SizedBox(height: 22, width: 22, child: CircularProgressIndicator(strokeWidth: 2.5, color: Colors.white))
                  : Text(t('Send application')),
            ),
            const SizedBox(height: 8),
            Text(
              t('You can have one application or loan at a time.'),
              textAlign: TextAlign.center,
              style: TextStyle(color: Brand.muted),
            ),
          ],
        ],
      ),
    );
  }
}
