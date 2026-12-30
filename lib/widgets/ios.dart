import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../services/preferences_service.dart';
import '../theme/sift_theme.dart';

/// Light haptics that respect the user's setting.
abstract final class Haptics {
  static void selection() {
    if (PreferencesService.instance.haptics) HapticFeedback.selectionClick();
  }

  static void light() {
    if (PreferencesService.instance.haptics) HapticFeedback.lightImpact();
  }

  static void medium() {
    if (PreferencesService.instance.haptics) HapticFeedback.mediumImpact();
  }
}

/// iOS-style page: collapsing large title over a bouncing scroll view.
class LargeTitlePage extends StatelessWidget {
  const LargeTitlePage({
    super.key,
    required this.title,
    required this.slivers,
    this.trailing,
    this.previousPageTitle,
    this.bottomPadding = SiftSpace.xl,
    this.heroTransition = false,
  });

  final String title;
  final List<Widget> slivers;
  final Widget? trailing;
  final String? previousPageTitle;
  final double bottomPadding;

  /// iOS title fly-between-pages animation; only safe when one large-title
  /// bar is on screen per route.
  final bool heroTransition;

  @override
  Widget build(BuildContext context) {
    return CustomScrollView(
      physics: const BouncingScrollPhysics(parent: AlwaysScrollableScrollPhysics()),
      slivers: [
        CupertinoSliverNavigationBar(
          largeTitle: Text(title),
          trailing: trailing,
          previousPageTitle: previousPageTitle,
          transitionBetweenRoutes: heroTransition,
          backgroundColor: const Color(0xE6F6EEE0),
          border: const Border(bottom: BorderSide(color: SiftColors.hairline, width: 0.5)),
          stretch: true,
        ),
        ...slivers,
        SliverToBoxAdapter(child: SizedBox(height: bottomPadding)),
      ],
    );
  }
}

/// iOS "inset grouped" list section.
class GroupedSection extends StatelessWidget {
  const GroupedSection({
    super.key,
    this.header,
    this.footer,
    required this.children,
  });

  final String? header;
  final String? footer;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(SiftSpace.md, 0, SiftSpace.md, SiftSpace.lg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (header != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
              child: Text(
                header!.toUpperCase(),
                style: SiftText.labelSm.copyWith(color: SiftColors.textSecondary),
              ),
            ),
          DecoratedBox(
            decoration: BoxDecoration(
              color: const Color(0xCCFFFFFF),
              borderRadius: BorderRadius.circular(SiftRadii.field),
              border: Border.all(color: SiftColors.glassStroke),
              boxShadow: SiftShadows.glass,
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(SiftRadii.field),
              child: Column(
                children: [
                  for (var i = 0; i < children.length; i++) ...[
                    if (i > 0)
                      const Padding(
                        padding: EdgeInsets.only(left: 60),
                        child: Divider(height: 0.5, thickness: 0.5),
                      ),
                    children[i],
                  ],
                ],
              ),
            ),
          ),
          if (footer != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
              child: Text(
                footer!,
                style: SiftText.bodySm.copyWith(color: SiftColors.textSecondary),
              ),
            ),
        ],
      ),
    );
  }
}

/// A row in a [GroupedSection]: colored icon square, title, optional
/// subtitle and trailing (chevron by default when tappable).
class GroupedTile extends StatelessWidget {
  const GroupedTile({
    super.key,
    required this.icon,
    required this.title,
    this.subtitle,
    this.iconColor = SiftColors.goldDeep,
    this.trailing,
    this.onTap,
    this.destructive = false,
  });

  final IconData icon;
  final String title;
  final String? subtitle;
  final Color iconColor;
  final Widget? trailing;
  final VoidCallback? onTap;
  final bool destructive;

