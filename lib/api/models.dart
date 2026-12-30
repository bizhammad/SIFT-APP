// API models. JSON keys follow the FastAPI backend (snake_case), checked
// against the server's /openapi.json. `fromJson` also reads the app's own
// cache format (`toJson`), which uses the same keys.

DateTime? _date(Object? v) => v == null ? null : DateTime.tryParse(v as String)?.toLocal();
List<String> _strings(Object? v) => [for (final s in (v as List?) ?? const []) '$s'];
int _int(Object? v) => (v as num?)?.toInt() ?? 0;

/// Error body from the backend: `{"detail": {"code": "...", "message": "..."}}`.
class ApiException implements Exception {
  const ApiException(this.statusCode, this.code, this.message);

  /// Thrown when the device can't reach the server.
  const ApiException.offline()
      : statusCode = 0,
        code = 'offline',
        message = "You're offline. Showing what's saved on this device.";

  final int statusCode;
  final String code;
  final String message;

  bool get isOffline => statusCode == 0;

  /// The access and refresh tokens are no longer valid.
  bool get isUnauthorized => statusCode == 401;

  /// A client error the server will keep rejecting (retrying won't help).
  bool get isPermanent => statusCode >= 400 && statusCode < 500 && statusCode != 408 && statusCode != 429;

  /// 429 daily_quota or 403 plan_limit: show the message plus "See plans".
  bool get isPlanLimit =>
      (statusCode == 429 && code == 'daily_quota') ||
      (statusCode == 403 && code == 'plan_limit');

  @override
  String toString() => message;
}

class Me {
  const Me({
    required this.id,
    required this.email,
    required this.displayName,
    required this.avatarId,
    this.planId,
    this.createdAt,
    this.preferences = const {},
  });

  final String id;
  final String email;
  final String displayName;
  final String avatarId;
  final String? planId;
  final DateTime? createdAt;

  /// Personalization settings synced through PATCH /me {preferences}.
  final Map<String, dynamic> preferences;

  String get initial => displayName.trim().isEmpty
      ? (email.isEmpty ? '?' : email[0].toUpperCase())
      : displayName.trim()[0].toUpperCase();

  String get firstName => displayName.trim().split(RegExp(r'\s+')).first;

  Me copyWith({String? displayName, String? avatarId, Map<String, dynamic>? preferences}) => Me(
        id: id,
        email: email,
        displayName: displayName ?? this.displayName,
        avatarId: avatarId ?? this.avatarId,
        planId: planId,
        createdAt: createdAt,
        preferences: preferences ?? this.preferences,
      );

  factory Me.fromJson(Map<String, dynamic> j) => Me(
        id: '${j['id']}',
        email: j['email'] as String,
        displayName: j['display_name'] as String? ?? '',
        avatarId: j['avatar_id'] as String? ?? 'fox',
        // the server sends the whole plan; the cache stores its key
        planId: (j['plan'] as Map?)?['key'] as String? ?? j['plan_id'] as String?,
        createdAt: _date(j['created_at']),
        preferences: ((j['preferences'] as Map?) ?? const {}).cast<String, dynamic>(),
      );

  Map<String, Object?> toJson() => {
        'id': id,
        'email': email,
        'display_name': displayName,
        'avatar_id': avatarId,
        'plan_id': planId,
        'created_at': createdAt?.toUtc().toIso8601String(),
        'preferences': preferences,
      };
}

/// One entry of GET /me/avatars.
class AvatarOption {
  const AvatarOption({
    required this.id,
    required this.name,
    this.imageUrl,
    required this.inPlan,
    required this.unlocked,
    this.hint,
    this.position = 0,
  });

  final String id;
  final String name;
  final String? imageUrl;
  final bool inPlan;
  final bool unlocked;

  /// e.g. "Save 50 items", "Use SIFT for 7 days".
  final String? hint;
  final int position;

  /// Selectable only when it's in the plan and its unlock rule is met.
  bool get selectable => inPlan && unlocked;

