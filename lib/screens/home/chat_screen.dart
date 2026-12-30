import 'dart:ui' show ImageFilter;

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../api/models.dart';
import '../../services/chat_service.dart';
import '../../services/connectivity_service.dart';
import '../../state/providers.dart';
import '../../widgets/api_errors.dart';
import '../../widgets/items/item_card.dart';
import '../library/item_detail_screen.dart';
import '../../widgets/avatar/sift_avatar.dart';
import '../../widgets/avatar/unlock_celebration_sheet.dart';
import '../../theme/sift_theme.dart';
import '../../widgets/ios.dart';
import '../../widgets/sift_ui.dart';

/// One Ask Sift conversation.
class ChatScreen extends StatefulWidget {
  const ChatScreen({super.key, required this.threadId});

  final String threadId;

  static Future<void> open(BuildContext context, String threadId) => Navigator.of(
    context,
  ).push(CupertinoPageRoute<void>(builder: (_) => ChatScreen(threadId: threadId)));

  static Future<void> openNew(BuildContext context) {
    Haptics.selection();
    return open(context, ChatService.instance.create().id);
  }

  @override
  State<ChatScreen> createState() => _ChatScreenState();
}

const _suggestions = [
  'What did I save recently?',
  'Find the recipe I saved with lemon',
  'Remember that I prefer short answers',
];

class _ChatScreenState extends State<ChatScreen> {
  final _input = TextEditingController();
  final _scroll = ScrollController();
  final _focus = FocusNode();
  final _chats = ChatService.instance;
  final _unlocks = UnlockChecker(delay: const Duration(seconds: 3));

  @override
  void initState() {
    super.initState();
    _chats.addListener(_onChange);
    ConnectivityService.instance.addListener(_onChange);
    _input.addListener(() => setState(() {}));
    // full history (older chats are listed before their messages are loaded)
    _chats.open(widget.threadId);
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
    _chats.send(widget.threadId, value);
    // a chat milestone may unlock an avatar
    _unlocks.trigger(context);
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

  @override
  Widget build(BuildContext context) {
    final thread = _chats.byId(widget.threadId);
    final messages = thread?.messages ?? const <ChatMessage>[];
    final replying = _chats.isReplying(widget.threadId);
    final offline = ConnectivityService.instance.offline;
    final canSend = _input.text.trim().isNotEmpty && !replying && !offline;
    final loadingHistory = messages.isEmpty && thread != null && !thread.loaded;

    return Scaffold(
      resizeToAvoidBottomInset: true,
      body: SiftBackdrop(
        glow: 0.7,
        child: Column(
          children: [
            _ChatBar(
              title: thread == null || !thread.hasContent ? 'New chat' : thread.title,
              onMenu: thread == null || !thread.hasContent ? null : _menu,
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
                                style: SiftText.bodyMd.copyWith(color: SiftColors.textSecondary),
                              ),
                            )
                          : const CupertinoActivityIndicator(),
                    )
                  : messages.isEmpty
                  ? _Intro(onPick: _send)
                  : ListView.builder(
                      controller: _scroll,
                      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
                      padding: const EdgeInsets.fromLTRB(16, 16, 16, 16),
                      itemCount: messages.length,
                      itemBuilder: (context, i) {
                        final m = messages[i];
                        final typing = replying && i == messages.length - 1 && m.text.isEmpty;
                        return m.role == ChatRole.user
                            ? _UserBubble(
                                text: m.text,
                                failed: m.failed,
                                onRetry: () => _chats.retry(widget.threadId, i),
                              )
                            : _AssistantBubble(message: m, typing: typing);
                      },
                    ),
            ),
            if (offline)
              Padding(
                padding: const EdgeInsets.fromLTRB(24, 6, 24, 0),
                child: Row(
                  children: [
                    const Icon(CupertinoIcons.wifi_slash, size: 14, color: SiftColors.textSecondary),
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
            _Composer(controller: _input, focus: _focus, canSend: canSend, onSend: _send),
          ],
        ),
      ),
    );
  }
}

/// Frosted iOS-style top bar: back, centered title, more.
class _ChatBar extends StatelessWidget {
  const _ChatBar({required this.title, required this.onMenu});
  final String title;
  final VoidCallback? onMenu;

