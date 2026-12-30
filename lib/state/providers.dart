import 'package:flutter/material.dart' show ThemeMode;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../api/backend.dart';
import '../api/local_cache.dart';
import '../api/models.dart';
import '../api/sift_api.dart';
import '../services/auth_service.dart';
import '../services/connectivity_service.dart';
import '../services/library_repository.dart';

/// The server API ([Backend.api]: HttpSiftApi, or a fake in tests).
final apiProvider = Provider<SiftApi>((ref) => Backend.api);

final cacheProvider = Provider<LocalCache>((ref) => LocalCache());

String get _user => AuthService.instance.currentUser?.email ?? 'anon';

/// "Show cached values first, then refresh."
///
/// On build it returns the cached value right away (if any) and refreshes
/// in the background; with no cache it waits for the network.
abstract class CachedNotifier<T> extends AsyncNotifier<T> {
  String get cacheKey;
  Future<T> fetch(SiftApi api);
  Object? encode(T value);
  T decode(Object json);

  String get _key => '$_user/$cacheKey';

  @override
  Future<T> build() async {
    final cached = await ref.read(cacheProvider).read(_key);
    if (cached != null) {
      try {
        final value = decode(cached);
        Future.microtask(refresh);
        return value;
      } catch (_) {
        // stale shape; fall through to the network
      }
    }
    final value = await fetch(ref.read(apiProvider));
    await ref.read(cacheProvider).write(_key, encode(value));
    return value;
  }

  Future<void> refresh() async {
    try {
      final value = await fetch(ref.read(apiProvider));
      if (!ref.mounted) return;
      state = AsyncData(value);
      await ref.read(cacheProvider).write(_key, encode(value));
    } catch (e, st) {
      // keep showing the cached value when a refresh fails
      if (ref.mounted && !state.hasValue) state = AsyncError(e, st);
    }
  }

  /// Sets [value] locally and in the cache (after a successful PATCH).
  void put(T value) {
    state = AsyncData(value);
    ref.read(cacheProvider).write(_key, encode(value));
  }
}

// ── me ────────────────────────────────────────────────────────────

final meProvider = AsyncNotifierProvider.autoDispose<MeNotifier, Me>(MeNotifier.new);

class MeNotifier extends CachedNotifier<Me> {
  @override
  String get cacheKey => 'me';
  @override
  Future<Me> fetch(SiftApi api) => api.getMe();
  @override
  Object? encode(Me value) => value.toJson();
  @override
  Me decode(Object json) => Me.fromJson((json as Map).cast());

  /// Optimistic: shows the new avatar at once, rolls back on error.
  Future<void> setAvatar(String id) async {
    final before = state.value;
    if (before == null || before.avatarId == id) return;
    state = AsyncData(before.copyWith(avatarId: id));
    try {
      put(await ref.read(apiProvider).updateMe(avatarId: id));
    } catch (_) {
      if (ref.mounted) state = AsyncData(before);
      rethrow;
    }
  }

  /// Trims, checks 1-80 chars, PATCHes.
  Future<void> setDisplayName(String name) async {
    final clean = name.trim();
    if (clean.isEmpty || clean.length > 80) {
      throw const ApiException(422, 'invalid_display_name', 'Use 1 to 80 characters.');
    }
    put(await ref.read(apiProvider).updateMe(displayName: clean));
  }
}

// ── avatars ───────────────────────────────────────────────────────

final avatarsProvider =
    AsyncNotifierProvider.autoDispose<AvatarsNotifier, List<AvatarOption>>(AvatarsNotifier.new);

class AvatarsNotifier extends CachedNotifier<List<AvatarOption>> {
  @override
  String get cacheKey => 'avatars';
  @override
  Future<List<AvatarOption>> fetch(SiftApi api) async =>
      [...await api.getAvatars()]..sort((a, b) => a.position.compareTo(b.position));
  @override
  Object? encode(List<AvatarOption> value) => [for (final a in value) a.toJson()];
  @override
  List<AvatarOption> decode(Object json) =>
      [for (final a in json as List) AvatarOption.fromJson((a as Map).cast())];

  static const _seenKey = 'avatars.seen_unlocked';

  /// Re-fetches the list and returns avatars that became usable since the
  /// last check. Each id is reported once; the first check only records a
  /// baseline (so new accounts don't get a pile of celebrations).
  Future<List<AvatarOption>> checkForUnlocks() async {
    final cache = ref.read(cacheProvider);
    final fresh = await fetch(ref.read(apiProvider));
    if (ref.mounted) put(fresh);
    final key = '$_user/$_seenKey';
    final seenRaw = await cache.read(key);
    final unlocked = {for (final a in fresh) if (a.unlocked) a.id};
    if (seenRaw == null) {
      await cache.write(key, unlocked.toList());
      return const [];
    }
    final seen = {...(seenRaw as List).cast<String>()};
    await cache.write(key, {...seen, ...unlocked}.toList());
    return [for (final a in fresh) if (a.selectable && !seen.contains(a.id)) a];
  }
}

// ── plan, plans, stats, meta ──────────────────────────────────────