  factory AvatarOption.fromJson(Map<String, dynamic> j) => AvatarOption(
        id: j['id'] as String,
        name: j['name'] as String,
        imageUrl: j['image_url'] as String?,
        inPlan: j['in_plan'] as bool? ?? false,
        unlocked: j['unlocked'] as bool? ?? false,
        hint: (j['hint'] as String?)?.isEmpty ?? true ? null : j['hint'] as String,
        position: _int(j['position']),
      );

  Map<String, Object?> toJson() => {
        'id': id,
        'name': name,
        'image_url': imageUrl,
        'in_plan': inPlan,
        'unlocked': unlocked,
        'hint': hint,
        'position': position,
      };
}

class Plan {
  const Plan({
    required this.id,
    required this.name,
    required this.priceLabel,
    required this.dailySaves,
    required this.dailyChats,
    required this.maxCategories,
    required this.notesPerItem,
    this.avatarIds = const [],
  });

  final String id;
  final String name;
  final String priceLabel;
  final int dailySaves;
  final int dailyChats;
  final int maxCategories;
  final int notesPerItem;
  final List<String> avatarIds;

  /// Reads the server shape (key, daily_save_quota, ...) and the cache shape.
  factory Plan.fromJson(Map<String, dynamic> j) => Plan(
        id: '${j['key'] ?? j['id']}',
        name: j['name'] as String,
        priceLabel: j['price_label'] as String? ?? '',
        dailySaves: _int(j['daily_save_quota'] ?? j['daily_saves']),
        dailyChats: _int(j['daily_chat_quota'] ?? j['daily_chats']),
        maxCategories: _int(j['max_categories']),
        notesPerItem: _int(j['max_notes_per_item'] ?? j['notes_per_item']),
        avatarIds: _strings(j['avatar_ids']),
      );

  Map<String, Object?> toJson() => {
        'id': id,
        'name': name,
        'price_label': priceLabel,
        'daily_saves': dailySaves,
        'daily_chats': dailyChats,
        'max_categories': maxCategories,
        'notes_per_item': notesPerItem,
        'avatar_ids': avatarIds,
      };
}

/// GET /me/plan: the user's plan plus today's usage.
class MyPlan {
  const MyPlan({required this.plan, required this.savesToday, required this.chatsToday});

  final Plan plan;
  final int savesToday;
  final int chatsToday;

  /// GET /me/plan is the plan itself plus `used_today`; the cache nests it.
  factory MyPlan.fromJson(Map<String, dynamic> j) {
    final used = (j['used_today'] as Map?)?.cast<String, dynamic>() ?? const {};
    return MyPlan(
      plan: Plan.fromJson(((j['plan'] as Map?) ?? j).cast()),
      savesToday: _int(used['saves']),
      chatsToday: _int(used['chats']),
    );
  }

  Map<String, Object?> toJson() => {
        'plan': plan.toJson(),
        'used_today': {'saves': savesToday, 'chats': chatsToday},
      };
}

class Stats {
  const Stats({required this.totalSaves, required this.categories, required this.daysActive});

  final int totalSaves;
  final int categories;
  final int daysActive;

  factory Stats.fromJson(Map<String, dynamic> j) => Stats(
        totalSaves: _int(j['total_items'] ?? j['total_saves']),
        categories: (j['categories'] as num?)?.toInt() ?? 0,
        daysActive: (j['days_active'] as num?)?.toInt() ?? 0,
      );

  Map<String, Object?> toJson() =>
      {'total_saves': totalSaves, 'categories': categories, 'days_active': daysActive};
}

class Category {
  const Category({
    required this.id,
    required this.name,
    this.description = '',
    this.itemCount = 0,
    this.position = 0,
    this.icon,
    this.createdAt,
  });

  final String id;
  final String name;

  /// What belongs here. The AI reads it to sort saves.
  final String description;
  final int itemCount;
  final int position;

