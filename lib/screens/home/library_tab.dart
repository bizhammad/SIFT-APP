import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../api/models.dart';
import '../../state/providers.dart';
import '../../theme/sift_theme.dart';
import '../../widgets/api_errors.dart';
import '../../widgets/ios.dart';
import '../../widgets/items/item_card.dart';
import '../library/item_actions.dart';
import '../library/item_detail_screen.dart';
import '../library/manage_categories_screen.dart';
import '../library/save_link_sheet.dart';
import '../library/search_screen.dart';

/// Saved content: category tabs, grid/list of thumbnail cards, filters,
/// cursor paging, pull to refresh, long-press actions.
class LibraryTab extends ConsumerStatefulWidget {
  const LibraryTab({super.key});

  @override
  ConsumerState<LibraryTab> createState() => _LibraryTabState();
}

class _LibraryTabState extends ConsumerState<LibraryTab> {
  /// 'all', 'none' (uncategorized) or a category id.
  String _tab = 'all';
  SiftPlatform? _platform;
  ItemStatus? _status;
  bool _favorites = false;

  ItemFilters get _filters => ItemFilters(
        categoryId: (_tab == 'all' || _tab == 'none') ? null : _tab,
        uncategorized: _tab == 'none',
        platform: _platform,
        status: _status,
        favoritesOnly: _favorites,
      );

  LibraryNotifier get _notifier => ref.read(libraryProvider(_filters).notifier);

  Future<void> _refresh() async {
    await _notifier.refresh();
    refreshAccountData(ref);
  }

  Future<void> _manageCategories() async {
    Haptics.selection();
    await ManageCategoriesScreen.open(context);
    if (!mounted) return;
    ref.invalidate(categoriesProvider);
    ref.invalidate(libraryProvider);
    final cats = await ref.read(categoriesProvider.future).catchError((_) => <Category>[]);
    if (mounted && _tab != 'all' && _tab != 'none' && !cats.any((c) => c.id == _tab)) {
      setState(() => _tab = 'all');
    }
  }

  Future<void> _open(SiftItem item) async {
    await ItemDetailScreen.open(context, item);
  }

  Future<void> _actions(SiftItem item, List<Category> categories) async {
    final action = await showItemActions(context, item);
    if (!mounted || action == null) return;
    try {
      switch (action) {
        case ItemAction.share:
          await shareItem(context, item);
        case ItemAction.move:
          final choice = await pickCategory(context, categories: categories, currentId: item.categoryId);
          if (choice == null || choice.id == item.categoryId) return;
          await _notifier.moveTo(item, choice.id);
          ref.read(categoriesProvider.notifier).refresh();
          if (mounted) {
            final name = categories.where((c) => c.id == choice.id).firstOrNull?.name ?? 'Uncategorized';
            showMessage(context, 'Moved to $name');
          }
        case ItemAction.favourite:
          Haptics.light();
          await _notifier.toggleFavorite(item);
        case ItemAction.open:
          await openOriginal(context, item);
        case ItemAction.delete:
          _delete(item);
      }
    } catch (e) {
      if (mounted) showApiError(context, e);
    }
  }

  /// Hides the card at once; the API call waits out a 4-second undo.
  void _delete(SiftItem item) {
    final notifier = _notifier;
    notifier.hide(item.id);
    Haptics.light();
    final messenger = ScaffoldMessenger.of(context)..hideCurrentSnackBar();
    messenger
        .showSnackBar(SnackBar(
          content: const Text('Item deleted'),
          duration: const Duration(seconds: 4),
          action: SnackBarAction(label: 'Undo', textColor: SiftColors.goldMid, onPressed: () {}),
        ))
        .closed
        .then((reason) async {
      if (reason == SnackBarClosedReason.action) {
        notifier.unhide(item.id);
        return;
      }
      try {
        await notifier.commitDelete(item.id);
        if (mounted) refreshAccountData(ref);
      } catch (e) {
        if (mounted) showApiError(context, e);
      }
    });
  }

