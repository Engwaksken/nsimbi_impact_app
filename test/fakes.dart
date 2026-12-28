import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:nsimbi_impact/audio/voice_guide.dart';
import 'package:nsimbi_impact/api/api_client.dart';
import 'package:nsimbi_impact/auth/auth_controller.dart';
import 'package:nsimbi_impact/auth/session_store.dart';
import 'package:nsimbi_impact/client/photo_source.dart';
import 'package:nsimbi_impact/client/speech.dart';
import 'package:nsimbi_impact/l10n/l10n.dart';
import 'package:nsimbi_impact/notifications/push_messaging.dart';
import 'package:nsimbi_impact/services.dart';
import 'package:nsimbi_impact/staff/phone_dialer.dart';
import 'package:nsimbi_impact/staff/trip_queue.dart';

/// One recorded request.
class SentRequest {
  SentRequest(this.headers, this.body);
  final Map<String, String> headers;
  final Map<String, dynamic> body;
  String get action => body['action'] as String;
}

typedef Handler = RawResponse Function(SentRequest req);

/// A scripted stand-in for api.php. Unknown actions answer 400.
class FakeBackend {
  final List<SentRequest> requests = [];
  final Map<String, Handler> handlers = {};

  /// When true every request fails as if there were no signal.
  bool offline = false;

  /// Trips the fake server has stored, by client_key (idempotent like the real one).
  final Map<String, Map<String, dynamic>> storedTrips = {};

  Future<RawResponse> post(Uri uri, Map<String, String> headers, String body) async {
    final req = SentRequest(headers, jsonDecode(body) as Map<String, dynamic>);
    requests.add(req);
    if (offline) throw const SocketException('offline');
    final h = handlers[req.action];
    if (h == null) return json(400, {'status': 'error', 'message': 'Invalid action'});
    return h(req);
  }

  List<SentRequest> sent(String action) => requests.where((r) => r.action == action).toList();

  static RawResponse json(int code, Map<String, dynamic> body) => RawResponse(code, jsonEncode(body));

  static RawResponse ok(Map<String, dynamic> data, [int code = 200]) =>
      json(code, {'status': 'success', 'success': true, 'data': data});

  static Map<String, dynamic> user(int id, int role, String audience, [String fname = 'Test']) =>
      {'id': id, 'role': role, 'audience': audience, 'username': 'u$id', 'email': 'u$id@example.test', 'fname': fname, 'lname': 'User'};

  void loginAs(int id, int role, String audience, [String fname = 'Test']) {
    handlers['login'] = (_) => json(200, {'status': 'success', 'token': 'tok-$id', 'user': user(id, role, audience, fname)});
    handlers['whoami'] = (_) => ok(user(id, role, audience, fname));
  }

  /// A server that stores trips idempotently, like officer_add_travel_log.
  void acceptTrips() {
    handlers['officer_add_travel_log'] = (req) {
      final key = req.body['client_key'] as String;
      final dup = storedTrips.containsKey(key);
      storedTrips.putIfAbsent(key, () => req.body);
      final first = storedTrips[key]!;
      return ok({
        'duplicate': dup,
        'log': {
          'id': storedTrips.keys.toList().indexOf(key) + 1,
          'client_key': key,
          'trip_at': first['trip_at'],
          'amount': first['amount'],
          'transport': first['transport'],
          'destination': first['destination'],
        },
      }, dup ? 200 : 201);
    };
  }

  void emptyOfficerData() {
    handlers['officer_outreach_options'] = (_) => ok({});
    handlers['officer_get_plan'] = (req) => ok({'week_start': '2026-12-07', 'editable': true, 'plan': null});
    handlers['officer_get_travel_logs'] = (_) => ok({'logs': [], 'has_more': false, 'trip_count': 0, 'total_amount': 0});
  }
}

class TestRig {
  TestRig({StoredSession? session, VoiceGuide? voice}) {
    store.session = session;
    api = ApiClient(endpoint: Uri.parse('https://test.invalid/api.php'), post: backend.post);
    services = Services(api: api, auth: AuthController(api: api, store: store), trips: TripQueue(queueStorage), photos: photos, speech: speech, language: LanguageController(languageStore), dialer: dialer, voice: voice, push: push);
  }

  final backend = FakeBackend();
  final store = MemorySessionStore();
  final queueStorage = MemoryQueueStorage();
  final photos = FakePhotoSource();
  final speech = FakeSpeech();
  final languageStore = MemoryLanguageStore();
  final dialer = FakeDialer();
  final push = FakePush();
  late final ApiClient api;
  late final Services services;
}

/// Hands back a small fixed "photo" instead of opening the camera.
class FakePhotoSource implements PhotoSource {
  PickedPhoto? next = PickedPhoto(onePixelPng, 'slip.png');

  /// A real 1x1 PNG, so previews decode.
  static final onePixelPng = base64Decode('iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNkYPhfDwAChwGA60e6kgAAAABJRU5ErkJggg==');
  final List<bool> requests = [];
  final List<({bool front, int maxSize})> options = [];

  @override
  Future<PickedPhoto?> pick({required bool camera, bool front = false, int maxSize = 2000}) async {
    requests.add(camera);
    options.add((front: front, maxSize: maxSize));
    return next;
  }
}

/// Stands in for the phone's speech screen.
class FakeSpeech implements SpeechInput {
  bool isAvailable = true;
  String? next = 'sold 2 bags of rice 20000';
  final List<String> locales = [];

  @override
  Future<bool> available() async => isAvailable;

  @override
  Future<String?> listen({required String locale, String? prompt}) async {
    locales.add(locale);
    return next;
  }
}

class MemoryLanguageStore implements LanguageStore {
  String? code;
  @override
  Future<String?> read() async => code;
  @override
  Future<void> write(String c) async => code = c;
}

class FakeDialer implements PhoneDialer {
  /// False acts like a phone that cannot dial (the app copies the number).
  bool canDial = true;
  final List<String> dialled = [];
  @override
  Future<bool> dial(String number) async {
    dialled.add(number);
    return canDial;
  }
}

/// Stands in for Firebase. Off unless [on] is set.
class FakePush implements PushMessaging {
  bool on = false;
  int asked = 0;
  bool deleted = false;
  final changes = StreamController<String>.broadcast();
  final notes = StreamController<PushNote>.broadcast();

  @override
  Future<bool> start() async => on;
  @override
  Future<bool> askPermission() async => ++asked > 0;
  @override
  Future<String?> token() async => 'phone-code-1';
  @override
  Future<void> deleteToken() async => deleted = true;
  @override
  Stream<String> get tokenChanges => changes.stream;
  @override
  Stream<PushNote> get arrivals => notes.stream;
}
