import 'package:flutter/cupertino.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../theme/sift_theme.dart';

/// Clean, zero-dependency Markdown renderer styled for Sift AI response bubbles.
///
/// Supports headings, paragraphs, bullet/numbered lists, blockquotes, fenced
/// code blocks, `inline code`, **bold**, *italic*, ~~strikethrough~~,
/// `[links](url)`, clickable inline citation pills (`[1]`, `[2]`), and
/// clickable timestamp chips (`0:45`, `1:23`, `1:02:15`).
class SiftMarkdownText extends StatelessWidget {
  const SiftMarkdownText({
    super.key,
    required this.data,
    this.style,
    this.referenceCount = 0,
    this.onCitationTap,
    this.onTimestampTap,
    this.onLinkTap,
  });

  final String data;
  final TextStyle? style;
  final int referenceCount;

  /// Called with a 1-based citation index (e.g. `[1]` -> `1`).
  final ValueChanged<int>? onCitationTap;

  /// Called with a matched timestamp string (e.g. `'0:45'`).
  final ValueChanged<String>? onTimestampTap;

  /// Optional override for markdown links; defaults to opening externally.
  final ValueChanged<String>? onLinkTap;

  @override
  Widget build(BuildContext context) {
    final baseStyle = style ?? SiftText.bodyMd.copyWith(height: 1.48);
    final blocks = _parseBlocks(data);
    if (blocks.isEmpty) return const SizedBox.shrink();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        for (var i = 0; i < blocks.length; i++) ...[
          if (i > 0) SizedBox(height: blocks[i].topSpacing),
          _buildBlock(blocks[i], baseStyle),
        ],
      ],
    );
  }

  Widget _buildBlock(_MdBlock block, TextStyle base) {
    switch (block.type) {
      case _BlockType.heading:
        final sizeDelta = switch (block.level) {
          1 => 3.5,
          2 => 2.0,
          _ => 1.0,
        };
        return _rich(
          block.text,
          base.copyWith(
            fontSize: (base.fontSize ?? 14) + sizeDelta,
            fontWeight: FontWeight.w700,
            height: 1.3,
          ),
        );
      case _BlockType.bullet:
        return Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.only(top: 8, right: 9, left: 2),
              child: Container(
                width: 5,
                height: 5,
                decoration: const BoxDecoration(
                  shape: BoxShape.circle,
                  color: SiftColors.goldDeep,
                ),
              ),
            ),
            Expanded(child: _rich(block.text, base)),
          ],
        );
      case _BlockType.numbered:
        return Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.only(right: 7, top: 0.5),
              child: Text(
                '${block.number}.',
                style: base.copyWith(
                  fontWeight: FontWeight.w700,
                  color: SiftColors.goldDeep,
                ),
              ),
            ),
            Expanded(child: _rich(block.text, base)),
          ],
        );
      case _BlockType.quote:
        return Container(
          padding: const EdgeInsets.fromLTRB(12, 6, 10, 6),
          decoration: BoxDecoration(
            border: const Border(
              left: BorderSide(color: SiftColors.goldMid, width: 3),
            ),
            color: SiftColors.goldHighlight.withValues(alpha: 0.25),
            borderRadius: const BorderRadius.only(
              topRight: Radius.circular(8),
              bottomRight: Radius.circular(8),
            ),
          ),
          child: _rich(
            block.text,
            base.copyWith(
              color: SiftColors.text.withValues(alpha: 0.85),
              fontStyle: FontStyle.italic,
            ),
          ),
        );
      case _BlockType.code:
        return Container(
          width: double.infinity,
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: SiftColors.surfaceCream,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: SiftColors.hairline),
          ),
          child: SelectableText(
            block.text,
            style: base.copyWith(
              fontFamily: 'monospace',
              fontSize: (base.fontSize ?? 14) - 1.5,
              height: 1.4,
            ),
          ),
        );
      case _BlockType.divider:
        return const Padding(
          padding: EdgeInsets.symmetric(vertical: 4),
          child: Divider(height: 1, color: SiftColors.hairline),
        );
      case _BlockType.paragraph:
        return _rich(block.text, base);
    }
  }

  Widget _rich(String text, TextStyle base) {
    final spans = _parseInline(
      text,
      base,
      referenceCount: referenceCount,
      onCitationTap: onCitationTap,
      onTimestampTap: onTimestampTap,
      onLinkTap: onLinkTap ?? _defaultOpenLink,
    );
    return Text.rich(TextSpan(style: base, children: spans));
  }

  static Future<void> _defaultOpenLink(String url) async {
    final uri = Uri.tryParse(url);
    if (uri == null) return;
    await launchUrl(uri, mode: LaunchMode.externalApplication).catchError((_) => false);
  }
}

