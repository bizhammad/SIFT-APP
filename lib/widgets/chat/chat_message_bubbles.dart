import 'dart:async';

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../api/models.dart';
import '../../services/chat_service.dart';
import '../../state/providers.dart';
import '../../theme/sift_theme.dart';
import '../avatar/sift_avatar.dart';
import '../ios.dart';
import '../sift_ui.dart';
import 'chat_result_cards.dart';
import 'markdown_text.dart';

/// User chat bubble with a soft warm amber tint and consistent profile avatar.
class ChatUserBubble extends ConsumerWidget {
  const ChatUserBubble({
    super.key,
    required this.text,
    this.failed = false,
    this.onRetry,
  });

  final String text;
  final bool failed;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final me = ref.watch(meProvider).value;
    final bubble = Container(
      margin: EdgeInsets.only(left: 44, bottom: failed ? 4 : 14),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 11),
      decoration: BoxDecoration(
        color: failed
            ? SiftColors.error.withValues(alpha: 0.08)
            : SiftColors.goldHighlight.withValues(alpha: 0.48),
        border: Border.all(
          color: failed
              ? SiftColors.error.withValues(alpha: 0.35)
              : SiftColors.goldMid.withValues(alpha: 0.32),
        ),
        borderRadius: const BorderRadius.only(
          topLeft: Radius.circular(SiftRadii.bubble),
          topRight: Radius.circular(SiftRadii.bubble),
          bottomLeft: Radius.circular(SiftRadii.bubble),
          bottomRight: Radius.circular(5),
        ),
      ),
      child: failed
          ? Text(text, style: SiftText.bodyLg)
          : SelectableText(text, style: SiftText.bodyLg),
    );

    return Row(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              failed ? GestureDetector(onTap: onRetry, child: bubble) : bubble,
              if (failed)
                GestureDetector(
                  onTap: onRetry,
                  child: Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(
                          CupertinoIcons.exclamationmark_circle,
                          size: 14,
                          color: SiftColors.error,
                        ),
                        const SizedBox(width: 4),
                        Text(
                          'Not sent · Tap to retry',
                          style: SiftText.labelMd.copyWith(color: SiftColors.error),
                        ),
                      ],
                    ),
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(width: 8),
        Padding(
          padding: const EdgeInsets.only(bottom: 14),
          child: SiftAvatar(
            id: me?.avatarId ?? 'fox',
            size: 30,
            initial: me?.initial,
          ),
        ),
      ],
    );
  }
}

/// Assistant bubble with Markdown rendering, clickable inline citations and
/// timestamps, aligned result cards, and a subtle utility bar.
class ChatAssistantBubble extends StatefulWidget {
  const ChatAssistantBubble({
    super.key,
    required this.message,
    required this.categories,
    required this.typing,
    required this.canRegenerate,
    required this.onToggleBookmark,
    required this.onFeedback,
    required this.onRegenerate,
    required this.onOpenSummary,
    required this.onOpenSource,
    required this.onMoreItem,
  });

  final ChatMessage message;
  final List<Category> categories;
  final bool typing;
  final bool canRegenerate;
  final VoidCallback onToggleBookmark;
  final ValueChanged<String> onFeedback;
  final VoidCallback onRegenerate;
  final ValueChanged<SiftItem> onOpenSummary;
  final ValueChanged<SiftItem> onOpenSource;
  final void Function(SiftItem item, BuildContext buttonContext) onMoreItem;

  @override
  State<ChatAssistantBubble> createState() => _ChatAssistantBubbleState();
}

class _ChatAssistantBubbleState extends State<ChatAssistantBubble> {
  int? _highlightedIndex;
  bool _copied = false;
  Timer? _highlightTimer;
  Timer? _copiedTimer;

  @override
  void dispose() {
    _highlightTimer?.cancel();
    _copiedTimer?.cancel();
    super.dispose();
  }

  void _jumpToReference(int oneBased) {
    final refs = widget.message.references;
    if (refs.isEmpty) return;
    final idx = (oneBased - 1).clamp(0, refs.length - 1);
    Haptics.selection();
    setState(() => _highlightedIndex = idx);
    _highlightTimer?.cancel();
    _highlightTimer = Timer(const Duration(milliseconds: 1800), () {
      if (mounted) setState(() => _highlightedIndex = null);
    });
  }

