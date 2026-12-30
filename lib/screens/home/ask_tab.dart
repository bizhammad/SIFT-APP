import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';

import '../../services/chat_service.dart';
import '../../services/memory_service.dart';
import '../../theme/sift_theme.dart';
import '../../widgets/api_errors.dart';
import '../../widgets/ios.dart';
import '../../widgets/sift_ui.dart';
import 'chat_screen.dart';
import 'memory_screen.dart';

/// Ask Sift home: start a new chat or pick up a recent one.
class AskTab extends StatelessWidget {
  const AskTab({super.key, this.previousPageTitle});

  /// When pushed from another screen (e.g. Home), shows a back button.
  final String? previousPageTitle;

  static Future<void> open(BuildContext context, {String previous = 'Home'}) {
    Haptics.selection();
    return Navigator.of(context).push(
      CupertinoPageRoute<void>(
        builder: (_) => AskTab(previousPageTitle: previous),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final chats = ChatService.instance;
    final page = ListenableBuilder(
      listenable: Listenable.merge([chats, MemoryService.instance]),
      builder: (context, _) {
        final memories = MemoryService.instance.items.length;
        final recent = chats.recent;
        return LargeTitlePage(
          title: 'Ask Sift',
          previousPageTitle: previousPageTitle,
          bottomPadding:
              previousPageTitle == null ? SiftSpace.navClearance + SiftSpace.lg : SiftSpace.xl,
          trailing: Tooltip(
            message: 'New chat',
            child: CupertinoButton(
              padding: const EdgeInsets.all(6),
              minimumSize: const Size(44, 44),
              onPressed: () => ChatScreen.openNew(context),
              child: const Icon(CupertinoIcons.square_pencil,
                  size: 24, color: SiftColors.text),
            ),
          ),
          slivers: [
            CupertinoSliverRefreshControl(onRefresh: () async {
              await Future.wait([chats.refresh(), MemoryService.instance.refresh()]);
            }),
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(
                  SiftSpace.margin, SiftSpace.xs, SiftSpace.margin, SiftSpace.lg),
              sliver: SliverToBoxAdapter(
                child: GlassPanel(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          const SparkleMark(size: 26),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              'Ask about anything you save',
                              style: SiftText.titleMd,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: SiftSpace.xs),
                      Text(
                        'Get quick answers, key points and reminders from your '
                        'library, in plain language.',
                        style: SiftText.bodyMd.copyWith(color: SiftColors.textSecondary),
                      ),
                      const SizedBox(height: SiftSpace.md),
                      RadiantButton(
                        onPressed: () => ChatScreen.openNew(context),
                        child: const Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(CupertinoIcons.add, size: 18),
                            SizedBox(width: 8),
                            Text('New chat'),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            SliverToBoxAdapter(
              child: GroupedSection(
                children: [
                  GroupedTile(
                    icon: CupertinoIcons.lightbulb,
                    title: 'Memory',
                    subtitle: memories == 0
                        ? 'What Sift remembers about you'
                        : 'Sift remembers $memories ${memories == 1 ? 'thing' : 'things'} about you',
                    onTap: () => MemoryScreen.open(context),
                  ),
                ],
              ),
            ),
            if (recent.isEmpty)
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.only(top: SiftSpace.lg),
                  child: EmptyState(
                    icon: CupertinoIcons.chat_bubble_2,
                    title: 'No chats yet',
                    message: 'Your conversations with Sift will show up here '
                        'so you can pick them up any time.',
                  ),
                ),
              )
            else
              SliverToBoxAdapter(
                child: GroupedSection(
                  header: 'Recent chats',
                  footer: 'Swipe left on a chat to delete it.',
                  children: [
                    for (final t in recent)
                      Dismissible(
                        key: ValueKey(t.id),
                        direction: DismissDirection.endToStart,
                        background: Container(
                          color: SiftColors.error,
                          alignment: Alignment.centerRight,
                          padding: const EdgeInsets.only(right: 20),
                          child: const Icon(CupertinoIcons.delete,
                              color: Colors.white),
                        ),
                        confirmDismiss: (_) async {
                          Haptics.light();
                          try {
                            await chats.delete(t.id);
                            return true;
                          } catch (e) {
                            if (context.mounted) showApiError(context, e);
                            return false;
                          }
                        },
                        child: _ChatRow(thread: t),
                      ),
                  ],
                ),
              ),
            if (recent.isNotEmpty)
              SliverToBoxAdapter(
                child: Center(
                  child: CupertinoButton(
                    onPressed: () async {
                      final ok = await confirmAction(
                        context,
                        title: 'Delete all chats?',
                        message: "This can't be undone.",
                        action: 'Delete all chats',
                      );
                      if (!ok) return;
                      try {
                        await chats.deleteAll();
                      } catch (e) {
                        if (context.mounted) showApiError(context, e);
                      }
                    },
                    child: Text(
                      'Clear chat history',
                      style: SiftText.labelLg.copyWith(color: SiftColors.error),
                    ),
                  ),
                ),
              ),
          ],
        );
      },
    );
    if (previousPageTitle == null) return page;
    return Scaffold(body: SiftBackdrop(child: page));
  }
}

class _ChatRow extends StatelessWidget {
  const _ChatRow({required this.thread});
  final ChatThread thread;

  @override
  Widget build(BuildContext context) {
    return Material(
      type: MaterialType.transparency,
      child: InkWell(
        splashFactory: NoSplash.splashFactory,
        highlightColor: SiftColors.hairline,
        onTap: () {
          Haptics.selection();
          ChatScreen.open(context, thread.id);
        },
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          child: Row(
            children: [
              Container(
                width: 30,
                height: 30,
                decoration: BoxDecoration(
                  color: SiftColors.goldMid.withValues(alpha: 0.16),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: const Icon(CupertinoIcons.chat_bubble_text,
                    size: 16, color: SiftColors.goldDeep),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            thread.title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: SiftText.titleSm,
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
                    const SizedBox(height: 2),
                    Text(
                      thread.preview,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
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
}
