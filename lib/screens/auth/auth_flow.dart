import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../api/models.dart' show CodePurpose;
import '../../services/auth_service.dart';
import '../../theme/sift_theme.dart';
import '../../widgets/sift_ui.dart';
import '../home_screen.dart';
import '../onboarding/setup_flow.dart';
import 'auth_widgets.dart';

enum _Step { email, password, create, code, reset }

/// Email first: known emails go to the password step (or a one-time code,
/// or a password reset); new emails go to "Create your account", which
/// ends with a verification code.
class AuthFlow extends StatefulWidget {
  const AuthFlow({super.key, this.initialEmail});

  final String? initialEmail;

  @override
  State<AuthFlow> createState() => _AuthFlowState();
}

class _AuthFlowState extends State<AuthFlow> {
  static final _namePattern = RegExp(r'^\p{L}+( \p{L}+)*$', unicode: true);

  _Step _step = _Step.email;
  bool _forward = true;
  bool _busy = false;

  late final _email = TextEditingController(text: widget.initialEmail);
  final _password = TextEditingController();
  final _name = TextEditingController();
  final _newPassword = TextEditingController();

  String? _emailError;
  String? _passwordError;
  String? _createError;
  String? _codeError;
  OtpTicket? _signupTicket;
  OtpTicket? _codeTicket;
  final _createScroll = ScrollController();

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    _name.dispose();
    _newPassword.dispose();
    _createScroll.dispose();
    super.dispose();
  }

  String get _emailText => LocalAuthService.normalize(_email.text);
  String get _nameText => _name.text.trim();
  bool get _nameValid => _nameText.length >= 2 && _namePattern.hasMatch(_nameText);

  void _goTo(_Step step) {
    setState(() {
      _forward = step.index > _step.index;
      _step = step;
    });
  }

  void _back() {
    if (_busy) return;
    switch (_step) {
      case _Step.email:
        Navigator.of(context).pop();
      case _Step.password:
      case _Step.create:
        _goTo(_Step.email);
      case _Step.code:
      case _Step.reset:
        _goTo(_Step.password);
    }
  }

  void _editEmail() {
    _signupTicket = null;
    _goTo(_Step.email);
  }

  Future<void> _continueWithEmail() async {
    if (!emailPattern.hasMatch(_emailText)) {
      setState(() => _emailError = 'Enter a valid email address.');
      return;
    }
    setState(() {
      _busy = true;
      _emailError = null;
    });
    try {
      final known = await AuthService.instance.isRegistered(_emailText);
      if (!mounted) return;
      _password.clear();
      _passwordError = null;
      _createError = null;
      _signupTicket = null;
      _goTo(known ? _Step.password : _Step.create);
    } on AuthException catch (e) {
      if (mounted) setState(() => _emailError = e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _signInWithPassword() async {
    if (_password.text.isEmpty) return;
    setState(() {
      _busy = true;
      _passwordError = null;
    });
    try {
      await AuthService.instance.signInWithPassword(_emailText, _password.text);
      if (mounted) HomeScreen.replaceStack(context);
    } on AuthException catch (e) {
      if (mounted) setState(() => _passwordError = e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _useCode() async {
    setState(() {
      _busy = true;
      _codeError = null;
    });
    try {
      _codeTicket = await AuthService.instance.sendOtp(_emailText, purpose: CodePurpose.login);
      if (mounted) _goTo(_Step.code);
    } on AuthException catch (e) {
      if (mounted) setState(() => _codeError = e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _createAccount() async {
    setState(() {
      _busy = true;
      _createError = null;
    });
    try {
      _signupTicket = await AuthService.instance.sendOtp(_emailText);
      if (!mounted) return;
      setState(() {});
      // bring the verification card into view
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (_createScroll.hasClients) {
          _createScroll.animateTo(
            _createScroll.position.maxScrollExtent,
            duration: const Duration(milliseconds: 450),
            curve: Curves.easeOutCubic,
          );
        }
      });
    } on AuthException catch (e) {
      if (mounted) setState(() => _createError = e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _finishCodeSignIn() async {
    await AuthService.instance.signInWithOtp(_emailText);
    if (mounted) HomeScreen.replaceStack(context);
  }

  Future<void> _finishSignUp() async {
    if (!_nameValid || !PasswordRules(_newPassword.text).ok) {
      throw const AuthException('Check your name and password above.');
    }
    await AuthService.instance.signUp(
      name: _nameText,
      email: _emailText,
      password: _newPassword.text,
    );
    // new accounts get a short personalised setup before Home
    if (mounted) SetupFlow.replaceStack(context);
  }

  @override
  Widget build(BuildContext context) {
    return StepFlow(
      stepKey: _step,
      forward: _forward,
      canPop: _step == _Step.email && !_busy,
      onBack: _back,
      chip: switch (_step) {
        _Step.email => 'Sift',
        _Step.password || _Step.create || _Step.code => 'Sift ID',
        _Step.reset => 'Secure reset',
      },
      child: switch (_step) {
        _Step.email => _emailStep(),
        _Step.password => _passwordStep(),
        _Step.create => _createStep(),
        _Step.code => StepBody(children: [
            VerifyCard(
              ticket: _codeTicket!,
              onResend: () => AuthService.instance.sendOtp(_emailText, purpose: CodePurpose.login),
              onVerified: _finishCodeSignIn,
            ),
          ]),
        _Step.reset => ResetPasswordStep(email: _emailText),
      },
    );
  }

  Widget _emailStep() {
    return StepBody(children: [
      Row(
        children: [
          const IconTile(icon: Icons.auto_stories_outlined, size: 44),
          const SizedBox(width: SiftSpace.sm),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'CHAPTER 01',
                  style: SiftText.labelSm.copyWith(color: SiftColors.goldDeep),
                ),
                const SizedBox(height: 2),
                Text(
                  'Quiet synthesis awaits your curiosity.',
                  style: SiftText.bodySm.copyWith(color: SiftColors.textSecondary),
                ),
              ],
            ),
          ),
        ],
      ),
      const SizedBox(height: SiftSpace.md),
      AuthCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const TagPill(icon: Icons.key_rounded, label: 'Sign in or sign up'),
            const SizedBox(height: SiftSpace.sm),
            Text("What's your email?", style: SiftText.headlineLg),
            const SizedBox(height: 6),
            Text(
              'Enter your email to sign in or create your personal Sift space.',
              style: SiftText.bodyMd.copyWith(color: SiftColors.textSecondary),
            ),
            const SizedBox(height: SiftSpace.lg),
            const FieldLabel('Email address'),
            SiftTextField(
              controller: _email,
              hint: 'name@example.com',
              icon: Icons.alternate_email_rounded,
              autofocus: true,
              keyboardType: TextInputType.emailAddress,
              autofillHints: const [AutofillHints.email, AutofillHints.username],
              textInputAction: TextInputAction.next,
              errorText: _emailError,
              onChanged: (_) {
                if (_emailError != null) setState(() => _emailError = null);
              },
              onSubmitted: (_) => _continueWithEmail(),
            ),
            const DotNote("New here? We'll send a 6-digit code to confirm it's you."),
            const SizedBox(height: SiftSpace.lg),
            PrimaryButton(
              label: 'Continue',
              loading: _busy,
              onPressed: _continueWithEmail,
            ),
          ],
        ),
      ),
      const SizedBox(height: SiftSpace.lg),
      Text(
        "By continuing, you agree to Sift's Terms of Service and Privacy Policy.",
        textAlign: TextAlign.center,
        style: SiftText.bodySm.copyWith(color: SiftColors.textSecondary),
      ),
    ]);
  }

  Widget _passwordStep() {
    return StepBody(children: [
      const Center(child: _Avatar()),
      const SizedBox(height: SiftSpace.lg),
      AuthCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            EmailPill(email: _emailText, onEdit: _editEmail),
            const SizedBox(height: SiftSpace.lg),
            Text(
              'Welcome back',
              textAlign: TextAlign.center,
              style: SiftText.headlineLg,
            ),
            const SizedBox(height: 6),
            Text(
              'Enter your password to unlock your quiet space.',
              textAlign: TextAlign.center,
              style: SiftText.bodyMd.copyWith(color: SiftColors.textSecondary),
            ),
            const SizedBox(height: SiftSpace.lg),
            const FieldLabel('Password'),
            AutofillGroup(
              child: PasswordField(
                controller: _password,
                hint: 'Your password',
                autofocus: true,
                errorText: _passwordError,
                onChanged: (_) => setState(() => _passwordError = null),
                onSubmitted: (_) => _signInWithPassword(),
              ),
            ),
            const SizedBox(height: SiftSpace.lg),
            PrimaryButton(
              label: 'Log in',
              loading: _busy,
              onPressed: _password.text.isEmpty ? null : _signInWithPassword,
            ),
            const SizedBox(height: SiftSpace.md),
            Container(
              padding: const EdgeInsets.symmetric(vertical: 4),
              decoration: BoxDecoration(
                color: SiftColors.goldHighlight.withValues(alpha: 0.3),
                borderRadius: BorderRadius.circular(SiftRadii.field),
              ),
              child: Column(
                children: [
                  TextButton.icon(
                    onPressed: _busy ? null : _useCode,
                    icon: const SparkleMark(size: 16),
                    label: Text(
                      'Use a one-time code instead',
                      style: SiftText.labelLg.copyWith(
                        color: SiftColors.text,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  TextButton(
                    onPressed: _busy ? null : () => _goTo(_Step.reset),
                    style: TextButton.styleFrom(
                      foregroundColor: SiftColors.textSecondary,
                    ),
                    child: const Text('Forgot password?'),
                  ),
                ],
              ),
            ),
            if (_codeError != null) InlineError(message: _codeError!),
          ],
        ),
      ),
    ]);
  }

  Widget _createStep() {
    final rules = PasswordRules(_newPassword.text);
    final canCreate = _nameValid && rules.ok;

    return StepBody(controller: _createScroll, children: [
      AuthCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            EmailPill(email: _emailText, onEdit: _editEmail),
            const SizedBox(height: SiftSpace.lg),
            Text('Create your account', style: SiftText.headlineLg),
            const SizedBox(height: 6),
            Text(
              'Begin your curated synthesis journey.',
              style: SiftText.bodyMd.copyWith(color: SiftColors.textSecondary),
            ),
            const SizedBox(height: SiftSpace.lg),
            const FieldLabel('Full name'),
            SiftTextField(
              controller: _name,
              hint: 'Your name',
              icon: Icons.person_outline_rounded,
              autofocus: true,
              textCapitalization: TextCapitalization.words,
              autofillHints: const [AutofillHints.name],
              textInputAction: TextInputAction.next,
              inputFormatters: [
                // letters only (any language), single spaces between words
                FilteringTextInputFormatter.allow(RegExp(r'[\p{L} ]', unicode: true)),
                FilteringTextInputFormatter.deny(RegExp(r'^ ')),
                FilteringTextInputFormatter.deny(RegExp(r'  '), replacementString: ' '),
                LengthLimitingTextInputFormatter(60),
              ],
              onChanged: (_) => setState(() {}),
            ),
            const SizedBox(height: SiftSpace.md),
            const FieldLabel('Create password'),
            AutofillGroup(
              child: PasswordField(
                controller: _newPassword,
                hint: 'At least 8 characters',
                autofillHints: const [AutofillHints.newPassword],
                onChanged: (_) => setState(() {}),
                onSubmitted: (_) {
                  if (canCreate && _signupTicket == null) _createAccount();
                },
              ),
            ),
            StrengthMeter(password: _newPassword.text),
            const SizedBox(height: SiftSpace.lg),
            if (_signupTicket == null)
              PrimaryButton(
                label: 'Create account',
                loading: _busy,
                onPressed: canCreate ? _createAccount : null,
              )
            else
              const DotNote(
                'Almost there. Enter the code we emailed you below.',
                color: SiftColors.success,
              ),
            if (_createError != null) InlineError(message: _createError!),
          ],
        ),
      ),
      if (_signupTicket != null) ...[
        const SizedBox(height: SiftSpace.md),
        VerifyCard(
          ticket: _signupTicket!,
          onResend: () => AuthService.instance.sendOtp(_emailText),
          onVerified: _finishSignUp,
        ),
      ],
    ]);
  }
}

