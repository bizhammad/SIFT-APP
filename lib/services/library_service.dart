import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'library_repository.dart';

/// A user-made category for saves. Its [description] is what Sift reads to
/// decide which saves belong here.
class SiftLibrary {
  const SiftLibrary({
    required this.id,
    required this.name,
    required this.description,
    required this.icon,
    required this.createdAt,
    this.isGeneral = false,
    this.itemCount = 0,
  });

  /// Saves filed here (General: uncategorized saves).
  final int itemCount;

  final String id;
  final String name;
  final String description;

  /// Key into the UI's icon set, e.g. 'food', 'travel'.
  final String icon;
  final DateTime createdAt;

  /// The catch-all library. Always exists and can't be deleted.
  final bool isGeneral;

  SiftLibrary copyWith({String? name, String? description, String? icon}) => SiftLibrary(
        id: id,
        name: name ?? this.name,
        description: description ?? this.description,
        icon: icon ?? this.icon,
        createdAt: createdAt,
        isGeneral: isGeneral,
        itemCount: itemCount,
      );

  Map<String, Object> toJson() => {
        'id': id,
        'name': name,
        'description': description,
        'icon': icon,
        'at': createdAt.toIso8601String(),
        'general': isGeneral,
      };

  static SiftLibrary fromJson(Map<String, dynamic> j) => SiftLibrary(
        id: j['id'] as String,
        name: j['name'] as String,
        description: j['description'] as String,
        icon: j['icon'] as String? ?? 'folder',
        createdAt: DateTime.parse(j['at'] as String),
        isGeneral: j['general'] as bool? ?? false,
      );
}

/// A ready-made library people can start from.
class LibraryTemplate {
  const LibraryTemplate(this.name, this.icon, this.description, {this.topics = const {}, this.types = const {}});
  final String name;
  final String icon;
  final String description;

  /// Interests (see PreferencesService.allInterests) this suits.
  final Set<String> topics;

  /// Content types (see [LibraryService.contentTypes]) this suits.
  final Set<String> types;
}

class LibraryService extends ChangeNotifier {
  LibraryService._();
  static final instance = LibraryService._();

  static const _prefix = 'sift.libraries.v1.';

  /// A library description must be at least one real paragraph.
  static const minDescriptionWords = 20;
  static const maxNameLength = 30;
  static const maxDescriptionLength = 1000;

  static const generalId = 'general';
  static const generalDescription =
      "Anything that doesn't fit one of your other libraries lands here "
      'automatically, so nothing you save is ever lost.';

  /// What people tend to save, asked during setup.
  static const contentTypes = [
    'Videos & reels', 'Articles', 'Recipes', 'Podcasts',
    'Posts & threads', 'Products', 'Places',
  ];

  static const templates = [
    LibraryTemplate('Recipes', 'food',
        'Recipes and cooking videos I want to try at home: quick weeknight '
            'dinners, baking, meal prep ideas and techniques worth learning. '
            'Keep the ingredients and steps easy to find when I cook.',
        topics: {'Food'}, types: {'Recipes'}),
    LibraryTemplate('Fitness & wellbeing', 'fitness',
        'Workouts, stretching routines, sleep and mental health tips I want to '
            'build into my week. Save routines I can follow along with and '
            'advice from people who know what they are talking about.',
        topics: {'Health', 'Wellbeing'}),
    LibraryTemplate('Travel ideas', 'travel',
        'Places I want to visit, itineraries, hotels, restaurants and hidden '
            'spots people recommend. Group them by destination so planning a '
            'trip later is easy.',
        topics: {'Travel'}, types: {'Places'}),
    LibraryTemplate('Learn later', 'book',
        'Explainers, long reads, lectures and podcasts that teach me something '
            'new, from science and history to skills I want to pick up. Things '
            'to come back to when I have time to focus.',
        topics: {'Learning', 'Science'}, types: {'Articles', 'Podcasts'}),
    LibraryTemplate('Inspiration', 'sparkles',
        'Design, art, photography, interiors and creative work that inspires '
            'me. Save visuals and ideas I might want to borrow from for my own '
            'projects or simply enjoy again.',
        topics: {'Design', 'Culture'}, types: {'Videos & reels'}),
    LibraryTemplate('Tech & tools', 'chip',
        'Apps, gadgets, AI tools, tutorials and tech news worth remembering. '
            'Keep reviews, how-tos and comparisons so I can decide what to try '
            'or buy next.',
        topics: {'Technology'}),
    LibraryTemplate('Work & productivity', 'briefcase',
        'Career advice, business ideas, leadership and productivity systems '
            'that could help me work better. Save frameworks, templates and '
            'talks I want to apply at work.',
        topics: {'Business', 'Productivity'}, types: {'Posts & threads'}),
    LibraryTemplate('Money', 'money',
        'Personal finance, saving and investing explainers, budgeting tips and '
            'money news I want to understand. Keep the practical advice I '
            'might act on later.',
        topics: {'Finance'}),
    LibraryTemplate('Wishlist', 'bag',
        'Products I am thinking about buying: clothes, home things, gifts and '
            'gear people recommend. Keep prices, reviews and links together '
            'until I decide.',
        types: {'Products'}),
  ];

  /// Best starter libraries for what someone told us during setup.
  static List<LibraryTemplate> suggestionsFor(Set<String> topics, Set<String> types) {
    final scored = [
      for (final t in templates)
        (t, t.topics.intersection(topics).length * 2 + t.types.intersection(types).length),
    ]..sort((a, b) => b.$2.compareTo(a.$2));
    final matched = [for (final (t, s) in scored) if (s > 0) t];
    if (matched.isNotEmpty) return matched.take(5).toList();
    return templates.where((t) => {'Learn later', 'Inspiration', 'Recipes'}.contains(t.name)).toList();
  }

