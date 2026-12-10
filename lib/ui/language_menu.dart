import 'package:flutter/material.dart';

import '../l10n/l10n.dart';
import '../services.dart';

/// A button that lets the user choose the app's language. The choice is kept
/// on this phone.
class LanguageMenu extends StatelessWidget {
  const LanguageMenu({super.key, this.color});
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final language = ServicesScope.of(context).language;
    return PopupMenuButton<AppLanguage>(
      key: const Key('language-menu'),
      tooltip: t('Language'),
      icon: Icon(Icons.translate, color: color),
      initialValue: language.language,
      onSelected: language.choose,
      itemBuilder: (_) => [
        for (final l in AppLanguage.values)
          CheckedPopupMenuItem(key: Key('language-${l.name}'), value: l, checked: l == language.language, child: Text(l.nativeName)),
      ],
    );
  }
}
