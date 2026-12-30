import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';

import '../../services/session.dart';
import '../../services/library_service.dart';
import '../../services/preferences_service.dart';
import '../../theme/sift_theme.dart';
import '../../widgets/ios.dart';
import '../auth/auth_widgets.dart';
import '../home_screen.dart';

enum _Step { types, topics, libraries }

/// Runs once after sign-up: what you save, what you're into, then starter
/// libraries picked from those answers.
class SetupFlow extends StatefulWidget {
  const SetupFlow({super.key});

  static void replaceStack(BuildContext context) {
    Navigator.of(context).pushAndRemoveUntil(
      PageRouteBuilder<void>(
        transitionDuration: const Duration(milliseconds: 450),
        pageBuilder: (_, _, _) => const SetupFlow(),
        transitionsBuilder: (_, a, _, child) => FadeTransition(opacity: a, child: child),
      ),
      (_) => false,
    );
  }

  @override
  State<SetupFlow> createState() => _SetupFlowState();
}

class _SetupFlowState extends State<SetupFlow> {
  _Step _step = _Step.types;
  bool _forward = true;
  bool _saving = false;
  final _types = <String>{};
  final _topics = <String>{};
  final _picked = <String>{};
  List<LibraryTemplate> _suggestions = const [];
  late final Future<void> _ready = _load();

  Future<void> _load() => Session.start();

  void _goTo(_Step s) {
    if (s == _Step.libraries) {
      _suggestions = LibraryService.suggestionsFor(_topics, _types);
      _picked
        ..clear()
        ..addAll(_suggestions.map((t) => t.name));
    }
    setState(() {
      _forward = s.index > _step.index;
      _step = s;
    });
  }

  void _back() {
    if (_saving) return;
    switch (_step) {
      case _Step.types:
        break;
      case _Step.topics:
        _goTo(_Step.types);
      case _Step.libraries:
        _goTo(_Step.topics);
    }
  }

  Future<void> _finish({bool skipped = false}) async {
    setState(() => _saving = true);
    await _ready;
    final prefs = PreferencesService.instance;
    if (!skipped) {
      final libraries = LibraryService.instance;
      for (final t in _suggestions.where((t) => _picked.contains(t.name))) {
        if (!libraries.nameTaken(t.name)) {
          try {
            await libraries.create(name: t.name, description: t.description, icon: t.icon);
          } catch (_) {
            // offline or over the plan's limit: they can add it later in Categories
          }
        }
      }
    }
    await prefs.update((p) {
      if (!skipped) {
        p.contentTypes = {..._types};
        p.interests = {...p.interests, ..._topics};
      }
      p.onboarded = true;
    });
    Haptics.medium();
    if (mounted) HomeScreen.replaceStack(context);
  }

  @override
  Widget build(BuildContext context) {
    return StepFlow(
      stepKey: _step,
      forward: _forward,
      canPop: false,
      showBack: _step != _Step.types,
      onBack: _back,
      chip: 'Set up',
      child: switch (_step) {
        _Step.types => _choiceStep(
            step: 1,
            title: 'What do you usually save?',
            subtitle: 'Pick everything that applies. This helps Sift organise '
                'your saves from day one.',
            options: LibraryService.contentTypes,
            selected: _types,
            next: () => _goTo(_Step.topics),
          ),
        _Step.topics => _choiceStep(
            step: 2,
            title: 'What are you into?',
            subtitle: 'Choose a few topics. You can change these any time in '
                'Personalization.',
            options: PreferencesService.allInterests,
            selected: _topics,
            next: () => _goTo(_Step.libraries),
          ),
        _Step.libraries => _librariesStep(),
      },
    );
  }

