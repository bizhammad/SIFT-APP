import 'dart:ui' show ImageFilter;

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../api/models.dart';
import '../../services/chat_service.dart';
import '../../services/connectivity_service.dart';
import '../../services/library_repository.dart';
import '../../state/providers.dart';
import '../../theme/sift_theme.dart';
import '../../widgets/api_errors.dart';
import '../../widgets/avatar/sift_avatar.dart';
import '../../widgets/avatar/unlock_celebration_sheet.dart';
import '../../widgets/chat/chat_composer.dart';
import '../../widgets/chat/chat_message_bubbles.dart';
import '../../widgets/ios.dart';
import '../../widgets/sift_ui.dart';
import '../library/item_actions.dart';
import '../library/item_detail_screen.dart';

/// One Ask Sift conversation.
class ChatScreen extends ConsumerStatefulWidget {
  const ChatScreen({super.key, required this.threadId, this.initialPrompt});

  final String threadId;

  /// Optional message sent automatically when the chat opens.
  final String? initialPrompt;

  static Future<void> open(
    BuildContext context,
    String threadId, {
    String? initialPrompt,
  }) =>
      Navigator.of(context).push(
        CupertinoPageRoute<void>(
          builder: (_) => ChatScreen(threadId: threadId, initialPrompt: initialPrompt),
        ),
      );

  static Future<void> openNew(BuildContext context, {String? initialPrompt}) {
    Haptics.selection();
    return open(context, ChatService.instance.create().id, initialPrompt: initialPrompt);
  }

  @override
  ConsumerState<ChatScreen> createState() => _ChatScreenState();
}

const _suggestions = [
  'What did I save recently?',
  'Find the recipe I saved with lemon',
  'Remember that I prefer short answers',
];

class _ChatScreenState extends ConsumerState<ChatScreen> {
  final _input = TextEditingController();
  final _scroll = ScrollController();
  final _focus = FocusNode();
  final _chats = ChatService.instance;
  final _unlocks = UnlockChecker(delay: const Duration(seconds: 3));
  SiftPlatform? _scope;

  /// Extra instruction sent to the backend only (keeps bubbles clean).
  String? get _scopeContext => _scope == null
      ? null
      : 'Scope: only consider saves from ${_scope!.label}.';

