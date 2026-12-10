import 'package:flutter/material.dart';

import 'api/api_client.dart';
import 'app.dart';
import 'auth/auth_controller.dart';
import 'auth/session_store.dart';
import 'config.dart';
import 'l10n/l10n.dart';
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
  );
  // Read the language first so the first screen already shows in it.
  await services.language.load();
  services.trips.load();
  services.auth.start();
  runApp(NsimbiApp(services: services));
}