  @override
  Widget build(BuildContext context) {
    return ClipRect(
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 12, sigmaY: 12),
        child: Container(
          decoration: const BoxDecoration(
            color: Color(0xCCF6EEE0),
            border: Border(bottom: BorderSide(color: SiftColors.hairline, width: 0.5)),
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
                      children: [
                        Icon(CupertinoIcons.chevron_back, color: SiftColors.goldDeep),
                        Text(
                          'Ask Sift',
                          style: TextStyle(color: SiftColors.goldDeep, fontSize: 17),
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
                    child: Align(
                      alignment: Alignment.centerRight,
                      child: onMenu == null
                          ? null
                          : Tooltip(
                              message: 'Chat options',
                              child: CupertinoButton(
                                padding: const EdgeInsets.symmetric(horizontal: 12),
                                onPressed: onMenu,
                                child: const Icon(
                                  CupertinoIcons.ellipsis_circle,
                                  color: SiftColors.goldDeep,
                                ),
                              ),
                            ),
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
                shape: const StadiumBorder(side: BorderSide(color: SiftColors.glassStroke)),
                child: InkWell(
                  customBorder: const StadiumBorder(),
                  onTap: () => onPick(s),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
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

class _UserBubble extends ConsumerWidget {
  const _UserBubble({required this.text, this.failed = false, this.onRetry});
  final String text;
  final bool failed;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final me = ref.watch(meProvider).value;
    final bubble = Container(
              margin: EdgeInsets.only(left: 48, bottom: failed ? 4 : 12),
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              decoration: BoxDecoration(
                color: SiftColors.surfaceCream,
                border: Border.all(color: SiftColors.hairline),
                borderRadius: const BorderRadius.only(
                  topLeft: Radius.circular(SiftRadii.bubble),
                  topRight: Radius.circular(SiftRadii.bubble),
                  bottomLeft: Radius.circular(SiftRadii.bubble),
                  bottomRight: Radius.circular(4),
                ),
              ),
              child: failed ? Text(text, style: SiftText.bodyLg) : SelectableText(text, style: SiftText.bodyLg),
            );
    return Row(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              failed ? GestureDetector(onTap: onRetry, child: bubble) : bubble,
              if (failed)
                GestureDetector(
                  onTap: onRetry,
                  child: Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(CupertinoIcons.exclamationmark_circle, size: 14, color: SiftColors.error),
                        const SizedBox(width: 4),
                        Text('Not sent. Tap to retry',
                            style: SiftText.labelMd.copyWith(color: SiftColors.error)),
                      ],
                    ),
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(width: 8),
        Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: SiftAvatar(id: me?.avatarId ?? 'fox', size: 28, initial: me?.initial),
        ),
      ],
    );
  }
}

class _AssistantBubble extends StatelessWidget {
  const _AssistantBubble({required this.message, required this.typing});
  final ChatMessage message;
  final bool typing;

  @override
  Widget build(BuildContext context) {
    final text = message.text;
    final bubble = Padding(
      padding: const EdgeInsets.only(right: 32, bottom: 16),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 30,
            height: 30,
            margin: const EdgeInsets.only(top: 2, right: 10),
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: SiftColors.surfaceCream,
              border: Border.all(color: SiftColors.glassStroke),
            ),
            alignment: Alignment.center,
            child: const SparkleMark(size: 16),
          ),
          Flexible(
            child: GlassPanel(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              radius: const BorderRadius.only(
                topLeft: Radius.circular(SiftRadii.bubble),
                topRight: Radius.circular(SiftRadii.bubble),
                bottomRight: Radius.circular(SiftRadii.bubble),
                bottomLeft: Radius.circular(4),
              ),
              child: typing ? const _TypingDots() : SelectableText(text, style: SiftText.bodyLg),
            ),
          ),
        ],
      ),
    );
    if (typing || (message.actions.isEmpty && message.references.isEmpty)) return bubble;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        bubble,
        if (message.actions.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(left: 40, bottom: 10, right: 16),
            child: Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [for (final a in message.actions) _ActionChip(action: a)],
            ),
          ),
        if (message.references.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(bottom: 16),
            child: SizedBox(
              height: 214,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.only(left: 40, right: 8),
                clipBehavior: Clip.none,
                itemCount: message.references.length,
                separatorBuilder: (_, _) => const SizedBox(width: 10),
                itemBuilder: (context, i) {
                  final item = message.references[i];
                  return SizedBox(
                    width: 180,
                    child: Align(
                      alignment: Alignment.topCenter,
                      child: ItemCard(
                        item: item,
                        forcePortrait: false,
                        onTap: () => ItemDetailScreen.open(context, item),
                      ),
                    ),
                  );
                },
              ),
            ),
          ),
      ],
    );
  }
}

