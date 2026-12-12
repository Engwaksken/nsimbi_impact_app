import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../ui/account_actions.dart';
import '../audio/speaker_button.dart';
import '../l10n/l10n.dart';
import '../services.dart';
import '../theme.dart';
import '../ui/brand.dart';

/// Nsimbi's contacts (res/values/strings.xml of the existing app).
const nsimbiAddress = 'Plot 12, Corporation Rise, Bukoto, Kampala, Uganda';
const nsimbiPhones = ['+256 200 948178', '+256 772 741242'];
const nsimbiEmail = 'info@nsimbiimpact.com';

/// Help (help_activity): how to reach Nsimbi. Numbers open the phone's
/// dialler; the address and email are copied.
class HelpTab extends StatelessWidget {
  const HelpTab({super.key});

  Future<void> _copy(BuildContext context, String text, String message) async {
    final messenger = ScaffoldMessenger.of(context);
    await Clipboard.setData(ClipboardData(text: text));
    messenger.showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _call(BuildContext context, String number) async {
    final dialed = await ServicesScope.of(context).dialer.dial(number);
    if (!dialed && context.mounted) {
      await _copy(
        context,
        number,
        t('Number copied: {number}', {'number': number}),
      );
    }
  }

  Widget _contact({
    required Key key,
    required IconData icon,
    required String title,
    required List<Widget> lines,
  }) => Card(
    key: key,
    child: Padding(
      padding: const EdgeInsets.all(16),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          IconCircle.greenTint(icon, size: 48),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: const TextStyle(
                    fontWeight: FontWeight.w700,
                    fontSize: 15,
                  ),
                ),
                const SizedBox(height: 4),
                ...lines,
              ],
            ),
          ),
        ],
      ),
    ),
  );

  Widget _action(String text, IconData icon, VoidCallback onTap, Key key) =>
      InkWell(
        key: key,
        onTap: onTap,
        borderRadius: BorderRadius.circular(8),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: Row(
            children: [
              Expanded(child: Text(text, style: const TextStyle(fontSize: 15))),
              Icon(icon, color: Brand.blue, size: 22),
            ],
          ),
        ),
      );

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(leading: const BackButton(), title: Text(t('Help')), actions: const [SpeakerButton.tab(intro: 'help'), LogoutAction()]),
      body: ListView(
        key: const Key('help-list'),
        padding: const EdgeInsets.all(16),
        children: [
          Container(
            padding: const EdgeInsets.all(24),
            decoration: BoxDecoration(
              gradient: brandGradient,
              borderRadius: BorderRadius.circular(16),
            ),
            child: Column(
              children: [
                const Icon(Icons.support_agent, color: Colors.white, size: 64),
                const SizedBox(height: 10),
                Text(
                  t('For more information, feel free to talk to us'),
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 22,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  t("We're here to help you"),
                  style: const TextStyle(color: Brand.onBlueMuted),
                ),
              ],
            ),
          ),
          const SizedBox(height: 20),
          Text(
            t('Contact Us'),
            style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 10),
          _contact(
            key: const Key('help-phone'),
            icon: Icons.call,
            title: t('Contacts:'),
            lines: [
              for (var i = 0; i < nsimbiPhones.length; i++)
                _action(
                  nsimbiPhones[i],
                  Icons.call,
                  () => _call(context, nsimbiPhones[i]),
                  Key('help-call-$i'),
                ),
            ],
          ),
          const SizedBox(height: 10),
          _contact(
            key: const Key('help-email'),
            icon: Icons.email_outlined,
            title: t('Email Address:'),
            lines: [
              _action(
                nsimbiEmail,
                Icons.copy,
                () => _copy(context, nsimbiEmail, t('Email address copied')),
                const Key('help-copy-email'),
              ),
            ],
          ),
          const SizedBox(height: 10),
          _contact(
            key: const Key('help-address'),
            icon: Icons.location_on_outlined,
            title: t('Office Address:'),
            lines: [
              _action(
                nsimbiAddress,
                Icons.copy,
                () => _copy(context, nsimbiAddress, t('Address copied')),
                const Key('help-copy-address'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