  /// App-side icon key (see libraryIcon), stored on the server.
  final String? icon;
  final DateTime? createdAt;

  Category copyWith({String? name, String? description, String? icon, int? itemCount}) => Category(
        id: id,
        name: name ?? this.name,
        description: description ?? this.description,
        itemCount: itemCount ?? this.itemCount,
        position: position,
        icon: icon ?? this.icon,
        createdAt: createdAt,
      );

  factory Category.fromJson(Map<String, dynamic> j) => Category(
        id: '${j['id']}',
        name: j['name'] as String,
        description: j['description'] as String? ?? '',
        itemCount: _int(j['item_count']),
        position: _int(j['position']),
        icon: j['icon'] as String?,
        createdAt: _date(j['created_at']),
      );

  Map<String, Object?> toJson() => {
        'id': id,
        'name': name,
        'description': description,
        'item_count': itemCount,
        'position': position,
        'icon': icon,
        'created_at': createdAt?.toUtc().toIso8601String(),
      };
}

enum SiftPlatform {
  instagram('Instagram'),
  youtube('YouTube'),
  tiktok('TikTok'),
  facebook('Facebook'),
  snapchat('Snapchat'),
  x('X'),
  web('Web');

  const SiftPlatform(this.label);
  final String label;

  static SiftPlatform parse(Object? v) => values.asNameMap()[v] ?? SiftPlatform.web;

  /// Best guess from a link, for items saved offline before the server sees them.
  static SiftPlatform fromUrl(String url) {
    final host = Uri.tryParse(url)?.host.toLowerCase() ?? '';
    bool has(String d) => host == d || host.endsWith('.$d');
    if (has('instagram.com')) return instagram;
    if (has('youtube.com') || has('youtu.be')) return youtube;
    if (has('tiktok.com')) return tiktok;
    if (has('facebook.com') || has('fb.watch')) return facebook;
    if (has('snapchat.com')) return snapchat;
    if (has('x.com') || has('twitter.com')) return x;
    return web;
  }
}

enum ItemStatus {
  processing('Processing'),
  ready('Ready'),
  bookmark('Bookmark'),
  needsReview('Needs review');

  const ItemStatus(this.label);
  final String label;

  String get apiName => this == needsReview ? 'needs_review' : name;

  static ItemStatus parse(Object? v) =>
      values.firstWhere((s) => s.apiName == v, orElse: () => ItemStatus.ready);
}

class ItemNote {
  const ItemNote({
    required this.id,
    required this.body,
    this.viaAssistant = false,
    required this.createdAt,
  });

  final String id;
  final String body;
  final bool viaAssistant;
  final DateTime createdAt;

  /// Added offline; not on the server yet.
  bool get isLocal => id.startsWith(localIdPrefix);

  factory ItemNote.fromJson(Map<String, dynamic> j) => ItemNote(
        id: '${j['id']}',
        body: j['body'] as String,
        viaAssistant: j['via_assistant'] as bool? ?? j['created_via'] == 'assistant',
        createdAt: _date(j['created_at']) ?? DateTime.now(),
      );

  Map<String, Object?> toJson() => {
        'id': id,
        'body': body,
        'via_assistant': viaAssistant,
        'created_at': createdAt.toUtc().toIso8601String(),
      };
}

/// Ids the app makes up for things created offline, until the server
/// assigns real ones.
const localIdPrefix = 'local-';

class SiftItem {
  const SiftItem({
    required this.id,
    required this.url,
    required this.platform,
    required this.status,
    required this.title,
    this.customTitle,
    this.author,
    this.thumbnailUrl,
    this.mediaType,
    this.durationSeconds,
    this.categoryId,
    this.isFavorite = false,
    this.summary,
    this.takeaways = const [],
    this.description,
    this.onScreen,
    this.transcript,
    this.caption,
    this.topics = const [],
    this.notes = const [],
    required this.createdAt,
    this.statusMessage,
    this.suggestions = const [],
  });

