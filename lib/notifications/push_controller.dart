import 'dart:async';

import 'package:flutter/foundation.dart';

import '../api/api_client.dart';
import '../auth/auth_controller.dart';
import '../auth/user.dart';
import 'push_messaging.dart';

/// Registers this phone for payment reminders while someone who repays loans
/// is signed in (clients, members and startups), and removes it on sign-out.
///
/// When the sign-in only runs out the phone stays registered, so reminders
/// keep coming. Nothing here ever gets in the way of using the app.
class PushController {
  PushController({required this.api, required this.auth, required this.messaging}) {
    auth.addListener(_authChanged);
    auth.beforeSignOut = _unregister;
  }

  final ApiClient api;
  final AuthController auth;
  final PushMessaging messaging;

  final _arrivals = StreamController<PushNote>.broadcast();

  /// Notifications to show inside the open app.
  Stream<PushNote> get arrivals => _arrivals.stream;

  Future<bool>? _started;
  int? _userId;
  String? _registered;

  bool get _wanted =>
      auth.status == AuthStatus.signedIn && const {Audience.client, Audience.startup}.contains(auth.user?.audience);

  void _authChanged() {
    final id = _wanted ? auth.user!.id : null;
    if (id == _userId) return;
    _userId = id;
    if (id != null) unawaited(_register());
  }

  Future<bool> _start() async {
    if (!await messaging.start()) return false;
    messaging.tokenChanges.listen((token) {
      if (_wanted) unawaited(_quietly(() => _send(token)));
    });
    messaging.arrivals.listen((n) {
      if (_wanted) _arrivals.add(n);
    });
    return true;
  }

  Future<void> _register() => _quietly(() async {
    if (!await (_started ??= _start())) return;
    // Registered even if they say no: they may allow it later in the phone's settings.
    await messaging.askPermission();
    final token = await messaging.token();
    if (token != null && _wanted) await _send(token);
  });

  Future<void> _send(String token) async {
    await api.call('push_register', {'token': token, 'platform': 'android'});
    _registered = token;
  }

  /// Another person may use this phone next: they must not see this one's loans.
  Future<void> _unregister() async {
    final token = _registered;
    _registered = null;
    if (token == null) return;
    try {
      await api.call('push_unregister', {'token': token}, const Duration(seconds: 5));
    } catch (_) {
      await _quietly(() => messaging.deleteToken().timeout(const Duration(seconds: 5)));
    }
  }

  Future<void> _quietly(Future<void> Function() job) async {
    try {
      await job();
    } catch (e) {
      debugPrint('Notifications: $e');
    }
  }
}
