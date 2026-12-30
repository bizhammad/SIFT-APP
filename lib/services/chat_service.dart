import 'dart:async';
import 'dart:math';

import 'package:flutter/foundation.dart';

import '../api/backend.dart';
import '../api/local_store.dart';
import '../api/models.dart';
import 'chat_formatting.dart';
import 'connectivity_service.dart';
import 'library_repository.dart';
import 'memory_service.dart';

enum ChatRole { user, assistant }

class ChatMessage {
  const ChatMessage({
    required this.role,
    required this.text,
    required this.at,
    this.references = const [],
    this.actions = const [],
    this.failed = false,
    this.bookmarked = false,
    this.feedback,
  });

  final ChatRole role;
  final String text;
  final DateTime at;

  /// Saved items the assistant talked about (shown as cards).
  final List<SiftItem> references;

  /// What the assistant did (note added, category created, remembered...).
  final List<ChatAction> actions;

  /// A user message that couldn't be sent (tap to retry).
  final bool failed;

  /// Locally bookmarked assistant answer.
  final bool bookmarked;

  /// Optional user feedback on an assistant answer: `'up'` or `'down'`.
  final String? feedback;

  static const _keep = Object();

  ChatMessage copyWith({
    String? text,
    bool? failed,
    List<SiftItem>? references,
    List<ChatAction>? actions,
    bool? bookmarked,
    Object? feedback = _keep,
  }) =>
      ChatMessage(
        role: role,
        text: text ?? this.text,
        at: at,
        references: references ?? this.references,
        actions: actions ?? this.actions,
        failed: failed ?? this.failed,
        bookmarked: bookmarked ?? this.bookmarked,
        feedback: identical(feedback, _keep) ? this.feedback : feedback as String?,
      );

  Map<String, Object> toJson() => {
        'role': role.name,
        'text': text,
        'at': at.toIso8601String(),
        'refs': [for (final r in references) r.toJson()],
        'actions': [for (final a in actions) a.toJson()],
        if (failed) 'failed': true,
        if (bookmarked) 'bookmarked': true,
        'feedback': ?feedback,
      };

  static ChatMessage fromJson(Map<String, dynamic> j) => ChatMessage(
        role: j['role'] == 'user' ? ChatRole.user : ChatRole.assistant,
        text: j['text'] as String,
        at: DateTime.parse(j['at'] as String),
        references: [for (final r in (j['refs'] as List?) ?? const []) SiftItem.fromJson((r as Map).cast())],
        actions: [for (final a in (j['actions'] as List?) ?? const []) ChatAction.fromJson((a as Map).cast())],
        failed: j['failed'] as bool? ?? false,
        bookmarked: j['bookmarked'] as bool? ?? false,
        feedback: j['feedback'] as String?,
      );

  static ChatMessage fromDto(ChatMessageDto m) => ChatMessage(
        role: m.role == 'user' ? ChatRole.user : ChatRole.assistant,
        text: m.content,
        at: m.createdAt,
        references: m.references,
        actions: m.actions,
      );
}

class ChatThread {
  ChatThread({
    required this.id,
    required this.title,
    required this.messages,
    required this.updatedAt,
    this.serverId,
    this.serverPreview,
    this.loaded = true,
  });

  /// Stable id for the screen (the server id once the chat exists there).
  final String id;

  /// The server's conversation id; null until the first reply.
  String? serverId;
  String title;
  final List<ChatMessage> messages;
  DateTime updatedAt;

  /// Last message from the conversation list, before messages are loaded.
  String? serverPreview;

  /// Whether [messages] holds the full conversation.
  bool loaded;

  /// Last assistant content, stripped of Markdown syntax.
  String get preview {
    for (final m in messages.reversed) {
      final clean = stripMarkdownForPreview(m.text);
      if (clean.isNotEmpty) return clean;
    }
    final cleanPreview = stripMarkdownForPreview(serverPreview ?? '');
    if (cleanPreview.isNotEmpty) return cleanPreview;
    return 'No messages yet';
  }

