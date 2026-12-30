import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../api/models.dart';
import '../../state/providers.dart';
import '../../theme/sift_theme.dart';
import '../../widgets/api_errors.dart';
import '../../widgets/ios.dart';
import '../../widgets/sift_ui.dart';
import '../auth/auth_widgets.dart';

/// Current + new + confirm → POST /auth/change-password.
class ChangePasswordScreen extends ConsumerStatefulWidget {
  const ChangePasswordScreen({super.key});

  @override
  ConsumerState<ChangePasswordScreen> createState() => _ChangePasswordScreenState();
}

class _ChangePasswordScreenState extends ConsumerState<ChangePasswordScreen> {
  final _current = TextEditingController();
  final _next = TextEditingController();
  final _confirm = TextEditingController();
  String? _error;
  bool _busy = false;

  @override
  void dispose() {
    _current.dispose();
    _next.dispose();
    _confirm.dispose();
    super.dispose();
  }

  bool get _valid =>
      _current.text.isNotEmpty &&
      PasswordRules(_next.text).ok &&
      _next.text == _confirm.text &&
      _next.text != _current.text;

  Future<void> _submit() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await ref.read(apiProvider).changePassword(current: _current.text, next: _next.text);
      if (!mounted) return;
      Haptics.light();
      final messenger = ScaffoldMessenger.of(context);
      Navigator.of(context).pop();
      messenger.showSnackBar(const SnackBar(
        content: Text('Password changed. Other devices have been signed out.'),
      ));
    } on ApiException catch (e) {
      if (!mounted) return;
      if (e.isPlanLimit) {
        showApiError(context, e);
      } else {
        setState(() => _error = e.message);
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final mismatch = _confirm.text.isNotEmpty && _confirm.text != _next.text;
    final same = _next.text.isNotEmpty && _next.text == _current.text;
    return Scaffold(
      body: SiftBackdrop(
        child: LargeTitlePage(
          title: 'Password',
          previousPageTitle: 'Profile',
          slivers: [
            SliverPadding(
              padding: const EdgeInsets.symmetric(horizontal: SiftSpace.margin),
              sliver: SliverList.list(children: [
                Text(
                  "Changing your password signs you out on your other devices.",
                  style: SiftText.bodyMd.copyWith(color: SiftColors.textSecondary),
                ),
                const SizedBox(height: SiftSpace.lg),
                const FieldLabel('Current password'),
                PasswordField(
                  controller: _current,
                  hint: 'Current password',
                  textInputAction: TextInputAction.next,
                  autofillHints: const [AutofillHints.password],
                  onChanged: (_) => setState(() {}),
                ),
                const SizedBox(height: SiftSpace.md),
                const FieldLabel('New password'),
                PasswordField(
                  controller: _next,
                  hint: 'At least 8 characters',
                  textInputAction: TextInputAction.next,
                  autofillHints: const [AutofillHints.newPassword],
                  errorText: same ? 'Choose a password you haven\'t used here.' : null,
                  onChanged: (_) => setState(() {}),
                ),
                const SizedBox(height: SiftSpace.xs),
                StrengthMeter(password: _next.text),
                const SizedBox(height: SiftSpace.md),
                const FieldLabel('Confirm new password'),
                PasswordField(
                  controller: _confirm,
                  hint: 'Repeat new password',
                  autofillHints: const [AutofillHints.newPassword],
                  errorText: mismatch ? "Passwords don't match." : null,
                  onChanged: (_) => setState(() {}),
                  onSubmitted: (_) => _valid ? _submit() : null,
                ),
                if (_error != null) ...[
                  const SizedBox(height: SiftSpace.sm),
                  InlineError(message: _error!),
                ],
                const SizedBox(height: SiftSpace.lg),
                PrimaryButton(
                  label: 'Change password',
                  arrow: false,
                  loading: _busy,
                  onPressed: _valid ? _submit : null,
                ),
              ]),
            ),
          ],
        ),
      ),
    );
  }
}
