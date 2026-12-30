import 'dart:async';
import 'dart:math';

import 'package:flutter/foundation.dart' hide Category;
import 'package:flutter/widgets.dart' show AppLifecycleState, WidgetsBinding;
import 'package:flutter_cache_manager/flutter_cache_manager.dart';

import '../api/backend.dart';
import '../api/local_store.dart';
import '../api/models.dart';
import 'connectivity_service.dart';

/// One change made while offline (or not yet confirmed by the server).
class PendingOp {
  PendingOp({required this.id, required this.type, required this.itemId, this.data = const {}, DateTime? at})
      : at = at ?? DateTime.now();

  final String id;

  /// save | favorite | rename | describe | move | bookmark | delete |
  /// note_add | note_edit | note_delete
  final String type;
  String itemId;
  final Map<String, dynamic> data;
  final DateTime at;

  Map<String, Object?> toJson() =>
      {'id': id, 'type': type, 'item_id': itemId, 'data': data, 'at': at.toIso8601String()};

  factory PendingOp.fromJson(Map<String, dynamic> j) => PendingOp(
        id: j['id'] as String,
        type: j['type'] as String,
        itemId: j['item_id'] as String,
        data: ((j['data'] as Map?) ?? const {}).cast<String, dynamic>(),
        at: DateTime.tryParse(j['at'] as String? ?? ''),
      );
}

/// The signed-in user's library, kept on the device.
///
/// Local first: screens read from here, so everything saved (summaries,
/// transcripts, notes, thumbnails) is available offline. The server is synced
/// incrementally with GET /items/sync. Changes apply on the device at once
/// and wait in an outbox until the server confirms them, so they also work
/// offline and are sent when the connection comes back.
class LibraryRepository extends ChangeNotifier {
  LibraryRepository._();
  static final instance = LibraryRepository._();

  static const pollEvery = Duration(seconds: 5);

  /// Off in tests (no image cache plugin there).
  static bool prefetchThumbnails = true;

  /// Off in widget tests (no periodic timers may outlive a test).
  static bool pollProcessing = true;

  final _store = LocalStore.instance;
  final _rng = Random();
  ConnectivityService get _net => ConnectivityService.instance;

  String? _owner;
  final _items = <String, SiftItem>{};
  var _categories = <Category>[];
  final _outbox = <PendingOp>[];
  String? _since;
  DateTime? lastSynced;

  bool _loaded = false;
  Completer<void> _ready = Completer<void>();
  bool syncing = false;
  Future<bool>? _flushing;
  Timer? _poll;
  Timer? _persistTimer;
  StreamSubscription<void>? _reconnectSub;

  /// The last sync error that wasn't "offline".
  ApiException? lastError;

  /// Messages for changes the server refused (shown as snackbars).
  final _problems = StreamController<String>.broadcast();
  Stream<String> get problems => _problems.stream;

  bool get isOpen => _owner != null;
  bool get loaded => _loaded;
  Future<void> get ready => _ready.future;
  int get pendingCount => _outbox.length;
  bool get hasPending => _outbox.isNotEmpty;

  // ── lifecycle ─────────────────────────────────────────────────────

  String _key(String name) => 'u_${_owner!}_$name';

