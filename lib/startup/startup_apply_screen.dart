import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../api/api_client.dart';
import '../audio/speaker_button.dart';
import '../client/models.dart' show parseShillings, validateOtherLoans;
import '../client/other_loans_field.dart';
import '../client/pay_screen.dart' show DoneScreen;
import '../client/photo_field.dart';
import '../client/photo_source.dart';
import '../l10n/l10n.dart';
import '../services.dart';
import '../staff/models.dart' show ugx;
import '../theme.dart';
import '../ui/common.dart';
import 'models.dart';

/// A startup's loan application, as startups/new-application.php: amount,
/// period, type of financing, who it involves, what it is for, and photos
/// of the documents. Sent as PENDING for the team to review.
class StartupApplyScreen extends StatefulWidget {
  const StartupApplyScreen({super.key, required this.data});
  final StartupData data;

  @override
  State<StartupApplyScreen> createState() => _StartupApplyScreenState();
}

class _StartupApplyScreenState extends State<StartupApplyScreen> {
  final _amount = TextEditingController();
  final _party = TextEditingController();
  final _notes = TextEditingController();
  final _impact = TextEditingController();
  final _otherLoans = TextEditingController();
  String? _hasOtherLoans;
  final _list = ScrollController();
  late FinancingType? _type = widget.data.financingTypes.isEmpty ? null : widget.data.financingTypes.first;
  LoanPeriod? _period;
  final List<PickedPhoto> _attachments = [];
  bool _confirmed = false;
  Map<String, String> _errors = {};
  String? _formError;
  bool _uncertain = false;
  bool _sending = false;

  @override
  void dispose() {
    _amount.dispose();
    _party.dispose();
    _notes.dispose();
    _impact.dispose();
    _otherLoans.dispose();
    _list.dispose();
    super.dispose();
  }

  /// The form's message is at the top; bring it into view.
  void _toTop() {
    if (_list.hasClients) _list.animateTo(0, duration: const Duration(milliseconds: 300), curve: Curves.easeOut);
  }

