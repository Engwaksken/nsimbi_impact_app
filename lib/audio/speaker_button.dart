import 'package:flutter/material.dart';

import '../l10n/l10n.dart';
import '../services.dart';
import '../theme.dart';

/// Turns the voice guide on or off. Turning it on plays [intro], so the
/// person hears at once what the screen is for.
class SpeakerButton extends StatelessWidget {
  const SpeakerButton({super.key, this.intro, this.color = Colors.white});

  /// The green round button of the existing app's sign-in screen.
  const SpeakerButton.fab({super.key, this.intro}) : color = null;

  final String? intro;

  /// Icon colour on a bar; null for the green round button.
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final voice = ServicesScope.of(context).voice;
    return ListenableBuilder(
      listenable: voice,
      builder: (context, _) {
        final icon = Icon(voice.on ? Icons.volume_up : Icons.volume_off);
        final tooltip = voice.on ? t('Turn off the voice guide') : t('Turn on the voice guide');
        void tap() => voice.toggle(intro: intro);
        if (color == null) {
          return FloatingActionButton.small(
            key: const Key('speaker'),
            heroTag: null,
            tooltip: tooltip,
            backgroundColor: Brand.green,
            foregroundColor: Colors.white,
            onPressed: tap,
            child: icon,
          );
        }
        return IconButton(key: const Key('speaker'), tooltip: tooltip, color: color, onPressed: tap, icon: icon);
      },
    );
  }
}

/// Plays [prompt] when the field inside gets focus (as the existing app does
/// for each sign-up field).
class SpokenField extends StatelessWidget {
  const SpokenField({super.key, required this.prompt, required this.child});
  final String prompt;
  final Widget child;

  @override
  Widget build(BuildContext context) => Focus(
    canRequestFocus: false,
    skipTraversal: true,
    onFocusChange: (has) {
      if (has) ServicesScope.of(context).voice.prompt(prompt);
    },
    child: child,
  );
}

/// Plays [prompt] when anything inside is touched (photo tiles, dropdowns).
class SpokenTap extends StatelessWidget {
  const SpokenTap({super.key, required this.prompt, required this.child});
  final String prompt;
  final Widget child;

  @override
  Widget build(BuildContext context) => Listener(
    behavior: HitTestBehavior.translucent,
    onPointerDown: (_) => ServicesScope.of(context).voice.prompt(prompt),
    child: child,
  );
}

/// Plays [prompt] once when the screen opens, if the guide is on (welcome
/// and home in the existing app).
class PromptOnOpen extends StatefulWidget {
  const PromptOnOpen({super.key, required this.prompt, required this.child});
  final String prompt;
  final Widget child;

  @override
  State<PromptOnOpen> createState() => _PromptOnOpenState();
}

class _PromptOnOpenState extends State<PromptOnOpen> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) ServicesScope.of(context).voice.prompt(widget.prompt);
    });
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
