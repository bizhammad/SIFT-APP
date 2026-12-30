import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:package_info_plus/package_info_plus.dart';

import '../../api/models.dart';
import '../../services/notification_service.dart';
import '../../state/providers.dart';
import '../../theme/sift_theme.dart';
import '../../widgets/api_errors.dart';
import '../../widgets/avatar/avatar_picker_sheet.dart';
import '../../widgets/avatar/sift_avatar.dart';
import '../../widgets/ios.dart';
import '../../widgets/sift_ui.dart';
import '../../widgets/usage_bar.dart';
import '../auth/auth_widgets.dart';
import '../home_screen.dart';
import '../library/manage_categories_screen.dart';
import '../profile/change_password_screen.dart';
import '../profile/plan_screen.dart';
import 'home_tab.dart';
import 'notifications_screen.dart';
import 'personalization_screen.dart';

/// "Resets at 5:00 AM": midnight UTC in the device's time zone.
String resetTimeLabel(BuildContext context, [DateTime? now]) {
  final n = (now ?? DateTime.now()).toUtc();
  final local = DateTime.utc(n.year, n.month, n.day + 1).toLocal();
  return MaterialLocalizations.of(context).formatTimeOfDay(
    TimeOfDay.fromDateTime(local),
    alwaysUse24HourFormat: MediaQuery.alwaysUse24HourFormatOf(context),
  );
}

class ProfileTab extends ConsumerWidget {
  const ProfileTab({super.key});