  Future<void> _filterSheet() async {
    final result = await showModalBottomSheet<({SiftPlatform? platform, ItemStatus? status, bool favorites})>(
      context: context,
      isScrollControlled: true,
      builder: (_) => _FilterSheet(platform: _platform, status: _status, favorites: _favorites),
    );
    if (result != null && mounted) {
      setState(() {
        _platform = result.platform;
        _status = result.status;
        _favorites = result.favorites;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final filters = _filters;
    final library = ref.watch(libraryProvider(filters));
    final categories = ref.watch(categoriesProvider).value ?? const <Category>[];
    final names = {for (final c in categories) c.id: c.name};
    final view = ref.watch(appSettingsProvider.select((s) => s.libraryView));
    final refined = filters.hasRefinements;

    return LargeTitlePage(
      title: 'Library',
      bottomPadding: SiftSpace.navClearance + SiftSpace.lg,
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          _BarButton(
            tooltip: 'Search',
            icon: CupertinoIcons.search,
            onPressed: () => SearchScreen.open(context),
          ),
          _BarButton(
            tooltip: 'Save a link',
            icon: CupertinoIcons.add,
            onPressed: () => showSaveLinkSheet(context),
          ),
          _BarButton(
            tooltip: view == LibraryView.grid ? 'List view' : 'Grid view',
            icon: view == LibraryView.grid ? CupertinoIcons.list_bullet : CupertinoIcons.square_grid_2x2,
            onPressed: () {
              Haptics.selection();
              ref.read(appSettingsProvider.notifier).setLibraryView(
                    view == LibraryView.grid ? LibraryView.list : LibraryView.grid,
                  );
            },
          ),
          _BarButton(
            tooltip: 'Filter',
            icon: refined
                ? CupertinoIcons.line_horizontal_3_decrease_circle_fill
                : CupertinoIcons.line_horizontal_3_decrease_circle,
            color: refined ? SiftColors.goldDeep : SiftColors.text,
            onPressed: _filterSheet,
          ),
          _BarButton(
            tooltip: 'Manage categories',
            icon: CupertinoIcons.gear,
            onPressed: _manageCategories,
          ),
        ],
      ),
      slivers: [
        CupertinoSliverRefreshControl(onRefresh: _refresh),
        SliverToBoxAdapter(
          child: SizedBox(
            height: 44,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: SiftSpace.md),
              children: [
                _TabChip(label: 'All', selected: _tab == 'all', onTap: () => _select('all')),
                _TabChip(label: 'Uncategorized', selected: _tab == 'none', onTap: () => _select('none')),
                for (final c in categories)
                  _TabChip(
                    label: c.name,
                    count: c.itemCount,
                    selected: _tab == c.id,
                    onTap: () => _select(c.id),
                  ),
              ],
            ),
          ),
        ),
        if (refined)
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(SiftSpace.margin, 10, SiftSpace.sm, 0),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      [
                        if (_platform != null) _platform!.label,
                        if (_status != null) _status!.label,
                        if (_favorites) 'Favourites',
                      ].join(' · '),
                      style: SiftText.labelLg.copyWith(color: SiftColors.textSecondary),
                    ),
                  ),
                  CupertinoButton(
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                    minimumSize: const Size(32, 32),
                    onPressed: () => setState(() {
                      _platform = null;
                      _status = null;
                      _favorites = false;
                    }),
                    child: Text('Clear', style: SiftText.labelLg.copyWith(color: SiftColors.goldDeep)),
                  ),
                ],
              ),
            ),
          ),
        const SliverToBoxAdapter(child: SizedBox(height: SiftSpace.sm)),
        ...library.when(
          skipLoadingOnReload: true,
          loading: () => [
            const SliverToBoxAdapter(
              child: Padding(padding: EdgeInsets.all(48), child: CupertinoActivityIndicator()),
            ),
          ],
          error: (e, _) => [
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.only(top: 40),
                child: EmptyState(
                  icon: CupertinoIcons.exclamationmark_circle,
                  color: SiftColors.error,
                  title: "Couldn't load your library",
                  message: e is ApiException ? e.message : 'Pull down to try again.',
                  action: CupertinoButton(
                    onPressed: () => ref.invalidate(libraryProvider(filters)),
                    child: Text('Try again', style: SiftText.labelLg.copyWith(color: SiftColors.goldDeep)),
                  ),
                ),
              ),
            ),
          ],
          data: (s) {
            final items = s.visible;
            if (items.isEmpty) {
              return [
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.only(top: 40),
                    child: EmptyState(
                      icon: refined ? CupertinoIcons.line_horizontal_3_decrease : CupertinoIcons.tray,
                      title: refined ? 'No matches' : 'Nothing here yet',
                      message: refined
                          ? 'Try removing a filter.'
                          : _tab == 'all'
                              ? 'Share a post, video or article to SIFT and it will show up here.'
                              : 'Saves that fit this category will appear here automatically.',
                      action: refined || _tab != 'all'
                          ? null
                          : CupertinoButton(
                              onPressed: () => showSaveLinkSheet(context),
                              child: Text('Save a link',
                                  style: SiftText.labelLg.copyWith(color: SiftColors.goldDeep)),
                            ),
                    ),
                  ),
                ),
              ];
            }
            void nearEnd(int index) {
              if (s.hasMore && index >= items.length - 6) {
                WidgetsBinding.instance.addPostFrameCallback((_) {
                  if (mounted) _notifier.loadMore();
                });
              }
            }

            String? nameOf(SiftItem i) => _tab == 'all' ? names[i.categoryId] : null;

            return [
              if (view == LibraryView.grid)
                _MasonryGrid(
                  items: items,
                  onBuild: nearEnd,
                  builder: (item) => ItemCard(
                    key: ValueKey('card-${item.id}'),
                    item: item,
                    categoryName: nameOf(item),
                    onTap: () => _open(item),
                    onLongPress: () => _actions(item, categories),
                  ),
                )
              else
                SliverPadding(
                  padding: const EdgeInsets.symmetric(horizontal: SiftSpace.md),
                  sliver: SliverList.separated(
                    itemCount: items.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 10),
                    itemBuilder: (context, i) {
                      nearEnd(i);
                      final item = items[i];
                      return ItemListTile(
                        key: ValueKey('row-${item.id}'),
                        item: item,
                        categoryName: nameOf(item),
                        onTap: () => _open(item),
                        onLongPress: () => _actions(item, categories),
                      );
                    },
                  ),
                ),
              if (s.loadingMore)
                const SliverToBoxAdapter(
                  child: Padding(padding: EdgeInsets.all(20), child: CupertinoActivityIndicator()),
                ),
            ];
          },
        ),
      ],
    );
  }

  void _select(String tab) {
    if (tab == _tab) return;
    Haptics.selection();
    setState(() => _tab = tab);
  }
}