  @override
  Widget build(BuildContext context) {
    final color = destructive ? SiftColors.error : SiftColors.text;
    return Material(
      type: MaterialType.transparency,
      child: InkWell(
        onTap: onTap == null
            ? null
            : () {
                Haptics.selection();
                onTap!();
              },
        splashFactory: NoSplash.splashFactory,
        highlightColor: SiftColors.hairline,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 52),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
            child: Row(
              children: [
                Container(
                  width: 30,
                  height: 30,
                  decoration: BoxDecoration(
                    color: (destructive ? SiftColors.error : iconColor)
                        .withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Icon(
                    icon,
                    size: 17,
                    color: destructive ? SiftColors.error : iconColor,
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(title, style: SiftText.bodyLg.copyWith(color: color)),
                      if (subtitle != null)
                        Text(
                          subtitle!,
                          style: SiftText.bodySm.copyWith(
                            color: SiftColors.textSecondary,
                          ),
                        ),
                    ],
                  ),
                ),
                if (trailing != null)
                  trailing!
                else if (onTap != null && !destructive)
                  const Icon(CupertinoIcons.chevron_forward,
                      size: 16, color: SiftColors.outline),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Gold iOS switch.
class SiftSwitch extends StatelessWidget {
  const SiftSwitch({super.key, required this.value, required this.onChanged});
  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) => CupertinoSwitch(
        value: value,
        activeTrackColor: SiftColors.goldMid,
        onChanged: (v) {
          Haptics.selection();
          onChanged(v);
        },
      );
}

/// iOS action sheet asking to confirm one action. Returns true if confirmed.
Future<bool> confirmAction(
  BuildContext context, {
  required String title,
  String? message,
  required String action,
  bool destructive = true,
}) async {
  Haptics.medium();
  final ok = await showCupertinoModalPopup<bool>(
    context: context,
    builder: (context) => CupertinoActionSheet(
      title: Text(title),
      message: message == null ? null : Text(message),
      actions: [
        CupertinoActionSheetAction(
          isDestructiveAction: destructive,
          onPressed: () => Navigator.of(context).pop(true),
          child: Text(action),
        ),
      ],
      cancelButton: CupertinoActionSheetAction(
        isDefaultAction: true,
        onPressed: () => Navigator.of(context).pop(false),
        child: const Text('Cancel'),
      ),
    ),
  );
  return ok ?? false;
}

/// Friendly empty state: tinted icon circle, title, message, optional action.
class EmptyState extends StatelessWidget {
  const EmptyState({
    super.key,
    required this.icon,
    required this.title,
    required this.message,
    this.color = SiftColors.goldDeep,
    this.action,
  });

  final IconData icon;
  final String title;
  final String message;
  final Color color;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 40),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 84,
            height: 84,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: color.withValues(alpha: 0.12),
              boxShadow: [
                BoxShadow(color: color.withValues(alpha: 0.18), blurRadius: 32),
              ],
            ),
            child: Icon(icon, size: 38, color: color),
          ),
          const SizedBox(height: SiftSpace.lg),
          Text(title, textAlign: TextAlign.center, style: SiftText.headlineSm),
          const SizedBox(height: SiftSpace.xs),
          Text(
            message,
            textAlign: TextAlign.center,
            style: SiftText.bodyMd.copyWith(color: SiftColors.textSecondary),
          ),
          if (action != null) ...[const SizedBox(height: SiftSpace.lg), action!],
        ],
      ),
    );
  }
}

/// "Just now", "5m ago", "2h ago", "Yesterday", "Mon", "12 Nov".
String relativeTime(DateTime t, [DateTime? now]) {
  now ??= DateTime.now();
  final d = now.difference(t);
  if (d.inMinutes < 1) return 'Just now';
  if (d.inMinutes < 60) return '${d.inMinutes}m ago';
  final today = DateTime(now.year, now.month, now.day);
  final day = DateTime(t.year, t.month, t.day);
  final days = today.difference(day).inDays;
  if (days == 0) return '${d.inHours}h ago';
  if (days == 1) return 'Yesterday';
  if (days < 7) return const ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'][t.weekday - 1];
  const months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
      'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
  return '${t.day} ${months[t.month - 1]}';
}

/// Selectable pill used for topics and setup choices.
class TopicChip extends StatelessWidget {
  const TopicChip({super.key, required this.label, required this.selected, required this.onTap});
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      selected: selected,
      child: GestureDetector(
        onTap: () {
          Haptics.selection();
          onTap();
        },
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          height: 36,
          padding: const EdgeInsets.symmetric(horizontal: 14),
          decoration: ShapeDecoration(
            shape: StadiumBorder(
              side: BorderSide(
                color: selected ? SiftColors.goldMid : SiftColors.glassStroke,
              ),
            ),
            color: selected
                ? SiftColors.goldMid.withValues(alpha: 0.22)
                : const Color(0xCCFFFFFF),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (selected) ...[
                const Icon(CupertinoIcons.checkmark_alt,
                    size: 15, color: SiftColors.goldDeep),
                const SizedBox(width: 4),
              ],
              Text(
                label,
                style: SiftText.labelLg.copyWith(
                  color: selected ? SiftColors.goldDeep : SiftColors.text,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Icons for library [SiftLibrary.icon] keys.
IconData libraryIcon(String key) => switch (key) {
      'tray' => CupertinoIcons.tray_2,
      'food' => CupertinoIcons.flame,
      'fitness' => CupertinoIcons.heart,
      'travel' => CupertinoIcons.airplane,
      'book' => CupertinoIcons.book,
      'sparkles' => CupertinoIcons.sparkles,
      'chip' => CupertinoIcons.device_laptop,
      'briefcase' => CupertinoIcons.briefcase,
      'money' => CupertinoIcons.money_dollar_circle,
      'bag' => CupertinoIcons.bag,
      _ => CupertinoIcons.folder,
    };