enum _BlockType { heading, paragraph, bullet, numbered, quote, code, divider }

class _MdBlock {
  const _MdBlock({
    required this.type,
    required this.text,
    this.level = 0,
    this.number = 0,
    this.topSpacing = 8,
  });

  final _BlockType type;
  final String text;
  final int level;
  final int number;
  final double topSpacing;
}

final _headingRe = RegExp(r'^(#{1,3})\s+(.*)$');
final _bulletRe = RegExp(r'^\s*[-*•]\s+(.*)$');
final _numberedRe = RegExp(r'^\s*(\d+)[.)]\s+(.*)$');
final _quoteRe = RegExp(r'^>\s?(.*)$');
final _dividerRe = RegExp(r'^(\*{3,}|-{3,}|_{3,})$');

List<_MdBlock> _parseBlocks(String input) {
  final lines = input.replaceAll('\r\n', '\n').split('\n');
  final out = <_MdBlock>[];
  final para = <String>[];
  final code = <String>[];
  var inCode = false;

  void flushPara() {
    if (para.isEmpty) return;
    out.add(_MdBlock(
      type: _BlockType.paragraph,
      text: para.join('\n'),
      topSpacing: out.isEmpty ? 0 : 9,
    ));
    para.clear();
  }

  for (final raw in lines) {
    final trimmed = raw.trimRight();
    if (trimmed.trimLeft().startsWith('```')) {
      if (inCode) {
        out.add(_MdBlock(
          type: _BlockType.code,
          text: code.join('\n'),
          topSpacing: out.isEmpty ? 0 : 9,
        ));
        code.clear();
        inCode = false;
      } else {
        flushPara();
        inCode = true;
      }
      continue;
    }
    if (inCode) {
      code.add(raw);
      continue;
    }
    if (trimmed.trim().isEmpty) {
      flushPara();
      continue;
    }
    if (_dividerRe.hasMatch(trimmed.trim())) {
      flushPara();
      out.add(const _MdBlock(type: _BlockType.divider, text: '', topSpacing: 8));
      continue;
    }
    final hm = _headingRe.firstMatch(trimmed);
    if (hm != null) {
      flushPara();
      out.add(_MdBlock(
        type: _BlockType.heading,
        level: hm.group(1)!.length,
        text: hm.group(2)!.trim(),
        topSpacing: out.isEmpty ? 0 : 12,
      ));
      continue;
    }
    final bm = _bulletRe.firstMatch(trimmed);
    if (bm != null) {
      flushPara();
      final prevList = out.isNotEmpty &&
          (out.last.type == _BlockType.bullet || out.last.type == _BlockType.numbered);
      out.add(_MdBlock(
        type: _BlockType.bullet,
        text: bm.group(1)!.trim(),
        topSpacing: prevList ? 5 : 8,
      ));
      continue;
    }
    final nm = _numberedRe.firstMatch(trimmed);
    if (nm != null) {
      flushPara();
      final prevList = out.isNotEmpty &&
          (out.last.type == _BlockType.bullet || out.last.type == _BlockType.numbered);
      out.add(_MdBlock(
        type: _BlockType.numbered,
        number: int.tryParse(nm.group(1)!) ?? 1,
        text: nm.group(2)!.trim(),
        topSpacing: prevList ? 5 : 8,
      ));
      continue;
    }
    final qm = _quoteRe.firstMatch(trimmed);
    if (qm != null) {
      flushPara();
      out.add(_MdBlock(
        type: _BlockType.quote,
        text: qm.group(1)!.trim(),
        topSpacing: out.isEmpty ? 0 : 8,
      ));
      continue;
    }
    para.add(trimmed);
  }
  if (inCode && code.isNotEmpty) {
    out.add(_MdBlock(type: _BlockType.code, text: code.join('\n'), topSpacing: 8));
  }
  flushPara();
  return out;
}

/// Combined inline token regex ordered from highest to lowest precedence.
final _inlineRe = RegExp(
  r'(\[([^\]]+)\]\((https?://[^\s)]+)\))' // 1: link, 2: label, 3: url
  r'|(`([^`]+)`)' // 4: code, 5: content
  r'|(\*\*\*([^*]+)\*\*\*)' // 6: bold+italic, 7: content
  r'|(\*\*([^*]+)\*\*|__([^_]+)__)' // 8: bold, 9/10: content
  r'|(~~([^~]+)~~)' // 11: strikethrough, 12: content
  r'|(\*(?!\s)([^*]+?)(?<!\s)\*|_(?!\s)([^_]+?)(?<!\s)_)' // 13: italic, 14/15: content
  r'|(\[(\d{1,2})\])' // 16: citation [1], 17: number
  r'|(\b(\d{1,2}:\d{2}(?::\d{2})?)\b)', // 18: timestamp 0:45, 19: value
);

