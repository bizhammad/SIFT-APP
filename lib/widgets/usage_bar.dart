import 'package:flutter/material.dart';

import '../theme/sift_theme.dart';

/// "Saves 12 / 30" with a gold progress bar. Turns amber near the limit
/// and red when it's reached.
class UsageBar extends StatelessWidget {
  const UsageBar({super.key, required this.label, required this.used, required this.limit});

  final String label;
  final int used;
  final int limit;

  @override
  Widget build(BuildContext context) {
    final fraction = limit <= 0 ? 0.0 : (used / limit).clamp(0.0, 1.0);
    final full = limit > 0 && used >= limit;
    final near = fraction >= 0.8;
    return Semantics(
      label: '$label: $used of $limit used today',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text(label, style: SiftText.labelLg),
              const Spacer(),
              Text(
                '$used / $limit',
                style: SiftText.labelLg.copyWith(
                  color: full ? SiftColors.error : SiftColors.textSecondary,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          ClipRRect(
            borderRadius: BorderRadius.circular(SiftRadii.pill),
            child: SizedBox(
              height: 8,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  const ColoredBox(color: SiftColors.hairline),
                  FractionallySizedBox(
                    alignment: Alignment.centerLeft,
                    widthFactor: fraction,
                    heightFactor: 1,
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: full || near ? null : SiftGradients.gold,
                        color: full ? SiftColors.error : (near ? SiftColors.pending : null),
                        borderRadius: BorderRadius.circular(SiftRadii.pill),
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
