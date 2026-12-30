import 'dart:math';

import '../services/auth_service.dart';
import 'models.dart';
import 'sift_api.dart';

/// In-memory stand-in for the FastAPI backend, used by tests (and handy for
/// UI work without a server). Same shapes and error codes as the real API:
/// avatar_locked, plan_limit, cursor pages, items that finish processing
/// after a few seconds, conversations that remember earlier turns.
///
/// Data is keyed by the signed-in user's email (AuthService.currentUser),
/// so it works with LocalAuthService in tests.
class FakeSiftApi implements SiftApi {
  FakeSiftApi({this.latency = const Duration(milliseconds: 280)});

  final Duration latency;
  static const pageSize = 10;

  static const avatarCatalog = <({String id, String name, String rule, int value})>[
    (id: 'fox', name: 'Fox', rule: 'free', value: 0),
    (id: 'owl', name: 'Owl', rule: 'free', value: 0),
    (id: 'cat', name: 'Cat', rule: 'free', value: 0),
    (id: 'panda', name: 'Panda', rule: 'free', value: 0),
    (id: 'otter', name: 'Otter', rule: 'saves', value: 10),
    (id: 'koala', name: 'Koala', rule: 'saves', value: 50),
    (id: 'tiger', name: 'Tiger', rule: 'saves', value: 150),
    (id: 'dragon', name: 'Dragon', rule: 'saves', value: 500),
    (id: 'whale', name: 'Whale', rule: 'days_active', value: 7),
    (id: 'phoenix', name: 'Phoenix', rule: 'days_active', value: 30),
    (id: 'octopus', name: 'Octopus', rule: 'categories', value: 12),
    (id: 'robot', name: 'Robot', rule: 'chats', value: 25),
  ];

  static const plans = [
    Plan(
      id: 'free',
      name: 'Free',
      priceLabel: 'Free',
      dailySaves: 30,
      dailyChats: 50,
      maxCategories: 10,
      notesPerItem: 3,
      avatarIds: ['fox', 'owl', 'cat', 'panda', 'otter', 'koala', 'whale', 'robot'],
    ),
    Plan(
      id: 'pro',
      name: 'Pro',
      priceLabel: r'$4.99 / month',
      dailySaves: 200,
      dailyChats: 500,
      maxCategories: 50,
      notesPerItem: 20,
      avatarIds: [
        'fox', 'owl', 'cat', 'panda', 'otter', 'koala', 'tiger', 'dragon', //
        'whale', 'phoenix', 'octopus', 'robot',
      ],
    ),
  ];

  static const platforms = [
    PlatformInfo(id: 'instagram', name: 'Instagram', note: 'Reels and posts'),
    PlatformInfo(id: 'youtube', name: 'YouTube', note: 'Videos and Shorts'),
    PlatformInfo(id: 'tiktok', name: 'TikTok', note: 'Videos'),
    PlatformInfo(id: 'facebook', name: 'Facebook', note: 'Posts and videos'),
    PlatformInfo(id: 'snapchat', name: 'Snapchat', note: 'Spotlight'),
    PlatformInfo(id: 'x', name: 'X', note: 'Posts and threads'),
    PlatformInfo(id: 'web', name: 'Web', note: 'Articles and any link'),
  ];

  final _rng = Random();
  final _users = <String, _FakeUser>{};
  final _accounts = <String, ({String name, String password})>{};
  final _codes = <String, String>{};
  String? _session;

  Future<void> _wait() => latency == Duration.zero ? Future<void>.value() : Future<void>.delayed(latency);

  String _id(String p) => '$p${DateTime.now().microsecondsSinceEpoch}${_rng.nextInt(1000)}';

  _FakeUser get _u {
    final email = AuthService.instance.currentUser?.email ?? _session;
    if (email == null) throw const ApiException(401, 'not_authenticated', 'Please sign in again.');
    return _users.putIfAbsent(email, () => _FakeUser.seed(email, AuthService.instance.currentUser?.name ?? 'You'));
  }

  Plan get _plan => plans.first;

  int _days(_FakeUser u) => DateTime.now().difference(u.createdAt).inDays;

  SiftItem _view(_FakeUser u, SiftItem i) {
    if (i.status == ItemStatus.processing && DateTime.now().isAfter(u.readyAt[i.id] ?? DateTime(0))) {
      final ready = i.copyWith(status: ItemStatus.ready);
      u.items[i.id] = ready;
      return ready;
    }
    return i;
  }

  SiftItem _find(_FakeUser u, String id) {
    final i = u.items[id];
    if (i == null) throw const ApiException(404, 'item_not_found', 'That save no longer exists.');
    return _view(u, i);
  }

