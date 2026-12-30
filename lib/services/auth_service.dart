import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:flutter/widgets.dart' show StringCharacters;
import 'package:shared_preferences/shared_preferences.dart';

import '../api/backend.dart';
import '../api/models.dart';

class SiftUser {
  const SiftUser({required this.name, required this.email});

  /// Full name, e.g. "Hammad Khan".
  final String name;
  final String email;

  /// First name for greetings, e.g. "Hammad".
  String get displayName => name.trim().split(RegExp(r'\s+')).first;

  /// Up to two initials for avatars, e.g. "HK".
  String get initials => name
      .trim()
      .split(RegExp(r'\s+'))
      .where((w) => w.isNotEmpty)
      .take(2)
      .map((w) => w.characters.first.toUpperCase())
      .join();
}

class AuthException implements Exception {
  const AuthException(this.message);
  final String message;
  @override
  String toString() => message;
}

/// Result of requesting a one-time code.
class OtpTicket {
  const OtpTicket({
    required this.email,
    required this.resendAfter,
    this.debugCode,
    this.purpose = CodePurpose.register,
  });
  final String email;
  final Duration resendAfter;

  /// What the code is for (the server keeps separate codes per purpose).
  final CodePurpose purpose;

  /// Only set by demo/local implementations that cannot send real email.
  /// A real backend must leave this null.
  final String? debugCode;
}

/// Everything the UI needs from auth. Swap [AuthService.instance] for a real
/// backend implementation (Firebase, Supabase, your API…) without touching
/// any screens.
abstract class AuthService {
  static AuthService instance = RemoteAuthService();

  SiftUser? get currentUser;

  /// Restores a saved session on cold start. Returns null when signed out.
  Future<SiftUser?> restoreSession();

  Future<bool> isRegistered(String email);

  /// Sends a 6-digit code to [email].
  Future<OtpTicket> sendOtp(String email, {CodePurpose purpose = CodePurpose.register});

  /// Returns true when [code] is the latest valid code for [email].
  Future<bool> verifyOtp(String email, String code, {CodePurpose purpose = CodePurpose.register});

  /// Requires a successful [verifyOtp] for [email] first.
  Future<SiftUser> signUp({
    required String name,
    required String email,
    required String password,
  });

  /// Requires a successful [verifyOtp] for [email] first.
  Future<SiftUser> signInWithOtp(String email);

  /// Sets a new password and signs in.
  /// Requires a successful [verifyOtp] for [email] first.
  Future<SiftUser> resetPassword(String email, String newPassword);

  Future<SiftUser> signInWithPassword(String email, String password);

  /// Changes the signed-in user's password. Throws [AuthException] when
  /// [current] is wrong.
  Future<void> changePassword(String current, String next);

  /// Renames the signed-in user.
  Future<SiftUser> updateName(String name);

  /// Removes the signed-in user's account from this device and signs out.
  Future<void> deleteAccount();

  Future<void> signOut();
}

/// On-device stand-in until a real backend exists.
/// - Accounts live in SharedPreferences; passwords are salted SHA-256.
/// - No email is actually sent: the code is returned in [OtpTicket.debugCode]
///   so the UI can show it in a clearly-labelled demo banner.
class LocalAuthService implements AuthService {
  static const _usersKey = 'sift.users.v1';
  static const _sessionKey = 'sift.session.v1';
  static const _otpTtl = Duration(minutes: 10);
  static const _resendAfter = Duration(seconds: 30);

  final _rng = Random.secure();
  final _pendingOtp = <String, ({String code, DateTime expires})>{};
  final _verified = <String>{};
  SiftUser? _current;

  @override
  SiftUser? get currentUser => _current;

  static String normalize(String email) => email.trim().toLowerCase();

  Future<Map<String, dynamic>> _users(SharedPreferences p) async {
    final raw = p.getString(_usersKey);
    if (raw == null) return {};
    return (jsonDecode(raw) as Map).cast<String, dynamic>();
  }

  SiftUser _fromRecord(String email, Map record) =>
      SiftUser(name: record['name'] as String, email: email);

  String _hash(String salt, String password) =>
      sha256.convert(utf8.encode('$salt:$password')).toString();

  @override
  Future<SiftUser?> restoreSession() async {
    final p = await SharedPreferences.getInstance();
    final email = p.getString(_sessionKey);
    if (email == null) return _current = null;
    final record = (await _users(p))[email];
    if (record == null) {
      await p.remove(_sessionKey);
      return _current = null;
    }
    return _current = _fromRecord(email, record as Map);
  }

  @override
  Future<bool> isRegistered(String email) async {
    final p = await SharedPreferences.getInstance();
    return (await _users(p)).containsKey(normalize(email));
  }

