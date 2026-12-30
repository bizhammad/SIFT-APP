import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;

import 'api/backend.dart';
import 'screens/home_screen.dart';
import 'screens/splash_screen.dart';
import 'screens/welcome_screen.dart';
import 'services/auth_service.dart';
import 'services/connectivity_service.dart';
import 'services/session.dart';
import 'services/share_intake.dart';
import 'state/providers.dart';
import 'theme/sift_theme.dart';

/// Root navigator, for things that happen outside any screen
/// (the server ending the session).
final rootNavigator = GlobalKey<NavigatorState>();
final rootMessenger = GlobalKey<ScaffoldMessengerState>();

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  Backend.wireSessionExpiry();
  Backend.onSessionExpired = _sessionExpired;
  ConnectivityService.instance.start();
  ShareIntake.instance.start();
  runApp(const SiftApp());
}

bool _expiring = false;

/// The refresh token was rejected (password changed elsewhere, signed out
/// everywhere, account deleted): back to the welcome screen.
Future<void> _sessionExpired() async {
  if (_expiring || AuthService.instance.currentUser == null) return;
  _expiring = true;
  try {
    final auth = AuthService.instance;
    if (auth is RemoteAuthService) await auth.expire();
    await Session.end();
    final context = rootNavigator.currentContext;
    if (context != null && context.mounted) WelcomeScreen.replaceStack(context);
    rootMessenger.currentState?.showSnackBar(
      const SnackBar(content: Text('Your session ended. Please sign in again.')),
    );
  } finally {
    _expiring = false;
  }
}

class SiftApp extends StatelessWidget {
  const SiftApp({super.key, this.overrides = const []});

  /// Provider overrides (tests swap the API here).
  final List<Override> overrides;

  @override
  Widget build(BuildContext context) {
    return ProviderScope(
      overrides: overrides,
      // failed requests surface to the UI instead of retrying silently
      retry: (_, _) => null,
      child: const _App(),
    );
  }
}

class _App extends ConsumerWidget {
  const _App();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final themeMode = ref.watch(appSettingsProvider.select((s) => s.themeMode));
    return MaterialApp(
      navigatorKey: rootNavigator,
      scaffoldMessengerKey: rootMessenger,
      debugShowCheckedModeBanner: false,
      title: 'SIFT',
      color: SiftColors.canvas,
      theme: buildSiftTheme(),
      // DESIGN.md defines only the light "Warm Cream" palette, so dark mode
      // uses it too until a dark palette exists.
      darkTheme: buildSiftTheme(),
      themeMode: themeMode,
      scrollBehavior: const SiftScrollBehavior(),
      // The animated splash is always the first screen; it decides where
      // to go once the saved session has been checked. A saved session opens
      // the on-device library, so this works offline too.
      home: SplashScreen(
        resolveNext: () async {
          final user = await AuthService.instance.restoreSession();
          if (user == null) return const WelcomeScreen();
          await Session.start();
          return const HomeScreen();
        },
        fallback: () => const WelcomeScreen(),
      ),
    );
  }
}
