import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';

import '../../services/chat_service.dart';
import '../../theme/sift_theme.dart';
import '../ios.dart';
import '../items/item_card.dart';

/// Recent conversations grouped by day, with optional search when the user
/// has built up a longer chat history.
class ChatHistorySection extends StatefulWidget {
  const ChatHistorySection({
    super.key,
    required this.chats,
    required this.onDelete,
    required this.onOpen,
  });

  /// Most recent first.
  final List<ChatThread> chats;
  final Future<bool> Function(ChatThread thread) onDelete;
  final ValueChanged<ChatThread> onOpen;

  @override
  State<ChatHistorySection> createState() => _ChatHistorySectionState();
}

class _ChatHistorySectionState extends State<ChatHistorySection> {
  final _search = TextEditingController();
  String _query = '';

  static const _searchThreshold = 5;

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  void _clearSearch() {
    Haptics.selection();
    _search.clear();
    setState(() => _query = '');
  }

  bool _matches(ChatThread thread, String query) {
    final ref = thread.primaryReference;
    final haystack = [
      thread.displayTitle,
      thread.preview,
      if (ref != null) ref.displayTitle,
      if (ref?.author != null) ref!.author!,
    ].join(' ').toLowerCase();
    return haystack.contains(query);
  }

  ({String label, List<ChatThread> items})? _bucket(
    String label,
    List<ChatThread> items,
  ) =>
      items.isEmpty ? null : (label: label, items: items);

  @override
  Widget build(BuildContext context) {
    final query = _query.trim().toLowerCase();
    final filtered = query.isEmpty
        ? widget.chats
        : [
            for (final t in widget.chats)
              if (_matches(t, query)) t,
          ];

    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final yesterday = today.subtract(const Duration(days: 1));

    final todays = <ChatThread>[];
    final yesterdays = <ChatThread>[];
    final earlier = <ChatThread>[];
    for (final t in filtered) {
      final day = DateTime(t.updatedAt.year, t.updatedAt.month, t.updatedAt.day);
      if (!day.isBefore(today)) {
        todays.add(t);
      } else if (day == yesterday) {
        yesterdays.add(t);
      } else {
        earlier.add(t);
      }
    }

    final groups = [
      _bucket('Today', todays),
      _bucket('Yesterday', yesterdays),
      _bucket('Earlier', earlier),
    ].whereType<({String label, List<ChatThread> items})>().toList();

    final showSearch = widget.chats.length >= _searchThreshold || _query.isNotEmpty;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(32, 0, 32, 8),
          child: Row(
            children: [
              Text(
                'RECENT CHATS',
                style: SiftText.labelSm.copyWith(color: SiftColors.textSecondary),
              ),
              const Spacer(),
              if (query.isNotEmpty)
                Text(
                  '${filtered.length} of ${widget.chats.length}',
                  style: SiftText.labelSm.copyWith(
                    color: SiftColors.textSecondary.withValues(alpha: 0.8),
                  ),
                ),
            ],
          ),
        ),
        AnimatedSize(
          duration: const Duration(milliseconds: 220),
          curve: Curves.easeOutCubic,
          alignment: Alignment.topCenter,
          child: showSearch
              ? Padding(
                  padding: const EdgeInsets.fromLTRB(
                    SiftSpace.md,
                    0,
                    SiftSpace.md,
                    SiftSpace.sm,
                  ),
                  child: _SearchField(
                    controller: _search,
                    hasQuery: _query.isNotEmpty,
                    onChanged: (value) => setState(() => _query = value),
                    onClear: _clearSearch,
                  ),
                )
              : const SizedBox.shrink(),
        ),
        if (filtered.isEmpty)
          Padding(
            padding: const EdgeInsets.fromLTRB(SiftSpace.md, 4, SiftSpace.md, SiftSpace.lg),
            child: _NoChatMatches(onClear: _clearSearch),
          )
        else
          for (var i = 0; i < groups.length; i++)
            GroupedSection(
              header: groups[i].label,
              footer: i == groups.length - 1
                  ? 'Swipe left on a chat to delete it.'
                  : null,
              children: [
                for (final thread in groups[i].items)
                  Dismissible(
                    key: ValueKey('chat-row-${thread.id}'),
                    direction: DismissDirection.endToStart,
                    background: const _DeleteBackground(),
                    confirmDismiss: (_) async {
                      Haptics.light();
                      return widget.onDelete(thread);
                    },
                    child: _ChatHistoryRow(
                      thread: thread,
                      onTap: () {
                        Haptics.selection();
                        widget.onOpen(thread);
                      },
                    ),
                  ),
              ],
            ),
      ],
    );
  }
}

