import 'dart:convert';
import 'dart:io';

import 'package:path_provider/path_provider.dart';

/// JSON files on the device for the offline library, chats and the outbox.
///
/// Larger than what belongs in SharedPreferences. Each key is one file under
/// the app's support directory; writes go to a temp file and are renamed so a
/// crash mid-write never leaves a broken file. Falls back to memory when no
/// file system is available (tests).
class LocalStore {
  LocalStore._();
  static final instance = LocalStore._();

  /// Tests keep everything in memory.
  static bool useDisk = true;

  Directory? _dir;
  bool _noDisk = false;
  final _memory = <String, Object?>{};

  /// Serialises writes per key.
  final _locks = <String, Future<void>>{};

  Future<Directory?> _root() async {
    if (!useDisk) return null;
    if (_dir != null || _noDisk) return _dir;
    try {
      final base = await getApplicationSupportDirectory();
      _dir = await Directory('${base.path}${Platform.pathSeparator}sift_store').create(recursive: true);
    } catch (_) {
      _noDisk = true;
    }
    return _dir;
  }

  static String _file(String key) => key.replaceAll(RegExp(r'[^A-Za-z0-9._-]'), '_');

  Future<Object?> read(String key) async {
    final dir = await _root();
    if (dir == null) return _memory[key];
    await _locks[key];
    final f = File('${dir.path}${Platform.pathSeparator}${_file(key)}.json');
    if (!await f.exists()) return null;
    try {
      return jsonDecode(await f.readAsString());
    } catch (_) {
      return null;
    }
  }

  Future<void> write(String key, Object? value) {
    final prev = _locks[key] ?? Future<void>.value();
    final next = prev.then((_) => _write(key, value));
    _locks[key] = next.catchError((_) {});
    return next;
  }

  Future<void> _write(String key, Object? value) async {
    final dir = await _root();
    if (dir == null) {
      _memory[key] = jsonDecode(jsonEncode(value));
      return;
    }
    final path = '${dir.path}${Platform.pathSeparator}${_file(key)}.json';
    final tmp = File('$path.tmp');
    await tmp.writeAsString(jsonEncode(value), flush: true);
    await tmp.rename(path);
  }

  Future<void> remove(String key) async {
    final dir = await _root();
    _memory.remove(key);
    if (dir == null) return;
    await _locks[key];
    final f = File('${dir.path}${Platform.pathSeparator}${_file(key)}.json');
    if (await f.exists()) await f.delete();
  }

  /// Deletes every key that starts with [prefix] (one user's data).
  Future<void> removePrefix(String prefix) async {
    _memory.removeWhere((k, _) => k.startsWith(prefix));
    final dir = await _root();
    if (dir == null) return;
    final p = _file(prefix);
    await for (final e in dir.list()) {
      final name = e.uri.pathSegments.last;
      if (e is File && name.startsWith(p)) await e.delete();
    }
  }
}
