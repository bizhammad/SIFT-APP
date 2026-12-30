import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';

import '../../theme/sift_theme.dart';
import '../ios.dart';
import '../sift_ui.dart';

/// Default starter prompts shown beneath the Ask Sift bar.
const kHomeStarterPrompts = [
  "Summarize this week's saves",
  'Find hardware links',
  'What gadgets did I save?',
  'Key takeaways from recent videos',
];

/// Inline Ask Sift prompt bar with a muted/disabled submit arrow while empty,
/// transitioning to the signature gold gradient when text is entered.
class AskPromptBar extends StatefulWidget {
  const AskPromptBar({
    super.key,
    required this.onSubmit,
    this.onOpenHistory,
    this.starterPrompts = kHomeStarterPrompts,
  });

  final ValueChanged<String> onSubmit;
  final VoidCallback? onOpenHistory;
  final List<String> starterPrompts;

  @override
  State<AskPromptBar> createState() => _AskPromptBarState();
}

class _AskPromptBarState extends State<AskPromptBar> {
  final _controller = TextEditingController();
  final _focus = FocusNode();
  bool _hasText = false;

  @override
  void initState() {
    super.initState();
    _controller.addListener(_handleChange);
  }

  @override
  void dispose() {
    _controller.removeListener(_handleChange);
    _controller.dispose();
    _focus.dispose();
    super.dispose();
  }

  void _handleChange() {
    final nonEmpty = _controller.text.trim().isNotEmpty;
    if (nonEmpty != _hasText) setState(() => _hasText = nonEmpty);
  }

  void _submit() {
    final query = _controller.text.trim();
    if (query.isEmpty) return;
    Haptics.light();
    _controller.clear();
    _focus.unfocus();
    widget.onSubmit(query);
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        GlassPanel(
          padding: const EdgeInsets.fromLTRB(16, 8, 8, 8),
          radius: const BorderRadius.all(Radius.circular(SiftRadii.pill)),
          fill: const Color(0xCCFFFFFF),
          child: Row(
            children: [
              const SparkleMark(size: 20),
              const SizedBox(width: 10),
              Expanded(
                child: TextField(
                  key: const ValueKey('home-ask-input'),
                  controller: _controller,
                  focusNode: _focus,
                  textInputAction: TextInputAction.send,
                  textCapitalization: TextCapitalization.sentences,
                  style: SiftText.bodyLg,
                  minLines: 1,
                  maxLines: 1,
                  onSubmitted: (_) => _submit(),
                  decoration: InputDecoration(
                    hintText: 'Ask Sift anything…',
                    hintStyle: SiftText.bodyLg.copyWith(color: SiftColors.textSecondary),
                    isDense: true,
                    contentPadding: const EdgeInsets.symmetric(vertical: 8),
                    filled: false,
                    border: InputBorder.none,
                    enabledBorder: InputBorder.none,
                    focusedBorder: InputBorder.none,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Semantics(
                button: true,
                enabled: _hasText,
                label: 'Send prompt to Ask Sift',
                child: Tooltip(
                  message: _hasText ? 'Ask Sift' : 'Type a question',
                  child: GestureDetector(
                    key: const ValueKey('home-ask-submit'),
                    onTap: _hasText ? _submit : null,
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 200),
                      curve: Curves.easeOut,
                      width: 36,
                      height: 36,
                      decoration: ShapeDecoration(
                        shape: const CircleBorder(),
                        gradient: _hasText
                            ? SiftGradients.gold
                            : SiftGradients.solid(const Color(0x14221A13)),
                        shadows: _hasText
                            ? const [
                                BoxShadow(
                                  color: Color(0x40F0AE4C),
                                  blurRadius: 12,
                                  offset: Offset(0, 4),
                                ),
                              ]
                            : null,
                      ),
                      child: Icon(
                        CupertinoIcons.arrow_up,
                        size: 17,
                        color: _hasText
                            ? SiftColors.text
                            : SiftColors.textSecondary.withValues(alpha: 0.55),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: SiftSpace.xs + 2),
        SizedBox(
          height: 34,
          child: ListView(
            scrollDirection: Axis.horizontal,
            clipBehavior: Clip.none,
            children: [
              if (widget.onOpenHistory != null) ...[
                _PromptChip(
                  icon: CupertinoIcons.chat_bubble_2,
                  label: 'Chats',
                  subtle: true,
                  onTap: widget.onOpenHistory!,
                ),
                const SizedBox(width: 8),
              ],
              for (var i = 0; i < widget.starterPrompts.length; i++) ...[
                if (i > 0) const SizedBox(width: 8),
                _PromptChip(
                  label: widget.starterPrompts[i],
                  onTap: () {
                    Haptics.selection();
                    widget.onSubmit(widget.starterPrompts[i]);
                  },
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

class _PromptChip extends StatelessWidget {
  const _PromptChip({
    required this.label,
    required this.onTap,
    this.icon,
    this.subtle = false,
  });

  final String label;
  final VoidCallback onTap;
  final IconData? icon;
  final bool subtle;

  @override
  Widget build(BuildContext context) {
    return PressScale(
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12),
          alignment: Alignment.center,
          decoration: ShapeDecoration(
            shape: StadiumBorder(
              side: BorderSide(
                color: subtle
                    ? SiftColors.outlineVariant.withValues(alpha: 0.7)
                    : SiftColors.glassStroke,
              ),
            ),
            color: subtle
                ? SiftColors.surfaceCream.withValues(alpha: 0.75)
                : const Color(0x99FFFFFF),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (icon != null) ...[
                Icon(icon, size: 13, color: SiftColors.goldDeep),
                const SizedBox(width: 5),
              ],
              Text(
                label,
                maxLines: 1,
                style: SiftText.labelMd.copyWith(
                  color: SiftColors.text.withValues(alpha: subtle ? 0.85 : 0.9),
                  fontWeight: FontWeight.w500,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
