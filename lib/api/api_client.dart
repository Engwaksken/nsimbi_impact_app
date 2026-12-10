import 'dart:async';
import 'dart:convert';
import 'dart:io';

import '../l10n/l10n.dart';

/// A raw HTTP answer, so tests can stand in for the network.
class RawResponse {
  const RawResponse(this.statusCode, this.body);
  final int statusCode;
  final String body;
}

typedef HttpPost = Future<RawResponse> Function(Uri uri, Map<String, String> headers, String body);

/// The request did not reach the server, or no answer came back in time.
/// The server may or may not have acted on it.
class NetworkException implements Exception {
  NetworkException([String? message]) : message = message ?? t('No connection to the server. Check your internet and try again.');
  final String message;
  @override
  String toString() => message;
}

/// The server answered with an error.
class ApiException implements Exception {
  const ApiException(this.statusCode, this.message, {this.code, this.fieldErrors = const {}, this.data});
  final int statusCode;
  final String message;

  /// validation, conflict, not_found or server (outreach actions only).
  final String? code;

  /// Field name => message, for 422 answers.
  final Map<String, String> fieldErrors;
  final Map<String, dynamic>? data;

  bool get isUnauthorized => statusCode == 401;
  bool get isForbidden => statusCode == 403;
  bool get isValidation => statusCode == 422;
  bool get isConflict => statusCode == 409;

  @override
  String toString() => message;
}

/// Talks to the PHP backend: POST {base}api.php with a JSON body holding
/// `action`, and the bearer token when signed in.
class ApiClient {
  ApiClient({required this.endpoint, HttpPost? post, this.timeout = const Duration(seconds: 30)}) : _post = post ?? _ioPost;

  final Uri endpoint;
  final Duration timeout;
  final HttpPost _post;
  String? token;

  /// [timeout] overrides the default, e.g. for photo uploads on a slow line.
  Future<Map<String, dynamic>> call(String action, [Map<String, dynamic> body = const {}, Duration? timeout]) async {
    final headers = <String, String>{
      'Content-Type': 'application/json; charset=utf-8',
      'Accept': 'application/json',
      if (token != null) 'Authorization': 'Bearer $token',
    };
    final payload = jsonEncode({...body, 'action': action});

    RawResponse res;
    try {
      res = await _post(endpoint, headers, payload).timeout(timeout ?? this.timeout);
    } on TimeoutException {
      throw NetworkException(t('The server took too long to answer. Try again.'));
    } on SocketException {
      throw NetworkException();
    } on HttpException {
      throw NetworkException();
    } on HandshakeException {
      throw NetworkException(t('A secure connection to the server could not be made.'));
    }

    Map<String, dynamic> json;
    try {
      final decoded = jsonDecode(res.body);
      json = decoded is Map<String, dynamic> ? decoded : <String, dynamic>{};
    } on FormatException {
      json = <String, dynamic>{};
    }

    final ok = res.statusCode >= 200 && res.statusCode < 300;
    final statusText = json['status']?.toString().toLowerCase();
    final success = json['success'] == true || statusText == 'success';
    if (ok && success) {
      return json;
    }
    if (ok && json.isEmpty) {
      throw ApiException(res.statusCode, t('The server sent an answer the app could not read.'), code: 'server');
    }

    final errors = <String, String>{};
    final rawErrors = json['errors'];
    if (rawErrors is Map) {
      rawErrors.forEach((k, v) => errors[k.toString()] = v.toString());
    }
    final data = json['data'];
    throw ApiException(
      res.statusCode,
      _messageFor(res.statusCode, json['message']?.toString()),
      code: json['code']?.toString(),
      fieldErrors: errors,
      data: data is Map<String, dynamic> ? data : null,
    );
  }

  static String _messageFor(int status, String? message) {
    if (message != null && message.trim().isNotEmpty) return message;
    if (status == 401) return t('Please sign in again.');
    if (status == 403) return t('This account cannot use this feature.');
    if (status >= 500) return t('Something went wrong on the server. Please try again.');
    return t('The request was not accepted (error {code}).', {'code': status});
  }

  static Future<RawResponse> _ioPost(Uri uri, Map<String, String> headers, String body) async {
    final client = HttpClient()..connectionTimeout = const Duration(seconds: 20);
    try {
      final req = await client.postUrl(uri);
      headers.forEach(req.headers.set);
      req.add(utf8.encode(body));
      final res = await req.close();
      final text = await res.transform(utf8.decoder).join();
      return RawResponse(res.statusCode, text);
    } finally {
      client.close();
    }
  }
}

/// Values may arrive as numbers or strings (the API uses JSON_NUMERIC_CHECK).
int asInt(dynamic v, [int fallback = 0]) {
  if (v is int) return v;
  if (v is num) return v.round();
  if (v is String) return int.tryParse(v.trim()) ?? double.tryParse(v.trim())?.round() ?? fallback;
  return fallback;
}

int? asIntOrNull(dynamic v) => v == null || (v is String && v.trim().isEmpty) ? null : asInt(v);

double asDouble(dynamic v, [double fallback = 0]) {
  if (v is num) return v.toDouble();
  if (v is String) return double.tryParse(v.trim()) ?? fallback;
  return fallback;
}

String asString(dynamic v) => v == null ? '' : v.toString();