  void _onTimestamp(String ts) {
    final refs = widget.message.references;
    if (refs.isEmpty) return;
    Haptics.selection();
    widget.onOpenSummary(refs.first);
  }

  void _onLinkTap(String url) {
    final match = widget.message.references
        .where((r) => r.url.toLowerCase() == url.toLowerCase())
        .firstOrNull;
    if (match != null) {
      widget.onOpenSummary(match);
    } else {
      widget.onOpenSource(
        SiftItem(
          id: 'link',
          url: url,
          platform: SiftPlatform.fromUrl(url),
          status: ItemStatus.ready,
          title: url,
          createdAt: DateTime.now(),
        ),
      );
    }
  }

  Future<void> _copy() async {
    await Clipboard.setData(ClipboardData(text: widget.message.text));
    Haptics.light();
    if (!mounted) return;
    setState(() => _copied = true);
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(const SnackBar(
        duration: Duration(seconds: 2),
        content: Text('Copied answer'),
      ));
    _copiedTimer?.cancel();
    _copiedTimer = Timer(const Duration(seconds: 2), () {
      if (mounted) setState(() => _copied = false);
    });
  }

  @override
  Widget build(BuildContext context) {
    final m = widget.message;
    final typing = widget.typing;

    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(right: 28),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: 30,
                  height: 30,
                  margin: const EdgeInsets.only(top: 2, right: 10),
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: SiftColors.surfaceCream,
                    border: Border.all(color: SiftColors.glassStroke),
                  ),
                  alignment: Alignment.center,
                  child: const SparkleMark(size: 16),
                ),
                Flexible(
                  child: GlassPanel(
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                    fill: const Color(0xD9FFFFFF),
                    radius: const BorderRadius.only(
                      topLeft: Radius.circular(SiftRadii.bubble),
                      topRight: Radius.circular(SiftRadii.bubble),
                      bottomRight: Radius.circular(SiftRadii.bubble),
                      bottomLeft: Radius.circular(5),
                    ),
                    child: typing
                        ? const ChatTypingDots()
                        : SiftMarkdownText(
                            data: m.text,
                            style: SiftText.bodyLg.copyWith(fontSize: 15, height: 1.5),
                            referenceCount: m.references.length,
                            onCitationTap:
                                m.references.isNotEmpty ? _jumpToReference : null,
                            onTimestampTap:
                                m.references.isNotEmpty ? _onTimestamp : null,
                            onLinkTap: _onLinkTap,
                          ),
                  ),
                ),
              ],
            ),
          ),
          if (!typing && m.text.isNotEmpty) ...[
            const SizedBox(height: 6),
            Padding(
              padding: const EdgeInsets.only(left: 40, right: 16),
              child: _UtilityBar(
                copied: _copied,
                bookmarked: m.bookmarked,
                feedback: m.feedback,
                canRegenerate: widget.canRegenerate,
                onCopy: _copy,
                onBookmark: widget.onToggleBookmark,
                onRegenerate: widget.onRegenerate,
                onFeedback: widget.onFeedback,
              ),
            ),
          ],
          if (!typing && m.actions.isNotEmpty) ...[
            const SizedBox(height: 8),
            Padding(
              padding: const EdgeInsets.only(left: 40, right: 16),
              child: Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [for (final a in m.actions) _ActionChip(action: a)],
              ),
            ),
          ],
          if (!typing && m.references.isNotEmpty) ...[
            const SizedBox(height: 12),
            ChatResultCards(
              items: m.references,
              categories: widget.categories,
              highlightedIndex: _highlightedIndex,
              onOpenSummary: widget.onOpenSummary,
              onOpenSource: widget.onOpenSource,
              onMore: widget.onMoreItem,
            ),
          ],
        ],
      ),
    );
  }
}

class _UtilityBar extends StatelessWidget {
  const _UtilityBar({
    required this.copied,
    required this.bookmarked,
    required this.feedback,
    required this.canRegenerate,
    required this.onCopy,
    required this.onBookmark,
    required this.onRegenerate,
    required this.onFeedback,
  });