  Future<void> _refresh(WidgetRef ref) async {
    await Future.wait([
      ref.read(meProvider.notifier).refresh(),
      ref.read(planProvider.notifier).refresh(),
      ref.read(statsProvider.notifier).refresh(),
    ]);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // GET /me, /me/plan and /me/stats load in parallel (cached first)
    final me = ref.watch(meProvider);
    final plan = ref.watch(planProvider);
    final stats = ref.watch(statsProvider);
    final settings = ref.watch(appSettingsProvider);

    return LargeTitlePage(
      title: 'Profile',
      bottomPadding: SiftSpace.navClearance + SiftSpace.lg,
      slivers: [
        CupertinoSliverRefreshControl(onRefresh: () => _refresh(ref)),
        SliverToBoxAdapter(child: _Header(me: me)),
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(SiftSpace.md, 0, SiftSpace.md, SiftSpace.md),
          sliver: SliverToBoxAdapter(child: _StatsRow(stats: stats.value)),
        ),
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(SiftSpace.md, 0, SiftSpace.md, SiftSpace.lg),
          sliver: SliverToBoxAdapter(child: _PlanCard(plan: plan)),
        ),
        SliverToBoxAdapter(
          child: GroupedSection(
            header: 'Account',
            children: [
              GroupedTile(
                icon: CupertinoIcons.person,
                title: 'Display name',
                trailing: _Value(me.value?.displayName ?? ''),
                onTap: me.value == null ? null : () => editDisplayName(context, me.value!),
              ),
              GroupedTile(
                icon: CupertinoIcons.envelope,
                title: 'Email',
                trailing: _Value(me.value?.email ?? '', chevron: false),
              ),
              GroupedTile(
                icon: CupertinoIcons.lock,
                title: 'Change password',
                onTap: () => Navigator.of(context).push(CupertinoPageRoute<void>(
                  builder: (_) => const ChangePasswordScreen(),
                )),
              ),
              GroupedTile(
                icon: CupertinoIcons.square_grid_2x2,
                title: 'Categories',
                trailing: _Value('${stats.value?.categories ?? ''}'),
                onTap: () async {
                  await ManageCategoriesScreen.open(context, previous: 'Profile');
                  if (context.mounted) refreshAccountData(ref);
                },
              ),
            ],
          ),
        ),
        SliverToBoxAdapter(
          child: GroupedSection(
            header: 'Settings',
            children: [
              GroupedTile(
                icon: CupertinoIcons.sparkles,
                title: 'Personalization',
                subtitle: 'Topics, summaries, notifications',
                onTap: () => Navigator.of(context).push(CupertinoPageRoute<void>(
                  builder: (_) => const PersonalizationScreen(previous: 'Profile'),
                )),
              ),
              ListenableBuilder(
                listenable: NotificationService.instance,
                builder: (context, _) {
                  final unread = NotificationService.instance.unreadCount;
                  return GroupedTile(
                    icon: CupertinoIcons.bell,
                    title: 'Notifications',
                    trailing: _Value(unread > 0 ? '$unread new' : ''),
                    onTap: () => Navigator.of(context).push(CupertinoPageRoute<void>(
                      builder: (_) => const NotificationsScreen(previous: 'Profile'),
                    )),
                  );
                },
              ),
              _SegmentRow<ThemeMode>(
                icon: CupertinoIcons.circle_lefthalf_fill,
                title: 'Theme',
                value: settings.themeMode,
                options: const {
                  ThemeMode.system: 'System',
                  ThemeMode.light: 'Light',
                  ThemeMode.dark: 'Dark',
                },
                onChanged: ref.read(appSettingsProvider.notifier).setThemeMode,
              ),
              _SegmentRow<LibraryView>(
                icon: CupertinoIcons.rectangle_grid_1x2,
                title: 'Library view',
                value: settings.libraryView,
                options: const {LibraryView.grid: 'Grid', LibraryView.list: 'List'},
                onChanged: ref.read(appSettingsProvider.notifier).setLibraryView,
              ),
            ],
          ),
        ),
        SliverToBoxAdapter(
          child: GroupedSection(
            header: 'Help',
            footer: 'SIFT never stores the videos, only a thumbnail and the AI summary.',
            children: [
              GroupedTile(
                icon: CupertinoIcons.square_arrow_up,
                title: 'How to share to SIFT',
                onTap: () => HomeTab.showSaveHelp(context),
              ),
              GroupedTile(
                icon: CupertinoIcons.app_badge,
                title: 'Supported platforms',
                onTap: () => _showPlatforms(context),
              ),
            ],
          ),
        ),
        SliverToBoxAdapter(
          child: GroupedSection(
            header: 'Account actions',
            children: [
              GroupedTile(
                icon: CupertinoIcons.square_arrow_right,
                title: 'Sign out',
                destructive: true,
                onTap: () => _signOut(context, ref, everywhere: false),
              ),
              GroupedTile(
                icon: CupertinoIcons.device_phone_portrait,
                title: 'Sign out everywhere',
                destructive: true,
                onTap: () => _signOut(context, ref, everywhere: true),
              ),
              GroupedTile(
                icon: CupertinoIcons.delete,
                title: 'Delete account',
                destructive: true,
                onTap: () => DeleteAccountSheet.show(context),
              ),
            ],
          ),
        ),
        const SliverToBoxAdapter(child: _VersionFooter()),
      ],
    );
  }

  static Future<void> _signOut(BuildContext context, WidgetRef ref, {required bool everywhere}) async {
    final ok = await confirmAction(
      context,
      title: everywhere ? 'Sign out on every device?' : 'Sign out of Sift?',
      message: everywhere
          ? "You'll be signed out here and on any other phone or tablet."
          : 'You can sign back in any time with your email.',
      action: everywhere ? 'Sign out everywhere' : 'Sign out',
    );
    if (!ok || !context.mounted) return;
    try {
      await ref.read(apiProvider).logout(allSessions: everywhere);
    } catch (_) {
      // signing out locally still works when the server can't be reached
    }
    if (context.mounted) await HomeScreen.signOut(context);
  }

  static void _showPlatforms(BuildContext context) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (context) => Consumer(
        builder: (context, ref, _) {
          final platforms = ref.watch(platformsProvider);
          return Padding(
            padding: const EdgeInsets.fromLTRB(24, 0, 24, 32),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Supported platforms', style: SiftText.headlineSm),
                const SizedBox(height: SiftSpace.md),
                platforms.when(
                  loading: () => const Center(child: CupertinoActivityIndicator()),
                  error: (e, _) => Text("Couldn't load the list. Try again later.", style: SiftText.bodyMd),
                  data: (list) => Column(
                    children: [
                      for (final p in list)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 12),
                          child: Row(
                            children: [
                              const Icon(CupertinoIcons.checkmark_seal_fill, size: 20, color: SiftColors.success),
                              const SizedBox(width: 12),
                              Text(p.name, style: SiftText.titleSm),
                              const Spacer(),
                              if (p.note != null)
                                Text(p.note!, style: SiftText.bodySm.copyWith(color: SiftColors.textSecondary)),
                            ],
                          ),
                        ),
                    ],
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}

/// Sheet to change the display name (PATCH /me {display_name}).
Future<void> editDisplayName(BuildContext context, Me me) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    builder: (_) => _NameSheet(initial: me.displayName),
  );
}

