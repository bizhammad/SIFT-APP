import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../api/models.dart';
import '../../services/auth_service.dart';
import '../../services/library_repository.dart';
import '../../services/notification_service.dart';
import '../../state/providers.dart';
import '../../theme/sift_theme.dart';
import '../../widgets/api_errors.dart';
import '../../widgets/avatar/sift_avatar.dart';
import '../../widgets/home/ask_prompt_bar.dart';
import '../../widgets/home/home_utilities.dart';
import '../../widgets/home/onboarding_digest_card.dart';
import '../../widgets/home/recent_saves_section.dart';
import '../../widgets/ios.dart';
import '../../widgets/sift_ui.dart';
import '../library/item_actions.dart';
import '../library/item_detail_screen.dart';
import '../library/save_link_sheet.dart';
import '../library/search_screen.dart';
import 'ask_tab.dart';
import 'chat_screen.dart';
import 'notifications_screen.dart';
import 'personalization_screen.dart';

class HomeTab extends ConsumerWidget {
  const HomeTab({super.key, required this.onOpenTab});

  /// Switches the shell to another tab
  /// (0 home, 1 library, 2 alerts, 3 you/profile).
  final ValueChanged<int> onOpenTab;

  Future<void> _onMoreItem(
    BuildContext context,
    WidgetRef ref,
    SiftItem item,
    List<Category> categories,
    BuildContext buttonContext,
  ) async {
    final action = await showItemActions(context, item);
    if (!context.mounted || action == null) return;
    final repo = LibraryRepository.instance;
    try {
      switch (action) {
        case ItemAction.share:
          final box = buttonContext.findRenderObject() as RenderBox?;
          final origin = box == null ? null : box.localToGlobal(Offset.zero) & box.size;
          await shareItem(context, item, origin: origin);
        case ItemAction.move:
          final choice = await pickCategory(
            context,
            categories: categories,
            currentId: item.categoryId,
          );
          if (choice == null || choice.id == item.categoryId) return;
          await repo.moveTo(item.id, choice.id);
          ref.read(categoriesProvider.notifier).refresh();
          if (context.mounted) {
            final name = categories.where((c) => c.id == choice.id).firstOrNull?.name ??
                'Uncategorized';
            showMessage(context, 'Moved to $name');
          }
        case ItemAction.favourite:
          Haptics.light();
          await repo.setFavorite(item.id, !item.isFavorite);
        case ItemAction.open:
          await openOriginal(context, item);
        case ItemAction.delete:
          await _deleteWithUndo(context, ref, item);
      }
    } catch (e) {
      if (context.mounted) showApiError(context, e);
    }
  }

