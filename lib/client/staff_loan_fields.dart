import 'package:flutter/material.dart';

import '../audio/speaker_button.dart';
import '../l10n/l10n.dart';
import '../staff/models.dart' show ugx;
import '../theme.dart';
import '../ui/common.dart';
import 'models.dart';

/// What a staff member fills in besides the amount and the reason: the kind of
/// loan, the business (business loan only) and where to send the money.
class StaffLoanForm {
  StaffLoanForm(this.terms)
    : _text = {
        for (final f in const ['business_name', 'business_location']) f: TextEditingController(text: terms.business[f]),
        'phone': TextEditingController(text: terms.phone),
        'bank_name': TextEditingController(text: terms.bankName),
        'bank_account': TextEditingController(text: terms.bankAccount),
      },
      _choice = {
        for (final f in const ['business_type', 'business_period', 'business_sales_last', 'business_sales_prev']) f: terms.business[f] ?? '',
      } {
    final open = [for (final k in terms.kinds) if (k.open) k];
    if (open.length == 1) kind = open.first;
  }

  final StaffLoanTerms terms;
  final Map<String, TextEditingController> _text;
  final Map<String, String> _choice;
  StaffLoanKind? kind;
  String? method;

  bool get isBusiness => kind?.purpose == LoanPurpose.business;

  Map<String, String> get values => {for (final e in _text.entries) e.key: e.value.text.trim(), ..._choice};

  Map<String, String> validate() => validateStaffLoan(purpose: kind?.purpose ?? '', fields: values, method: method);

  /// Only what applies: no bank details with Mobile Money, no business with a salary loan.
  Map<String, String> payload() {
    final v = values;
    return {
      'loan_purpose': kind?.purpose ?? '',
      'loan_method': method ?? '',
      for (final f in method == payoutBank ? const ['bank_name', 'bank_account'] : const ['phone']) f: v[f] ?? '',
      if (isBusiness)
        for (final f in staffBusinessFields) f: v[f] ?? '',
    };
  }

  void dispose() {
    for (final c in _text.values) {
      c.dispose();
    }
  }
}

/// Salary loan or business loan. A kind they already have cannot be chosen.
class StaffLoanKindField extends StatelessWidget {
  const StaffLoanKindField({super.key, required this.form, required this.enabled, required this.onChanged});
  final StaffLoanForm form;
  final bool enabled;
  final ValueChanged<StaffLoanKind> onChanged;

  String _hint(StaffLoanKind k) {
    if (!k.open) return t('You already have one. Clear it before you apply again.');
    if (k.purpose == LoanPurpose.business) {
      return k.limit > 0
          ? t('For your own business. Up to about {amount}, from the sales you gave last time.', {'amount': ugx(k.limit)})
          : t('For your own business. How much you can borrow depends on its sales.');
    }
    return k.limit > 0
        ? t('Repaid from your salary. Up to {amount}.', {'amount': ugx(k.limit)})
        : t('Your limit is not set yet. Please contact the Nsimbi office.');
  }

  @override
  Widget build(BuildContext context) => SpokenTap(
    prompt: 'loan_kind',
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(t('What kind of loan?'), style: const TextStyle(fontWeight: FontWeight.w600)),
        const SizedBox(height: 6),
        RadioGroup<String>(
          groupValue: form.kind?.purpose,
          onChanged: (p) {
            if (enabled && p != null) onChanged(form.terms.kinds.firstWhere((k) => k.purpose == p));
          },
          child: Column(
            children: [
              for (final k in form.terms.kinds)
                Card(
                  margin: const EdgeInsets.only(bottom: 10),
                  child: RadioListTile<String>(
                    key: Key('kind-${k.purpose}'),
                    value: k.purpose,
                    enabled: enabled && k.open,
                    title: Text(LoanPurpose.label(k.purpose), style: const TextStyle(fontWeight: FontWeight.w600)),
                    subtitle: Text(_hint(k)),
                  ),
                ),
            ],
          ),
        ),
      ],
    ),
  );
}

/// One text box or list of the staff part of the form.
class _StaffField extends StatelessWidget {
  const _StaffField({
    required this.form,
    required this.field,
    required this.label,
    required this.prompt,
    required this.enabled,
    required this.errors,
    required this.onChanged,
    this.items,
    this.keyboard,
  });
  final StaffLoanForm form;
  final String field;
  final String label;
  final String prompt;
  final bool enabled;
  final Map<String, String> errors;
  final ValueChanged<String> onChanged;

  /// Choices for a list; null for a text box.
  final List<String>? items;
  final TextInputType? keyboard;