  // ── auth ──
  @override
  Future<bool> isRegistered(String email) async {
    await _wait();
    return _accounts.containsKey(email.toLowerCase());
  }

  @override
  Future<CodeSent> sendCode(String email, CodePurpose purpose) async {
    await _wait();
    final code = List.generate(6, (_) => _rng.nextInt(10)).join();
    _codes['${purpose.name}:${email.toLowerCase()}'] = code;
    return CodeSent(debugCode: code);
  }

  @override
  Future<bool> verifyCode(String email, String code, CodePurpose purpose) async {
    await _wait();
    return _codes['${purpose.name}:${email.toLowerCase()}'] == code;
  }

  Me _me(String email) => Me(
        id: 'u_${email.hashCode.toUnsigned(32)}',
        email: email,
        displayName: _accounts[email]?.name ?? _users[email]?.name ?? email.split('@').first,
        avatarId: _users[email]?.avatarId ?? 'fox',
        planId: 'free',
        createdAt: _users[email]?.createdAt,
        preferences: _users[email]?.preferences ?? const {},
      );

  void _useCode(String email, String code, CodePurpose p) {
    if (_codes.remove('${p.name}:$email') != code) {
      throw const ApiException(400, 'invalid_code', 'That code is wrong or expired.');
    }
  }

  @override
  Future<Me> register({required String email, required String code, required String password, required String displayName}) async {
    await _wait();
    final e = email.toLowerCase();
    _useCode(e, code, CodePurpose.register);
    _accounts[e] = (name: displayName, password: password);
    _users[e] = _FakeUser.seed(e, displayName);
    _session = e;
    return _me(e);
  }

  @override
  Future<Me> login(String email, String password) async {
    await _wait();
    final e = email.toLowerCase();
    if (_accounts[e]?.password != password) {
      throw const ApiException(401, 'invalid_credentials', 'Incorrect password. Try again or reset it.');
    }
    _session = e;
    return _me(e);
  }

  @override
  Future<Me> loginWithCode(String email, String code) async {
    await _wait();
    final e = email.toLowerCase();
    _useCode(e, code, CodePurpose.login);
    _session = e;
    return _me(e);
  }

  @override
  Future<void> resetPassword({required String email, required String code, required String newPassword}) async {
    await _wait();
    final e = email.toLowerCase();
    _useCode(e, code, CodePurpose.reset);
    final a = _accounts[e];
    if (a != null) _accounts[e] = (name: a.name, password: newPassword);
  }

  @override
  Future<void> changePassword({required String current, required String next}) async {
    await _wait();
    try {
      await AuthService.instance.changePassword(current, next);
    } on AuthException catch (e) {
      throw ApiException(400, 'wrong_password', e.message);
    }
  }

  @override
  Future<void> logout({bool allSessions = false}) async {
    await _wait();
    _session = null;
  }

  @override
  Future<bool> hasSession() async => _session != null || AuthService.instance.currentUser != null;

  // ── me ──
  @override
  Future<Me> getMe() async {
    await _wait();
    final u = _u;
    final user = AuthService.instance.currentUser;
    return Me(
      id: 'u_${u.email.hashCode.toUnsigned(32)}',
      email: u.email,
      displayName: user?.name ?? u.name,
      avatarId: u.avatarId,
      planId: _plan.id,
      createdAt: u.createdAt,
      preferences: u.preferences,
    );
  }

  @override
  Future<Me> updateMe({String? displayName, String? avatarId, Map<String, dynamic>? preferences}) async {
    await _wait();
    final u = _u;
    if (avatarId != null) {
      final a = _avatars(u).where((a) => a.id == avatarId).firstOrNull;
      if (a == null) throw const ApiException(400, 'unknown_avatar', "That avatar isn't available any more.");
      if (!a.inPlan) throw ApiException(403, 'plan_limit', '${a.name} is part of the Pro plan.');
      if (!a.unlocked) throw ApiException(403, 'avatar_locked', 'Locked. ${a.hint} to unlock it.');
      u.avatarId = avatarId;
    }
    if (displayName != null) {
      final name = displayName.trim();
      if (name.isEmpty || name.length > 80) {
        throw const ApiException(422, 'invalid_display_name', 'Use 1 to 80 characters.');
      }
      u.name = name;
      if (AuthService.instance is LocalAuthService) await AuthService.instance.updateName(name);
    }
    if (preferences != null) u.preferences = {...u.preferences, ...preferences};
    return getMe();
  }

  String _hint(String rule, int value) => switch (rule) {
        'saves' => 'Save $value items',
        'days_active' => 'Use SIFT for $value days',
        'categories' => 'Create $value categories',
        'chats' => 'Send $value messages to Ask Sift',
        _ => '',
      };