class _NameSheet extends ConsumerStatefulWidget {
  const _NameSheet({required this.initial});
  final String initial;

  @override
  ConsumerState<_NameSheet> createState() => _NameSheetState();
}

class _NameSheetState extends ConsumerState<_NameSheet> {
  late final _c = TextEditingController(text: widget.initial);
  String? _error;
  bool _busy = false;

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final name = _c.text.trim();
    if (name.isEmpty || name.length > 80) {
      setState(() => _error = 'Use 1 to 80 characters.');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await ref.read(meProvider.notifier).setDisplayName(name);
      if (mounted) Navigator.of(context).pop();
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.fromLTRB(24, 0, 24, 24 + MediaQuery.viewInsetsOf(context).bottom),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Display name', style: SiftText.headlineSm),
          const SizedBox(height: 4),
          Text(
            'This is how SIFT greets you.',
            style: SiftText.bodyMd.copyWith(color: SiftColors.textSecondary),
          ),
          const SizedBox(height: SiftSpace.md),
          SiftTextField(
            controller: _c,
            hint: 'Your name',
            icon: CupertinoIcons.person,
            autofocus: true,
            textCapitalization: TextCapitalization.words,
            textInputAction: TextInputAction.done,
            errorText: _error,
            onSubmitted: (_) => _save(),
          ),
          const SizedBox(height: SiftSpace.md),
          PrimaryButton(label: 'Save', arrow: false, loading: _busy, onPressed: _save),
        ],
      ),
    );
  }
}

class _Header extends ConsumerWidget {
  const _Header({required this.me});
  final AsyncValue<Me> me;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final m = me.value;
    return Padding(
      padding: const EdgeInsets.fromLTRB(SiftSpace.md, SiftSpace.xs, SiftSpace.md, SiftSpace.md),
      child: GlassPanel(
        padding: const EdgeInsets.fromLTRB(20, 24, 20, 20),
        child: Column(
          children: [
            Semantics(
              button: true,
              label: 'Change avatar',
              child: GestureDetector(
                key: const ValueKey('profile-avatar'),
                onTap: () => AvatarPickerSheet.show(context),
                child: Stack(
                  clipBehavior: Clip.none,
                  children: [
                    AvatarPop(
                      trigger: m?.avatarId ?? '',
                      child: Padding(
                        padding: const EdgeInsets.all(5),
                        child: SiftAvatar(
                          id: m?.avatarId ?? 'fox',
                          size: 104,
                          animate: true,
                          initial: m?.initial,
                        ),
                      ),
                    ),
                    Positioned(
                      right: 2,
                      bottom: 2,
                      child: Container(
                        width: 32,
                        height: 32,
                        decoration: BoxDecoration(
                          color: SiftColors.text,
                          shape: BoxShape.circle,
                          border: Border.all(color: SiftColors.surfaceCream, width: 2.5),
                        ),
                        child: const Icon(CupertinoIcons.pencil, size: 16, color: SiftColors.goldMid),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 14),
            if (m == null && me.isLoading)
              const CupertinoActivityIndicator()
            else ...[
              GestureDetector(
                onTap: m == null ? null : () => editDisplayName(context, m),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Flexible(
                      child: Text(
                        m?.displayName ?? '',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: SiftText.headlineSm,
                      ),
                    ),
                    const SizedBox(width: 6),
                    const Icon(CupertinoIcons.pencil, size: 16, color: SiftColors.textSecondary),
                  ],
                ),
              ),
              const SizedBox(height: 2),
              Text(
                m?.email ?? '',
                style: SiftText.bodyMd.copyWith(color: SiftColors.textSecondary),
              ),
            ],
            if (me.hasError && m == null)
              CupertinoButton(
                onPressed: () => ref.invalidate(meProvider),
                child: Text('Couldn\'t load your profile. Try again',
                    style: SiftText.labelLg.copyWith(color: SiftColors.goldDeep)),
              ),
          ],
        ),
      ),
    );
  }
}

class _StatsRow extends StatelessWidget {
  const _StatsRow({required this.stats});
  final Stats? stats;

  @override
  Widget build(BuildContext context) {
    String v(int? n) => n == null ? '–' : '$n';
    return Row(
      children: [
        Expanded(child: _Stat(value: v(stats?.totalSaves), label: 'Saves')),
        const SizedBox(width: 10),
        Expanded(child: _Stat(value: v(stats?.categories), label: 'Categories')),
        const SizedBox(width: 10),
        Expanded(child: _Stat(value: v(stats?.daysActive), label: 'Days on SIFT')),
      ],
    );
  }
}

class _Stat extends StatelessWidget {
  const _Stat({required this.value, required this.label});
  final String value;
  final String label;

  @override
  Widget build(BuildContext context) {
    return GlassPanel(
      padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 8),
      radius: const BorderRadius.all(Radius.circular(SiftRadii.bubble)),
      child: Column(
        children: [
          Text(value, style: SiftText.headlineSm),
          const SizedBox(height: 2),
          Text(label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: SiftText.labelMd.copyWith(color: SiftColors.textSecondary)),
        ],
      ),
    );
  }
}

class _PlanCard extends StatelessWidget {
  const _PlanCard({required this.plan});
  final AsyncValue<MyPlan> plan;

