import 'dart:io';

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';

/// A notification that arrived while the app was open.
class PushNote {
  const PushNote(this.title, this.body);
  final String title;
  final String body;
}

/// The phone's notification service.
abstract class PushMessaging {
  /// False when this phone or build cannot receive notifications.
  Future<bool> start();

  /// Asks the person, where the phone requires it. False when they said no.
  Future<bool> askPermission();

  /// The code the server sends this phone's notifications to.
  Future<String?> token();

  /// Makes the current code useless, so nothing more arrives on it.
  Future<void> deleteToken();

  Stream<String> get tokenChanges;

  /// Notifications that arrive while the app is open: Android does not show those itself.
  Stream<PushNote> get arrivals;
}

/// Used in tests, and wherever notifications are not wanted.
class NoPushMessaging implements PushMessaging {
  @override
  Future<bool> start() async => false;
  @override
  Future<bool> askPermission() async => false;
  @override
  Future<String?> token() async => null;
  @override
  Future<void> deleteToken() async {}
  @override
  Stream<String> get tokenChanges => const Stream.empty();
  @override
  Stream<PushNote> get arrivals => const Stream.empty();
}

/// Firebase Cloud Messaging, Android only for now (iPhones need an Apple push
/// key). A build without android/app/google-services.json has no
/// notifications, and everything else works.
class FirebasePushMessaging implements PushMessaging {
  @override
  Future<bool> start() async {
    if (!Platform.isAndroid) return false;
    try {
      if (Firebase.apps.isEmpty) await Firebase.initializeApp();
      return true;
    } catch (e) {
      debugPrint('Notifications are off: $e');
      return false;
    }
  }

  @override
  Future<bool> askPermission() async {
    final s = await FirebaseMessaging.instance.requestPermission();
    return s.authorizationStatus == AuthorizationStatus.authorized || s.authorizationStatus == AuthorizationStatus.provisional;
  }

  @override
  Future<String?> token() => FirebaseMessaging.instance.getToken();

  @override
  Future<void> deleteToken() => FirebaseMessaging.instance.deleteToken();

  @override
  Stream<String> get tokenChanges => FirebaseMessaging.instance.onTokenRefresh;

  @override
  Stream<PushNote> get arrivals => FirebaseMessaging.onMessage
      .where((m) => m.notification != null)
      .map((m) => PushNote(m.notification!.title ?? '', m.notification!.body ?? ''));
}
