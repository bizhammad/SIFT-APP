import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';

import '../../api/models.dart';
import '../../theme/sift_theme.dart';
import '../home/recent_saves_section.dart';
import '../ios.dart';
import '../items/item_card.dart';
import '../sift_ui.dart';

/// Horizontal result card carousel attached beneath an AI reply.
///
/// Highlights the first card as `Best match` and subsequent cards as
/// `Related saves` when multiple items are returned, uses meaningful metadata
/// (never raw numeric IDs), supports smooth scrolling + brief highlight when
/// jumping from inline citation chips, and provides quick-action controls.
class ChatResultCards extends StatefulWidget {
  const ChatResultCards({
    super.key,
    required this.items,
    required this.categories,
    required this.onOpenSummary,
    required this.onOpenSource,
    required this.onMore,
    this.highlightedIndex,
    this.scrollController,
  });

  final List<SiftItem> items;
  final List<Category> categories;
  final ValueChanged<SiftItem> onOpenSummary;
  final ValueChanged<SiftItem> onOpenSource;
  final void Function(SiftItem item, BuildContext buttonContext) onMore;

  /// Optional 0-based index highlighted after an inline citation jump.
  final int? highlightedIndex;
  final ScrollController? scrollController;

  static const cardWidth = 240.0;
  static const cardSpacing = 12.0;
  static const cardHeight = 258.0;

  @override
  State<ChatResultCards> createState() => _ChatResultCardsState();
}

class _ChatResultCardsState extends State<ChatResultCards> {
  late final ScrollController _ownScroll = ScrollController();
  ScrollController get _scroll => widget.scrollController ?? _ownScroll;

  @override
  void dispose() {
    _ownScroll.dispose();
    super.dispose();
  }

