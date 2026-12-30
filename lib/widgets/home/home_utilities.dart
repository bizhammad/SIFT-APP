import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../api/models.dart';
import '../../services/connectivity_service.dart';
import '../../services/library_repository.dart';
import '../../services/share_intake.dart';
import '../../theme/sift_theme.dart';
import '../ios.dart';
import '../items/item_card.dart';
import '../sift_ui.dart';

/// Slim frosted banner shown when a new, unsaved supported URL is detected
/// on the clipboard.
class SmartClipboardBanner extends StatefulWidget {
  const SmartClipboardBanner({super.key, this.onSaved});

  final ValueChanged<SiftItem>? onSaved;

  @override
  State<SmartClipboardBanner> createState() => _SmartClipboardBannerState();
}

class _SmartClipboardBannerState extends State<SmartClipboardBanner>
    with WidgetsBindingObserver {
  String? _url;
  String? _dismissedUrl;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _checkClipboard();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _checkClipboard();
  }

  Future<void> _checkClipboard() async {
    try {
      final data = await Clipboard.getData(Clipboard.kTextPlain);
      final raw = data?.text;
      final url = raw == null ? null : ShareIntake.extractUrl(raw);
      if (!mounted) return;
      if (url == null || url == _dismissedUrl) {
        if (_url != null) setState(() => _url = null);
        return;
      }
      final alreadySaved = LibraryRepository.instance.items
          .any((i) => _normalize(i.url) == _normalize(url));
      if (alreadySaved) {
        if (_url != null) setState(() => _url = null);
        return;
      }
      if (url != _url) setState(() => _url = url);
    } on PlatformException {
      // Clipboard inaccessible in background or restricted context.
    } on MissingPluginException {
      // Unavailable in tests / unsupported platforms.
    }
  }

  static String _normalize(String url) =>
      url.trim().replaceAll(RegExp(r'/$'), '').toLowerCase();

  String _preview(String url) {
    final u = Uri.tryParse(url);
    if (u == null) return url;
    final host = u.host.replaceFirst(RegExp(r'^www\.'), '');
    final path = u.path == '/' ? '' : u.path;
    return '$host$path';
  }

  Future<void> _save() async {
    final url = _url;
    if (url == null || _saving) return;
    setState(() => _saving = true);
    Haptics.medium();
    final item = await LibraryRepository.instance.saveLink(url);
    if (!mounted) return;
    setState(() {
      _saving = false;
      _dismissedUrl = url;
      _url = null;
    });
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(
        content: Text(
          ConnectivityService.instance.offline
              ? "Saved on this device. Sift will summarise it when you're back online."
              : 'Saved. Sift is summarising it now.',
        ),
      ));
    widget.onSaved?.call(item);
  }

  void _dismiss() {
    Haptics.selection();
    setState(() {
      _dismissedUrl = _url;
      _url = null;
    });
  }

  @override
  Widget build(BuildContext context) {
    final url = _url;
    return AnimatedSize(
      duration: const Duration(milliseconds: 260),
      curve: Curves.easeOutCubic,
      alignment: Alignment.topCenter,
      child: AnimatedSwitcher(
        duration: const Duration(milliseconds: 220),
        child: url == null
            ? const SizedBox.shrink(key: ValueKey('clip-empty'))
            : Padding(
                key: ValueKey('clip-$url'),
                padding: const EdgeInsets.only(bottom: SiftSpace.sm),
                child: GlassPanel(
                  padding: const EdgeInsets.fromLTRB(12, 10, 8, 10),
                  radius: const BorderRadius.all(Radius.circular(SiftRadii.bubble)),
                  fill: SiftColors.goldHighlight.withValues(alpha: 0.42),
                  child: Row(
                    children: [
                      PlatformBadge(platform: SiftPlatform.fromUrl(url), size: 30),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              'Paste & save copied ${SiftPlatform.fromUrl(url).label} link?',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: SiftText.labelLg.copyWith(
                                fontWeight: FontWeight.w600,
                                color: SiftColors.text,
                              ),
                            ),
                            const SizedBox(height: 1),
                            Text(
                              _preview(url),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: SiftText.bodySm.copyWith(color: SiftColors.textSecondary),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      PressScale(
                        child: GestureDetector(
                          onTap: _saving ? null : _save,
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
                            decoration: const ShapeDecoration(
                              shape: StadiumBorder(),
                              gradient: SiftGradients.gold,
                            ),
                            child: _saving
                                ? const CupertinoActivityIndicator(
                                    radius: 7,
                                    color: SiftColors.text,
                                  )
                                : Text(
                                    'Save',
                                    style: SiftText.labelMd.copyWith(
                                      fontWeight: FontWeight.w700,
                                      color: SiftColors.text,
                                    ),
                                  ),
                          ),
                        ),
                      ),
                      CupertinoButton(
                        padding: const EdgeInsets.all(6),
                        minimumSize: const Size(32, 32),
                        onPressed: _dismiss,
                        child: const Icon(
                          CupertinoIcons.xmark,
                          size: 14,
                          color: SiftColors.textSecondary,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
      ),
    );
  }
}

/// Compact pill showing live background fetching/summarization progress.
class LiveProcessingPill extends StatelessWidget {
  const LiveProcessingPill({
    super.key,
    required this.items,
    required this.onTap,
  });

  final List<SiftItem> items;
  final ValueChanged<List<SiftItem>> onTap;

  @override
  Widget build(BuildContext context) {
    final active = items
        .where((i) => i.status == ItemStatus.processing || i.isLocal)
        .toList();
    final count = active.length;
    final offline = ConnectivityService.instance.offline;
    final label = count == 1
        ? (offline ? '1 link waiting to sync' : 'Summarizing 1 link…')
        : (offline ? '$count links waiting to sync' : 'Summarizing $count links…');

    return AnimatedSize(
      duration: const Duration(milliseconds: 240),
      curve: Curves.easeOutCubic,
      alignment: Alignment.topLeft,
      child: AnimatedSwitcher(
        duration: const Duration(milliseconds: 200),
        child: count == 0
            ? const SizedBox.shrink(key: ValueKey('proc-empty'))
            : Padding(
                key: ValueKey('proc-$count-$offline'),
                padding: const EdgeInsets.only(bottom: SiftSpace.sm),
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: PressScale(
                    child: GestureDetector(
                      onTap: () {
                        Haptics.selection();
                        onTap(active);
                      },
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
                        decoration: ShapeDecoration(
                          shape: const StadiumBorder(
                            side: BorderSide(color: SiftColors.glassStroke),
                          ),
                          color: const Color(0xCCFFFFFF),
                          shadows: SiftShadows.glass,
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            if (offline)
                              Container(
                                width: 8,
                                height: 8,
                                decoration: const BoxDecoration(
                                  color: SiftColors.pending,
                                  shape: BoxShape.circle,
                                ),
                              )
                            else
                              const SizedBox.square(
                                dimension: 13,
                                child: CupertinoActivityIndicator(
                                  radius: 6.5,
                                  color: SiftColors.goldDeep,
                                ),
                              ),
                            const SizedBox(width: 8),
                            Text(
                              label,
                              style: SiftText.labelMd.copyWith(
                                color: SiftColors.text,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            const SizedBox(width: 4),
                            const Icon(
                              CupertinoIcons.chevron_right,
                              size: 12,
                              color: SiftColors.textSecondary,
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
      ),
    );
  }
}