  /// Concise 3–5 word display title based on the conversation topic rather
  /// than the raw first user message.
  String get displayTitle {
    final firstUser = messages
        .where((m) => m.role == ChatRole.user && m.text.trim().isNotEmpty)
        .firstOrNull;
    final firstAssistant = messages
        .where((m) => m.role == ChatRole.assistant && m.text.trim().isNotEmpty)
        .firstOrNull;
    final reply = firstAssistant?.text ?? serverPreview;
    return suggestChatTitle(
      query: firstUser?.text ?? title,
      reply: reply,
      references: firstAssistant?.references ?? const [],
    );
  }

  /// The primary save referenced in this conversation, for row thumbnails.
  SiftItem? get primaryReference {
    for (final m in messages.reversed) {
      if (m.role == ChatRole.assistant && m.references.isNotEmpty) {
        return m.references.first;
      }
    }
    return null;
  }

  bool get hasContent => messages.isNotEmpty || serverId != null;

  Map<String, Object?> toJson() => {
        'id': id,
        'server_id': serverId,
        'title': title,
        'updated': updatedAt.toIso8601String(),
        'preview': serverPreview,
        'loaded': loaded,
        'messages': [for (final m in messages) m.toJson()],
      };

  static ChatThread fromJson(Map<String, dynamic> j) => ChatThread(
        id: j['id'] as String,
        serverId: j['server_id'] as String?,
        title: j['title'] as String,
        updatedAt: DateTime.parse(j['updated'] as String),
        serverPreview: j['preview'] as String?,
        loaded: j['loaded'] as bool? ?? true,
        messages: [for (final m in j['messages'] as List) ChatMessage.fromJson((m as Map).cast())],
      );
}

/// The signed-in user's conversations with Ask Sift.
///
/// Conversations live on the server, which keeps their history: each new
/// message is answered with the earlier turns in context, plus the long-term
/// memories (see [MemoryService]). A copy is cached on the device so past
/// chats can be read offline.
class ChatService extends ChangeNotifier {
  ChatService._();
  static final instance = ChatService._();

  /// How fast replies appear (word by word).
  static Duration revealStep = const Duration(milliseconds: 14);

  final _rng = Random();
  final _store = LocalStore.instance;

  String? _owner;
  final _threads = <ChatThread>[];
  final _replying = <String>{};
  bool refreshing = false;

  /// Most recent first; only chats with something in them.
  List<ChatThread> get recent => _threads.where((t) => t.hasContent).toList()
    ..sort((a, b) => b.updatedAt.compareTo(a.updatedAt));

  ChatThread? byId(String id) => _threads.where((t) => t.id == id).firstOrNull;
  bool isReplying(String id) => _replying.contains(id);

