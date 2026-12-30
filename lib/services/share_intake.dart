import 'dart:async';
import 'dart:io' show Platform;

import 'package:flutter/foundation.dart' show debugPrint, kIsWeb;
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shared_preferences_foundation/shared_preferences_foundation.dart';

import 'library_repository.dart';

/// Links shared to SIFT from other apps.
///
/// * Android: the share intent reaches MainActivity, which hands the text over
///   on the `sift/share` channel (`takeShared`, and `shared` while running).
/// * iOS: the Share Extension queues links in the App Group's UserDefaults
///   (`sift.pending_shares`). The app reads that suite directly from Dart via
///   shared_preferences, because xcross builds its own Runner and never
///   compiles ios/Runner/AppDelegate.swift. The group is `group.<bundle id>`,
///   which matches both an Xcode build and xcross's account-qualified ids.
class ShareIntake with WidgetsBindingObserver {
  ShareIntake._();
  static final instance = ShareIntake._();

  static const _channel = MethodChannel('sift/share');
  static final _url = RegExp(r'''https?://[^\s<>"']+''', caseSensitive: false);

  static const _queueKey = 'sift.pending_shares';

  bool _started = false;
  final _waiting = <String>[];
  bool _draining = false;

  final _events = StreamController<String>.broadcast();

  /// "Saved to Sift" style messages for a snackbar.
  Stream<String> get events => _events.stream;

  /// First link in shared text (apps often share "Look at this https://...").
  static String? extractUrl(String text) {
    final m = _url.firstMatch(text);
    if (m == null) return null;
    return m.group(0)!.replaceAll(RegExp(r'[).,;!?]+$'), '');
  }

  void start() {
    if (_started) return;
    _started = true;
    WidgetsBinding.instance.addObserver(this);
    _channel.setMethodCallHandler((call) async {
      if (call.method == 'shared') {
        _receive([for (final s in (call.arguments as List? ?? const [])) '$s']);
      }
      return null;
    });
    drain();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) drain();
  }

  /// Picks up shares waiting on the native side. While nobody is signed in
  /// they stay there (on disk, in the App Group / activity) so closing the
  /// app before signing in never loses them.
  Future<void> drain() async {
    if (!LibraryRepository.instance.isOpen || _draining) return;
    _draining = true;
    try {
      final list = !kIsWeb && Platform.isIOS ? await _takeFromAppGroup() : await _takeFromChannel();
      if (list.isNotEmpty) _receive(list);
    } finally {
      _draining = false;
    }
  }

  Future<List<String>> _takeFromChannel() async {
    try {
      return await _channel.invokeListMethod<String>('takeShared') ?? const [];
    } on MissingPluginException {
      return const []; // platform without share support (tests, desktop)
    } on PlatformException {
      return const [];
    }
  }

  static String? _group;

  /// Reads and clears the Share Extension's queue in the App Group.
  Future<List<String>> _takeFromAppGroup() async {
    try {
      _group ??= 'group.${(await PackageInfo.fromPlatform()).packageName}';
      final prefs = SharedPreferencesAsync(
        options: SharedPreferencesAsyncFoundationOptions(suiteName: _group),
      );
      final list = await prefs.getStringList(_queueKey) ?? const <String>[];
      if (list.isNotEmpty) await prefs.remove(_queueKey);
      debugPrint('[sift] share queue in $_group: ${list.length} link(s)');
      return list;
    } catch (e) {
      debugPrint('[sift] reading share queue failed: $e');
      return const [];
    }
  }

  void _receive(List<String> texts) {
    for (final t in texts) {
      final url = extractUrl(t);
      if (url == null) {
        _events.add("That share didn't include a link Sift can save.");
        continue;
      }
      _waiting.add(url);
    }
    flush();
  }

  /// Saves waiting links once someone is signed in.
  void flush() {
    final repo = LibraryRepository.instance;
    if (!repo.isOpen || _waiting.isEmpty) return;
    final urls = [..._waiting];
    _waiting.clear();
    for (final url in urls) {
      repo.saveLink(url).then((_) {
        _events.add(urls.length == 1 ? 'Saved to Sift' : 'Saved ${urls.length} links to Sift');
      });
    }
  }
}
