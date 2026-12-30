import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';

import '../../services/library_repository.dart';
import '../../services/notification_service.dart';
import '../library/item_detail_screen.dart';
import '../../theme/sift_theme.dart';
import '../../widgets/ios.dart';
import '../../widgets/sift_ui.dart';

class NotificationsScreen extends StatelessWidget {
  const NotificationsScreen({super.key, this.previous = 'Home', this.asTab = false});

  final String previous;

  /// Shown as a bottom-nav tab: no back button, room for the nav bar.
  final bool asTab;

  @override
  Widget build(BuildContext context) {
    final service = NotificationService.instance;
    final page = ListenableBuilder(
          listenable: service,
          builder: (context, _) {
            final items = service.items;
            return LargeTitlePage(
              title: 'Notifications',
              previousPageTitle: asTab ? null : previous,
              bottomPadding: asTab ? SiftSpace.navClearance + SiftSpace.lg : SiftSpace.xl,
              trailing: items.isEmpty
                  ? null
                  : CupertinoButton(
                      padding: EdgeInsets.zero,
                      onPressed: () async {
                        final ok = await confirmAction(
                          context,
                          title: 'Clear all notifications?',
                          action: 'Clear all',
                        );
                        if (ok) {
                          Haptics.light();
                          service.clearAll();
                        }
                      },
                      child: Text(
                        'Clear all',
                        style: SiftText.bodyLg.copyWith(color: SiftColors.goldDeep),
                      ),
                    ),
              slivers: [
                if (items.isEmpty)
                  const SliverFillRemaining(
                    hasScrollBody: false,
                    child: Center(
                      child: Padding(
                        padding: EdgeInsets.only(bottom: 80),
                        child: EmptyState(
                          icon: CupertinoIcons.checkmark_alt,
                          color: SiftColors.success,
                          title: "You're all caught up",
                          message: "Nothing new right now. We'll let you know "
                              'when something needs your attention.',
                        ),
                      ),
                    ),
                  )
                else ...[
                  if (service.unreadCount > 0)
                    SliverToBoxAdapter(
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(20, 0, 12, 4),
                        child: Row(
                          children: [
                            Text(
                              '${service.unreadCount} unread',
                              style: SiftText.labelLg.copyWith(
                                color: SiftColors.textSecondary,
                              ),
                            ),
                            const Spacer(),
                            CupertinoButton(
                              padding: const EdgeInsets.symmetric(horizontal: 8),
                              onPressed: () {
                                Haptics.selection();
                                service.markAllRead();
                              },
                              child: Text(
                                'Mark all as read',
                                style: SiftText.labelLg.copyWith(
                                  color: SiftColors.goldDeep,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  SliverPadding(
                    padding: const EdgeInsets.symmetric(horizontal: SiftSpace.md),
                    sliver: SliverList.separated(
                      itemCount: items.length,
                      separatorBuilder: (_, _) => const SizedBox(height: 10),
                      itemBuilder: (context, i) => _NotificationCard(item: items[i]),
                    ),
                  ),
                  SliverToBoxAdapter(
                    child: Padding(
                      padding: const EdgeInsets.only(top: 14),
                      child: Text(
                        'Swipe a notification to dismiss it.',
                        textAlign: TextAlign.center,
                        style: SiftText.bodySm.copyWith(color: SiftColors.textSecondary),
                      ),
                    ),
                  ),
                ],
              ],
            );
          },
        );
    if (asTab) return page;
    return Scaffold(body: SiftBackdrop(child: page));
  }
}

class _NotificationCard extends StatelessWidget {
  const _NotificationCard({required this.item});
  final SiftNotification item;

  @override
  Widget build(BuildContext context) {
    final service = NotificationService.instance;
    final (icon, color) = switch (item.kind) {
      NotificationKind.welcome => (CupertinoIcons.sparkles, SiftColors.goldDeep),
      NotificationKind.tip => (CupertinoIcons.lightbulb, SiftColors.pending),
      NotificationKind.summary => (CupertinoIcons.doc_text, SiftColors.success),
      NotificationKind.security => (CupertinoIcons.lock_shield, SiftColors.error),
    };
    return Dismissible(
      key: ValueKey(item.id),
      background: _swipeBg(Alignment.centerLeft),
      secondaryBackground: _swipeBg(Alignment.centerRight),
      onDismissed: (_) {
        Haptics.light();
        service.dismiss(item.id);
        ScaffoldMessenger.of(context)
          ..hideCurrentSnackBar()
          ..showSnackBar(SnackBar(
            content: const Text('Notification dismissed'),
            action: SnackBarAction(
              label: 'Undo',
              textColor: SiftColors.goldMid,
              onPressed: () => service.restore(item),
            ),
          ));
      },
      child: GestureDetector(
        onTap: () {
          if (!item.read) {
            Haptics.selection();
            service.markRead(item.id);
          }
          // "Summary ready" opens the save it is about
          final saved = item.itemId == null ? null : LibraryRepository.instance.byId(item.itemId!);
          if (saved != null) ItemDetailScreen.open(context, saved);
        },
        child: GlassPanel(
          padding: const EdgeInsets.all(16),
          radius: const BorderRadius.all(Radius.circular(SiftRadii.bubble)),
          fill: item.read ? const Color(0x80FFFFFF) : const Color(0xD9FFFFFF),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(icon, size: 18, color: color),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            item.title,
                            style: SiftText.titleSm.copyWith(
                              fontWeight: item.read ? FontWeight.w500 : FontWeight.w600,
                            ),
                          ),
                        ),
                        Text(
                          relativeTime(item.createdAt),
                          style: SiftText.bodySm.copyWith(
                            color: SiftColors.textSecondary,
                          ),
                        ),
                        if (!item.read) ...[
                          const SizedBox(width: 8),
                          Container(
                            width: 8,
                            height: 8,
                            decoration: const BoxDecoration(
                              shape: BoxShape.circle,
                              gradient: SiftGradients.gold,
                            ),
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(
                      item.body,
                      style: SiftText.bodyMd.copyWith(color: SiftColors.textSecondary),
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

  static Widget _swipeBg(Alignment a) => Container(
        alignment: a,
        padding: const EdgeInsets.symmetric(horizontal: 24),
        decoration: BoxDecoration(
          color: SiftColors.text.withValues(alpha: 0.08),
          borderRadius: BorderRadius.circular(SiftRadii.bubble),
        ),
        child: const Icon(CupertinoIcons.xmark, color: SiftColors.textSecondary),
      );
}
