import 'dart:io' show Platform;

import 'package:flutter/services.dart';

/// Languages a client can speak or type their books in. [code] goes to
/// parse_book_input; [speechLocale] to the phone's recogniser (as in the
/// existing app).
class BookLanguage {
  const BookLanguage(this.code, this.label, this.speechLocale);
  final String code;
  final String label;
  final String speechLocale;

  static const all = [
    BookLanguage('en', 'English', 'en'),
    BookLanguage('lg', 'Luganda', 'lg-UG'),
    BookLanguage('sw', 'Swahili', 'sw-KE'),
  ];
}

/// Turns speech into text. The app uses the phone's own speech screen;
/// tests use a fake.
abstract class SpeechInput {
  Future<bool> available();

  /// The words heard, or null when cancelled or nothing was understood.
  /// Throws [SpeechUnavailable] when the phone has no recogniser.
  Future<String?> listen({required String locale, String? prompt});
}

class SpeechUnavailable implements Exception {
  const SpeechUnavailable();
}

/// Android's speech screen via MainActivity (channel "nsimbi/speech").
/// Not available on iOS yet: that needs the Speech framework and a Mac to build.
class DeviceSpeechInput implements SpeechInput {
  static const _channel = MethodChannel('nsimbi/speech');

  @override
  Future<bool> available() async {
    if (!Platform.isAndroid) return false;
    try {
      return await _channel.invokeMethod<bool>('available') ?? false;
    } on PlatformException {
      return false;
    } on MissingPluginException {
      return false;
    }
  }

  @override
  Future<String?> listen({required String locale, String? prompt}) async {
    try {
      final text = await _channel.invokeMethod<String>('listen', {'locale': locale, 'prompt': ?prompt});
      final t = text?.trim();
      return t == null || t.isEmpty ? null : t;
    } on PlatformException catch (e) {
      if (e.code == 'unavailable') throw const SpeechUnavailable();
      rethrow;
    } on MissingPluginException {
      throw const SpeechUnavailable();
    }
  }
}