  List<AvatarOption> _avatars(_FakeUser u) => [
        for (final (i, a) in avatarCatalog.indexed)
          AvatarOption(
            id: a.id,
            name: a.name,
            position: i,
            inPlan: _plan.avatarIds.contains(a.id),
            unlocked: switch (a.rule) {
              'saves' => u.items.length >= a.value,
              'days_active' => _days(u) >= a.value,
              'categories' => u.categories.length >= a.value,
              'chats' => u.chatsSent >= a.value,
              _ => true,
            },
            hint: a.rule == 'free' ? null : _hint(a.rule, a.value),
          ),
      ];

  @override
  Future<List<AvatarOption>> getAvatars() async {
    await _wait();
    return _avatars(_u);
  }

  @override
  Future<MyPlan> getMyPlan() async {
    await _wait();
    final u = _u;
    final today = DateTime.now();
    bool isToday(DateTime t) => t.year == today.year && t.month == today.month && t.day == today.day;
    return MyPlan(
      plan: _plan,
      savesToday: u.items.values.where((i) => isToday(i.createdAt)).length,
      chatsToday: u.chatsToday,
    );
  }

  @override
  Future<Stats> getStats() async {
    await _wait();
    final u = _u;
    return Stats(totalSaves: u.items.length, categories: u.categories.length, daysActive: _days(u));
  }

  @override
  Future<void> deleteMe() async {
    await _wait();
    final email = _u.email;
    _users.remove(email);
    _accounts.remove(email);
    if (AuthService.instance is LocalAuthService) await AuthService.instance.deleteAccount();
  }

  @override
  Future<List<Plan>> getPlans() async {
    await _wait();
    return plans;
  }

  @override
  Future<List<PlatformInfo>> getPlatforms() async {
    await _wait();
    return platforms;
  }

  // ── categories ──
  @override
  Future<List<Category>> getCategories() async {
    await _wait();
    final u = _u;
    return [
      for (final (pos, c) in u.categories.indexed)
        c.copyWith(itemCount: u.items.values.where((i) => i.categoryId == c.id).length)
            ._withPosition(pos),
    ];
  }

  @override
  Future<Category> createCategory({required String name, required String description, String? icon}) async {
    await _wait();
    final u = _u;
    if (u.categories.length >= _plan.maxCategories) {
      throw ApiException(403, 'plan_limit', 'Your plan allows up to ${_plan.maxCategories} categories.');
    }
    if (u.categories.any((c) => c.name.toLowerCase() == name.trim().toLowerCase())) {
      throw const ApiException(409, 'category_exists', 'You already have a category with that name.');
    }
    final c = Category(
      id: _id('c'),
      name: name.trim(),
      description: description.trim(),
      icon: icon,
      position: u.categories.length,
      createdAt: DateTime.now(),
    );
    u.categories.add(c);
    // like the server's AI: file existing uncategorized saves that match
    for (final i in u.items.values.where((i) => i.categoryId == null).toList()) {
      if (_matches(c, i)) u.items[i.id] = i.copyWith(categoryId: c.id);
    }
    return c;
  }

  static bool _matches(Category c, SiftItem i) {
    final words = RegExp(r'[a-z]{4,}').allMatches('${c.name} ${c.description}'.toLowerCase()).map((m) => m[0]!).toSet();
    final text = '${i.title} ${i.topics.join(' ')}'.toLowerCase();
    return i.topics.any((t) => words.any((w) => w.startsWith(t) || t.startsWith(w))) ||
        words.where(text.contains).length >= 2;
  }

  @override
  Future<Category> updateCategory(String id, {String? name, String? description, String? icon}) async {
    await _wait();
    final u = _u;
    final at = u.categories.indexWhere((c) => c.id == id);
    if (at < 0) throw const ApiException(404, 'category_not_found', 'Category not found.');
    return u.categories[at] = u.categories[at].copyWith(name: name, description: description, icon: icon);
  }

  @override
  Future<void> deleteCategory(String id) async {
    await _wait();
    final u = _u;
    u.categories.removeWhere((c) => c.id == id);
    for (final i in u.items.values.where((i) => i.categoryId == id).toList()) {
      u.items[i.id] = i.copyWith(categoryId: null);
    }
  }

  // ── library ──
  @override
  Future<SyncResult> syncItems({String? since}) async {
    await _wait();
    final u = _u;
    final all = [for (final i in u.items.values) _view(u, i)];
    return SyncResult(items: all, ids: {for (final i in all) i.id}, serverTime: DateTime.now().toIso8601String());
  }

