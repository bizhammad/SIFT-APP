import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:font_awesome_flutter/font_awesome_flutter.dart';

import '../../api/models.dart';
import '../../theme/sift_theme.dart';
import '../sift_ui.dart';

/// Brand colours for platform placeholders and badges. These are the
/// platforms' own identities, not part of the SIFT palette.
class PlatformStyle {
  const PlatformStyle(this.icon, this.colors);
  final FaIconData icon;
  final List<Color> colors;

  static PlatformStyle of(SiftPlatform p) => switch (p) {
        SiftPlatform.instagram =>
          const PlatformStyle(FontAwesomeIcons.instagram, [Color(0xFFFEDA75), Color(0xFFD62976), Color(0xFF4F5BD5)]),
        SiftPlatform.youtube => const PlatformStyle(FontAwesomeIcons.youtube, [Color(0xFFFF4E45), Color(0xFFB80000)]),
        SiftPlatform.tiktok => const PlatformStyle(FontAwesomeIcons.tiktok, [Color(0xFF25F4EE), Color(0xFF111111), Color(0xFFFE2C55)]),
        SiftPlatform.facebook => const PlatformStyle(FontAwesomeIcons.facebookF, [Color(0xFF4A8CFF), Color(0xFF0866FF)]),
        SiftPlatform.snapchat => const PlatformStyle(FontAwesomeIcons.snapchat, [Color(0xFFFFFC00), Color(0xFFF7C600)]),
        SiftPlatform.x => const PlatformStyle(FontAwesomeIcons.xTwitter, [Color(0xFF3A3A3A), Color(0xFF000000)]),
        SiftPlatform.web => const PlatformStyle(FontAwesomeIcons.globe, [SiftColors.goldMid, SiftColors.goldDeep]),
      };

  /// Logo colour on top of [colors].
  Color get onColor => colors.first == const Color(0xFFFFFC00) ? SiftColors.text : Colors.white;
}

/// Small round platform logo for a thumbnail corner.
class PlatformBadge extends StatelessWidget {
  const PlatformBadge({super.key, required this.platform, this.size = 24});
  final SiftPlatform platform;
  final double size;

  @override
  Widget build(BuildContext context) {
    final s = PlatformStyle.of(platform);
    return Semantics(
      label: platform.label,
      child: Container(
        width: size,
        height: size,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: s.colors.length == 1 ? [s.colors.first, s.colors.first] : s.colors,
          ),
          border: Border.all(color: Colors.white, width: 1.5),
          boxShadow: const [BoxShadow(color: Color(0x33221A13), blurRadius: 4, offset: Offset(0, 1))],
        ),
        child: FaIcon(s.icon, size: size * 0.5, color: s.onColor),
      ),
    );
  }
}

/// Overlay badge for an item's processing state. Ready items have none.
class StatusBadge extends StatelessWidget {
  const StatusBadge({super.key, required this.status, this.compact = false});
  final ItemStatus status;

  /// Icon only (list rows).
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final Widget lead;
    final String? label;
    switch (status) {
      case ItemStatus.ready:
        return const SizedBox.shrink();
      case ItemStatus.processing:
        lead = const SizedBox.square(
          dimension: 12,
          child: CupertinoActivityIndicator(radius: 6, color: SiftColors.text),
        );
        label = 'Processing';
      case ItemStatus.bookmark:
        lead = const Icon(CupertinoIcons.bookmark_fill, size: 12, color: SiftColors.goldDeep);
        label = null;
      case ItemStatus.needsReview:
        lead = Container(
          width: 8,
          height: 8,
          decoration: const BoxDecoration(color: SiftColors.pending, shape: BoxShape.circle),
        );
        label = 'Needs review';
    }
    return Semantics(
      label: status.label,
      child: Container(
        key: ValueKey('status-${status.apiName}'),
        padding: EdgeInsets.symmetric(horizontal: label == null || compact ? 7 : 9, vertical: 5),
        decoration: const ShapeDecoration(
          shape: StadiumBorder(side: BorderSide(color: SiftColors.glassStroke)),
          color: Color(0xE6FBF6EC),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            lead,
            if (label != null && !compact) ...[
              const SizedBox(width: 6),
              Text(label, style: SiftText.labelMd.copyWith(fontSize: 11)),
            ],
          ],
        ),
      ),
    );
  }
}