  @override
  Future<OtpTicket> sendOtp(String email, {CodePurpose purpose = CodePurpose.register}) async {
    final key = normalize(email);
    final code = List.generate(6, (_) => _rng.nextInt(10)).join();
    _pendingOtp[key] = (code: code, expires: DateTime.now().add(_otpTtl));
    _verified.remove(key);
    // feels like a network round trip
    await Future<void>.delayed(const Duration(milliseconds: 600));
    return OtpTicket(email: key, resendAfter: _resendAfter, debugCode: code, purpose: purpose);
  }

  @override
  Future<bool> verifyOtp(String email, String code, {CodePurpose purpose = CodePurpose.register}) async {
    final key = normalize(email);
    await Future<void>.delayed(const Duration(milliseconds: 350));
    final pending = _pendingOtp[key];
    if (pending == null || DateTime.now().isAfter(pending.expires)) {
      throw const AuthException('That code has expired. Send a new one.');
    }
    if (pending.code != code) return false;
    _pendingOtp.remove(key);
    _verified.add(key);
    return true;
  }

  @override
  Future<SiftUser> signUp({
    required String name,
    required String email,
    required String password,
  }) async {
    final key = normalize(email);
    if (!_verified.contains(key)) {
      throw const AuthException('Please verify your email first.');
    }
    final p = await SharedPreferences.getInstance();
    final users = await _users(p);
    if (users.containsKey(key)) {
      throw const AuthException('An account with this email already exists.');
    }
    final salt = base64Url.encode(List.generate(16, (_) => _rng.nextInt(256)));
    users[key] = {
      'name': name,
      'salt': salt,
      'hash': _hash(salt, password),
    };
    await p.setString(_usersKey, jsonEncode(users));
    _verified.remove(key);
    return _startSession(p, key, users[key] as Map);
  }

  @override
  Future<SiftUser> signInWithOtp(String email) async {
    final key = normalize(email);
    if (!_verified.contains(key)) {
      throw const AuthException('Please verify your email first.');
    }
    final p = await SharedPreferences.getInstance();
    final record = (await _users(p))[key];
    if (record == null) throw const AuthException('No account for this email.');
    _verified.remove(key);
    return _startSession(p, key, record as Map);
  }

  @override
  Future<SiftUser> resetPassword(String email, String newPassword) async {
    final key = normalize(email);
    if (!_verified.contains(key)) {
      throw const AuthException('Please verify your email first.');
    }
    final p = await SharedPreferences.getInstance();
    final users = await _users(p);
    final record = users[key] as Map?;
    if (record == null) throw const AuthException('No account for this email.');
    final salt = base64Url.encode(List.generate(16, (_) => _rng.nextInt(256)));
    final updated = {...record, 'salt': salt, 'hash': _hash(salt, newPassword)};
    users[key] = updated;
    await p.setString(_usersKey, jsonEncode(users));
    _verified.remove(key);
    return _startSession(p, key, updated);
  }

  @override
  Future<SiftUser> signInWithPassword(String email, String password) async {
    final key = normalize(email);
    await Future<void>.delayed(const Duration(milliseconds: 450));
    final p = await SharedPreferences.getInstance();
    final record = (await _users(p))[key] as Map?;
    if (record == null) throw const AuthException('No account for this email.');
    if (_hash(record['salt'] as String, password) != record['hash']) {
      throw const AuthException('Incorrect password. Try again.');
    }
    return _startSession(p, key, record);
  }

  Future<SiftUser> _startSession(
      SharedPreferences p, String email, Map record) async {
    await p.setString(_sessionKey, email);
    return _current = _fromRecord(email, record);
  }

  @override
  Future<void> changePassword(String current, String next) async {
    final key = _current?.email;
    if (key == null) throw const AuthException('You are signed out.');
    final p = await SharedPreferences.getInstance();
    final users = await _users(p);
    final record = users[key] as Map?;
    if (record == null) throw const AuthException('No account for this email.');
    if (_hash(record['salt'] as String, current) != record['hash']) {
      throw const AuthException('Your current password is incorrect.');
    }
    final salt = base64Url.encode(List.generate(16, (_) => _rng.nextInt(256)));
    users[key] = {...record, 'salt': salt, 'hash': _hash(salt, next)};
    await p.setString(_usersKey, jsonEncode(users));
  }

  @override
  Future<SiftUser> updateName(String name) async {
    final key = _current?.email;
    if (key == null) throw const AuthException('You are signed out.');
    final p = await SharedPreferences.getInstance();
    final users = await _users(p);
    final record = users[key] as Map?;
    if (record == null) throw const AuthException('No account for this email.');
    users[key] = {...record, 'name': name};
    await p.setString(_usersKey, jsonEncode(users));
    return _current = SiftUser(name: name, email: key);
  }

  @override
  Future<void> deleteAccount() async {
    final key = _current?.email;
    if (key == null) return;
    final p = await SharedPreferences.getInstance();
    final users = await _users(p)..remove(key);
    await p.setString(_usersKey, jsonEncode(users));
    // wipe everything stored for this user on the device
    for (final k in p.getKeys().where((k) => k.endsWith(key) || k.contains('$key/')).toList()) {
      await p.remove(k);
    }
    await p.remove(_sessionKey);
    _current = null;
  }

