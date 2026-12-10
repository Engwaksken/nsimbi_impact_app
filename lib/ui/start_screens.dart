import 'package:flutter/material.dart';

import '../auth/user.dart';
import '../l10n/l10n.dart';
import '../services.dart';
import '../theme.dart';
import 'brand.dart';
import '../audio/speaker_button.dart';

/// The splash of the existing app (activity_main), shown while the saved
/// sign-in is checked.
class SplashScreen extends StatelessWidget {
  const SplashScreen({super.key});

  @override
  Widget build(BuildContext context) => Scaffold(
    key: const Key('splash'),
    backgroundColor: Colors.white,
    body: SafeArea(
      child: Column(
        children: [
          const Spacer(flex: 42),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 32),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 280),
              child: Image.asset('assets/images/logo.png', semanticLabel: 'Nsimbi Impact'),
            ),
          ),
          const SizedBox(height: 12),
          Text(
            t('Empowering Women in Business'),
            textAlign: TextAlign.center,
            style: const TextStyle(color: Brand.muted, fontSize: 17, fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 36),
          const SizedBox(
            width: 40,
            height: 40,
            child: CircularProgressIndicator(strokeWidth: 4, color: Brand.green, backgroundColor: Brand.line),
          ),
          const SizedBox(height: 12),
          Text(t('Loading...'), style: const TextStyle(color: Brand.muted, fontSize: 13)),
          const Spacer(flex: 58),
        ],
      ),
    ),
  );
}

/// The welcome picture (activity_slider), on the first run only.
class IntroScreen extends StatelessWidget {
  const IntroScreen({super.key});

  @override
  Widget build(BuildContext context) => Scaffold(
    key: const Key('intro'),
    backgroundColor: Brand.blueDark,
    body: Column(
      children: [
        Expanded(
          child: Stack(
            fit: StackFit.expand,
            children: [
              Image.asset('assets/images/welcome.jpg', fit: BoxFit.cover, excludeFromSemantics: true),
              // Darkens the foot of the photo so the white words can be read.
              const DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    stops: [0.55, 1],
                    colors: [Colors.transparent, Color(0xCC0B1F66)],
                  ),
                ),
              ),
              Positioned(
                left: 24,
                right: 24,
                bottom: 40,
                child: Text(
                  t('Welcome to Nsimbi Impact'),
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: Colors.white, fontSize: 24, fontWeight: FontWeight.w700),
                ),
              ),
            ],
          ),
        ),
        Container(
          color: Brand.blueDark,
          padding: EdgeInsets.fromLTRB(16, 12, 16, 12 + MediaQuery.paddingOf(context).bottom),
          child: Align(
            alignment: Alignment.centerRight,
            child: TextButton(
              key: const Key('intro-start'),
              style: TextButton.styleFrom(foregroundColor: Brand.green, textStyle: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
              onPressed: () => ServicesScope.of(context).firstRun.introDone(),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [Text(t('GET STARTED')), const SizedBox(width: 6), const Icon(Icons.arrow_forward)],
              ),
            ),
          ),
        ),
      ],
    ),
  );
}

/// Shown to a member after signing in (activity_welcome).
class WelcomeScreen extends StatelessWidget {
  const WelcomeScreen({super.key, required this.user});
  final AppUser user;

  @override
  Widget build(BuildContext context) {
    Widget row(Widget circle, String text) => Padding(
      padding: const EdgeInsets.all(12),
      child: Row(
        children: [
          circle,
          const SizedBox(width: 14),
          Expanded(child: Text(text, style: const TextStyle(fontSize: 15))),
        ],
      ),
    );
    const divider = Divider(height: 1, indent: 66, color: Brand.line);
    return PromptOnOpen(
      prompt: 'welcome',
      child: Scaffold(
      key: const Key('welcome'),
      body: Column(
        children: [
          Expanded(
            child: ListView(
              padding: EdgeInsets.zero,
              children: [
                BrandHeader(
                  padding: const EdgeInsets.fromLTRB(24, 28, 24, 32),
                  child: Column(
                    children: [
                      const Row(
                        children: [
                          SizedBox(width: 48),
                          Expanded(child: Center(child: BrandEyebrow('NsimbiImpact'))),
                          SpeakerButton(intro: 'welcome'),
                        ],
                      ),
                      const SizedBox(height: 8),
                      Text(
                        user.fname.isEmpty ? t('Welcome!') : t('Welcome, {name}', {'name': user.fname}),
                        textAlign: TextAlign.center,
                        style: const TextStyle(color: Colors.white, fontSize: 30, fontWeight: FontWeight.w700),
                      ),
                      const SizedBox(height: 10),
                      Text(
                        t("Where we empower women to realize their dreams with business loans that fuel your journey to success. Let's embark on this path together!"),
                        textAlign: TextAlign.center,
                        style: const TextStyle(color: Brand.onBlueMuted, fontSize: 15, height: 1.4),
                      ),
                    ],
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.all(20),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(t('What you can do'), style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
                      const SizedBox(height: 10),
                      Card(
                        child: Column(
                          children: [
                            row(const IconCircle.greenTint(Icons.verified_user_outlined, size: 40), t('Quick and secure loan processing')),
                            divider,
                            row(const IconCircle(Icons.calendar_today, size: 40), t('Flexible repayment options')),
                            divider,
                            row(const IconCircle.greenTint(Icons.speed, size: 40), t('Build your credit score')),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(t('To continue...'), style: const TextStyle(color: Brand.muted, fontSize: 13)),
                  const SizedBox(height: 8),
                  FilledButton(
                    key: const Key('welcome-continue'),
                    onPressed: () => ServicesScope.of(context).auth.welcomeDone(),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [Text(t('Click Here')), const SizedBox(width: 8), const Icon(Icons.arrow_forward)],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    ),
    );
  }
}