  Future<void> _deleteWithUndo(
    BuildContext context,
    WidgetRef ref,
    SiftItem item,
  ) async {
    final notifier = ref.read(libraryProvider(ItemFilters.all).notifier);
    notifier.hide(item.id);
    Haptics.light();
    final messenger = ScaffoldMessenger.of(context)..hideCurrentSnackBar();
    final controller = messenger.showSnackBar(SnackBar(
      duration: const Duration(seconds: 4),
      content: const Text('Removed from library'),
      action: SnackBarAction(
        label: 'Undo',
        onPressed: () => notifier.unhide(item.id),
      ),
    ));
    final reason = await controller.closed;
    if (reason != SnackBarClosedReason.action) {
      await LibraryRepository.instance.delete(item.id);
      notifier.unhide(item.id);
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final me = ref.watch(meProvider).value;
    final name = me?.firstName ?? AuthService.instance.currentUser?.displayName ?? 'there';
    final libraryAsync = ref.watch(libraryProvider(ItemFilters.all));
    final items = libraryAsync.value?.visible ?? const <SiftItem>[];
    final loading = libraryAsync.isLoading && !libraryAsync.hasValue;
    final categories = ref.watch(categoriesProvider).value ?? const <Category>[];
    final settings = ref.watch(appSettingsProvider);

    return LargeTitlePage(
      title: 'Hi, $name',
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Tooltip(
            message: 'Search saved items',
            child: Semantics(
              button: true,
              label: 'Search saved items',
              child: PressScale(
                child: GestureDetector(
                  key: const ValueKey('home-search'),
                  onTap: () => SearchScreen.open(context),
                  child: Container(
                    width: 36,
                    height: 36,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: const Color(0x99FFFFFF),
                      border: Border.all(color: SiftColors.glassStroke),
                    ),
                    child: const Icon(
                      CupertinoIcons.search,
                      size: 18,
                      color: SiftColors.text,
                    ),
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(width: 8),
          Tooltip(
            message: 'Profile & settings',
            child: GestureDetector(
              key: const ValueKey('home-avatar'),
              onTap: () {
                Haptics.selection();
                onOpenTab(3);
              },
              // small avatars stay on their first frame
              child: SiftAvatar(id: me?.avatarId ?? 'fox', size: 36, initial: me?.initial),
            ),
          ),
        ],
      ),
      bottomPadding: SiftSpace.navClearance + SiftSpace.lg,
      slivers: [
        CupertinoSliverRefreshControl(
          onRefresh: () => LibraryRepository.instance.sync(full: true),
        ),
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
              const SizedBox(height: SiftSpace.md),
              const SmartClipboardBanner(),
              LiveProcessingPill(
                items: items,
                onTap: (active) {
                  if (active.length == 1) {
                    ItemDetailScreen.open(context, active.first);
                  } else {
                    onOpenTab(1);
                  }
                },
              ),
              AskPromptBar(
                onSubmit: (prompt) => ChatScreen.openNew(context, initialPrompt: prompt),
                onOpenHistory: () => AskTab.open(context, previous: 'Home'),
              ),
              const SizedBox(height: SiftSpace.lg),
              if (loading || items.isNotEmpty)
                RecentSavesSection(
                  items: items,
                  categories: categories,
                  readItemIds: settings.readItemIds,
                  loading: loading,
                  onSeeAll: () => onOpenTab(1),
                  onTapItem: (item) => ItemDetailScreen.open(context, item),
                  onMoreItem: (item, btnCtx) =>
                      _onMoreItem(context, ref, item, categories, btnCtx),
                )
              else
                const _EmptyFeedCard(),
              const SizedBox(height: SiftSpace.lg),
              OnboardingOrDigestCard(
                items: items,
                categories: categories,
                dismissed: settings.onboardingDismissed,
                shareHelpOpened: settings.shareHelpOpened,
                onDismiss: () =>
                    ref.read(appSettingsProvider.notifier).dismissOnboarding(),
                onSaveLink: () => showSaveLinkSheet(context),
                onShareHelp: () {
                  ref.read(appSettingsProvider.notifier).markShareHelpOpened();
                  showSaveHelp(context);
                },
                onPersonalize: () => Navigator.of(context).push(
                  CupertinoPageRoute<void>(
                    builder: (_) => const PersonalizationScreen(previous: 'Home'),
                  ),
                ),
                onTryAsk: () => ChatScreen.openNew(context),
                onSummarizeWeek: () => ChatScreen.openNew(
                  context,
                  initialPrompt: "Summarize this week's saves",
                ),
                onOpenItem: (item) => ItemDetailScreen.open(context, item),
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

class _EmptyFeedCard extends StatelessWidget {
  const _EmptyFeedCard();

  @override
  Widget build(BuildContext context) {
    return GlassPanel(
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
            'Save a few things you like and Sift will start surfacing the best of them here.',
            style: SiftText.bodyMd.copyWith(color: SiftColors.textSecondary),
          ),
        ],
      ),
    );
  }
}

/// Bell with a non-clipping unread badge; opens Notifications.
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
              Navigator.of(context).push(
                CupertinoPageRoute<void>(builder: (_) => const NotificationsScreen()),
              );
            },
            child: SizedBox(
              width: 38,
              height: 30,
              child: Stack(
                clipBehavior: Clip.none,
                alignment: Alignment.center,
                children: [
                  const Icon(CupertinoIcons.bell, size: 23, color: SiftColors.text),
                  if (unread > 0)
                    Positioned(
                      right: -2,
                      top: -2,
                      child: Container(
                        constraints: const BoxConstraints(minWidth: 18),
                        height: 17,
                        padding: const EdgeInsets.symmetric(horizontal: 4),
                        alignment: Alignment.center,
                        decoration: const ShapeDecoration(
                          shape: StadiumBorder(
                            side: BorderSide(color: SiftColors.canvas, width: 1.5),
                          ),
                          color: SiftColors.goldDeep,
                        ),
                        child: Text(
                          unread > 9 ? '9+' : '$unread',
                          style: SiftText.labelSm.copyWith(
                            fontSize: 9.5,
                            height: 1,
                            fontWeight: FontWeight.w700,
                            color: Colors.white,
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}
