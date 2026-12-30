import 'dart:async';

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../api/models.dart';
import '../../screens/profile/plan_screen.dart';
import '../../state/providers.dart';
import '../../theme/sift_theme.dart';
import '../ios.dart';
import 'sift_avatar.dart';

/// How an avatar tile looks in the picker.
enum AvatarTileState {
  selected,
  unlocked,
  locked,

  /// Not in the user's plan. Wins over [locked]: the plan is the bigger blocker.
  notInPlan;

  static AvatarTileState of(AvatarOption a, String? selectedId) {
    if (a.id == selectedId) return selected;
    if (!a.inPlan) return notInPlan;
    if (!a.unlocked) return locked;
    return unlocked;
  }
}

/// Grid of avatars (sorted by position) to pick from.
class AvatarPickerSheet extends ConsumerStatefulWidget {
  const AvatarPickerSheet({super.key});

  static Future<void> show(BuildContext context) {
    Haptics.selection();
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => const AvatarPickerSheet(),
    );
  }

  @override
  ConsumerState<AvatarPickerSheet> createState() => _AvatarPickerSheetState();
}

class _AvatarPickerSheetState extends ConsumerState<AvatarPickerSheet> {
  String? _toast;
  Timer? _toastTimer;

  @override
  void dispose() {
    _toastTimer?.cancel();
    super.dispose();
  }

  void _say(String message) {
    _toastTimer?.cancel();
    setState(() => _toast = message);
    _toastTimer = Timer(const Duration(seconds: 3), () {
      if (mounted) setState(() => _toast = null);
    });
  }

  Future<void> _tap(AvatarOption a, AvatarTileState state) async {
    switch (state) {
      case AvatarTileState.selected:
        return;
      case AvatarTileState.locked:
        // no API call: just explain how to unlock it
        Haptics.light();
        _say('${a.name} is locked. ${a.hint ?? 'Keep using SIFT'} to unlock it.');
      case AvatarTileState.notInPlan:
        Haptics.selection();
        await PlanScreen.open(context);
      case AvatarTileState.unlocked:
        Haptics.selection();
        try {
          await ref.read(meProvider.notifier).setAvatar(a.id);
        } on ApiException catch (e) {
          if (!mounted) return;
          if (e.code == 'unknown_avatar') {
            _say("Couldn't use that avatar. The list has been refreshed.");
            ref.read(avatarsProvider.notifier).refresh();
          } else {
            _say(e.message);
          }
        } catch (_) {
          if (mounted) _say('Something went wrong. Please try again.');
        }
    }
  }

  @override
  Widget build(BuildContext context) {
    final avatars = ref.watch(avatarsProvider);
    final me = ref.watch(meProvider).value;
    final bottom = MediaQuery.paddingOf(context).bottom;

    return Container(
      constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * 0.85),
      decoration: const BoxDecoration(
        color: SiftColors.surfaceCream,
        borderRadius: BorderRadius.vertical(top: Radius.circular(SiftRadii.sheet)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const SizedBox(height: 10),
          Container(
            width: 36,
            height: 5,
            decoration: const ShapeDecoration(shape: StadiumBorder(), color: SiftColors.outlineVariant),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 18, 24, 4),
            child: Column(
              children: [
                Text('Choose your avatar', style: SiftText.headlineSm),
                const SizedBox(height: 4),
                Text(
                  'Unlock more as you save, organise and chat.',
                  textAlign: TextAlign.center,
                  style: SiftText.bodyMd.copyWith(color: SiftColors.textSecondary),
                ),
              ],
            ),
          ),
          Flexible(
            child: avatars.when(
              loading: () => const Padding(
                padding: EdgeInsets.all(48),
                child: CupertinoActivityIndicator(),
              ),
              error: (e, _) => Padding(
                padding: const EdgeInsets.all(32),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text("Couldn't load avatars.", style: SiftText.bodyLg),
                    CupertinoButton(
                      onPressed: () => ref.invalidate(avatarsProvider),
                      child: Text('Try again', style: SiftText.labelLg.copyWith(color: SiftColors.goldDeep)),
                    ),
                  ],
                ),
              ),
              data: (list) => AvatarGrid(
                avatars: list,
                selectedId: me?.avatarId,
                initial: me?.initial,
                onTap: _tap,
              ),
            ),
          ),
          AnimatedSize(
            duration: const Duration(milliseconds: 200),
            child: _toast == null
                ? const SizedBox(width: double.infinity)
                : Padding(
                    padding: const EdgeInsets.fromLTRB(20, 4, 20, 0),
                    child: Container(
                      key: const ValueKey('avatar-toast'),
                      width: double.infinity,
                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                      decoration: BoxDecoration(
                        color: SiftColors.inverseSurface,
                        borderRadius: BorderRadius.circular(SiftRadii.field),
                      ),
                      child: Row(
                        children: [
                          const Icon(CupertinoIcons.lock_fill, size: 16, color: SiftColors.goldMid),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              _toast!,
                              style: SiftText.bodyMd.copyWith(color: SiftColors.textInverted),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
          ),
          SizedBox(height: 16 + bottom),
        ],
      ),
    );
  }
}

