import 'package:flutter/material.dart';

import 'api/api_client.dart';
import 'app.dart';
import 'auth/auth_controller.dart';
import 'auth/session_store.dart';
import 'config.dart';
import 'services.dart';
import 'staff/trip_queue.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  final api = ApiClient(endpoint: AppConfig.apiUri);
  final services = Services(
    api: api,
    auth: AuthController(api: api, store: SecureSessionStore()),
    trips: TripQueue(FileQueueStorage()),
  );
  services.trips.load();
  services.auth.start();
  runApp(NsimbiApp(services: services));
}