  @override
  Future<ItemPage> getItems(ItemFilters filters, {String? cursor}) async {
    await _wait();
    final u = _u;
    final all = [for (final i in u.items.values) _view(u, i)].where(filters.matches).toList()
      ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
    final start = int.tryParse(cursor ?? '') ?? 0;
    final end = (start + pageSize).clamp(0, all.length);
    return ItemPage(items: all.sublist(start.clamp(0, all.length), end), nextCursor: end < all.length ? '$end' : null);
  }

  @override
  Future<SiftItem> getItem(String id) async {
    await _wait();
    return _find(_u, id);
  }

  @override
  Future<Map<String, ItemStatus>> getStatuses(List<String> ids) async {
    await _wait();
    final u = _u;
    return {for (final id in ids) if (u.items[id] != null) id: _view(u, u.items[id]!).status};
  }

  @override
  Future<SiftItem> saveLink(String url, {String? note}) async {
    await _wait();
    final u = _u;
    final existing = u.items.values.where((i) => i.url == url).firstOrNull;
    if (existing != null) return existing;
    final item = SiftItem(
      id: _id('i'),
      url: url,
      platform: SiftPlatform.fromUrl(url),
      status: ItemStatus.processing,
      title: Uri.tryParse(url)?.host ?? url,
      createdAt: DateTime.now(),
      notes: [if (note != null && note.trim().isNotEmpty) ItemNote(id: _id('n'), body: note.trim(), createdAt: DateTime.now())],
    );
    u.items[item.id] = item;
    u.readyAt[item.id] = DateTime.now().add(const Duration(seconds: 8));
    return item;
  }

  @override
  Future<SiftItem> updateItem(String id, {bool? isFavorite, String? customTitle, String? description}) async {
    await _wait();
    final u = _u;
    return u.items[id] = _find(u, id).copyWith(isFavorite: isFavorite, customTitle: customTitle, description: description);
  }

  @override
  Future<SiftItem> setCategory(String id, String? categoryId) async {
    await _wait();
    final u = _u;
    return u.items[id] = _find(u, id).copyWith(categoryId: categoryId);
  }

  @override
  Future<SiftItem> keepAsBookmark(String id) async {
    await _wait();
    final u = _u;
    return u.items[id] = _find(u, id).copyWith(status: ItemStatus.bookmark);
  }

  @override
  Future<void> deleteItem(String id) async {
    await _wait();
    _u.items.remove(id);
  }

  @override
  Future<SiftItem> retryItem(String id) async {
    await _wait();
    final u = _u;
    u.readyAt[id] = DateTime.now().add(const Duration(seconds: 8));
    return u.items[id] = _find(u, id).copyWith(status: ItemStatus.processing);
  }

  @override
  Future<ItemNote> addNote(String itemId, String body) async {
    await _wait();
    final u = _u;
    final i = _find(u, itemId);
    if (i.notes.length >= _plan.notesPerItem) {
      throw ApiException(403, 'plan_limit', 'The ${_plan.name} plan allows ${_plan.notesPerItem} notes per item.');
    }
    final n = ItemNote(id: _id('n'), body: body.trim(), createdAt: DateTime.now());
    u.items[itemId] = i.copyWith(notes: [...i.notes, n]);
    return n;
  }

  @override
  Future<ItemNote> editNote(String itemId, String noteId, String body) async {
    await _wait();
    final u = _u;
    final i = _find(u, itemId);
    final old = i.notes.where((n) => n.id == noteId).firstOrNull;
    if (old == null) throw const ApiException(404, 'note_not_found', 'Note not found.');
    final n = ItemNote(id: noteId, body: body.trim(), viaAssistant: old.viaAssistant, createdAt: old.createdAt);
    u.items[itemId] = i.copyWith(notes: [for (final x in i.notes) x.id == noteId ? n : x]);
    return n;
  }

  @override
  Future<void> deleteNote(String itemId, String noteId) async {
    await _wait();
    final u = _u;
    final i = _find(u, itemId);
    u.items[itemId] = i.copyWith(notes: i.notes.where((n) => n.id != noteId).toList());
  }

  @override
  Future<List<SiftItem>> search(String query, {int limit = 30}) async {
    await _wait();
    final words = query.toLowerCase().split(RegExp(r'\s+')).where((w) => w.isNotEmpty);
    return [
      for (final i in _u.items.values)
        if (words.any(i.searchText.contains)) i,
    ].take(limit).toList();
  }

