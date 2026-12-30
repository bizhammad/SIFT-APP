import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';

import '../../api/models.dart';
import '../../services/chat_service.dart';
import '../../services/preferences_service.dart';
import '../../theme/sift_theme.dart';
import '../ios.dart';
import '../items/item_card.dart';
import '../sift_ui.dart';
import 'recent_saves_section.dart';

/// Shows the state-aware "Get started" onboarding card until dismissed,
/// completed, or the user reaches 3 saves — then smoothly transitions to a
/// dynamic Weekly Digest / Rediscover card.
class OnboardingOrDigestCard extends StatelessWidget {
  const OnboardingOrDigestCard({
    super.key,
    required this.items,
    required this.categories,
    required this.dismissed,
    required this.shareHelpOpened,
    required this.onDismiss,
    required this.onSaveLink,
    required this.onShareHelp,
    required this.onPersonalize,
    required this.onTryAsk,
    required this.onSummarizeWeek,
    required this.onOpenItem,
  });

  final List<SiftItem> items;
  final List<Category> categories;
  final bool dismissed;
  final bool shareHelpOpened;
  final VoidCallback onDismiss;
  final VoidCallback onSaveLink;
  final VoidCallback onShareHelp;
  final VoidCallback onPersonalize;
  final VoidCallback onTryAsk;
  final VoidCallback onSummarizeWeek;
  final ValueChanged<SiftItem> onOpenItem;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([PreferencesService.instance, ChatService.instance]),
      builder: (context, _) {
        final prefs = PreferencesService.instance;
        final chats = ChatService.instance;

        final steps = [
          _ChecklistStep(
            icon: CupertinoIcons.link,
            title: 'Save a link',
            subtitle: 'Paste a post, video or article',
            done: items.isNotEmpty,
            onTap: onSaveLink,
          ),
          _ChecklistStep(
            icon: CupertinoIcons.square_arrow_down,
            title: items.isEmpty ? 'Save your first item' : 'Save from other apps',
            subtitle: 'Share from any app to Sift',
            done: items.length >= 2 || shareHelpOpened,
            onTap: onShareHelp,
          ),
          _ChecklistStep(
            icon: CupertinoIcons.sparkles,
            title: 'Personalize Sift',
            subtitle: 'Pick topics and summary style',
            done: prefs.onboarded || prefs.interests.isNotEmpty,
            onTap: onPersonalize,
          ),
          _ChecklistStep(
            icon: CupertinoIcons.chat_bubble_2,
            title: 'Try Ask Sift',
            subtitle: 'Questions answered from your saves',
            done: chats.recent.isNotEmpty,
            onTap: onTryAsk,
          ),
        ];

        final doneCount = steps.where((s) => s.done).length;
        final showOnboarding =
            !dismissed && doneCount < steps.length && items.length < 3;

        return AnimatedSize(
          duration: const Duration(milliseconds: 300),
          curve: Curves.easeOutCubic,
          alignment: Alignment.topCenter,
          child: AnimatedSwitcher(
            duration: const Duration(milliseconds: 280),
            child: showOnboarding
                ? _GetStartedCard(
                    key: const ValueKey('home-get-started'),
                    steps: steps,
                    doneCount: doneCount,
                    onDismiss: onDismiss,
                  )
                : _WeeklyDigestCard(
                    key: const ValueKey('home-weekly-digest'),
                    items: items,
                    categories: categories,
                    onSummarizeWeek: onSummarizeWeek,
                    onSaveLink: onSaveLink,
                    onOpenItem: onOpenItem,
                  ),
          ),
        );
      },
    );
  }
}