final planProvider = AsyncNotifierProvider.autoDispose<PlanNotifier, MyPlan>(PlanNotifier.new);

class PlanNotifier extends CachedNotifier<MyPlan> {
  @override
  String get cacheKey => 'plan';
  @override
  Future<MyPlan> fetch(SiftApi api) => api.getMyPlan();
  @override
  Object? encode(MyPlan value) => value.toJson();
  @override
  MyPlan decode(Object json) => MyPlan.fromJson((json as Map).cast());
}

final statsProvider = AsyncNotifierProvider.autoDispose<StatsNotifier, Stats>(StatsNotifier.new);

class StatsNotifier extends CachedNotifier<Stats> {
  @override
  String get cacheKey => 'stats';
  @override
  Future<Stats> fetch(SiftApi api) => api.getStats();
  @override
  Object? encode(Stats value) => value.toJson();
  @override
  Stats decode(Object json) => Stats.fromJson((json as Map).cast());
}

final plansProvider =
    FutureProvider.autoDispose<List<Plan>>((ref) => ref.read(apiProvider).getPlans());

final platformsProvider =
    FutureProvider.autoDispose<List<PlatformInfo>>((ref) => ref.read(apiProvider).getPlatforms());

final categoriesProvider = AsyncNotifierProvider.autoDispose<CategoriesNotifier, List<Category>>(
    CategoriesNotifier.new);

/// The user's categories, with item counts, from the on-device library.
class CategoriesNotifier extends AsyncNotifier<List<Category>> {
  LibraryRepository get _repo => LibraryRepository.instance;

  @override
  Future<List<Category>> build() async {
    void update() {
      if (ref.mounted) state = AsyncData(_repo.categories);
    }

    _repo.addListener(update);
    ref.onDispose(() => _repo.removeListener(update));
    if (!_repo.loaded) await _repo.ready;
    return _repo.categories;
  }

  Future<void> refresh() => _repo.sync();
}

/// Refreshes everything profile/library numbers depend on.
void refreshAccountData(WidgetRef ref) {
  ref.read(statsProvider.notifier).refresh();
  ref.read(planProvider.notifier).refresh();
  ref.read(categoriesProvider.notifier).refresh();
}

// ── library (on-device copy, see LibraryRepository) ─────────────

class LibraryState {
  const LibraryState({
    required this.items,
    this.syncing = false,
    this.offline = false,
    this.hidden = const {},
  });

  final List<SiftItem> items;
  final bool syncing;

  /// The server can't be reached: this is the last synced library.
  final bool offline;

  /// Items removed locally while their undo snackbar is up.
  final Set<String> hidden;

  List<SiftItem> get visible =>
      hidden.isEmpty ? items : items.where((i) => !hidden.contains(i.id)).toList();

  /// Everything is on the device, so there are no more pages to load.
  bool get hasMore => false;
  bool get loadingMore => false;
}

final libraryProvider = AsyncNotifierProvider.autoDispose
    .family<LibraryNotifier, LibraryState, ItemFilters>(LibraryNotifier.new);

/// One filtered view of the library. Reads from [LibraryRepository], so it
/// works offline and updates as soon as anything changes.
class LibraryNotifier extends AsyncNotifier<LibraryState> {
  LibraryNotifier(this.filters);
  final ItemFilters filters;

  LibraryRepository get _repo => LibraryRepository.instance;
  ConnectivityService get _net => ConnectivityService.instance;
  Set<String> _hidden = const {};

  LibraryState _compute() => LibraryState(
        items: _repo.query(filters),
        syncing: _repo.syncing,
        offline: _net.offline,
        hidden: _hidden,
      );

  @override
  Future<LibraryState> build() async {
    void update() {
      if (ref.mounted) state = AsyncData(_compute());
    }

    _repo.addListener(update);
    _net.addListener(update);
    ref.onDispose(() {
      _repo.removeListener(update);
      _net.removeListener(update);
    });
    if (!_repo.loaded) await _repo.ready;
    return _compute();
  }

  /// Pull to refresh: re-downloads the whole library.
  Future<void> refresh() => _repo.sync(full: true);

  Future<void> loadMore() async {}

  /// Kept for screens that hand back an edited item; the repository already has it.
  void replace(SiftItem item) {}

  Future<void> toggleFavorite(SiftItem item) => _repo.setFavorite(item.id, !item.isFavorite);

  Future<void> moveTo(SiftItem item, String? categoryId) => _repo.moveTo(item.id, categoryId);

  /// Hides an item while its undo snackbar is visible.
  void hide(String id) {
    _hidden = {..._hidden, id};
    state = AsyncData(_compute());
  }

  void unhide(String id) {
    _hidden = {..._hidden}..remove(id);
    if (ref.mounted) state = AsyncData(_compute());
  }

  /// Deletes once the undo window has passed (queued if offline).
  Future<void> commitDelete(String id) async {
    await _repo.delete(id);
    _hidden = {..._hidden}..remove(id);
    if (ref.mounted) state = AsyncData(_compute());
  }
}