  Future<void> _send() async {
    final errors = validateStartupLoan(
      amountText: _amount.text,
      period: _period,
      type: _type,
      attachments: _attachments.length,
      reason: _notes.text,
      impact: _impact.text,
    )..addAll(validateOtherLoans(_hasOtherLoans, _otherLoans.text));
    if (!_confirmed) errors['confirm'] = t('Please confirm the information is correct.');
    setState(() {
      _errors = errors;
      _formError = errors.isEmpty ? null : t('Please check the highlighted fields.');
      _uncertain = false;
    });
    if (errors.isNotEmpty) {
      _toTop();
      return;
    }

    setState(() => _sending = true);
    try {
      final message = await ServicesScope.of(context).startup.requestLoan(
        amount: parseShillings(_amount.text, maxDigits: 10)!,
        months: _period!.months,
        loanType: _type!.code,
        financingParty: _type!.document.isEmpty ? '' : _party.text,
        notes: _notes.text,
        expectedImpact: _impact.text,
        hasOtherLoans: _hasOtherLoans,
        otherLoansDetails: _otherLoans.text,
        attachments: _attachments,
      );
      if (!mounted) return;
      await Navigator.of(context).pushReplacement(
        MaterialPageRoute<bool>(
          builder: (_) => DoneScreen(
            title: t('Application sent'),
            message: message.isNotEmpty ? message : t('We will review your application and contact you.'),
          ),
        ),
      );
    } on ApiException catch (e) {
      if (mounted) {
        setState(() {
          _errors = e.fieldErrors;
          _formError = describeError(context, e);
        });
        _toTop();
      }
    } on NetworkException catch (e) {
      // The application may have reached the server before the line dropped.
      if (mounted) {
        setState(() {
          _formError =
              '${e.message} ${t('Your application may or may not have been received. Pull down on the home screen to refresh: if it shows there, do not send it again.')}';
          _uncertain = true;
        });
        _toTop();
      }
    } catch (e) {
      if (mounted) setState(() => _formError = describeError(context, e));
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  Widget _estimate() {
    final amount = parseShillings(_amount.text, maxDigits: 10);
    final p = _period;
    if (amount == null || amount < 1000 || p == null) return const SizedBox.shrink();
    final interest = p.interestOn(amount);
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Text(
        t('About {total} to repay in total ({interest} interest). The final offer may differ after review.', {
          'total': ugx(amount + interest),
          'interest': ugx(interest),
        }),
        key: const Key('startup-apply-estimate'),
        style: const TextStyle(color: Brand.blue, fontWeight: FontWeight.w600),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final type = _type;
    final needed = type?.document ?? '';
    return Scaffold(
      appBar: AppBar(title: Text(t('Apply for a loan')), actions: const [SpeakerButton(intro: 'apply')]),
      body: ListView(
        key: const Key('startup-apply-list'),
        controller: _list,
        padding: const EdgeInsets.all(20),
        children: [
          MessageBox(
            kind: MessageKind.info,
            text: t('Tell us how much you need and for how long. We review every application and contact you with an offer.'),
          ),
          const SizedBox(height: 12),
          if (_formError != null) ...[
            MessageBox(text: _formError!, kind: _uncertain ? MessageKind.warning : MessageKind.error),
            const SizedBox(height: 12),
          ],
          Text(t('Type of loan'), style: const TextStyle(fontWeight: FontWeight.w600)),
          const SizedBox(height: 6),
          Wrap(
            spacing: 8,
            runSpacing: 4,
            children: [
              for (final f in widget.data.financingTypes)
                ChoiceChip(
                  key: Key('startup-type-${f.code}'),
                  label: Text(f.label),
                  selected: _type?.code == f.code,
                  onSelected: _sending
                      ? null
                      : (_) => setState(() {
                          _type = f;
                          _errors.remove('loan_type');
                          _errors.remove('attachments');
                        }),
                ),
            ],
          ),
          if (type != null)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text(type.hintText, style: const TextStyle(color: Brand.muted)),
            ),
          if (_errors['loan_type'] != null) Text(_errors['loan_type']!, style: const TextStyle(color: Brand.error, fontSize: 13)),
          const SizedBox(height: 16),
          SpokenField(
            prompt: 'loan_amount',
            child: TextField(
              key: const Key('startup-apply-amount'),
              controller: _amount,
              enabled: !_sending,
              keyboardType: TextInputType.number,
              inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9,]'))],
              style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w700),
              decoration: InputDecoration(labelText: t('Amount you need'), prefixText: 'UGX ', errorText: _errors['amount']),
              onChanged: (_) => setState(() => _errors.remove('amount')),
            ),
          ),
          const SizedBox(height: 12),
          DropdownButtonFormField<int>(
            key: const Key('startup-apply-period'),
            initialValue: _period?.months,
            isExpanded: true,
            decoration: InputDecoration(labelText: t('Loan period'), errorText: _errors['months']),
            items: [
              for (final p in widget.data.periods) DropdownMenuItem(value: p.months, child: Text(p.label)),
            ],
            onChanged: _sending
                ? null
                : (m) => setState(() {
                    _period = widget.data.periods.firstWhere((p) => p.months == m);
                    _errors.remove('months');
                  }),
          ),
          _estimate(),
          if (needed.isNotEmpty) ...[
            const SizedBox(height: 12),
            TextField(
              key: const Key('startup-apply-party'),
              controller: _party,
              enabled: !_sending,
              maxLength: 190,
              textCapitalization: TextCapitalization.words,
              decoration: InputDecoration(
                labelText: type!.code == 'lpo' ? t('Buyer who issued the LPO') : t('Supplier'),
                hintText: t('Company name'),
                errorText: _errors['financing_party'],
              ),
            ),
          ],
          const SizedBox(height: 12),
          SpokenField(
            prompt: 'loan_reason',
            child: TextField(
              key: const Key('startup-apply-notes'),
              controller: _notes,
              enabled: !_sending,
              maxLength: 1000,
              minLines: 2,
              maxLines: 5,
              decoration: InputDecoration(
                labelText: t('Reason for the loan'),
                hintText: t('e.g. Buy raw coffee to fulfil the Shoprite LPO'),
                helperText: t('What will the financing be used for?'),
                errorText: _errors['notes'],
              ),
            ),
          ),
          const SizedBox(height: 8),
          SpokenField(
            prompt: 'expected_impact',
            child: TextField(
              key: const Key('startup-apply-impact'),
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
                errorText: _errors['expected_impact'],
              ),
            ),
          ),
          const SizedBox(height: 8),
          OtherLoansField(
            value: _hasOtherLoans,
            details: _otherLoans,
            enabled: !_sending,
            errors: _errors,
            keyPrefix: 'startup-apply-',
            onChanged: (v) => setState(() {
              _hasOtherLoans = v;
              _errors = Map.of(_errors)
                ..remove('has_existing_loans')
                ..remove('existing_loans_details');
            }),
          ),
          const SizedBox(height: 8),
          for (var i = 0; i < _attachments.length; i++)
            Card(
              key: Key('startup-attachment-$i'),
              child: ListTile(
                leading: ClipRRect(
                  borderRadius: BorderRadius.circular(6),
                  child: Image.memory(
                    _attachments[i].bytes,
                    width: 48,
                    height: 48,
                    fit: BoxFit.cover,
                    errorBuilder: (_, _, _) => const Icon(Icons.description_outlined),
                  ),
                ),
                title: Text(_attachments[i].name, maxLines: 1, overflow: TextOverflow.ellipsis),
                trailing: IconButton(
                  tooltip: t('Remove photo'),
                  icon: const Icon(Icons.close),
                  onPressed: _sending ? null : () => setState(() => _attachments.removeAt(i)),
                ),
              ),
            ),
          if (_attachments.length < startupAttachmentMax)
            PhotoField(
              keyPrefix: 'attach-',
              label: needed.isNotEmpty
                  ? t('Photo of the {document}', {'document': type!.documentText})
                  : (_attachments.isEmpty ? t('Documents (optional)') : t('Add another photo')),
              hint: _attachments.isEmpty ? t('Up to {count} photos.', {'count': '$startupAttachmentMax'}) : null,
              photo: null,
              enabled: !_sending,
              errorText: _errors['attachments'],
              onChanged: (p) {
                if (p != null) {
                  setState(() {
                    _attachments.add(p);
                    _errors.remove('attachments');
                  });
                }
              },
            )
          else if (_errors['attachments'] != null)
            Text(_errors['attachments']!, style: const TextStyle(color: Brand.error, fontSize: 13)),
          const SizedBox(height: 12),
          CheckboxListTile(
            key: const Key('startup-apply-confirm'),
            contentPadding: EdgeInsets.zero,
            controlAffinity: ListTileControlAffinity.leading,
            value: _confirmed,
            onChanged: _sending
                ? null
                : (v) => setState(() {
                    _confirmed = v ?? false;
                    _errors.remove('confirm');
                  }),
            title: Text(t('I confirm the information and documents are correct.')),
            subtitle: _errors['confirm'] == null ? null : Text(_errors['confirm']!, style: const TextStyle(color: Brand.error)),
          ),
          const SizedBox(height: 16),
          FilledButton(
            key: const Key('startup-apply-send'),
            onPressed: _sending ? null : _send,
            child: _sending
                ? const SizedBox(height: 22, width: 22, child: CircularProgressIndicator(strokeWidth: 2.5, color: Colors.white))
                : Text(t('Send application')),
          ),
        ],
      ),
    );
  }
}
