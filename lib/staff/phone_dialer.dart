import 'package:flutter/services.dart';

/// Opens the phone's dialer with a number filled in (MainActivity.kt,
/// channel nsimbi/phone). The officer presses call; the app never calls.
abstract class PhoneDialer {
  /// False when the phone cannot dial: then the caller copies the number.
  Future<bool> dial(String number);
}

class DevicePhoneDialer implements PhoneDialer {
  static const _channel = MethodChannel('nsimbi/phone');

  @override
  Future<bool> dial(String number) async {
    try {
      return await _channel.invokeMethod<bool>('dial', {'number': number}) ?? false;
    } on MissingPluginException {
      return false; // iOS: not built yet
    } on PlatformException {
      return false;
    }
  }
}
