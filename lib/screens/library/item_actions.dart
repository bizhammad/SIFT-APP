import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:share_plus/share_plus.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../api/models.dart';
import '../../theme/sift_theme.dart';
import '../../widgets/ios.dart';

/// Opens the native share sheet for a saved item's link.
Future<void> shareItem(BuildContext context, SiftItem item, {Rect? origin}) async {
  final box = origin ?? (context.findRenderObject() as RenderBox?)?.let((b) => b.localToGlobal(Offset.zero) & b.size);
  await SharePlus.instance.share(
    ShareParams(
      uri: Uri.tryParse(item.url),
      subject: item.displayTitle,
      sharePositionOrigin: box,
    ),
  );
}

extension _Let<T> on T {
  R let<R>(R Function(T value) fn) => fn(this);
}

/// Opens the post in its own app (Instagram, YouTube…) or the browser.
/// SIFT never plays videos itself.
Future<void> openOriginal(BuildContext context, SiftItem item) async {
  final uri = Uri.tryParse(item.url);
  var ok = false;
  if (uri != null) {
    ok = await launchUrl(uri, mode: LaunchMode.externalApplication).catchError((_) => false);
  }
  if (!ok && context.mounted) {
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text("Couldn't open the original. It may have been removed.")),
    );
  }
}

/// Result of [pickCategory]: `null` when cancelled, otherwise the chosen
/// category id (or null id for Uncategorized).
typedef CategoryChoice = ({String? id});

Future<CategoryChoice?> pickCategory(
  BuildContext context, {
  required List<Category> categories,
  required String? currentId,
}) {
  Haptics.selection();
  return showCupertinoModalPopup<CategoryChoice>(
    context: context,
    builder: (context) => CupertinoActionSheet(
      title: const Text('Move to category'),
      actions: [
        for (final c in [null, ...categories])
          CupertinoActionSheetAction(
            onPressed: () => Navigator.of(context).pop((id: c?.id)),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(c?.name ?? 'Uncategorized'),
                if ((c?.id) == currentId) ...[
                  const SizedBox(width: 8),
                  const Icon(CupertinoIcons.checkmark_alt, size: 18, color: SiftColors.goldDeep),
                ],
              ],
            ),
          ),
      ],
      cancelButton: CupertinoActionSheetAction(
        isDefaultAction: true,
        onPressed: () => Navigator.of(context).pop(),
        child: const Text('Cancel'),
      ),
    ),
  );
}

enum ItemAction { share, move, favourite, open, delete }

/// Long-press / overflow menu for a card.
Future<ItemAction?> showItemActions(BuildContext context, SiftItem item) {
  Haptics.medium();
  return showCupertinoModalPopup<ItemAction>(
    context: context,
    builder: (context) => CupertinoActionSheet(
      title: Text(item.displayTitle, maxLines: 2, overflow: TextOverflow.ellipsis),
      actions: [
        CupertinoActionSheetAction(
          onPressed: () => Navigator.of(context).pop(ItemAction.share),
          child: const Text('Share'),
        ),
        CupertinoActionSheetAction(
          onPressed: () => Navigator.of(context).pop(ItemAction.move),
          child: const Text('Move to category'),
        ),
        CupertinoActionSheetAction(
          onPressed: () => Navigator.of(context).pop(ItemAction.favourite),
          child: Text(item.isFavorite ? 'Remove from favourites' : 'Favourite'),
        ),
        CupertinoActionSheetAction(
          onPressed: () => Navigator.of(context).pop(ItemAction.open),
          child: Text('Open in ${item.platform.label}'),
        ),
        CupertinoActionSheetAction(
          isDestructiveAction: true,
          onPressed: () => Navigator.of(context).pop(ItemAction.delete),
          child: const Text('Delete'),
        ),
      ],
      cancelButton: CupertinoActionSheetAction(
        isDefaultAction: true,
        onPressed: () => Navigator.of(context).pop(),
        child: const Text('Cancel'),
      ),
    ),
  );
}
