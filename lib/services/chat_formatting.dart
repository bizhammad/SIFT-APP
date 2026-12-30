import '../api/models.dart';

/// Turns raw Markdown (used by assistant replies) into a clean single-line
/// plain-text snippet suitable for chat previews and list rows.
String stripMarkdownForPreview(String input, {String fallback = ''}) {
  var s = input.replaceAll('\r\n', '\n').replaceAll('\r', '\n');

  // Fenced code blocks: drop the fences, keep the code text.
  s = s.replaceAll(RegExp(r'^[ \t]*(?:```|~~~)[^\n]*$', multiLine: true), '');
  // Images: drop entirely.
  s = s.replaceAllMapped(RegExp(r'!\[([^\]]*)\]\([^)]*\)'), (_) => '');
  // Links: keep the visible label only.
  s = s.replaceAllMapped(
    RegExp(r'\[([^\]]+)\]\([^)]*\)'),
    (m) => m.group(1)!,
  );
  // Autolinks and bare URLs.
  s = s.replaceAll(RegExp(r'<https?://[^>\s]+>'), ' ');
  s = s.replaceAll(RegExp(r'https?://[^\s)\]]+'), ' ');
  // Inline code.
  s = s.replaceAllMapped(RegExp(r'`([^`]*)`'), (m) => m.group(1)!);
  // Heading markers, blockquotes, bullets, numbered lists.
  s = s.replaceAll(
    RegExp(r'^[ \t]{0,3}(?:#{1,6}[ \t]+|>[ \t]?)', multiLine: true),
    '',
  );
  s = s.replaceAll(
    RegExp(r'^[ \t]*(?:[-*+•]|\d+[.)])[ \t]+', multiLine: true),
    '',
  );
  // Horizontal rules and table dividers.
  s = s.replaceAll(
    RegExp(r'^[ \t]*(?:[-*_][ \t]*){3,}$', multiLine: true),
    ' ',
  );
  s = s.replaceAll(
    RegExp(r'^[ \t]*\|?(?:[ \t]*:?-+:?[ \t]*\|)+[ \t]*:?-+:?[ \t]*\|?[ \t]*$',
        multiLine: true),
    ' ',
  );
  // Emphasis markers.
  s = _unwrap(r'\*\*\*([^*]+)\*\*\*', s);
  s = _unwrap(r'\*\*([^*]+)\*\*', s);
  s = _unwrap(r'__([^_]+)__', s);
  s = _unwrap(r'~~([^~]+)~~', s);
  s = _unwrap(r'(?<!\w)\*([^*\n]+)\*(?!\w)', s);
  s = _unwrap(r'(?<!\w)_([^_\n]+)_(?!\w)', s);
  // Remaining markdown tokens / escape chars.
  s = s.replaceAll(RegExp(r'[*`#]'), ' ');
  s = s.replaceAll(RegExp(r'[ \t]+'), ' ');
  s = s.replaceAll(RegExp(r' *\n *'), ' ');
  s = s.replaceAll(RegExp(r'\s+'), ' ').trim();
  if (s.isEmpty) return fallback;
  return s;
}

String _unwrap(String pattern, String input) =>
    input.replaceAllMapped(RegExp(pattern), (m) => m.group(1)!);

const _titleStopWords = <String>{
  'a', 'an', 'the', 'and', 'or', 'but', 'if', 'then', 'else', 'of', 'to',
  'in', 'on', 'at', 'for', 'with', 'without', 'about', 'from', 'by', 'as',
  'into', 'over', 'after', 'before', 'between', 'is', 'are', 'was', 'were',
  'be', 'been', 'being', 'am', 'do', 'does', 'did', 'doing', 'have', 'has',
  'had', 'can', 'could', 'should', 'would', 'will', 'shall', 'may', 'might',
  'must', 'i', 'me', 'my', 'mine', 'myself', 'you', 'your', 'yours',
  'yourself', 'we', 'us', 'our', 'ours', 'he', 'him', 'his', 'she', 'her',
  'hers', 'it', 'its', 'they', 'them', 'their', 'theirs', 'this', 'that',
  'these', 'those', 'what', 'which', 'who', 'whom', 'whose', 'when', 'where',
  'why', 'how', 'please', 'pls', 'just', 'really', 'very', 'some', 'any',
  'all', 'also', 'too', 'so', 'not', 'no', 'yes', 'ok', 'okay', 'hi', 'hello',
  'hey', 'yo', 'thanks', 'thank', 'there', 'here', 'again', 'tell', 'show',
  'give', 'find', 'help', 'want', 'need', 'know', 'like', 'think', 'say',
  'said', 'ask', 'asked', 'save', 'saves', 'saved', 'saving', 'recently',
  'recent', 'week', 'weeks', 'month', 'today', 'yesterday', 'something',
  'anything', 'stuff', 'things', 'thing',
};

final _wordRe = RegExp(r"[A-Za-z0-9][A-Za-z0-9'’\-]*");

List<String> _titleTokens(String input, {Set<String> skip = const {}}) {
  final out = <String>[];
  final seen = <String>{};
  for (final m in _wordRe.allMatches(input)) {
    final token = m
        .group(0)!
        .replaceAll(RegExp(r"^[-'’]+|[-'’]+$"), '');
    if (token.length < 2) continue;
    final lower = token.toLowerCase();
    if (_titleStopWords.contains(lower) || skip.contains(lower)) continue;
    if (RegExp(r'^\d+$').hasMatch(token)) continue;
    if (seen.add(lower)) out.add(token);
  }
  return out;
}