/// The picker grid on its own (also used by tests).
class AvatarGrid extends StatelessWidget {
  const AvatarGrid({
    super.key,
    required this.avatars,
    required this.selectedId,
    required this.onTap,
    this.initial,
  });

  final List<AvatarOption> avatars;
  final String? selectedId;
  final String? initial;
  final void Function(AvatarOption avatar, AvatarTileState state) onTap;

  @override
  Widget build(BuildContext context) {
    final sorted = [...avatars]..sort((a, b) => a.position.compareTo(b.position));
    return LayoutBuilder(
      builder: (context, c) {
        final columns = c.maxWidth >= 340 ? 4 : 3;
        return GridView.builder(
          shrinkWrap: true,
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: columns,
            mainAxisSpacing: 12,
            crossAxisSpacing: 8,
            childAspectRatio: 0.66,
          ),
          itemCount: sorted.length,
          itemBuilder: (context, i) {
            final a = sorted[i];
            final state = AvatarTileState.of(a, selectedId);
            return AvatarTile(
              key: ValueKey('avatar-${a.id}'),
              avatar: a,
              state: state,
              initial: initial,
              onTap: () => onTap(a, state),
            );
          },
        );
      },
    );
  }
}

class AvatarTile extends StatelessWidget {
  const AvatarTile({
    super.key,
    required this.avatar,
    required this.state,
    required this.onTap,
    this.initial,
  });

  final AvatarOption avatar;
  final AvatarTileState state;
  final VoidCallback onTap;
  final String? initial;

  @override
  Widget build(BuildContext context) {
    final selected = state == AvatarTileState.selected;
    final locked = state == AvatarTileState.locked;
    final pro = state == AvatarTileState.notInPlan;

    final art = SiftAvatar(
      id: avatar.id,
      size: 64,
      animate: selected,
      imageUrl: avatar.imageUrl,
      initial: initial,
      greyscale: locked,
    );

    return Semantics(
      button: true,
      selected: selected,
      label: switch (state) {
        AvatarTileState.selected => '${avatar.name}, selected',
        AvatarTileState.unlocked => avatar.name,
        AvatarTileState.locked => '${avatar.name}, locked. ${avatar.hint ?? ''}',
        AvatarTileState.notInPlan => '${avatar.name}, Pro plan',
      },
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Column(
          children: [
            SizedBox.square(
              dimension: 78,
              child: Stack(
                clipBehavior: Clip.none,
                alignment: Alignment.center,
                children: [
                  AvatarPop(
                    trigger: selected,
                    showRing: selected,
                    ringWidth: 3.5,
                    child: Padding(
                      padding: const EdgeInsets.all(7),
                      child: Opacity(opacity: pro ? 0.45 : 1, child: art),
                    ),
                  ),
                  if (selected)
                    const Positioned(
                      right: 2,
                      bottom: 4,
                      child: _Badge(
                        key: ValueKey('avatar-check'),
                        color: SiftColors.text,
                        child: Icon(CupertinoIcons.checkmark_alt, size: 13, color: SiftColors.goldMid),
                      ),
                    ),
                  if (locked)
                    const Positioned(
                      right: 2,
                      bottom: 4,
                      child: _Badge(
                        key: ValueKey('avatar-lock'),
                        color: SiftColors.textSecondary,
                        child: Icon(CupertinoIcons.lock_fill, size: 11, color: Colors.white),
                      ),
                    ),
                  if (pro)
                    Positioned(
                      top: 0,
                      right: 0,
                      child: Container(
                        key: const ValueKey('avatar-pro'),
                        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                        decoration: const ShapeDecoration(
                          shape: StadiumBorder(),
                          gradient: SiftGradients.gold,
                        ),
                        child: Text('Pro', style: SiftText.labelSm.copyWith(fontSize: 10)),
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 2),
            Text(
              avatar.name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: SiftText.labelLg.copyWith(
                fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                color: (locked || pro) ? SiftColors.textSecondary : SiftColors.text,
              ),
            ),
            if (locked && avatar.hint != null)
              Text(
                avatar.hint!,
                maxLines: 2,
                textAlign: TextAlign.center,
                overflow: TextOverflow.ellipsis,
                style: SiftText.bodySm.copyWith(color: SiftColors.textSecondary, fontSize: 10.5, height: 1.2),
              ),
          ],
        ),
      ),
    );
  }
}

class _Badge extends StatelessWidget {
  const _Badge({super.key, required this.color, required this.child});
  final Color color;
  final Widget child;

  @override
  Widget build(BuildContext context) => Container(
        width: 22,
        height: 22,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: color,
          shape: BoxShape.circle,
          border: Border.all(color: SiftColors.surfaceCream, width: 2),
        ),
        child: child,
      );
}