  @override
  Widget build(BuildContext context) {
    final decoration = InputDecoration(labelText: label, errorText: errors[field], errorMaxLines: 2);
    final choices = items;
    if (choices == null) {
      return Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: SpokenField(
          prompt: prompt,
          child: TextField(
            key: Key('apply-$field'),
            controller: form._text[field],
            enabled: enabled,
            keyboardType: keyboard,
            textCapitalization: keyboard == null ? TextCapitalization.words : TextCapitalization.none,
            decoration: decoration,
            onChanged: (_) => onChanged(field),
          ),
        ),
      );
    }
    final now = form._choice[field] ?? '';
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: SpokenTap(
        prompt: prompt,
        child: DropdownButtonFormField<String>(
          key: Key('apply-$field'),
          initialValue: now.isEmpty ? null : now,
          isExpanded: true,
          decoration: decoration,
          items: [
            // A saved answer that is no longer on the list still shows.
            for (final i in {...choices, if (now.isNotEmpty) now}) DropdownMenuItem(value: i, child: Text(i, overflow: TextOverflow.ellipsis)),
          ],
          onChanged: !enabled
              ? null
              : (v) {
                  if (v != null) form._choice[field] = v;
                  onChanged(field);
                },
        ),
      ),
    );
  }
}

/// The business behind a business loan. The limit comes from its sales.
class StaffBusinessSection extends StatelessWidget {
  const StaffBusinessSection({super.key, required this.form, required this.enabled, required this.errors, required this.onChanged});
  final StaffLoanForm form;
  final bool enabled;
  final Map<String, String> errors;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) {
    Widget field(String name, String label, String prompt, [List<String>? items]) => _StaffField(
      form: form,
      field: name,
      label: label,
      prompt: prompt,
      enabled: enabled,
      errors: errors,
      onChanged: onChanged,
      items: items,
    );
    final terms = form.terms;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SectionTitle('Your business'),
        field('business_name', t('Business name'), 'business_name'),
        field('business_type', t('Type of business'), 'business_type', terms.businessTypes),
        field('business_location', t('Business location'), 'location'),
        field('business_period', t('Time in business'), 'business_period', terms.businessPeriods),
        field('business_sales_last', t('Sales last week (UGX)'), 'amount_last', terms.businessSales),
        field('business_sales_prev', t('Sales two weeks ago (UGX)'), 'sales_two_weeks', terms.businessSales),
        Text(
          t('How much you can borrow is worked out from these sales when you send the application.'),
          style: const TextStyle(color: Brand.muted, fontSize: 13),
        ),
      ],
    );
  }
}

/// Where to send the money: Mobile Money or a bank account.
class StaffPayoutSection extends StatelessWidget {
  const StaffPayoutSection({
    super.key,
    required this.form,
    required this.enabled,
    required this.errors,
    required this.onMethod,
    required this.onChanged,
  });
  final StaffLoanForm form;
  final bool enabled;
  final Map<String, String> errors;
  final ValueChanged<String> onMethod;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) {
    final error = errors['loan_method'];
    Widget field(String name, String label, String prompt, [TextInputType? keyboard]) => _StaffField(
      form: form,
      field: name,
      label: label,
      prompt: prompt,
      enabled: enabled,
      errors: errors,
      onChanged: onChanged,
      keyboard: keyboard,
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SectionTitle('Receiving the money'),
        SpokenTap(
          prompt: 'loan_payout',
          child: RadioGroup<String>(
            groupValue: form.method,
            onChanged: (v) {
              if (enabled && v != null) onMethod(v);
            },
            child: Column(
              children: [
                RadioListTile<String>(
                  key: const Key('payout-mobile'),
                  value: payoutMobileMoney,
                  enabled: enabled,
                  contentPadding: EdgeInsets.zero,
                  title: Text(t('Mobile Money')),
                ),
                RadioListTile<String>(
                  key: const Key('payout-bank'),
                  value: payoutBank,
                  enabled: enabled,
                  contentPadding: EdgeInsets.zero,
                  title: Text(t('Bank transfer')),
                ),
              ],
            ),
          ),
        ),
        if (error != null) Text(error, style: const TextStyle(color: Brand.error, fontSize: 13)),
        const SizedBox(height: 8),
        if (form.method == payoutMobileMoney) field('phone', t('Mobile Money number'), 'payout_phone', TextInputType.phone),
        if (form.method == payoutBank) ...[
          field('bank_name', t('Bank name'), 'bank_name'),
          field('bank_account', t('Account number'), 'bank_account', TextInputType.number),
        ],
      ],
    );
  }
}
