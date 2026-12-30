import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../theme/sift_theme.dart';
import '../widgets/sift_ui.dart';
import 'auth/auth_flow.dart';

/// First screen for signed-out users: what Sift is, in three steps,
/// then "Get started" / "Log in".
class WelcomeScreen extends StatelessWidget {
  const WelcomeScreen({super.key});

  /// Clears the stack and lands on welcome (e.g. after sign-out).
  static void replaceStack(BuildContext context) {
    Navigator.of(context).pushAndRemoveUntil(
      PageRouteBuilder<void>(
        transitionDuration: const Duration(milliseconds: 450),
        pageBuilder: (_, _, _) => const WelcomeScreen(),
        transitionsBuilder: (_, a, _, child) =>
            FadeTransition(opacity: a, child: child),
      ),
      (_) => false,
    );
  }

  void _openAuth(BuildContext context) {
    HapticFeedback.selectionClick();
    Navigator.of(context).push(CupertinoPageRoute<void>(builder: (_) => const AuthFlow()));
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
        body: SiftBackdrop(
          child: SafeArea(
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 520),
                child: Column(
                  children: [
                    Expanded(
                      child: ListView(
                        padding: const EdgeInsets.fromLTRB(
                            SiftSpace.lg, SiftSpace.lg, SiftSpace.lg, SiftSpace.md),
                        children: [
                          const Center(child: SiftWordmark(height: 44)),
                          const SizedBox(height: SiftSpace.xxl),
                          Text(
                            'Keep what matters.',
                            textAlign: TextAlign.center,
                            style: SiftText.headlineXlMobile,
                          ),
                          const SizedBox(height: SiftSpace.sm),
                          Text(
                            'Sift saves the posts, videos and articles you find, '
                            'gives you the key points, and keeps them easy to '
                            'find later.',
                            textAlign: TextAlign.center,
                            style: SiftText.bodyLg.copyWith(
                              color: SiftColors.textSecondary,
                            ),
                          ),
                          const SizedBox(height: SiftSpace.xl),
                          const GlassPanel(
                            radius: BorderRadius.all(Radius.circular(SiftRadii.card)),
                            fill: Color(0x99FFFFFF),
                            padding: EdgeInsets.symmetric(horizontal: 20, vertical: 8),
                            child: Column(
                              children: [
                                _Point(
                                  icon: CupertinoIcons.square_arrow_down,
                                  title: 'Save from any app',
                                  body: 'Share to Sift from Instagram, TikTok, '
                                      'YouTube or your browser.',
                                ),
                                _Divider(),
                                _Point(
                                  icon: CupertinoIcons.text_alignleft,
                                  title: 'Get the key points',
                                  body: 'Each save becomes a short, clear summary.',
                                ),
                                _Divider(),
                                _Point(
                                  icon: CupertinoIcons.search,
                                  title: 'Find it, or just ask',
                                  body: 'Search your library or ask Sift a question.',
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(
                          SiftSpace.lg, SiftSpace.xs, SiftSpace.lg, 0),
                      child: PressScale(
                        child: FilledButton(
                          onPressed: () => _openAuth(context),
                          child: const Text('Get started'),
                        ),
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.only(top: 4, bottom: 8),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Text(
                            'Already have an account?',
                            style: SiftText.bodyMd.copyWith(
                              color: SiftColors.textSecondary,
                            ),
                          ),
                          TextButton(
                            onPressed: () => _openAuth(context),
                            style: TextButton.styleFrom(
                              foregroundColor: SiftColors.goldDeep,
                              padding: const EdgeInsets.symmetric(horizontal: 6),
                            ),
                            child: const Text('Log in'),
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
      ),
    );
  }
}

class _Point extends StatelessWidget {
  const _Point({required this.icon, required this.title, required this.body});
  final IconData icon;
  final String title;
  final String body;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 14),
      child: Row(
        children: [
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              color: SiftColors.goldHighlight.withValues(alpha: 0.7),
              borderRadius: BorderRadius.circular(SiftRadii.badge),
            ),
            child: Icon(icon, size: 22, color: SiftColors.goldDeep),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: SiftText.titleSm),
                const SizedBox(height: 2),
                Text(
                  body,
                  style: SiftText.bodyMd.copyWith(color: SiftColors.textSecondary),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _Divider extends StatelessWidget {
  const _Divider();

  @override
  Widget build(BuildContext context) =>
      const Divider(height: 0.5, thickness: 0.5, indent: 58);
}