/// One item for the detail screen: the on-device copy, refreshed from the
/// server when online.
final itemProvider =
    AsyncNotifierProvider.autoDispose.family<ItemNotifier, SiftItem, String>(ItemNotifier.new);

class ItemNotifier extends AsyncNotifier<SiftItem> {
  ItemNotifier(this.id);
  final String id;

  LibraryRepository get _repo => LibraryRepository.instance;

  @override
  Future<SiftItem> build() async {
    void update() {
      final i = _repo.byId(id);
      if (ref.mounted && i != null) state = AsyncData(i);
    }

    _repo.addListener(update);
    ref.onDispose(() => _repo.removeListener(update));
    if (!_repo.loaded) await _repo.ready;
    final local = _repo.byId(id);
    if (local != null) {
      // fresh details in the background (e.g. processing just finished)
      Future.microtask(() => _repo.refreshItem(id));
      return local;
    }
    final fresh = await _repo.refreshItem(id);
    if (fresh == null) throw const ApiException(404, 'item_not_found', 'That save no longer exists.');
    return fresh;
  }

  Future<void> patch({
    String? categoryId,
    bool clearCategory = false,
    bool? isFavorite,
    ItemStatus? status,
    String? customTitle,
    String? description,
  }) async {
    if (categoryId != null || clearCategory) await _repo.moveTo(id, clearCategory ? null : categoryId);
    if (isFavorite != null) await _repo.setFavorite(id, isFavorite);
    if (customTitle != null) await _repo.rename(id, customTitle);
    if (description != null) await _repo.describe(id, description);
    if (status == ItemStatus.bookmark) await _repo.keepAsBookmark(id);
  }

  Future<void> retry() => _repo.retry(id);

  Future<void> addNote(String body) => _repo.addNote(id, body);

  Future<void> editNote(String noteId, String body) => _repo.editNote(id, noteId, body);

  Future<void> deleteNote(String noteId) => _repo.deleteNote(id, noteId);

  Future<void> delete() => _repo.delete(id);
}

// ── app settings (local only) ─────────────────────────────────────

enum LibraryView { grid, list }

class AppSettings {
  const AppSettings({
    this.themeMode = ThemeMode.system,
    this.libraryView = LibraryView.grid,
    this.onboardingDismissed = false,
    this.shareHelpOpened = false,
    this.readItemIds = const {},
  });
  final ThemeMode themeMode;
  final LibraryView libraryView;
  final bool onboardingDismissed;
  final bool shareHelpOpened;
  final Set<String> readItemIds;

  AppSettings copyWith({
    ThemeMode? themeMode,
    LibraryView? libraryView,
    bool? onboardingDismissed,
    bool? shareHelpOpened,
    Set<String>? readItemIds,
  }) =>
      AppSettings(
        themeMode: themeMode ?? this.themeMode,
        libraryView: libraryView ?? this.libraryView,
        onboardingDismissed: onboardingDismissed ?? this.onboardingDismissed,
        shareHelpOpened: shareHelpOpened ?? this.shareHelpOpened,
        readItemIds: readItemIds ?? this.readItemIds,
      );
}

final appSettingsProvider =
    NotifierProvider<AppSettingsNotifier, AppSettings>(AppSettingsNotifier.new);

class AppSettingsNotifier extends Notifier<AppSettings> {
  static const _key = 'app_settings';

  @override
  AppSettings build() {
    _load();
    return const AppSettings();
  }

  Future<void> _load() async {
    final j = await ref.read(cacheProvider).read(_key);
    if (j is! Map) return;
    final read = (j['read_item_ids'] as List?)?.whereType<String>().toSet() ?? const <String>{};
    state = AppSettings(
      themeMode: ThemeMode.values.asNameMap()[j['theme']] ?? ThemeMode.system,
      libraryView: LibraryView.values.asNameMap()[j['library_view']] ?? LibraryView.grid,
      onboardingDismissed: j['onboarding_dismissed'] as bool? ?? false,
      shareHelpOpened: j['share_help_opened'] as bool? ?? false,
      readItemIds: read,
    );
  }

  void _save() => ref.read(cacheProvider).write(_key, {
        'theme': state.themeMode.name,
        'library_view': state.libraryView.name,
        'onboarding_dismissed': state.onboardingDismissed,
        'share_help_opened': state.shareHelpOpened,
        'read_item_ids': state.readItemIds.toList(),
      });

  void setThemeMode(ThemeMode m) {
    state = state.copyWith(themeMode: m);
    _save();
  }

  void setLibraryView(LibraryView v) {
    state = state.copyWith(libraryView: v);
    _save();
  }

  void dismissOnboarding() {
    if (state.onboardingDismissed) return;
    state = state.copyWith(onboardingDismissed: true);
    _save();
  }

  void markShareHelpOpened() {
    if (state.shareHelpOpened) return;
    state = state.copyWith(shareHelpOpened: true);
    _save();
  }

  void markRead(String itemId) {
    if (state.readItemIds.contains(itemId)) return;
    state = state.copyWith(readItemIds: {...state.readItemIds, itemId});
    _save();
  }
}
