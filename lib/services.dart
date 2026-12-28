import 'package:flutter/widgets.dart';

import 'api/api_client.dart';
import 'audio/voice_guide.dart';
import 'auth/auth_controller.dart';
import 'auth/first_run.dart';
import 'backoffice/backoffice_api.dart';
import 'client/client_api.dart';
import 'client/photo_source.dart';
import 'client/speech.dart';
import 'l10n/l10n.dart';
import 'notifications/push_controller.dart';
import 'notifications/push_messaging.dart';
import 'staff/outreach_api.dart';
import 'staff/phone_dialer.dart';
import 'staff/trip_queue.dart';
import 'startup/startup_api.dart';

/// The app's shared objects, made available to every screen.
class Services {
  Services({
    required this.api,
    required this.auth,
    required this.trips,
    PhotoSource? photos,
    SpeechInput? speech,
    LanguageController? language,
    PhoneDialer? dialer,
    FirstRunController? firstRun,
    VoiceGuide? voice,
    PushMessaging? push,
  }) : outreach = OutreachApi(api),
       language = language ?? LanguageController(),
       client = ClientApi(api),
       startup = StartupApi(api),
       eso = EsoApi(api),
       backOffice = BackOfficeApi(api),
       photos = photos ?? DevicePhotoSource(),
       speech = speech ?? DeviceSpeechInput(),
       dialer = dialer ?? DevicePhoneDialer(),
       firstRun = firstRun ?? (FirstRunController(MemoryFirstRunStore())..introSeen = true),
       voice = voice ?? VoiceGuide(SilentSpeaker()),
       push = PushController(api: api, auth: auth, messaging: push ?? NoPushMessaging());

  final ApiClient api;
  final AuthController auth;
  final TripQueue trips;
  final OutreachApi outreach;
  final ClientApi client;
  final StartupApi startup;
  final EsoApi eso;
  final BackOfficeApi backOffice;
  final PhotoSource photos;
  final SpeechInput speech;
  final LanguageController language;
  final PhoneDialer dialer;
  final FirstRunController firstRun;
  final VoiceGuide voice;
  final PushController push;
}

class ServicesScope extends InheritedWidget {
  const ServicesScope({super.key, required this.services, required super.child});
  final Services services;

  static Services of(BuildContext context) => context.dependOnInheritedWidgetOfExactType<ServicesScope>()!.services;

  @override
  bool updateShouldNotify(ServicesScope oldWidget) => services != oldWidget.services;
}
