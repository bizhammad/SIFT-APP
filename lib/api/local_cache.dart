import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

/// Small JSON cache on the device, used for "show cached values first,
/// then refresh", the offline library and app settings.
///
/// Backed by SharedPreferences (already in the app) behind one class, so
/// moving it to Hive later only touches this file.
class LocalCache {
  static const _prefix = 'sift.cache.v1.';

  Future<Object?> read(String key) async {
    final p = await SharedPreferences.getInstance();
    final raw = p.getString('$_prefix$key');
    if (raw == null) return null;
    try {
      return jsonDecode(raw);
    } on FormatException {
      return null;
    }
  }

  Future<void> write(String key, Object? value) async {
    final p = await SharedPreferences.getInstance();
    await p.setString('$_prefix$key', jsonEncode(value));
  }

  Future<void> remove(String key) async {
    final p = await SharedPreferences.getInstance();
    await p.remove('$_prefix$key');
  }

  /// Removes every cached entry for [user] (sign out everywhere / delete).
  Future<void> clearUser(String user) async {
    final p = await SharedPreferences.getInstance();
    for (final k in p.getKeys().where((k) => k.startsWith('$_prefix$user/')).toList()) {
      await p.remove(k);
    }
  }
}
