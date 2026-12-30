import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';

import '../../api/models.dart';
import '../../services/chat_service.dart';
import '../../theme/sift_theme.dart';
import '../ios.dart';
import '../sift_ui.dart';

/// Builds 2–3 contextual follow-up prompt chips based on the latest assistant
/// reply and its attached references.
List<String> buildFollowUpPrompts(ChatMessage? lastAssistant) {
  if (lastAssistant == null || lastAssistant.text.trim().isEmpty) {
    return const [];
  }
  final lower = lastAssistant.text.toLowerCase();
  final refs = lastAssistant.references;
  final out = <String>[];

  if (refs.length >= 2) {
    out.add(refs.length == 2
        ? 'Compare these two saves'
        : 'Compare the top ${refs.length} saves');
  }
  if (RegExp(r'\b(\d+\s+(tips|ways|steps|challenges|ideas|reasons))\b')
      .hasMatch(lower)) {
    out.add('Turn this into a checklist');
  } else if (lower.contains('- ') || lower.contains('1.')) {
    out.add('Turn into a checklist');
  } else {
    out.add('Summarize in 3 bullets');
  }

  if (refs.isNotEmpty) {
    out.add('Show key takeaways from the best match');
  } else {
    out.add('Find related saves in my library');
  }

  return out.take(3).toList();
}

/// Bottom composer area with contextual follow-up prompt chips, a compact
/// scope/platform filter indicator, and the frosted Ask Sift input pill.
class ChatComposer extends StatelessWidget {
  const ChatComposer({
    super.key,
    required this.controller,
    required this.focus,
    required this.canSend,
    required this.onSend,
    required this.followUps,
    required this.onPickFollowUp,
    required this.scopePlatform,
    required this.onPickScope,
  });

  final TextEditingController controller;
  final FocusNode focus;
  final bool canSend;
  final VoidCallback onSend;
  final List<String> followUps;
  final ValueChanged<String> onPickFollowUp;
  final SiftPlatform? scopePlatform;
  final VoidCallback onPickScope;

  @override
  Widget build(BuildContext context) {
    final scopeLabel = scopePlatform == null ? 'All saves' : scopePlatform!.label;

    return SafeArea(
      top: false,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          AnimatedSize(
            duration: const Duration(milliseconds: 220),
            curve: Curves.easeOutCubic,
            child: followUps.isEmpty
                ? const SizedBox.shrink()
                : Padding(
                    padding: const EdgeInsets.only(top: 6, bottom: 2),
                    child: SizedBox(
                      height: 34,
                      child: ListView.separated(
                        scrollDirection: Axis.horizontal,
                        padding: const EdgeInsets.symmetric(horizontal: 14),
                        itemCount: followUps.length,
                        separatorBuilder: (_, _) => const SizedBox(width: 8),
                        itemBuilder: (context, i) => _FollowUpChip(
                          label: followUps[i],
                          onTap: () {
                            Haptics.selection();
                            onPickFollowUp(followUps[i]);
                          },
                        ),
                      ),
                    ),
                  ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 6, 12, 10),
            child: GlassPanel(
              padding: const EdgeInsets.fromLTRB(14, 6, 6, 6),
              radius: const BorderRadius.all(Radius.circular(26)),
              fill: const Color(0xD9FFFFFF),
              shadow: SiftShadows.floating,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Expanded(
                        child: TextField(
                          controller: controller,
                          focusNode: focus,
                          minLines: 1,
                          maxLines: 5,
                          textCapitalization: TextCapitalization.sentences,
                          textInputAction: TextInputAction.send,
                          onSubmitted: (_) => onSend(),
                          style: SiftText.bodyLg,
                          decoration: InputDecoration(
                            hintText: scopePlatform == null
                                ? 'Ask Sift…'
                                : 'Ask about ${scopePlatform!.label} saves…',
                            filled: false,
                            isDense: true,
                            contentPadding: const EdgeInsets.symmetric(
                              horizontal: 4,
                              vertical: 10,
                            ),
                            border: InputBorder.none,
                            enabledBorder: InputBorder.none,
                            focusedBorder: InputBorder.none,
                            hintStyle: SiftText.bodyLg.copyWith(
                              color: SiftColors.textSecondary,
                            ),
                          ),
                        ),
                      ),
                      Padding(
                        padding: const EdgeInsets.only(bottom: 2, left: 6),
                        child: Tooltip(
                          message: canSend ? 'Send' : 'Type a question',
                          child: Semantics(
                            button: true,
                            enabled: canSend,
                            label: 'Send',
                            child: GestureDetector(
                              onTap: canSend ? onSend : null,
                              child: AnimatedContainer(
                                duration: const Duration(milliseconds: 180),
                                width: 36,
                                height: 36,
                                decoration: ShapeDecoration(
                                  shape: const CircleBorder(),
                                  gradient: canSend
                                      ? SiftGradients.gold
                                      : SiftGradients.solid(const Color(0x14221A13)),
                                ),
                                child: Icon(
                                  CupertinoIcons.arrow_up,
                                  size: 18,
                                  color: canSend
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
                  Padding(
                    padding: const EdgeInsets.only(left: 2, top: 2, bottom: 2),
                    child: GestureDetector(
                      onTap: () {
                        Haptics.selection();
                        onPickScope();
                      },
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 9,
                          vertical: 4,
                        ),
                        decoration: ShapeDecoration(
                          shape: StadiumBorder(
                            side: BorderSide(
                              color: scopePlatform == null
                                  ? SiftColors.hairline
                                  : SiftColors.goldMid.withValues(alpha: 0.6),
                            ),
                          ),
                          color: scopePlatform == null
                              ? SiftColors.surfaceCream
                              : SiftColors.goldHighlight.withValues(alpha: 0.55),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              scopePlatform == null
                                  ? CupertinoIcons.layers_alt
                                  : CupertinoIcons.line_horizontal_3_decrease,
                              size: 11,
                              color: SiftColors.goldDeep,
                            ),
                            const SizedBox(width: 5),
                            Text(
                              scopeLabel,
                              style: SiftText.labelSm.copyWith(
                                fontSize: 10.5,
                                height: 1.1,
                                color: SiftColors.text,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            const SizedBox(width: 3),
                            const Icon(
                              CupertinoIcons.chevron_down,
                              size: 10,
                              color: SiftColors.textSecondary,
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _FollowUpChip extends StatelessWidget {
  const _FollowUpChip({required this.label, required this.onTap});
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return PressScale(
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12),
          alignment: Alignment.center,
          decoration: ShapeDecoration(
            shape: const StadiumBorder(
              side: BorderSide(color: SiftColors.glassStroke),
            ),
            color: const Color(0xCCFFFFFF),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const SparkleMark(size: 12),
              const SizedBox(width: 6),
              Text(
                label,
                maxLines: 1,
                style: SiftText.labelMd.copyWith(
                  color: SiftColors.text,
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
