import 'dart:async';

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../api/local_cache.dart';
import '../services/auth_service.dart';
import '../services/chat_service.dart';
import '../services/connectivity_service.dart';
import '../services/library_repository.dart';
import '../services/notification_service.dart';
import '../services/session.dart';
import '../services/share_intake.dart';
import '../theme/sift_theme.dart';
import '../widgets/offline_banner.dart';
import '../widgets/ios.dart';
import '../widgets/sift_ui.dart';
import 'home/home_tab.dart';
import 'home/library_tab.dart';
import 'home/notifications_screen.dart';
import 'home/profile_tab.dart';
import 'library/save_link_sheet.dart';
import 'welcome_screen.dart';

/// Signed-in shell: four tabs under the floating frosted nav.
class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  /// Clears the auth flow off the stack and lands on home.
  static void replaceStack(BuildContext context) {
    Navigator.of(context).pushAndRemoveUntil(
      PageRouteBuilder<void>(
        transitionDuration: const Duration(milliseconds: 450),
        pageBuilder: (_, _, _) => const HomeScreen(),
        transitionsBuilder: (_, a, _, child) =>
            FadeTransition(opacity: a, child: child),
      ),
      (_) => false,
    );
  }

  /// Signs out, forgets the user's local state and returns to welcome.
  static Future<void> signOut(BuildContext context) async {
    final email = AuthService.instance.currentUser?.email;
    await AuthService.instance.signOut();
    // this user's offline copy and cached profile leave the device with them
    await Session.end();
    if (email != null) await LocalCache().clearUser(email);
    if (context.mounted) WelcomeScreen.replaceStack(context);
  }

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

final _navItems = [
  const SiftNavItem(
    icon: CupertinoIcons.house,
    activeIcon: CupertinoIcons.house_fill,
    label: 'Home',
  ),
  const SiftNavItem(
    icon: CupertinoIcons.book,
    activeIcon: CupertinoIcons.book_fill,
    label: 'Library',
  ),
  SiftNavItem(
    icon: CupertinoIcons.bell,
    activeIcon: CupertinoIcons.bell_fill,
    label: 'Alerts',
    badge: NotificationService.instance.unread,
  ),
  const SiftNavItem(
    icon: CupertinoIcons.person,
    activeIcon: CupertinoIcons.person_fill,
    label: 'You',
  ),
];

class _HomeScreenState extends State<HomeScreen> {
  int _tab = 0;
  final _subs = <StreamSubscription<Object?>>[];
  bool _wasOffline = false;

  @override
  void initState() {
    super.initState();
    Session.start();
    _subs.addAll([
      LibraryRepository.instance.problems.listen(_snack),
      ShareIntake.instance.events.listen(_snack),
      ChatService.instance.errors.listen((m) {
        // the chat screen shows its own state; only report from other tabs
        if (mounted && (ModalRoute.of(context)?.isCurrent ?? false)) _snack(m);
      }),
    ]);
    ConnectivityService.instance.addListener(_onNetwork);
    _wasOffline = ConnectivityService.instance.offline;
  }

  @override
  void dispose() {
    for (final s in _subs) {
      s.cancel();
    }
    ConnectivityService.instance.removeListener(_onNetwork);
    super.dispose();
  }

  void _onNetwork() {
    final offline = ConnectivityService.instance.offline;
    if (_wasOffline && !offline) {
      final pending = LibraryRepository.instance.pendingCount;
      _snack(pending > 0 ? 'Back online. Syncing your changes…' : 'Back online');
    }
    _wasOffline = offline;
  }

  void _snack(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  void _select(int i) {
    if (i == _tab) return;
    Haptics.selection();
    setState(() => _tab = i);
  }

  @override
  Widget build(BuildContext context) {
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.dark.copyWith(
        statusBarColor: Colors.transparent,
        systemNavigationBarColor: SiftColors.canvas,
        systemNavigationBarIconBrightness: Brightness.dark,
      ),
      child: Scaffold(
        extendBody: true,
        body: SiftBackdrop(
          child: Stack(
            children: [
              IndexedStack(
                index: _tab,
                children: [
                  HomeTab(onOpenTab: _select),
                  const LibraryTab(),
                  const NotificationsScreen(asTab: true),
                  const ProfileTab(),
                ],
              ),
              const Positioned(left: 0, right: 0, top: 0, child: OfflineBanner()),
            ],
          ),
        ),
        bottomNavigationBar: SiftBottomNav(
          items: _navItems,
          index: _tab,
          onSelect: _select,
          centerLabel: 'Quick save',
          centerIcon: CupertinoIcons.plus,
          onCenterTap: () {
            Haptics.selection();
            showSaveLinkSheet(context);
          },
        ),
      ),
    );
  }
}