  // ── assistant ──
  @override
  Future<({String conversationId, ChatMessageDto reply})> chat(String message, {String? conversationId}) async {
    await _wait();
    final u = _u;
    final conv = conversationId == null
        ? (u.conversations[_id('conv')] = _FakeConv(message.length > 60 ? message.substring(0, 60) : message))
        : u.conversations[conversationId];
    if (conv == null) throw const ApiException(404, 'conversation_not_found', 'Conversation not found.');
    final id = u.conversations.entries.firstWhere((e) => e.value == conv).key;
    u.chatsSent++;
    u.chatsToday++;
    final previous = [for (final m in conv.messages) if (m.role == 'user') m.content];
    conv.messages.add(ChatMessageDto(id: _id('m'), role: 'user', content: message, createdAt: DateTime.now()));

    final q = message.toLowerCase();
    final actions = <ChatAction>[];
    var refs = <SiftItem>[];
    String text;
    final remember = RegExp(r'^remember( that)?\s+(.+)', caseSensitive: false).firstMatch(message.trim());
    if (remember != null) {
      final m = Memory(id: _id('mem'), content: remember.group(2)!, createdAt: DateTime.now());
      u.memories.insert(0, m);
      actions.add(ChatAction(type: 'memory_saved', text: m.content));
      text = "Got it, I'll remember that.";
    } else if (q.contains('what did i') && previous.isNotEmpty) {
      text = 'You asked: “${previous.last}”';
    } else if (q.contains('remember about me') || q.contains('know about me')) {
      text = u.memories.isEmpty
          ? "I don't know much about you yet."
          : 'Here is what I remember:\n${u.memories.map((m) => '- ${m.content}').join('\n')}';
    } else if (q.startsWith('hi') || q.startsWith('hello') || q.startsWith('hey')) {
      text = "Hi! I'm Sift. Ask me about anything you've saved.";
    } else {
      final words = q.split(RegExp(r'\W+')).where((w) => w.length > 3);
      refs = [for (final i in u.items.values) if (words.any(i.searchText.contains)) i].take(5).toList();
      text = refs.isEmpty
          ? "I couldn't find anything for that in your library yet."
          : 'Here is what I found in your library.';
    }
    final reply = ChatMessageDto(
      id: _id('m'),
      role: 'assistant',
      content: text,
      createdAt: DateTime.now(),
      references: refs,
      actions: actions,
    );
    conv.messages.add(reply);
    conv.updatedAt = DateTime.now();
    return (conversationId: id, reply: reply);
  }

  @override
  Future<List<ConversationInfo>> getConversations() async {
    await _wait();
    return [
      for (final e in _u.conversations.entries)
        ConversationInfo(
          id: e.key,
          title: e.value.title,
          preview: e.value.messages.lastOrNull?.content,
          updatedAt: e.value.updatedAt,
        ),
    ]..sort((a, b) => b.updatedAt.compareTo(a.updatedAt));
  }

  @override
  Future<List<ChatMessageDto>> getConversation(String id) async {
    await _wait();
    final c = _u.conversations[id];
    if (c == null) throw const ApiException(404, 'conversation_not_found', 'Conversation not found.');
    return [...c.messages];
  }

  @override
  Future<void> deleteConversation(String id) async {
    await _wait();
    _u.conversations.remove(id);
  }

  @override
  Future<void> deleteAllConversations() async {
    await _wait();
    _u.conversations.clear();
  }

  @override
  Future<List<Memory>> getMemories() async {
    await _wait();
    return [..._u.memories];
  }

  @override
  Future<Memory> addMemory(String content) async {
    await _wait();
    final m = Memory(id: _id('mem'), content: content, createdAt: DateTime.now(), fromUser: true);
    _u.memories.insert(0, m);
    return m;
  }

  @override
  Future<void> deleteMemory(String id) async {
    await _wait();
    _u.memories.removeWhere((m) => m.id == id);
  }

  @override
  Future<void> clearMemories() async {
    await _wait();
    _u.memories.clear();
  }

  // ── notifications ──
  @override
  Future<List<NotificationDto>> getNotifications() async {
    await _wait();
    return [..._u.notifications];
  }

  @override
  Future<void> markNotificationsRead([List<String>? ids]) async {
    await _wait();
    final u = _u;
    u.notifications = [
      for (final n in u.notifications)
        ids == null || ids.contains(n.id)
            ? NotificationDto(
                id: n.id, kind: n.kind, title: n.title, body: n.body, createdAt: n.createdAt, read: true, itemId: n.itemId)
            : n,
    ];
  }

  @override
  Future<void> dismissNotification(String id) async {
    await _wait();
    _u.notifications.removeWhere((n) => n.id == id);
  }

  @override
  Future<void> clearNotifications() async {
    await _wait();
    _u.notifications.clear();
  }
}