/// Moving highlight while a thumbnail loads. Static with reduced motion.
class Shimmer extends StatefulWidget {
  const Shimmer({super.key});

  @override
  State<Shimmer> createState() => _ShimmerState();
}

class _ShimmerState extends State<Shimmer> with SingleTickerProviderStateMixin {
  late final _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 1300));

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      _c.stop();
    } else if (!_c.isAnimating) {
      _c.repeat();
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _c,
      builder: (context, _) {
        final t = _c.value * 3 - 1; // -1 → 2
        return DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment(t - 1, -0.3),
              end: Alignment(t + 1, 0.3),
              colors: const [SiftColors.surfaceCream, SiftColors.goldHighlight, SiftColors.surfaceCream],
              stops: const [0.3, 0.5, 0.7],
            ),
          ),
          child: const SizedBox.expand(),
        );
      },
    );
  }
}

/// Item thumbnail: cached network image with shimmer and fade-in, or a
/// platform-coloured gradient with the logo when there is no thumbnail.
class ItemThumbnail extends StatelessWidget {
  const ItemThumbnail({super.key, required this.item});
  final SiftItem item;

  @override
  Widget build(BuildContext context) {
    if (!item.hasThumbnail) return PlatformPlaceholder(platform: item.platform);
    return CachedNetworkImage(
      imageUrl: item.thumbnailUrl!,
      fit: BoxFit.cover,
      fadeInDuration: const Duration(milliseconds: 250),
      placeholder: (_, _) => const Shimmer(),
      errorWidget: (_, _, _) => PlatformPlaceholder(platform: item.platform),
    );
  }
}

class PlatformPlaceholder extends StatelessWidget {
  const PlatformPlaceholder({super.key, required this.platform});
  final SiftPlatform platform;

  @override
  Widget build(BuildContext context) {
    final s = PlatformStyle.of(platform);
    return DecoratedBox(
      key: const ValueKey('thumb-placeholder'),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: s.colors.length == 1 ? [s.colors.first, s.colors.first] : s.colors,
        ),
      ),
      child: Center(child: FaIcon(s.icon, size: 34, color: s.onColor.withValues(alpha: 0.92))),
    );
  }
}

/// The shared content card (Home and Library grid).
class ItemCard extends StatelessWidget {
  const ItemCard({
    super.key,
    required this.item,
    this.categoryName,
    this.onTap,
    this.onLongPress,
    this.forcePortrait,
  });

  final SiftItem item;

  /// Shown as a chip; null hides it.
  final String? categoryName;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;

  /// Overrides the item's own orientation (e.g. a uniform Home row).
  final bool? forcePortrait;

  static double aspectFor(SiftItem item) => item.isPortrait ? 9 / 16 : 16 / 9;