  final String id;
  final String url;
  final SiftPlatform platform;
  final ItemStatus status;
  final String title;
  final String? customTitle;

  /// Author name or @handle.
  final String? author;
  final String? thumbnailUrl;

  /// 'reel', 'short', 'video', 'post', 'article'. // verify
  final String? mediaType;

  /// Optional media length in seconds (e.g. 45 -> "0:45").
  final int? durationSeconds;
  final String? categoryId;
  final bool isFavorite;
  final String? summary;
  final List<String> takeaways;
  final String? description;
  final String? onScreen;
  final String? transcript;
  final String? caption;
  final List<String> topics;
  final List<ItemNote> notes;
  final DateTime createdAt;

  /// Server explanation for non-ready items.
  final String? statusMessage;

  /// Up to 3 AI category suggestions for uncategorized items: (id, name).
  final List<({String id, String name})> suggestions;

  /// Saved offline and waiting to be sent to the server.
  bool get isLocal => id.startsWith(localIdPrefix);

  String get displayTitle =>
      (customTitle?.trim().isNotEmpty ?? false) ? customTitle!.trim() : title;

  static final _numericIdRe = RegExp(r'^@?[0-9_\-.]+$');

  /// Human-readable source author, hiding raw numeric platform IDs.
  /// Returns null when absent or purely numeric so callers can fall back to
  /// [platform.label].
  String? get displayAuthor {
    final raw = author?.trim();
    if (raw == null || raw.isEmpty) return null;
    if (_numericIdRe.hasMatch(raw)) return null;
    return raw;
  }

  /// Formatted media duration (e.g. "0:45", "3:12", "1:04:20"), or null.
  String? get formattedDuration {
    final total = durationSeconds;
    if (total == null || total <= 0) return null;
    final h = total ~/ 3600;
    final m = (total % 3600) ~/ 60;
    final s = (total % 60).toString().padLeft(2, '0');
    if (h > 0) return '$h:${m.toString().padLeft(2, '0')}:$s';
    return '$m:$s';
  }

  /// Reels, shorts and TikToks are shown portrait (9:16) in grids.
  bool get isPortrait =>
      platform == SiftPlatform.tiktok ||
      mediaType == 'reel' ||
      mediaType == 'short' ||
      (platform == SiftPlatform.snapchat && mediaType != 'post');

  bool get hasThumbnail => thumbnailUrl?.isNotEmpty ?? false;

  static const _keep = Object();

  SiftItem copyWith({
    String? id,
    ItemStatus? status,
    Object? categoryId = _keep,
    bool? isFavorite,
    String? customTitle,
    String? description,
    List<ItemNote>? notes,
  }) =>
      SiftItem(
        id: id ?? this.id,
        url: url,
        platform: platform,
        status: status ?? this.status,
        title: title,
        customTitle: customTitle ?? this.customTitle,
        author: author,
        thumbnailUrl: thumbnailUrl,
        mediaType: mediaType,
        durationSeconds: durationSeconds,
        categoryId: identical(categoryId, _keep) ? this.categoryId : categoryId as String?,
        isFavorite: isFavorite ?? this.isFavorite,
        summary: summary,
        takeaways: takeaways,
        description: description ?? this.description,
        onScreen: onScreen,
        transcript: transcript,
        caption: caption,
        topics: topics,
        notes: notes ?? this.notes,
        createdAt: createdAt,
        statusMessage: statusMessage,
        suggestions: suggestions,
      );

  /// Shape used by the server's `kind` + link: reel, short, video, post, article.
  static String? mediaTypeFor(String? kind, String url) {
    final u = url.toLowerCase();
    if (u.contains('/reel/') || u.contains('/reels/')) return 'reel';
    if (u.contains('/shorts/')) return 'short';
    return switch (kind) {
      'video' => 'video',
      'image_post' || 'carousel' || 'text_post' => 'post',
      'webpage' => 'article',
      _ => null,
    };
  }