  @override
  Widget build(BuildContext context) {
    final p = plan.value;
    return PressScale(
      child: GestureDetector(
        onTap: () => PlanScreen.open(context),
        child: GlassPanel(
          child: p == null
              ? SizedBox(
                  height: 120,
                  child: Center(
                    child: plan.hasError
                        ? Text("Couldn't load your plan.", style: SiftText.bodyMd)
                        : const CupertinoActivityIndicator(),
                  ),
                )
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                          decoration: const ShapeDecoration(
                            shape: StadiumBorder(),
                            gradient: SiftGradients.gold,
                          ),
                          child: Text('${p.plan.name} plan', style: SiftText.labelLg.copyWith(fontWeight: FontWeight.w700)),
                        ),
                        const SizedBox(width: 10),
                        Text(p.plan.priceLabel, style: SiftText.bodyMd.copyWith(color: SiftColors.textSecondary)),
                        const Spacer(),
                        const Icon(CupertinoIcons.chevron_forward, size: 16, color: SiftColors.outline),
                      ],
                    ),
                    const SizedBox(height: SiftSpace.md),
                    UsageBar(label: 'Saves', used: p.savesToday, limit: p.plan.dailySaves),
                    const SizedBox(height: SiftSpace.sm),
                    UsageBar(label: 'Assistant', used: p.chatsToday, limit: p.plan.dailyChats),
                    const SizedBox(height: SiftSpace.sm),
                    Text(
                      'Resets at ${resetTimeLabel(context)}',
                      style: SiftText.bodySm.copyWith(color: SiftColors.textSecondary),
                    ),
                  ],
                ),
        ),
      ),
    );
  }
}

class _Value extends StatelessWidget {
  const _Value(this.text, {this.chevron = true});
  final String text;
  final bool chevron;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 180),
          child: Text(
            text,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: SiftText.bodyMd.copyWith(color: SiftColors.textSecondary),
          ),
        ),
        if (chevron) ...[
          const SizedBox(width: 6),
          const Icon(CupertinoIcons.chevron_forward, size: 16, color: SiftColors.outline),
        ],
      ],
    );
  }
}

class _SegmentRow<T extends Object> extends StatelessWidget {
  const _SegmentRow({
    required this.icon,
    required this.title,
    required this.value,
    required this.options,
    required this.onChanged,
  });

