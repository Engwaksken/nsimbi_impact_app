import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../audio/speaker_button.dart';
import '../l10n/l10n.dart';
import '../services.dart';
import '../theme.dart';
import 'language_menu.dart';
import 'change_password_screen.dart';

/// Log out, the last button at the right of a home screen's top bar, the
/// same on every home. It always asks first.
class LogoutAction extends StatelessWidget {
  const LogoutAction({super.key, this.color, this.onPressed});

  /// Icon colour; null uses the app bar's.
  final Color? color;

  /// Replaces the standard question (staff: warns about trips not yet sent).
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) => IconButton(
    key: const Key('logout'),
    tooltip: t('Log out'),
    icon: Icon(Icons.logout, color: color),
    onPressed: onPressed ?? () => confirmLogout(context),
  );
}

/// Asks "Log out?" and signs out if the person agrees. [message] replaces
/// the standard explanation.
Future<void> confirmLogout(BuildContext context, {String? message}) async {
  final ok = await showDialog<bool>(
    context: context,
    builder: (c) => AlertDialog(
      icon: const Icon(Icons.logout),
      title: Text(t('Log out?')),
      content: Text(message ?? t('You will need to sign in again to use the app.')),
      actions: [
        TextButton(key: const Key('logout-cancel'), onPressed: () => Navigator.pop(c, false), child: Text(t('Cancel'))),
        FilledButton(
          key: const Key('logout-confirm'),
          style: FilledButton.styleFrom(backgroundColor: Brand.error),
          onPressed: () => Navigator.pop(c, true),
          child: Text(t('Log out')),
        ),
      ],
    ),
  );
  if (ok == true && context.mounted) await ServicesScope.of(context).auth.signOut();
}

/// The fixed top bar of a home screen: what the screen says, the language,
/// the password and, last, Log out. It stays in place while the page scrolls.
/// [bell] is the member's notifications button.
AppBar homeAppBar({required String title, required String intro, VoidCallback? onLogout, Widget? bell}) => AppBar(
  // The buttons leave little room on a small phone: shrink the name to fit.
  title: FittedBox(fit: BoxFit.scaleDown, alignment: Alignment.centerLeft, child: Text(title)),
  actions: [
    ?bell,
    SpeakerButton(intro: intro),
    const LanguageMenu(),
    const ChangePasswordButton(),
    LogoutAction(onPressed: onLogout),
  ],
);

/// The phone's back button on a home screen. [onBack] gets the first go
/// (for example, going back to the first tab) and returns true when it has
/// handled it. Otherwise the first press says "Press back again to exit"
/// and only a second press within two seconds closes the app, so nobody
/// leaves by accident.
class BackToExit extends StatefulWidget {
  const BackToExit({super.key, required this.child, this.onBack});
  final Widget child;
  final bool Function()? onBack;

  /// Closes the app. Tests replace it.
  static Future<void> Function() exitApp = () => SystemNavigator.pop();

  @override
  State<BackToExit> createState() => _BackToExitState();
}

class _BackToExitState extends State<BackToExit> {
  DateTime? _lastPress;

  void _back() {
    if (widget.onBack?.call() ?? false) return;
    final now = DateTime.now();
    final last = _lastPress;
    if (last != null && now.difference(last) < const Duration(seconds: 2)) {
      ScaffoldMessenger.maybeOf(context)?.hideCurrentSnackBar();
      BackToExit.exitApp();
      return;
    }
    _lastPress = now;
    ScaffoldMessenger.maybeOf(context)
      ?..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(key: const Key('press-back-again'), content: Text(t('Press back again to exit')), duration: const Duration(seconds: 2)),
      );
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: false,
    onPopInvokedWithResult: (didPop, _) {
      if (!didPop) _back();
    },
    child: widget.child,
  );
}