  @override
  void initState() {
    super.initState();
    _chats.addListener(_onChange);
    ConnectivityService.instance.addListener(_onChange);
    _input.addListener(() => setState(() {}));
    // full history (older chats are listed before their messages are loaded)
    _chats.open(widget.threadId);
    final prompt = widget.initialPrompt?.trim();
    if (prompt != null && prompt.isNotEmpty) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        if (ConnectivityService.instance.offline) {
          _input.text = prompt;
        } else {
          _send(prompt);
        }
      });
    }
  }

  @override
  void dispose() {
    _chats.removeListener(_onChange);
    ConnectivityService.instance.removeListener(_onChange);
    _chats.discardIfEmpty(widget.threadId);
    _unlocks.dispose();
    _input.dispose();
    _scroll.dispose();
    _focus.dispose();
    super.dispose();
  }

  void _onChange() {
    if (!mounted) return;
    setState(() {});
    // keep the newest text in view while the reply streams in
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scroll.hasClients) {
        _scroll.animateTo(
          _scroll.position.maxScrollExtent,
          duration: const Duration(milliseconds: 200),
          curve: Curves.easeOut,
        );
      }
    });
  }

  void _send([String? text]) {
    final value = (text ?? _input.text).trim();
    if (value.isEmpty || _chats.isReplying(widget.threadId)) return;
    Haptics.light();
    _input.clear();
    _chats.send(widget.threadId, value, apiContext: _scopeContext);
    // a chat milestone may unlock an avatar
    _unlocks.trigger(context);
  }

  Future<void> _pickScope() async {
    const allMarker = '__all__';
    final chosen = await showCupertinoModalPopup<Object?>(
      context: context,
      builder: (context) => CupertinoActionSheet(
        title: const Text('Search scope'),
        message: const Text('Limit Ask Sift to saves from one platform'),
        actions: [
          CupertinoActionSheetAction(
            onPressed: () => Navigator.of(context).pop(allMarker),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const Text('All saves'),
                if (_scope == null) ...[
                  const SizedBox(width: 8),
                  const Icon(
                    CupertinoIcons.checkmark_alt,
                    size: 18,
                    color: SiftColors.goldDeep,
                  ),
                ],
              ],
            ),
          ),
          for (final p in SiftPlatform.values)
            CupertinoActionSheetAction(
              onPressed: () => Navigator.of(context).pop(p),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(p.label),
                  if (_scope == p) ...[
                    const SizedBox(width: 8),
                    const Icon(
                      CupertinoIcons.checkmark_alt,
                      size: 18,
                      color: SiftColors.goldDeep,
                    ),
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
    if (!mounted || chosen == null) return;
    Haptics.selection();
    setState(() => _scope = chosen == allMarker ? null : chosen as SiftPlatform);
  }

  Future<void> _menu() async {
    final ok = await confirmAction(
      context,
      title: 'Delete this chat?',
      message: "This can't be undone.",
      action: 'Delete chat',
    );
    if (!ok || !mounted) return;
    try {
      await _chats.delete(widget.threadId);
      if (mounted) Navigator.of(context).pop();
    } catch (e) {
      if (mounted) showApiError(context, e);
    }
  }

  Future<void> _onMoreItem(SiftItem item, BuildContext buttonContext) async {
    final categories = ref.read(categoriesProvider).value ?? const <Category>[];
    final action = await showItemActions(context, item);
    if (!mounted || action == null) return;
    final repo = LibraryRepository.instance;
    try {
      switch (action) {
        case ItemAction.share:
          final box = buttonContext.mounted
              ? buttonContext.findRenderObject() as RenderBox?
              : null;
          final origin =
              box == null ? null : box.localToGlobal(Offset.zero) & box.size;
          await shareItem(context, item, origin: origin);
        case ItemAction.move:
          final choice = await pickCategory(
            context,
            categories: categories,
            currentId: item.categoryId,
          );
          if (choice == null || choice.id == item.categoryId) return;
          await repo.moveTo(item.id, choice.id);
          ref.read(categoriesProvider.notifier).refresh();
          if (mounted) {
            final name =
                categories.where((c) => c.id == choice.id).firstOrNull?.name ??
                    'Uncategorized';
            showMessage(context, 'Moved to $name');
          }
        case ItemAction.favourite:
          Haptics.light();
          await repo.setFavorite(item.id, !item.isFavorite);
        case ItemAction.open:
          await openOriginal(context, item);
        case ItemAction.delete:
          await _deleteWithUndo(item);
      }
    } catch (e) {
      if (mounted) showApiError(context, e);
    }
  }

  Future<void> _deleteWithUndo(SiftItem item) async {
    final notifier = ref.read(libraryProvider(ItemFilters.all).notifier);
    notifier.hide(item.id);
    Haptics.light();
    final messenger = ScaffoldMessenger.of(context)..hideCurrentSnackBar();
    final controller = messenger.showSnackBar(
      SnackBar(
        duration: const Duration(seconds: 4),
        content: const Text('Removed from library'),
        action: SnackBarAction(
          label: 'Undo',
          onPressed: () => notifier.unhide(item.id),
        ),
      ),
    );
    final reason = await controller.closed;
    if (reason != SnackBarClosedReason.action) {
      await LibraryRepository.instance.delete(item.id);
      notifier.unhide(item.id);
    }
  }

  @override
  Widget build(BuildContext context) {
    final thread = _chats.byId(widget.threadId);
    final messages = thread?.messages ?? const <ChatMessage>[];
    final replying = _chats.isReplying(widget.threadId);
    final offline = ConnectivityService.instance.offline;
    final canSend = _input.text.trim().isNotEmpty && !replying && !offline;
    final loadingHistory = messages.isEmpty && thread != null && !thread.loaded;
    final categories = ref.watch(categoriesProvider).value ?? const <Category>[];
    final me = ref.watch(meProvider).value;

    final userTurns = messages.where((m) => m.role == ChatRole.user).length;
    final title =
        userTurns > 1 && thread != null ? thread.displayTitle : 'Ask Sift';

    final last = messages.isEmpty ? null : messages.last;
    final lastAssistant =
        last != null && last.role == ChatRole.assistant && !replying &&
                last.text.trim().isNotEmpty
            ? last
            : null;
    final followUps =
        lastAssistant == null ? const <String>[] : buildFollowUpPrompts(lastAssistant);

    return Scaffold(
      resizeToAvoidBottomInset: true,
      body: SiftBackdrop(
        glow: 0.7,
        child: Column(
          children: [
            _ChatBar(
              title: title,
              onMenu: thread == null || !thread.hasContent ? null : _menu,
              avatarId: me?.avatarId ?? 'fox',
              initial: me?.initial,
            ),
            Expanded(
              child: loadingHistory
                  ? Center(
                      child: offline
                          ? Padding(
                              padding: const EdgeInsets.all(32),
                              child: Text(
                                "This chat isn't on this device yet. Connect to load it.",
                                textAlign: TextAlign.center,
                                style: SiftText.bodyMd
                                    .copyWith(color: SiftColors.textSecondary),
                              ),
                            )
                          : const CupertinoActivityIndicator(),
                    )
                  : messages.isEmpty
                      ? _Intro(onPick: _send)
                      : ListView.builder(
                          controller: _scroll,
                          keyboardDismissBehavior:
                              ScrollViewKeyboardDismissBehavior.onDrag,
                          padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
                          itemCount: messages.length,
                          itemBuilder: (context, i) {
                            final m = messages[i];
                            final typing =
                                replying && i == messages.length - 1 && m.text.isEmpty;
                            if (m.role == ChatRole.user) {
                              return ChatUserBubble(
                                text: m.text,
                                failed: m.failed,
                                onRetry: () => _chats.retry(widget.threadId, i),
                              );
                            }
                            final canRegenerate =
                                !replying && i == messages.length - 1 && !offline;
                            return ChatAssistantBubble(
                              message: m,
                              categories: categories,
                              typing: typing,
                              canRegenerate: canRegenerate,
                              onToggleBookmark: () =>
                                  _chats.toggleBookmark(widget.threadId, i),
                              onFeedback: (v) =>
                                  _chats.setFeedback(widget.threadId, i, v),
                              onRegenerate: () => _chats.regenerate(
                                widget.threadId,
                                i,
                                apiContext: _scopeContext,
                              ),
                              onOpenSummary: (item) =>
                                  ItemDetailScreen.open(context, item),
                              onOpenSource: (item) => openOriginal(context, item),
                              onMoreItem: _onMoreItem,
                            );
                          },
                        ),
            ),
            if (offline)
              Padding(
                padding: const EdgeInsets.fromLTRB(24, 6, 24, 0),
                child: Row(
                  children: [
                    const Icon(
                      CupertinoIcons.wifi_slash,
                      size: 14,
                      color: SiftColors.textSecondary,
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        "You're offline. You can read your chats; connect to ask Sift.",
                        style: SiftText.bodySm.copyWith(color: SiftColors.textSecondary),
                      ),
                    ),
                  ],
                ),
              ),
            ChatComposer(
              controller: _input,
              focus: _focus,
              canSend: canSend,
              onSend: _send,
              followUps: followUps,
              onPickFollowUp: (prompt) => _send(prompt),
              scopePlatform: _scope,
              onPickScope: _pickScope,
            ),
          ],
        ),
      ),
    );
  }
}

/// Frosted iOS-style top bar: concise back, centered title, profile + more.
class _ChatBar extends StatelessWidget {
  const _ChatBar({
    required this.title,
    required this.onMenu,
    required this.avatarId,
    required this.initial,
  });

  final String title;
  final VoidCallback? onMenu;
  final String avatarId;
  final String? initial;

  @override
  Widget build(BuildContext context) {
    return ClipRect(
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 12, sigmaY: 12),
        child: Container(
          decoration: const BoxDecoration(
            color: Color(0xCCF6EEE0),
            border: Border(
              bottom: BorderSide(color: SiftColors.hairline, width: 0.5),
            ),
          ),
          child: SafeArea(
            bottom: false,
            child: SizedBox(
              height: 48,
              child: Row(
                children: [
                  CupertinoButton(
                    padding: const EdgeInsets.only(left: 8, right: 4),
                    onPressed: () => Navigator.of(context).maybePop(),
                    child: const Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          CupertinoIcons.chevron_back,
                          color: SiftColors.goldDeep,
                          size: 22,
                        ),
                        Text(
                          'Back',
                          style: TextStyle(
                            color: SiftColors.goldDeep,
                            fontSize: 17,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Expanded(
                    child: Text(
                      title,
                      textAlign: TextAlign.center,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: SiftText.titleSm.copyWith(fontSize: 17),
                    ),
                  ),
                  SizedBox(
                    width: 96,
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.end,
                      children: [
                        SiftAvatar(id: avatarId, size: 26, initial: initial),
                        if (onMenu == null)
                          const SizedBox(width: 4)
                        else
                          Tooltip(
                            message: 'Chat options',
                            child: CupertinoButton(
                              padding: const EdgeInsets.symmetric(horizontal: 8),
                              onPressed: onMenu,
                              child: const Icon(
                                CupertinoIcons.ellipsis_circle,
                                color: SiftColors.goldDeep,
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _Intro extends StatelessWidget {
  const _Intro({required this.onPick});
  final ValueChanged<String> onPick;

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.fromLTRB(24, 48, 24, 24),
      children: [
        const Center(child: SparkleMark(size: 48)),
        const SizedBox(height: SiftSpace.md),
        Text(
          'What would you like to know?',
          textAlign: TextAlign.center,
          style: SiftText.headlineSm,
        ),
        const SizedBox(height: SiftSpace.xs),
        Text(
          'Ask about anything you have saved, or how Sift works.',
          textAlign: TextAlign.center,
          style: SiftText.bodyMd.copyWith(color: SiftColors.textSecondary),
        ),
        const SizedBox(height: SiftSpace.lg),
        for (final s in _suggestions)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: PressScale(
              child: Material(
                color: const Color(0x99FFFFFF),
                shape: const StadiumBorder(
                  side: BorderSide(color: SiftColors.glassStroke),
                ),
                child: InkWell(
                  customBorder: const StadiumBorder(),
                  onTap: () => onPick(s),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 18,
                      vertical: 14,
                    ),
                    child: Row(
                      children: [
                        Expanded(child: Text(s, style: SiftText.bodyMd)),
                        const Icon(
                          CupertinoIcons.arrow_up_right,
                          size: 16,
                          color: SiftColors.goldDeep,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }
}