class _SearchField extends StatelessWidget {
  const _SearchField({
    required this.controller,
    required this.hasQuery,
    required this.onChanged,
    required this.onClear,
  });

  final TextEditingController controller;
  final bool hasQuery;
  final ValueChanged<String> onChanged;
  final VoidCallback onClear;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: const Color(0xCCFFFFFF),
        borderRadius: BorderRadius.circular(SiftRadii.field),
        border: Border.all(color: SiftColors.glassStroke),
        boxShadow: SiftShadows.glass,
      ),
      child: TextField(
        key: const ValueKey('ask-chat-search'),
        controller: controller,
        onChanged: onChanged,
        textInputAction: TextInputAction.search,
        style: SiftText.bodyMd,
        decoration: InputDecoration(
          hintText: 'Search chats',
          filled: false,
          isDense: true,
          contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
          border: InputBorder.none,
          enabledBorder: InputBorder.none,
          focusedBorder: InputBorder.none,
          hintStyle: SiftText.bodyMd.copyWith(color: SiftColors.textSecondary),
          prefixIcon: const Padding(
            padding: EdgeInsets.only(left: 12, right: 8),
            child: Icon(
              CupertinoIcons.search,
              size: 17,
              color: SiftColors.textSecondary,
            ),
          ),
          prefixIconConstraints: const BoxConstraints(minWidth: 0, minHeight: 0),
          suffixIcon: hasQuery
              ? GestureDetector(
                  key: const ValueKey('ask-chat-search-clear'),
                  onTap: onClear,
                  behavior: HitTestBehavior.opaque,
                  child: Padding(
                    padding: const EdgeInsets.only(left: 8, right: 12),
                    child: Container(
                      width: 22,
                      height: 22,
                      alignment: Alignment.center,
                      decoration: const BoxDecoration(
                        shape: BoxShape.circle,
                        color: SiftColors.outlineVariant,
                      ),
                      child: const Icon(
                        CupertinoIcons.xmark,
                        size: 12,
                        color: SiftColors.text,
                      ),
                    ),
                  ),
                )
              : null,
          suffixIconConstraints: const BoxConstraints(minWidth: 0, minHeight: 0),
        ),
      ),
    );
  }
}

class _NoChatMatches extends StatelessWidget {
  const _NoChatMatches({required this.onClear});

  final VoidCallback onClear;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
      decoration: BoxDecoration(
        color: const Color(0xCCFFFFFF),
        borderRadius: BorderRadius.circular(SiftRadii.field),
        border: Border.all(color: SiftColors.glassStroke),
        boxShadow: SiftShadows.glass,
      ),
      child: Column(
        children: [
          Container(
            width: 40,
            height: 40,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: SiftColors.goldMid.withValues(alpha: 0.14),
            ),
            child: const Icon(
              CupertinoIcons.search,
              size: 18,
              color: SiftColors.goldDeep,
            ),
          ),
          const SizedBox(height: 10),
          Text('No matching chats', style: SiftText.titleSm),
          const SizedBox(height: 2),
          Text(
            'Try a different word or clear the search.',
            textAlign: TextAlign.center,
            style: SiftText.bodySm.copyWith(color: SiftColors.textSecondary),
          ),
          const SizedBox(height: 4),
          CupertinoButton(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
            minimumSize: const Size(44, 32),
            onPressed: onClear,
            child: Text(
              'Clear search',
              style: SiftText.labelLg.copyWith(color: SiftColors.goldDeep),
            ),
          ),
        ],
      ),
    );
  }
}

