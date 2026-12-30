import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';

import '../../theme/sift_theme.dart';
import '../ios.dart';
import '../sift_ui.dart';

/// Ask Sift hero: explains what the assistant can do and lets the user start
/// a new conversation directly from an inline prompt field.
class AskHeroCard extends StatefulWidget {
  const AskHeroCard({super.key, required this.onSubmit});

  final ValueChanged<String> onSubmit;

  @override
  State<AskHeroCard> createState() => _AskHeroCardState();
}

class _AskHeroCardState extends State<AskHeroCard> {
  final _controller = TextEditingController();
  final _focus = FocusNode();
  bool _hasText = false;
  bool _focused = false;

  @override
  void initState() {
    super.initState();
    _controller.addListener(_onTextChanged);
    _focus.addListener(_onFocusChanged);
  }

  @override
  void dispose() {
    _controller
      ..removeListener(_onTextChanged)
      ..dispose();
    _focus
      ..removeListener(_onFocusChanged)
      ..dispose();
    super.dispose();
  }

  void _onTextChanged() {
    final hasText = _controller.text.trim().isNotEmpty;
    if (hasText != _hasText && mounted) setState(() => _hasText = hasText);
  }

  void _onFocusChanged() {
    if (_focus.hasFocus != _focused && mounted) {
      setState(() => _focused = _focus.hasFocus);
    }
  }

  void _submit() {
    final query = _controller.text.trim();
    if (query.isEmpty) return;
    Haptics.selection();
    _controller.clear();
    _focus.unfocus();
    widget.onSubmit(query);
  }

  @override
  Widget build(BuildContext context) {
    return GlassPanel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const SparkleMark(size: 26),
              const SizedBox(width: 10),
              Expanded(
                child: Text('Ask about anything you save', style: SiftText.titleMd),
              ),
            ],
          ),
          const SizedBox(height: SiftSpace.xs),
          Text(
            'Get quick answers, key points and reminders from your '
            'library, in plain language.',
            style: SiftText.bodyMd.copyWith(color: SiftColors.textSecondary),
          ),
          const SizedBox(height: SiftSpace.md),
          AnimatedContainer(
            duration: const Duration(milliseconds: 180),
            curve: Curves.easeOut,
            padding: const EdgeInsets.fromLTRB(14, 4, 5, 4),
            decoration: BoxDecoration(
              color: const Color(0xB3FFFFFF),
              borderRadius: BorderRadius.circular(SiftRadii.bubble),
              border: Border.all(
                color: _focused
                    ? SiftColors.goldMid
                    : SiftColors.glassStroke,
                width: _focused ? 1.4 : 1,
              ),
              boxShadow: const [
                BoxShadow(
                  color: Color(0x0A221A13),
                  blurRadius: 12,
                  offset: Offset(0, 4),
                ),
              ],
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Expanded(
                  child: TextField(
                    key: const ValueKey('ask-hub-input'),
                    controller: _controller,
                    focusNode: _focus,
                    minLines: 1,
                    maxLines: 3,
                    textCapitalization: TextCapitalization.sentences,
                    textInputAction: TextInputAction.send,
                    onSubmitted: (_) => _submit(),
                    style: SiftText.bodyMd.copyWith(
                      fontSize: 15,
                      height: 1.35,
                    ),
                    decoration: InputDecoration(
                      hintText: 'Ask Sift anything…',
                      filled: false,
                      isDense: true,
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 4,
                        vertical: 12,
                      ),
                      border: InputBorder.none,
                      enabledBorder: InputBorder.none,
                      focusedBorder: InputBorder.none,
                      hintStyle: SiftText.bodyMd.copyWith(
                        fontSize: 15,
                        color: SiftColors.textSecondary,
                      ),
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.only(left: 6, bottom: 2, right: 1),
                  child: Tooltip(
                    message: _hasText ? 'Ask Sift' : 'Type a question',
                    child: Semantics(
                      button: true,
                      enabled: _hasText,
                      label: 'Ask Sift',
                      child: GestureDetector(
                        key: const ValueKey('ask-hub-submit'),
                        onTap: _hasText ? _submit : null,
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 180),
                          width: 38,
                          height: 38,
                          decoration: ShapeDecoration(
                            shape: const CircleBorder(),
                            gradient: _hasText
                                ? SiftGradients.gold
                                : SiftGradients.solid(const Color(0x14221A13)),
                          ),
                          child: Icon(
                            CupertinoIcons.arrow_up,
                            size: 18,
                            color: _hasText
                                ? SiftColors.text
                                : SiftColors.textSecondary.withValues(alpha: 0.5),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
