import 'package:flutter/material.dart';

import '../api/models.dart';
import '../screens/profile/plan_screen.dart';
import '../theme/sift_theme.dart';

/// Shows an API failure as a snackbar. Quota and plan-limit errors
/// (429 daily_quota, 403 plan_limit) get a "See plans" button.
void showApiError(BuildContext context, Object error) {
  final messenger = ScaffoldMessenger.maybeOf(context);
  if (messenger == null) return;
  final e = error is ApiException ? error : null;
  final message = e?.message ?? 'Something went wrong. Please try again.';
  messenger
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(
      content: Text(message),
      duration: Duration(seconds: e?.isPlanLimit ?? false ? 6 : 4),
      action: (e?.isPlanLimit ?? false)
          ? SnackBarAction(
              label: 'See plans',
              textColor: SiftColors.goldMid,
              onPressed: () => PlanScreen.open(context),
            )
          : null,
    ));
}

void showMessage(BuildContext context, String message, {SnackBarAction? action, Duration? duration}) {
  ScaffoldMessenger.maybeOf(context)
    ?..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(
      content: Text(message),
      action: action,
      duration: duration ?? const Duration(seconds: 4),
    ));
}
