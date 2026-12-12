import 'package:flutter/material.dart';

import '../api/api_client.dart';
import '../audio/speaker_button.dart';
import '../l10n/l10n.dart';
import '../services.dart';
import '../theme.dart';
import 'brand.dart';
import 'common.dart';
import '../register/consent_screen.dart';

/// Sign-in, laid out like the existing app's activity_login: a blue header
/// with the language choice, and the sign-in card overlapping it.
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

  /// Sign-up; a new account's username is put in the sign-in box.
  Future<void> _signUp() async {
    final username = await Navigator.of(context).push<String>(MaterialPageRoute(builder: (_) => const ConsentScreen()));
    if (username != null && mounted) {
      setState(() {
        _login.text = username;
        _error = null;
      });
    }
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
    final services = ServicesScope.of(context);
    final notice = services.auth.notice;
    final language = services.language;
    return Scaffold(
      body: SingleChildScrollView(
        padding: const EdgeInsets.only(bottom: 24),
        child: Column(
          children: [
            BrandHeader(
              padding: const EdgeInsets.fromLTRB(20, 32, 20, 56),
              child: Column(
                children: [
                  BrandEyebrow(t('Select your language')),
                  const SizedBox(height: 12),
                  // The language pill (bg_language_pill) with three choices.
                  Container(
                    key: const Key('language-menu'),
                    padding: const EdgeInsets.fromLTRB(4, 2, 10, 2),
                    decoration: BoxDecoration(
                      color: const Color(0x1FFFFFFF),
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Wrap(
                      alignment: WrapAlignment.center,
                      children: [
                        for (final l in AppLanguage.values)
                          InkWell(
                            key: Key('language-${l.name}'),
                            borderRadius: BorderRadius.circular(999),
                            onTap: () => language.choose(l),
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 4,
                                vertical: 6,
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(
                                    l == language.language
                                        ? Icons.radio_button_checked
                                        : Icons.radio_button_unchecked,
                                    size: 20,
                                    color: l == language.language
                                        ? Brand.green
                                        : Brand.onBlueMuted,
                                  ),
                                  const SizedBox(width: 4),
                                  Text(
                                    l.nativeName,
                                    style: const TextStyle(
                                      color: Colors.white,
                                      fontSize: 14,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),
                  Text(
                    t('Empowering Women in Business'),
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      color: Brand.onBlueMuted,
                      fontSize: 13,
                    ),
                  ),
                  const SizedBox(height: 12),
                  const SpeakerButton.fab(intro: 'login'),
                  const SizedBox(height: 4),
                  Text(
                    t('Click on the above Icon to Listen'),
                    textAlign: TextAlign.center,
                    style: const TextStyle(color: Brand.onBlueMuted, fontSize: 12),
                  ),
                ],
              ),
            ),
            Transform.translate(
              offset: const Offset(0, -32),
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 460),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 20),
                    child: HeroCard(
                      padding: const EdgeInsets.all(24),
                      child: Form(
                        key: _form,
                        child: AutofillGroup(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Text(
                                t('Login to your Account'),
                                style: const TextStyle(
                                  fontSize: 22,
                                  fontWeight: FontWeight.w700,
                                  color: Brand.ink,
                                ),
                              ),
                              const SizedBox(height: 22),
                              if (notice != null && _error == null) ...[
                                MessageBox(
                                  text: notice,
                                  kind: MessageKind.info,
                                ),
                                const SizedBox(height: 16),
                              ],
                              if (_error != null) ...[
                                MessageBox(text: _error!),
                                const SizedBox(height: 16),
                              ],
                              SpokenField(
                                prompt: 'login_username',
                                child: TextFormField(
                                key: const Key('login-field'),
                                controller: _login,
                                decoration: InputDecoration(
                                  labelText: t(
                                    'Email, phone number or username',
                                  ),
                                  prefixIcon: const Icon(Icons.person_outline),
                                ),
                                keyboardType: TextInputType.emailAddress,
                                textInputAction: TextInputAction.next,
                                autofillHints: const [AutofillHints.username],
                                validator: (v) => (v ?? '').trim().isEmpty
                                    ? t(
                                        'Enter your email, phone number or username',
                                      )
                                    : null,
                              ),
                              ),
                              const SizedBox(height: 14),
                              SpokenField(
                                prompt: 'login_password',
                                child: TextFormField(
                                key: const Key('password-field'),
                                controller: _password,
                                obscureText: _hidePassword,
                                decoration: InputDecoration(
                                  labelText: t('Enter your password'),
                                  prefixIcon: const Icon(Icons.lock_outline),
                                  suffixIcon: IconButton(
                                    tooltip: _hidePassword
                                        ? t('Show password')
                                        : t('Hide password'),
                                    icon: Icon(
                                      _hidePassword
                                          ? Icons.visibility
                                          : Icons.visibility_off,
                                    ),
                                    onPressed: () => setState(
                                      () => _hidePassword = !_hidePassword,
                                    ),
                                  ),
                                ),
                                textInputAction: TextInputAction.done,
                                autofillHints: const [AutofillHints.password],
                                onFieldSubmitted: (_) => _submit(),
                                validator: (v) => (v ?? '').trim().isEmpty
                                    ? t('Password is required')
                                    : null,
                              ),
                              ),
                              const SizedBox(height: 24),
                              FilledButton(
                                key: const Key('sign-in'),
                                onPressed: _busy ? null : _submit,
                                child: _busy
                                    ? const SizedBox(
                                        height: 22,
                                        width: 22,
                                        child: CircularProgressIndicator(
                                          strokeWidth: 2.5,
                                          color: Colors.white,
                                        ),
                                      )
                                    : Row(
                                        mainAxisAlignment:
                                            MainAxisAlignment.center,
                                        children: [
                                          Text(t('Sign in')),
                                          const SizedBox(width: 8),
                                          const Icon(Icons.arrow_forward),
                                        ],
                                      ),
                              ),
                              const SizedBox(height: 12),
                              Row(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  Flexible(child: Text(t('Have no account?'), style: const TextStyle(color: Brand.muted))),
                                  TextButton(
                                    key: const Key('sign-up'),
                                    onPressed: _busy ? null : _signUp,
                                    child: Text(t('Sign Up'), style: const TextStyle(fontWeight: FontWeight.w700)),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
