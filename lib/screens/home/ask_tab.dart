import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';

import '../../services/chat_service.dart';
import '../../services/memory_service.dart';
import '../../theme/sift_theme.dart';
import '../../widgets/api_errors.dart';
import '../../widgets/ask/ask_hero_card.dart';
import '../../widgets/ask/chat_history_section.dart';
import '../../widgets/ios.dart';
import '../../widgets/sift_ui.dart';
import 'chat_screen.dart';
import 'memory_screen.dart';

/// Ask Sift home: start a new chat, see what Sift remembers, or pick up a
/// recent conversation grouped by day.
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

  Future<bool> _deleteChat(BuildContext context, ChatThread thread) async {
    try {
      await ChatService.instance.delete(thread.id);
      return true;
    } catch (e) {
      if (context.mounted) showApiError(context, e);
      return false;
    }
  }

  Future<void> _clearHistory(BuildContext context) async {
    final ok = await confirmAction(
      context,
      title: 'Delete all chats?',
      message: "This can't be undone.",
      action: 'Delete all chats',
    );
    if (!ok) return;
    try {
      await ChatService.instance.deleteAll();
    } catch (e) {
      if (context.mounted) showApiError(context, e);
    }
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
          bottomPadding: previousPageTitle == null
              ? SiftSpace.navClearance +
                  MediaQuery.paddingOf(context).bottom +
                  SiftSpace.lg
              : SiftSpace.xl,
          slivers: [
            CupertinoSliverRefreshControl(
              onRefresh: () async {
                await Future.wait([
                  chats.refresh(),
                  MemoryService.instance.refresh(),
                ]);
              },
            ),
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(
                SiftSpace.margin,
                SiftSpace.xs,
                SiftSpace.margin,
                SiftSpace.lg,
              ),
              sliver: SliverToBoxAdapter(
                child: AskHeroCard(
                  onSubmit: (query) =>
                      ChatScreen.openNew(context, initialPrompt: query),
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
                    trailing: _MemoryCountBadge(count: memories),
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
                child: ChatHistorySection(
                  chats: recent,
                  onDelete: (thread) => _deleteChat(context, thread),
                  onOpen: (thread) => ChatScreen.open(context, thread.id),
                ),
              ),
            if (recent.isNotEmpty)
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.only(top: SiftSpace.xs),
                  child: Center(
                    child: CupertinoButton(
                      key: const ValueKey('ask-clear-history'),
                      onPressed: () => _clearHistory(context),
                      child: Text(
                        'Clear chat history',
                        style: SiftText.labelLg.copyWith(color: SiftColors.error),
                      ),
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

/// Subtle pill showing how many things Sift remembers.
class _MemoryCountBadge extends StatelessWidget {
  const _MemoryCountBadge({required this.count});

  final int count;

  @override
  Widget build(BuildContext context) {
    final label = '$count ${count == 1 ? 'item' : 'items'}';
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
          decoration: ShapeDecoration(
            shape: const StadiumBorder(),
            color: SiftColors.goldMid.withValues(alpha: 0.16),
          ),
          child: Text(
            label,
            key: const ValueKey('memory-count-badge'),
            style: SiftText.labelSm.copyWith(
              fontSize: 10.5,
              color: SiftColors.goldDeep,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
        const SizedBox(width: 5),
        const Icon(
          CupertinoIcons.chevron_forward,
          size: 15,
          color: SiftColors.outline,
        ),
      ],
    );
  }
}