class _DeleteBackground extends StatelessWidget {
  const _DeleteBackground();

  @override
  Widget build(BuildContext context) {
    return Container(
      color: SiftColors.error,
      alignment: Alignment.centerRight,
      padding: const EdgeInsets.only(right: 20),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(CupertinoIcons.delete, color: Colors.white, size: 18),
          const SizedBox(width: 6),
          Text(
            'Delete',
            style: SiftText.labelLg.copyWith(
              color: Colors.white,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}

class _ChatHistoryRow extends StatelessWidget {
  const _ChatHistoryRow({required this.thread, required this.onTap});

  final ChatThread thread;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      type: MaterialType.transparency,
      child: InkWell(
        splashFactory: NoSplash.splashFactory,
        highlightColor: SiftColors.hairline,
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          child: Row(
            children: [
              _ChatThumbnail(thread: thread),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            thread.displayTitle,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: SiftText.titleSm.copyWith(fontSize: 15),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Text(
                          relativeTime(thread.updatedAt),
                          style: SiftText.bodySm.copyWith(
                            color: SiftColors.textSecondary,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 3),
                    Text(
                      thread.preview,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: SiftText.bodySm.copyWith(
                        color: SiftColors.textSecondary,
                        height: 1.35,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ChatThumbnail extends StatelessWidget {
  const _ChatThumbnail({required this.thread});

  final ChatThread thread;

  @override
  Widget build(BuildContext context) {
    final ref = thread.primaryReference;
    if (ref != null) {
      return Container(
        width: 46,
        height: 46,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: SiftColors.glassStroke),
          boxShadow: const [
            BoxShadow(
              color: Color(0x12221A13),
              blurRadius: 8,
              offset: Offset(0, 2),
            ),
          ],
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(11),
          child: ItemThumbnail(item: ref),
        ),
      );
    }

    final topic = _topicFor(thread.displayTitle, thread.preview);
    return Container(
      width: 46,
      height: 46,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: topic.color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: topic.color.withValues(alpha: 0.16)),
      ),
      child: Icon(topic.icon, size: 20, color: topic.color),
    );
  }
}

({IconData icon, Color color}) _topicFor(String title, String preview) {
  final text = '$title $preview'.toLowerCase();
  bool has(String pattern) => RegExp(pattern).hasMatch(text);

  if (has(r'\b(recipe|cook|cooking|pasta|meal|food|dinner|lunch|breakfast|bake|baking|restaurant|kitchen)\b')) {
    return (icon: CupertinoIcons.flame, color: SiftColors.goldDeep);
  }
  if (has(r'\b(travel|trip|flight|hotel|visit|japan|weekend|beach|city|itinerary|vacation)\b')) {
    return (icon: CupertinoIcons.airplane, color: SiftColors.success);
  }
  if (has(r'\b(workout|fitness|gym|running|health|sleep|habit|wellness)\b')) {
    return (icon: CupertinoIcons.heart, color: SiftColors.error);
  }
  if (has(r'\b(book|article|read|reading|learn|learning|study|course|guide|research)\b')) {
    return (icon: CupertinoIcons.book, color: SiftColors.pending);
  }
  if (has(r'\b(work|job|career|money|budget|finance|invest|business|productivity|project)\b')) {
    return (icon: CupertinoIcons.briefcase, color: SiftColors.success);
  }
  if (has(r'\b(app|ai|design|code|tech|tool|product|software|website|marketing)\b')) {
    return (icon: CupertinoIcons.device_laptop, color: SiftColors.outline);
  }
  return (icon: CupertinoIcons.sparkles, color: SiftColors.goldDeep);
}
