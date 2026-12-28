import 'package:flutter/material.dart';

import 'api/api_client.dart';
import 'app.dart';
import 'audio/online_recordings.dart';
import 'audio/recordings.dart';
import 'audio/voice_guide.dart';
import 'auth/auth_controller.dart';
import 'auth/first_run.dart';
import 'auth/session_store.dart';
import 'config.dart';
import 'l10n/l10n.dart';
import 'notifications/push_messaging.dart';
import 'services.dart';
import 'staff/trip_queue.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final api = ApiClient(endpoint: AppConfig.apiUri);
  final services = Services(
    api: api,
    auth: AuthController(api: api, store: SecureSessionStore()),
    trips: TripQueue(FileQueueStorage()),
    language: LanguageController(FileLanguageStore()),
    firstRun: FirstRunController(FileFirstRunStore()),
    voice: VoiceGuide(DeviceSpeaker(), FileSpeakerStore(), recordings, OnlineRecordings(AppConfig.voiceUri)),
    push: FirebasePushMessaging(),
  );
  // Read the language first so the first screen already shows in it.
  await services.language.load();
  services.trips.load();
  services.firstRun.load();
  services.voice.load();
  services.auth.start(minimumSplash: const Duration(milliseconds: 1200));
  runApp(NsimbiApp(services: services));
}
