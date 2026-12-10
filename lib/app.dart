import 'package:flutter/material.dart';

import 'auth/auth_controller.dart';
import 'auth/user.dart';
import 'client/client_home.dart';
import 'eso/eso_home.dart';
import 'services.dart';
import 'staff/staff_home.dart';
import 'startup/startup_home.dart';
import 'theme.dart';
import 'ui/info_screen.dart';
import 'ui/login_screen.dart';
import 'ui/start_screens.dart';

class NsimbiApp extends StatefulWidget {
  const NsimbiApp({super.key, required this.services});
  final Services services;

  @override
  State<NsimbiApp> createState() => _NsimbiAppState();
}

class _NsimbiAppState extends State<NsimbiApp> {
  @override
  void initState() {
    super.initState();
    widget.services.language.addListener(_languageChanged);
  }

  @override
  void dispose() {
    widget.services.language.removeListener(_languageChanged);
    super.dispose();
  }

  /// Text comes from t(), so every screen is rebuilt to show the new language.
  /// Screens keep their state: typed text and open pages stay as they are.
  void _languageChanged() {
    void rebuild(Element e) {
      e.markNeedsBuild();
      e.visitChildren(rebuild);
    }

    (context as Element).visitChildren(rebuild);
  }

  @override
  Widget build(BuildContext context) {
    final services = widget.services;
    return ServicesScope(
      services: services,
      child: MaterialApp(
        title: 'Nsimbi Impact',
        debugShowCheckedModeBanner: false,
        theme: buildTheme(),
        home: const AudienceRouter(),
      ),
    );
  }
}

/// Opens the experience for the signed-in account's audience. Staff-only
/// screens are reachable only from [StaffHome], which only officers get.
class AudienceRouter extends StatelessWidget {
  const AudienceRouter({super.key});

  @override
  Widget build(BuildContext context) {
    final services = ServicesScope.of(context);
    final auth = services.auth;
    final firstRun = services.firstRun;
    return ListenableBuilder(
      listenable: Listenable.merge([auth, firstRun]),
      builder: (context, _) {
        final user = auth.user;
        final Widget screen = switch (auth.status) {
          AuthStatus.starting => const SplashScreen(),
          AuthStatus.signedOut when firstRun.introSeen == null => const SplashScreen(),
          AuthStatus.signedOut when firstRun.introSeen == false => const IntroScreen(),
          AuthStatus.signedOut => const LoginScreen(),
          AuthStatus.signedIn => switch (user!.audience) {
              Audience.staff => StaffHome(key: ValueKey('staff-${user.id}'), user: user),
              Audience.client when auth.welcomePending => WelcomeScreen(user: user),
              Audience.client => ClientHome(key: ValueKey('client-${user.id}'), user: user),
              Audience.startup => StartupHome(key: ValueKey('startup-${user.id}'), user: user),
              Audience.eso => EsoHome(key: ValueKey('eso-${user.id}'), user: user),
              _ => InfoScreen(key: ValueKey('info-${user.id}'), user: user),
            },
        };
        // A new sign-in or sign-out drops any screens opened on top.
        return Navigator(
          key: ValueKey('${auth.status}-${user?.id}'),
          onDidRemovePage: (_) {},
          pages: [MaterialPage(child: screen)],
        );
      },
    );
  }
}
