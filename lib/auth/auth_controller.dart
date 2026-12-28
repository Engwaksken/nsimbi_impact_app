import 'package:flutter/foundation.dart';

import '../api/api_client.dart';
import '../l10n/l10n.dart';
import 'session_store.dart';
import 'user.dart';

enum AuthStatus { starting, signedOut, signedIn }

/// Holds who is signed in. The app shows the experience for [user]'s audience.
class AuthController extends ChangeNotifier {
  AuthController({required this.api, required this.store});

  final ApiClient api;
  final SessionStore store;

  AuthStatus status = AuthStatus.starting;
  AppUser? user;

  /// True when the app started without reaching the server and is using the
  /// account saved on this phone. The server still checks every request.
  bool startedOffline = false;

  /// Shown on the sign-in screen after the server ended the session.
  String? notice;

  /// A member who has just signed in sees the welcome screen first, as in the
  /// existing app; not when the app opens with a saved sign-in.
  bool welcomePending = false;

  /// Runs before signing out, while the server still accepts the token.
  Future<void> Function()? beforeSignOut;

  void welcomeDone() {
    welcomePending = false;
    notifyListeners();
  }

  /// [minimumSplash] keeps the splash up at least that long, so it does not flash.
  Future<void> start({Duration minimumSplash = Duration.zero}) async {
    final splash = Future<void>.delayed(minimumSplash);
    final saved = await store.read();
    if (saved == null) {
      await splash;
      _set(AuthStatus.signedOut);
      return;
    }
    api.token = saved.token;
    try {
      final res = await api.call('whoami');
      final fresh = AppUser.fromJson((res['data'] as Map).cast<String, dynamic>());
      await store.write(StoredSession(saved.token, fresh));
      await splash;
      user = fresh;
      startedOffline = false;
      _set(AuthStatus.signedIn);
    } on NetworkException {
      // Field staff must be able to log trips without signal: keep the saved
      // account; anything sent later is checked again by the server.
      await splash;
      user = saved.user;
      startedOffline = true;
      _set(AuthStatus.signedIn);
    } on ApiException catch (e) {
      await splash;
      if (e.isUnauthorized || e.isForbidden) {
        await _endSession(e.isForbidden ? e.message : t('Your session has ended. Please sign in again.'));
      } else {
        user = saved.user;
        startedOffline = true;
        _set(AuthStatus.signedIn);
      }
    }
  }

  /// Throws [ApiException] or [NetworkException] for the sign-in screen to show.
  Future<void> signIn(String login, String password) async {
    final res = await api.call('login', {'username': login.trim(), 'password': password});
    final token = res['token']?.toString() ?? '';
    final userJson = res['user'];
    if (token.isEmpty || userJson is! Map) {
      throw ApiException(200, t('The server did not complete the sign-in. Please try again.'));
    }
    final signedIn = AppUser.fromJson(userJson.cast<String, dynamic>());
    api.token = token;
    await store.write(StoredSession(token, signedIn));
    user = signedIn;
    notice = null;
    startedOffline = false;
    welcomePending = signedIn.audience == Audience.client;
    _set(AuthStatus.signedIn);
  }

  Future<void> signOut() async {
    await beforeSignOut?.call();
    await _endSession(null);
  }

  /// Call when the server rejects the token (401) or the account (403).
  Future<void> sessionRejected(ApiException e) =>
      _endSession(e.isForbidden ? e.message : t('Your session has ended. Please sign in again.'));

  Future<void> _endSession(String? message) async {
    await store.clear();
    api.token = null;
    user = null;
    notice = message;
    welcomePending = false;
    _set(AuthStatus.signedOut);
  }

  void _set(AuthStatus s) {
    status = s;
    notifyListeners();
  }
}
