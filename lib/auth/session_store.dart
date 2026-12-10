import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import 'user.dart';

class StoredSession {
  const StoredSession(this.token, this.user);
  final String token;
  final AppUser user;
}

/// Where the sign-in token is kept between launches.
abstract class SessionStore {
  Future<StoredSession?> read();
  Future<void> write(StoredSession session);
  Future<void> clear();
}

/// Android Keystore / iOS Keychain, via flutter_secure_storage.
class SecureSessionStore implements SessionStore {
  SecureSessionStore([FlutterSecureStorage? storage]) : _storage = storage ?? const FlutterSecureStorage();

  final FlutterSecureStorage _storage;
  static const _tokenKey = 'auth_token';
  static const _userKey = 'auth_user';

  @override
  Future<StoredSession?> read() async {
    try {
      final token = await _storage.read(key: _tokenKey);
      final user = await _storage.read(key: _userKey);
      if (token == null || token.isEmpty || user == null) return null;
      return StoredSession(token, AppUser.fromJson(jsonDecode(user) as Map<String, dynamic>));
    } catch (_) {
      // Unreadable (e.g. restored from a backup on another phone): sign in again.
      await clear();
      return null;
    }
  }

  @override
  Future<void> write(StoredSession session) async {
    await _storage.write(key: _tokenKey, value: session.token);
    await _storage.write(key: _userKey, value: jsonEncode(session.user.toJson()));
  }

  @override
  Future<void> clear() async {
    await _storage.delete(key: _tokenKey);
    await _storage.delete(key: _userKey);
  }
}

/// For tests.
class MemorySessionStore implements SessionStore {
  StoredSession? session;
  @override
  Future<StoredSession?> read() async => session;
  @override
  Future<void> write(StoredSession s) async => session = s;
  @override
  Future<void> clear() async => session = null;
}
