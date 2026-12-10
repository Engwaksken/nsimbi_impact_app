import 'package:flutter/material.dart';

import '../l10n/l10n.dart';
import 'language_menu.dart';

import '../api/api_client.dart';
import '../services.dart';
import '../theme.dart';
import 'common.dart';

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _form = GlobalKey<FormState>();
  final _login = TextEditingController();
  final _password = TextEditingController();
  bool _busy = false;
  bool _hidePassword = true;
  String? _error;

  @override
  void dispose() {
    _login.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_busy || !_form.currentState!.validate()) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await ServicesScope.of(context).auth.signIn(_login.text, _password.text);
    } on NetworkException catch (e) {
      setState(() => _error = e.message);
    } on ApiException catch (e) {
      setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final notice = ServicesScope.of(context).auth.notice;
    return Scaffold(
      backgroundColor: Colors.white,
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: Form(
                key: _form,
                child: AutofillGroup(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const Align(
                        alignment: Alignment.centerRight,
                        child: LanguageMenu(color: Brand.blue),
                      ),
                      Image.asset('assets/images/logo.png', height: 64, semanticLabel: 'Nsimbi'),
                      const SizedBox(height: 8),
                      Text(
                        t('Empowering Women in Business'),
                        textAlign: TextAlign.center,
                        style: TextStyle(color: Brand.muted),
                      ),
                      const SizedBox(height: 32),
                      if (notice != null && _error == null) ...[
                        MessageBox(text: notice, kind: MessageKind.info),
                        const SizedBox(height: 16),
                      ],
                      if (_error != null) ...[MessageBox(text: _error!), const SizedBox(height: 16)],
                      TextFormField(
                        key: const Key('login-field'),
                        controller: _login,
                        decoration: InputDecoration(labelText: t('Email, phone number or username')),
                        keyboardType: TextInputType.emailAddress,
                        textInputAction: TextInputAction.next,
                        autofillHints: const [AutofillHints.username],
                        validator: (v) => (v ?? '').trim().isEmpty ? t('Enter your email, phone number or username') : null,
                      ),
                      const SizedBox(height: 14),
                      TextFormField(
                        key: const Key('password-field'),
                        controller: _password,
                        obscureText: _hidePassword,
                        decoration: InputDecoration(
                          labelText: t('Password'),
                          suffixIcon: IconButton(
                            tooltip: _hidePassword ? t('Show password') : t('Hide password'),
                            icon: Icon(_hidePassword ? Icons.visibility : Icons.visibility_off),
                            onPressed: () => setState(() => _hidePassword = !_hidePassword),
                          ),
                        ),
                        textInputAction: TextInputAction.done,
                        autofillHints: const [AutofillHints.password],
                        onFieldSubmitted: (_) => _submit(),
                        validator: (v) => (v ?? '').trim().isEmpty ? t('Enter your password') : null,
                      ),
                      const SizedBox(height: 24),
                      FilledButton(
                        key: const Key('sign-in'),
                        onPressed: _busy ? null : _submit,
                        child: _busy
                            ? const SizedBox(height: 22, width: 22, child: CircularProgressIndicator(strokeWidth: 2.5, color: Colors.white))
                            : Text(t('Sign in')),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
