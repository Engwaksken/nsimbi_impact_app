import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';

/// Remembers that the welcome picture was shown, so it shows on the first
/// run only (the existing app showed it every time).
abstract class FirstRunStore {
  Future<bool> introSeen();
  Future<void> markIntroSeen();
}

class FileFirstRunStore implements FirstRunStore {
  Future<File> _file() async {
    final dir = await getApplicationSupportDirectory();
    return File('${dir.path}${Platform.pathSeparator}intro_seen.txt');
  }

  @override
  Future<bool> introSeen() async {
    try {
      return await (await _file()).exists();
    } catch (_) {
      return true; // cannot tell: do not hold the member up
    }
  }

  @override
  Future<void> markIntroSeen() async {
    try {
      await (await _file()).writeAsString('1', flush: true);
    } catch (_) {
      // Shown again next time; nothing else depends on it.
    }
  }
}

/// Seen already: tests and anything without a store go straight to sign-in.
class MemoryFirstRunStore implements FirstRunStore {
  MemoryFirstRunStore({this.seen = true});
  bool seen;
  @override
  Future<bool> introSeen() async => seen;
  @override
  Future<void> markIntroSeen() async => seen = true;
}

class FirstRunController extends ChangeNotifier {
  FirstRunController(this._store);
  final FirstRunStore _store;

  /// Null until read.
  bool? introSeen;

  Future<void> load() async {
    introSeen = await _store.introSeen();
    notifyListeners();
  }

  Future<void> introDone() async {
    introSeen = true;
    notifyListeners();
    await _store.markIntroSeen();
  }
}
