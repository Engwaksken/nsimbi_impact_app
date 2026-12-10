import 'package:flutter/widgets.dart';

import 'api/api_client.dart';
import 'auth/auth_controller.dart';
import 'staff/outreach_api.dart';
import 'staff/trip_queue.dart';

/// The app's shared objects, made available to every screen.
class Services {
  Services({required this.api, required this.auth, required this.trips}) : outreach = OutreachApi(api);

  final ApiClient api;
  final AuthController auth;
  final TripQueue trips;
  final OutreachApi outreach;
}

class ServicesScope extends InheritedWidget {
  const ServicesScope({super.key, required this.services, required super.child});
  final Services services;

  static Services of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<ServicesScope>()!.services;

  @override
  bool updateShouldNotify(ServicesScope oldWidget) => services != oldWidget.services;
}
