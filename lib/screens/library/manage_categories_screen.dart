import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';

import '../../services/library_service.dart';
import '../../theme/sift_theme.dart';
import '../../widgets/avatar/unlock_celebration_sheet.dart';
import '../../widgets/ios.dart';
import '../../widgets/api_errors.dart';
import '../../widgets/sift_ui.dart';
import 'library_editor.dart';

/// Create, edit and delete categories (each with a name and a description
/// of what it saves). General is the uncategorized catch-all.
class ManageCategoriesScreen extends StatefulWidget {
  const ManageCategoriesScreen({super.key, this.previous = 'Library'});
  final String previous;

  static Future<void> open(BuildContext context, {String previous = 'Library'}) => Navigator.of(
    context,
  ).push(CupertinoPageRoute<void>(builder: (_) => ManageCategoriesScreen(previous: previous)));

  @override
  State<ManageCategoriesScreen> createState() => _ManageCategoriesScreenState();
}

class _ManageCategoriesScreenState extends State<ManageCategoriesScreen> {
  final _service = LibraryService.instance;
  final _unlocks = UnlockChecker();
  String _selected = LibraryService.generalId;

  @override
  void dispose() {
    _unlocks.dispose();
    super.dispose();
  }

  Future<void> _create([LibraryTemplate? template]) async {
    Haptics.selection();
    final id = await LibraryEditor.open(context, template: template);
    if (id != null && mounted) {
      setState(() => _selected = id);
      _unlocks.trigger(context);
    }
  }