extension on Category {
  Category _withPosition(int p) => Category(
        id: id,
        name: name,
        description: description,
        itemCount: itemCount,
        position: p,
        icon: icon,
        createdAt: createdAt,
      );
}

class _FakeConv {
  _FakeConv(this.title);
  final String title;
  final messages = <ChatMessageDto>[];
  DateTime updatedAt = DateTime.now();
}

class _FakeUser {
  _FakeUser(this.email, this.name);

  final String email;
  String name;
  String avatarId = 'fox';
  final DateTime createdAt = DateTime.now();
  final items = <String, SiftItem>{};
  final readyAt = <String, DateTime>{};
  final categories = <Category>[];
  final conversations = <String, _FakeConv>{};
  final memories = <Memory>[];
  var notifications = <NotificationDto>[];
  Map<String, dynamic> preferences = {};
  int chatsSent = 0;
  int chatsToday = 0;

  factory _FakeUser.seed(String email, String name) {
    final u = _FakeUser(email, name);
    final now = DateTime.now();
    for (final i in seedItems(now)) {
      u.items[i.id] = i;
      if (i.status == ItemStatus.processing) u.readyAt[i.id] = now.add(const Duration(seconds: 10));
    }
    u.notifications = [
      NotificationDto(
        id: 'welcome',
        kind: 'welcome',
        title: 'Welcome to Sift',
        body: 'Your space is ready. Save your first post, video or article to get started.',
        createdAt: now,
      ),
      NotificationDto(
        id: 'tip-share',
        kind: 'tip',
        title: 'Save from any app',
        body: 'Tap Share in Instagram, TikTok, YouTube or your browser, then choose Sift.',
        createdAt: now.subtract(const Duration(minutes: 1)),
      ),
      NotificationDto(
        id: 'tip-ask',
        kind: 'tip',
        title: 'Ask Sift anything',
        body: 'Ask questions about what you have saved and get answers in plain language.',
        createdAt: now.subtract(const Duration(minutes: 2)),
      ),
    ];
    return u;
  }
}

String _thumb(String seed, {bool portrait = false}) =>
    'https://picsum.photos/seed/sift-$seed/${portrait ? '540/960' : '800/450'}';

