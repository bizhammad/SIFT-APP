import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import 'models.dart';
import 'sift_api.dart';

/// Server address. Override with `--dart-define=SIFT_API_URL=https://...`.
const kApiBaseUrl = String.fromEnvironment(
  'SIFT_API_URL',
  defaultValue: 'https://sift-backend.adorkserv.dpdns.org',
);

/// Access + refresh tokens in the platform keychain / keystore.
class TokenStore {
  TokenStore([FlutterSecureStorage? storage]) : _s = storage ?? const FlutterSecureStorage();

  final FlutterSecureStorage _s;
  static const _access = 'sift.access_token';
  static const _refresh = 'sift.refresh_token';

  String? _accessCache;
  String? _refreshCache;
  bool _loaded = false;

  Future<void> _load() async {
    if (_loaded) return;
    try {
      _accessCache = await _s.read(key: _access);
      _refreshCache = await _s.read(key: _refresh);
    } catch (_) {
      // keychain unavailable (e.g. right after a reinstall on iOS): signed out
    }
    _loaded = true;
  }

  Future<String?> access() async {
    await _load();
    return _accessCache;
  }

  Future<String?> refresh() async {
    await _load();
    return _refreshCache;
  }

  Future<void> save(String access, String refresh) async {
    _accessCache = access;
    _refreshCache = refresh;
    _loaded = true;
    await _s.write(key: _access, value: access);
    await _s.write(key: _refresh, value: refresh);
  }

  Future<void> clear() async {
    _accessCache = null;
    _refreshCache = null;
    _loaded = true;
    try {
      await _s.delete(key: _access);
      await _s.delete(key: _refresh);
    } catch (_) {}
  }
}

/// [SiftApi] backed by the FastAPI server at [baseUrl] (`/api/v1`).
///
/// Access tokens last 15 minutes; on a 401 the client rotates the refresh
/// token once and retries. When the refresh token is rejected too,
/// [onSessionExpired] fires so the app can return to the welcome screen.
class HttpSiftApi implements SiftApi {
  HttpSiftApi({
    String baseUrl = kApiBaseUrl,
    TokenStore? tokens,
    this.onSessionExpired,
    Dio? dio,
  })  : tokens = tokens ?? TokenStore(),
        _dio = dio ?? Dio(_options(baseUrl)),
        _plain = Dio(_options(baseUrl)) {
    _dio.interceptors.add(QueuedInterceptorsWrapper(
      onRequest: (options, handler) async {
        final t = await this.tokens.access();
        if (t != null && options.extra['auth'] != false) options.headers['Authorization'] = 'Bearer $t';
        handler.next(options);
      },
      onError: (e, handler) async {
        final res = e.response;
        final req = e.requestOptions;
        if (res?.statusCode != 401 || req.extra['auth'] == false || req.extra['retried'] == true) {
          return handler.next(e);
        }
        final ok = await _refreshTokens();
        if (!ok) return handler.next(e);
        req.extra['retried'] = true;
        req.headers['Authorization'] = 'Bearer ${await this.tokens.access()}';
        try {
          handler.resolve(await _dio.fetch<dynamic>(req));
        } on DioException catch (e2) {
          handler.next(e2);
        }
      },
    ));
  }

  static BaseOptions _options(String baseUrl) => BaseOptions(
        baseUrl: '${baseUrl.replaceAll(RegExp(r'/+$'), '')}/api/v1',
        connectTimeout: const Duration(seconds: 12),
        sendTimeout: const Duration(seconds: 20),
        // the assistant can take a while (tool calls + model)
        receiveTimeout: const Duration(seconds: 90),
        contentType: Headers.jsonContentType,
        headers: {'User-Agent': 'SiftApp/1.0'},
      );

  final TokenStore tokens;
  final Dio _dio;

  /// No interceptors: used for refresh so it can't recurse.
  final Dio _plain;

  /// Called once when the server rejects the refresh token (signed out elsewhere,
  /// password changed, account deleted).
  void Function()? onSessionExpired;

  Future<bool>? _refreshing;

  Future<bool> _refreshTokens() => _refreshing ??= () async {
        try {
          final rt = await tokens.refresh();
          if (rt == null) return false;
          final res = await _plain.post<dynamic>('/auth/refresh', data: {'refresh_token': rt});
          final d = _map(res.data);
          await tokens.save(d['access_token'] as String, d['refresh_token'] as String);
          return true;
        } on DioException catch (e) {
          final code = e.response?.statusCode;
          if (code == 401 || code == 403) {
            await tokens.clear();
            onSessionExpired?.call();
          }
          return false;
        } finally {
          _refreshing = null;
        }
      }();