  String get _key => 'u_${_owner!.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]'), '_')}_chats';

  Future<void> load(String email) async {
    if (_owner == email && _threads.isNotEmpty) {
      unawaited(refresh());
      return;
    }
    _owner = email;
    _threads.clear();
    final raw = await _store.read(_key);
    if (raw is List) {
      for (final t in raw) {
        try {
          _threads.add(ChatThread.fromJson((t as Map).cast()));
        } catch (_) {}
      }
    }
    notifyListeners();
    unawaited(refresh());
  }

  void unload() {
    _owner = null;
    _threads.clear();
    notifyListeners();
  }

  /// Pulls the conversation list from the server.
  Future<void> refresh() async {
    if (_owner == null || ConnectivityService.instance.offline || refreshing) return;
    refreshing = true;
    try {
      final list = await Backend.api.getConversations();
      final byServer = {for (final t in _threads) if (t.serverId != null) t.serverId!: t};
      final seen = <String>{};
      for (final c in list) {
        seen.add(c.id);
        final t = byServer[c.id];
        if (t == null) {
          _threads.add(ChatThread(
            id: c.id,
            serverId: c.id,
            title: c.title,
            messages: [],
            updatedAt: c.updatedAt,
            serverPreview: c.preview,
            loaded: false,
          ));
        } else {
          if (c.updatedAt.isAfter(t.updatedAt.add(const Duration(seconds: 2)))) t.loaded = false;
          t.title = c.title;
          t.updatedAt = c.updatedAt;
          t.serverPreview = c.preview;
        }
      }
      // deleted on another device
      _threads.removeWhere((t) => t.serverId != null && !seen.contains(t.serverId));
      ConnectivityService.instance.reportOnline();
      notifyListeners();
      await _save();
    } on ApiException catch (e) {
      if (e.isOffline) ConnectivityService.instance.reportOffline();
    } finally {
      refreshing = false;
    }
  }

  /// Loads a conversation's messages (when opening it).
  Future<void> open(String threadId) async {
    final t = byId(threadId);
    if (t == null || t.serverId == null || t.loaded || _replying.contains(threadId)) return;
    if (ConnectivityService.instance.offline) return;
    try {
      final msgs = await Backend.api.getConversation(t.serverId!);
      t.messages
        ..clear()
        ..addAll(msgs.map(ChatMessage.fromDto));
      t.loaded = true;
      notifyListeners();
      await _save();
    } on ApiException catch (e) {
      if (e.isOffline) ConnectivityService.instance.reportOffline();
      if (e.statusCode == 404) {
        _threads.remove(t);
        notifyListeners();
        await _save();
      }
    }
  }

  ChatThread create() {
    final t = ChatThread(
      id: 'new-${DateTime.now().microsecondsSinceEpoch}${_rng.nextInt(1000)}',
      title: 'New chat',
      messages: [],
      updatedAt: DateTime.now(),
    );
    _threads.add(t);
    return t;
  }

  /// Sends [text] and adds the assistant's reply. Offline, the message is
  /// kept and marked failed so it can be retried.
  ///
  /// [apiContext] is appended only to the backend request (e.g. scope filter),
  /// keeping the visible user message bubble clean.
  Future<void> send(String threadId, String text, {String? apiContext}) async {
    final t = byId(threadId);
    final clean = text.trim();
    if (t == null || clean.isEmpty || isReplying(threadId)) return;

    if (t.messages.isEmpty && t.serverId == null) {
      t.title = suggestChatTitle(query: clean);
    }
    t.messages.add(ChatMessage(role: ChatRole.user, text: clean, at: DateTime.now()));
    await _ask(t, t.messages.length - 1, apiContext: apiContext);
  }

  /// Sends a failed message again.
  Future<void> retry(String threadId, int index) async {
    final t = byId(threadId);
    if (t == null || isReplying(threadId) || index >= t.messages.length) return;
    final m = t.messages[index];
    if (m.role != ChatRole.user || !m.failed) return;
    t.messages[index] = m.copyWith(failed: false);
    // anything after it was never answered
    t.messages.removeRange(index + 1, t.messages.length);
    await _ask(t, index);
  }

  /// Regenerates an assistant reply by re-sending the preceding user prompt.
  Future<void> regenerate(String threadId, int assistantIndex, {String? apiContext}) async {
    final t = byId(threadId);
    if (t == null || isReplying(threadId)) return;
    if (assistantIndex <= 0 || assistantIndex >= t.messages.length) return;
    if (t.messages[assistantIndex].role != ChatRole.assistant) return;
    final userIndex = assistantIndex - 1;
    if (t.messages[userIndex].role != ChatRole.user) return;
    t.messages.removeRange(assistantIndex, t.messages.length);
    await _ask(t, userIndex, apiContext: apiContext);
  }

  /// Toggles bookmark state on a message locally.
  Future<void> toggleBookmark(String threadId, int index) async {
    final t = byId(threadId);
    if (t == null || index < 0 || index >= t.messages.length) return;
    final m = t.messages[index];
    t.messages[index] = m.copyWith(bookmarked: !m.bookmarked);
    notifyListeners();
    await _save();
  }

  /// Sets or clears `'up'` / `'down'` feedback on an assistant message.
  Future<void> setFeedback(String threadId, int index, String value) async {
    final t = byId(threadId);
    if (t == null || index < 0 || index >= t.messages.length) return;
    final m = t.messages[index];
    final next = m.feedback == value ? null : value;
    t.messages[index] = m.copyWith(feedback: next);
    notifyListeners();
    await _save();
  }

  Future<void> _ask(ChatThread t, int userIndex, {String? apiContext}) async {
    final visibleText = t.messages[userIndex].text;
    final query = (apiContext != null && apiContext.trim().isNotEmpty)
        ? '$visibleText\n\n[$apiContext]'
        : visibleText;
    t.updatedAt = DateTime.now();
    _replying.add(t.id);
    // empty assistant bubble = typing indicator
    final placeholder = ChatMessage(role: ChatRole.assistant, text: '', at: DateTime.now());
    t.messages.add(placeholder);
    final index = t.messages.length - 1;
    notifyListeners();

    try {
      final r = await Backend.api.chat(query, conversationId: t.serverId);
      ConnectivityService.instance.reportOnline();
      t.serverId = r.conversationId;
      final reply = ChatMessage.fromDto(r.reply);
      // reveal word by word
      final words = reply.text.split(' ');
      final buffer = StringBuffer();
      for (var i = 0; i < words.length; i++) {
        buffer.write(i == 0 ? words[i] : ' ${words[i]}');
        if (index < t.messages.length) t.messages[index] = placeholder.copyWith(text: buffer.toString());
        notifyListeners();
        if (revealStep > Duration.zero) await Future<void>.delayed(revealStep);
      }
      if (index < t.messages.length) t.messages[index] = reply;
      _afterActions(reply.actions);
    } on ApiException catch (e) {
      if (e.isOffline) ConnectivityService.instance.reportOffline();
      if (index < t.messages.length) t.messages.removeAt(index);
      t.messages[userIndex] = t.messages[userIndex].copyWith(failed: true);
      _lastError = e.isOffline
          ? "You're offline. Your message will be sent when you tap it again."
          : e.message;
      _errors.add(_lastError!);
    } catch (_) {
      if (index < t.messages.length) t.messages.removeAt(index);
      t.messages[userIndex] = t.messages[userIndex].copyWith(failed: true);
      _errors.add("Sorry, I couldn't answer that just now. Tap your message to try again.");
    } finally {
      _replying.remove(t.id);
      t.updatedAt = DateTime.now();
      t.loaded = true;
      notifyListeners();
      await _save();
    }
  }

  String? _lastError;
  final _errors = StreamController<String>.broadcast();

  /// Why a message couldn't be sent (for a snackbar).
  Stream<String> get errors => _errors.stream;

  void _afterActions(List<ChatAction> actions) {
    if (actions.any((a) => a.touchesLibrary)) unawaited(LibraryRepository.instance.sync());
    if (actions.any((a) => a.type.startsWith('memory'))) unawaited(MemoryService.instance.refresh());
  }

  Future<void> delete(String threadId) async {
    final t = byId(threadId);
    if (t == null) return;
    if (t.serverId != null) {
      await Backend.api.deleteConversation(t.serverId!);
    }
    _threads.remove(t);
    notifyListeners();
    await _save();
  }

  Future<void> deleteAll() async {
    await Backend.api.deleteAllConversations();
    _threads.clear();
    notifyListeners();
    await _save();
  }

  /// Drops a chat that was opened but never used.
  void discardIfEmpty(String threadId) {
    final t = byId(threadId);
    if (t != null && !t.hasContent) _threads.remove(t);
  }

  Future<void> _save() async {
    if (_owner == null) return;
    await _store.write(_key, [
      for (final t in _threads)
        if (t.hasContent) t.toJson(),
    ]);
  }
}