  @override
  Future<void> signOut() async {
    final p = await SharedPreferences.getInstance();
    await p.remove(_sessionKey);
    _current = null;
  }
}

/// Auth against the SIFT server ([Backend.api]).
///
/// Tokens live in secure storage (see TokenStore). The signed-in user is also
/// kept in SharedPreferences, so a cold start with no connection still opens
/// straight into the library.
class RemoteAuthService implements AuthService {
  static const _userKey = 'sift.remote_user.v1';
  static const _resendAfter = Duration(seconds: 60);

  SiftUser? _current;

  /// Codes the user has confirmed, waiting for the final step.
  final _codes = <String, String>{};

  @override
  SiftUser? get currentUser => _current;

  static String _norm(String email) => email.trim().toLowerCase();

  static AuthException _auth(Object e) {
    if (e is ApiException) {
      if (e.isOffline) {
        return const AuthException("Can't reach Sift. Check your connection and try again.");
      }
      return AuthException(e.message);
    }
    return const AuthException('Something went wrong. Please try again.');
  }

  Future<T> _guard<T>(Future<T> Function() f) async {
    try {
      return await f();
    } catch (e) {
      throw _auth(e);
    }
  }

  Future<SiftUser> _remember(Me me) async {
    final user = SiftUser(name: me.displayName, email: me.email);
    final p = await SharedPreferences.getInstance();
    await p.setString(_userKey, jsonEncode({'name': user.name, 'email': user.email}));
    return _current = user;
  }

  Future<void> _forget() async {
    _current = null;
    _codes.clear();
    final p = await SharedPreferences.getInstance();
    await p.remove(_userKey);
  }

  @override
  Future<SiftUser?> restoreSession() async {
    final p = await SharedPreferences.getInstance();
    final raw = p.getString(_userKey);
    if (raw == null || !await Backend.api.hasSession()) {
      await _forget();
      return null;
    }
    final j = jsonDecode(raw) as Map<String, dynamic>;
    _current = SiftUser(name: j['name'] as String, email: j['email'] as String);
    // refresh the name in the background; offline keeps the saved copy
    unawaited(Backend.api.getMe().then(_remember, onError: (_) => _current));
    return _current;
  }

  @override
  Future<bool> isRegistered(String email) => _guard(() => Backend.api.isRegistered(_norm(email)));

  @override
  Future<OtpTicket> sendOtp(String email, {CodePurpose purpose = CodePurpose.register}) => _guard(() async {
        final key = _norm(email);
        _codes.remove(key);
        final sent = await Backend.api.sendCode(key, purpose);
        return OtpTicket(email: key, resendAfter: _resendAfter, debugCode: sent.debugCode, purpose: purpose);
      });

  @override
  Future<bool> verifyOtp(String email, String code, {CodePurpose purpose = CodePurpose.register}) =>
      _guard(() async {
        final key = _norm(email);
        final ok = await Backend.api.verifyCode(key, code, purpose);
        if (ok) _codes[key] = code;
        return ok;
      });

  String _code(String email) {
    final c = _codes[_norm(email)];
    if (c == null) throw const AuthException('Please verify your email first.');
    return c;
  }

  @override
  Future<SiftUser> signUp({required String name, required String email, required String password}) =>
      _guard(() async {
        final key = _norm(email);
        final me = await Backend.api.register(email: key, code: _code(key), password: password, displayName: name);
        _codes.remove(key);
        return _remember(me);
      });

  @override
  Future<SiftUser> signInWithOtp(String email) => _guard(() async {
        final key = _norm(email);
        final me = await Backend.api.loginWithCode(key, _code(key));
        _codes.remove(key);
        return _remember(me);
      });

  @override
  Future<SiftUser> resetPassword(String email, String newPassword) => _guard(() async {
        final key = _norm(email);
        await Backend.api.resetPassword(email: key, code: _code(key), newPassword: newPassword);
        _codes.remove(key);
        return _remember(await Backend.api.login(key, newPassword));
      });

  @override
  Future<SiftUser> signInWithPassword(String email, String password) =>
      _guard(() async => _remember(await Backend.api.login(_norm(email), password)));

  @override
  Future<void> changePassword(String current, String next) =>
      _guard(() => Backend.api.changePassword(current: current, next: next));

  @override
  Future<SiftUser> updateName(String name) =>
      _guard(() async => _remember(await Backend.api.updateMe(displayName: name)));

  @override
  Future<void> deleteAccount() async {
    await _guard(() => Backend.api.deleteMe());
    await _forget();
  }

  @override
  Future<void> signOut() async {
    await Backend.api.logout();
    await _forget();
  }

  /// The server ended the session: forget it locally without calling out.
  Future<void> expire() => _forget();
}