  Future<T> _call<T>(Future<Response<dynamic>> Function() request, T Function(dynamic) parse) async {
    try {
      final res = await request();
      return parse(res.data);
    } on DioException catch (e) {
      throw toApiException(e);
    }
  }

  static ApiException toApiException(DioException e) {
    final res = e.response;
    if (res == null) return const ApiException.offline();
    final data = res.data;
    var code = 'error';
    var message = 'Something went wrong. Please try again.';
    // FastAPI: {"detail": {"code": "...", "message": "..."}} or {"detail": "..."}
    final detail = data is Map ? data['detail'] : null;
    if (detail is Map) {
      code = detail['code'] as String? ?? code;
      message = detail['message'] as String? ?? message;
    } else if (detail is String) {
      code = detail;
    }
    final status = res.statusCode ?? 500;
    // Tunnel / proxy errors (laptop asleep, tunnel down) mean "can't reach the server".
    if (detail == null && (status == 502 || status == 503 || status == 504 || (status >= 520 && status <= 530))) {
      return const ApiException.offline();
    }
    return ApiException(status, code, message);
  }

  static Map<String, dynamic> _map(dynamic d) => (d as Map).cast<String, dynamic>();
  static List<Map<String, dynamic>> _list(dynamic d) {
    // accepts both a bare list and {"items": [...]}
    final l = d is Map ? d['items'] as List : d as List;
    return [for (final e in l) (e as Map).cast<String, dynamic>()];
  }

  static final _noAuth = Options(extra: {'auth': false});

  Future<Me> _signedIn(dynamic d) async {
    final m = _map(d);
    await tokens.save(m['access_token'] as String, m['refresh_token'] as String);
    return Me.fromJson((m['user'] as Map).cast());
  }

  // ── auth ──────────────────────────────────────────────────────────
  @override
  Future<bool> isRegistered(String email) => _call(
        () => _dio.post('/auth/start', data: {'email': email, 'send_code': false}, options: _noAuth),
        (d) => _map(d)['next'] == 'login',
      );

  @override
  Future<CodeSent> sendCode(String email, CodePurpose purpose) => _call(
        () => _dio.post('/auth/resend-code', data: {'email': email, 'purpose': purpose.name}, options: _noAuth),
        (d) => CodeSent(debugCode: _map(d)['debug_code'] as String?),
      );

  @override
  Future<bool> verifyCode(String email, String code, CodePurpose purpose) => _call(
        () => _dio.post('/auth/verify-code',
            data: {'email': email, 'code': code, 'purpose': purpose.name}, options: _noAuth),
        (d) => _map(d)['valid'] == true,
      );

  @override
  Future<Me> register({
    required String email,
    required String code,
    required String password,
    required String displayName,
  }) async {
    final d = await _call(
      () => _dio.post('/auth/register',
          data: {
            'email': email,
            'code': code,
            'password': password,
            'display_name': displayName,
            // the app's setup flow lets people pick their own starter categories
            'seed_categories': false,
          },
          options: _noAuth),
      (d) => d,
    );
    return _signedIn(d);
  }

  @override
  Future<Me> login(String email, String password) async {
    final d = await _call(
      () => _dio.post('/auth/login', data: {'email': email, 'password': password}, options: _noAuth),
      (d) => d,
    );
    return _signedIn(d);
  }

  @override
  Future<Me> loginWithCode(String email, String code) async {
    final d = await _call(
      () => _dio.post('/auth/login-code', data: {'email': email, 'code': code}, options: _noAuth),
      (d) => d,
    );
    return _signedIn(d);
  }

  @override
  Future<void> resetPassword({required String email, required String code, required String newPassword}) => _call(
        () => _dio.post('/auth/reset-password',
            data: {'email': email, 'code': code, 'new_password': newPassword}, options: _noAuth),
        (_) {},
      );

  @override
  Future<void> changePassword({required String current, required String next}) async {
    await _call(
      () => _dio.post('/auth/change-password', data: {'current_password': current, 'new_password': next}),
      (_) {},
    );
    // the server signs out every session, including this one: sign back in
    final me = await getMe();
    await login(me.email, next);
  }

  @override
  Future<void> logout({bool allSessions = false}) async {
    final rt = await tokens.refresh();
    await tokens.clear();
    if (rt == null) return;
    try {
      await _plain.post<dynamic>('/auth/logout', data: {'refresh_token': rt, 'all_sessions': allSessions});
    } catch (_) {
      // offline: the token expires on its own
    }
  }

