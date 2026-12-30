import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:sift/api/backend.dart';
import 'package:sift/api/local_store.dart';
import 'package:sift/api/fake_sift_api.dart';
import 'package:sift/api/models.dart' show CodePurpose;
import 'package:sift/main.dart';
import 'package:sift/screens/auth/auth_widgets.dart';
import 'package:sift/screens/home/profile_tab.dart';
import 'package:sift/screens/home_screen.dart';
import 'package:sift/screens/splash_screen.dart';
import 'package:sift/screens/welcome_screen.dart';
import 'package:sift/services/auth_service.dart';
import 'package:sift/services/chat_formatting.dart';
import 'package:sift/services/chat_service.dart';
import 'package:sift/services/connectivity_service.dart';
import 'package:sift/services/library_repository.dart';
import 'package:sift/services/session.dart';
import 'package:sift/services/library_service.dart';
import 'package:sift/state/providers.dart';

/// Local service that remembers the last code it "emailed".
class _TestAuth extends LocalAuthService {
  String? lastCode;

  @override
  Future<OtpTicket> sendOtp(String email, {CodePurpose purpose = CodePurpose.register}) async {
    final t = await super.sendOtp(email, purpose: purpose);
    lastCode = t.debugCode;
    return t;
  }
}

/// Pumps frames for [ms] (pumpAndSettle never settles: the glow drifts
/// forever and the resend timer ticks).
Future<void> pumpFor(WidgetTester tester, int ms) async {
  for (var t = 0; t < ms; t += 50) {
    await tester.pump(const Duration(milliseconds: 50));
  }
}

// 2400ms minimum hold + 1000ms chevron reveal, with some slack.
Future<void> passSplash(WidgetTester tester) => pumpFor(tester, 3600);

/// The in-memory API, shared by every service (like the real server).
late FakeSiftApi fakeApi;

/// The app on the in-memory API with no simulated network delay.
Widget app() {
  Backend.api = fakeApi;
  ChatService.revealStep = Duration.zero;
  ConnectivityService.probeServer = false;
  LocalStore.useDisk = false;
  LibraryRepository.prefetchThumbnails = false;
  LibraryRepository.pollProcessing = false;
  ConnectivityService.instance.setForTest(true);
  return SiftApp(overrides: [apiProvider.overrideWithValue(fakeApi)]);
}

/// Fields are found by their hint text (labels sit above them).
Finder field(String hint) => find.widgetWithText(TextField, hint);

Finder otpInput([int index = 0]) => find
    .descendant(of: find.byType(OtpField), matching: find.byType(TextField))
    .at(index);

Finder button(String label) => find.widgetWithText(FilledButton, label);

Future<void> tapButton(WidgetTester tester, String label) async {
  await tester.ensureVisible(button(label));
  await tester.pump();
  await tester.tap(button(label));
}

