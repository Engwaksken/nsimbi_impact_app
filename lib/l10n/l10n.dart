import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';

import 'lg.dart';
import 'sw.dart';

/// The app's languages. English text is the key for every phrase; a phrase
/// with no translation yet shows in English.
enum AppLanguage {
  en('English'),
  lg('Luganda'),
  sw('Kiswahili');

  const AppLanguage(this.nativeName);

  /// The language's name in that language, for the picker.
  final String nativeName;

  static AppLanguage fromCode(String? code) => AppLanguage.values.firstWhere((l) => l.name == code, orElse: () => AppLanguage.en);
}

const _tables = <AppLanguage, Map<String, String>>{AppLanguage.lg: luganda, AppLanguage.sw: swahili};

/// The chosen language, remembered on the phone. The app rebuilds when it changes.
class LanguageController extends ChangeNotifier {
  LanguageController([this._store]);
  final LanguageStore? _store;

  AppLanguage get language => _current;

  Future<void> load() async {
    final code = await _store?.read();
    _set(AppLanguage.fromCode(code));
  }

  Future<void> choose(AppLanguage l) async {
    _set(l);
    await _store?.write(l.name);
  }

  void _set(AppLanguage l) {
    if (l == _current) return;
    _current = l;
    notifyListeners();
  }
}

AppLanguage _current = AppLanguage.en;

/// The chosen language, for code without a [LanguageController] at hand.
AppLanguage get currentLanguage => _current;

/// Translates [english] into the chosen language. `{name}` placeholders are
/// filled from [args] after translating, so translators keep them as they are.
String t(String english, [Map<String, Object?> args = const {}]) {
  var text = _tables[_current]?[english];
  if (text == null || text.trim().isEmpty) text = english;
  args.forEach((k, v) => text = text!.replaceAll('{$k}', '$v'));
  return text!;
}

/// The translation of [english] into [language], or null when there is none.
String? translationIn(AppLanguage language, String english) {
  final text = _tables[language]?[english];
  return text == null || text.trim().isEmpty ? null : text;
}

/// For tests: switch language without a controller.
@visibleForTesting
void debugSetLanguage(AppLanguage l) => _current = l;

abstract class LanguageStore {
  Future<String?> read();
  Future<void> write(String code);
}

class FileLanguageStore implements LanguageStore {
  Future<File> _file() async {
    final dir = await getApplicationSupportDirectory();
    return File('${dir.path}${Platform.pathSeparator}language.txt');
  }

  @override
  Future<String?> read() async {
    try {
      final f = await _file();
      return await f.exists() ? (await f.readAsString()).trim() : null;
    } catch (_) {
      return null;
    }
  }

  @override
  Future<void> write(String code) async {
    try {
      await (await _file()).writeAsString(code, flush: true);
    } catch (_) {
      // Not remembered; the app still works in the chosen language this time.
    }
  }
}
