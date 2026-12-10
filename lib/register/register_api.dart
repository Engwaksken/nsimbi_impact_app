import 'dart:convert';

import '../api/api_client.dart';
import '../client/models.dart' show asMap;
import '../client/photo_source.dart';
import '../l10n/l10n.dart';

/// The sign-up form's choices, from the server (register_options), so the
/// app offers what the server and the loan assessment understand.
class RegisterOptions {
  const RegisterOptions({
    required this.genders,
    required this.businessTypes,
    required this.businessPeriods,
    required this.revenueRanges,
    required this.districts,
    this.passwordMinLength = 8,
    this.minAge = 18,
    this.maxAge = 100,
  });

  factory RegisterOptions.fromJson(Map<String, dynamic> j) {
    List<String> list(String k) => [for (final v in (j[k] as List? ?? const [])) v.toString()];
    return RegisterOptions(
      genders: list('genders'),
      businessTypes: list('business_types'),
      businessPeriods: list('business_periods'),
      revenueRanges: list('revenue_ranges'),
      districts: list('districts'),
      passwordMinLength: asInt(j['password_min_length'], 8),
      minAge: asInt(j['min_age'], 18),
      maxAge: asInt(j['max_age'], 100),
    );
  }

  final List<String> genders;
  final List<String> businessTypes;
  final List<String> businessPeriods;
  final List<String> revenueRanges;
  final List<String> districts;
  final int passwordMinLength;
  final int minAge;
  final int maxAge;
}

/// Photos sent with a registration, longest side in pixels: enough to read
/// an ID card, small enough for six photos on a slow line.
const registrationPhotoSize = 1200;

/// The photos, by the server's field names.
const registrationPhotoFields = ['image_url', 'license', 'id_front', 'id_back', 'business_front', 'business_inside'];
const optionalPhotoFields = {'license'};

class RegisterApi {
  RegisterApi(this.api);
  final ApiClient api;

  static const uploadTimeout = Duration(seconds: 180);

  Future<RegisterOptions> options() async => RegisterOptions.fromJson(asMap((await api.call('register_options'))['data']));

  /// Creates the account (add_client). Returns the server's message.
  Future<String> register(Map<String, String> fields, Map<String, PickedPhoto> photos) async {
    final res = await api.call(
      'add_client',
      {
        ...fields,
        for (final e in photos.entries) e.key: base64Encode(e.value.bytes),
        // This app collects the two business photos, as the existing app does.
        'business_photos': '1',
      },
      uploadTimeout,
    );
    return asString(res['message']);
  }
}

/// Uganda numbers as the server and the existing app expect: 0772123456,
/// 772123456, +256772123456 or 256772123456, with spaces allowed.
String? normaliseUgPhone(String input) {
  final digits = input.replaceAll(RegExp(r'[\s\-()]'), '');
  final m = RegExp(r'^(?:\+?256|0)?(\d{9})$').firstMatch(digits);
  return m == null ? null : '+256${m.group(1)}';
}

String normaliseNin(String input) => input.replaceAll(RegExp(r'\s+'), '').toUpperCase();

/// Age in whole years on [today].
int ageOn(DateTime born, DateTime today) {
  var age = today.year - born.year;
  if (today.month < born.month || (today.month == born.month && today.day < born.day)) age--;
  return age;
}

final _email = RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$');
final _username = RegExp(r'^[A-Za-z0-9._-]{3,60}$');

