import 'package:flutter/material.dart';

import '../auth/user.dart';
import '../config.dart';
import '../services.dart';
import '../theme.dart';

/// For audiences with no app features yet (startups and ESOs in v1) and for
/// back-office accounts. Shows nothing from the server beyond their own name.
class InfoScreen extends StatelessWidget {
  const InfoScreen({super.key, required this.user});
  final AppUser user;

  @override
  Widget build(BuildContext context) {
    final (title, body) = switch (user.audience) {
      Audience.startup => (
          'Startup account',
          'Startup features are not in the app yet. Please use the Nsimbi website to see your application and documents.',
        ),
      Audience.eso => (
          'ESO partner account',
          'ESO features are not in the app yet. Please use the Nsimbi website to see the startups you have referred.',
        ),
      Audience.backOffice => (
          'Back-office account',
          'Admin and accountant work is done on the Nsimbi website, including officers\' travel logs.',
        ),
      _ => (
          'Account not supported',
          'This account type cannot use the app. Please contact the Nsimbi office.',
        ),
    };
    return Scaffold(
      appBar: AppBar(
        title: const Text('Nsimbi Impact'),
        actions: [
          TextButton(
            onPressed: () => ServicesScope.of(context).auth.signOut(),
            child: const Text('Sign out', style: TextStyle(color: Colors.white)),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(24),
        children: [
          Text('Hello, ${user.displayName}', style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w700)),
          const SizedBox(height: 20),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(18),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, key: const Key('info-title'), style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
                  const SizedBox(height: 10),
                  Text(body, style: const TextStyle(fontSize: 16, height: 1.4)),
                  const SizedBox(height: 14),
                  SelectableText(AppConfig.webPortalUrl, style: const TextStyle(color: Brand.blue, fontSize: 16)),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