  Widget _frame({required int step, required List<Widget> children}) {
    return StepBody(children: [
      AuthCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                for (var i = 1; i <= 3; i++) ...[
                  if (i > 1) const SizedBox(width: 6),
                  Expanded(
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 300),
                      height: 4,
                      decoration: ShapeDecoration(
                        shape: const StadiumBorder(),
                        gradient: i <= step
                            ? SiftGradients.gold
                            : SiftGradients.solid(SiftColors.hairline),
                      ),
                    ),
                  ),
                ],
              ],
            ),
            const SizedBox(height: SiftSpace.md),
            Text('STEP $step OF 3',
                style: SiftText.labelSm.copyWith(color: SiftColors.goldDeep)),
            const SizedBox(height: SiftSpace.xs),
            ...children,
          ],
        ),
      ),
      const SizedBox(height: SiftSpace.sm),
      Center(
        child: TextButton(
          onPressed: _saving ? null : () => _finish(skipped: true),
          style: TextButton.styleFrom(foregroundColor: SiftColors.textSecondary),
          child: const Text('Skip for now'),
        ),
      ),
    ]);
  }

  Widget _choiceStep({
    required int step,
    required String title,
    required String subtitle,
    required List<String> options,
    required Set<String> selected,
    required VoidCallback next,
  }) {
    return _frame(step: step, children: [
      Text(title, style: SiftText.headlineLg),
      const SizedBox(height: 6),
      Text(subtitle, style: SiftText.bodyMd.copyWith(color: SiftColors.textSecondary)),
      const SizedBox(height: SiftSpace.lg),
      Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          for (final o in options)
            TopicChip(
              label: o,
              selected: selected.contains(o),
              onTap: () => setState(() {
                selected.contains(o) ? selected.remove(o) : selected.add(o);
              }),
            ),
        ],
      ),
      const SizedBox(height: SiftSpace.lg),
      PrimaryButton(
        label: 'Continue',
        onPressed: selected.isEmpty ? null : next,
      ),
    ]);
  }

  Widget _librariesStep() {
    return _frame(step: 3, children: [
      Text('Your starter libraries', style: SiftText.headlineLg),
      const SizedBox(height: 6),
      Text(
        "Based on your answers. Untick any you don't want; you can add or "
        'edit libraries later.',
        style: SiftText.bodyMd.copyWith(color: SiftColors.textSecondary),
      ),
      const SizedBox(height: SiftSpace.md),
      const _LibraryOption(
        icon: CupertinoIcons.tray_2,
        name: 'General',
        detail: "For anything that doesn't fit elsewhere. Always included.",
        selected: true,
        locked: true,
      ),
      for (final t in _suggestions)
        _LibraryOption(
          icon: libraryIcon(t.icon),
          name: t.name,
          detail: '${t.description.split(':').first.split('.').first}.',
          selected: _picked.contains(t.name),
          onTap: () {
            Haptics.selection();
            setState(() {
              _picked.contains(t.name) ? _picked.remove(t.name) : _picked.add(t.name);
            });
          },
        ),
      const SizedBox(height: SiftSpace.lg),
      PrimaryButton(
        label: 'Set up my Sift',
        icon: CupertinoIcons.sparkles,
        radiant: true,
        loading: _saving,
        onPressed: _finish,
      ),
    ]);
  }
}

class _LibraryOption extends StatelessWidget {
  const _LibraryOption({
    required this.icon,
    required this.name,
    required this.detail,
    required this.selected,
    this.locked = false,
    this.onTap,
  });

  final IconData icon;
  final String name;
  final String detail;
  final bool selected;
  final bool locked;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Semantics(
        button: !locked,
        selected: selected,
        child: GestureDetector(
          onTap: locked ? null : onTap,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 180),
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(SiftRadii.field),
              color: selected
                  ? SiftColors.goldHighlight.withValues(alpha: 0.35)
                  : const Color(0x80FFFFFF),
              border: Border.all(
                color: selected && !locked ? SiftColors.goldMid : SiftColors.glassStroke,
              ),
            ),
            child: Row(
              children: [
                Container(
                  width: 36,
                  height: 36,
                  decoration: BoxDecoration(
                    color: SiftColors.goldHighlight.withValues(alpha: 0.8),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Icon(icon, size: 18, color: SiftColors.goldDeep),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(name, style: SiftText.titleSm),
                      Text(
                        detail,
                        style: SiftText.bodySm.copyWith(color: SiftColors.textSecondary),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Icon(
                  locked
                      ? CupertinoIcons.lock_fill
                      : selected
                          ? CupertinoIcons.checkmark_circle_fill
                          : CupertinoIcons.circle,
                  size: 22,
                  color: locked
                      ? SiftColors.outline
                      : selected
                          ? SiftColors.goldDeep
                          : SiftColors.outlineVariant,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
