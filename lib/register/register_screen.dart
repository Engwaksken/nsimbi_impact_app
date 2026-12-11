import 'package:flutter/material.dart';

import '../api/api_client.dart';
import '../audio/speaker_button.dart';
import '../client/photo_field.dart';
import '../client/photo_source.dart';
import '../l10n/l10n.dart';
import '../services.dart';
import '../theme.dart';
import '../ui/brand.dart';
import '../ui/common.dart';
import '../ui/district_field.dart';
import 'register_api.dart';

/// Sign-up in three steps, as in the existing app (Register, Next, Last):
/// personal details; business, revenue, next of kin and NIN; photos and
/// password. Nothing is sent until the last step; the account exists only
/// when the server says so.
class RegisterScreen extends StatefulWidget {
  const RegisterScreen({super.key});

  @override
  State<RegisterScreen> createState() => _RegisterScreenState();
}

class _RegisterScreenState extends State<RegisterScreen> {
  static const _textFields = [
    'fname', 'lname', 'username', 'phone', 'email', //
    'business_name', 'location', 'district', 'nok_name', 'nok_tel', 'nok_rel', 'nin', 'dob',
  ];
  final Map<String, TextEditingController> _c = {for (final f in _textFields) f: TextEditingController()};
  final _password = TextEditingController();
  final _confirm = TextEditingController();
  final Map<String, String> _choice = {};
  final Map<String, PickedPhoto?> _photos = {};
  final _scroll = ScrollController();

  RegisterOptions? _options;
  String? _loadError;
  int _step = 0;
  Map<String, String> _errors = {};
  String? _formError;
  bool _sending = false;
  bool _hidePassword = true;

