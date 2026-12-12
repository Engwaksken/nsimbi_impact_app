import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../audio/speaker_button.dart';
import '../api/api_client.dart';
import '../client/pay_screen.dart' show DoneScreen;
import '../client/photo_field.dart';
import '../client/photo_source.dart';
import '../l10n/l10n.dart';
import '../services.dart';
import '../startup/models.dart';
import '../theme.dart';
import '../ui/common.dart';
import '../ui/district_field.dart';

/// Registers a startup for the ESO, as esos/add-startup.php. The startup and
/// the founder's sign-in are created waiting for the team's approval.
class AddStartupScreen extends StatefulWidget {
  const AddStartupScreen({super.key, required this.data});
  final EsoData data;

  @override
  State<AddStartupScreen> createState() => _AddStartupScreenState();
}

class _AddStartupScreenState extends State<AddStartupScreen> {
  final Map<String, TextEditingController> _c = {for (final f in esoStartupFields) f: TextEditingController()};
  final Map<String, PickedPhoto> _docs = {};
  final _list = ScrollController();
  Map<String, String> _errors = {};
  String? _formError;
  bool _uncertain = false;
  bool _sending = false;
  bool _showPassword = false;

  @override
  void dispose() {
    for (final c in _c.values) {
      c.dispose();
    }
    _list.dispose();
    super.dispose();
  }

  Map<String, String> get _values => {
    for (final e in _c.entries) e.key: e.key.startsWith('password') ? e.value.text : e.value.text.trim(),
  };

  void _toTop() {
    if (_list.hasClients) _list.animateTo(0, duration: const Duration(milliseconds: 300), curve: Curves.easeOut);
  }