/// Generic avatar with a verified badge (the user isn't known yet).
class _Avatar extends StatelessWidget {
  const _Avatar();

  @override
  Widget build(BuildContext context) {
    return SizedBox.square(
      dimension: 76,
      child: Stack(
        children: [
          Container(
            padding: const EdgeInsets.all(3),
            decoration: const BoxDecoration(
              shape: BoxShape.circle,
              gradient: SiftGradients.gold,
            ),
            child: Container(
              decoration: const BoxDecoration(
                shape: BoxShape.circle,
                color: SiftColors.surfaceCream,
              ),
              alignment: Alignment.center,
              child: const Icon(Icons.person_rounded,
                  size: 38, color: SiftColors.goldDeep),
            ),
          ),
          Positioned(
            right: 0,
            bottom: 0,
            child: Container(
              width: 24,
              height: 24,
              decoration: BoxDecoration(
                color: SiftColors.success,
                shape: BoxShape.circle,
                border: Border.all(color: SiftColors.canvas, width: 2),
              ),
              child: const Icon(Icons.check_rounded, size: 14, color: Colors.white),
            ),
          ),
        ],
      ),
    );
  }
}

/// "Reset your password": email → recovery code → new password → signed in.
class ResetPasswordStep extends StatefulWidget {
  const ResetPasswordStep({super.key, required this.email});
  final String email;