  /// The last send lost its connection, so the account may exist already.
  bool _mayExist = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _loadOptions());
  }

  @override
  void dispose() {
    for (final c in _c.values) {
      c.dispose();
    }
    _password.dispose();
    _confirm.dispose();
    _scroll.dispose();
    super.dispose();
  }

  Future<void> _loadOptions() async {
    setState(() => _loadError = null);
    try {
      final o = await RegisterApi(ServicesScope.of(context).api).options();
      if (!mounted) return;
      setState(() {
        _options = o;
        // Female is chosen to start with (most members are women); it can be changed.
        if (o.genders.contains('Female')) _choice.putIfAbsent('gender', () => 'Female');
      });
    } catch (e) {
      if (mounted) setState(() => _loadError = describeError(context, e));
    }
  }

  String _v(String f) => _c[f]?.text.trim() ?? _choice[f] ?? '';

  Map<String, String> get _values => {
    for (final f in _textFields) f: _v(f),
    for (final e in _choice.entries) e.key: e.value,
  };

  /// DD-MM-YYYY (or with / or .), as typed or picked.
  DateTime? get _dob {
    final m = RegExp(r'^(\d{1,2})[-/.](\d{1,2})[-/.](\d{4})$').firstMatch(_v('dob'));
    if (m == null) return null;
    final d = int.parse(m.group(1)!), mo = int.parse(m.group(2)!), y = int.parse(m.group(3)!);
    final date = DateTime(y, mo, d);
    return date.day == d && date.month == mo && date.year == y ? date : null;
  }

  String _two(int n) => n.toString().padLeft(2, '0');

  void _toTop() {
    if (_scroll.hasClients) _scroll.animateTo(0, duration: const Duration(milliseconds: 250), curve: Curves.easeOut);
  }

  Map<String, String> _check(int step) {
    final o = _options!;
    return switch (step) {
      0 => validateRegisterStep1(_values, dob: _dob, options: o),
      1 => validateRegisterStep2(_values, options: o),
      _ => validateRegisterStep3(photos: _photos, password: _password.text, confirm: _confirm.text, options: o),
    };
  }

  void _next() {
    final errors = _check(_step);
    setState(() {
      _errors = errors;
      _formError = errors.isEmpty ? null : t('Please check the highlighted fields.');
      if (errors.isEmpty) _step++;
    });
    _toTop();
  }

  void _back() {
    if (_sending) return;
    if (_step == 0) {
      Navigator.of(context).pop();
      return;
    }
    setState(() {
      _step--;
      _errors = {};
      _formError = null;
    });
    _toTop();
  }

  Future<void> _submit() async {
    final errors = _check(2);
    if (errors.isNotEmpty) {
      setState(() {
        _errors = errors;
        _formError = t('Please check the highlighted fields.');
      });
      _toTop();
      return;
    }
    final dob = _dob!;
    final v = _values;
    final fields = {
      ...v,
      'phone': normaliseUgPhone(v['phone']!)!,
      'nok_tel': normaliseUgPhone(v['nok_tel']!)!,
      'nin': normaliseNin(v['nin']!),
      'dob': '${_two(dob.day)}-${_two(dob.month)}-${dob.year}',
      'password': _password.text,
    };
    final photos = {for (final e in _photos.entries) if (e.value != null) e.key: e.value!};
    setState(() {
      _sending = true;
      _formError = null;
      _errors = {};
    });
    try {
      await RegisterApi(ServicesScope.of(context).api).register(fields, photos);
      if (!mounted) return;
      setState(() => _sending = false);
      await showDialog<void>(
        context: context,
        barrierDismissible: false,
        builder: (c) => AlertDialog(
          icon: const Icon(Icons.check_circle, color: Brand.greenDark, size: 48),
          title: Text(t('Registration Successful')),
          content: Text(t('Your account has been created. You can now log in with your username and password.')),
          actions: [FilledButton(key: const Key('reg-done'), onPressed: () => Navigator.pop(c), child: Text(t('Log In')))],
        ),
      );
      if (mounted) Navigator.of(context).pop(_v('username'));
    } on ApiException catch (e) {
      if (!mounted) return;
      _serverRefused(e);
    } on NetworkException catch (e) {
      if (!mounted) return;
      setState(() {
        _sending = false;
        _mayExist = true;
        _formError = '${e.message} ${t('We could not confirm your registration. Try signing in with your username and password first; if that does not work, send again.')}';
      });
      _toTop();
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _sending = false;
        _formError = describeError(context, e);
      });
      _toTop();
    }
  }

  /// Puts a refusal on its field and opens that step.
  void _serverRefused(ApiException e) {
    final errors = Map<String, String>.from(e.fieldErrors);
    if (e.statusCode == 409) {
      // Duplicates come as a message only.
      final m = e.message.toLowerCase();
      final field = m.contains('username')
          ? 'username'
          : m.contains('email')
          ? 'email'
          : m.contains('phone')
          ? 'phone'
          : m.contains('nin')
          ? 'nin'
          : null;
      if (field != null) errors[field] = e.message;
    }
    final steps = errors.keys.map(stepOfField).toList()..sort();
    setState(() {
      _sending = false;
      _errors = errors;
      if (steps.isNotEmpty) _step = steps.first;
      _formError = e.statusCode == 409 && _mayExist
          ? t('Your account was probably created on the first try. Go back and sign in with your username and password.')
          : e.message;
    });
    _toTop();
  }

  /* ------------------------------------------------------------ fields */

  Widget _text(String f, String label, {IconData? icon, TextInputType? keyboard, String? helper, String? prefix, TextCapitalization caps = TextCapitalization.words}) =>
      Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: SpokenField(
          prompt: f,
          child: TextField(
          key: Key('reg-$f'),
          controller: _c[f],
          enabled: !_sending,
          keyboardType: keyboard,
          textCapitalization: caps,
          decoration: InputDecoration(
            labelText: label,
            helperText: helper,
            prefixText: prefix,
            prefixIcon: icon == null ? null : Icon(icon),
            errorText: _errors[f],
            errorMaxLines: 3,
          ),
          onChanged: (_) => setState(() => _errors.remove(f)),
        ),
        ),
      );

  Widget _dropdown(String f, String label, List<String> items, {IconData? icon}) => Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: SpokenTap(
      prompt: f,
      child: DropdownButtonFormField<String>(
      key: Key('reg-$f'),
      initialValue: _choice[f],
      isExpanded: true,
      decoration: InputDecoration(labelText: label, prefixIcon: icon == null ? null : Icon(icon), errorText: _errors[f]),
      items: [for (final i in items) DropdownMenuItem(value: i, child: Text(i, overflow: TextOverflow.ellipsis))],
      onChanged: _sending
          ? null
          : (v) => setState(() {
              if (v != null) _choice[f] = v;
              _errors.remove(f);
            }),
    ),
    ),
  );

  Future<void> _pickDob() async {
    final o = _options!;
    final today = DateTime.now();
    final last = DateTime(today.year - o.minAge, today.month, today.day);
    final first = DateTime(today.year - o.maxAge, today.month, today.day);
    final current = _dob;
    final picked = await showDatePicker(
      context: context,
      initialDate: current != null && !current.isBefore(first) && !current.isAfter(last) ? current : DateTime(today.year - 30, 1, 1),
      firstDate: first,
      lastDate: last,
      initialEntryMode: DatePickerEntryMode.calendarOnly,
      helpText: t('Date of birth (Day / Month / Year)'),
    );
    if (picked != null) {
      setState(() {
        _c['dob']!.text = '${_two(picked.day)}-${_two(picked.month)}-${picked.year}';
        _errors.remove('dob');
      });
    }
  }

  Widget _card(String title, IconData icon, List<Widget> children) => Padding(
    padding: const EdgeInsets.only(bottom: 16),
    child: Card(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                IconCircle(icon, size: 40),
                const SizedBox(width: 12),
                Expanded(child: Text(title, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700))),
              ],
            ),
            const SizedBox(height: 16),
            ...children,
          ],
        ),
      ),
    ),
  );

  Widget _photo(String f, String label, {String? hint, bool front = false}) => Padding(
    padding: const EdgeInsets.only(bottom: 16),
    child: SpokenTap(
      prompt: f,
      child: PhotoField(
      key: Key('reg-photo-$f'),
      keyPrefix: '$f-',
      label: label,
      hint: hint,
      photo: _photos[f],
      enabled: !_sending,
      frontCamera: front,
      maxSize: registrationPhotoSize,
      errorText: _errors[f],
      onChanged: (p) => setState(() {
        _photos[f] = p;
        _errors.remove(f);
      }),
    ),
    ),
  );

  List<Widget> _stepFields(RegisterOptions o) => switch (_step) {
    0 => [
      _card(t('Basic Information'), Icons.person_outline, [
        _text('fname', t('First name'), icon: Icons.person_outline),
        _text('lname', t('Last name'), icon: Icons.person_outline),
        _text('username', t('Username'), icon: Icons.alternate_email, caps: TextCapitalization.none, helper: t('You can sign in with this')),
        _dropdown('gender', t('Gender'), o.genders, icon: Icons.wc),
        SpokenField(prompt: 'dob', child: Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: TextField(
            key: const Key('reg-dob'),
            controller: _c['dob'],
            enabled: !_sending,
            keyboardType: TextInputType.datetime,
            decoration: InputDecoration(
              labelText: t('Date of Birth (DD-MM-YYYY)'),
              prefixIcon: const Icon(Icons.calendar_today),
              suffixIcon: IconButton(key: const Key('reg-dob-pick'), tooltip: t('Choose a date'), icon: const Icon(Icons.edit_calendar), onPressed: _sending ? null : _pickDob),
              errorText: _errors['dob'],
            ),
            onChanged: (_) => setState(() => _errors.remove('dob')),
          ),
        )),
        _text('phone', t('Phone number'), icon: Icons.phone_outlined, keyboard: TextInputType.phone, helper: t('e.g. 0772 123456'), caps: TextCapitalization.none),
        _text('email', t('Email (optional)'), icon: Icons.email_outlined, keyboard: TextInputType.emailAddress, caps: TextCapitalization.none),
      ]),
    ],
    1 => [
      _card(t('Business Information'), Icons.storefront_outlined, [
        _text('business_name', t('What is your Business Name?')),
        _dropdown('business_type', t('Business sector'), o.businessTypes),
        _text('location', t('In which village or town is your business?'), icon: Icons.location_on_outlined),
        SpokenField(prompt: 'district', child: Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: DistrictField(
            controller: _c['district']!,
            districts: o.districts,
            fieldKey: const Key('reg-district'),
            errorText: _errors['district'],
            enabled: !_sending,
            onChanged: () => setState(() => _errors.remove('district')),
          ),
        )),
        _dropdown('business_period', t('How long has the business run?'), o.businessPeriods),
      ]),
      _card(t('Business income'), Icons.payments_outlined, [
        _dropdown('amount_last', t('How much money did you make last week?'), o.revenueRanges),
        _dropdown('amount_this', t('How much money did you make this week?'), o.revenueRanges),
      ]),
      _card(t('Next of Kin'), Icons.family_restroom, [
        _text('nok_name', t('Name')),
        _text('nok_tel', t('Phone number'), keyboard: TextInputType.phone, caps: TextCapitalization.none),
        _text('nok_rel', t('Relationship'), helper: t('e.g. Mother, Father, Sister, Husband')),
      ]),
      _card(t('Identity Verification'), Icons.badge_outlined, [
        _text('nin', t('National ID Number (NIN)'), caps: TextCapitalization.characters, helper: t('14 letters and numbers, as on your National ID')),
      ]),
    ],
    _ => [
      _card(t('Upload Documents'), Icons.upload_file, [
        _photo('image_url', t('Selfie (face only)'), front: true),
        _photo('id_front', t('National ID: front')),
        _photo('id_back', t('National ID: back')),
        _photo('business_front', t('You in front of your business'), hint: t('Stand in front of your business. Show the business name if it is on or above the door.')),
        _photo('business_inside', t('Inside your business')),
        _photo('license', t('Trading licence (optional)')),
      ]),
      _card(t('Account Security'), Icons.lock_outline, [
        SpokenField(prompt: 'password', child: Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: TextField(
            key: const Key('reg-password'),
            controller: _password,
            enabled: !_sending,
            obscureText: _hidePassword,
            autofillHints: const [AutofillHints.newPassword],
            decoration: InputDecoration(
              labelText: t('Password'),
              helperText: t('At least {min} characters', {'min': '${o.passwordMinLength}'}),
              prefixIcon: const Icon(Icons.lock_outline),
              errorText: _errors['password'],
              suffixIcon: IconButton(
                tooltip: _hidePassword ? t('Show password') : t('Hide password'),
                icon: Icon(_hidePassword ? Icons.visibility : Icons.visibility_off),
                onPressed: () => setState(() => _hidePassword = !_hidePassword),
              ),
            ),
            onChanged: (_) => setState(() => _errors.remove('password')),
          ),
        )),
        SpokenField(prompt: 'confirm', child: TextField(
          key: const Key('reg-confirm'),
          controller: _confirm,
          enabled: !_sending,
          obscureText: _hidePassword,
          decoration: InputDecoration(labelText: t('Confirm your password'), prefixIcon: const Icon(Icons.lock_outline), errorText: _errors['confirm']),
          onChanged: (_) => setState(() => _errors.remove('confirm')),
        )),
      ]),
    ],
  };

  @override
  Widget build(BuildContext context) {
    final o = _options;
    final titles = [t('Create new Account'), t('More information'), t('Complete Registration')];
    final subtitles = [t('Personal Information'), t('Business & Financial Information'), t('Documents & Security')];
    return PopScope(
      canPop: _step == 0 && !_sending,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _back();
      },
      child: Scaffold(
        appBar: AppBar(
          title: Text(titles[_step]),
          centerTitle: true,
          leading: IconButton(tooltip: t('Back'), icon: const Icon(Icons.arrow_back), onPressed: _back),
          actions: const [SpeakerButton(intro: 'register')],
        ),
        body: Stack(
          children: [
            if (o == null)
              Center(
                child: _loadError == null
                    ? const Loading()
                    : Padding(
                        padding: const EdgeInsets.all(24),
                        child: MessageBox(text: _loadError!, action: TextButton(onPressed: _loadOptions, child: Text(t('Retry')))),
                      ),
              )
            else
              ListView(
                key: const Key('register-list'),
                controller: _scroll,
                padding: const EdgeInsets.all(16),
                children: [
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(20),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            t('Step {n} of 3', {'n': '${_step + 1}'}),
                            key: const Key('reg-step'),
                            style: const TextStyle(color: Brand.blue, fontSize: 14, fontWeight: FontWeight.w700),
                          ),
                          const SizedBox(height: 8),
                          ClipRRect(
                            borderRadius: BorderRadius.circular(4),
                            child: LinearProgressIndicator(value: (_step + 1) / 3, minHeight: 8, color: Brand.green, backgroundColor: Brand.blueTint),
                          ),
                          const SizedBox(height: 8),
                          Text(subtitles[_step], style: const TextStyle(fontSize: 12)),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  if (_formError != null) ...[MessageBox(text: _formError!), const SizedBox(height: 12)],
                  ..._stepFields(o),
                  FilledButton(
                    key: Key(_step == 2 ? 'reg-submit' : 'reg-next'),
                    onPressed: _sending ? null : (_step == 2 ? _submit : _next),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: _step == 2
                          ? [const Icon(Icons.check_circle_outline), const SizedBox(width: 8), Text(t('Submit Now'))]
                          : [Text(t('Next')), const SizedBox(width: 8), const Icon(Icons.arrow_forward)],
                    ),
                  ),
                  if (_step == 0)
                    TextButton(
                      key: const Key('reg-login'),
                      onPressed: () => Navigator.of(context).pop(),
                      child: Text(t('Already a member? Log in')),
                    ),
                  const SizedBox(height: 24),
                ],
              ),
            if (_sending)
              Positioned.fill(
                child: ColoredBox(
                  color: const Color(0x990B1F66),
                  child: Center(
                    child: Card(
                      child: Padding(
                        padding: const EdgeInsets.all(32),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const SizedBox(width: 48, height: 48, child: CircularProgressIndicator(color: Brand.green)),
                            const SizedBox(height: 16),
                            Text(t('Submitting registration...')),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