/// Two columns, each card placed in the shorter column. Lazily built.
class _MasonryGrid extends StatelessWidget {
  const _MasonryGrid({required this.items, required this.builder, required this.onBuild});
  final List<SiftItem> items;
  final Widget Function(SiftItem) builder;
  final void Function(int index) onBuild;

  @override
  Widget build(BuildContext context) {
    final columns = [<int>[], <int>[]];
    final heights = [0.0, 0.0];
    for (var i = 0; i < items.length; i++) {
      // card height relative to its width: image + ~text block
      final h = 1 / ItemCard.aspectFor(items[i]) + 0.55;
      final c = heights[0] <= heights[1] ? 0 : 1;
      columns[c].add(i);
      heights[c] += h;
    }
    Widget column(int c) => SliverPadding(
          padding: EdgeInsets.only(left: c == 0 ? 0 : 6, right: c == 0 ? 6 : 0),
          sliver: SliverList.builder(
            itemCount: columns[c].length,
            itemBuilder: (context, j) {
              final index = columns[c][j];
              onBuild(index);
              return Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: builder(items[index]),
              );
            },
          ),
        );
    return SliverPadding(
      padding: const EdgeInsets.symmetric(horizontal: SiftSpace.md),
      sliver: SliverCrossAxisGroup(slivers: [column(0), column(1)]),
    );
  }
}

