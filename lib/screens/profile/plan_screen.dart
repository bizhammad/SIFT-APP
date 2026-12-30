import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../api/models.dart';
import '../../api/sift_api.dart';
import '../../state/providers.dart';
import '../../theme/sift_theme.dart';
import '../../widgets/avatar/sift_avatar.dart';
import '../../widgets/ios.dart';
import '../../widgets/sift_ui.dart';

/// All plans side by side (GET /plans), current one marked. No purchase in
/// v1: "Contact us to upgrade" opens an email to support.
class PlanScreen extends ConsumerWidget {
  const PlanScreen({super.key});

  static Future<void> open(BuildContext context) => Navigator.of(context).push(
        CupertinoPageRoute<void>(builder: (_) => const PlanScreen()),
      );

  Future<void> _contact(BuildContext context, String? current) async {
    final uri = Uri(
      scheme: 'mailto',
      path: kSupportEmail,
      query: 'subject=${Uri.encodeComponent('Upgrade my SIFT plan')}'
          '&body=${Uri.encodeComponent('Hi, I would like to upgrade from the ${current ?? 'current'} plan.')}',
    );
    final ok = await launchUrl(uri).catchError((_) => false);
    if (!ok && context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Email us at $kSupportEmail to upgrade.')),
      );
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final plans = ref.watch(plansProvider);
    final mine = ref.watch(planProvider).value;
    return Scaffold(
      body: SiftBackdrop(
        child: LargeTitlePage(
          title: 'Plans',
          previousPageTitle: 'Back',
          slivers: [
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(SiftSpace.margin, 0, SiftSpace.margin, SiftSpace.md),
                child: Text(
                  'Daily limits reset at midnight UTC. Your admin assigns plans; '
                  'contact us to change yours.',
                  style: SiftText.bodyMd.copyWith(color: SiftColors.textSecondary),
                ),
              ),
            ),
            plans.when(
              loading: () => const SliverToBoxAdapter(
                child: Padding(padding: EdgeInsets.all(48), child: CupertinoActivityIndicator()),
              ),
              error: (e, _) => SliverToBoxAdapter(
                child: EmptyState(
                  icon: CupertinoIcons.wifi_slash,
                  title: "Couldn't load plans",
                  message: e.toString(),
                  action: CupertinoButton(
                    onPressed: () => ref.invalidate(plansProvider),
                    child: const Text('Try again'),
                  ),
                ),
              ),
              data: (list) => SliverToBoxAdapter(
                child: SizedBox(
                  height: 470,
                  child: ListView.separated(
                    scrollDirection: Axis.horizontal,
                    padding: const EdgeInsets.symmetric(horizontal: SiftSpace.md),
                    itemCount: list.length,
                    separatorBuilder: (_, _) => const SizedBox(width: 12),
                    itemBuilder: (context, i) {
                      final width = (MediaQuery.sizeOf(context).width - SiftSpace.md * 2 - 12) / 2;
                      return SizedBox(
                        width: width.clamp(160, 260),
                        child: _PlanColumn(plan: list[i], current: list[i].id == mine?.plan.id),
                      );
                    },
                  ),
                ),
              ),
            ),
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(SiftSpace.margin, SiftSpace.lg, SiftSpace.margin, 0),
              sliver: SliverToBoxAdapter(
                child: RadiantButton(
                  onPressed: () => _contact(context, mine?.plan.name),
                  child: const Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(CupertinoIcons.envelope, size: 18),
                      SizedBox(width: 8),
                      Text('Contact us to upgrade'),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _PlanColumn extends StatelessWidget {
  const _PlanColumn({required this.plan, required this.current});
  final Plan plan;
  final bool current;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: current
          ? BoxDecoration(
              borderRadius: BorderRadius.circular(SiftRadii.card + 2),
              gradient: SiftGradients.gold,
            )
          : null,
      padding: EdgeInsets.all(current ? 2 : 0),
      child: GlassPanel(
        padding: const EdgeInsets.all(16),
        fill: current ? SiftColors.surfaceCream : SiftColors.glassFill,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(child: Text(plan.name, style: SiftText.headlineSm)),
                if (current)
                  Container(
                    key: const ValueKey('current-plan'),
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                    decoration: const ShapeDecoration(shape: StadiumBorder(), color: SiftColors.text),
                    child: Text('Current',
                        style: SiftText.labelSm.copyWith(color: SiftColors.goldHighlight)),
                  ),
              ],
            ),
            const SizedBox(height: 2),
            Text(plan.priceLabel, style: SiftText.bodyMd.copyWith(color: SiftColors.textSecondary)),
            const SizedBox(height: SiftSpace.md),
            _Limit(icon: CupertinoIcons.square_arrow_down, value: '${plan.dailySaves}', label: 'saves a day'),
            _Limit(icon: CupertinoIcons.chat_bubble_2, value: '${plan.dailyChats}', label: 'assistant messages a day'),
            _Limit(icon: CupertinoIcons.square_grid_2x2, value: '${plan.maxCategories}', label: 'categories'),
            _Limit(icon: CupertinoIcons.pencil_outline, value: '${plan.notesPerItem}', label: 'notes per item'),
            const Spacer(),
            Text('${plan.avatarIds.length} AVATARS',
                style: SiftText.labelSm.copyWith(color: SiftColors.textSecondary)),
            const SizedBox(height: 8),
            Wrap(
              spacing: 4,
              runSpacing: 4,
              children: [for (final id in plan.avatarIds) SiftAvatar(id: id, size: 28)],
            ),
          ],
        ),
      ),
    );
  }
}

class _Limit extends StatelessWidget {
  const _Limit({required this.icon, required this.value, required this.label});
  final IconData icon;
  final String value;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 16, color: SiftColors.goldDeep),
          const SizedBox(width: 8),
          Expanded(
            child: Text.rich(
              TextSpan(children: [
                TextSpan(text: value, style: SiftText.titleSm.copyWith(fontSize: 14)),
                TextSpan(text: ' $label', style: SiftText.bodySm.copyWith(color: SiftColors.textSecondary)),
              ]),
            ),
          ),
        ],
      ),
    );
  }
}
