import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';

import '../../api/models.dart';
import '../../theme/sift_theme.dart';
import '../ios.dart';
import '../items/item_card.dart';
import '../sift_ui.dart';

/// Builds a meaningful, human-readable metadata line for an item card:
/// `@creator · 2h ago · 0:45`, falling back to platform name when author is
/// absent or a raw numeric ID.
String formatItemMetaLine(SiftItem item, [DateTime? now]) {
  final source = item.displayAuthor ?? item.platform.label;
  final age = relativeTime(item.createdAt, now);
  final duration = item.formattedDuration;
  return [source, age, ?duration].join(' · ');
}

/// Horizontal "Recently saved" section with auto-topic filter pills, uniform
/// 16:9 cards, meaningful metadata, summary previews, and quick-action menu.
class RecentSavesSection extends StatefulWidget {
  const RecentSavesSection({
    super.key,
    required this.items,
    required this.categories,
    required this.readItemIds,
    required this.onSeeAll,
    required this.onTapItem,
    required this.onMoreItem,
    this.loading = false,
  });

  final List<SiftItem> items;
  final List<Category> categories;
  final Set<String> readItemIds;
  final VoidCallback onSeeAll;
  final ValueChanged<SiftItem> onTapItem;
  final void Function(SiftItem item, BuildContext buttonContext) onMoreItem;
  final bool loading;

  @override
  State<RecentSavesSection> createState() => _RecentSavesSectionState();
}

class _RecentSavesSectionState extends State<RecentSavesSection> {
  static const _allKey = 'All';
  static const _unreadKey = 'Unread';

  String _selected = _allKey;

  Map<String, String> get _catNames =>
      {for (final c in widget.categories) c.id: c.name};

  /// Derives concise filter pills from the user's real categories/topics.
  List<String> _buildFilters() {
    final counts = <String, int>{};
    final catNames = _catNames;
    for (final item in widget.items) {
      final cat = item.categoryId == null ? null : catNames[item.categoryId];
      if (cat != null && cat.trim().isNotEmpty) {
        final label = cat.trim();
        counts[label] = (counts[label] ?? 0) + 1;
      }
      for (final topic in item.topics.take(2)) {
        final label = topic.trim();
        if (label.isEmpty || label.length > 18) continue;
        // Skip duplicate casing of an already counted category.
        final exists = counts.keys.any((k) => k.toLowerCase() == label.toLowerCase());
        if (!exists) {
          counts[label] = (counts[label] ?? 0) + 1;
        }
      }
    }
    final ranked = counts.entries.toList()..sort((a, b) => b.value.compareTo(a.value));
    final dynamicTopics = ranked.take(4).map((e) => e.key).toList();
    return [_allKey, ...dynamicTopics, _unreadKey];
  }

  List<SiftItem> _filtered(List<String> filters) {
    final active = filters.contains(_selected) ? _selected : _allKey;
    final catNames = _catNames;
    final result = switch (active) {
      _allKey => widget.items,
      _unreadKey => widget.items.where((i) => !widget.readItemIds.contains(i.id)).toList(),
      _ => widget.items.where((i) {
          final cat = i.categoryId == null ? null : catNames[i.categoryId];
          if (cat != null && cat.toLowerCase() == active.toLowerCase()) return true;
          return i.topics.any((t) => t.toLowerCase() == active.toLowerCase());
        }).toList(),
    };
    return result.take(10).toList();
  }