  Future<void> _options(SiftLibrary lib) async {
    Haptics.medium();
    final choice = await showCupertinoModalPopup<String>(
      context: context,
      builder: (context) => CupertinoActionSheet(
        title: Text(lib.name),
        actions: [
          CupertinoActionSheetAction(
            onPressed: () => Navigator.of(context).pop('edit'),
            child: Text(lib.isGeneral ? 'Edit description' : 'Edit name & description'),
          ),
          if (!lib.isGeneral)
            CupertinoActionSheetAction(
              isDestructiveAction: true,
              onPressed: () => Navigator.of(context).pop('delete'),
              child: const Text('Delete library'),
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
    if (choice == 'edit') {
      await LibraryEditor.open(context, existing: lib);
    } else if (choice == 'delete') {
      final ok = await confirmAction(
        context,
        title: 'Delete "${lib.name}"?',
        message: 'Anything saved in it will move to General.',
        action: 'Delete library',
      );
      if (ok) {
        try {
          await _service.delete(lib.id);
          if (mounted) setState(() => _selected = LibraryService.generalId);
        } catch (e) {
          if (mounted) showApiError(context, e);
        }
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: _service,
      builder: (context, _) {
        final libraries = _service.libraries;
        if (libraries.isEmpty) return const SizedBox.shrink();
        final selected = _service.byId(_selected) ?? _service.general;
        final suggestions = LibraryService.templates
            .where((t) => !_service.nameTaken(t.name))
            .take(3)
            .toList();

        return Scaffold(
          body: SiftBackdrop(
            child: LargeTitlePage(
              title: 'Categories',
              previousPageTitle: widget.previous,
              trailing: Tooltip(
                message: 'New library',
                child: CupertinoButton(
                  padding: const EdgeInsets.all(6),
                  minimumSize: const Size(44, 44),
                  onPressed: _create,
                  child: const Icon(CupertinoIcons.add_circled, size: 26, color: SiftColors.text),
                ),
              ),
              slivers: [
                // one tab per library
                SliverToBoxAdapter(
                  child: SizedBox(
                    height: 44,
                    child: ListView(
                      scrollDirection: Axis.horizontal,
                      padding: const EdgeInsets.symmetric(horizontal: SiftSpace.md),
                      children: [
                        for (final lib in libraries)
                          Padding(
                            padding: const EdgeInsets.only(right: 8),
                            child: _LibraryTabChip(
                              library: lib,
                              selected: lib.id == selected.id,
                              onTap: () {
                                Haptics.selection();
                                setState(() => _selected = lib.id);
                              },
                            ),
                          ),
                        _NewChip(onTap: _create),
                      ],
                    ),
                  ),
                ),
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(
                    SiftSpace.md,
                    SiftSpace.md,
                    SiftSpace.md,
                    SiftSpace.lg,
                  ),
                  sliver: SliverToBoxAdapter(
                    child: AnimatedSwitcher(
                      duration: const Duration(milliseconds: 220),
                      child: _LibraryCard(
                        key: ValueKey(selected.id),
                        library: selected,
                        onOptions: () => _options(selected),
                      ),
                    ),
                  ),
                ),
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.only(bottom: SiftSpace.xl),
                    child: EmptyState(
                      icon: libraryIcon(selected.icon),
                      title: selected.itemCount > 0 ? _count(selected.itemCount) : 'Nothing here yet',
                      message: selected.isGeneral
                          ? "Saves that don't match your other libraries will "
                                'land here automatically.'
                          : 'Saves that match this library will appear here '
                                'automatically.',
                    ),
                  ),
                ),
                if (suggestions.isNotEmpty)
                  SliverToBoxAdapter(
                    child: GroupedSection(
                      header: 'Suggested libraries',
                      footer: 'You can change the description before creating it.',
                      children: [
                        for (final t in suggestions)
                          GroupedTile(
                            icon: libraryIcon(t.icon),
                            title: t.name,
                            subtitle: '${t.description.split(':').first.split('.').first}.',
                            trailing: const Icon(
                              CupertinoIcons.plus_circle,
                              size: 22,
                              color: SiftColors.goldDeep,
                            ),
                            onTap: () => _create(t),
                          ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _LibraryTabChip extends StatelessWidget {
  const _LibraryTabChip({required this.library, required this.selected, required this.onTap});
  final SiftLibrary library;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      selected: selected,
      label: '${library.name} library',
      child: GestureDetector(
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          padding: const EdgeInsets.symmetric(horizontal: 14),
          decoration: ShapeDecoration(
            shape: StadiumBorder(
              side: BorderSide(color: selected ? SiftColors.text : SiftColors.glassStroke),
            ),
            color: selected ? SiftColors.text : const Color(0xB3FFFFFF),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                libraryIcon(library.icon),
                size: 16,
                color: selected ? SiftColors.goldMid : SiftColors.textSecondary,
              ),
              const SizedBox(width: 6),
              Text(
                library.name,
                style: SiftText.labelLg.copyWith(
                  color: selected ? SiftColors.textInverted : SiftColors.text,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _NewChip extends StatelessWidget {
  const _NewChip({required this.onTap});
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14),
        decoration: ShapeDecoration(
          shape: StadiumBorder(side: BorderSide(color: SiftColors.goldMid.withValues(alpha: 0.6))),
          color: SiftColors.goldMid.withValues(alpha: 0.1),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(CupertinoIcons.add, size: 16, color: SiftColors.goldDeep),
            const SizedBox(width: 6),
            Text(
              'New',
              style: SiftText.labelLg.copyWith(
                color: SiftColors.goldDeep,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Name, purpose and stats of the selected library.
class _LibraryCard extends StatelessWidget {
  const _LibraryCard({super.key, required this.library, required this.onOptions});
  final SiftLibrary library;
  final VoidCallback onOptions;

  @override
  Widget build(BuildContext context) {
    return GlassPanel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: SiftColors.goldHighlight.withValues(alpha: 0.7),
                  borderRadius: BorderRadius.circular(SiftRadii.badge),
                ),
                child: Icon(libraryIcon(library.icon), size: 22, color: SiftColors.goldDeep),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(library.name, style: SiftText.headlineSm),
                    const SizedBox(height: 2),
                    Text(
                      library.isGeneral
                          ? 'Default library · ${_count(library.itemCount)}'
                          : '${_count(library.itemCount)} · Created ${relativeTime(library.createdAt).toLowerCase()}',
                      style: SiftText.bodySm.copyWith(color: SiftColors.textSecondary),
                    ),
                  ],
                ),
              ),
              Tooltip(
                message: 'Library options',
                child: CupertinoButton(
                  padding: const EdgeInsets.all(6),
                  minimumSize: const Size(40, 40),
                  onPressed: onOptions,
                  child: const Icon(CupertinoIcons.ellipsis_circle, color: SiftColors.goldDeep),
                ),
              ),
            ],
          ),
          const SizedBox(height: SiftSpace.sm),
          Text('WHAT IT SAVES', style: SiftText.labelSm.copyWith(color: SiftColors.textSecondary)),
          const SizedBox(height: 4),
          Text(library.description, style: SiftText.bodyMd),
        ],
      ),
    );
  }
}

String _count(int n) => n == 1 ? '1 item' : '$n items';