  final bool copied;
  final bool bookmarked;
  final String? feedback;
  final bool canRegenerate;
  final VoidCallback onCopy;
  final VoidCallback onBookmark;
  final VoidCallback onRegenerate;
  final ValueChanged<String> onFeedback;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        _UtilButton(
          icon: copied ? CupertinoIcons.checkmark : CupertinoIcons.doc_on_doc,
          tooltip: 'Copy',
          active: copied,
          onTap: onCopy,
        ),
        _UtilButton(
          icon: bookmarked ? CupertinoIcons.bookmark_fill : CupertinoIcons.bookmark,
          tooltip: bookmarked ? 'Saved answer' : 'Save answer',
          active: bookmarked,
          onTap: () {
            Haptics.selection();
            onBookmark();
          },
        ),
        if (canRegenerate)
          _UtilButton(
            icon: CupertinoIcons.arrow_clockwise,
            tooltip: 'Regenerate',
            onTap: () {
              Haptics.selection();
              onRegenerate();
            },
          ),
        Container(
          width: 1,
          height: 14,
          margin: const EdgeInsets.symmetric(horizontal: 4),
          color: SiftColors.hairline,
        ),
        _UtilButton(
          icon: feedback == 'up'
              ? CupertinoIcons.hand_thumbsup_fill
              : CupertinoIcons.hand_thumbsup,
          tooltip: 'Helpful',
          active: feedback == 'up',
          onTap: () {
            Haptics.selection();
            onFeedback('up');
          },
        ),
        _UtilButton(
          icon: feedback == 'down'
              ? CupertinoIcons.hand_thumbsdown_fill
              : CupertinoIcons.hand_thumbsdown,
          tooltip: 'Not helpful',
          active: feedback == 'down',
          activeColor: SiftColors.error,
          onTap: () {
            Haptics.selection();
            onFeedback('down');
          },
        ),
      ],
    );
  }
}

class _UtilButton extends StatelessWidget {
  const _UtilButton({
    required this.icon,
    required this.tooltip,
    required this.onTap,
    this.active = false,
    this.activeColor = SiftColors.goldDeep,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback onTap;
  final bool active;
  final Color activeColor;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: InkResponse(
        onTap: onTap,
        radius: 18,
        child: Padding(
          padding: const EdgeInsets.all(6),
          child: Icon(
            icon,
            size: 15,
            color: active ? activeColor : SiftColors.textSecondary.withValues(alpha: 0.78),
          ),
        ),
      ),
    );
  }
}

class _ActionChip extends StatelessWidget {
  const _ActionChip({required this.action});
  final ChatAction action;

  @override
  Widget build(BuildContext context) {
    final icon = switch (action.type) {
      'note_added' => CupertinoIcons.pencil,
      'memory_saved' => CupertinoIcons.lightbulb,
      'memory_forgotten' => CupertinoIcons.trash,
      _ => CupertinoIcons.folder,
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: ShapeDecoration(
        shape: const StadiumBorder(),
        color: SiftColors.goldHighlight.withValues(alpha: 0.7),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 12, color: SiftColors.goldDeep),
          const SizedBox(width: 5),
          Flexible(
            child: Text(
              action.label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: SiftText.labelMd.copyWith(color: SiftColors.onPrimaryContainer),
            ),
          ),
        ],
      ),
    );
  }
}

class ChatTypingDots extends StatefulWidget {
  const ChatTypingDots({super.key});

  @override
  State<ChatTypingDots> createState() => _ChatTypingDotsState();
}

class _ChatTypingDotsState extends State<ChatTypingDots>
    with SingleTickerProviderStateMixin {
  late final _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 900),
  )..repeat();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: 'Sift is typing',
      child: SizedBox(
        height: 22,
        child: AnimatedBuilder(
          animation: _c,
          builder: (context, _) => Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (var i = 0; i < 3; i++)
                Container(
                  width: 7,
                  height: 7,
                  margin: const EdgeInsets.symmetric(horizontal: 2.5),
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: SiftColors.goldDeep.withValues(
                      alpha: 0.3 +
                          0.7 * (1 - ((_c.value * 3 - i) % 3 / 3)).clamp(0, 1),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
