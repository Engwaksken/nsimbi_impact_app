import 'package:flutter/material.dart';

import '../audio/speaker_button.dart';
import '../api/api_client.dart';
import '../l10n/l10n.dart';
import '../services.dart';
import '../theme.dart';
import 'common.dart';

/// PASSWORD_MIN_LENGTH on the server; at most 72 (bcrypt).
const passwordMinLength = 8;
const passwordMaxLength = 72;

/// Checks the server makes too, so most mistakes show at once.
Map<String, String> validatePasswordChange(
  String current,
  String next,
  String confirm,
) {
  final errors = <String, String>{};
  if (current.isEmpty) {
    errors['current_password'] = t('Enter your current password.');
  }
  if (next.length < passwordMinLength) {
    errors['new_password'] = t(
      'The new password needs at least {count} characters.',
      {'count': '$passwordMinLength'},
    );
  } else if (next.length > passwordMaxLength) {
    errors['new_password'] = t(
      'The new password is too long (at most {count} characters).',
      {'count': '$passwordMaxLength'},
    );
  } else if (next == current) {
    errors['new_password'] = t(
      'The new password must be different from the current one.',
    );
  } else if (next != confirm) {
    errors['confirm_password'] = t('The two new passwords are not the same.');
  }
  return errors;
}

/// App-bar button that opens [ChangePasswordScreen].
class ChangePasswordButton extends StatelessWidget {
  const ChangePasswordButton({super.key, this.color});
  final Color? color;

  @override
  Widget build(BuildContext context) => IconButton(
    key: const Key('change-password'),
    tooltip: t('Change password'),
    icon: Icon(Icons.lock_reset, color: color),
    onPressed: () => Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (_) => const ChangePasswordScreen()),
    ),
  );
}

/// Changes the signed-in account's own password (change_password). The server
/// checks the current password and limits wrong guesses.
class ChangePasswordScreen extends StatefulWidget {
  const ChangePasswordScreen({super.key});

  @override
  State<ChangePasswordScreen> createState() => _ChangePasswordScreenState();
}

class _ChangePasswordScreenState extends State<ChangePasswordScreen> {
  final _current = TextEditingController();
  final _next = TextEditingController();
  final _confirm = TextEditingController();
  bool _show = false;
  bool _saving = false;
  Map<String, String> _errors = {};
  String? _formError;

  @override
  void dispose() {
    _current.dispose();
    _next.dispose();
    _confirm.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final errors = validatePasswordChange(
      _current.text,
      _next.text,
      _confirm.text,
    );
    setState(() {
      _errors = errors;
      _formError = errors.isEmpty
          ? null
          : t('Please check the highlighted fields.');
    });
    if (errors.isNotEmpty) return;

    setState(() => _saving = true);
    try {
      await ServicesScope.of(context).api.call('change_password', {
        'current_password': _current.text,
        'new_password': _next.text,
        'confirm_password': _confirm.text,
      });
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            t(
              'Your password was changed. Use the new one next time you sign in.',
            ),
          ),
        ),
      );
      Navigator.of(context).pop();
    } on ApiException catch (e) {
      if (!mounted) return;
      if (e.statusCode == 400 &&
          e.message.toLowerCase().contains('invalid action')) {
        // The server has not been updated with this action yet.
        setState(
          () => _formError = t(
            'Changing your password in the app is not available yet. Please use the Nsimbi website.',
          ),
        );
        return;
      }
      setState(() {
        _errors = e.fieldErrors;
        // A wrong current password is answered on the field, not by signing out.
        _formError = e.isValidation || e.statusCode == 429
            ? e.message
            : describeError(context, e);
      });
    } on NetworkException catch (e) {
      // Changing a password twice is harmless, but the person must know which one works.
      if (mounted) {
        setState(
          () => _formError =
              '${e.message} ${t('Your password may or may not have been changed. If your old password stops working, use the new one.')}',
        );
      }
    } catch (e) {
      if (mounted) setState(() => _formError = describeError(context, e));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Widget _field(
    String key,
    TextEditingController c,
    String label, {
    String? helper,
    String autofill = AutofillHints.newPassword,
  }) => Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: TextField(
      key: Key('password-$key'),
      controller: c,
      enabled: !_saving,
      obscureText: !_show,
      autocorrect: false,
      enableSuggestions: false,
      autofillHints: [autofill],
      decoration: InputDecoration(
        labelText: label,
        helperText: helper,
        errorText: _errors[key],
      ),
      onChanged: (_) => setState(() => _errors.remove(key)),
    ),
  );

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(t('Change password')), actions: const [SpeakerButton(intro: 'change_password')]),
      body: AutofillGroup(
        child: ListView(
          padding: const EdgeInsets.all(20),
          children: [
            if (_formError != null) ...[
              MessageBox(text: _formError!),
              const SizedBox(height: 12),
            ],
            _field(
              'current_password',
              _current,
              t('Current password'),
              autofill: AutofillHints.password,
            ),
            _field(
              'new_password',
              _next,
              t('New password'),
              helper: t(
                'At least {count} characters. Use one you do not use anywhere else.',
                {'count': '$passwordMinLength'},
              ),
            ),
            _field(
              'confirm_password',
              _confirm,
              t('Type the new password again'),
            ),
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                key: const Key('password-show'),
                onPressed: () => setState(() => _show = !_show),
                icon: Icon(
                  _show
                      ? Icons.visibility_off_outlined
                      : Icons.visibility_outlined,
                ),
                label: Text(_show ? t('Hide password') : t('Show password')),
              ),
            ),
            const SizedBox(height: 12),
            FilledButton(
              key: const Key('password-save'),
              onPressed: _saving ? null : _save,
              child: _saving
                  ? const SizedBox(
                      height: 22,
                      width: 22,
                      child: CircularProgressIndicator(
                        strokeWidth: 2.5,
                        color: Colors.white,
                      ),
                    )
                  : Text(t('Change password')),
            ),
            const SizedBox(height: 12),
            Text(
              t(
                'You stay signed in on this phone. Use the new password next time you sign in, here and on the website.',
              ),
              style: const TextStyle(color: Brand.muted),
            ),
          ],
        ),
      ),
    );
  }
}
