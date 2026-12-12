import 'package:flutter/material.dart';

import '../audio/speaker_button.dart';
import '../api/api_client.dart';
import '../l10n/l10n.dart';
import '../services.dart';
import '../theme.dart';
import '../ui/common.dart';
import 'models.dart';

/// The client's details. Contact details can be changed here; the name, NIN
/// and business details are changed by the Nsimbi office, because the loan
/// limit is worked out from them.
class ProfileScreen extends StatefulWidget {
  const ProfileScreen({super.key, required this.client});

  /// get_client data.
  final Map<String, dynamic> client;

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  late final Map<String, TextEditingController> _c = {
    for (final f in contactFields) f: TextEditingController(text: asString(widget.client[f])),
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

  Map<String, String> get _values => {for (final e in _c.entries) e.key: e.value.text.trim()};

  Future<void> _save() async {
    final values = _values;
    final errors = validateContact(values);
    setState(() {
      _errors = errors;
      _formError = errors.isEmpty ? null : t('Please check the highlighted fields.');
    });
    if (errors.isNotEmpty) return;

    setState(() => _saving = true);
    try {
      await ServicesScope.of(context).client.updateContact(values);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(t('Your details are saved.'))));
      Navigator.of(context).pop(true);
    } on ApiException catch (e) {
      if (!mounted) return;
      if (e.statusCode == 400 && e.message.toLowerCase().contains('invalid action')) {
        // The server has not been updated with this action yet.
        setState(() => _formError = t('Changing your details in the app is not available yet. Please contact the Nsimbi office.'));
        return;
      }
      setState(() {
        _errors = e.fieldErrors;
        _formError = describeError(context, e);
      });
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
      key: Key('profile-$key'),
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
        Expanded(
          child: Text(label, style: const TextStyle(color: Brand.muted)),
        ),
        Flexible(
          child: Text(
            value.isEmpty ? '–' : value,
            textAlign: TextAlign.end,
            style: const TextStyle(fontWeight: FontWeight.w600),
          ),
        ),
      ],
    ),
  );

  @override
  Widget build(BuildContext context) {
    final c = widget.client;
    final name = '${asString(c['fname'])} ${asString(c['lname'])}'.trim();
    return Scaffold(
      appBar: AppBar(title: Text(t('My details')), actions: const [SpeakerButton(intro: 'profile_edit')]),
      body: ListView(
        key: const Key('profile-list'),
        padding: const EdgeInsets.all(20),
        children: [
          if (_formError != null) ...[MessageBox(text: _formError!), const SizedBox(height: 12)],
          const SectionTitle('CONTACT'),
          _field('phone', t('Phone number'), keyboard: TextInputType.phone, helper: t('You can also sign in with this number')),
          _field('email', t('Email (optional)'), keyboard: TextInputType.emailAddress),
          _field('district', t('District')),
          _field('location', t('Location / village')),
          const SectionTitle('NEXT OF KIN'),
          _field('nok_name', t('Name')),
          _field('nok_tel', t('Phone number'), keyboard: TextInputType.phone),
          _field('nok_rel', t('Relationship, e.g. sister')),
          const SizedBox(height: 8),
          FilledButton(
            key: const Key('profile-save'),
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
                  _fixed(t('Name'), name),
                  _fixed('NIN', asString(c['nin'])),
                  _fixed(t('Business'), asString(c['business_name'])),
                  _fixed(t('Business type'), asString(c['business_type'])),
                ],
              ),
            ),
          ),
          Padding(
            padding: EdgeInsets.only(top: 6),
            child: Text(t('To change these, contact your loan officer or the Nsimbi office.'), style: TextStyle(color: Brand.muted)),
          ),
        ],
      ),
    );
  }
}
