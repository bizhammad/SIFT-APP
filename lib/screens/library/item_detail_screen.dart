import 'dart:async';

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:share_plus/share_plus.dart';

import '../../api/models.dart';
import '../../services/library_repository.dart';
import '../../state/providers.dart';
import '../../theme/sift_theme.dart';
import '../../widgets/api_errors.dart';
import '../../widgets/ios.dart';
import '../../widgets/items/item_card.dart';
import '../../widgets/sift_ui.dart';
import 'item_actions.dart';

class ItemDetailResult {
  const ItemDetailResult({this.item, this.deleted = false});
  final SiftItem? item;
  final bool deleted;
}

/// One saved item: thumbnail header (no video player), summary, details,
/// notes and a pinned "Open original" bar.
class ItemDetailScreen extends ConsumerStatefulWidget {
  const ItemDetailScreen({super.key, required this.initial});
  final SiftItem initial;

  /// Opens the item and returns its latest state when the user leaves.
  static Future<ItemDetailResult> open(BuildContext context, SiftItem item) async {
    await Navigator.of(
      context,
    ).push(CupertinoPageRoute<void>(builder: (_) => ItemDetailScreen(initial: item)));
    final latest = LibraryRepository.instance.byId(item.id);
    return latest == null ? const ItemDetailResult(deleted: true) : ItemDetailResult(item: latest);
  }

  @override
  ConsumerState<ItemDetailScreen> createState() => _ItemDetailScreenState();
}

class _ItemDetailScreenState extends ConsumerState<ItemDetailScreen> {
  Timer? _poll;