  @override
  Widget build(BuildContext context) {
    if (widget.loading) return const _RecentSavesSkeleton();
    final filters = _buildFilters();
    final activeFilter = filters.contains(_selected) ? _selected : _allKey;
    final visible = _filtered(filters);
    final catNames = _catNames;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Text('Recently saved', style: SiftText.titleMd),
            const Spacer(),
            CupertinoButton(
              padding: EdgeInsets.zero,
              minimumSize: const Size(44, 32),
              onPressed: widget.onSeeAll,
              child: Text(
                'See all',
                style: SiftText.labelLg.copyWith(color: SiftColors.goldDeep),
              ),
            ),
          ],
        ),
        const SizedBox(height: 6),
        SizedBox(
          height: 32,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            clipBehavior: Clip.none,
            itemCount: filters.length,
            separatorBuilder: (_, _) => const SizedBox(width: 8),
            itemBuilder: (context, i) {
              final f = filters[i];
              final unreadCount = f == _unreadKey
                  ? widget.items.where((item) => !widget.readItemIds.contains(item.id)).length
                  : null;
              return _FilterPill(
                label: f,
                badgeCount: unreadCount,
                selected: f == activeFilter,
                onTap: () {
                  Haptics.selection();
                  setState(() => _selected = f);
                },
              );
            },
          ),
        ),
        const SizedBox(height: SiftSpace.sm),
        AnimatedSwitcher(
          duration: const Duration(milliseconds: 220),
          child: visible.isEmpty
              ? GlassPanel(
                  key: ValueKey('empty-$activeFilter'),
                  padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 20),
                  child: Row(
                    children: [
                      const Icon(
                        CupertinoIcons.checkmark_circle,
                        size: 20,
                        color: SiftColors.success,
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          activeFilter == _unreadKey
                              ? "You're all caught up — every save has been opened."
                              : 'No recent saves match "$activeFilter".',
                          style: SiftText.bodyMd.copyWith(color: SiftColors.textSecondary),
                        ),
                      ),
                    ],
                  ),
                )
              : SizedBox(
                  key: ValueKey('carousel-$activeFilter'),
                  height: _HomeRecentCard.cardHeight,
                  child: ListView.separated(
                    scrollDirection: Axis.horizontal,
                    clipBehavior: Clip.none,
                    itemCount: visible.length,
                    separatorBuilder: (_, _) => const SizedBox(width: 12),
                    itemBuilder: (context, i) {
                      final item = visible[i];
                      final categoryName = item.categoryId == null
                          ? null
                          : catNames[item.categoryId];
                      return _HomeRecentCard(
                        item: item,
                        categoryName: categoryName,
                        onTap: () => widget.onTapItem(item),
                        onMore: (btnCtx) => widget.onMoreItem(item, btnCtx),
                      );
                    },
                  ),
                ),
        ),
      ],
    );
  }
}

