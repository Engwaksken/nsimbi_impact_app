import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';

import '../api/api_client.dart';
import 'models.dart';
import 'outreach_api.dart';

/// A random version-4 UUID: the trip's client_key. Made once per trip and
/// reused on every retry, so the server stores the trip at most once.
String newClientKey([Random? random]) {
  final r = random ?? Random.secure();
  final b = List<int>.generate(16, (_) => r.nextInt(256));
  b[6] = (b[6] & 0x0f) | 0x40;
  b[8] = (b[8] & 0x3f) | 0x80;
  final h = b.map((x) => x.toRadixString(16).padLeft(2, '0')).join();
  return '${h.substring(0, 8)}-${h.substring(8, 12)}-${h.substring(12, 16)}-${h.substring(16, 20)}-${h.substring(20)}';
}

enum PendingState { waiting, rejected }

/// A trip saved on this phone that the server has not confirmed yet.
class PendingTrip {
  PendingTrip({
    required this.ownerId,
    required this.payload,
    required this.savedAt,
    this.state = PendingState.waiting,
    this.error,
    Map<String, String>? fieldErrors,
  }) : fieldErrors = fieldErrors ?? {};

  /// The officer who recorded it. Only sent while that officer is signed in.
  final int ownerId;
  final Map<String, dynamic> payload;
  final DateTime savedAt;
  PendingState state;
  String? error;
  Map<String, String> fieldErrors;

  String get clientKey => payload['client_key'] as String;
  int get amount => asInt(payload['amount']);
  String get transport => asString(payload['transport']);
  String get destination => asString(payload['destination']);
  DateTime get tripAt => parseDateTime(asString(payload['trip_at'])) ?? savedAt;

  Map<String, dynamic> toJson() => {
        'owner_id': ownerId,
        'payload': payload,
        'saved_at': savedAt.toIso8601String(),
        'state': state.name,
        'error': error,
        'field_errors': fieldErrors,
      };

  factory PendingTrip.fromJson(Map<String, dynamic> j) => PendingTrip(
        ownerId: asInt(j['owner_id']),
        payload: (j['payload'] as Map).cast<String, dynamic>(),
        savedAt: DateTime.tryParse(asString(j['saved_at'])) ?? DateTime.now(),
        state: j['state'] == 'rejected' ? PendingState.rejected : PendingState.waiting,
        error: j['error']?.toString(),
        fieldErrors: (j['field_errors'] as Map?)?.map((k, v) => MapEntry(k.toString(), v.toString())),
      );
}

/// Reads and writes the queue file.
abstract class QueueStorage {
  Future<String?> load();
  Future<void> save(String contents);
}

class FileQueueStorage implements QueueStorage {
  Future<File> _file() async {
    final dir = await getApplicationSupportDirectory();
    return File('${dir.path}${Platform.pathSeparator}pending_trips.json');
  }

  @override
  Future<String?> load() async {
    final f = await _file();
    return await f.exists() ? f.readAsString() : null;
  }

  @override
  Future<void> save(String contents) async {
    // Write a temporary file and rename it, so a crash never leaves half a file.
    final f = await _file();
    final tmp = File('${f.path}.tmp');
    await tmp.writeAsString(contents, flush: true);
    await tmp.rename(f.path);
  }
}

class MemoryQueueStorage implements QueueStorage {
  String? contents;
  @override
  Future<String?> load() async => contents;
  @override
  Future<void> save(String c) async => contents = c;
}

enum SendOutcome {
  /// The server stored it (or already had it): removed from the queue.
  saved,

  /// No connection: kept, marked pending.
  offline,

  /// The server refused the data (422): kept, marked for fixing.
  rejected,

  /// The server refused the session (401/403): kept; sign in again.
  signedOut,

  /// Another server error: kept, pending.
  failed,
}

class SendResult {
  const SendResult(this.outcome, {this.log, this.error, this.fieldErrors = const {}, this.authError});
  final SendOutcome outcome;
  final TravelLog? log;
  final String? error;
  final Map<String, String> fieldErrors;
  final ApiException? authError;
}

