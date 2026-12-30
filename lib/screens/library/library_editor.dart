import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../api/models.dart' show ApiException;
import '../../services/library_service.dart';
import '../../theme/sift_theme.dart';
import '../../widgets/ios.dart';
import '../auth/auth_widgets.dart';

enum _Step { name, about }

/// Create a library (name → what it should save), or edit one.
/// Pops with the library's id when saved.
class LibraryEditor extends StatefulWidget {
  const LibraryEditor({super.key, this.existing, this.template});

  final SiftLibrary? existing;
  final LibraryTemplate? template;

  static Future<String?> open(
    BuildContext context, {
    SiftLibrary? existing,
    LibraryTemplate? template,
  }) =>
      Navigator.of(context).push<String>(CupertinoPageRoute(
        fullscreenDialog: existing == null,
        builder: (_) => LibraryEditor(existing: existing, template: template),
      ));

  @override
  State<LibraryEditor> createState() => _LibraryEditorState();
}

const _iconChoices = [
  'folder', 'food', 'fitness', 'travel', 'book', 'sparkles',
  'chip', 'briefcase', 'money', 'bag',
];

class _LibraryEditorState extends State<LibraryEditor> {
  final _libraries = LibraryService.instance;
  late final _name = TextEditingController(
    text: widget.existing?.name ?? widget.template?.name ?? '',
  );
  late final _about = TextEditingController(
    text: widget.existing?.description ?? widget.template?.description ?? '',
  );
  late String _icon = widget.existing?.icon ?? widget.template?.icon ?? 'folder';
  late _Step _step = widget.existing?.isGeneral ?? false ? _Step.about : _Step.name;
  bool _forward = true;
  bool _saving = false;
  String? _nameError;
  String? _error;

  bool get _editing => widget.existing != null;
  bool get _general => widget.existing?.isGeneral ?? false;
  int get _words => LibraryService.wordCount(_about.text);

  @override
  void dispose() {
    _name.dispose();
    _about.dispose();
    super.dispose();
  }

  void _goTo(_Step s) => setState(() {
        _forward = s.index > _step.index;
        _step = s;
      });

  void _back() {
    if (_saving) return;
    if (_step == _Step.about && !_general) {
      _goTo(_Step.name);
    } else {
      Navigator.of(context).pop();
    }
  }

  void _next() {
    final n = _name.text.trim();
    String? error;
    if (n.length < 2) {
      error = 'Give your library a name.';
    } else if (_libraries.nameTaken(n, exceptId: widget.existing?.id)) {
      error = 'You already have a library called "$n".';
    }
    setState(() => _nameError = error);
    if (error == null) _goTo(_Step.about);
  }

  Future<void> _save() async {
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      final String id;
      if (_editing) {
        await _libraries.edit(widget.existing!.id, name: _name.text, description: _about.text);
        id = widget.existing!.id;
      } else {
        id = (await _libraries.create(name: _name.text, description: _about.text, icon: _icon)).id;
      }
      Haptics.medium();
      if (mounted) Navigator.of(context).pop(id);
    } on ArgumentError catch (e) {
      if (mounted) setState(() => _error = e.message as String);
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return StepFlow(
      stepKey: _step,
      forward: _forward,
      canPop: !_saving && (_step == _Step.name || _general),
      onBack: _back,
      chip: _editing ? 'Edit library' : 'New library',
      child: switch (_step) {
        _Step.name => _nameStep(),
        _Step.about => _aboutStep(),
      },
    );
  }

