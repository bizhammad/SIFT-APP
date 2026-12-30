import 'dart:async';

import 'package:flutter/foundation.dart';

import '../api/backend.dart';
import '../api/local_store.dart';
import '../api/models.dart';
import 'connectivity_service.dart';

enum NotificationKind { welcome, tip, summary, security }

class SiftNotification {
  const SiftNotification({
    required this.id,
    required this.kind,
    required this.title,
    required this.body,
    required this.createdAt,
    this.read = false,
    this.itemId,
  });

  final String id;
  final NotificationKind kind;
  final String title;
  final String body;
  final DateTime createdAt;
  final bool read;

  /// The save this is about ("Summary ready"), if any.
  final String? itemId;

  SiftNotification copyWith({bool? read}) => SiftNotification(
        id: id,
        kind: kind,
        title: title,
        body: body,
        createdAt: createdAt,
        read: read ?? this.read,
        itemId: itemId,
      );

  Map<String, Object?> toJson() => {
        'id': id,
        'kind': kind.name,
        'title': title,
        'body': body,
        'at': createdAt.toIso8601String(),
        'read': read,
        'item_id': itemId,
      };

  static SiftNotification fromJson(Map<String, dynamic> j) => SiftNotification(
        id: j['id'] as String,
        kind: NotificationKind.values.asNameMap()[j['kind']] ?? NotificationKind.tip,
        title: j['title'] as String,
        body: j['body'] as String,
        createdAt: DateTime.parse(j['at'] as String),
        read: j['read'] as bool? ?? false,
        itemId: j['item_id'] as String?,
      );

  static SiftNotification fromDto(NotificationDto d) => SiftNotification(
        id: d.id,
        kind: NotificationKind.values.asNameMap()[d.kind] ?? NotificationKind.tip,
        title: d.title,
        body: d.body,
        createdAt: d.createdAt,
        read: d.read,
        itemId: d.itemId,
      );
}

/// In-app notifications from the server (welcome tips, "summary ready",
/// security notices), cached on the device for offline reading.
///
/// Reading and dismissing work offline too: the changes are remembered and
/// sent when the connection is back. Dismissals wait a few seconds before
/// reaching the server so "Undo" can bring them back.
class NotificationService extends ChangeNotifier {
  NotificationService._();
  static final instance = NotificationService._();

  static const undoWindow = Duration(seconds: 6);

  final _store = LocalStore.instance;
  String? _owner;
  List<SiftNotification> _items = [];

  // changes not yet on the server
  final _pendingRead = <String>{};
  bool _pendingReadAll = false;
  final _pendingDelete = <String>{};
  bool _pendingClear = false;
  final _timers = <String, Timer>{};
  StreamSubscription<void>? _reconnect;
  Timer? _poll;

  /// Newest first.
  List<SiftNotification> get items => List.unmodifiable(_items);
  int get unreadCount => _items.where((n) => !n.read).length;

  /// Unread count as a listenable, for badges.
  final unread = ValueNotifier<int>(0);

  @override
  void notifyListeners() {
    unread.value = unreadCount;
    super.notifyListeners();
  }

  String get _key => 'u_${_owner!.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]'), '_')}_notifications';

  Future<void> load(String email) async {
    if (_owner != email) {
      _owner = email;
      _items = [];
      final raw = await _store.read(_key);
      if (raw is Map) {
        _items = [for (final n in (raw['items'] as List? ?? const [])) SiftNotification.fromJson((n as Map).cast())];
        _pendingRead.addAll(((raw['read'] as List?) ?? const []).cast<String>());
        _pendingDelete.addAll(((raw['deleted'] as List?) ?? const []).cast<String>());
        _pendingReadAll = raw['read_all'] as bool? ?? false;
        _pendingClear = raw['clear'] as bool? ?? false;
      }
      notifyListeners();
      _reconnect?.cancel();
      _reconnect = ConnectivityService.instance.reconnected.listen((_) => refresh());
      _poll?.cancel();
      // "summary ready" notices arrive while the app is open
      if (ConnectivityService.probeServer) {
        _poll = Timer.periodic(const Duration(seconds: 45), (_) => refresh());
      }
    }
    await refresh();
  }

  void unload() {
    _owner = null;
    _items = [];
    _pendingRead.clear();
    _pendingDelete.clear();
    _pendingReadAll = false;
    _pendingClear = false;
    for (final t in _timers.values) {
      t.cancel();
    }
    _timers.clear();
    _reconnect?.cancel();
    _poll?.cancel();
    notifyListeners();
  }

  /// Sends pending changes, then reloads the list.
  Future<void> refresh() async {
    if (_owner == null || ConnectivityService.instance.offline) return;
    final api = Backend.api;
    try {
      if (_pendingClear) {
        await api.clearNotifications();
        _pendingClear = false;
        _pendingDelete.clear();
      }
      for (final id in _pendingDelete.where((id) => !_timers.containsKey(id)).toList()) {
        try {
          await api.dismissNotification(id);
        } on ApiException catch (e) {
          if (e.isOffline) rethrow;
        }
        _pendingDelete.remove(id);
      }
      if (_pendingReadAll) {
        await api.markNotificationsRead();
        _pendingReadAll = false;
        _pendingRead.clear();
      } else if (_pendingRead.isNotEmpty) {
        await api.markNotificationsRead(_pendingRead.toList());
        _pendingRead.clear();
      }
      final fresh = await api.getNotifications();
      _items = [
        for (final d in fresh)
          if (!_pendingDelete.contains(d.id)) SiftNotification.fromDto(d),
      ]..sort((a, b) => b.createdAt.compareTo(a.createdAt));
      notifyListeners();
      await _save();
    } on ApiException catch (e) {
      if (e.isOffline) ConnectivityService.instance.reportOffline();
      await _save();
    }
  }

  Future<void> markRead(String id) async {
    _items = [for (final n in _items) n.id == id ? n.copyWith(read: true) : n];
    _pendingRead.add(id);
    notifyListeners();
    await refresh();
  }

  Future<void> markAllRead() async {
    _items = [for (final n in _items) n.copyWith(read: true)];
    _pendingReadAll = true;
    notifyListeners();
    await refresh();
  }

  Future<void> dismiss(String id) async {
    _items = _items.where((n) => n.id != id).toList();
    _pendingDelete.add(id);
    _timers[id]?.cancel();
    _timers[id] = Timer(undoWindow, () {
      _timers.remove(id);
      refresh();
    });
    notifyListeners();
    await _save();
  }

  Future<void> clearAll() async {
    _items = [];
    _pendingClear = true;
    notifyListeners();
    await refresh();
  }

  /// Puts a dismissed notification back (for "Undo").
  Future<void> restore(SiftNotification n) async {
    _timers.remove(n.id)?.cancel();
    _pendingDelete.remove(n.id);
    _items = [..._items, n]..sort((a, b) => b.createdAt.compareTo(a.createdAt));
    notifyListeners();
    await _save();
  }

  Future<void> _save() async {
    if (_owner == null) return;
    await _store.write(_key, {
      'items': [for (final n in _items) n.toJson()],
      'read': _pendingRead.toList(),
      'deleted': _pendingDelete.toList(),
      'read_all': _pendingReadAll,
      'clear': _pendingClear,
    });
  }
}