  @override
  Future<bool> hasSession() async => await tokens.refresh() != null;

  // ── me ────────────────────────────────────────────────────────────
  @override
  Future<Me> getMe() => _call(() => _dio.get('/me'), (d) => Me.fromJson(_map(d)));

  @override
  Future<Me> updateMe({String? displayName, String? avatarId, Map<String, dynamic>? preferences}) => _call(
        () => _dio.patch('/me', data: {
          'display_name': ?displayName,
          'avatar_id': ?avatarId,
          'preferences': ?preferences,
        }),
        (d) => Me.fromJson(_map(d)),
      );

  @override
  Future<List<AvatarOption>> getAvatars() => _call(
        () => _dio.get('/me/avatars'),
        (d) => [for (final (i, a) in _list(d).indexed) AvatarOption.fromJson({'position': i, ...a})],
      );

  @override
  Future<MyPlan> getMyPlan() => _call(() => _dio.get('/me/plan'), (d) => MyPlan.fromJson(_map(d)));

  @override
  Future<Stats> getStats() => _call(() => _dio.get('/me/stats'), (d) => Stats.fromJson(_map(d)));

  @override
  Future<void> deleteMe() async {
    await _call(() => _dio.delete('/me'), (_) {});
    await tokens.clear();
  }

  @override
  Future<List<Plan>> getPlans() =>
      _call(() => _dio.get('/plans'), (d) => [for (final p in _list(d)) Plan.fromJson(p)]);

  @override
  Future<List<PlatformInfo>> getPlatforms() => _call(
        () => _dio.get('/meta/platforms', options: _noAuth),
        (d) => [for (final p in _list(d)) PlatformInfo.fromJson(p)],
      );

  // ── categories ────────────────────────────────────────────────────
  @override
  Future<List<Category>> getCategories() => _call(
        () => _dio.get('/categories'),
        (d) => [for (final c in _list(d)) Category.fromJson(c)],
      );

  @override
  Future<Category> createCategory({required String name, required String description, String? icon}) => _call(
        () => _dio.post('/categories', data: {'name': name, 'description': description, 'icon': ?icon}),
        (d) => Category.fromJson(_map(d)),
      );

  @override
  Future<Category> updateCategory(String id, {String? name, String? description, String? icon}) => _call(
        () => _dio.patch('/categories/$id', data: {'name': ?name, 'description': ?description, 'icon': ?icon}),
        (d) => Category.fromJson(_map(d)),
      );

  @override
  Future<void> deleteCategory(String id) => _call(() => _dio.delete('/categories/$id'), (_) {});

  // ── library ───────────────────────────────────────────────────────
  @override
  Future<SyncResult> syncItems({String? since}) async {
    final items = <SiftItem>[];
    Set<String>? ids;
    String? cursor;
    String serverTime = DateTime.now().toUtc().toIso8601String();
    var first = true;
    do {
      final page = await _call(
        () => _dio.get('/items/sync', queryParameters: {'since': ?since, 'cursor': ?cursor, 'limit': 100}),
        _map,
      );
      if (first) {
        serverTime = page['server_time'] as String;
        final raw = page['ids'] as List?;
        if (raw != null) ids = {for (final i in raw) '$i'};
        first = false;
      }
      items.addAll([for (final i in page['items'] as List) SiftItem.fromJson((i as Map).cast())]);
      cursor = page['next_cursor'] as String?;
    } while (cursor != null);
    return SyncResult(items: items, ids: ids, serverTime: serverTime);
  }

  @override
  Future<ItemPage> getItems(ItemFilters filters, {String? cursor}) => _call(
        () => _dio.get('/items', queryParameters: {...filters.toQuery(), 'cursor': ?cursor}),
        (d) => ItemPage.fromJson(_map(d)),
      );

  @override
  Future<SiftItem> getItem(String id) =>
      _call(() => _dio.get('/items/$id'), (d) => SiftItem.fromJson(_map(d)));

  @override
  Future<Map<String, ItemStatus>> getStatuses(List<String> ids) => _call(
        () => _dio.post('/items/status', data: ids.take(50).toList()),
        (d) => {for (final s in _list(d)) '${s['id']}': ItemStatus.parse(s['status'])},
      );

  @override
  Future<SiftItem> saveLink(String url, {String? note}) => _call(
        () => _dio.post('/items', data: {'url': url, if (note != null && note.trim().isNotEmpty) 'note': note.trim()}),
        (d) => SiftItem.fromJson((_map(d)['item'] as Map).cast()),
      );

