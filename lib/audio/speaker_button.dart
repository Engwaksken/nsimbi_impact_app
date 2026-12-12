import 'package:flutter/material.dart';

import '../l10n/l10n.dart';
import '../services.dart';
import '../theme.dart';
import 'voice_guide.dart';

/// Turns the voice guide on or off, and reads the screen aloud: [intro]
/// (a key in spokenPrompts) is said when the screen opens with the guide on,
/// and when the guide is turned on here. Every screen's top bar has one.
class SpeakerButton extends StatefulWidget {
  const SpeakerButton({super.key, required this.intro, this.color = Colors.white}) : speakOnOpen = true;

  /// On a bottom tab: the home speaks each time the tab is chosen instead.
  const SpeakerButton.tab({super.key, required this.intro}) : color = Colors.white, speakOnOpen = false;

  /// The green round button of the existing app's sign-in screen.
  const SpeakerButton.fab({super.key, required this.intro}) : color = null, speakOnOpen = true;

  final String intro;
  final bool speakOnOpen;

  /// Icon colour on a bar; null for the green round button.
  final Color? color;

  @override
  State<SpeakerButton> createState() => _SpeakerButtonState();
}

class _SpeakerButtonState extends State<SpeakerButton> {
  late final VoiceGuide _voice = ServicesScope.of(context).voice;
  late final LanguageController _language = ServicesScope.of(context).language;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _language.addListener(_languageChanged);
      if (widget.speakOnOpen) _voice.prompt(widget.intro);
    });
  }

  /// Says the screen again in the new language, if it is the one being looked at.
  void _languageChanged() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !Visibility.of(context) || !(ModalRoute.of(context)?.isCurrent ?? true)) return;
      _voice.prompt(widget.intro);
    });
  }

  @override
  void dispose() {
    _language.removeListener(_languageChanged);
    // Leaving the screen: do not go on talking about it.
    _voice.hush(onlyIf: widget.intro);
    super.dispose();
  }

  Future<void> _tap() async {
    final messenger = ScaffoldMessenger.of(context);
    final heard = await _voice.toggle(intro: widget.intro);
    messenger.hideCurrentSnackBar();
    if (!_voice.on) return;
    messenger.showSnackBar(
      SnackBar(
        key: Key(heard ? 'voice-on' : 'voice-failed'),
        duration: Duration(seconds: heard ? 3 : 8),
        content: Text(
          heard
              ? t('Voice guide is on. If you hear nothing, turn up the media volume.')
              : t("This phone could not read aloud. Open the phone's settings, search for Text-to-speech and install a voice."),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: _voice,
      builder: (context, _) {
        final icon = Icon(_voice.on ? Icons.volume_up : Icons.volume_off);
        final tooltip = _voice.on ? t('Turn off the voice guide') : t('Turn on the voice guide');
        if (widget.color == null) {
          return FloatingActionButton.small(
            key: const Key('speaker'),
            heroTag: null,
            tooltip: tooltip,
            backgroundColor: Brand.green,
            foregroundColor: Colors.white,
            onPressed: _tap,
            child: icon,
          );
        }
        return IconButton(key: const Key('speaker'), tooltip: tooltip, color: widget.color, onPressed: _tap, icon: icon);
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