class _ChecklistStep {
  const _ChecklistStep({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.done,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final bool done;
  final VoidCallback onTap;
}

class _GetStartedCard extends StatelessWidget {
  const _GetStartedCard({
    super.key,
    required this.steps,
    required this.doneCount,
    required this.onDismiss,
  });

  final List<_ChecklistStep> steps;
  final int doneCount;
  final VoidCallback onDismiss;

  @override
  Widget build(BuildContext context) {
    final progress = steps.isEmpty ? 0.0 : doneCount / steps.length;
    return GlassPanel(
      padding: EdgeInsets.zero,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 16, 10, 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Text('Get started', style: SiftText.titleMd),
                    const SizedBox(width: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                      decoration: ShapeDecoration(
                        shape: const StadiumBorder(),
                        color: SiftColors.goldHighlight.withValues(alpha: 0.8),
                      ),
                      child: Text(
                        '$doneCount/${steps.length} done',
                        style: SiftText.labelSm.copyWith(
                          fontSize: 10.5,
                          color: SiftColors.onPrimaryContainer,
                        ),
                      ),
                    ),
                    const Spacer(),
                    Tooltip(
                      message: 'Dismiss checklist',
                      child: CupertinoButton(
                        padding: const EdgeInsets.all(6),
                        minimumSize: const Size(32, 32),
                        onPressed: () {
                          Haptics.selection();
                          onDismiss();
                        },
                        child: const Icon(
                          CupertinoIcons.xmark,
                          size: 16,
                          color: SiftColors.textSecondary,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(4),
                    child: Container(
                      height: 5,
                      width: double.infinity,
                      color: SiftColors.hairline,
                      alignment: Alignment.centerLeft,
                      child: AnimatedFractionallySizedBox(
                        duration: const Duration(milliseconds: 350),
                        curve: Curves.easeOutCubic,
                        widthFactor: progress.clamp(0.0, 1.0),
                        child: Container(
                          decoration: const BoxDecoration(gradient: SiftGradients.gold),
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
          const Divider(height: 1, color: SiftColors.hairline),
          for (var i = 0; i < steps.length; i++) ...[
            if (i > 0)
              const Divider(height: 1, indent: 60, color: SiftColors.hairline),
            _ChecklistTile(step: steps[i]),
          ],
        ],
      ),
    );
  }
}

class _ChecklistTile extends StatelessWidget {
  const _ChecklistTile({required this.step});
  final _ChecklistStep step;

  @override
  Widget build(BuildContext context) {
    final done = step.done;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: step.onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
          child: Row(
            children: [
              AnimatedContainer(
                duration: const Duration(milliseconds: 220),
                width: 30,
                height: 30,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: done
                      ? SiftColors.success.withValues(alpha: 0.16)
                      : SiftColors.goldHighlight.withValues(alpha: 0.55),
                ),
                child: Icon(
                  done ? CupertinoIcons.checkmark_alt : step.icon,
                  size: done ? 16 : 15,
                  color: done ? SiftColors.success : SiftColors.onPrimaryContainer,
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      step.title,
                      style: SiftText.titleSm.copyWith(
                        fontSize: 15,
                        color: done ? SiftColors.textSecondary : SiftColors.text,
                        decoration: done ? TextDecoration.lineThrough : null,
                      ),
                    ),
                    Text(
                      done ? 'Completed' : step.subtitle,
                      style: SiftText.bodySm.copyWith(
                        color: done ? SiftColors.success : SiftColors.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
              if (!done)
                const Icon(
                  CupertinoIcons.chevron_right,
                  size: 16,
                  color: SiftColors.outline,
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Replaces the onboarding checklist with a weekly recap and a forgotten
/// older save to revisit.
class _WeeklyDigestCard extends StatelessWidget {
  const _WeeklyDigestCard({
    super.key,
    required this.items,
    required this.categories,
    required this.onSummarizeWeek,
    required this.onSaveLink,
    required this.onOpenItem,
  });

  final List<SiftItem> items;
  final List<Category> categories;
  final VoidCallback onSummarizeWeek;
  final VoidCallback onSaveLink;
  final ValueChanged<SiftItem> onOpenItem;

  @override
  Widget build(BuildContext context) {
    if (items.isEmpty) {
      return GlassPanel(
        child: Row(
          children: [
            Container(
              width: 40,
              height: 40,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: SiftColors.goldHighlight.withValues(alpha: 0.65),
              ),
              child: const SparkleMark(size: 20),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Your weekly digest', style: SiftText.titleSm),
                  const SizedBox(height: 2),
                  Text(
                    'Save links to unlock recaps and rediscover picks.',
                    style: SiftText.bodySm.copyWith(color: SiftColors.textSecondary),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            CupertinoButton(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
              minimumSize: const Size(44, 34),
              color: SiftColors.goldHighlight,
              borderRadius: BorderRadius.circular(SiftRadii.pill),
              onPressed: onSaveLink,
              child: Text(
                'Save',
                style: SiftText.labelMd.copyWith(
                  color: SiftColors.text,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ],
        ),
      );
    }

    final now = DateTime.now();
    final weekAgo = now.subtract(const Duration(days: 7));
    final thisWeek = items.where((i) => i.createdAt.isAfter(weekAgo)).toList();

    final catNames = {for (final c in categories) c.id: c.name};
    final catCounts = <String, int>{};
    for (final i in thisWeek.isEmpty ? items : thisWeek) {
      final label = (i.categoryId == null ? null : catNames[i.categoryId]) ??
          i.platform.label;
      catCounts[label] = (catCounts[label] ?? 0) + 1;
    }
    final topLabel = catCounts.entries.isEmpty
        ? null
        : (catCounts.entries.toList()..sort((a, b) => b.value.compareTo(a.value)))
            .first
            .key;

    // Pick an older save (> 7 days) if available, otherwise the oldest ready/item.
    final olderPool = items.where((i) => i.createdAt.isBefore(weekAgo)).toList();
    final rediscover = olderPool.isNotEmpty
        ? olderPool.firstWhere((i) => i.isFavorite, orElse: () => olderPool.last)
        : (items.length > 3 ? items.last : null);

    return GlassPanel(
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const SparkleMark(size: 18),
              const SizedBox(width: 8),
              Text('Weekly digest', style: SiftText.titleMd),
              const Spacer(),
              PressScale(
                child: GestureDetector(
                  onTap: () {
                    Haptics.selection();
                    onSummarizeWeek();
                  },
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 5),
                    decoration: const ShapeDecoration(
                      shape: StadiumBorder(),
                      gradient: SiftGradients.gold,
                    ),
                    child: Text(
                      'Summarize',
                      style: SiftText.labelMd.copyWith(
                        fontWeight: FontWeight.w700,
                        color: SiftColors.text,
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            thisWeek.isEmpty
                ? 'You have ${items.length} ${items.length == 1 ? 'save' : 'saves'} in your library${topLabel == null ? '.' : ', mostly in $topLabel.'}'
                : '${thisWeek.length} ${thisWeek.length == 1 ? 'link' : 'links'} saved this week${topLabel == null ? '.' : ' · Top focus: $topLabel.'}',
            style: SiftText.bodyMd.copyWith(color: SiftColors.textSecondary),
          ),
          if (rediscover != null) ...[
            const SizedBox(height: 14),
            const Divider(height: 1, color: SiftColors.hairline),
            const SizedBox(height: 12),
            Text(
              'REDISCOVER',
              style: SiftText.labelSm.copyWith(
                color: SiftColors.goldDeep,
                letterSpacing: 0.8,
              ),
            ),
            const SizedBox(height: 8),
            PressScale(
              child: GestureDetector(
                onTap: () => onOpenItem(rediscover),
                child: Row(
                  children: [
                    ClipRRect(
                      borderRadius: BorderRadius.circular(SiftRadii.badge),
                      child: SizedBox(
                        width: 60,
                        height: 60,
                        child: Stack(
                          fit: StackFit.expand,
                          children: [
                            ItemThumbnail(item: rediscover),
                            Positioned(
                              left: 4,
                              bottom: 4,
                              child: PlatformBadge(
                                platform: rediscover.platform,
                                size: 18,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            rediscover.displayTitle,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: SiftText.titleSm.copyWith(fontSize: 14),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            formatItemMetaLine(rediscover, now),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: SiftText.bodySm.copyWith(
                              color: SiftColors.textSecondary,
                            ),
                          ),
                          if (rediscover.summary?.trim().isNotEmpty ?? false) ...[
                            const SizedBox(height: 2),
                            Text(
                              rediscover.summary!.trim(),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: SiftText.bodySm.copyWith(
                                color: SiftColors.textSecondary.withValues(alpha: 0.82),
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                    const SizedBox(width: 6),
                    const Icon(
                      CupertinoIcons.chevron_right,
                      size: 16,
                      color: SiftColors.outline,
                    ),
                  ],
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