String _titleCaseToken(String token) {
  if (token.isEmpty) return token;
  final lower = token.toLowerCase();
  switch (lower) {
    case 'ai':
      return 'AI';
    case 'ios':
      return 'iOS';
    case 'api':
      return 'API';
  }
  if (token.startsWith('@') || token.startsWith('#')) return token;
  if (token.length > 1 &&
      token == token.toUpperCase() &&
      RegExp(r'[A-Z]').hasMatch(token)) {
    return token;
  }
  return '${lower[0].toUpperCase()}${lower.substring(1)}';
}

String _formatTitle(List<String> rawTokens) {
  if (rawTokens.isEmpty) return 'New conversation';
  final unique = <String>[];
  final seen = <String>{};
  for (final token in rawTokens) {
    final lower = token.toLowerCase();
    if (lower == 'remembered' || lower == 'remember') continue;
    if (seen.add(lower)) unique.add(token);
    if (unique.length == 5) break;
  }
  if (unique.isEmpty) return 'New conversation';
  if (unique.length == 1) {
    return 'Notes About ${_titleCaseToken(unique.first)}';
  }
  if (unique.length == 2) {
    return 'About ${_titleCaseToken(unique[0])} ${_titleCaseToken(unique[1])}';
  }
  var tokens = unique.take(5).map(_titleCaseToken).toList();
  // Keep titles comfortably short in list rows.
  while (tokens.length > 3 && tokens.join(' ').length > 44) {
    tokens = tokens.sublist(0, tokens.length - 1);
  }
  return tokens.join(' ');
}

bool _isGreetingOnly(String lower) {
  final trimmed = lower.replaceAll(RegExp(r'[^a-z\s]'), ' ').trim();
  return trimmed.isEmpty ||
      RegExp(r'^(hi|hello|hey|yo|thanks|thank you|ok|okay|cool|great|nice)(\s+(sift|there|again))*$')
          .hasMatch(trimmed);
}

bool _isAcknowledgementOnly(String lower) {
  final trimmed = lower.replaceAll(RegExp(r'[^a-z\s]'), ' ').trim();
  return RegExp(
    r"^(got it|sure|okay|ok|cool|great|no problem)( i ll remember that| i will remember that| noted| happy to help)?$",
  ).hasMatch(trimmed);
}

/// Builds a concise 3–5 word conversation title from the user's first prompt,
/// the assistant's reply, and any referenced saves. Falls back to a sensible
/// neutral title when there isn't enough topic signal yet.
String suggestChatTitle({
  String? query,
  String? reply,
  List<SiftItem> references = const [],
  String fallback = 'New conversation',
}) {
  final plainQuery = stripMarkdownForPreview(query ?? '');
  final lower = plainQuery.toLowerCase();

  // Common intent shortcut.
  if (RegExp(r'\b(summarize|summary|recap)\b').hasMatch(lower) &&
      (lower.contains('week') || lower.contains('recent'))) {
    return 'Weekly Saves Summary';
  }

  final isGreeting = plainQuery.isNotEmpty && _isGreetingOnly(lower);
  if (plainQuery.isNotEmpty && !isGreeting) {
    final remember = RegExp(
      r'^\s*(?:please\s+)?remember(?:\s+that)?\s+(?:i|we|my|our)?\s*(.+)$',
      caseSensitive: false,
    ).firstMatch(plainQuery);
    if (remember != null) {
      final rest = _titleTokens(remember.group(1)!);
      if (rest.isNotEmpty) {
        final merged = rest.take(4).map(_titleCaseToken).toList();
        return 'Remembered: ${merged.join(' ')}';
      }
    }

    final queryTokens = _titleTokens(plainQuery);
    if (queryTokens.isNotEmpty) {
      final merged = [...queryTokens];
      final seen = {for (final t in merged) t.toLowerCase()};
      void addFrom(String text) {
        if (merged.length >= 5) return;
        for (final t in _titleTokens(text)) {
          if (merged.length >= 5) break;
          if (seen.add(t.toLowerCase())) merged.add(t);
        }
      }

      addFrom(stripMarkdownForPreview(reply ?? ''));
      for (final ref in references) {
        if (merged.length >= 5) break;
        addFrom(stripMarkdownForPreview(ref.displayTitle));
      }
      return _formatTitle(merged);
    }
  }

  // Low-signal prompt: prefer referenced saves when available.
  for (final ref in references) {
    final tokens = _titleTokens(stripMarkdownForPreview(ref.displayTitle));
    if (tokens.isNotEmpty) return _formatTitle(tokens);
  }
  // Pure greetings don't make good topics; use the neutral fallback.
  if (isGreeting) return fallback;

  // Otherwise fall back to topic words from the assistant reply (also covers
  // server-only conversations that only carry a preview).
  final plainReply = stripMarkdownForPreview(reply ?? '');
  if (!_isAcknowledgementOnly(plainReply.toLowerCase())) {
    final replyTokens = _titleTokens(plainReply);
    if (replyTokens.isNotEmpty) return _formatTitle(replyTokens);
  }

  return fallback;
}