  static String? _onScreen(Object? v) {
    if (v is String) return v;
    if (v is! Map) return null;
    final parts = <String>[
      if ((v['setting'] as String?)?.isNotEmpty ?? false) 'Setting: ${v['setting']}',
      for (final p in (v['people'] as List?) ?? const []) 'Person: $p',
      if ((v['objects'] as List?)?.isNotEmpty ?? false) 'Objects: ${(v['objects'] as List).join(', ')}',
      for (final t in (v['on_screen_text'] as List?) ?? const []) 'Text: $t',
      if ((v['visual_style'] as String?)?.isNotEmpty ?? false) 'Style: ${v['visual_style']}',
    ];
    return parts.isEmpty ? null : parts.join('\n');
  }

  /// Reads the server's ItemOut / ItemDetailOut and the app's own cache format.
  factory SiftItem.fromJson(Map<String, dynamic> j) {
    final url = j['url'] as String? ?? '';
    final category = j['category'] as Map?;
    return SiftItem(
      id: '${j['id']}',
      url: url,
      platform: SiftPlatform.parse(j['platform']),
      status: ItemStatus.parse(j['status']),
      title: j['title'] as String? ?? 'Untitled',
      customTitle: j['custom_title'] as String?,
      author: j['author'] as String?,
      thumbnailUrl: j['thumbnail_url'] as String?,
      mediaType: j['media_type'] as String? ?? mediaTypeFor(j['kind'] as String?, url),
      durationSeconds: (j['duration_seconds'] as num?)?.toInt() ??
          (j['duration'] as num?)?.toInt(),
      categoryId: category != null
          ? '${category['id']}'
          : (j['category_id'] == null ? null : '${j['category_id']}'),
      isFavorite: j['is_favorite'] as bool? ?? false,
      summary: j['summary'] as String?,
      takeaways: _strings(j['key_takeaways'] ?? j['takeaways']),
      // your own description wins over the AI's
      description: j['custom_description'] as String? ?? j['description'] as String?,
      onScreen: _onScreen(j['on_screen'] ?? j['visual_context']),
      transcript: j['transcript'] as String?,
      caption: j['caption'] as String?,
      topics: _strings(j['topics']),
      notes: [
        for (final n in (j['notes'] as List?) ?? const []) ItemNote.fromJson((n as Map).cast()),
      ],
      createdAt: _date(j['created_at']) ?? DateTime.now(),
      statusMessage: j['status_message'] as String?,
      suggestions: [
        for (final s in (j['suggestions'] as List?) ?? const [])
          if (s is Map) (id: '${s['category_id'] ?? s['id']}', name: '${s['name']}'),
      ],
    );
  }

  Map<String, Object?> toJson() => {
        'id': id,
        'url': url,
        'platform': platform.name,
        'status': status.apiName,
        'status_message': statusMessage,
        'title': title,
        'custom_title': customTitle,
        'author': author,
        'thumbnail_url': thumbnailUrl,
        'media_type': mediaType,
        if (durationSeconds != null) 'duration_seconds': durationSeconds,
        'category_id': categoryId,
        'is_favorite': isFavorite,
        'summary': summary,
        'takeaways': takeaways,
        'description': description,
        'on_screen': onScreen,
        'transcript': transcript,
        'caption': caption,
        'topics': topics,
        'notes': [for (final n in notes) n.toJson()],
        'created_at': createdAt.toUtc().toIso8601String(),
        'suggestions': [for (final s in suggestions) {'category_id': s.id, 'name': s.name}],
      };

  /// Lowercased text used for offline search.
  String get searchText => [
        displayTitle, title, author, summary, description, caption, transcript, onScreen,
        ...topics, ...takeaways, for (final n in notes) n.body, platform.label, url,
      ].whereType<String>().join(' ').toLowerCase();
}

/// One page of GET /items.
class ItemPage {
  const ItemPage({required this.items, this.nextCursor});
  final List<SiftItem> items;
  final String? nextCursor;

