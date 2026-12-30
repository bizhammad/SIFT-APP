import 'package:android_intent_plus/android_intent.dart';
import 'package:android_intent_plus/flag.dart';
import 'package:flutter/foundation.dart';
import 'package:url_launcher/url_launcher.dart';

/// Opens the user's mailbox so they can grab their code.
///
/// - Android: the default mail app (Gmail on most phones), else Gmail web
/// - iOS: Gmail app if installed, then Apple Mail, else Gmail web
/// - Web / desktop: Gmail in the browser
///
/// Returns false if nothing could be opened.
Future<bool> openMailbox() async {
  final gmailWeb = Uri.parse('https://mail.google.com/mail/u/0/#inbox');

  if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) {
    const intents = [
      // inbox of the default email app
      AndroidIntent(
        action: 'android.intent.action.MAIN',
        category: 'android.intent.category.APP_EMAIL',
        flags: [Flag.FLAG_ACTIVITY_NEW_TASK],
      ),
      // Gmail specifically
      AndroidIntent(
        action: 'android.intent.action.MAIN',
        category: 'android.intent.category.LAUNCHER',
        package: 'com.google.android.gm',
        flags: [Flag.FLAG_ACTIVITY_NEW_TASK],
      ),
    ];
    for (final intent in intents) {
      try {
        if (await intent.canResolveActivity() ?? false) {
          await intent.launch();
          return true;
        }
      } catch (_) {}
    }
  }

  if (!kIsWeb && defaultTargetPlatform == TargetPlatform.iOS) {
    for (final uri in [Uri.parse('googlegmail://'), Uri.parse('message://')]) {
      try {
        if (await launchUrl(uri, mode: LaunchMode.externalApplication)) {
          return true;
        }
      } catch (_) {}
    }
  }

  try {
    return await launchUrl(
      gmailWeb,
      mode: kIsWeb
          ? LaunchMode.platformDefault
          : LaunchMode.externalApplication,
      webOnlyWindowName: '_blank',
    );
  } catch (_) {
    return false;
  }
}
