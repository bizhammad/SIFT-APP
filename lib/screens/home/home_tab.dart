import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../api/models.dart';
import '../../services/auth_service.dart';
import '../../services/notification_service.dart';
import '../../state/providers.dart';
import '../../theme/sift_theme.dart';
import '../../widgets/avatar/sift_avatar.dart';
import '../../widgets/ios.dart';
import '../../widgets/items/item_card.dart';
import '../../widgets/sift_ui.dart';
import '../library/item_detail_screen.dart';
import '../library/save_link_sheet.dart';
import '../library/search_screen.dart';
import 'chat_screen.dart';
import 'notifications_screen.dart';
import 'personalization_screen.dart';

class HomeTab extends ConsumerWidget {
  const HomeTab({super.key, required this.onOpenTab});

  /// Switches the shell to another tab
  /// (0 home, 1 library, 2 ask, 3 notifications, 4 profile).
  final ValueChanged<int> onOpenTab;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final me = ref.watch(meProvider).value;
    final name = me?.firstName ?? AuthService.instance.currentUser?.displayName ?? 'there';
    final recent =
        ref.watch(libraryProvider(ItemFilters.all)).value?.visible.take(8).toList() ??
        const <SiftItem>[];
    return LargeTitlePage(
      title: 'Hi, $name',
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Tooltip(
            message: 'Search',
            child: CupertinoButton(
              padding: const EdgeInsets.all(6),
              minimumSize: const Size(44, 44),
              onPressed: () => SearchScreen.open(context),
              child: const Icon(CupertinoIcons.search, size: 24, color: SiftColors.text),
            ),
          ),
          const NotificationBell(),
          Tooltip(
            message: 'Profile',
            child: GestureDetector(
              key: const ValueKey('home-avatar'),
              onTap: () => onOpenTab(4),
              child: Padding(
                padding: const EdgeInsets.only(left: 4),
                // small avatars stay on their first frame
                child: SiftAvatar(id: me?.avatarId ?? 'fox', size: 34, initial: me?.initial),
              ),
            ),
          ),
        ],
      ),
      bottomPadding: SiftSpace.navClearance + SiftSpace.lg,
      slivers: [
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(
            SiftSpace.margin,
            SiftSpace.xs,
            SiftSpace.margin,
            SiftSpace.lg,
          ),
          sliver: SliverList.list(
            children: [
              Text(
                "Here's what's happening in your Sift.",
                style: SiftText.bodyLg.copyWith(color: SiftColors.textSecondary),
              ),
              const SizedBox(height: SiftSpace.lg),
              // ask bar
              PressScale(
                child: GestureDetector(
                  onTap: () => ChatScreen.openNew(context),
                  child: GlassPanel(
                    padding: const EdgeInsets.fromLTRB(16, 14, 14, 14),
                    radius: const BorderRadius.all(Radius.circular(SiftRadii.pill)),
                    fill: const Color(0xB3FFFFFF),
                    child: Row(
                      children: [
                        const SparkleMark(size: 20),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Text(
                            'Ask Sift anything…',
                            style: SiftText.bodyLg.copyWith(color: SiftColors.textSecondary),
                          ),
                        ),
                        Container(
                          width: 32,
                          height: 32,
                          decoration: const BoxDecoration(
                            shape: BoxShape.circle,
                            gradient: SiftGradients.gold,
                          ),
                          child: const Icon(
                            CupertinoIcons.arrow_up,
                            size: 16,
                            color: SiftColors.text,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              const SizedBox(height: SiftSpace.md),
              if (recent.isNotEmpty)
                _RecentSaves(items: recent, onSeeAll: () => onOpenTab(1))
              else
                GlassPanel(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Text('Your feed', style: SiftText.titleMd),
                          const Spacer(),
                          const StatusChip(status: SiftStatus.pending, label: 'Setting up'),
                        ],
                      ),
                      const SizedBox(height: SiftSpace.xs),
                      Text(
                        'Save a few things you like and Sift will start '
                        'surfacing the best of them here.',
                        style: SiftText.bodyMd.copyWith(color: SiftColors.textSecondary),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ),
        SliverToBoxAdapter(
          child: GroupedSection(
            header: 'Get started',
            children: [
              GroupedTile(
                icon: CupertinoIcons.link,
                title: 'Save a link',
                subtitle: 'Paste a post, video or article',
                onTap: () => showSaveLinkSheet(context),
              ),
              GroupedTile(
                icon: CupertinoIcons.square_arrow_down,
                title: recent.isEmpty ? 'Save your first item' : 'Save from other apps',
                subtitle: 'Share from any app to Sift',
                onTap: () => showSaveHelp(context),
              ),
              GroupedTile(
                icon: CupertinoIcons.sparkles,
                title: 'Personalize Sift',
                subtitle: 'Pick topics and summary style',
                onTap: () => Navigator.of(context).push(
                  CupertinoPageRoute<void>(
                    builder: (_) => const PersonalizationScreen(previous: 'Home'),
                  ),
                ),
              ),
              GroupedTile(
                icon: CupertinoIcons.chat_bubble_2,
                title: 'Try Ask Sift',
                subtitle: 'Questions answered from your saves',
                onTap: () => onOpenTab(2),
              ),
            ],
          ),
        ),
      ],
    );
  }

  static void showSaveHelp(BuildContext context) {
    showModalBottomSheet<void>(
      context: context,
      builder: (context) => Padding(
        padding: const EdgeInsets.fromLTRB(24, 0, 24, 32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Save from any app', style: SiftText.headlineSm),
            const SizedBox(height: SiftSpace.md),
            for (final (i, step) in const [
              'Open a post, video or article in any app.',
              'Tap the Share button.',
              'Choose Sift. It saves and summarises it for you.',
            ].indexed)
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      width: 24,
                      height: 24,
                      alignment: Alignment.center,
                      decoration: const BoxDecoration(
                        shape: BoxShape.circle,
                        gradient: SiftGradients.gold,
                      ),
                      child: Text('${i + 1}', style: SiftText.labelMd),
                    ),
                    const SizedBox(width: 12),
                    Expanded(child: Text(step, style: SiftText.bodyLg)),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// Horizontal row of the latest saves.
class _RecentSaves extends StatelessWidget {
  const _RecentSaves({required this.items, required this.onSeeAll});
  final List<SiftItem> items;
  final VoidCallback onSeeAll;

  @override
  Widget build(BuildContext context) {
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
              onPressed: onSeeAll,
              child: Text('See all', style: SiftText.labelLg.copyWith(color: SiftColors.goldDeep)),
            ),
          ],
        ),
        const SizedBox(height: SiftSpace.xs),
        SizedBox(
          height: 214,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            clipBehavior: Clip.none,
            itemCount: items.length,
            separatorBuilder: (_, _) => const SizedBox(width: 12),
            itemBuilder: (context, i) => SizedBox(
              width: 220,
              child: Align(
                alignment: Alignment.topCenter,
                child: ItemCard(
                  item: items[i],
                  forcePortrait: false,
                  onTap: () => ItemDetailScreen.open(context, items[i]),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// Bell with an unread badge; opens Notifications.
class NotificationBell extends StatelessWidget {
  const NotificationBell({super.key});

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: NotificationService.instance,
      builder: (context, _) {
        final unread = NotificationService.instance.unreadCount;
        return Tooltip(
          message: 'Notifications',
          child: CupertinoButton(
            padding: const EdgeInsets.all(6),
            minimumSize: const Size(44, 44),
            onPressed: () {
              Haptics.selection();
              Navigator.of(
                context,
              ).push(CupertinoPageRoute<void>(builder: (_) => const NotificationsScreen()));
            },
            child: Stack(
              clipBehavior: Clip.none,
              children: [
                const Icon(CupertinoIcons.bell, size: 26, color: SiftColors.text),
                if (unread > 0)
                  Positioned(
                    right: -4,
                    top: -3,
                    child: Container(
                      constraints: const BoxConstraints(minWidth: 18),
                      height: 18,
                      padding: const EdgeInsets.symmetric(horizontal: 5),
                      alignment: Alignment.center,
                      decoration: ShapeDecoration(
                        shape: const StadiumBorder(
                          side: BorderSide(color: SiftColors.canvas, width: 2),
                        ),
                        color: SiftColors.goldDeep,
                      ),
                      child: Text(
                        unread > 9 ? '9+' : '$unread',
                        style: SiftText.labelSm.copyWith(fontSize: 10, color: Colors.white),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        );
      },
    );
  }
}