  Widget _nameStep() {
    return StepBody(children: [
      AuthCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('Step 1 of 2'.toUpperCase(),
                style: SiftText.labelSm.copyWith(color: SiftColors.goldDeep)),
            const SizedBox(height: SiftSpace.xs),
            Text('Name your library', style: SiftText.headlineLg),
            const SizedBox(height: 6),
            Text(
              'Keep it short and clear, like Recipes or Weekend trips.',
              style: SiftText.bodyMd.copyWith(color: SiftColors.textSecondary),
            ),
            const SizedBox(height: SiftSpace.lg),
            const FieldLabel('Library name'),
            SiftTextField(
              controller: _name,
              hint: 'e.g. Weekend trips',
              icon: libraryIcon(_icon),
              autofocus: true,
              textCapitalization: TextCapitalization.sentences,
              textInputAction: TextInputAction.next,
              inputFormatters: [
                LengthLimitingTextInputFormatter(LibraryService.maxNameLength),
              ],
              errorText: _nameError,
              onChanged: (_) => setState(() => _nameError = null),
              onSubmitted: (_) => _next(),
            ),
            if (!_editing) ...[
              const SizedBox(height: SiftSpace.lg),
              const FieldLabel('Icon'),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final key in _iconChoices)
                    _IconChoice(
                      icon: libraryIcon(key),
                      selected: key == _icon,
                      onTap: () {
                        Haptics.selection();
                        setState(() => _icon = key);
                      },
                    ),
                ],
              ),
            ],
            const SizedBox(height: SiftSpace.lg),
            ListenableBuilder(
              listenable: _name,
              builder: (context, _) => PrimaryButton(
                label: 'Next',
                onPressed: _name.text.trim().length >= 2 ? _next : null,
              ),
            ),
          ],
        ),
      ),
    ]);
  }

  Widget _aboutStep() {
    final words = _words;
    final enough = words >= LibraryService.minDescriptionWords;
    final name = _name.text.trim();

    return StepBody(children: [
      AuthCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (!_general)
              Text('Step 2 of 2'.toUpperCase(),
                  style: SiftText.labelSm.copyWith(color: SiftColors.goldDeep)),
            if (!_general) const SizedBox(height: SiftSpace.xs),
            Text('What should "$name" save?', style: SiftText.headlineLg),
            const SizedBox(height: 6),
            Text(
              'Describe the kind of content that belongs here in a short '
              'paragraph. Sift reads this to sort your saves automatically.',
              style: SiftText.bodyMd.copyWith(color: SiftColors.textSecondary),
            ),
            const SizedBox(height: SiftSpace.lg),
            FieldLabel(
              'Description',
              trailing: Text(
                '$words / ${LibraryService.minDescriptionWords} words',
                style: SiftText.labelMd.copyWith(
                  color: enough ? SiftColors.success : SiftColors.textSecondary,
                ),
              ),
            ),
            TextField(
              controller: _about,
              autofocus: true,
              minLines: 6,
              maxLines: 12,
              maxLength: 1000,
              keyboardType: TextInputType.multiline,
              textCapitalization: TextCapitalization.sentences,
              style: SiftText.bodyLg,
              onChanged: (_) => setState(() => _error = null),
              decoration: InputDecoration(
                hintText: 'e.g. Ideas for weekend trips within a few hours of '
                    'home: walks, small towns, cafés and places to stay. Keep '
                    'anything that would help me plan a short getaway.',
                hintMaxLines: 6,
                counterText: '',
                fillColor: const Color(0xB3FFFFFF),
                contentPadding: const EdgeInsets.all(18),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(SiftRadii.bubble),
                  borderSide: const BorderSide(color: SiftColors.glassStroke),
                ),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(SiftRadii.bubble),
                  borderSide: const BorderSide(color: SiftColors.glassStroke),
                ),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(SiftRadii.bubble),
                  borderSide: const BorderSide(color: SiftColors.goldMid, width: 1.5),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.only(top: 10),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(2),
                child: LinearProgressIndicator(
                  value: (words / LibraryService.minDescriptionWords).clamp(0, 1),
                  minHeight: 4,
                  backgroundColor: SiftColors.hairline,
                  color: enough ? SiftColors.success : SiftColors.goldMid,
                ),
              ),
            ),
            DotNote(
              enough
                  ? 'Looks good. Anything that doesn\'t fit goes to General.'
                  : 'Write at least ${LibraryService.minDescriptionWords} words '
                      'so Sift knows what belongs here.',
              color: enough ? SiftColors.success : SiftColors.goldMid,
            ),
            if (_error != null) InlineError(message: _error!),
            const SizedBox(height: SiftSpace.lg),
            PrimaryButton(
              label: _editing ? 'Save changes' : 'Create library',
              radiant: true,
              arrow: false,
              loading: _saving,
              onPressed: enough ? _save : null,
            ),
          ],
        ),
      ),
    ]);
  }
}

class _IconChoice extends StatelessWidget {
  const _IconChoice({required this.icon, required this.selected, required this.onTap});
  final IconData icon;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      selected: selected,
      child: GestureDetector(
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 160),
          width: 44,
          height: 44,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(SiftRadii.badge),
            color: selected
                ? SiftColors.goldMid.withValues(alpha: 0.22)
                : const Color(0xB3FFFFFF),
            border: Border.all(
              color: selected ? SiftColors.goldMid : SiftColors.glassStroke,
              width: selected ? 1.5 : 1,
            ),
          ),
          child: Icon(icon,
              size: 20, color: selected ? SiftColors.goldDeep : SiftColors.textSecondary),
        ),
      ),
    );
  }
}