/// Step 1: personal details. Keys are the server's field names.
Map<String, String> validateRegisterStep1(Map<String, String> v, {required DateTime? dob, required RegisterOptions options, DateTime? today}) {
  final e = <String, String>{};
  if ((v['fname'] ?? '').trim().isEmpty) e['fname'] = t('First name is required');
  if ((v['lname'] ?? '').trim().isEmpty) e['lname'] = t('Last name is required');
  final username = (v['username'] ?? '').trim();
  if (username.isEmpty) {
    e['username'] = t('Username is required');
  } else if (!_username.hasMatch(username)) {
    e['username'] = t('Use 3 to 60 letters, numbers, dots, dashes or underscores.');
  }
  if ((v['gender'] ?? '').isEmpty) e['gender'] = t('Please select gender');
  if (dob == null) {
    e['dob'] = t('Date of birth is required');
  } else {
    final age = ageOn(dob, today ?? DateTime.now());
    if (age < options.minAge || age > options.maxAge) {
      e['dob'] = t('You must be {min} to {max} years old.', {'min': '${options.minAge}', 'max': '${options.maxAge}'});
    }
  }
  final phone = (v['phone'] ?? '').trim();
  if (phone.isEmpty) {
    e['phone'] = t('Phone number is required');
  } else if (normaliseUgPhone(phone) == null) {
    e['phone'] = t('Enter a valid phone number, e.g. 0772 123456.');
  }
  final email = (v['email'] ?? '').trim();
  if (email.isNotEmpty && !_email.hasMatch(email)) e['email'] = t('Enter a valid email address, or leave it empty.');
  return e;
}

/// Step 2: business, revenue, next of kin and NIN.
Map<String, String> validateRegisterStep2(Map<String, String> v, {required RegisterOptions options}) {
  final e = <String, String>{};
  if ((v['business_name'] ?? '').trim().isEmpty) e['business_name'] = t('Business name is required');
  if ((v['business_type'] ?? '').isEmpty) e['business_type'] = t('Please select business type');
  if ((v['location'] ?? '').trim().isEmpty) e['location'] = t('Village/Town is required');
  final district = (v['district'] ?? '').trim();
  if (district.isEmpty) {
    e['district'] = t('Please select district');
  } else if (options.districts.isNotEmpty && !options.districts.any((d) => d.toLowerCase() == district.toLowerCase())) {
    e['district'] = t('Choose a district from the list.');
  }
  if ((v['business_period'] ?? '').isEmpty) e['business_period'] = t('Please select business period');
  if ((v['amount_last'] ?? '').isEmpty) e['amount_last'] = t('Please choose how much you made last week');
  if ((v['amount_this'] ?? '').isEmpty) e['amount_this'] = t('Please choose how much you made this week');
  if ((v['nok_name'] ?? '').trim().isEmpty) e['nok_name'] = t('Next of kin name is required');
  final nokTel = (v['nok_tel'] ?? '').trim();
  if (nokTel.isEmpty) {
    e['nok_tel'] = t('Next of kin phone is required');
  } else if (normaliseUgPhone(nokTel) == null) {
    e['nok_tel'] = t('Invalid next of kin phone number');
  }
  if ((v['nok_rel'] ?? '').trim().isEmpty) e['nok_rel'] = t('Relationship is required');
  final nin = normaliseNin(v['nin'] ?? '');
  if (nin.isEmpty) {
    e['nin'] = t('National ID is required');
  } else if (!RegExp(r'^[A-Z0-9]{14}$').hasMatch(nin)) {
    e['nin'] = t('The NIN must be exactly 14 letters and numbers, as on your National ID.');
  }
  return e;
}

/// Step 3: photos and password.
Map<String, String> validateRegisterStep3({
  required Map<String, PickedPhoto?> photos,
  required String password,
  required String confirm,
  required RegisterOptions options,
}) {
  final e = <String, String>{};
  for (final f in registrationPhotoFields) {
    if (!optionalPhotoFields.contains(f) && photos[f] == null) e[f] = t('Please add this photo.');
  }
  if (password.isEmpty) {
    e['password'] = t('Password is required');
  } else if (password.length < options.passwordMinLength) {
    e['password'] = t('Use at least {min} characters.', {'min': '${options.passwordMinLength}'});
  } else if (utf8.encode(password).length > 72) {
    e['password'] = t('Use at most 72 characters.');
  }
  if (e['password'] == null && confirm != password) e['confirm'] = t('Passwords do not match');
  return e;
}

/// Step for each server field, so a server refusal opens the right step.
int stepOfField(String field) => switch (field) {
  'fname' || 'lname' || 'username' || 'gender' || 'dob' || 'phone' || 'email' => 0,
  'password' || 'image_url' || 'license' || 'id_front' || 'id_back' || 'business_front' || 'business_inside' => 2,
  _ => 1,
};