  /// Loads [owner]'s library from the device, then syncs in the background.
  Future<void> open(String owner) async {
    final key = owner.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]'), '_');
    if (_owner == key) return;
    _close();
    _owner = key;
    try {
      final items = await _store.read(_key('items'));
      final cats = await _store.read(_key('categories'));
      final meta = await _store.read(_key('meta'));
      final outbox = await _store.read(_key('outbox'));
      if (_owner != key) return;
      if (items is List) {
        for (final j in items) {
          final i = SiftItem.fromJson((j as Map).cast());
          _items[i.id] = i;
        }
      }
      if (cats is List) _categories = [for (final c in cats) Category.fromJson((c as Map).cast())];
      if (meta is Map) {
        _since = meta['since'] as String?;
        lastSynced = DateTime.tryParse(meta['last_synced'] as String? ?? '');
      }
      if (outbox is List) _outbox.addAll([for (final o in outbox) PendingOp.fromJson((o as Map).cast())]);
    } catch (_) {
      // corrupt cache: start fresh, the sync refills it
    }
    _loaded = true;
    if (!_ready.isCompleted) _ready.complete();
    notifyListeners();
    _reconnectSub = _net.reconnected.listen((_) => sync());
    unawaited(sync());
  }

  void _close() {
    _poll?.cancel();
    _persistTimer?.cancel();
    _reconnectSub?.cancel();
    _owner = null;
    _items.clear();
    _categories = [];
    _outbox.clear();
    _since = null;
    lastSynced = null;
    lastError = null;
    _loaded = false;
    _ready = Completer<void>();
  }

  /// Signs out of the library. With [wipe], removes this user's data from the device.
  Future<void> close({bool wipe = false}) async {
    final owner = _owner;
    // keeping the data: save it first; wiping: drop everything right away
    if (owner != null && !wipe) await _persistNow();
    _close();
    notifyListeners();
    if (wipe && owner != null) await _store.removePrefix('u_${owner}_');
  }

  // ── reads ─────────────────────────────────────────────────────────

  List<SiftItem> get items =>
      _items.values.toList()..sort((a, b) => b.createdAt.compareTo(a.createdAt));

  SiftItem? byId(String id) => _items[id];

  List<SiftItem> query(ItemFilters f) => items.where(f.matches).toList();

  /// Categories with item counts worked out on the device (right offline too).
  List<Category> get categories {
    final counts = <String?, int>{};
    for (final i in _items.values) {
      counts[i.categoryId] = (counts[i.categoryId] ?? 0) + 1;
    }
    return [for (final c in _categories) c.copyWith(itemCount: counts[c.id] ?? 0)]
      ..sort((a, b) => a.position.compareTo(b.position));
  }

  int get uncategorizedCount => _items.values.where((i) => i.categoryId == null).length;

  /// Offline search: every word must appear somewhere in the item; title
  /// matches rank first.
  List<SiftItem> searchLocal(String query) {
    final words = query.toLowerCase().split(RegExp(r'\s+')).where((w) => w.isNotEmpty).toList();
    if (words.isEmpty) return const [];
    final scored = <(SiftItem, int)>[];
    for (final i in _items.values) {
      final text = i.searchText;
      if (!words.every(text.contains)) continue;
      final title = i.displayTitle.toLowerCase();
      scored.add((i, words.where(title.contains).length * 10 + words.length));
    }
    scored.sort((a, b) {
      final s = b.$2.compareTo(a.$2);
      return s != 0 ? s : b.$1.createdAt.compareTo(a.$1.createdAt);
    });
    return [for (final (i, _) in scored) i];
  }

  // ── sync ──────────────────────────────────────────────────────────

  /// Sends queued changes, then pulls what changed on the server.
  /// [full] re-downloads everything (pull to refresh).
  Future<void> sync({bool full = false}) {
    if (_owner == null) return Future.value();
    // callers share a sync that's already running
    return _inflight ??= _sync(full: full).whenComplete(() => _inflight = null);
  }

  Future<void>? _inflight;

  Future<void> _sync({required bool full}) async {
    if (_net.offline && !await _net.check()) return;
    final owner = _owner;
    syncing = true;
    notifyListeners();
    try {
      await _flush();
      if (_owner != owner || (_outbox.isNotEmpty && _net.offline)) return;
      final api = Backend.api;
      final catsVersion = _catsVersion;
      final cats = await api.getCategories();
      final r = await api.syncItems(since: full ? null : _since);
      if (_owner != owner) return;
      // a category changed on this device while we were fetching: that list is stale
      if (catsVersion == _catsVersion) _categories = cats;
      for (final i in r.items) {
        _items[i.id] = i;
      }
      if (r.ids != null) {
        _items.removeWhere((id, _) => !id.startsWith(localIdPrefix) && !r.ids!.contains(id));
      }
      _reapplyPending();
      _since = r.serverTime;
      lastSynced = DateTime.now();
      lastError = null;
      _net.reportOnline();
      _schedulePersist();
      unawaited(_prefetchThumbnails(r.items));
    } on ApiException catch (e) {
      if (e.isOffline) {
        _net.reportOffline();
      } else {
        lastError = e;
      }
    } catch (_) {
      // unexpected payload; keep what we have
    } finally {
      syncing = false;
      if (_owner == owner) {
        _schedulePoll();
        notifyListeners();
      }
    }
  }

  /// Fetches one item's latest details (detail screen, finished processing).
  Future<SiftItem?> refreshItem(String id) async {
    if (id.startsWith(localIdPrefix) || _net.offline) return _items[id];
    try {
      final fresh = await Backend.api.getItem(id);
      _items[id] = fresh;
      _reapplyPending(onlyItem: id);
      _schedulePersist();
      notifyListeners();
      return _items[id];
    } on ApiException catch (e) {
      if (e.isOffline) _net.reportOffline();
      if (e.statusCode == 404 && !_outbox.any((o) => o.itemId == id)) {
        _items.remove(id);
        _schedulePersist();
        notifyListeners();
        return null;
      }
      return _items[id];
    }
  }

  /// While items are processing (and the app is open), checks on them.
  void _schedulePoll() {
    _poll?.cancel();
    if (!pollProcessing) return;
    if (!_items.values.any((i) => i.status == ItemStatus.processing && !i.isLocal)) return;
    _poll = Timer.periodic(pollEvery, (_) => _pollProcessing());
  }

  Future<void> _pollProcessing() async {
    AppLifecycleState? life;
    try {
      life = WidgetsBinding.instance.lifecycleState;
    } catch (_) {
      // no binding (headless tests)
    }
    if (life != null && life != AppLifecycleState.resumed) return;
    if (_net.offline) return;
    final ids = [
      for (final i in _items.values)
        if (i.status == ItemStatus.processing && !i.isLocal) i.id,
    ];
    if (ids.isEmpty) {
      _poll?.cancel();
      return;
    }
    try {
      final statuses = await Backend.api.getStatuses(ids);
      final done = [for (final e in statuses.entries) if (e.value != ItemStatus.processing) e.key];
      final gone = ids.where((id) => !statuses.containsKey(id)).toList();
      for (final id in [...done, ...gone]) {
        await refreshItem(id);
      }
      if (done.isNotEmpty) unawaited(_prefetchThumbnails([for (final id in done) ?_items[id]]));
    } on ApiException catch (e) {
      if (e.isOffline) _net.reportOffline();
    }
    if (!_items.values.any((i) => i.status == ItemStatus.processing && !i.isLocal)) _poll?.cancel();
  }

  /// Downloads thumbnails into the image cache so they show offline.
  Future<void> _prefetchThumbnails(List<SiftItem> items) async {
    if (!prefetchThumbnails) return;
    final cache = DefaultCacheManager();
    for (final i in items.take(300)) {
      final url = i.thumbnailUrl;
      if (url == null || url.isEmpty) continue;
      try {
        if (await cache.getFileFromCache(url) == null) await cache.downloadFile(url);
      } catch (_) {
        // a missing thumbnail is fine
      }
      if (_net.offline) return;
    }
  }

  // ── changes (optimistic + outbox) ─────────────────────────────────

  String _newId() => '$localIdPrefix${DateTime.now().microsecondsSinceEpoch}${_rng.nextInt(1 << 20)}';

  Future<void> _enqueue(PendingOp op) async {
    _apply(op);
    _outbox.add(op);
    _schedulePersist();
    notifyListeners();
    unawaited(_flushSoon());
  }

  /// Saves a shared or pasted link. Works offline: the item shows up at once
  /// and is sent when the connection is back.
  Future<SiftItem> saveLink(String url, {String? note}) async {
    final clean = url.trim();
    final id = _newId();
    final local = SiftItem(
      id: id,
      url: clean,
      platform: SiftPlatform.fromUrl(clean),
      status: ItemStatus.processing,
      title: _titleFor(clean),
      createdAt: DateTime.now(),
      statusMessage: 'Waiting to be sent to Sift.',
      notes: [
        if (note != null && note.trim().isNotEmpty)
          ItemNote(id: _newId(), body: note.trim(), createdAt: DateTime.now()),
      ],
    );
    _items[id] = local;
    await _enqueue(PendingOp(id: _newId(), type: 'save', itemId: id, data: {'url': clean, 'note': ?note}));
    return _items[id] ?? local;
  }

  static String _titleFor(String url) {
    final u = Uri.tryParse(url);
    if (u == null || u.host.isEmpty) return url;
    return u.host.replaceFirst(RegExp(r'^www\.'), '');
  }

  Future<void> setFavorite(String id, bool value) =>
      _enqueue(PendingOp(id: _newId(), type: 'favorite', itemId: id, data: {'value': value}));

  Future<void> rename(String id, String title) =>
      _enqueue(PendingOp(id: _newId(), type: 'rename', itemId: id, data: {'title': title}));

  Future<void> describe(String id, String text) =>
      _enqueue(PendingOp(id: _newId(), type: 'describe', itemId: id, data: {'text': text}));

  Future<void> moveTo(String id, String? categoryId) =>
      _enqueue(PendingOp(id: _newId(), type: 'move', itemId: id, data: {'category_id': categoryId}));

  Future<void> keepAsBookmark(String id) => _enqueue(PendingOp(id: _newId(), type: 'bookmark', itemId: id));

  Future<void> delete(String id) async {
    // an item that never reached the server just disappears with its queued changes
    if (id.startsWith(localIdPrefix)) {
      _items.remove(id);
      _outbox.removeWhere((o) => o.itemId == id);
      _schedulePersist();
      notifyListeners();
      return;
    }
    await _enqueue(PendingOp(id: _newId(), type: 'delete', itemId: id));
  }

  Future<void> addNote(String itemId, String body) =>
      _enqueue(PendingOp(id: _newId(), type: 'note_add', itemId: itemId, data: {'note_id': _newId(), 'body': body}));

  Future<void> editNote(String itemId, String noteId, String body) =>
      _enqueue(PendingOp(id: _newId(), type: 'note_edit', itemId: itemId, data: {'note_id': noteId, 'body': body}));

  Future<void> deleteNote(String itemId, String noteId) async {
    if (noteId.startsWith(localIdPrefix)) {
      // never sent: drop the queued add and any edits instead
      final pending = _outbox.any((o) => o.type == 'note_add' && o.data['note_id'] == noteId);
      final savePending = _outbox.where((o) => o.type == 'save' && o.itemId == itemId).firstOrNull;
      if (pending || savePending != null) {
        _outbox.removeWhere((o) => o.data['note_id'] == noteId);
        savePending?.data.remove('note');
        final i = _items[itemId];
        if (i != null) _items[itemId] = i.copyWith(notes: i.notes.where((n) => n.id != noteId).toList());
        _schedulePersist();
        notifyListeners();
        return;
      }
    }
    await _enqueue(PendingOp(id: _newId(), type: 'note_delete', itemId: itemId, data: {'note_id': noteId}));
  }

  /// Retry needs the server (it restarts processing there).
  Future<void> retry(String id) async {
    _requireOnline();
    final updated = await _online(() => Backend.api.retryItem(id));
    final old = _items[id];
    _items[id] = _keepDetails(old, updated);
    _schedulePersist();
    _schedulePoll();
    notifyListeners();
  }

  /// Applies an op to the local copy. Idempotent, so it can be re-applied
  /// on top of fresh server data while the op is still queued.
  void _apply(PendingOp op) {
    final i = _items[op.itemId];
    if (op.type == 'delete') {
      _items.remove(op.itemId);
      return;
    }
    if (i == null) return;
    final d = op.data;
    _items[op.itemId] = switch (op.type) {
      'favorite' => i.copyWith(isFavorite: d['value'] as bool),
      'rename' => i.copyWith(customTitle: d['title'] as String),
      'describe' => i.copyWith(description: d['text'] as String),
      'move' => i.copyWith(categoryId: d['category_id'] as String?),
      'bookmark' => i.copyWith(status: ItemStatus.bookmark),
      'note_add' => i.notes.any((n) => n.id == d['note_id'])
          ? i
          : i.copyWith(notes: [
              ...i.notes,
              ItemNote(id: d['note_id'] as String, body: d['body'] as String, createdAt: op.at),
            ]),
      'note_edit' => i.copyWith(notes: [
          for (final n in i.notes)
            n.id == d['note_id']
                ? ItemNote(id: n.id, body: d['body'] as String, viaAssistant: n.viaAssistant, createdAt: n.createdAt)
                : n,
        ]),
      'note_delete' => i.copyWith(notes: i.notes.where((n) => n.id != d['note_id']).toList()),
      _ => i,
    };
  }

  void _reapplyPending({String? onlyItem}) {
    for (final op in _outbox) {
      if (onlyItem == null || op.itemId == onlyItem) _apply(op);
    }
  }

  // ── outbox ────────────────────────────────────────────────────────

  Future<void> _flushSoon() async {
    if (_net.offline) return;
    final changed = await _flush();
    if (changed) {
      _schedulePersist();
      _schedulePoll();
      notifyListeners();
    }
  }

  /// Sends queued changes in order. Stops at the first one that can't be
  /// sent yet (offline / server error); drops ones the server refuses.
  Future<bool> _flush() =>
      _flushing ??= _drainOutbox().whenComplete(() => _flushing = null);

  Future<bool> _drainOutbox() async {
    final owner = _owner;
    if (owner == null) return false;
    var changed = false;
    while (_owner == owner && _outbox.isNotEmpty) {
      final op = _outbox.first;
      try {
        await _send(op);
        if (_owner != owner) return false;
        _outbox.remove(op);
        changed = true;
        _net.reportOnline();
      } on ApiException catch (e) {
        if (_owner != owner) return false;
        if (e.isOffline) {
          _net.reportOffline();
          break;
        }
        final dailyLimit = e.code == 'daily_quota';
        if (!e.isPermanent && !dailyLimit) break; // 5xx / rate limit: later
        _outbox.remove(op);
        _drop(op, e);
        changed = true;
      }
    }
    if (changed) _schedulePersist();
    return changed;
  }

  Future<void> _send(PendingOp op) async {
    final api = Backend.api;
    final d = op.data;
    final id = op.itemId;
    switch (op.type) {
      case 'save':
        final local = _items[id];
        final saved = await api.saveLink(d['url'] as String, note: d['note'] as String?);
        _remapItem(id, saved.id);
        // keep any notes added offline until the server's copy arrives
        _items[saved.id] = saved.copyWith(notes: local?.notes.where((n) => n.isLocal).toList() ?? const []);
        _reapplyPending(onlyItem: saved.id);
        if (d['note'] != null) {
          // the note travelled with the save; its local copy goes once the server copy arrives
          unawaited(refreshItem(saved.id));
        }
      case 'favorite':
        _merge(await api.updateItem(id, isFavorite: d['value'] as bool));
      case 'rename':
        _merge(await api.updateItem(id, customTitle: d['title'] as String));
      case 'describe':
        _merge(await api.updateItem(id, description: d['text'] as String));
      case 'move':
        final updated = await api.setCategory(id, d['category_id'] as String?);
        _merge(updated, shallow: true);
      case 'bookmark':
        _merge(await api.keepAsBookmark(id));
      case 'delete':
        try {
          await api.deleteItem(id);
        } on ApiException catch (e) {
          if (e.statusCode != 404) rethrow;
        }
      case 'note_add':
        final note = await api.addNote(id, d['body'] as String);
        final temp = d['note_id'] as String;
        for (final o in _outbox) {
          if (o.data['note_id'] == temp) o.data['note_id'] = note.id;
        }
        final i = _items[id];
        if (i != null) {
          _items[id] = i.copyWith(notes: [for (final n in i.notes) n.id == temp ? note : n]);
        }
      case 'note_edit':
        final note = await api.editNote(id, d['note_id'] as String, d['body'] as String);
        final i = _items[id];
        if (i != null) _items[id] = i.copyWith(notes: [for (final n in i.notes) n.id == note.id ? note : n]);
      case 'note_delete':
        try {
          await api.deleteNote(id, d['note_id'] as String);
        } on ApiException catch (e) {
          if (e.statusCode != 404) rethrow;
        }
    }
  }

  /// The server gave a local item its real id.
  void _remapItem(String from, String to) {
    _items.remove(from);
    for (final o in _outbox) {
      if (o.itemId == from) o.itemId = to;
    }
  }

  /// Merges a server copy, keeping detail fields a short response lacks.
  void _merge(SiftItem fresh, {bool shallow = false}) {
    final old = _items[fresh.id];
    _items[fresh.id] = shallow ? _keepDetails(old, fresh) : fresh;
    _reapplyPending(onlyItem: fresh.id);
  }

  static SiftItem _keepDetails(SiftItem? old, SiftItem fresh) {
    if (old == null) return fresh;
    return SiftItem(
      id: fresh.id,
      url: fresh.url,
      platform: fresh.platform,
      status: fresh.status,
      title: fresh.title,
      customTitle: old.customTitle,
      author: fresh.author ?? old.author,
      thumbnailUrl: fresh.thumbnailUrl ?? old.thumbnailUrl,
      mediaType: fresh.mediaType ?? old.mediaType,
      categoryId: fresh.categoryId,
      isFavorite: fresh.isFavorite,
      summary: fresh.summary ?? old.summary,
      takeaways: old.takeaways,
      description: old.description,
      onScreen: old.onScreen,
      transcript: old.transcript,
      caption: old.caption,
      topics: old.topics,
      notes: old.notes,
      createdAt: fresh.createdAt,
      statusMessage: fresh.statusMessage,
      suggestions: fresh.suggestions,
    );
  }

  /// The server refused a queued change: undo it locally and say why.
  void _drop(PendingOp op, ApiException e) {
    final item = _items[op.itemId];
    final name = item == null ? 'an item' : '"${item.displayTitle}"';
    switch (op.type) {
      case 'save':
        _items.remove(op.itemId);
        _outbox.removeWhere((o) => o.itemId == op.itemId);
        _problems.add("Couldn't save ${op.data['url']}: ${e.message}");
      case 'delete':
        _problems.add("Couldn't delete $name: ${e.message}");
      default:
        if (e.statusCode == 404) {
          _items.remove(op.itemId);
          _outbox.removeWhere((o) => o.itemId == op.itemId);
        } else {
          _problems.add("Couldn't update $name: ${e.message}");
        }
    }
    // the next sync restores the server's version of anything we undid
    _since = null;
  }

  // ── categories (need the server: the AI sorts with them) ─────────

  /// Bumped on every local category change (see [sync]).
  int _catsVersion = 0;

  Future<Category> createCategory({required String name, required String description, String? icon}) async {
    _requireOnline();
    final c = await _online(() => Backend.api.createCategory(name: name, description: description, icon: icon));
    _catsVersion++;
    _categories = [..._categories.where((x) => x.id != c.id), c];
    _schedulePersist();
    notifyListeners();
    return c;
  }

  Future<Category> updateCategory(String id, {String? name, String? description, String? icon}) async {
    _requireOnline();
    final c = await _online(() => Backend.api.updateCategory(id, name: name, description: description, icon: icon));
    _catsVersion++;
    _categories = [for (final x in _categories) x.id == id ? c : x];
    _schedulePersist();
    notifyListeners();
    return c;
  }

  Future<void> deleteCategory(String id) async {
    _requireOnline();
    await _online(() => Backend.api.deleteCategory(id));
    _catsVersion++;
    _categories = _categories.where((c) => c.id != id).toList();
    for (final i in _items.values.where((i) => i.categoryId == id).toList()) {
      _items[i.id] = i.copyWith(categoryId: null);
    }
    _schedulePersist();
    notifyListeners();
  }

  void _requireOnline() {
    if (_net.offline) throw const ApiException(0, 'offline', "You're offline. Connect to the internet to do this.");
  }

  Future<T> _online<T>(Future<T> Function() call) async {
    try {
      final r = await call();
      _net.reportOnline();
      return r;
    } on ApiException catch (e) {
      if (e.isOffline) _net.reportOffline();
      rethrow;
    }
  }

  // ── persistence ───────────────────────────────────────────────────

  void _schedulePersist() {
    _persistTimer?.cancel();
    _persistTimer = Timer(const Duration(milliseconds: 400), _persistNow);
  }

  Future<void> _persistNow() async {
    _persistTimer?.cancel();
    if (_owner == null) return;
    await Future.wait([
      _store.write(_key('items'), [for (final i in _items.values) i.toJson()]),
      _store.write(_key('categories'), [for (final c in _categories) c.toJson()]),
      _store.write(_key('outbox'), [for (final o in _outbox) o.toJson()]),
      _store.write(_key('meta'), {'since': _since, 'last_synced': lastSynced?.toIso8601String()}),
    ]);
  }

  @visibleForTesting
  Future<void> flushForTest() => _flushSoon();
}