  factory ItemPage.fromJson(Map<String, dynamic> j) => ItemPage(
        items: [for (final i in j['items'] as List) SiftItem.fromJson((i as Map).cast())],
        nextCursor: j['next_cursor'] as String?,
      );

  Map<String, Object?> toJson() =>
      {'items': [for (final i in items) i.toJson()], 'next_cursor': nextCursor};
}

/// Filters for GET /items. Value type, so it can key a provider family.
class ItemFilters {
  const ItemFilters({
    this.categoryId,
    this.uncategorized = false,
    this.platform,
    this.status,
    this.favoritesOnly = false,
  });

  /// null = all categories.
  final String? categoryId;
  final bool uncategorized;
  final SiftPlatform? platform;
  final ItemStatus? status;
  final bool favoritesOnly;

  static const all = ItemFilters();

  /// Filters from the filter sheet (everything except the category tab).
  bool get hasRefinements => platform != null || status != null || favoritesOnly;

  ItemFilters withCategory({String? categoryId, bool uncategorized = false}) => ItemFilters(
        categoryId: categoryId,
        uncategorized: uncategorized,
        platform: platform,
        status: status,
        favoritesOnly: favoritesOnly,
      );

  ItemFilters refine({SiftPlatform? platform, ItemStatus? status, required bool favoritesOnly}) =>
      ItemFilters(
        categoryId: categoryId,
        uncategorized: uncategorized,
        platform: platform,
        status: status,
        favoritesOnly: favoritesOnly,
      );

  /// Query string for GET /items.
  Map<String, Object> toQuery() => {
        'category_id': ?categoryId,
        if (uncategorized) 'uncategorized': true,
        if (platform != null) 'platform': platform!.name,
        if (status != null) 'status': status!.apiName,
        if (favoritesOnly) 'favorites': true,
      };

  String get cacheKey => toQuery().entries.map((e) => '${e.key}=${e.value}').join('&');

  bool matches(SiftItem i) =>
      (categoryId == null || i.categoryId == categoryId) &&
      (!uncategorized || i.categoryId == null) &&
      (platform == null || i.platform == platform) &&
      (status == null || i.status == status) &&
      (!favoritesOnly || i.isFavorite);

  @override
  bool operator ==(Object other) =>
      other is ItemFilters &&
      other.categoryId == categoryId &&
      other.uncategorized == uncategorized &&
      other.platform == platform &&
      other.status == status &&
      other.favoritesOnly == favoritesOnly;

  @override
  int get hashCode => Object.hash(categoryId, uncategorized, platform, status, favoritesOnly);
}

/// GET /meta/platforms entry.
class PlatformInfo {
  const PlatformInfo({required this.id, required this.name, this.note});
  final String id;
  final String name;
  final String? note;

  factory PlatformInfo.fromJson(Map<String, dynamic> j) => PlatformInfo(
        id: j['id'] as String,
        name: j['name'] as String,
        note: j['note'] as String? ?? _strings(j['supports']).join(', '),
      );
}

// ── auth ───────────────────────────────────────────────────────────

enum CodePurpose { register, reset, login }

/// A code was emailed. [debugCode] is only set by a development server
/// (DEV_RETURN_OTP) or the offline demo, never in production.
class CodeSent {
  const CodeSent({this.debugCode});
  final String? debugCode;
}

// ── offline sync ───────────────────────────────────────────────────

/// GET /items/sync, all pages merged.
class SyncResult {
  const SyncResult({required this.items, required this.ids, required this.serverTime});

  /// Items changed since the last sync, with full details.
  final List<SiftItem> items;

  /// Every item the user still has (null when the server didn't send it).
  final Set<String>? ids;
  final String serverTime;
}

// ── assistant ──────────────────────────────────────────────────────

class ChatAction {
  const ChatAction({required this.type, this.itemId, this.categoryId, this.text});
  final String type; // note_added | category_set | category_created | memory_saved | memory_forgotten
  final String? itemId;
  final String? categoryId;
  final String? text;