  Future<void> _send() async {
    final values = _values;
    values['ceo_nin'] = values['ceo_nin']!.toUpperCase().replaceAll(' ', '');
    final errors = validateEsoStartup(values, passwordMin: widget.data.passwordMinLength, districts: widget.data.districts);
    for (final d in widget.data.documentTypes) {
      if (d.required && !_docs.containsKey(d.code)) errors['doc_${d.code}'] = t('Attach this document.');
    }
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
      final message = await ServicesScope.of(context).eso.addStartup(values, _docs);
      if (!mounted) return;
      await Navigator.of(context).pushReplacement(
        MaterialPageRoute<bool>(
          builder: (_) => DoneScreen(
            title: t('Startup registered'),
            message: message.isNotEmpty ? message : t('Our team will review it. The founder can sign in once it is approved.'),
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
      // The registration may have reached the server before the line dropped.
      if (mounted) {
        setState(() {
          _formError =
              '${e.message} ${t('The startup may or may not have been registered. Go back and pull down to refresh the list: if it is there, do not send it again.')}';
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

  Widget _field(
    String key,
    String label, {
    TextInputType? keyboard,
    String? hint,
    String? helper,
    bool caps = true,
    bool upper = false,
    int maxLines = 1,
    bool secret = false,
    List<TextInputFormatter>? formatters,
  }) => Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: TextField(
      key: Key('eso-form-$key'),
      controller: _c[key],
      enabled: !_sending,
      keyboardType: keyboard,
      obscureText: secret && !_showPassword,
      autocorrect: !secret,
      enableSuggestions: !secret,
      minLines: maxLines > 1 ? 2 : 1,
      maxLines: secret ? 1 : maxLines,
      inputFormatters: formatters,
      textCapitalization: upper
          ? TextCapitalization.characters
          : (caps && keyboard == null && !secret ? TextCapitalization.words : TextCapitalization.none),
      decoration: InputDecoration(labelText: label, hintText: hint, helperText: helper, errorText: _errors[key], helperMaxLines: 3),
      onChanged: (_) => setState(() => _errors.remove(key)),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final digits = [FilteringTextInputFormatter.digitsOnly];
    return Scaffold(
      appBar: AppBar(title: Text(t('Register a startup')), actions: const [SpeakerButton(intro: 'eso_add')]),
      body: ListView(
        key: const Key('eso-form-list'),
        controller: _list,
        padding: const EdgeInsets.all(20),
        children: [
          Text(
            t('Enter the details of a business you support. We review each startup; once approved, the founder signs in with the username and password below to apply for financing.'),
          ),
          const SizedBox(height: 12),
          if (_formError != null) ...[
            MessageBox(text: _formError!, kind: _uncertain ? MessageKind.warning : MessageKind.error),
            if (_errors['form'] != null && _errors['form'] != _formError) ...[const SizedBox(height: 6), MessageBox(text: _errors['form']!)],
            const SizedBox(height: 12),
          ],
          const SectionTitle('THE BUSINESS'),
          _field('company_name', t('Company / business name'), hint: t('e.g. Kawa Agro Ltd')),
          _field('sector', t('Sector / what you sell'), hint: t('e.g. Agro-processing'), caps: false),
          _field('company_location', t('Where the business is located'), hint: t('Town, street or market')),
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: DistrictField(
              controller: _c['district']!,
              districts: widget.data.districts,
              fieldKey: const Key('eso-form-district'),
              enabled: !_sending,
              errorText: _errors['district'],
              onChanged: () => setState(() => _errors.remove('district')),
            ),
          ),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(child: _field('year_started', t('Year started'), keyboard: TextInputType.number, hint: t('e.g. 2021'), formatters: digits)),
              const SizedBox(width: 12),
              Expanded(child: _field('employees', t('Number of employees'), keyboard: TextInputType.number, hint: t('e.g. 5'), formatters: digits)),
            ],
          ),
          _field('registration_number', t('Registration number (optional)'), keyboard: TextInputType.visiblePassword, upper: true),
          _field('tin', t('URA TIN (optional)'), keyboard: TextInputType.number, hint: t('e.g. 1000123456'), formatters: digits),
          _field(
            'description',
            t('What does the business do, and what would financing help it achieve?'),
            hint: t('What it makes or sells, who buys from it, and what the financing will help it do'),
            caps: false,
            maxLines: 5,
          ),
          const SectionTitle('FOUNDER / CEO'),
          _field('ceo_name', t('Full name'), hint: t('e.g. Grace Namuli')),
          _field('phone', t('Phone'), keyboard: TextInputType.phone, hint: t('e.g. 0772 123456')),
          _field('email', t('Email'), keyboard: TextInputType.emailAddress, hint: t('e.g. name@company.com')),
          _field('ceo_nin', t('Founder / CEO NIN'), keyboard: TextInputType.visiblePassword, upper: true, hint: t('e.g. CF90012345678A')),
          const SectionTitle('BANK ACCOUNT (OPTIONAL)'),
          _field('bank_name', t('Bank'), hint: t('e.g. Stanbic Bank')),
          _field('bank_branch', t('Branch'), hint: t('e.g. Kampala Road')),
          _field('account_name', t('Account name'), hint: t('Name on the account')),
          _field('account_number', t('Account number'), keyboard: TextInputType.number, formatters: digits),
          const SectionTitle('SIGN-IN FOR THE FOUNDER'),
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: Text(
              t("Create the founder's sign-in details and share them with the founder. They can change the password after signing in."),
              style: const TextStyle(color: Brand.muted),
            ),
          ),
          _field('username', t('Username'), keyboard: TextInputType.visiblePassword, caps: false, hint: t('e.g. kawaagro')),
          _field(
            'password',
            t('Password'),
            secret: true,
            keyboard: TextInputType.visiblePassword,
            hint: t('At least {count} characters', {'count': '${widget.data.passwordMinLength}'}),
          ),
          _field('password_confirm', t('Confirm password'), secret: true, keyboard: TextInputType.visiblePassword),
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              key: const Key('eso-form-show-password'),
              onPressed: () => setState(() => _showPassword = !_showPassword),
              icon: Icon(_showPassword ? Icons.visibility_off_outlined : Icons.visibility_outlined),
              label: Text(_showPassword ? t('Hide password') : t('Show password')),
            ),
          ),
          const SectionTitle('DOCUMENTS'),
          for (final d in widget.data.documentTypes) ...[
            PhotoField(
              keyPrefix: 'doc-${d.code}-',
              label: d.required ? '${d.label} *' : d.label,
              hint: d.hintText,
              photo: _docs[d.code],
              enabled: !_sending,
              errorText: _errors['doc_${d.code}'],
              onChanged: (p) => setState(() {
                if (p == null) {
                  _docs.remove(d.code);
                } else {
                  _docs[d.code] = p;
                }
                _errors.remove('doc_${d.code}');
              }),
            ),
            const SizedBox(height: 16),
          ],
          FilledButton(
            key: const Key('eso-form-send'),
            onPressed: _sending ? null : _send,
            child: _sending
                ? const SizedBox(height: 22, width: 22, child: CircularProgressIndicator(strokeWidth: 2.5, color: Colors.white))
                : Text(t('Register startup')),
          ),
        ],
      ),
    );
  }
}