  String get _id => widget.initial.id;
  ItemNotifier get _notifier => ref.read(itemProvider(_id).notifier);

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) ref.read(appSettingsProvider.notifier).markRead(_id);
    });
  }

  @override
  void dispose() {
    _poll?.cancel();
    super.dispose();
  }

  /// Polls every 4 seconds while the item is processing.
  void _syncPolling(SiftItem item) {
    final processing = item.status == ItemStatus.processing;
    if (processing && _poll == null) {
      _poll = Timer.periodic(const Duration(seconds: 4), (_) {
        if (mounted) ref.invalidate(itemProvider(_id));
      });
    } else if (!processing && _poll != null) {
      _poll!.cancel();
      _poll = null;
    }
  }

  Future<void> _run(Future<void> Function() action) async {
    try {
      await action();
    } catch (e) {
      if (mounted) showApiError(context, e);
    }
  }

  Future<void> _changeCategory(SiftItem item) async {
    final categories = await ref.read(categoriesProvider.future).catchError((_) => <Category>[]);
    if (!mounted) return;
    final choice = await pickCategory(context, categories: categories, currentId: item.categoryId);
    if (choice == null || choice.id == item.categoryId) return;
    await _run(() => _notifier.patch(categoryId: choice.id, clearCategory: choice.id == null));
  }

  Future<void> _menu(SiftItem item) async {
    Haptics.medium();
    final choice = await showCupertinoModalPopup<String>(
      context: context,
      builder: (context) => CupertinoActionSheet(
        actions: [
          CupertinoActionSheetAction(
            onPressed: () => Navigator.of(context).pop('rename'),
            child: const Text('Rename'),
          ),
          CupertinoActionSheetAction(
            onPressed: () => Navigator.of(context).pop('copy'),
            child: const Text('Copy link'),
          ),
          CupertinoActionSheetAction(
            isDestructiveAction: true,
            onPressed: () => Navigator.of(context).pop('delete'),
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
    if (!mounted) return;
    switch (choice) {
      case 'rename':
        final title = await textSheet(
          context,
          title: 'Rename',
          hint: item.title,
          initial: item.customTitle ?? item.title,
          action: 'Save',
        );
        if (title != null) await _run(() => _notifier.patch(customTitle: title));
      case 'copy':
        await Clipboard.setData(ClipboardData(text: item.url));
        if (mounted) showMessage(context, 'Link copied');
      case 'delete':
        final ok = await confirmAction(
          context,
          title: 'Delete this item?',
          message: 'Its summary and notes will be deleted too.',
          action: 'Delete',
        );
        if (!ok || !mounted) return;
        await _run(() async {
          await _notifier.delete();
          if (mounted) Navigator.of(context).pop();
        });
    }
  }

  Future<void> _share(SiftItem item, BuildContext buttonContext) async {
    final box = buttonContext.findRenderObject() as RenderBox?;
    await SharePlus.instance.share(
      ShareParams(
        uri: Uri.tryParse(item.url),
        subject: item.displayTitle,
        sharePositionOrigin: box == null ? null : box.localToGlobal(Offset.zero) & box.size,
      ),
    );
  }

  Future<void> _addNote() async {
    final body = await textSheet(
      context,
      title: 'New note',
      hint: 'Write a note…',
      action: 'Add',
      multiline: true,
    );
    if (body != null) await _run(() => _notifier.addNote(body));
  }

  Future<void> _editNote(ItemNote n) async {
    final body = await textSheet(
      context,
      title: 'Edit note',
      hint: 'Write a note…',
      initial: n.body,
      action: 'Save',
      multiline: true,
    );
    if (body != null) await _run(() => _notifier.editNote(n.id, body));
  }

  @override
  Widget build(BuildContext context) {
    final async = ref.watch(itemProvider(_id));
    // a link saved offline gets its real id once sent; follow it
    final item = async.value ?? LibraryRepository.instance.byId(_id) ?? widget.initial;
    final categories = ref.watch(categoriesProvider).value ?? const <Category>[];
    final categoryName =
        categories.where((c) => c.id == item.categoryId).firstOrNull?.name ?? 'Uncategorized';
    _syncPolling(item);
    final bottomInset = MediaQuery.paddingOf(context).bottom;

    return Scaffold(
      body: SiftBackdrop(
        child: Stack(
          children: [
            CustomScrollView(
              slivers: [
                SliverToBoxAdapter(child: _Header(item: item)),
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(
                    SiftSpace.margin,
                    SiftSpace.md,
                    SiftSpace.margin,
                    0,
                  ),
                  sliver: SliverList.list(
                    children: [
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(child: Text(item.displayTitle, style: SiftText.headlineSm)),
                          _IconButton(
                            tooltip: item.isFavorite ? 'Remove from favourites' : 'Favourite',
                            icon: item.isFavorite ? CupertinoIcons.star_fill : CupertinoIcons.star,
                            color: item.isFavorite ? SiftColors.goldMid : SiftColors.text,
                            onPressed: () {
                              Haptics.light();
                              _run(() => _notifier.patch(isFavorite: !item.isFavorite));
                            },
                          ),
                          _IconButton(
                            tooltip: 'More',
                            icon: CupertinoIcons.ellipsis_circle,
                            onPressed: () => _menu(item),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      Row(
                        children: [
                          CategoryChip(
                            label: categoryName,
                            large: true,
                            onTap: () => _changeCategory(item),
                          ),
                          const SizedBox(width: 10),
                          Text(
                            'Saved ${relativeTime(item.createdAt).toLowerCase()}',
                            style: SiftText.bodySm.copyWith(color: SiftColors.textSecondary),
                          ),
                        ],
                      ),
                      if (item.status != ItemStatus.ready) ...[
                        const SizedBox(height: SiftSpace.md),
                        _StatusBanner(
                          item: item,
                          onRetry: () => _run(_notifier.retry),
                          onAddDetails: () async {
                            final text = await textSheet(
                              context,
                              title: 'Add details',
                              hint: 'What is this about? A few words help SIFT summarise it.',
                              initial: item.description,
                              action: 'Save',
                              multiline: true,
                            );
                            if (text != null) await _run(() => _notifier.patch(description: text));
                          },
                          onKeepBookmark: () =>
                              _run(() => _notifier.patch(status: ItemStatus.bookmark)),
                        ),
                      ],
                      if (item.summary != null) ...[
                        const SizedBox(height: SiftSpace.md),
                        _Section(
                          title: 'Summary',
                          child: Text(item.summary!, style: SiftText.bodyLg),
                        ),
                      ],
                      if (item.takeaways.isNotEmpty) ...[
                        const SizedBox(height: SiftSpace.sm),
                        _Section(
                          title: 'Key takeaways',
                          child: Column(
                            children: [
                              for (final t in item.takeaways)
                                Padding(
                                  padding: const EdgeInsets.only(bottom: 8),
                                  child: Row(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      const Padding(
                                        padding: EdgeInsets.only(top: 3),
                                        child: SparkleMark(size: 12),
                                      ),
                                      const SizedBox(width: 10),
                                      Expanded(child: Text(t, style: SiftText.bodyMd)),
                                    ],
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ],
                      const SizedBox(height: SiftSpace.sm),
                      _Collapsibles(item: item),
                      const SizedBox(height: SiftSpace.md),
                      _Notes(
                        notes: item.notes,
                        onAdd: _addNote,
                        onEdit: _editNote,
                        onDelete: (n) => _run(() => _notifier.deleteNote(n.id)),
                      ),
                      SizedBox(height: 110 + bottomInset),
                    ],
                  ),
                ),
              ],
            ),
            // back button over the thumbnail
            Positioned(
              top: MediaQuery.paddingOf(context).top + 6,
              left: 12,
              child: _GlassCircle(
                tooltip: 'Back',
                icon: CupertinoIcons.chevron_back,
                onPressed: () => Navigator.of(context).maybePop(),
              ),
            ),
            Positioned(
              left: SiftSpace.md,
              right: SiftSpace.md,
              bottom: 12 + bottomInset,
              child: GlassPanel(
                padding: const EdgeInsets.all(8),
                radius: const BorderRadius.all(Radius.circular(SiftRadii.pill)),
                shadow: SiftShadows.floating,
                fill: const Color(0xCCFFFFFF),
                child: Row(
                  children: [
                    Expanded(
                      child: FilledButton.icon(
                        onPressed: () => openOriginal(context, item),
                        icon: const Icon(CupertinoIcons.arrow_up_right_square, size: 18),
                        label: Text('Open in ${item.platform.label}'),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Builder(
                      builder: (buttonContext) => _GlassCircle(
                        tooltip: 'Share link',
                        icon: CupertinoIcons.share,
                        onPressed: () => _share(item, buttonContext),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Bottom sheet with one text field. Returns the trimmed text, or null.
Future<String?> textSheet(
  BuildContext context, {
  required String title,
  required String hint,
  required String action,
  String? initial,
  bool multiline = false,
}) {
  final c = TextEditingController(text: initial);
  return showModalBottomSheet<String>(
    context: context,
    isScrollControlled: true,
    builder: (context) => Padding(
      padding: EdgeInsets.fromLTRB(24, 0, 24, 24 + MediaQuery.viewInsetsOf(context).bottom),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: SiftText.headlineSm),
          const SizedBox(height: SiftSpace.md),
          TextField(
            controller: c,
            autofocus: true,
            minLines: multiline ? 3 : 1,
            maxLines: multiline ? 6 : 1,
            maxLength: multiline ? 2000 : 120,
            textCapitalization: TextCapitalization.sentences,
            style: SiftText.bodyLg,
            decoration: InputDecoration(hintText: hint),
          ),
          const SizedBox(height: SiftSpace.sm),
          ListenableBuilder(
            listenable: c,
            builder: (context, _) => SizedBox(
              width: double.infinity,
              child: FilledButton(
                onPressed: c.text.trim().isEmpty
                    ? null
                    : () => Navigator.of(context).pop(c.text.trim()),
                child: Text(action),
              ),
            ),
          ),
        ],
      ),
    ),
  ).whenComplete(() => WidgetsBinding.instance.addPostFrameCallback((_) => c.dispose()));
}

class _Header extends StatelessWidget {
  const _Header({required this.item});
  final SiftItem item;

  @override
  Widget build(BuildContext context) {
    final width = MediaQuery.sizeOf(context).width;
    final height = item.isPortrait ? (width * 1.1).clamp(320.0, 460.0) : width * 9 / 16 + 40;
    return SizedBox(
      height: height,
      child: Stack(
        fit: StackFit.expand,
        children: [
          ItemThumbnail(item: item),
          const DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                stops: [0, 0.25, 0.6, 1],
                colors: [
                  Color(0x55221A13),
                  Color(0x00221A13),
                  Color(0x00221A13),
                  Color(0xAA221A13),
                ],
              ),
            ),
          ),
          Positioned(
            left: SiftSpace.margin,
            right: SiftSpace.margin,
            bottom: 14,
            child: Row(
              children: [
                PlatformBadge(platform: item.platform, size: 30),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    item.author ?? item.platform.label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: SiftText.titleSm.copyWith(color: Colors.white),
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

class _StatusBanner extends StatelessWidget {
  const _StatusBanner({
    required this.item,
    required this.onRetry,
    required this.onAddDetails,
    required this.onKeepBookmark,
  });

  final SiftItem item;
  final VoidCallback onRetry;
  final VoidCallback onAddDetails;
  final VoidCallback onKeepBookmark;

  @override
  Widget build(BuildContext context) {
    final (Widget icon, String title, String body, Color tint) = switch (item.status) {
      ItemStatus.processing when item.isLocal => (
        const Icon(CupertinoIcons.cloud_upload, color: SiftColors.goldDeep),
        'Waiting to sync',
        "Saved on this device. Sift will summarise it as soon as you're back online.",
        SiftColors.goldMid,
      ),
      ItemStatus.processing => (
        const CupertinoActivityIndicator(),
        'Summarising…',
        'This usually takes less than a minute. You can leave this screen.',
        SiftColors.goldMid,
      ),
      ItemStatus.needsReview => (
        const Icon(CupertinoIcons.exclamationmark_circle_fill, color: SiftColors.pending),
        'Needs review',
        "SIFT couldn't read all of this post. Retry, add a few details, or keep it as a bookmark.",
        SiftColors.pending,
      ),
      ItemStatus.bookmark => (
        const Icon(CupertinoIcons.bookmark_fill, color: SiftColors.goldDeep),
        'Saved as a bookmark',
        'There was nothing SIFT could summarise (private or link-only), so the link is kept.',
        SiftColors.goldDeep,
      ),
      ItemStatus.ready => (const SizedBox.shrink(), '', '', SiftColors.success),
    };
    Widget action(String label, VoidCallback onTap) => CupertinoButton(
      padding: const EdgeInsets.only(right: 16),
      minimumSize: const Size(0, 34),
      onPressed: onTap,
      child: Text(
        label,
        style: SiftText.labelLg.copyWith(color: SiftColors.goldDeep, fontWeight: FontWeight.w700),
      ),
    );
    return Container(
      key: ValueKey('banner-${item.status.apiName}'),
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 4),
      decoration: BoxDecoration(
        color: tint.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(SiftRadii.field),
        border: Border.all(color: tint.withValues(alpha: 0.3)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox.square(dimension: 22, child: Center(child: icon)),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title, style: SiftText.titleSm),
                    const SizedBox(height: 2),
                    Text(body, style: SiftText.bodyMd.copyWith(color: SiftColors.textSecondary)),
                  ],
                ),
              ),
            ],
          ),
          Padding(
            padding: const EdgeInsets.only(left: 32),
            child: Wrap(
              children: [
                if (item.status != ItemStatus.processing) action('Retry', onRetry),
                if (item.status == ItemStatus.needsReview) ...[
                  action('Add details', onAddDetails),
                  action('Keep as bookmark', onKeepBookmark),
                ],
                if (item.status == ItemStatus.processing) const SizedBox(height: 8),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _Section extends StatelessWidget {
  const _Section({required this.title, required this.child});
  final String title;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return GlassPanel(
      padding: const EdgeInsets.all(16),
      radius: const BorderRadius.all(Radius.circular(SiftRadii.bubble)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title.toUpperCase(),
            style: SiftText.labelSm.copyWith(color: SiftColors.textSecondary),
          ),
          const SizedBox(height: 8),
          child,
        ],
      ),
    );
  }
}

class _Collapsibles extends StatelessWidget {
  const _Collapsibles({required this.item});
  final SiftItem item;

  @override
  Widget build(BuildContext context) {
    final sections = <(String, Widget)>[
      if (item.description?.isNotEmpty ?? false)
        ('Full description', Text(item.description!, style: SiftText.bodyMd)),
      if (item.onScreen?.isNotEmpty ?? false)
        ("What's on screen", Text(item.onScreen!, style: SiftText.bodyMd)),
      if (item.transcript?.isNotEmpty ?? false)
        ('Transcript', SelectableText(item.transcript!, style: SiftText.bodyMd)),
      if (item.caption?.isNotEmpty ?? false)
        ('Original caption', SelectableText(item.caption!, style: SiftText.bodyMd)),
      if (item.topics.isNotEmpty)
        (
          'Topics',
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [for (final t in item.topics) CategoryChip(label: '#$t')],
          ),
        ),
    ];
    if (sections.isEmpty) return const SizedBox.shrink();
    return GlassPanel(
      padding: EdgeInsets.zero,
      radius: const BorderRadius.all(Radius.circular(SiftRadii.bubble)),
      child: Theme(
        data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
        child: Material(
          type: MaterialType.transparency,
          child: Column(
            children: [
              for (final (i, (title, body)) in sections.indexed) ...[
                if (i > 0) const Divider(height: 1, indent: 16, color: SiftColors.hairline),
                ExpansionTile(
                  title: Text(title, style: SiftText.titleSm),
                  iconColor: SiftColors.goldDeep,
                  collapsedIconColor: SiftColors.textSecondary,
                  tilePadding: const EdgeInsets.symmetric(horizontal: 16),
                  childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                  expandedAlignment: Alignment.centerLeft,
                  children: [body],
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _Notes extends StatelessWidget {
  const _Notes({
    required this.notes,
    required this.onAdd,
    required this.onEdit,
    required this.onDelete,
  });
  final List<ItemNote> notes;
  final VoidCallback onAdd;
  final ValueChanged<ItemNote> onEdit;
  final ValueChanged<ItemNote> onDelete;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Text('Notes', style: SiftText.titleMd),
            const Spacer(),
            CupertinoButton(
              padding: EdgeInsets.zero,
              minimumSize: const Size(44, 32),
              onPressed: onAdd,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(CupertinoIcons.add, size: 16, color: SiftColors.goldDeep),
                  const SizedBox(width: 4),
                  Text('Add note', style: SiftText.labelLg.copyWith(color: SiftColors.goldDeep)),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: 6),
        if (notes.isEmpty)
          Text(
            'Add your own thoughts. Ask Sift can save notes here too.',
            style: SiftText.bodyMd.copyWith(color: SiftColors.textSecondary),
          )
        else
          for (final n in notes)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Dismissible(
                key: ValueKey('note-${n.id}'),
                direction: DismissDirection.endToStart,
                background: Container(
                  alignment: Alignment.centerRight,
                  padding: const EdgeInsets.symmetric(horizontal: 20),
                  decoration: BoxDecoration(
                    color: SiftColors.error.withValues(alpha: 0.15),
                    borderRadius: BorderRadius.circular(SiftRadii.field),
                  ),
                  child: const Icon(CupertinoIcons.trash, color: SiftColors.error),
                ),
                onDismissed: (_) => onDelete(n),
                child: GestureDetector(
                  onTap: () => onEdit(n),
                  child: GlassPanel(
                    padding: const EdgeInsets.all(14),
                    radius: const BorderRadius.all(Radius.circular(SiftRadii.field)),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(n.body, style: SiftText.bodyMd),
                        const SizedBox(height: 6),
                        Row(
                          children: [
                            Text(
                              relativeTime(n.createdAt),
                              style: SiftText.bodySm.copyWith(color: SiftColors.textSecondary),
                            ),
                            if (n.viaAssistant) ...[
                              const SizedBox(width: 8),
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                                decoration: ShapeDecoration(
                                  shape: const StadiumBorder(),
                                  color: SiftColors.goldHighlight.withValues(alpha: 0.7),
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    const SparkleMark(size: 9),
                                    const SizedBox(width: 4),
                                    Text(
                                      'via assistant',
                                      style: SiftText.labelSm.copyWith(
                                        fontSize: 10,
                                        color: SiftColors.onPrimaryContainer,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
      ],
    );
  }
}

class _IconButton extends StatelessWidget {
  const _IconButton({
    required this.tooltip,
    required this.icon,
    required this.onPressed,
    this.color,
  });
  final String tooltip;
  final IconData icon;
  final VoidCallback onPressed;
  final Color? color;

  @override
  Widget build(BuildContext context) => Tooltip(
    message: tooltip,
    child: CupertinoButton(
      padding: const EdgeInsets.all(4),
      minimumSize: const Size(40, 40),
      onPressed: onPressed,
      child: Icon(icon, size: 26, color: color ?? SiftColors.text),
    ),
  );
}

class _GlassCircle extends StatelessWidget {
  const _GlassCircle({required this.tooltip, required this.icon, required this.onPressed});
  final String tooltip;
  final IconData icon;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: GestureDetector(
        onTap: onPressed,
        child: GlassPanel(
          padding: EdgeInsets.zero,
          radius: const BorderRadius.all(Radius.circular(24)),
          fill: const Color(0xD9FFFFFF),
          child: SizedBox.square(
            dimension: 44,
            child: Icon(icon, size: 20, color: SiftColors.text),
          ),
        ),
      ),
    );
  }
}