class _BarButton extends StatelessWidget {
  const _BarButton({required this.tooltip, required this.icon, required this.onPressed, this.color});
  final String tooltip;
  final IconData icon;
  final VoidCallback onPressed;
  final Color? color;

  @override
  Widget build(BuildContext context) => Tooltip(
        message: tooltip,
        child: CupertinoButton(
          padding: const EdgeInsets.all(4),
          minimumSize: const Size(38, 44),
          onPressed: onPressed,
          child: Icon(icon, size: 24, color: color ?? SiftColors.text),
        ),
      );
}

class _TabChip extends StatelessWidget {
  const _TabChip({required this.label, required this.selected, required this.onTap, this.count});
  final String label;
  final bool selected;
  final VoidCallback onTap;
  final int? count;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(right: 8),
      child: Semantics(
        button: true,
        selected: selected,
        label: label,
        child: GestureDetector(
          key: ValueKey('tab-$label'),
          onTap: onTap,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 180),
            padding: const EdgeInsets.symmetric(horizontal: 14),
            decoration: ShapeDecoration(
              shape: StadiumBorder(
                side: BorderSide(color: selected ? SiftColors.text : SiftColors.glassStroke),
              ),
              color: selected ? SiftColors.text : const Color(0xB3FFFFFF),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  label,
                  style: SiftText.labelLg.copyWith(
                    color: selected ? SiftColors.textInverted : SiftColors.text,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                if (count != null) ...[
                  const SizedBox(width: 6),
                  Text(
                    '$count',
                    style: SiftText.labelMd.copyWith(
                      color: selected ? SiftColors.goldMid : SiftColors.textSecondary,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _FilterSheet extends StatefulWidget {
  const _FilterSheet({required this.platform, required this.status, required this.favorites});
  final SiftPlatform? platform;
  final ItemStatus? status;
  final bool favorites;

  @override
  State<_FilterSheet> createState() => _FilterSheetState();
}

class _FilterSheetState extends State<_FilterSheet> {
  late SiftPlatform? _platform = widget.platform;
  late ItemStatus? _status = widget.status;
  late bool _favorites = widget.favorites;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.fromLTRB(24, 0, 24, 24 + MediaQuery.paddingOf(context).bottom),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text('Filter', style: SiftText.headlineSm),
              const Spacer(),
              CupertinoButton(
                padding: EdgeInsets.zero,
                minimumSize: const Size(44, 32),
                onPressed: () => setState(() {
                  _platform = null;
                  _status = null;
                  _favorites = false;
                }),
                child: Text('Reset', style: SiftText.labelLg.copyWith(color: SiftColors.goldDeep)),
              ),
            ],
          ),
          const SizedBox(height: SiftSpace.sm),
          Text('PLATFORM', style: SiftText.labelSm.copyWith(color: SiftColors.textSecondary)),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final p in SiftPlatform.values)
                TopicChip(
                  label: p.label,
                  selected: _platform == p,
                  onTap: () => setState(() => _platform = _platform == p ? null : p),
                ),
            ],
          ),
          const SizedBox(height: SiftSpace.md),
          Text('STATUS', style: SiftText.labelSm.copyWith(color: SiftColors.textSecondary)),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final s in ItemStatus.values)
                TopicChip(
                  label: s.label,
                  selected: _status == s,
                  onTap: () => setState(() => _status = _status == s ? null : s),
                ),
            ],
          ),
          const SizedBox(height: SiftSpace.md),
          Row(
            children: [
              const Icon(CupertinoIcons.star_fill, size: 18, color: SiftColors.goldMid),
              const SizedBox(width: 10),
              Expanded(child: Text('Favourites only', style: SiftText.bodyLg)),
              SiftSwitch(value: _favorites, onChanged: (v) => setState(() => _favorites = v)),
            ],
          ),
          const SizedBox(height: SiftSpace.lg),
          SizedBox(
            width: double.infinity,
            child: FilledButton(
              onPressed: () => Navigator.of(context)
                  .pop((platform: _platform, status: _status, favorites: _favorites)),
              child: const Text('Show results'),
            ),
          ),
        ],
      ),
    );
  }
}

