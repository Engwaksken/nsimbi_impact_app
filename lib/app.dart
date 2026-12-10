import 'package:flutter/material.dart';

import 'auth/auth_controller.dart';
import 'auth/user.dart';
import 'client/client_home.dart';
import 'services.dart';
import 'staff/staff_home.dart';
import 'theme.dart';
import 'ui/info_screen.dart';
import 'ui/login_screen.dart';

class NsimbiApp extends StatelessWidget {
  const NsimbiApp({super.key, required this.services});
  final Services services;

  @override
  Widget build(BuildContext context) {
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
    final auth = ServicesScope.of(context).auth;
    return ListenableBuilder(
      listenable: auth,
      builder: (context, _) {
        final user = auth.user;
        final Widget screen = switch (auth.status) {
          AuthStatus.starting => const Scaffold(body: Center(child: CircularProgressIndicator())),
          AuthStatus.signedOut => const LoginScreen(),
          AuthStatus.signedIn => switch (user!.audience) {
              Audience.staff => StaffHome(key: ValueKey('staff-${user.id}'), user: user),
              Audience.client => ClientHome(key: ValueKey('client-${user.id}'), user: user),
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