  factory ChatAction.fromJson(Map<String, dynamic> j) => ChatAction(
        type: j['type'] as String? ?? '',
        itemId: j['item_id'] as String?,
        categoryId: j['category_id'] as String?,
        text: (j['note'] ?? j['content'] ?? j['name']) as String?,
      );

  Map<String, Object?> toJson() => {
        'type': type,
        'item_id': itemId,
        'category_id': categoryId,
        'content': text,
      };

  /// Short confirmation chip under the reply.
  String get label => switch (type) {
        'note_added' => 'Note added',
        'category_set' => 'Moved to a category',
        'category_created' => 'Created category${text == null ? '' : ' "$text"'}',
        'memory_saved' => 'Remembered: ${text ?? ''}',
        'memory_forgotten' => 'Forgot: ${text ?? ''}',
        _ => type,
      };

  /// Whether the library changed and should be re-synced.
  bool get touchesLibrary => type == 'note_added' || type.startsWith('category');
}

class ChatMessageDto {
  const ChatMessageDto({
    required this.id,
    required this.role,
    required this.content,
    required this.createdAt,
    this.references = const [],
    this.actions = const [],
  });

  final String id;
  final String role; // user | assistant
  final String content;
  final DateTime createdAt;
  final List<SiftItem> references;
  final List<ChatAction> actions;

  factory ChatMessageDto.fromJson(Map<String, dynamic> j) => ChatMessageDto(
        id: '${j['id']}',
        role: j['role'] as String,
        content: j['content'] as String? ?? '',
        createdAt: _date(j['created_at']) ?? DateTime.now(),
        references: [
          for (final r in (j['references'] as List?) ?? const []) SiftItem.fromJson((r as Map).cast()),
        ],
        actions: [
          for (final a in (j['actions'] as List?) ?? const []) ChatAction.fromJson((a as Map).cast()),
        ],
      );
}

class ConversationInfo {
  const ConversationInfo({required this.id, required this.title, this.preview, required this.updatedAt});
  final String id;
  final String title;
  final String? preview;
  final DateTime updatedAt;

  factory ConversationInfo.fromJson(Map<String, dynamic> j) => ConversationInfo(
        id: '${j['id']}',
        title: j['title'] as String? ?? 'Chat',
        preview: j['preview'] as String?,
        updatedAt: _date(j['updated_at']) ?? DateTime.now(),
      );
}

/// Something the assistant remembers about the user across chats.
class Memory {
  const Memory({required this.id, required this.content, required this.createdAt, this.fromUser = false});
  final String id;
  final String content;
  final DateTime createdAt;
  final bool fromUser;

  factory Memory.fromJson(Map<String, dynamic> j) => Memory(
        id: '${j['id']}',
        content: j['content'] as String,
        createdAt: _date(j['created_at']) ?? DateTime.now(),
        fromUser: j['source'] == 'user',
      );

  Map<String, Object?> toJson() => {
        'id': id,
        'content': content,
        'created_at': createdAt.toUtc().toIso8601String(),
        'source': fromUser ? 'user' : 'assistant',
      };
}

/// GET /notifications entry.
class NotificationDto {
  const NotificationDto({
    required this.id,
    required this.kind,
    required this.title,
    required this.body,
    required this.createdAt,
    this.read = false,
    this.itemId,
  });

  final String id;
  final String kind;
  final String title;
  final String body;
  final DateTime createdAt;
  final bool read;
  final String? itemId;

  factory NotificationDto.fromJson(Map<String, dynamic> j) => NotificationDto(
        id: '${j['id']}',
        kind: j['kind'] as String? ?? 'tip',
        title: j['title'] as String? ?? '',
        body: j['body'] as String? ?? '',
        createdAt: _date(j['created_at']) ?? DateTime.now(),
        read: j['read'] as bool? ?? false,
        itemId: j['item_id'] as String?,
      );
}
