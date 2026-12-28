import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'auth/auth_controller.dart';
import 'auth/user.dart';
import 'backoffice/backoffice_home.dart';
import 'client/client_home.dart';
import 'eso/eso_home.dart';
import 'notifications/push_messaging.dart';
import 'services.dart';
import 'staff/staff_home.dart';
import 'startup/startup_home.dart';
import 'theme.dart';
import 'ui/account_actions.dart';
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
  final _messenger = GlobalKey<ScaffoldMessengerState>();
  late final StreamSubscription<PushNote> _notes;

  @override
  void initState() {
    super.initState();
    widget.services.language.addListener(_languageChanged);
    _notes = widget.services.push.arrivals.listen(_showNote);
  }

  @override
  void dispose() {
    widget.services.language.removeListener(_languageChanged);
    _notes.cancel();
    super.dispose();
  }

  /// Android only pops notifications up when the app is not open.
  void _showNote(PushNote n) => _messenger.currentState?.showSnackBar(
    SnackBar(
      key: const Key('push-note'),
      duration: const Duration(seconds: 10),
      showCloseIcon: true,
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(n.title, style: const TextStyle(fontWeight: FontWeight.w700)),
          Text(n.body),
        ],
      ),
    ),
  );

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
        scaffoldMessengerKey: _messenger,
        debugShowCheckedModeBanner: false,
        theme: buildTheme(),
        // Newer Android versions close the app on Back unless it says it handles
        // Back itself. The inner navigator can report "nothing to go back to",
        // so always answer yes: AudienceRouter decides what Back does.
        onNavigationNotification: (_) {
          SystemNavigator.setFrameworkHandlesBack(true);
          return true;
        },
        home: const AudienceRouter(),
      ),
    );
  }
}

/// Opens the experience for the signed-in account's audience. Staff-only
/// screens are reachable only from [StaffHome], which only officers get.
///
/// The screens live in their own [Navigator]. The phone's back button
/// reaches only the app's outer navigator, so it is passed on here: it goes
/// back one screen, and closes the app only when there is nothing to go back
/// to (the first screens ask for a second press, see BackToExit).
class AudienceRouter extends StatefulWidget {
  const AudienceRouter({super.key});

  @override
  State<AudienceRouter> createState() => _AudienceRouterState();
}

class _AudienceRouterState extends State<AudienceRouter> {
  String? _navFor;
  GlobalKey<NavigatorState> _nav = GlobalKey<NavigatorState>();

  Future<void> _back() async {
    final nav = _nav.currentState;
    if (nav != null && await nav.maybePop()) return;
    await BackToExit.exitApp();
  }

  @override
  Widget build(BuildContext context) {
    final services = ServicesScope.of(context);
    final auth = services.auth;
    final firstRun = services.firstRun;
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _back();
      },
      child: ListenableBuilder(
        listenable: Listenable.merge([auth, firstRun]),
        builder: (context, _) {
          final user = auth.user;
          final Widget screen = switch (auth.status) {
            AuthStatus.starting => const SplashScreen(),
            AuthStatus.signedOut when firstRun.introSeen == null => const SplashScreen(),
            AuthStatus.signedOut when firstRun.introSeen == false => const BackToExit(child: IntroScreen()),
            AuthStatus.signedOut => const BackToExit(child: LoginScreen()),
            AuthStatus.signedIn => switch (user!.audience) {
                Audience.staff => StaffHome(key: ValueKey('staff-${user.id}'), user: user),
                Audience.client when auth.welcomePending => BackToExit(child: WelcomeScreen(user: user)),
                Audience.client => ClientHome(key: ValueKey('client-${user.id}'), user: user),
                Audience.startup => StartupHome(key: ValueKey('startup-${user.id}'), user: user),
                Audience.eso => EsoHome(key: ValueKey('eso-${user.id}'), user: user),
                Audience.backOffice => BackOfficeHome(key: ValueKey('bo-${user.id}'), user: user),
                _ => InfoScreen(key: ValueKey('info-${user.id}'), user: user),
              },
          };
          // A new sign-in or sign-out drops any screens opened on top: a new
          // navigator (with a new key) each time.
          final navFor = '${auth.status}-${user?.id}';
          if (navFor != _navFor) {
            _navFor = navFor;
            _nav = GlobalKey<NavigatorState>(debugLabel: navFor);
          }
          return Navigator(
            key: _nav,
            onDidRemovePage: (_) {},
            pages: [MaterialPage(child: screen)],
          );
        },
      ),
    );
  }
}
