import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';

import '../../services/preferences_service.dart';
import '../../theme/sift_theme.dart';
import '../../widgets/ios.dart';

class PersonalizationScreen extends StatelessWidget {
  const PersonalizationScreen({super.key, this.previous = 'Profile'});

  final String previous;

  @override
  Widget build(BuildContext context) {
    final prefs = PreferencesService.instance;
    return Scaffold(
      body: ColoredBox(
        color: SiftColors.canvas,
        child: ListenableBuilder(
          listenable: prefs,
          builder: (context, _) => LargeTitlePage(
            title: 'Personalization',
            previousPageTitle: previous,
            slivers: [
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(32, 4, 32, 8),
                  child: Text(
                    'TOPICS YOU CARE ABOUT',
                    style: SiftText.labelSm.copyWith(color: SiftColors.textSecondary),
                  ),
                ),
              ),
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(SiftSpace.md, 0, SiftSpace.md, 8),
                sliver: SliverToBoxAdapter(
                  child: Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final topic in PreferencesService.allInterests)
                        TopicChip(
                          label: topic,
                          selected: prefs.interests.contains(topic),
                          onTap: () => prefs.update((p) {
                            p.interests.contains(topic)
                                ? p.interests.remove(topic)
                                : p.interests.add(topic);
                          }),
                        ),
                    ],
                  ),
                ),
              ),
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(32, 0, 32, SiftSpace.lg),
                  child: Text(
                    'Sift uses these to suggest and order what you see.',
                    style: SiftText.bodySm.copyWith(color: SiftColors.textSecondary),
                  ),
                ),
              ),
              SliverToBoxAdapter(
                child: GroupedSection(
                  header: 'Summaries',
                  footer: switch (prefs.summaryLength) {
                    SummaryLength.brief => 'A sentence or two with the main point.',
                    SummaryLength.balanced => 'A short paragraph plus the key points.',
                    SummaryLength.detailed => 'Every key point, with quotes and timestamps.',
                  },
                  children: [
                    Padding(
                      padding: const EdgeInsets.all(12),
                      child: SizedBox(
                        width: double.infinity,
                        child: CupertinoSlidingSegmentedControl<SummaryLength>(
                          groupValue: prefs.summaryLength,
                          thumbColor: SiftColors.surfaceCream,
                          backgroundColor: SiftColors.hairline,
                          children: {
                            for (final s in SummaryLength.values)
                              s: Padding(
                                padding: const EdgeInsets.symmetric(vertical: 6),
                                child: Text(s.label, style: SiftText.labelLg),
                              ),
                          },
                          onValueChanged: (v) {
                            if (v == null) return;
                            Haptics.selection();
                            prefs.update((p) => p.summaryLength = v);
                          },
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              SliverToBoxAdapter(
                child: GroupedSection(
                  header: 'Notifications',
                  children: [
                    GroupedTile(
                      icon: CupertinoIcons.doc_text,
                      iconColor: SiftColors.success,
                      title: 'Summary ready',
                      subtitle: 'When a new save has been summarised',
                      trailing: SiftSwitch(
                        value: prefs.notifySummaries,
                        onChanged: (v) => prefs.update((p) => p.notifySummaries = v),
                      ),
                    ),
                    GroupedTile(
                      icon: CupertinoIcons.calendar,
                      title: 'Weekly digest',
                      subtitle: 'Your best saves of the week, on Sunday',
                      trailing: SiftSwitch(
                        value: prefs.notifyDigest,
                        onChanged: (v) => prefs.update((p) => p.notifyDigest = v),
                      ),
                    ),
                    GroupedTile(
                      icon: CupertinoIcons.lightbulb,
                      iconColor: SiftColors.pending,
                      title: 'Tips & updates',
                      subtitle: 'Occasional tips and new features',
                      trailing: SiftSwitch(
                        value: prefs.notifyTips,
                        onChanged: (v) => prefs.update((p) => p.notifyTips = v),
                      ),
                    ),
                  ],
                ),
              ),
              SliverToBoxAdapter(
                child: GroupedSection(
                  header: 'Experience',
                  children: [
                    GroupedTile(
                      icon: CupertinoIcons.hand_point_right,
                      title: 'Haptic feedback',
                      subtitle: 'Gentle taps when you interact',
                      trailing: SiftSwitch(
                        value: prefs.haptics,
                        onChanged: (v) => prefs.update((p) => p.haptics = v),
                      ),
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