void main() {
  late _TestAuth auth;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    auth = _TestAuth();
    AuthService.instance = auth;
    fakeApi = FakeSiftApi(latency: Duration.zero);
  });

  // not awaited: its futures belong to the finished test's fake-async zone
  tearDown(() {
    Session.end();
  });

  Future<void> enterEmail(WidgetTester tester, String email) async {
    await tester.enterText(field('name@example.com'), email);
    await tapButton(tester, 'Continue');
    await pumpFor(tester, 600);
  }

  Future<void> createAccount(WidgetTester tester, {bool skipSetup = true}) async {
    await tester.tap(find.text('Get started'));
    await pumpFor(tester, 600);

    // email step: the field already has focus, and is validated
    expect(find.text("What's your email?"), findsOneWidget);
    tester.testTextInput.enterText('not-an-email');
    await tester.pump();
    expect(
      tester.widget<TextField>(field('name@example.com')).controller!.text,
      'not-an-email',
    );
    await tapButton(tester, 'Continue');
    await pumpFor(tester, 200);
    expect(find.text('Enter a valid email address.'), findsOneWidget);
    await enterEmail(tester, 'ali@example.com');

    // unknown email -> create account
    expect(find.text('Create your account'), findsOneWidget);
    expect(find.text('ali@example.com'), findsOneWidget);
    await tester.enterText(field('Your name'), 'Ali 2nd!');
    await tester.pump();
    expect(tester.widget<TextField>(field('Your name')).controller!.text, 'Ali nd');
    await tester.enterText(field('Your name'), 'Ali Khan');
    await tester.enterText(field('At least 8 characters'), 'secret');
    await tester.pump();
    expect(tester.widget<FilledButton>(button('Create account')).onPressed, isNull);
    await tester.enterText(field('At least 8 characters'), 'secret123');
    await tester.pump();
    await tapButton(tester, 'Create account');
    await pumpFor(tester, 1100);

    // verification card
    expect(find.text('Verification code'), findsOneWidget);
    await tester.enterText(otpInput(), '000000' == auth.lastCode ? '111111' : '000000');
    await pumpFor(tester, 600);
    expect(find.textContaining("isn't right"), findsOneWidget);
    await tester.enterText(otpInput(), auth.lastCode!);
    await pumpFor(tester, 1200);

    // new accounts go through setup first
    expect(find.text('What do you usually save?'), findsOneWidget);
    if (skipSetup) {
      await tester.ensureVisible(find.text('Skip for now'));
      await tester.pump();
      await tester.tap(find.text('Skip for now'));
      await pumpFor(tester, 900);
    }
  }

  Future<void> openTab(WidgetTester tester, String key) async {
    await tester.tap(find.byKey(ValueKey(key)));
    await pumpFor(tester, 400);
  }

  Future<void> signOut(WidgetTester tester) async {
    await openTab(tester, 'nav-You');
    await tester.scrollUntilVisible(
      find.text('Sign out'),
      300,
      scrollable: find
          .descendant(of: find.byType(ProfileTab), matching: find.byType(Scrollable))
          .first,
    );
    await tester.pump();
    await tester.tap(find.text('Sign out'));
    await pumpFor(tester, 500);
    expect(find.text('Sign out of Sift?'), findsOneWidget);
    await tester.tap(find.text('Sign out').last);
    await pumpFor(tester, 800);
    expect(find.byType(WelcomeScreen), findsOneWidget);
  }

  testWidgets('cold start shows splash first, then welcome when signed out',
      (tester) async {
    await tester.pumpWidget(app());
    expect(find.byType(SplashScreen), findsOneWidget);
    expect(find.byType(WelcomeScreen), findsNothing);

    await passSplash(tester);
    expect(find.byType(SplashScreen), findsNothing);
    expect(find.text('Keep what matters.'), findsOneWidget);
    expect(find.text('Get started'), findsOneWidget);
    expect(find.text('Log in'), findsOneWidget);
  });

  testWidgets('new user: email, name + password, code -> home; then log in',
      (tester) async {
    await tester.pumpWidget(app());
    await passSplash(tester);

    await createAccount(tester);
    expect(find.byType(HomeScreen), findsOneWidget);
    expect(find.text('Hi, Ali'), findsWidgets);
    await signOut(tester);

    // known email (any case/spacing) -> password step, wrong then right
    await tester.tap(find.text('Log in'));
    await pumpFor(tester, 600);
    await enterEmail(tester, 'ALI@example.com ');
    expect(find.text('Welcome back'), findsOneWidget);
    await tester.enterText(field('Your password'), 'wrongpass1');
    await tester.pump();
    await tapButton(tester, 'Log in');
    await pumpFor(tester, 700);
    expect(find.text('Incorrect password. Try again.'), findsOneWidget);
    await tester.enterText(field('Your password'), 'secret123');
    await tester.pump();
    await tapButton(tester, 'Log in');
    await pumpFor(tester, 900);
    expect(find.text('Hi, Ali'), findsWidgets);
  });

  testWidgets('existing user can sign in with a one-time code', (tester) async {
    await tester.pumpWidget(app());
    await passSplash(tester);
    await createAccount(tester);
    await signOut(tester);

    await tester.tap(find.text('Log in'));
    await pumpFor(tester, 600);
    await enterEmail(tester, 'ali@example.com');
    await tester.tap(find.text('Use a one-time code instead'));
    await pumpFor(tester, 1100);
    expect(find.text('Verification code'), findsOneWidget);
    await tester.enterText(otpInput(), auth.lastCode!);
    await pumpFor(tester, 1000);
    expect(find.text('Hi, Ali'), findsWidgets);
  });

  testWidgets('forgot password: code + new password signs in', (tester) async {
    await tester.pumpWidget(app());
    await passSplash(tester);
    await createAccount(tester);
    await signOut(tester);

    await tester.tap(find.text('Log in'));
    await pumpFor(tester, 600);
    await enterEmail(tester, 'ali@example.com');
    await tester.ensureVisible(find.text('Forgot password?'));
    await tester.pump();
    await tester.tap(find.text('Forgot password?'));
    await pumpFor(tester, 600);
    expect(find.text('Reset your password'), findsOneWidget);
    await tapButton(tester, 'Send recovery code');
    await pumpFor(tester, 1100);

    await tester.enterText(otpInput(), auth.lastCode!);
    await tester.enterText(field('New password'), 'newpass123');
    await tester.enterText(field('Confirm new password'), 'newpass12');
    await tester.pump();
    expect(find.text("Passwords don't match"), findsOneWidget);
    await tester.enterText(field('Confirm new password'), 'newpass123');
    await tester.pump();
    await tapButton(tester, 'Update password & sign in');
    await pumpFor(tester, 1200);
    expect(find.text('Hi, Ali'), findsWidgets);

    // the new password works, the old one doesn't
    await signOut(tester);
    await tester.tap(find.text('Log in'));
    await pumpFor(tester, 600);
    await enterEmail(tester, 'ali@example.com');
    await tester.enterText(field('Your password'), 'secret123');
    await tester.pump();
    await tapButton(tester, 'Log in');
    await pumpFor(tester, 700);
    expect(find.text('Incorrect password. Try again.'), findsOneWidget);
    await tester.enterText(field('Your password'), 'newpass123');
    await tester.pump();
    await tapButton(tester, 'Log in');
    await pumpFor(tester, 900);
    expect(find.text('Hi, Ali'), findsWidgets);
  });

  testWidgets('notifications: header bell opens list, clear all shows caught-up state',
      (tester) async {
    await tester.pumpWidget(app());
    await passSplash(tester);
    await createAccount(tester);

    // Alerts left the bottom nav; the bell lives in the Home header.
    expect(find.byKey(const ValueKey('nav-Alerts')), findsNothing);
    expect(find.byKey(const ValueKey('nav-Ask')), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('home-notifications')));
    await pumpFor(tester, 500);
    expect(find.text('Welcome to Sift'), findsOneWidget);
    expect(find.text('3 unread'), findsOneWidget);
    await tester.tap(find.text('Mark all as read'));
    await pumpFor(tester, 300);
    expect(find.text('3 unread'), findsNothing);

    await tester.tap(find.text('Clear all'));
    await pumpFor(tester, 500);
    expect(find.text('Clear all notifications?'), findsOneWidget);
    await tester.tap(find.text('Clear all').last);
    await pumpFor(tester, 600);
    expect(find.text("You're all caught up"), findsOneWidget);
  });

  testWidgets('Ask Sift: inline prompt starts a chat and shows in history',
      (tester) async {
    await tester.pumpWidget(app());
    await passSplash(tester);
    await createAccount(tester);

    // Home no longer carries a duplicate Chats shortcut.
    expect(find.text('Chats'), findsNothing);

    await openTab(tester, 'nav-Ask');
    expect(find.text('No chats yet'), findsOneWidget);
    expect(find.byTooltip('New chat'), findsNothing);

    await tester.enterText(
      find.byKey(const ValueKey('ask-hub-input')),
      'Remember that I love pasta',
    );
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('ask-hub-submit')));
    await pumpFor(tester, 1200);
    expect(find.text('Remember that I love pasta'), findsWidgets);
    expect(find.textContaining("I'll remember that"), findsOneWidget);
    // the action shows as a chip under the reply
    expect(find.textContaining('Remembered: I love pasta'), findsOneWidget);

    // same conversation remembers the earlier turn
    await tester.enterText(field('Ask Sift…'), 'What did I just ask?');
    await tester.pump();
    await tester.tap(find.byTooltip('Send'));
    await pumpFor(tester, 3000);
    expect(find.textContaining('You asked: “Remember that I love pasta”'), findsOneWidget);

    await tester.tap(find.byIcon(CupertinoIcons.chevron_back));
    await pumpFor(tester, 700);
    await pumpFor(tester, 200);
    expect(find.text('RECENT CHATS'), findsOneWidget);
    expect(find.text('TODAY'), findsOneWidget);
    expect(find.text('Remembered: Love Pasta'), findsOneWidget);
    expect(find.text('Remember that I love pasta'), findsNothing);
    // and it is listed in Memory with a subtle count badge
    expect(find.textContaining('Sift remembers 1 thing about you'), findsOneWidget);
    expect(find.byKey(const ValueKey('memory-count-badge')), findsOneWidget);
    expect(find.text('1 item'), findsOneWidget);
  });

  test('chat formatting strips Markdown and generates concise titles', () {
    expect(
      stripMarkdownForPreview(
        '# Weekly summary\n\n- **Bold point** with `code`\n- [A link](https://example.com)',
      ),
      'Weekly summary Bold point with code A link',
    );
    expect(
      suggestChatTitle(query: 'Remember that I love pasta', reply: "Got it, I'll remember that."),
      'Remembered: Love Pasta',
    );
    expect(suggestChatTitle(query: 'Hi', reply: "Hi! I'm Sift."), 'New conversation');
  });

  testWidgets('setup: answers suggest starter libraries that get created',
      (tester) async {
    await tester.pumpWidget(app());
    await passSplash(tester);
    await createAccount(tester, skipSetup: false);

    await tester.tap(find.text('Recipes'));
    await tester.pump();
    await tapButton(tester, 'Continue');
    await pumpFor(tester, 500);
    expect(find.text('What are you into?'), findsOneWidget);
    await tester.tap(find.text('Travel'));
    await tester.pump();
    await tapButton(tester, 'Continue');
    await pumpFor(tester, 500);
    expect(find.text('Your starter libraries'), findsOneWidget);
    expect(find.text('Recipes'), findsOneWidget);
    expect(find.text('Travel ideas'), findsOneWidget);
    await tapButton(tester, 'Set up my Sift');
    await pumpFor(tester, 1000);
    expect(find.text('Hi, Ali'), findsWidgets);

    // the new categories become Library tabs, and saves are sorted into them
    await openTab(tester, 'nav-Library');
    await pumpFor(tester, 800);
    expect(find.byKey(const ValueKey('tab-Uncategorized')), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('tab-Travel ideas')));
    await pumpFor(tester, 800);
    expect(find.text('How to plan two weeks in Japan on a budget'), findsOneWidget);
    expect(find.text('15-minute creamy garlic pasta'), findsNothing);

    // and their descriptions live in Manage categories
    await tester.tap(find.byTooltip('Manage categories'));
    await pumpFor(tester, 700);
    await tester.tap(find.text('Travel ideas').first);
    await pumpFor(tester, 400);
    expect(find.textContaining('Places I want to visit'), findsOneWidget);
  });

  testWidgets('library: name, then a paragraph about it, then it gets a tab',
      (tester) async {
    await tester.pumpWidget(app());
    await passSplash(tester);
    await createAccount(tester);
    await openTab(tester, 'nav-Library');
    await tester.tap(find.byTooltip('Manage categories'));
    await pumpFor(tester, 700);

    // General always exists and explains itself
    expect(find.textContaining("doesn't fit one of your other libraries"), findsOneWidget);

    await tester.tap(find.byTooltip('New library'));
    await pumpFor(tester, 700);
    expect(find.text('Name your library'), findsOneWidget);
    await tester.enterText(field('e.g. Weekend trips'), 'general');
    await tester.pump();
    await tapButton(tester, 'Next');
    await pumpFor(tester, 300);
    expect(find.textContaining('already have a library'), findsOneWidget);
    await tester.enterText(field('e.g. Weekend trips'), 'Weekend trips');
    await tester.pump();
    await tapButton(tester, 'Next');
    await pumpFor(tester, 600);

    expect(find.text('What should "Weekend trips" save?'), findsOneWidget);
    await tester.enterText(find.byType(TextField).last, 'Short trips.');
    await tester.pump();
    expect(tester.widget<FilledButton>(button('Create library')).onPressed, isNull);
    const about = 'Ideas for short getaways within a few hours of home: walks, '
        'small towns, cafes, cabins and places to stay that would help me plan '
        'a relaxed weekend away.';
    await tester.enterText(find.byType(TextField).last, about);
    await tester.pump();
    await tapButton(tester, 'Create library');
    await pumpFor(tester, 900);

    expect(find.text('Weekend trips'), findsWidgets);
    expect(find.text(about), findsOneWidget);
  });

  test('library names and descriptions are checked before reaching the server', () async {
    final libraries = LibraryService.instance;
    await libraries.load('router@example.com');
    expect(libraries.validate('X', LibraryService.templates.first.description), contains('name'));
    expect(libraries.validate('Recipes', 'Too short.'), contains('20 words'));
    expect(libraries.validate('Recipes', LibraryService.templates.first.description), isNull);
    expect(libraries.validate('general', LibraryService.templates.first.description), contains('already'));
    expect(
      () => libraries.create(name: 'Short', description: 'Too short.'),
      throwsArgumentError,
    );
    libraries.unload();
  });

  testWidgets('cold start with a saved session goes splash -> home',
      (tester) async {
    await tester.pumpWidget(app());
    await passSplash(tester);
    await createAccount(tester);

    // simulate an app restart
    AuthService.instance = _TestAuth();
    await tester.pumpWidget(const SizedBox());
    await tester.pumpWidget(app());
    expect(find.byType(SplashScreen), findsOneWidget);
    await passSplash(tester);
    expect(find.text('Hi, Ali'), findsWidgets);
  });

  testWidgets('editing the email from the password step goes back',
      (tester) async {
    await tester.pumpWidget(app());
    await passSplash(tester);
    await createAccount(tester);
    await signOut(tester);

    await tester.tap(find.text('Log in'));
    await pumpFor(tester, 600);
    await enterEmail(tester, 'ali@example.com');
    expect(find.text('Welcome back'), findsOneWidget);
    await tester.tap(find.text('Edit'));
    await pumpFor(tester, 600);
    expect(find.text("What's your email?"), findsOneWidget);
    await enterEmail(tester, 'sara@example.com');
    expect(find.text('Create your account'), findsOneWidget);
  });

  testWidgets('splash falls back to welcome when startup fails (reduce motion)',
      (tester) async {
    await tester.pumpWidget(MaterialApp(
      home: MediaQuery(
        data: const MediaQueryData(disableAnimations: true),
        child: SplashScreen(
          resolveNext: () async => throw StateError('boom'),
          fallback: () => const Text('fallback'),
        ),
      ),
    ));

    await tester.pump(const Duration(milliseconds: 1000));
    await tester.pump(const Duration(milliseconds: 400));

    expect(tester.takeException(), isA<StateError>());
    expect(find.text('fallback'), findsOneWidget);
    expect(find.byType(SplashScreen), findsNothing);
  });
}
