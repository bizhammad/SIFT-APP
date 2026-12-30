import 'dart:async';

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../api/models.dart';
import '../../screens/auth/auth_widgets.dart';
import '../../state/providers.dart';
import '../../theme/sift_theme.dart';
import '../api_errors.dart';
import '../ios.dart';
import 'sift_avatar.dart';

/// "New avatar unlocked" sheet with "Use it" and "Later".
class UnlockCelebrationSheet extends ConsumerStatefulWidget {
  const UnlockCelebrationSheet({super.key, required this.avatar});
  final AvatarOption avatar;

  static Future<void> show(BuildContext context, AvatarOption avatar) {
    Haptics.medium();
    return showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (_) => UnlockCelebrationSheet(avatar: avatar),
    );
  }

  @override
  ConsumerState<UnlockCelebrationSheet> createState() => _UnlockCelebrationSheetState();
}

class _UnlockCelebrationSheetState extends ConsumerState<UnlockCelebrationSheet> {
  bool _busy = false;

  Future<void> _use() async {
    setState(() => _busy = true);
    final messenger = ScaffoldMessenger.maybeOf(context);
    try {
      await ref.read(meProvider.notifier).setAvatar(widget.avatar.id);
      if (!mounted) return;
      Navigator.of(context).pop();
      messenger?.showSnackBar(SnackBar(content: Text('${widget.avatar.name} is your new avatar.')));
    } catch (e) {
      if (!mounted) return;
      setState(() => _busy = false);
      Navigator.of(context).pop();
      if (messenger != null) showApiError(messenger.context, e);
    }
  }

  @override
  Widget build(BuildContext context) {
    final a = widget.avatar;
    return Container(
      padding: EdgeInsets.fromLTRB(24, 12, 24, 20 + MediaQuery.paddingOf(context).bottom),
      decoration: const BoxDecoration(
        color: SiftColors.surfaceCream,
        borderRadius: BorderRadius.vertical(top: Radius.circular(SiftRadii.sheet)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 36,
            height: 5,
            decoration: const ShapeDecoration(shape: StadiumBorder(), color: SiftColors.outlineVariant),
          ),
          const SizedBox(height: 24),
          Container(
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              boxShadow: [
                BoxShadow(color: SiftColors.glowAmber.withValues(alpha: 0.45), blurRadius: 40),
              ],
            ),
            child: AvatarPop(
              trigger: a.id,
              child: Padding(
                padding: const EdgeInsets.all(8),
                child: SiftAvatar(id: a.id, size: 120, animate: true, imageUrl: a.imageUrl),
              ),
            ),
          ),
          const SizedBox(height: 20),
          Text('NEW AVATAR UNLOCKED', style: SiftText.labelSm.copyWith(color: SiftColors.goldDeep)),
          const SizedBox(height: 6),
          Text('New avatar unlocked: ${a.name}', textAlign: TextAlign.center, style: SiftText.headlineSm),
          const SizedBox(height: 24),
          PrimaryButton(label: 'Use it', radiant: true, arrow: false, loading: _busy, onPressed: _use),
          const SizedBox(height: 4),
          CupertinoButton(
            onPressed: () => Navigator.of(context).pop(),
            child: Text('Later', style: SiftText.labelLg.copyWith(color: SiftColors.textSecondary)),
          ),
        ],
      ),
    );
  }
}

/// Checks for newly unlocked avatars after a save, category or chat action.
///
/// Debounced, and runs at most once per screen visit: create one per
/// screen state and call [trigger] after each action.
class UnlockChecker {
  UnlockChecker({this.delay = const Duration(milliseconds: 900)});
  final Duration delay;

  Timer? _timer;
  bool _done = false;

  void trigger(BuildContext context) {
    if (_done) return;
    _timer?.cancel();
    _timer = Timer(delay, () => _run(context));
  }

  Future<void> _run(BuildContext context) async {
    if (_done || !context.mounted) return;
    _done = true;
    try {
      final container = ProviderScope.containerOf(context, listen: false);
      final sub = container.listen(avatarsProvider, (_, _) {});
      final fresh = await container.read(avatarsProvider.notifier).checkForUnlocks();
      sub.close();
      for (final a in fresh) {
        if (!context.mounted) return;
        await UnlockCelebrationSheet.show(context, a);
      }
    } catch (_) {
      // best effort; never interrupt the user over this
    }
  }

  void dispose() => _timer?.cancel();
}
