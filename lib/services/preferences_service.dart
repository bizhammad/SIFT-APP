import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../api/backend.dart';
import 'connectivity_service.dart';

enum SummaryLength {
  brief('Brief'),
  balanced('Balanced'),
  detailed('Detailed');

  const SummaryLength(this.label);
  final String label;
}

/// Personalization settings for the signed-in user. Stored on the device and
/// synced to the account (PATCH /me {preferences}), so they follow the user
/// to other devices; the server also reads `notify_summaries`.
class PreferencesService extends ChangeNotifier {
  PreferencesService._();
  static final instance = PreferencesService._();

  static const _prefix = 'sift.prefs.v1.';

  static const allInterests = [
    'Design', 'Technology', 'Business', 'Health', 'Food', 'Travel',
    'Science', 'Culture', 'Productivity', 'Finance', 'Learning', 'Wellbeing',
  ];

  String? _owner;
  Set<String> interests = {};
  Set<String> contentTypes = {};

  /// Finished the post-sign-up setup.
  bool onboarded = false;
  SummaryLength summaryLength = SummaryLength.balanced;
  bool notifySummaries = true;
  bool notifyDigest = true;
  bool notifyTips = false;
  bool haptics = true;

  Future<void> load(String email) async {
    _owner = email;
    final p = await SharedPreferences.getInstance();
    final raw = p.getString('$_prefix$email');
    final j = raw == null ? const <String, dynamic>{} : jsonDecode(raw) as Map<String, dynamic>;
    interests = {...(j['interests'] as List? ?? const []).cast<String>()};
    contentTypes = {...(j['types'] as List? ?? const []).cast<String>()};
    onboarded = j['onboarded'] as bool? ?? false;
    summaryLength =
        SummaryLength.values.asNameMap()[j['summary']] ?? SummaryLength.balanced;
    notifySummaries = j['nSummaries'] as bool? ?? true;
    notifyDigest = j['nDigest'] as bool? ?? true;
    notifyTips = j['nTips'] as bool? ?? false;
    haptics = j['haptics'] as bool? ?? true;
    _dirty = j['dirty'] as bool? ?? false;
    notifyListeners();
    unawaited(sync());
  }

  /// Local changes not yet on the server.
  bool _dirty = false;

  Map<String, dynamic> _toServer() => {
        'interests': interests.toList(),
        'content_types': contentTypes.toList(),
        'onboarded': onboarded,
        'summary_length': summaryLength.name,
        'notify_summaries': notifySummaries,
        'notify_digest': notifyDigest,
        'notify_tips': notifyTips,
        'haptics': haptics,
      };

  /// Pushes local changes, or adopts the account's settings.
  Future<void> sync() async {
    final owner = _owner;
    if (owner == null || ConnectivityService.instance.offline) return;
    try {
      if (_dirty) {
        await Backend.api.updateMe(preferences: _toServer());
        _dirty = false;
        await _write();
        return;
      }
      final p = (await Backend.api.getMe()).preferences;
      if (_owner != owner || !p.containsKey('onboarded')) return;
      interests = {...((p['interests'] as List?) ?? const []).cast<String>()};
      contentTypes = {...((p['content_types'] as List?) ?? const []).cast<String>()};
      onboarded = p['onboarded'] as bool? ?? onboarded;
      summaryLength = SummaryLength.values.asNameMap()[p['summary_length']] ?? summaryLength;
      notifySummaries = p['notify_summaries'] as bool? ?? notifySummaries;
      notifyDigest = p['notify_digest'] as bool? ?? notifyDigest;
      notifyTips = p['notify_tips'] as bool? ?? notifyTips;
      haptics = p['haptics'] as bool? ?? haptics;
      notifyListeners();
      await _write();
    } catch (_) {
      // offline or server error: try again next time
    }
  }

  void unload() {
    _owner = null;
    haptics = true;
    interests = {};
    contentTypes = {};
    onboarded = false;
  }

  Future<void> update(void Function(PreferencesService p) change) async {
    change(this);
    _dirty = true;
    notifyListeners();
    await _write();
    unawaited(sync());
  }

  Future<void> _write() async {
    if (_owner == null) return;
    final p = await SharedPreferences.getInstance();
    await p.setString('$_prefix$_owner', jsonEncode({
      'interests': interests.toList(),
      'types': contentTypes.toList(),
      'onboarded': onboarded,
      'summary': summaryLength.name,
      'nSummaries': notifySummaries,
      'nDigest': notifyDigest,
      'nTips': notifyTips,
      'haptics': haptics,
      'dirty': _dirty,
    }));
  }
}
