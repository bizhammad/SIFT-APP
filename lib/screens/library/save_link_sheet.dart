import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../services/connectivity_service.dart';
import '../../services/library_repository.dart';
import '../../services/share_intake.dart';
import '../../theme/sift_theme.dart';
import '../../widgets/ios.dart';
import '../../widgets/sift_ui.dart';

/// "Save a link": paste a post, video or article link (the clipboard is
/// offered automatically). Works offline; the save is sent later.
Future<void> showSaveLinkSheet(BuildContext context) async {
  final clip = await Clipboard.getData(Clipboard.kTextPlain).catchError((_) => null);
  final fromClipboard = clip?.text == null ? null : ShareIntake.extractUrl(clip!.text!);
  if (!context.mounted) return;
  final saved = await showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    builder: (_) => _SaveLinkSheet(initial: fromClipboard),
  );
  if (saved == true && context.mounted) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(
        content: Text(ConnectivityService.instance.offline
            ? "Saved on this device. Sift will summarise it when you're back online."
            : 'Saved. Sift is summarising it now.'),
      ));
  }
}

class _SaveLinkSheet extends StatefulWidget {
  const _SaveLinkSheet({this.initial});
  final String? initial;

  @override
  State<_SaveLinkSheet> createState() => _SaveLinkSheetState();
}

class _SaveLinkSheetState extends State<_SaveLinkSheet> {
  late final _url = TextEditingController(text: widget.initial ?? '');
  final _note = TextEditingController();
  bool _showNote = false;
  bool _saving = false;
  String? _error;

  @override
  void dispose() {
    _url.dispose();
    _note.dispose();
    super.dispose();
  }

  Future<void> _paste() async {
    final clip = await Clipboard.getData(Clipboard.kTextPlain);
    final url = clip?.text == null ? null : ShareIntake.extractUrl(clip!.text!);
    if (url == null) {
      setState(() => _error = "There's no link on your clipboard.");
      return;
    }
    setState(() {
      _url.text = url;
      _error = null;
    });
  }

  Future<void> _save() async {
    final url = ShareIntake.extractUrl(_url.text) ??
        (RegExp(r'^[\w-]+(\.[\w-]+)+(/\S*)?$').hasMatch(_url.text.trim()) ? 'https://${_url.text.trim()}' : null);
    if (url == null) {
      setState(() => _error = 'Paste a full link, like https://www.instagram.com/reel/…');
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    await LibraryRepository.instance.saveLink(url, note: _showNote ? _note.text : null);
    Haptics.medium();
    if (mounted) Navigator.of(context).pop(true);
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.fromLTRB(24, 0, 24, 24 + MediaQuery.viewInsetsOf(context).bottom),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const SparkleMark(size: 22),
              const SizedBox(width: 10),
              Expanded(child: Text('Save a link', style: SiftText.headlineSm)),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            'A reel, video, post or article. Sift summarises it and files it in the right category.',
            style: SiftText.bodyMd.copyWith(color: SiftColors.textSecondary),
          ),
          const SizedBox(height: SiftSpace.md),
          TextField(
            key: const ValueKey('save-link-url'),
            controller: _url,
            autofocus: widget.initial == null,
            keyboardType: TextInputType.url,
            textInputAction: TextInputAction.done,
            autocorrect: false,
            style: SiftText.bodyLg,
            onSubmitted: (_) => _save(),
            onChanged: (_) {
              if (_error != null) setState(() => _error = null);
            },
            decoration: InputDecoration(
              hintText: 'https://…',
              errorText: _error,
              prefixIcon: const Icon(CupertinoIcons.link, size: 20),
              suffixIcon: TextButton(onPressed: _paste, child: const Text('Paste')),
            ),
          ),
          if (_showNote) ...[
            const SizedBox(height: SiftSpace.sm),
            TextField(
              controller: _note,
              minLines: 2,
              maxLines: 4,
              maxLength: 2000,
              textCapitalization: TextCapitalization.sentences,
              style: SiftText.bodyMd,
              decoration: const InputDecoration(hintText: 'Why are you saving this? (optional)'),
            ),
          ] else
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                onPressed: () => setState(() => _showNote = true),
                icon: const Icon(CupertinoIcons.pencil, size: 16),
                label: const Text('Add a note'),
              ),
            ),
          const SizedBox(height: SiftSpace.sm),
          ListenableBuilder(
            listenable: _url,
            builder: (context, _) => FilledButton(
              key: const ValueKey('save-link-button'),
              onPressed: _saving || _url.text.trim().isEmpty ? null : _save,
              child: Text(_saving ? 'Saving…' : 'Save to Sift'),
            ),
          ),
        ],
      ),
    );
  }
}
