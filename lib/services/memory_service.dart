import 'dart:async';

import 'package:flutter/foundation.dart';

import '../api/backend.dart';
import '../api/local_store.dart';
import '../api/models.dart';
import 'connectivity_service.dart';

/// What Ask Sift remembers about the user across conversations.
///
/// The assistant adds memories itself when you tell it something lasting
/// ("I'm vegetarian"); you can also add, review and delete them.
class MemoryService extends ChangeNotifier {
  MemoryService._();
  static final instance = MemoryService._();

  final _store = LocalStore.instance;
  String? _owner;
  List<Memory> _items = [];
  bool loading = false;

  List<Memory> get items => List.unmodifiable(_items);

  String get _key => 'u_${_owner!.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]'), '_')}_memories';

  Future<void> load(String email) async {
    _owner = email;
    final raw = await _store.read(_key);
    if (raw is List) _items = [for (final m in raw) Memory.fromJson((m as Map).cast())];
    notifyListeners();
    unawaited(refresh());
  }

  void unload() {
    _owner = null;
    _items = [];
    notifyListeners();
  }

  Future<void> refresh() async {
    if (_owner == null || ConnectivityService.instance.offline) return;
    loading = true;
    notifyListeners();
    try {
      _items = await Backend.api.getMemories();
      await _save();
    } on ApiException catch (e) {
      if (e.isOffline) ConnectivityService.instance.reportOffline();
    } finally {
      loading = false;
      notifyListeners();
    }
  }

  Future<void> add(String content) async {
    final m = await Backend.api.addMemory(content.trim());
    _items = [m, ..._items];
    notifyListeners();
    await _save();
  }

  Future<void> delete(String id) async {
    await Backend.api.deleteMemory(id);
    _items = _items.where((m) => m.id != id).toList();
    notifyListeners();
    await _save();
  }

  Future<void> clear() async {
    await Backend.api.clearMemories();
    _items = [];
    notifyListeners();
    await _save();
  }

  Future<void> _save() async {
    if (_owner == null) return;
    await _store.write(_key, [for (final m in _items) m.toJson()]);
  }
}
