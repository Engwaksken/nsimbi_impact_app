import 'package:flutter/material.dart';

import '../audio/speaker_button.dart';
import '../l10n/l10n.dart';
import '../theme.dart';

/// "Do you have any other loans right now?" with Yes / No, and a box for the
/// details when the answer is Yes. Used on the client and startup
/// applications; check it with validateOtherLoans().
class OtherLoansField extends StatelessWidget {
  const OtherLoansField({
    super.key,
    required this.value,
    required this.details,
    required this.onChanged,
    required this.enabled,
    this.errors = const {},
    this.keyPrefix = '',
  });

  /// 'yes', 'no' or null (not answered yet).
  final String? value;
  final TextEditingController details;
  final ValueChanged<String> onChanged;
  final bool enabled;

  /// Errors keyed 'has_existing_loans' and 'existing_loans_details'.
  final Map<String, String> errors;
  final String keyPrefix;

  @override
  Widget build(BuildContext context) {
    final error = errors['has_existing_loans'];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SpokenTap(
          prompt: 'has_existing_loans',
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(t('Do you have any other loans right now?'), style: const TextStyle(fontWeight: FontWeight.w600)),
              const SizedBox(height: 2),
              Text(
                t('Include banks, SACCOs, VSLA groups, mobile money loans and money lenders.'),
                style: const TextStyle(color: Brand.muted, fontSize: 13),
              ),
              RadioGroup<String>(
                groupValue: value,
                onChanged: (v) {
                  if (enabled && v != null) onChanged(v);
                },
                child: Row(
                  children: [
                    Expanded(
                      child: RadioListTile<String>(
                        key: Key('${keyPrefix}other-loans-no'),
                        value: 'no',
                        enabled: enabled,
                        contentPadding: EdgeInsets.zero,
                        title: Text(t('No')),
                      ),
                    ),
                    Expanded(
                      child: RadioListTile<String>(
                        key: Key('${keyPrefix}other-loans-yes'),
                        value: 'yes',
                        enabled: enabled,
                        contentPadding: EdgeInsets.zero,
                        title: Text(t('Yes')),
                      ),
                    ),
                  ],
                ),
              ),
              if (error != null) Text(error, style: TextStyle(color: Theme.of(context).colorScheme.error, fontSize: 12)),
            ],
          ),
        ),
        if (value == 'yes') ...[
          const SizedBox(height: 8),
          SpokenField(
            prompt: 'existing_loans_details',
            child: TextField(
              key: Key('${keyPrefix}other-loans-details'),
              controller: details,
              enabled: enabled,
              maxLength: 1000,
              minLines: 2,
              maxLines: 5,
              textCapitalization: TextCapitalization.sentences,
              decoration: InputDecoration(
                labelText: t('About your other loans'),
                hintText: t('e.g. Centenary Bank, UGX 2,000,000 left, paying UGX 250,000 a month'),
                helperText: t('Who you owe, how much is left to pay and what you pay each month.'),
                helperMaxLines: 3,
                errorText: errors['existing_loans_details'],
              ),
            ),
          ),
        ],
      ],
    );
  }
}