List<InlineSpan> _parseInline(
  String text,
  TextStyle base, {
  required int referenceCount,
  required ValueChanged<int>? onCitationTap,
  required ValueChanged<String>? onTimestampTap,
  required ValueChanged<String> onLinkTap,
}) {
  final spans = <InlineSpan>[];
  var cursor = 0;

  for (final m in _inlineRe.allMatches(text)) {
    if (m.start > cursor) {
      spans.add(TextSpan(text: text.substring(cursor, m.start)));
    }
    if (m.group(1) != null) {
      // [label](url)
      final label = m.group(2)!;
      final url = m.group(3)!;
      spans.add(TextSpan(
        text: label,
        style: base.copyWith(
          color: SiftColors.goldDeep,
          fontWeight: FontWeight.w600,
          decoration: TextDecoration.underline,
          decorationColor: SiftColors.goldMid,
        ),
        recognizer: TapGestureRecognizer()..onTap = () => onLinkTap(url),
      ));
    } else if (m.group(4) != null) {
      // `code`
      spans.add(WidgetSpan(
        alignment: PlaceholderAlignment.middle,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
          decoration: BoxDecoration(
            color: SiftColors.surfaceCream,
            borderRadius: BorderRadius.circular(5),
            border: Border.all(color: SiftColors.hairline),
          ),
          child: Text(
            m.group(5)!,
            style: base.copyWith(
              fontFamily: 'monospace',
              fontSize: (base.fontSize ?? 14) - 1.5,
            ),
          ),
        ),
      ));
    } else if (m.group(6) != null) {
      // ***bold italic***
      spans.add(TextSpan(
        text: m.group(7)!,
        style: base.copyWith(fontWeight: FontWeight.w700, fontStyle: FontStyle.italic),
      ));
    } else if (m.group(8) != null) {
      // **bold** / __bold__
      final inner = m.group(9) ?? m.group(10) ?? '';
      spans.add(TextSpan(
        text: inner,
        style: base.copyWith(fontWeight: FontWeight.w700),
      ));
    } else if (m.group(11) != null) {
      // ~~strike~~
      spans.add(TextSpan(
        text: m.group(12)!,
        style: base.copyWith(decoration: TextDecoration.lineThrough),
      ));
    } else if (m.group(13) != null) {
      // *italic* / _italic_
      final inner = m.group(14) ?? m.group(15) ?? '';
      spans.add(TextSpan(
        text: inner,
        style: base.copyWith(fontStyle: FontStyle.italic),
      ));
    } else if (m.group(16) != null) {
      // [1] citation chip
      final num = int.tryParse(m.group(17)!) ?? 0;
      if (num >= 1 && (referenceCount == 0 ? onCitationTap != null : num <= referenceCount) && onCitationTap != null) {
        spans.add(WidgetSpan(
          alignment: PlaceholderAlignment.middle,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 2),
            child: GestureDetector(
              onTap: () => onCitationTap(num),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                decoration: ShapeDecoration(
                  shape: const StadiumBorder(
                    side: BorderSide(color: SiftColors.goldMid, width: 0.8),
                  ),
                  color: SiftColors.goldHighlight.withValues(alpha: 0.85),
                ),
                child: Text(
                  '$num',
                  style: SiftText.labelSm.copyWith(
                    fontSize: 10.5,
                    height: 1.2,
                    fontWeight: FontWeight.w700,
                    color: SiftColors.onPrimaryContainer,
                  ),
                ),
              ),
            ),
          ),
        ));
      } else {
        spans.add(TextSpan(text: m.group(0)));
      }
    } else if (m.group(18) != null) {
      // 0:45 timestamp chip
      final ts = m.group(19)!;
      if (onTimestampTap != null && referenceCount > 0) {
        spans.add(WidgetSpan(
          alignment: PlaceholderAlignment.middle,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 2),
            child: GestureDetector(
              onTap: () => onTimestampTap(ts),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1.5),
                decoration: ShapeDecoration(
                  shape: const StadiumBorder(
                    side: BorderSide(color: SiftColors.outlineVariant, width: 0.8),
                  ),
                  color: SiftColors.surfaceCream,
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(CupertinoIcons.play_fill, size: 9, color: SiftColors.goldDeep),
                    const SizedBox(width: 3),
                    Text(
                      ts,
                      style: SiftText.labelSm.copyWith(
                        fontSize: 10.5,
                        height: 1.1,
                        fontWeight: FontWeight.w600,
                        color: SiftColors.text,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ));
      } else {
        spans.add(TextSpan(text: m.group(0)));
      }
    }
    cursor = m.end;
  }

  if (cursor < text.length) {
    spans.add(TextSpan(text: text.substring(cursor)));
  }
  return spans;
}