/// Static demo library. Thumbnails are stock photos; some items have none
/// on purpose (bookmarks, private posts, failed fetches).
List<SiftItem> seedItems(DateTime now) {
  DateTime ago(int hours) => now.subtract(Duration(hours: hours));
  return [
    SiftItem(
      id: 'i01',
      url: 'https://www.instagram.com/reel/demo-pasta/',
      platform: SiftPlatform.instagram,
      mediaType: 'reel',
      status: ItemStatus.ready,
      title: '15-minute creamy garlic pasta',
      author: '@dinnerwithmia',
      thumbnailUrl: _thumb('pasta', portrait: true),
      isFavorite: true,
      summary: 'A one-pan weeknight pasta: garlic softened in butter, a splash of '
          'pasta water and parmesan make the sauce, finished with lemon and parsley.',
      takeaways: [
        'Save a cup of pasta water before draining.',
        'Cook the garlic low and slow so it turns sweet, not bitter.',
        'Add the parmesan off the heat so it melts smoothly.',
      ],
      description: 'Ingredients: 200g spaghetti, 4 cloves garlic, 2 tbsp butter, 50g '
          'parmesan, half a lemon, parsley, salt and pepper.',
      onScreen: 'Close-up of garlic in a pan, pasta being tossed, plated dish with lemon zest.',
      transcript: "Okay, this is my go-to when I have zero energy. Butter, garlic, low heat…",
      caption: 'The pasta I make every single week 🍝 recipe in caption',
      topics: ['recipe', 'pasta', 'dinner', 'cooking'],
      notes: [
        ItemNote(
          id: 'n1',
          body: 'Try with chilli flakes next time.',
          createdAt: ago(20),
        ),
        ItemNote(
          id: 'n2',
          body: 'Serves 2. Double the garlic for 4 people.',
          viaAssistant: true,
          createdAt: ago(18),
        ),
      ],
      createdAt: ago(1),
    ),
    SiftItem(
      id: 'i02',
      url: 'https://www.youtube.com/watch?v=demo-japan',
      platform: SiftPlatform.youtube,
      mediaType: 'video',
      status: ItemStatus.ready,
      title: 'How to plan two weeks in Japan on a budget',
      author: 'Abroad with Sam',
      thumbnailUrl: _thumb('japan'),
      summary: 'A route through Tokyo, Kyoto and Osaka with cost-saving tips: '
          'regional rail passes, business hotels and convenience-store breakfasts.',
      takeaways: [
        'Compare a regional pass with single tickets before buying.',
        'Book Kyoto stays early; they sell out first.',
        'Budget roughly 60 to 80 USD a day outside of rooms.',
      ],
      description: 'Chapters: route, transport, where to stay, food, day trips.',
      onScreen: 'Maps of Japan, train platforms, street food stalls.',
      transcript: 'If you only have two weeks, here is the route I would take…',
      caption: 'My full Japan budget breakdown',
      topics: ['travel', 'trip', 'japan', 'itinerary', 'budget'],
      createdAt: ago(3),
    ),
    SiftItem(
      id: 'i03',
      url: 'https://www.tiktok.com/@movewell/video/demo',
      platform: SiftPlatform.tiktok,
      status: ItemStatus.ready,
      title: '3 stretches that fix desk posture',
      author: '@movewell',
      thumbnailUrl: _thumb('stretch', portrait: true),
      summary: 'Three moves to undo hours at a desk: chin tucks, doorway chest '
          'stretch and seated thoracic twists. Thirty seconds each.',
      takeaways: ['Do them every couple of hours.', 'Keep the movements slow.'],
      onScreen: 'A person demonstrating stretches next to a desk.',
      topics: ['fitness', 'workout', 'posture', 'stretching'],
      createdAt: ago(5),
    ),
    SiftItem(
      id: 'i04',
      url: 'https://example.com/blog/choose-boring-tools',
      platform: SiftPlatform.web,
      mediaType: 'article',
      status: ItemStatus.ready,
      title: 'Why small teams should pick boring tools',
      author: 'Field Notes',
      thumbnailUrl: _thumb('tools'),
      summary: 'Proven, well-understood tools let small teams spend their limited '
          'attention on the product instead of on infrastructure surprises.',
      takeaways: [
        'Every new tool has a maintenance cost.',
        'Pick new technology only where it gives a clear edge.',
      ],
      topics: ['technology', 'software', 'startup'],
      createdAt: ago(26),
    ),
    SiftItem(
      id: 'i05',
      url: 'https://x.com/founderjo/status/demo',
      platform: SiftPlatform.x,
      mediaType: 'post',
      status: ItemStatus.ready,
      title: '10 lessons from my first year running a startup',
      author: '@founderjo',
      summary: 'Talk to customers weekly, hire slowly, keep runway visible and '
          'write decisions down.',
      takeaways: ['Talk to customers every week.', 'Know your runway at all times.'],
      caption: '🧵 10 things I wish I knew a year ago',
      topics: ['business', 'startup', 'career'],
      createdAt: ago(30),
    ),
    SiftItem(
      id: 'i06',
      url: 'https://www.facebook.com/events/demo-market',
      platform: SiftPlatform.facebook,
      mediaType: 'post',
      status: ItemStatus.bookmark,
      title: 'Weekend farmers market',
      author: 'Green Street Market',
      topics: ['food', 'weekend'],
      createdAt: ago(40),
    ),
    SiftItem(
      id: 'i07',
      url: 'https://www.snapchat.com/spotlight/demo-street-food',
      platform: SiftPlatform.snapchat,
      status: ItemStatus.processing,
      title: 'Street food tour, old city',
      author: 'foodtrailz',
      thumbnailUrl: _thumb('streetfood', portrait: true),
      topics: ['food', 'travel'],
      createdAt: ago(2),
    ),
    SiftItem(
      id: 'i08',
      url: 'https://www.youtube.com/watch?v=demo-index',
      platform: SiftPlatform.youtube,
      mediaType: 'video',
      status: ItemStatus.needsReview,
      title: "Beginner's guide to index funds",
      author: 'Money Basics',
      thumbnailUrl: _thumb('funds'),
      summary: 'We could only read part of this video. Add details or keep it as a bookmark.',
      topics: ['finance', 'investing', 'money'],
      createdAt: ago(50),
    ),
    SiftItem(
      id: 'i09',
      url: 'https://www.instagram.com/p/demo-living-room/',
      platform: SiftPlatform.instagram,
      mediaType: 'post',
      status: ItemStatus.ready,
      title: 'Small living room, five layout ideas',
      author: '@homebyhana',
      thumbnailUrl: _thumb('livingroom'),
      summary: 'Float the sofa, use one large rug, mount lights to free floor space, '
          'pick a slim console and keep one clear walkway.',
      takeaways: ['One large rug makes a room feel bigger.'],
      topics: ['design', 'interior', 'home'],
      createdAt: ago(60),
    ),
    SiftItem(
      id: 'i10',
      url: 'https://example.com/recipes/sourdough-starter',
      platform: SiftPlatform.web,
      mediaType: 'article',
      status: ItemStatus.ready,
      title: 'Sourdough starter, day by day',
      author: 'The Bread Notes',
      thumbnailUrl: _thumb('sourdough'),
      summary: 'Equal parts flour and water, fed daily. Ready when it doubles within '
          'six hours of feeding, usually after a week.',
      takeaways: ['Use a clear jar and mark the level.', 'Whole wheat flour speeds it up.'],
      topics: ['recipe', 'baking', 'bread', 'cooking'],
      createdAt: ago(72),
    ),
    SiftItem(
      id: 'i11',
      url: 'https://www.tiktok.com/@focuslab/video/demo',
      platform: SiftPlatform.tiktok,
      status: ItemStatus.processing,
      title: 'The pomodoro tweak that actually works',
      author: '@focuslab',
      thumbnailUrl: _thumb('focus', portrait: true),
      topics: ['productivity', 'focus'],
      createdAt: ago(0),
    ),
    SiftItem(
      id: 'i12',
      url: 'https://www.youtube.com/shorts/demo-fold',
      platform: SiftPlatform.youtube,
      mediaType: 'short',
      status: ItemStatus.ready,
      title: 'Fold a t-shirt in two seconds',
      author: 'Tidy Tips',
      thumbnailUrl: _thumb('fold', portrait: true),
      summary: 'Pinch the shoulder and middle, cross over, lift and flip.',
      topics: ['home', 'tips'],
      createdAt: ago(80),
    ),
    SiftItem(
      id: 'i13',
      url: 'https://www.instagram.com/p/demo-private/',
      platform: SiftPlatform.instagram,
      mediaType: 'post',
      status: ItemStatus.bookmark,
      title: 'Private post',
      author: '@a_friend',
      topics: [],
      createdAt: ago(90),
    ),
    SiftItem(
      id: 'i14',
      url: 'https://www.instagram.com/reel/demo-yoga/',
      platform: SiftPlatform.instagram,
      mediaType: 'reel',
      status: ItemStatus.ready,
      title: '10-minute morning yoga flow',
      author: '@stretchwithlina',
      thumbnailUrl: _thumb('yoga', portrait: true),
      isFavorite: true,
      summary: 'A gentle flow for stiff mornings: cat-cow, low lunge, downward dog '
          'and a short seated twist.',
      takeaways: ['Breathe out on each fold.', 'Hold each pose for five breaths.'],
      topics: ['fitness', 'yoga', 'workout', 'wellbeing'],
      createdAt: ago(100),
    ),
    SiftItem(
      id: 'i15',
      url: 'https://x.com/designdaily/status/demo',
      platform: SiftPlatform.x,
      mediaType: 'post',
      status: ItemStatus.ready,
      title: 'Free design tools worth bookmarking',
      author: '@designdaily',
      summary: 'A list of free tools for colour palettes, icons, mockups and fonts.',
      topics: ['design', 'tools'],
      createdAt: ago(120),
    ),
    SiftItem(
      id: 'i16',
      url: 'https://www.youtube.com/watch?v=demo-sky',
      platform: SiftPlatform.youtube,
      mediaType: 'video',
      status: ItemStatus.ready,
      title: 'Why is the sky blue? Explained simply',
      author: 'Curious Minds',
      thumbnailUrl: _thumb('sky'),
      summary: 'Sunlight scatters off air molecules, and shorter blue wavelengths '
          'scatter the most, so the sky looks blue.',
      takeaways: ['Sunsets look red because light travels through more air.'],
      topics: ['science', 'learning'],
      createdAt: ago(150),
    ),
    SiftItem(
      id: 'i17',
      url: 'https://example.com/travel/lisbon-guide',
      platform: SiftPlatform.web,
      mediaType: 'article',
      status: ItemStatus.ready,
      title: 'Three days in Lisbon: a slow travel guide',
      author: 'Slow Roads',
      thumbnailUrl: _thumb('lisbon'),
      summary: 'Walk Alfama in the morning, ride tram 28 early, day trip to Sintra.',
      topics: ['travel', 'trip', 'itinerary'],
      createdAt: ago(170),
    ),
    SiftItem(
      id: 'i18',
      url: 'https://www.facebook.com/watch/demo-budget',
      platform: SiftPlatform.facebook,
      mediaType: 'video',
      status: ItemStatus.ready,
      title: 'The 50/30/20 budget in five minutes',
      author: 'Everyday Money',
      thumbnailUrl: _thumb('budget'),
      summary: 'Half for needs, 30% for wants, 20% for savings and debt.',
      topics: ['finance', 'money', 'budget'],
      createdAt: ago(200),
    ),
  ];
}