/// Trips waiting to reach the server. A trip is written here before the
/// first attempt to send it and only removed once the server confirms it, so
/// nothing is lost if the app closes mid-request; the client_key stops a
/// trip from being stored twice however many times it is sent.
class TripQueue extends ChangeNotifier {
  TripQueue(this._storage);

  final QueueStorage _storage;
  final List<PendingTrip> _items = [];
  bool _loaded = false;
  bool _syncing = false;

  bool get syncing => _syncing;

  List<PendingTrip> forOwner(int ownerId) =>
      List.unmodifiable(_items.where((t) => t.ownerId == ownerId).toList()..sort((a, b) => b.tripAt.compareTo(a.tripAt)));

  int waitingCount(int ownerId) => _items.where((t) => t.ownerId == ownerId).length;

  Future<void> load() async {
    if (_loaded) return;
    _loaded = true;
    try {
      final raw = await _storage.load();
      if (raw != null && raw.isNotEmpty) {
        for (final j in (jsonDecode(raw) as List)) {
          _items.add(PendingTrip.fromJson((j as Map).cast<String, dynamic>()));
        }
      }
    } catch (e) {
      debugPrint('Pending trips could not be read: $e');
    }
    notifyListeners();
  }

  Future<void> _persist() async {
    await _storage.save(jsonEncode([for (final t in _items) t.toJson()]));
    notifyListeners();
  }

  /// Keeps the trip on the phone (replacing one with the same client_key).
  Future<void> put(PendingTrip trip) async {
    await load();
    _items.removeWhere((t) => t.clientKey == trip.clientKey);
    _items.add(trip);
    await _persist();
  }

  Future<void> remove(String clientKey) async {
    _items.removeWhere((t) => t.clientKey == clientKey);
    await _persist();
  }

  /// Saves the trip on the phone, then tries to send it once.
  Future<SendResult> submit(OutreachApi api, PendingTrip trip) async {
    await put(trip);
    return _send(api, trip);
  }

  Future<SendResult> _send(OutreachApi api, PendingTrip trip) async {
    try {
      final r = await api.addTravelLog(trip.payload);
      await remove(trip.clientKey);
      return SendResult(SendOutcome.saved, log: r.log);
    } on NetworkException catch (e) {
      trip
        ..state = PendingState.waiting
        ..error = null;
      await _persist();
      return SendResult(SendOutcome.offline, error: e.message);
    } on ApiException catch (e) {
      if (e.isUnauthorized || e.isForbidden) {
        return SendResult(SendOutcome.signedOut, error: e.message, authError: e);
      }
      if (e.isValidation) {
        trip
          ..state = PendingState.rejected
          ..error = e.message
          ..fieldErrors = Map.of(e.fieldErrors);
        await _persist();
        return SendResult(SendOutcome.rejected, error: e.message, fieldErrors: e.fieldErrors);
      }
      trip
        ..state = PendingState.waiting
        ..error = e.message;
      await _persist();
      return SendResult(SendOutcome.failed, error: e.message);
    }
  }

  /// Sends this officer's waiting trips, oldest first. Stops at the first
  /// connection or session problem. Only one sync runs at a time.
  /// Returns how many were saved.
  Future<({int saved, SendResult? stoppedBy})> sync(OutreachApi api, int ownerId) async {
    await load();
    if (_syncing) return (saved: 0, stoppedBy: null);
    _syncing = true;
    notifyListeners();
    var saved = 0;
    SendResult? stopped;
    try {
      final waiting = _items.where((t) => t.ownerId == ownerId && t.state == PendingState.waiting).toList()
        ..sort((a, b) => a.savedAt.compareTo(b.savedAt));
      for (final trip in waiting) {
        final r = await _send(api, trip);
        if (r.outcome == SendOutcome.saved) {
          saved++;
        } else if (r.outcome == SendOutcome.offline || r.outcome == SendOutcome.signedOut) {
          stopped = r;
          break;
        }
      }
    } finally {
      _syncing = false;
      notifyListeners();
    }
    return (saved: saved, stoppedBy: stopped);
  }
}