  @override
  void didUpdateWidget(covariant ChatResultCards oldWidget) {
    super.didUpdateWidget(oldWidget);
    final idx = widget.highlightedIndex;
    if (idx != null && idx != oldWidget.highlightedIndex && _scroll.hasClients) {
      final target = (idx * (ChatResultCards.cardWidth + ChatResultCards.cardSpacing))
          .clamp(0.0, _scroll.position.maxScrollExtent);
      _scroll.animateTo(
        target,
        duration: const Duration(milliseconds: 300),
        curve: Curves.easeOutCubic,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final items = widget.items;
    if (items.isEmpty) return const SizedBox.shrink();
    final catNames = {for (final c in widget.categories) c.id: c.name};
    final multiple = items.length > 1;
    final relatedCount = items.length - 1;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(left: 40, right: 16, bottom: 8),
          child: Row(
            children: [
              const Icon(
                CupertinoIcons.square_stack_3d_up,
                size: 13,
                color: SiftColors.goldDeep,
              ),
              const SizedBox(width: 6),
              Text(
                multiple
                    ? 'Best match · $relatedCount related ${relatedCount == 1 ? 'save' : 'saves'}'
                    : 'Matched save',
                style: SiftText.labelMd.copyWith(
                  color: SiftColors.textSecondary,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
        SizedBox(
          height: ChatResultCards.cardHeight,
          child: ListView.separated(
            controller: _scroll,
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.only(left: 40, right: 16),
            clipBehavior: Clip.none,
            itemCount: items.length,
            separatorBuilder: (_, _) =>
                const SizedBox(width: ChatResultCards.cardSpacing),
            itemBuilder: (context, i) {
              final item = items[i];
              final categoryName =
                  item.categoryId == null ? null : catNames[item.categoryId];
              return _ChatRefCard(
                item: item,
                index: i,
                categoryName: categoryName,
                isBestMatch: multiple && i == 0,
                isRelated: multiple && i > 0,
                highlighted: widget.highlightedIndex == i,
                onOpenSummary: () => widget.onOpenSummary(item),
                onOpenSource: () => widget.onOpenSource(item),
                onMore: (ctx) => widget.onMore(item, ctx),
              );
            },
          ),
        ),
      ],
    );
  }
}

class _ChatRefCard extends StatelessWidget {
  const _ChatRefCard({
    required this.item,
    required this.index,
    required this.categoryName,
    required this.isBestMatch,
    required this.isRelated,
    required this.highlighted,
    required this.onOpenSummary,
    required this.onOpenSource,
    required this.onMore,
  });

  final SiftItem item;
  final int index;
  final String? categoryName;
  final bool isBestMatch;
  final bool isRelated;
  final bool highlighted;
  final VoidCallback onOpenSummary;
  final VoidCallback onOpenSource;
  final ValueChanged<BuildContext> onMore;

  @override
  Widget build(BuildContext context) {
    final meta = formatItemMetaLine(item);
    final borderColor = highlighted
        ? SiftColors.goldDeep
        : isBestMatch
            ? SiftColors.goldMid.withValues(alpha: 0.7)
            : SiftColors.glassStroke;

    return SizedBox(
      width: ChatResultCards.cardWidth,
      child: PressScale(
        child: GestureDetector(
          onTap: onOpenSummary,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 260),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(SiftRadii.bubble),
              border: Border.all(
                color: borderColor,
                width: highlighted ? 2 : (isBestMatch ? 1.4 : 1),
              ),
              color: const Color(0xCCFFFFFF),
              boxShadow: highlighted
                  ? [
                      BoxShadow(
                        color: SiftColors.glowAmber.withValues(alpha: 0.45),
                        blurRadius: 18,
                        offset: const Offset(0, 6),
                      ),
                    ]
                  : SiftShadows.glass,
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(SiftRadii.bubble - 1),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(6, 6, 6, 0),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(SiftRadii.bubble - 6),
                      child: AspectRatio(
                        aspectRatio: 16 / 9,
                        child: Stack(
                          fit: StackFit.expand,
                          children: [
                            ItemThumbnail(item: item),
                            Positioned(
                              left: 8,
                              bottom: 8,
                              child: PlatformBadge(platform: item.platform, size: 22),
                            ),
                            if (isBestMatch || isRelated)
                              Positioned(
                                top: 8,
                                right: 8,
                                child: Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 8,
                                    vertical: 3,
                                  ),
                                  decoration: ShapeDecoration(
                                    shape: const StadiumBorder(),
                                    gradient: isBestMatch ? SiftGradients.gold : null,
                                    color: isBestMatch ? null : const Color(0xCC221A13),
                                  ),
                                  child: Text(
                                    isBestMatch ? 'Best match' : 'Related',
                                    style: SiftText.labelSm.copyWith(
                                      fontSize: 9.5,
                                      height: 1.1,
                                      color: isBestMatch
                                          ? SiftColors.text
                                          : Colors.white,
                                    ),
                                  ),
                                ),
                              ),
                            Positioned(
                              top: 8,
                              left: 8,
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 6,
                                  vertical: 2,
                                ),
                                decoration: ShapeDecoration(
                                  shape: const StadiumBorder(),
                                  color: const Color(0xCC221A13),
                                ),
                                child: Text(
                                  '${index + 1}',
                                  style: SiftText.labelSm.copyWith(
                                    fontSize: 9.5,
                                    height: 1.1,
                                    color: Colors.white,
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(12, 8, 6, 8),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Expanded(
                                child: Text(
                                  item.displayTitle,
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: SiftText.titleSm.copyWith(
                                    fontSize: 13.5,
                                    height: 1.25,
                                  ),
                                ),
                              ),
                              Builder(
                                builder: (btnCtx) => Tooltip(
                                  message: 'More actions',
                                  child: CupertinoButton(
                                    padding: const EdgeInsets.all(3),
                                    minimumSize: const Size(26, 26),
                                    onPressed: () => onMore(btnCtx),
                                    child: const Icon(
                                      CupertinoIcons.ellipsis,
                                      size: 16,
                                      color: SiftColors.textSecondary,
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 2),
                          Padding(
                            padding: const EdgeInsets.only(right: 6),
                            child: Text(
                              meta,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: SiftText.bodySm.copyWith(
                                color: SiftColors.textSecondary,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                          ),
                          const Spacer(),
                          Padding(
                            padding: const EdgeInsets.only(right: 6),
                            child: Row(
                              children: [
                                if (categoryName != null) ...[
                                  Flexible(child: CategoryChip(label: categoryName!)),
                                  const SizedBox(width: 6),
                                ],
                                const Spacer(),
                                _MiniAction(
                                  label: 'Summary',
                                  icon: CupertinoIcons.doc_text,
                                  onTap: onOpenSummary,
                                ),
                                const SizedBox(width: 6),
                                _MiniAction(
                                  label: 'Source',
                                  icon: CupertinoIcons.arrow_up_right,
                                  onTap: onOpenSource,
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _MiniAction extends StatelessWidget {
  const _MiniAction({
    required this.label,
    required this.icon,
    required this.onTap,
  });

  final String label;
  final IconData icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: () {
        Haptics.selection();
        onTap();
      },
      child: Tooltip(
        message: label,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 4),
          decoration: ShapeDecoration(
            shape: const StadiumBorder(
              side: BorderSide(color: SiftColors.hairline),
            ),
            color: SiftColors.surfaceCream,
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 11, color: SiftColors.goldDeep),
              const SizedBox(width: 3),
              Text(
                label,
                style: SiftText.labelSm.copyWith(
                  fontSize: 10,
                  height: 1.1,
                  color: SiftColors.text,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