  @override
  Future<SiftItem> updateItem(String id, {bool? isFavorite, String? customTitle, String? description}) => _call(
        () => _dio.patch('/items/$id', data: {
          'is_favorite': ?isFavorite,
          'title': ?customTitle,
          'description': ?description,
        }),
        (d) => SiftItem.fromJson(_map(d)),
      );

  @override
  Future<SiftItem> setCategory(String id, String? categoryId) => _call(
        () => _dio.put('/items/$id/category', data: {'category_id': categoryId}),
        (d) => SiftItem.fromJson(_map(d)),
      );

  @override
  Future<SiftItem> keepAsBookmark(String id) =>
      _call(() => _dio.post('/items/$id/bookmark', data: <String, Object>{}), (d) => SiftItem.fromJson(_map(d)));

  @override
  Future<void> deleteItem(String id) => _call(() => _dio.delete('/items/$id'), (_) {});

  @override
  Future<SiftItem> retryItem(String id) =>
      _call(() => _dio.post('/items/$id/retry'), (d) => SiftItem.fromJson(_map(d)));

  @override
  Future<ItemNote> addNote(String itemId, String body) => _call(
        () => _dio.post('/items/$itemId/notes', data: {'body': body}),
        (d) => ItemNote.fromJson(_map(d)),
      );

  @override
  Future<ItemNote> editNote(String itemId, String noteId, String body) => _call(
        () => _dio.patch('/items/$itemId/notes/$noteId', data: {'body': body}),
        (d) => ItemNote.fromJson(_map(d)),
      );

  @override
  Future<void> deleteNote(String itemId, String noteId) =>
      _call(() => _dio.delete('/items/$itemId/notes/$noteId'), (_) {});

  @override
  Future<List<SiftItem>> search(String query, {int limit = 30}) => _call(
        () => _dio.get('/search', queryParameters: {'q': query, 'limit': limit.clamp(1, 50)}),
        (d) => [for (final h in d as List) SiftItem.fromJson(((h as Map)['item'] as Map).cast())],
      );

  // ── assistant ─────────────────────────────────────────────────────
  @override
  Future<({String conversationId, ChatMessageDto reply})> chat(String message, {String? conversationId}) => _call(
        () => _dio.post('/chat', data: {'message': message, 'conversation_id': ?conversationId}),
        (d) {
          final m = _map(d);
          return (
            conversationId: '${m['conversation_id']}',
            reply: ChatMessageDto.fromJson((m['message'] as Map).cast()),
          );
        },
      );

  @override
  Future<List<ConversationInfo>> getConversations() => _call(
        () => _dio.get('/chat/conversations', queryParameters: {'limit': 100}),
        (d) => [for (final c in _list(d)) ConversationInfo.fromJson(c)],
      );

  @override
  Future<List<ChatMessageDto>> getConversation(String id) => _call(
        () => _dio.get('/chat/conversations/$id', queryParameters: {'limit': 300}),
        (d) => [for (final m in _list(d)) ChatMessageDto.fromJson(m)],
      );

  @override
  Future<void> deleteConversation(String id) => _call(() => _dio.delete('/chat/conversations/$id'), (_) {});

  @override
  Future<void> deleteAllConversations() => _call(() => _dio.delete('/chat/conversations'), (_) {});

  @override
  Future<List<Memory>> getMemories() =>
      _call(() => _dio.get('/chat/memories'), (d) => [for (final m in _list(d)) Memory.fromJson(m)]);

  @override
  Future<Memory> addMemory(String content) =>
      _call(() => _dio.post('/chat/memories', data: {'content': content}), (d) => Memory.fromJson(_map(d)));

  @override
  Future<void> deleteMemory(String id) => _call(() => _dio.delete('/chat/memories/$id'), (_) {});

  @override
  Future<void> clearMemories() => _call(() => _dio.delete('/chat/memories'), (_) {});

  // ── notifications ─────────────────────────────────────────────────
  @override
  Future<List<NotificationDto>> getNotifications() => _call(
        () => _dio.get('/notifications'),
        (d) => [for (final n in _list(d)) NotificationDto.fromJson(n)],
      );

  @override
  Future<void> markNotificationsRead([List<String>? ids]) =>
      _call(() => _dio.post('/notifications/read', data: {'ids': ?ids}), (_) {});

  @override
  Future<void> dismissNotification(String id) => _call(() => _dio.delete('/notifications/$id'), (_) {});

  @override
  Future<void> clearNotifications() => _call(() => _dio.delete('/notifications'), (_) {});
}