  @override
  State<ResetPasswordStep> createState() => _ResetPasswordStepState();
}

class _ResetPasswordStepState extends State<ResetPasswordStep>
    with ResendCountdown {
  late final _email = TextEditingController(text: widget.email);
  final _code = TextEditingController();
  final _password = TextEditingController();
  final _confirm = TextEditingController();
  OtpTicket? _ticket;
  bool _sending = false;
  bool _saving = false;
  String? _emailError;
  String? _error;

  @override
  void dispose() {
    _email.dispose();
    _code.dispose();
    _password.dispose();
    _confirm.dispose();
    super.dispose();
  }

  String get _emailText => LocalAuthService.normalize(_email.text);

  Future<void> _send() async {
    if (!emailPattern.hasMatch(_emailText)) {
      setState(() => _emailError = 'Enter a valid email address.');
      return;
    }
    setState(() {
      _sending = true;
      _emailError = null;
      _error = null;
    });
    try {
      if (!await AuthService.instance.isRegistered(_emailText)) {
        setState(() => _emailError = "We couldn't find an account with that email.");
        return;
      }
      final t = await AuthService.instance.sendOtp(_emailText, purpose: CodePurpose.reset);
      if (!mounted) return;
      _code.clear();
      setState(() => _ticket = t);
      startCountdown(t.resendAfter);
    } on AuthException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  Future<void> _save() async {
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      final auth = AuthService.instance;
      if (!await auth.verifyOtp(_ticket!.email, _code.text, purpose: CodePurpose.reset)) {
        if (mounted) {
          setState(() => _error = "That code isn't right. Check it and try again.");
        }
        _code.clear();
        return;
      }
      await auth.resetPassword(_ticket!.email, _password.text);
      if (mounted) HomeScreen.replaceStack(context);
    } on AuthException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final rules = PasswordRules(_password.text);
    final matches = _password.text.isNotEmpty && _password.text == _confirm.text;
    final ready = _ticket != null && _code.text.length == 6 && rules.ok && matches;

    return StepBody(children: [
      Center(
        child: SizedBox.square(
          dimension: 64,
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              Container(
                decoration: BoxDecoration(
                  color: SiftColors.surfaceCream,
                  borderRadius: BorderRadius.circular(SiftRadii.bubble),
                  boxShadow: SiftShadows.glass,
                ),
                alignment: Alignment.center,
                child: const Icon(Icons.lock_reset_rounded,
                    size: 30, color: SiftColors.goldDeep),
              ),
              const Positioned(right: -6, top: -6, child: SparkleMark(size: 20)),
            ],
          ),
        ),
      ),
      const SizedBox(height: SiftSpace.md),
      Text(
        'Reset your password',
        textAlign: TextAlign.center,
        style: SiftText.headlineLg,
      ),
      const SizedBox(height: 6),
      Text(
        "Enter the email for your Sift library and we'll send a 6-digit recovery code.",
        textAlign: TextAlign.center,
        style: SiftText.bodyMd.copyWith(color: SiftColors.textSecondary),
      ),
      const SizedBox(height: SiftSpace.lg),
      AuthCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const FieldLabel('Email address'),
            SiftTextField(
              controller: _email,
              hint: 'name@example.com',
              icon: Icons.mail_outline_rounded,
              keyboardType: TextInputType.emailAddress,
              autofillHints: const [AutofillHints.email],
              errorText: _emailError,
              onChanged: (_) => setState(() {
                _emailError = null;
                // a code only counts for the email it was sent to
                if (_ticket != null && _ticket!.email != _emailText) _ticket = null;
              }),
              onSubmitted: (_) => _send(),
            ),
            const SizedBox(height: SiftSpace.md),
            if (_ticket == null)
              PrimaryButton(
                label: 'Send recovery code',
                loading: _sending,
                onPressed: _send,
              )
            else ...[
              Container(
                padding: const EdgeInsets.fromLTRB(14, 2, 4, 2),
                decoration: ShapeDecoration(
                  shape: const StadiumBorder(),
                  color: SiftColors.success.withValues(alpha: 0.1),
                ),
                child: Row(
                  children: [
                    Container(
                      width: 6,
                      height: 6,
                      decoration: const BoxDecoration(
                        color: SiftColors.success,
                        shape: BoxShape.circle,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'Code sent to ${_ticket!.email}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: SiftText.bodySm,
                      ),
                    ),
                    TextButton(
                      onPressed: secondsLeft > 0 || _sending ? null : _send,
                      child: Text(
                        secondsLeft > 0 ? 'Resend in $countdownText' : 'Resend',
                      ),
                    ),
                  ],
                ),
              ),
              if (_ticket!.debugCode != null) DemoCodeNote(code: _ticket!.debugCode!),
              const SizedBox(height: SiftSpace.md),
              const FieldLabel('6-digit recovery code'),
              OtpField(
                controller: _code,
                hasError: _error != null && _code.text.isEmpty,
                onChanged: (_) => setState(() => _error = null),
              ),
              const SizedBox(height: SiftSpace.md),
              const FieldLabel('New password'),
              AutofillGroup(
                child: Column(
                  children: [
                    PasswordField(
                      controller: _password,
                      hint: 'New password',
                      autofocus: false,
                      textInputAction: TextInputAction.next,
                      autofillHints: const [AutofillHints.newPassword],
                      onChanged: (_) => setState(() {}),
                    ),
                    const SizedBox(height: SiftSpace.md),
                    const FieldLabel('Confirm new password'),
                    PasswordField(
                      controller: _confirm,
                      hint: 'Confirm new password',
                      autofillHints: const [AutofillHints.newPassword],
                      trailing: matches
                          ? const Icon(Icons.check_circle_rounded,
                              size: 20, color: SiftColors.success)
                          : null,
                      errorText: _confirm.text.isNotEmpty && !matches
                          ? "Passwords don't match"
                          : null,
                      onChanged: (_) => setState(() {}),
                      onSubmitted: (_) {
                        if (ready) _save();
                      },
                    ),
                  ],
                ),
              ),
              const SizedBox(height: SiftSpace.md),
              Container(
                padding: const EdgeInsets.fromLTRB(14, 12, 14, 8),
                decoration: BoxDecoration(
                  color: SiftColors.goldHighlight.withValues(alpha: 0.3),
                  borderRadius: BorderRadius.circular(SiftRadii.field),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            'SECURITY STANDARDS',
                            style: SiftText.labelSm.copyWith(
                              color: SiftColors.textSecondary,
                            ),
                          ),
                        ),
                        if (rules.ok && matches)
                          Text(
                            'Looks good',
                            style: SiftText.labelMd.copyWith(color: SiftColors.success),
                          ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Row(
                      children: [
                        Expanded(
                          child: RequirementRow(
                            label: '8+ characters',
                            met: rules.longEnough,
                          ),
                        ),
                        Expanded(
                          child: RequirementRow(label: 'A number', met: rules.hasDigit),
                        ),
                      ],
                    ),
                    Row(
                      children: [
                        Expanded(
                          child: RequirementRow(label: 'A letter', met: rules.hasLetter),
                        ),
                        Expanded(
                          child: RequirementRow(label: 'Passwords match', met: matches),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(height: SiftSpace.lg),
              PrimaryButton(
                label: 'Update password & sign in',
                icon: Icons.auto_fix_high_rounded,
                radiant: true,
                loading: _saving,
                onPressed: ready ? _save : null,
              ),
            ],
            if (_error != null) InlineError(message: _error!),
          ],
        ),
      ),
    ]);
  }
}
