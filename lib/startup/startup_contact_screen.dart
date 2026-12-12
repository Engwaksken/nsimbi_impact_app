import 'package:flutter/material.dart';

import '../audio/speaker_button.dart';
import '../api/api_client.dart';
import '../l10n/l10n.dart';
import '../services.dart';
import '../theme.dart';
import '../ui/common.dart';
import '../ui/district_field.dart';
import 'models.dart';

/// The startup's contact details. The company name, founder and bank details
/// are kept by the Nsimbi team, as on the website.
class StartupContactScreen extends StatefulWidget {
  const StartupContactScreen({super.key, required this.data});
  final StartupData data;

  @override
  State<StartupContactScreen> createState() => _StartupContactScreenState();
}

class _StartupContactScreenState extends State<StartupContactScreen> {
  late final Map<String, TextEditingController> _c = {
    for (final f in startupContactFields) f: TextEditingController(text: asString(widget.data.profile[f])),
  };
  Map<String, String> _errors = {};
  String? _formError;
  bool _saving = false;

  @override
  void dispose() {
    for (final c in _c.values) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _save() async {
    final values = {for (final e in _c.entries) e.key: e.value.text.trim()};
    final errors = validateStartupContact(values, widget.data.districts);
    setState(() {
      _errors = errors;
      _formError = errors.isEmpty ? null : t('Please check the highlighted fields.');
    });
    if (errors.isNotEmpty) return;

    setState(() => _saving = true);
    try {
      await ServicesScope.of(context).startup.updateContact(values);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(t('Your details are saved.'))));
      Navigator.of(context).pop(true);
    } on ApiException catch (e) {
      if (mounted) {
        setState(() {
          _errors = e.fieldErrors;
          _formError = describeError(context, e);
        });
      }
    } on NetworkException catch (e) {
      if (mounted) setState(() => _formError = '${e.message} ${t('Your details are not saved yet.')}');
    } catch (e) {
      if (mounted) setState(() => _formError = describeError(context, e));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Widget _field(String key, String label, {TextInputType? keyboard, String? helper}) => Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: TextField(
      key: Key('startup-contact-$key'),
      controller: _c[key],
      enabled: !_saving,
      keyboardType: keyboard,
      textCapitalization: keyboard == null ? TextCapitalization.words : TextCapitalization.none,
      decoration: InputDecoration(labelText: label, helperText: helper, errorText: _errors[key]),
      onChanged: (_) => setState(() => _errors.remove(key)),
    ),
  );

  Widget _fixed(String label, String value) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 4),
    child: Row(
      children: [
        Expanded(child: Text(label, style: const TextStyle(color: Brand.muted))),
        Flexible(
          child: Text(value.isEmpty ? '–' : value, textAlign: TextAlign.end, style: const TextStyle(fontWeight: FontWeight.w600)),
        ),
      ],
    ),
  );

  @override
  Widget build(BuildContext context) {
    final p = widget.data.profile;
    return Scaffold(
      appBar: AppBar(title: Text(t('My details')), actions: const [SpeakerButton(intro: 'startup_contact')]),
      body: ListView(
        key: const Key('startup-contact-list'),
        padding: const EdgeInsets.all(20),
        children: [
          if (_formError != null) ...[MessageBox(text: _formError!), const SizedBox(height: 12)],
          const SectionTitle('CONTACT'),
          _field('phone', t('Phone number'), keyboard: TextInputType.phone),
          _field('email', t('Email'), keyboard: TextInputType.emailAddress, helper: t('You also sign in with this email')),
          _field('company_location', t('Where the business is located')),
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: DistrictField(
              controller: _c['district']!,
              districts: widget.data.districts,
              fieldKey: const Key('startup-contact-district'),
              enabled: !_saving,
              errorText: _errors['district'],
              onChanged: () => setState(() => _errors.remove('district')),
            ),
          ),
          const SizedBox(height: 8),
          FilledButton(
            key: const Key('startup-contact-save'),
            onPressed: _saving ? null : _save,
            child: _saving
                ? const SizedBox(height: 22, width: 22, child: CircularProgressIndicator(strokeWidth: 2.5, color: Colors.white))
                : Text(t('Save')),
          ),
          const SectionTitle('KEPT BY THE NSIMBI OFFICE'),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                children: [
                  _fixed(t('Startup'), asString(p['company_name'])),
                  _fixed(t('Founder / CEO'), asString(p['ceo_name'])),
                ],
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Text(t('To change these or your bank details, contact the Nsimbi office.'), style: const TextStyle(color: Brand.muted)),
          ),
        ],
      ),
    );
  }
}