  @override
  Widget build(BuildContext context) {
    final portrait = forcePortrait ?? item.isPortrait;
    return Semantics(
      button: true,
      label: item.displayTitle,
      child: PressScale(
        child: GestureDetector(
          onTap: onTap,
          onLongPress: onLongPress,
          child: GlassPanel(
            padding: EdgeInsets.zero,
            radius: const BorderRadius.all(Radius.circular(SiftRadii.bubble)),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Padding(
                  padding: const EdgeInsets.all(6),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(SiftRadii.bubble - 6),
                    child: AspectRatio(
                      aspectRatio: portrait ? 9 / 16 : 16 / 9,
                      child: Stack(
                        fit: StackFit.expand,
                        children: [
                          ItemThumbnail(item: item),
                          Positioned(
                            left: 8,
                            bottom: 8,
                            child: PlatformBadge(platform: item.platform),
                          ),
                          if (item.status != ItemStatus.ready)
                            Positioned(top: 8, left: 8, child: StatusBadge(status: item.status)),
                        ],
                      ),
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(12, 4, 12, 12),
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
                              style: SiftText.titleSm.copyWith(fontSize: 14, height: 1.3),
                            ),
                          ),
                          if (item.isFavorite)
                            const Padding(
                              padding: EdgeInsets.only(left: 4, top: 1),
                              child: Icon(CupertinoIcons.star_fill,
                                  key: ValueKey('fav-star'), size: 15, color: SiftColors.goldMid),
                            ),
                        ],
                      ),
                      if (item.displayAuthor != null) ...[
                        const SizedBox(height: 2),
                        Text(
                          item.displayAuthor!,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: SiftText.bodySm.copyWith(color: SiftColors.textSecondary),
                        ),
                      ],
                      if (categoryName != null) ...[
                        const SizedBox(height: 8),
                        CategoryChip(label: categoryName!),
                      ],
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// List-view row: thumbnail left, title + summary right.
class ItemListTile extends StatelessWidget {
  const ItemListTile({
    super.key,
    required this.item,
    this.categoryName,
    this.onTap,
    this.onLongPress,
  });

  final SiftItem item;
  final String? categoryName;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;

  @override
  Widget build(BuildContext context) {
    final preview = item.summary ?? item.caption ?? item.url;
    return Semantics(
      button: true,
      label: item.displayTitle,
      child: PressScale(
        child: GestureDetector(
          onTap: onTap,
          onLongPress: onLongPress,
          child: GlassPanel(
            padding: const EdgeInsets.all(8),
            radius: const BorderRadius.all(Radius.circular(SiftRadii.bubble)),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(SiftRadii.badge),
                  child: SizedBox(
                    width: 96,
                    height: 96,
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        ItemThumbnail(item: item),
                        Positioned(left: 6, bottom: 6, child: PlatformBadge(platform: item.platform, size: 20)),
                        if (item.status != ItemStatus.ready)
                          Positioned(top: 6, left: 6, child: StatusBadge(status: item.status, compact: true)),
                      ],
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.only(top: 2, right: 4),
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
                                style: SiftText.titleSm.copyWith(fontSize: 14, height: 1.3),
                              ),
                            ),
                            if (item.isFavorite)
                              const Padding(
                                padding: EdgeInsets.only(left: 4),
                                child: Icon(CupertinoIcons.star_fill, size: 14, color: SiftColors.goldMid),
                              ),
                          ],
                        ),
                        const SizedBox(height: 4),
                        Text(
                          preview,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: SiftText.bodySm.copyWith(color: SiftColors.textSecondary, height: 1.35),
                        ),
                        const SizedBox(height: 8),
                        Row(
                          children: [
                            if (item.displayAuthor != null)
                              Flexible(
                                child: Text(
                                  item.displayAuthor!,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: SiftText.labelMd.copyWith(color: SiftColors.textSecondary),
                                ),
                              ),
                            if (categoryName != null) ...[
                              const SizedBox(width: 8),
                              CategoryChip(label: categoryName!),
                            ],
                          ],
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
    );
  }
}

class CategoryChip extends StatelessWidget {
  const CategoryChip({super.key, required this.label, this.onTap, this.large = false});
  final String label;
  final VoidCallback? onTap;
  final bool large;

  @override
  Widget build(BuildContext context) {
    final chip = Container(
      padding: EdgeInsets.symmetric(horizontal: large ? 12 : 8, vertical: large ? 6 : 3),
      decoration: ShapeDecoration(
        shape: const StadiumBorder(),
        color: SiftColors.goldHighlight.withValues(alpha: 0.7),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Flexible(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: (large ? SiftText.labelLg : SiftText.labelMd.copyWith(fontSize: 11))
                  .copyWith(color: SiftColors.onPrimaryContainer, fontWeight: FontWeight.w600),
            ),
          ),
          if (onTap != null) ...[
            const SizedBox(width: 4),
            const Icon(CupertinoIcons.chevron_down, size: 12, color: SiftColors.onPrimaryContainer),
          ],
        ],
      ),
    );
    return onTap == null ? chip : GestureDetector(onTap: onTap, child: chip);
  }
}
