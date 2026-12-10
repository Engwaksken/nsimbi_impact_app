import 'package:flutter/material.dart';

import '../audio/speaker_button.dart';
import '../l10n/l10n.dart';
import '../services.dart';
import '../theme.dart';
import '../ui/brand.dart';
import 'register_screen.dart';

/// The data consent shown before sign-up (consent_activity in the existing
/// app). Nothing is sent until the person agrees and fills in the form.
class ConsentScreen extends StatefulWidget {
  const ConsentScreen({super.key});

  @override
  State<ConsentScreen> createState() => _ConsentScreenState();
}

class _ConsentScreenState extends State<ConsentScreen> {
  bool _agreed = false;

  void _say(String prompt) => ServicesScope.of(context).voice.prompt(prompt);

  Future<void> _continue() async {
    if (!_agreed) {
      _say('consent_checkbox');
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(t('Please agree first to continue.'))));
      return;
    }
    _say('consent_agree');
    // Back from the form's first step returns here, as in the existing app.
    final username = await Navigator.of(context).push<String>(MaterialPageRoute(builder: (_) => const RegisterScreen()));
    if (username != null && mounted) Navigator.of(context).pop(username);
  }

  Widget _collect(Widget circle, String text) => Padding(
    padding: const EdgeInsets.only(top: 12),
    child: Row(
      children: [
        circle,
        const SizedBox(width: 12),
        Expanded(child: Text(text, style: const TextStyle(fontSize: 14))),
      ],
    ),
  );

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Column(
        children: [
          Expanded(
            child: ListView(
              key: const Key('consent-list'),
              padding: EdgeInsets.zero,
              children: [
                BrandHeader(
                  padding: const EdgeInsets.fromLTRB(20, 12, 20, 28),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          IconButton(
                            tooltip: t('Back'),
                            onPressed: () => Navigator.of(context).pop(),
                            icon: const Icon(Icons.arrow_back, color: Colors.white),
                          ),
                          const Expanded(
                            child: Text('NsimbiImpact', style: TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.w700)),
                          ),
                          const SpeakerButton(intro: 'consent_info'),
                        ],
                      ),
                      const SizedBox(height: 20),
                      BrandEyebrow(t('Your privacy matters')),
                      const SizedBox(height: 4),
                      Text(t('Data Consent Inform'), style: const TextStyle(color: Colors.white, fontSize: 26, fontWeight: FontWeight.w700)),
                    ],
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 22, 20, 12),
                  child: Text(t('Please read carefully'), style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700, color: Brand.ink)),
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 20),
                  child: Card(
                    child: Padding(
                      padding: const EdgeInsets.all(20),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          SpokenTap(
                            prompt: 'consent_info',
                            child: Text(
                            t(
                              'I agree to provide my personal information to this application, including but not limited to my name, email, phone number, and other required details, for the purpose of creating and managing my account. I understand that my data will be stored securely and used in accordance with the Privacy Policy of this application.',
                            ),
                            style: const TextStyle(fontSize: 15, height: 1.45),
                          ),
                          ),
                          const Padding(padding: EdgeInsets.symmetric(vertical: 16), child: Divider(height: 1, color: Brand.line)),
                          SpokenTap(
                            prompt: 'consent_collect',
                            child: Text(t('What we collect:'), style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
                          ),
                          _collect(const IconCircle(Icons.person_outline, size: 36), t('Personal and business information')),
                          _collect(const IconCircle.greenTint(Icons.payments_outlined, size: 36), t('Transaction and financial records')),
                          _collect(const IconCircle(Icons.speed, size: 36), t('Credit history and payment behavior')),
                          _collect(
                            const IconCircle.greenTint(Icons.photo_camera_outlined, size: 36),
                            t('Photos of you, your National ID and your business'),
                          ),
                          const SizedBox(height: 16),
                          Container(
                            padding: const EdgeInsets.all(12),
                            decoration: BoxDecoration(color: Brand.greenTint, borderRadius: BorderRadius.circular(12)),
                            child: Row(
                              children: [
                                const Icon(Icons.verified_user_outlined, color: Brand.greenDark),
                                const SizedBox(width: 10),
                                Expanded(child: Text(t('Your data is encrypted and securely stored'), style: const TextStyle(fontSize: 13))),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 16),
              ],
            ),
          ),
          Material(
            elevation: 8,
            color: Colors.white,
            child: SafeArea(
              top: false,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    CheckboxListTile(
                      key: const Key('consent-check'),
                      value: _agreed,
                      onChanged: (v) {
                        setState(() => _agreed = v ?? false);
                        _say(_agreed ? 'consent_agree' : 'consent_checkbox');
                      },
                      controlAffinity: ListTileControlAffinity.leading,
                      contentPadding: EdgeInsets.zero,
                      activeColor: Brand.blue,
                      title: Text(t('I confirm that I have read and agree to the terms and conditions.'), style: const TextStyle(fontSize: 14)),
                    ),
                    Opacity(
                      opacity: _agreed ? 1 : 0.5,
                      child: FilledButton.icon(
                        key: const Key('consent-agree'),
                        onPressed: _continue,
                        icon: const Icon(Icons.check_circle_outline),
                        label: Text(t('I agree to Continue')),
                      ),
                    ),
                    TextButton(
                      key: const Key('consent-cancel'),
                      style: TextButton.styleFrom(foregroundColor: Brand.muted, minimumSize: const Size.fromHeight(48)),
                      onPressed: () {
                        _say('consent_cancel');
                        Navigator.of(context).pop();
                      },
                      child: Text(t('Cancel')),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
