import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:path_provider/path_provider.dart';

import '../l10n/l10n.dart';

/// Fetches [uri]. Null when there is no such thing (404).
typedef HttpGet = Future<List<int>?> Function(Uri uri);

/// The voice guide's recordings made by the admin on the website (System >
/// App Voices). The list says which words are recorded. While the guide is on,
/// the recordings of the person's language are downloaded one by one in the
/// background ([prefetch], about 9 MB) and kept on the phone, so they are
/// ready before they are needed, paid for once, and work offline. Waiting for
/// each one as it was needed was too slow on mobile data: the phone's own
/// voice spoke instead nearly every time.
class OnlineRecordings {
  OnlineRecordings(this.endpoint, {HttpGet? get, Future<Directory> Function()? folder, this.patience = const Duration(seconds: 4)})
    : _get = get ?? _ioGet,
      _folder = folder ?? _supportFolder;

  final Uri endpoint;
  final HttpGet _get;
  final Future<Directory> Function() _folder;

  /// How long to keep the person waiting for a recording before the phone's
  /// own voice is used. The download goes on for the next time.
  final Duration patience;

  /// Language => translated words => file name. Null until read.
  Map<String, Map<String, String>>? _list;
  Future<void>? _refreshing;
  final _downloads = <String, Future<String?>>{};
  final _prefetching = <String, Future<void>>{};

  /// Languages whose recordings in the present list are all on the phone.
  final _ready = <String>{};

  /// After a slow or failed download, nobody is kept waiting until then.
  DateTime _noWaitingBefore = DateTime(0);

  static final _safeName = RegExp(r'^[A-Za-z0-9_]+\.wav$');

  /// Reads the saved list, then asks the server for the present one.
  Future<void> refresh() => _refreshing ??= _refresh().whenComplete(() => _refreshing = null);

  Future<void> _refresh() async {
    try {
      final dir = await _folder();
      final saved = File('${dir.path}/list.json');
      if (_list == null && await saved.exists()) _list = _read(await saved.readAsString());
      final bytes = await _get(endpoint);
      if (bytes == null) return;
      final text = utf8.decode(bytes);
      final list = _read(text);
      if (list == null) return; // not our list, e.g. a Wi-Fi sign-in page
      if (jsonEncode(list) != jsonEncode(_list)) _ready.clear();
      _list = list;
      await saved.writeAsString(text, flush: true);
      // Forget recordings that were replaced or switched off.
      final keep = {for (final words in list.values) ...words.values};
      await for (final f in dir.list()) {
        final name = f.uri.pathSegments.last;
        if (f is File && _safeName.hasMatch(name) && !keep.contains(name)) await f.delete();
      }
    } catch (_) {
      // No internet: the saved list, if any, still works.
    }
  }

  static Map<String, Map<String, String>>? _read(String text) {
    try {
      final json = jsonDecode(text);
      if (json is! Map || json['lg'] is! Map || json['sw'] is! Map) return null;
      return {
        for (final lang in const ['lg', 'sw'])
          lang: {
            for (final e in (json[lang] as Map).entries)
              if (e.value is String && _safeName.hasMatch(e.value as String)) '${e.key}': e.value as String,
          },
      };
    } on FormatException {
      return null;
    }
  }

  /// Downloads every recording of [language] not yet on the phone, one at a
  /// time. Stops at the first failure (no internet); the next prompt starts it
  /// again.
  Future<void> prefetch(AppLanguage language) {
    if (_ready.contains(language.name)) return Future.value();
    return _prefetching[language.name] ??= _prefetch(language).whenComplete(() {
      _prefetching.remove(language.name); // not returned: it would wait for itself
    });
  }

  Future<void> _prefetch(AppLanguage language) async {
    if (_list == null) await (_refreshing ?? refresh());
    final names = _list?[language.name]?.values.toList();
    if (names == null) return;
    for (final name in names) {
      if (await _download(name) == null) return;
    }
    _ready.add(language.name);
  }

  /// The path of the recording of [words], or null when there is none or it
  /// could not be had soon enough.
  Future<String?> find(AppLanguage language, String words) async {
    if (DateTime.now().isBefore(_noWaitingBefore)) {
      final name = _list?[language.name]?[words];
      if (name == null) return null;
      try {
        final file = File('${(await _folder()).path}/$name');
        if (await file.exists()) return file.path;
      } catch (_) {
        return null;
      }
      unawaited(_download(name));
      return null;
    }
    return _find(language, words).timeout(
      patience,
      onTimeout: () {
        _noWaitingBefore = DateTime.now().add(const Duration(minutes: 1));
        return null;
      },
    );
  }

  Future<String?> _find(AppLanguage language, String words) async {
    if (_list == null) await _refreshing;
    final name = _list?[language.name]?[words];
    return name == null ? null : _download(name);
  }

  Future<String?> _download(String name) => _downloads[name] ??= _fetch(name).whenComplete(() {
    _downloads.remove(name); // not returned: it would wait for itself
  });

  Future<String?> _fetch(String name) async {
    try {
      final file = File('${(await _folder()).path}/$name');
      if (await file.exists()) return file.path;
      final bytes = await _get(endpoint.replace(queryParameters: {'file': name}));
      if (bytes == null || bytes.length < 44 || ascii.decode(bytes.sublist(0, 4), allowInvalid: true) != 'RIFF') return null;
      final part = File('${file.path}.part');
      await part.writeAsBytes(bytes, flush: true);
      await part.rename(file.path);
      return file.path;
    } catch (_) {
      _noWaitingBefore = DateTime.now().add(const Duration(minutes: 1));
      return null;
    }
  }

  static Future<Directory> _supportFolder() async => Directory('${(await getApplicationSupportDirectory()).path}/voice').create(recursive: true);

  static Future<List<int>?> _ioGet(Uri uri) async {
    final client = HttpClient()..connectionTimeout = const Duration(seconds: 15);
    try {
      final res = await (await client.getUrl(uri)).close();
      if (res.statusCode == 404) return null;
      if (res.statusCode != 200) throw HttpException('HTTP ${res.statusCode}', uri: uri);
      final bytes = BytesBuilder(copy: false);
      await res.timeout(const Duration(seconds: 30)).forEach(bytes.add);
      return bytes.takeBytes();
    } finally {
      client.close(force: true);
    }
  }
}