  static int wordCount(String text) =>
      RegExp(r"[\p{L}\p{N}']+", unicode: true).allMatches(text).length;

  String? _owner;
  var _libraries = <SiftLibrary>[];
  String _generalDescription = generalDescription;
  bool _listening = false;

  LibraryRepository get _repo => LibraryRepository.instance;

  /// General first, then the server's categories in their order.
  List<SiftLibrary> get libraries => List.unmodifiable(_libraries);
  SiftLibrary get general => _libraries.firstWhere((l) => l.isGeneral);
  SiftLibrary? byId(String id) => _libraries.where((l) => l.id == id).firstOrNull;

  /// Mirrors [LibraryRepository]'s categories (synced with the server).
  /// General is the app's name for "uncategorized"; only its description is
  /// stored, on this device.
  Future<void> load(String email) async {
    _owner = email;
    final p = await SharedPreferences.getInstance();
    _generalDescription = p.getString('$_prefix$email.general') ?? generalDescription;
    if (!_listening) {
      _repo.addListener(_rebuild);
      _listening = true;
    }
    _rebuild();
  }

  void _rebuild() {
    _libraries = [
      SiftLibrary(
        id: generalId,
        name: 'General',
        description: _generalDescription,
        icon: 'tray',
        createdAt: DateTime.fromMillisecondsSinceEpoch(0),
        isGeneral: true,
        itemCount: _repo.uncategorizedCount,
      ),
      for (final c in _repo.categories)
        SiftLibrary(
          id: c.id,
          name: c.name,
          description: c.description,
          icon: c.icon ?? 'folder',
          createdAt: c.createdAt ?? DateTime.now(),
          itemCount: c.itemCount,
        ),
    ];
    notifyListeners();
  }

  void unload() {
    _owner = null;
    _libraries = [];
    notifyListeners();
  }

  bool nameTaken(String name, {String? exceptId}) {
    final n = name.trim().toLowerCase();
    return _libraries.any((l) => l.id != exceptId && l.name.toLowerCase() == n);
  }

  /// Why [name]/[description] can't be used, or null when they're fine.
  String? validate(String name, String description, {String? exceptId}) {
    final n = name.trim();
    if (n.length < 2) return 'Give your library a name.';
    if (n.length > maxNameLength) return 'Keep the name under $maxNameLength characters.';
    if (nameTaken(n, exceptId: exceptId)) return 'You already have a library called "$n".';
    if (wordCount(description) < minDescriptionWords) {
      return 'Describe what belongs here in at least $minDescriptionWords words.';
    }
    if (description.trim().length > maxDescriptionLength) {
      return 'Keep the description under $maxDescriptionLength characters.';
    }
    return null;
  }

  /// Creates the category on the server. Throws [ArgumentError] for invalid
  /// input and [ApiException] (offline, plan limit, duplicate name).
  Future<SiftLibrary> create({
    required String name,
    required String description,
    String icon = 'folder',
  }) async {
    final error = validate(name, description);
    if (error != null) throw ArgumentError(error);
    final c = await _repo.createCategory(name: name.trim(), description: description.trim(), icon: icon);
    return byId(c.id)!;
  }

  Future<void> edit(String id, {required String name, required String description}) async {
    final lib = byId(id);
    if (lib == null) return;
    // General keeps its name and purpose; only its description can change
    final newName = lib.isGeneral ? lib.name : name.trim();
    final error = validate(newName, description, exceptId: id);
    if (error != null) throw ArgumentError(error);
    if (lib.isGeneral) {
      _generalDescription = description.trim();
      final p = await SharedPreferences.getInstance();
      if (_owner != null) await p.setString('$_prefix$_owner.general', _generalDescription);
      _rebuild();
      return;
    }
    await _repo.updateCategory(id, name: newName, description: description.trim());
  }

  /// Deletes the category; its saves move to General (uncategorized).
  Future<void> delete(String id) async {
    if (id == generalId) return;
    await _repo.deleteCategory(id);
  }

  /// Picks the library a saved item belongs in, from its title/text. Falls
  /// back to General when nothing matches well enough.
  SiftLibrary route(String text) {
    final words = _keywords(text);
    SiftLibrary? best;
    var bestScore = 0;
    for (final lib in _libraries.where((l) => !l.isGeneral)) {
      final nameWords = _keywords(lib.name);
      final descWords = _keywords(lib.description);
      final score = words.where(nameWords.contains).length * 3 +
          words.where(descWords.contains).length;
      if (score > bestScore) {
        best = lib;
        bestScore = score;
      }
    }
    return bestScore >= 2 ? best! : general;
  }

  static const _stop = {
    'the', 'and', 'for', 'that', 'this', 'with', 'from', 'want', 'what', 'have',
    'into', 'them', 'they', 'about', 'things', 'thing', 'keep', 'save', 'saves',
    'later', 'like', 'more', 'some', 'just', 'your', 'when', 'will', 'here',
    'there', 'their', 'worth', 'might', 'could', 'would', 'should',
  };

  static Set<String> _keywords(String text) => {
        for (final m in RegExp(r'[\p{L}\p{N}]+', unicode: true).allMatches(text.toLowerCase()))
          if (m[0]!.length > 3 && !_stop.contains(m[0])) _stem(m[0]!),
      };

  /// Very small stemmer so "recipes"/"recipe", "workouts"/"workout" match.
  static String _stem(String w) {
    if (w.endsWith('ies') && w.length > 4) return '${w.substring(0, w.length - 3)}y';
    if (w.endsWith('s') && !w.endsWith('ss')) return w.substring(0, w.length - 1);
    return w;
  }
}
