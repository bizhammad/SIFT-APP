import 'models.dart';

/// Support address used by "Contact us to upgrade".
const kSupportEmail = 'support@sift.app';

/// Every backend call the app makes. Screens never talk to HTTP directly:
/// [HttpSiftApi] talks to the FastAPI server, [FakeSiftApi] is an in-memory
/// stand-in for tests. Picked in `apiProvider` (lib/state/providers.dart).
///
/// Failures throw [ApiException] (`isOffline` when the server can't be reached).
abstract class SiftApi {
  // ── auth ────────────────────────────────────────────
  /// True when [email] already has an account (POST /auth/start, no code sent).
  Future<bool> isRegistered(String email);

  /// Emails a 6-digit code (POST /auth/resend-code).
  Future<CodeSent> sendCode(String email, CodePurpose purpose);

  /// Checks a code without using it up (POST /auth/verify-code).
  Future<bool> verifyCode(String email, String code, CodePurpose purpose);

  /// POST /auth/register. Signs in.
  Future<Me> register({
    required String email,
    required String code,
    required String password,
    required String displayName,
  });

  /// POST /auth/login. Signs in.
  Future<Me> login(String email, String password);

  /// POST /auth/login-code. Signs in.
  Future<Me> loginWithCode(String email, String code);

  /// POST /auth/reset-password (then sign in with the new password).
  Future<void> resetPassword({required String email, required String code, required String newPassword});

  /// POST /auth/change-password {current_password, new_password}
  Future<void> changePassword({required String current, required String next});

  /// POST /auth/logout {refresh_token, all_sessions}. Always forgets the
  /// tokens on this device, even when the server can't be reached.
  Future<void> logout({bool allSessions = false});

  /// Whether this device holds a session (tokens) for the server.
  Future<bool> hasSession();

  // ── me ──────────────────────────────────────────────
  /// GET /me
  Future<Me> getMe();

  /// PATCH /me {display_name?, avatar_id?, preferences?}
  /// 403 avatar_locked, 400 unknown_avatar.
  Future<Me> updateMe({String? displayName, String? avatarId, Map<String, dynamic>? preferences});

  /// GET /me/avatars
  Future<List<AvatarOption>> getAvatars();

  /// GET /me/plan
  Future<MyPlan> getMyPlan();

  /// GET /me/stats
  Future<Stats> getStats();

  /// DELETE /me
  Future<void> deleteMe();

  // ── plans & meta ────────────────────────────────────
  /// GET /plans
  Future<List<Plan>> getPlans();

  /// GET /meta/platforms
  Future<List<PlatformInfo>> getPlatforms();

  // ── categories ──────────────────────────────────────
  /// GET /categories
  Future<List<Category>> getCategories();

  /// POST /categories. 403 plan_limit, 409 category_exists.
  Future<Category> createCategory({required String name, required String description, String? icon});

  /// PATCH /categories/{id}
  Future<Category> updateCategory(String id, {String? name, String? description, String? icon});

  /// DELETE /categories/{id}. Its items become uncategorized.
  Future<void> deleteCategory(String id);

  // ── library ─────────────────────────────────────────
  /// GET /items/sync (all pages). Pass the previous `serverTime` as [since].
  Future<SyncResult> syncItems({String? since});

  /// GET /items?cursor=&category_id=&uncategorized=&platform=&status=&favorites=
  Future<ItemPage> getItems(ItemFilters filters, {String? cursor});

  /// GET /items/{id}
  Future<SiftItem> getItem(String id);

  /// POST /items/status: current status of several items.
  Future<Map<String, ItemStatus>> getStatuses(List<String> ids);

  /// POST /items {url, note?}. Returns the new (processing) item.
  /// 429 daily_quota, 400 no_link / unsafe_link.
  Future<SiftItem> saveLink(String url, {String? note});

  /// PATCH /items/{id} {title?, description?, is_favorite?}
  Future<SiftItem> updateItem(String id, {bool? isFavorite, String? customTitle, String? description});

  /// PUT /items/{id}/category {category_id}. null = uncategorized.
  Future<SiftItem> setCategory(String id, String? categoryId);

  /// POST /items/{id}/bookmark: stop processing, keep the link.
  Future<SiftItem> keepAsBookmark(String id);

  /// DELETE /items/{id}
  Future<void> deleteItem(String id);

  /// POST /items/{id}/retry
  Future<SiftItem> retryItem(String id);

  /// POST /items/{id}/notes {body}
  Future<ItemNote> addNote(String itemId, String body);

  /// PATCH /items/{id}/notes/{note_id} {body}
  Future<ItemNote> editNote(String itemId, String noteId, String body);

  /// DELETE /items/{id}/notes/{note_id}
  Future<void> deleteNote(String itemId, String noteId);

  /// GET /search?q=: semantic + keyword search over saves and notes.
  Future<List<SiftItem>> search(String query, {int limit = 30});

  // ── assistant ───────────────────────────────────────
  /// POST /chat. A null [conversationId] starts a new conversation.
  Future<({String conversationId, ChatMessageDto reply})> chat(String message, {String? conversationId});

  /// GET /chat/conversations
  Future<List<ConversationInfo>> getConversations();

  /// GET /chat/conversations/{id}
  Future<List<ChatMessageDto>> getConversation(String id);

  /// DELETE /chat/conversations/{id}
  Future<void> deleteConversation(String id);

  /// DELETE /chat/conversations
  Future<void> deleteAllConversations();

  /// GET /chat/memories: what the assistant remembers about the user.
  Future<List<Memory>> getMemories();

  /// POST /chat/memories {content}
  Future<Memory> addMemory(String content);

  /// DELETE /chat/memories/{id}
  Future<void> deleteMemory(String id);

  /// DELETE /chat/memories
  Future<void> clearMemories();

  // ── notifications ───────────────────────────────────
  /// GET /notifications
  Future<List<NotificationDto>> getNotifications();

  /// POST /notifications/read {ids?}. null = all.
  Future<void> markNotificationsRead([List<String>? ids]);

  /// DELETE /notifications/{id}
  Future<void> dismissNotification(String id);

  /// DELETE /notifications
  Future<void> clearNotifications();
}