  final IconData icon;
  final String title;
  final T value;
  final Map<T, String> options;
  final ValueChanged<T> onChanged;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 10, 12, 10),
      child: Row(
        children: [
          Icon(icon, size: 20, color: SiftColors.goldDeep),
          const SizedBox(width: 14),
          Text(title, style: SiftText.bodyLg),
          const Spacer(),
          CupertinoSlidingSegmentedControl<T>(
            groupValue: value,
            thumbColor: Colors.white,
            backgroundColor: SiftColors.hairline,
            children: {
              for (final e in options.entries)
                e.key: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 6),
                  child: Text(e.value, style: SiftText.labelMd),
                ),
            },
            onValueChanged: (v) {
              if (v == null) return;
              Haptics.selection();
              onChanged(v);
            },
          ),
        ],
      ),
    );
  }
}

class _VersionFooter extends StatelessWidget {
  const _VersionFooter();

  static Future<String?> _version() async {
    try {
      final info = await PackageInfo.fromPlatform();
      return 'Version ${info.version} (${info.buildNumber})';
    } catch (_) {
      return null;
    }
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<String?>(
      future: _version(),
      builder: (context, snap) => Padding(
        padding: const EdgeInsets.only(top: 4, bottom: 8),
        child: Column(
          children: [
            const SiftWordmark(height: 22, glow: false),
            const SizedBox(height: 6),
            Text(
              snap.data ?? ' ',
              style: SiftText.bodySm.copyWith(color: SiftColors.textSecondary),
            ),
          ],
        ),
      ),
    );
  }
}

/// Type DELETE to confirm, then DELETE /me, wipe local data, go to Welcome.
class DeleteAccountSheet extends ConsumerStatefulWidget {
  const DeleteAccountSheet({super.key});

  static Future<void> show(BuildContext context) {
    Haptics.medium();
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (_) => const DeleteAccountSheet(),
    );
  }

  @override
  ConsumerState<DeleteAccountSheet> createState() => _DeleteAccountSheetState();
}

class _DeleteAccountSheetState extends ConsumerState<DeleteAccountSheet> {
  final _c = TextEditingController();
  bool _busy = false;

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  Future<void> _delete() async {
    setState(() => _busy = true);
    final nav = Navigator.of(context);
    final rootContext = nav.context;
    try {
      final user = ref.read(meProvider).value?.email;
      await ref.read(apiProvider).deleteMe();
      if (user != null) await ref.read(cacheProvider).clearUser(user);
      nav.pop();
      if (rootContext.mounted) await HomeScreen.signOut(rootContext);
    } catch (e) {
      if (!mounted) return;
      setState(() => _busy = false);
      showApiError(context, e);
    }
  }

  @override
  Widget build(BuildContext context) {
    final ready = _c.text.trim() == 'DELETE';
    return Padding(
      padding: EdgeInsets.fromLTRB(24, 0, 24, 24 + MediaQuery.viewInsetsOf(context).bottom),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Delete your account?', style: SiftText.headlineSm),
          const SizedBox(height: 6),
          Text(
            'This permanently deletes your saves, categories, notes and chats. '
            'It cannot be undone.',
            style: SiftText.bodyMd.copyWith(color: SiftColors.textSecondary),
          ),
          const SizedBox(height: SiftSpace.md),
          Text('Type DELETE to confirm', style: SiftText.labelLg),
          const SizedBox(height: 8),
          SiftTextField(
            controller: _c,
            hint: 'DELETE',
            icon: CupertinoIcons.exclamationmark_triangle,
            textCapitalization: TextCapitalization.characters,
            onChanged: (_) => setState(() {}),
          ),
          const SizedBox(height: SiftSpace.md),
          SizedBox(
            width: double.infinity,
            child: FilledButton(
              style: FilledButton.styleFrom(
                backgroundColor: SiftColors.error,
                foregroundColor: Colors.white,
                minimumSize: const Size.fromHeight(52),
              ),
              onPressed: ready && !_busy ? _delete : null,
              child: _busy
                  ? const SizedBox.square(
                      dimension: 22,
                      child: CircularProgressIndicator(strokeWidth: 2.4, color: Colors.white),
                    )
                  : const Text('Delete account'),
            ),
          ),
        ],
      ),
    );
  }
}