class _ActionChip extends StatelessWidget {
  const _ActionChip({required this.action});
  final ChatAction action;

  @override
  Widget build(BuildContext context) {
    final icon = switch (action.type) {
      'note_added' => CupertinoIcons.pencil,
      'memory_saved' => CupertinoIcons.lightbulb,
      'memory_forgotten' => CupertinoIcons.trash,
      _ => CupertinoIcons.folder,
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: ShapeDecoration(
        shape: const StadiumBorder(),
        color: SiftColors.goldHighlight.withValues(alpha: 0.7),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 12, color: SiftColors.goldDeep),
          const SizedBox(width: 5),
          Flexible(
            child: Text(
              action.label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: SiftText.labelMd.copyWith(color: SiftColors.onPrimaryContainer),
            ),
          ),
        ],
      ),
    );
  }
}

class _TypingDots extends StatefulWidget {
  const _TypingDots();

  @override
  State<_TypingDots> createState() => _TypingDotsState();
}

class _TypingDotsState extends State<_TypingDots> with SingleTickerProviderStateMixin {
  late final _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 900))
    ..repeat();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: 'Sift is typing',
      child: SizedBox(
        height: 22,
        child: AnimatedBuilder(
          animation: _c,
          builder: (context, _) => Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (var i = 0; i < 3; i++)
                Container(
                  width: 7,
                  height: 7,
                  margin: const EdgeInsets.symmetric(horizontal: 2.5),
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: SiftColors.goldDeep.withValues(
                      alpha: 0.3 + 0.7 * (1 - ((_c.value * 3 - i) % 3 / 3)).clamp(0, 1),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Composer extends StatelessWidget {
  const _Composer({
    required this.controller,
    required this.focus,
    required this.canSend,
    required this.onSend,
  });

  final TextEditingController controller;
  final FocusNode focus;
  final bool canSend;
  final VoidCallback onSend;

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 8, 12, 10),
        child: GlassPanel(
          padding: const EdgeInsets.fromLTRB(18, 4, 6, 4),
          radius: const BorderRadius.all(Radius.circular(26)),
          fill: const Color(0xCCFFFFFF),
          shadow: SiftShadows.floating,
          child: Row(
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
                    hintText: 'Ask Sift…',
                    filled: false,
                    isDense: true,
                    contentPadding: const EdgeInsets.symmetric(vertical: 12),
                    border: InputBorder.none,
                    enabledBorder: InputBorder.none,
                    focusedBorder: InputBorder.none,
                    hintStyle: SiftText.bodyLg.copyWith(color: SiftColors.textSecondary),
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.only(bottom: 4),
                child: Tooltip(
                  message: 'Send',
                  child: AnimatedOpacity(
                    duration: const Duration(milliseconds: 150),
                    opacity: canSend ? 1 : 0.4,
                    child: GestureDetector(
                      onTap: canSend ? onSend : null,
                      child: Container(
                        width: 36,
                        height: 36,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          gradient: canSend ? SiftGradients.gold : null,
                          color: canSend ? null : SiftColors.hairline,
                        ),
                        child: const Icon(
                          CupertinoIcons.arrow_up,
                          size: 18,
                          color: SiftColors.text,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
