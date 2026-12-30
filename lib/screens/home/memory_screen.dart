import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';

import '../../services/connectivity_service.dart';
import '../../services/memory_service.dart';
import '../../theme/sift_theme.dart';
import '../../widgets/api_errors.dart';
import '../../widgets/ios.dart';
import '../../widgets/sift_ui.dart';
import '../library/item_detail_screen.dart' show textSheet;

/// "What Sift remembers": long-term facts the assistant uses in every chat.
class MemoryScreen extends StatefulWidget {
  const MemoryScreen({super.key});

  static Future<void> open(BuildContext context) {
    Haptics.selection();
    return Navigator.of(context).push(CupertinoPageRoute<void>(builder: (_) => const MemoryScreen()));
  }

  @override
  State<MemoryScreen> createState() => _MemoryScreenState();
}

class _MemoryScreenState extends State<MemoryScreen> {
  final _memory = MemoryService.instance;

  @override
  void initState() {
    super.initState();
    _memory.refresh();
  }

  Future<void> _run(Future<void> Function() action) async {
    try {
      await action();
    } catch (e) {
      if (mounted) showApiError(context, e);
    }
  }

  Future<void> _add() async {
    final text = await textSheet(
      context,
      title: 'Teach Sift something',
      hint: 'e.g. I am vegetarian, or I am learning Spanish',
      action: 'Remember',
    );
    if (text != null) await _run(() => _memory.add(text));
  }

  Future<void> _clear() async {
    final ok = await confirmAction(
      context,
      title: "Clear Sift's memory?",
      message: 'Sift will forget everything it learned about you. Your chats and saves stay.',
      action: 'Clear memory',
    );
    if (ok) await _run(_memory.clear);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SiftBackdrop(
        child: ListenableBuilder(
          listenable: Listenable.merge([_memory, ConnectivityService.instance]),
          builder: (context, _) {
            final items = _memory.items;
            final offline = ConnectivityService.instance.offline;
            return LargeTitlePage(
              title: 'Memory',
              previousPageTitle: 'Ask Sift',
              trailing: Tooltip(
                message: 'Add a memory',
                child: CupertinoButton(
                  padding: const EdgeInsets.all(6),
                  minimumSize: const Size(44, 44),
                  onPressed: offline ? null : _add,
                  child: const Icon(CupertinoIcons.add_circled, size: 26, color: SiftColors.text),
                ),
              ),
              slivers: [
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(SiftSpace.margin, SiftSpace.xs, SiftSpace.margin, SiftSpace.md),
                  sliver: SliverToBoxAdapter(
                    child: GlassPanel(
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const SparkleMark(size: 22),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Text(
                              'Sift remembers what you tell it in every chat. It also keeps lasting things '
                              'you mention, like preferences, so later answers fit you. Say "remember that…" '
                              'or "forget that…" in a chat, or manage them here.',
                              style: SiftText.bodyMd.copyWith(color: SiftColors.textSecondary),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                if (items.isEmpty)
                  SliverToBoxAdapter(
                    child: Padding(
                      padding: const EdgeInsets.only(top: SiftSpace.lg),
                      child: _memory.loading
                          ? const Center(child: CupertinoActivityIndicator())
                          : const EmptyState(
                              icon: CupertinoIcons.lightbulb,
                              title: 'Nothing yet',
                              message: 'Tell Sift about yourself in a chat and it will remember.',
                            ),
                    ),
                  )
                else ...[
                  SliverToBoxAdapter(
                    child: GroupedSection(
                      header: 'What Sift knows about you',
                      footer: offline ? 'Connect to make changes.' : 'Swipe left to forget one.',
                      children: [
                        for (final m in items)
                          Dismissible(
                            key: ValueKey(m.id),
                            direction: offline ? DismissDirection.none : DismissDirection.endToStart,
                            background: Container(
                              color: SiftColors.error,
                              alignment: Alignment.centerRight,
                              padding: const EdgeInsets.only(right: 20),
                              child: const Icon(CupertinoIcons.delete, color: Colors.white),
                            ),
                            onDismissed: (_) => _run(() => _memory.delete(m.id)),
                            child: Padding(
                              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                              child: Row(
                                children: [
                                  Icon(
                                    m.fromUser ? CupertinoIcons.person : CupertinoIcons.sparkles,
                                    size: 18,
                                    color: SiftColors.goldDeep,
                                  ),
                                  const SizedBox(width: 12),
                                  Expanded(child: Text(m.content, style: SiftText.bodyLg)),
                                  const SizedBox(width: 8),
                                  Text(
                                    relativeTime(m.createdAt),
                                    style: SiftText.bodySm.copyWith(color: SiftColors.textSecondary),
                                  ),
                                ],
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                  SliverToBoxAdapter(
                    child: Center(
                      child: CupertinoButton(
                        onPressed: offline ? null : _clear,
                        child: Text('Clear memory', style: SiftText.labelLg.copyWith(color: SiftColors.error)),
                      ),
                    ),
                  ),
                ],
              ],
            );
          },
        ),
      ),
    );
  }
}