class _FilterPill extends StatelessWidget {
  const _FilterPill({
    required this.label,
    required this.selected,
    required this.onTap,
    this.badgeCount,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;
  final int? badgeCount;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        padding: const EdgeInsets.symmetric(horizontal: 13),
        alignment: Alignment.center,
        decoration: ShapeDecoration(
          shape: StadiumBorder(
            side: BorderSide(
              color: selected ? SiftColors.goldMid : SiftColors.glassStroke,
            ),
          ),
          gradient: selected ? SiftGradients.gold : null,
          color: selected ? null : const Color(0x99FFFFFF),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              label,
              style: SiftText.labelMd.copyWith(
                color: selected ? SiftColors.text : SiftColors.textSecondary,
                fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
              ),
            ),
            if (badgeCount != null && badgeCount! > 0) ...[
              const SizedBox(width: 5),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                decoration: ShapeDecoration(
                  shape: const StadiumBorder(),
                  color: selected
                      ? SiftColors.text.withValues(alpha: 0.14)
                      : SiftColors.goldHighlight.withValues(alpha: 0.85),
                ),
                child: Text(
                  badgeCount! > 9 ? '9+' : '$badgeCount',
                  style: SiftText.labelSm.copyWith(
                    fontSize: 9.5,
                    height: 1.1,
                    color: SiftColors.text,
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// Uniform-aspect horizontal card for the Home carousel.
class _HomeRecentCard extends StatelessWidget {
  const _HomeRecentCard({
    required this.item,
    this.categoryName,
    required this.onTap,
    required this.onMore,
  });

  static const cardWidth = 248.0;
  static const cardHeight = 266.0;

  final SiftItem item;
  final String? categoryName;
  final VoidCallback onTap;
  final ValueChanged<BuildContext> onMore;

  @override
  Widget build(BuildContext context) {
    final preview = (item.summary?.trim().isNotEmpty ?? false)
        ? item.summary!.trim()
        : (item.caption?.trim().isNotEmpty ?? false)
            ? item.caption!.trim()
            : null;
    final meta = formatItemMetaLine(item);

    return SizedBox(
      width: cardWidth,
      child: Semantics(
        button: true,
        label: item.displayTitle,
        child: PressScale(
          child: GestureDetector(
            onTap: onTap,
            child: GlassPanel(
              padding: EdgeInsets.zero,
              radius: const BorderRadius.all(Radius.circular(SiftRadii.bubble)),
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
                              child: PlatformBadge(platform: item.platform, size: 24),
                            ),
                            if (item.status != ItemStatus.ready)
                              Positioned(
                                top: 8,
                                left: 8,
                                child: StatusBadge(status: item.status),
                              ),
                            Positioned(
                              top: 6,
                              right: 6,
                              child: Builder(
                                builder: (btnCtx) => Tooltip(
                                  message: 'More actions',
                                  child: Semantics(
                                    button: true,
                                    label: 'More actions for ${item.displayTitle}',
                                    child: CupertinoButton(
                                      key: ValueKey('recent-more-${item.id}'),
                                      padding: EdgeInsets.zero,
                                      minimumSize: const Size(28, 28),
                                      onPressed: () => onMore(btnCtx),
                                      child: Container(
                                        width: 28,
                                        height: 28,
                                        alignment: Alignment.center,
                                        decoration: BoxDecoration(
                                          shape: BoxShape.circle,
                                          color: const Color(0xE6FFFDF8),
                                          border: Border.all(
                                            color: SiftColors.glassStroke,
                                          ),
                                          boxShadow: SiftShadows.glass,
                                        ),
                                        child: const Icon(
                                          CupertinoIcons.ellipsis,
                                          size: 16,
                                          color: SiftColors.text,
                                        ),
                                      ),
                                    ),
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
                      padding: const EdgeInsets.fromLTRB(12, 10, 6, 10),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Padding(
                            padding: const EdgeInsets.only(right: 6),
                            child: Text(
                              item.displayTitle,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: SiftText.titleSm.copyWith(
                                fontSize: 14,
                                height: 1.28,
                              ),
                            ),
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
                          if (preview != null) ...[
                            const SizedBox(height: 4),
                            Padding(
                              padding: const EdgeInsets.only(right: 6),
                              child: Text(
                                preview,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: SiftText.bodySm.copyWith(
                                  color: SiftColors.textSecondary.withValues(alpha: 0.85),
                                ),
                              ),
                            ),
                          ],
                          const Spacer(),
                          Padding(
                            padding: const EdgeInsets.only(right: 6),
                            child: Row(
                              children: [
                                if (categoryName != null)
                                  Flexible(child: CategoryChip(label: categoryName!))
                                else
                                  CategoryChip(label: item.platform.label),
                                const Spacer(),
                                if (item.isFavorite)
                                  const Icon(
                                    CupertinoIcons.star_fill,
                                    key: ValueKey('fav-star'),
                                    size: 14,
                                    color: SiftColors.goldMid,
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

class _RecentSavesSkeleton extends StatelessWidget {
  const _RecentSavesSkeleton();

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('Recently saved', style: SiftText.titleMd),
        const SizedBox(height: SiftSpace.sm),
        SizedBox(
          height: _HomeRecentCard.cardHeight,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            physics: const NeverScrollableScrollPhysics(),
            itemCount: 2,
            separatorBuilder: (_, _) => const SizedBox(width: 12),
            itemBuilder: (_, _) => SizedBox(
              width: _HomeRecentCard.cardWidth,
              child: GlassPanel(
                padding: const EdgeInsets.all(6),
                radius: const BorderRadius.all(Radius.circular(SiftRadii.bubble)),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    ClipRRect(
                      borderRadius: BorderRadius.circular(SiftRadii.bubble - 6),
                      child: const AspectRatio(aspectRatio: 16 / 9, child: Shimmer()),
                    ),
                    const SizedBox(height: 12),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(6),
                      child: const SizedBox(height: 14, width: 170, child: Shimmer()),
                    ),
                    const SizedBox(height: 8),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(6),
                      child: const SizedBox(height: 11, width: 120, child: Shimmer()),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}
