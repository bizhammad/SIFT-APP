import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../services/auth_service.dart';
import '../../services/mail_launcher.dart';
import '../../theme/sift_theme.dart';
import '../../widgets/sift_ui.dart';

final emailPattern = RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]{2,}$');

/// Shell for a step-by-step flow: round back button, a centered header
/// chip and a direction-aware slide between steps.
class StepFlow extends StatelessWidget {
  const StepFlow({
    super.key,
    required this.stepKey,
    required this.forward,
    required this.canPop,
    required this.onBack,
    required this.chip,
    required this.child,
    this.showBack = true,
  });

  /// Identifies the current step; changing it animates to [child].
  final Object stepKey;
  final bool forward;

  /// True on the first step: system back simply leaves the flow.
  final bool canPop;
  final VoidCallback onBack;
  final String chip;
  final Widget child;

  /// Hides the back button (e.g. the first step of a setup flow).
  final bool showBack;

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: canPop,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) onBack();
      },
      child: Scaffold(
        body: SiftBackdrop(
          child: SafeArea(
            child: Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                  child: SizedBox(
                    height: 44,
                    child: Stack(
                      alignment: Alignment.center,
                      children: [
                        if (showBack)
                          Align(
                            alignment: Alignment.centerLeft,
                            child: RoundIconButton(
                              icon: Icons.arrow_back_rounded,
                              tooltip: 'Back',
                              onPressed: onBack,
                            ),
                          ),
                        AnimatedSwitcher(
                          duration: const Duration(milliseconds: 200),
                          child: HeaderChip(chip, key: ValueKey(chip)),
                        ),
                      ],
                    ),
                  ),
                ),
                Expanded(
                  child: AnimatedSwitcher(
                    duration: const Duration(milliseconds: 340),
                    switchInCurve: Curves.easeOutCubic,
                    switchOutCurve: Curves.easeInCubic,
                    layoutBuilder: (current, previous) => Stack(
                      alignment: Alignment.topCenter,
                      children: [...previous, ?current],
                    ),
                    transitionBuilder: (child, animation) {
                      final incoming = child.key == ValueKey(stepKey);
                      final dir = forward ? 1.0 : -1.0;
                      final dx = incoming ? 0.12 * dir : -0.12 * dir;
                      return FadeTransition(
                        opacity: animation,
                        child: SlideTransition(
                          position: Tween(begin: Offset(dx, 0), end: Offset.zero)
                              .animate(animation),
                          child: child,
                        ),
                      );
                    },
                    // each step gets its own focus scope so its first field
                    // autofocuses (a shared scope would remember the old field)
                    child: KeyedSubtree(
                      key: ValueKey(stepKey),
                      child: FocusScope(child: child),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Scrollable step body with the standard margins.
class StepBody extends StatelessWidget {
  const StepBody({super.key, required this.children, this.controller});
  final List<Widget> children;
  final ScrollController? controller;

  @override
  Widget build(BuildContext context) => ListView(
        controller: controller,
        padding: const EdgeInsets.fromLTRB(
          SiftSpace.margin, SiftSpace.lg, SiftSpace.margin, SiftSpace.xl),
        children: children,
      );
}

/// 40px frosted circle with an icon.
class RoundIconButton extends StatelessWidget {
  const RoundIconButton({
    super.key,
    required this.icon,
    required this.tooltip,
    required this.onPressed,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: Material(
        color: SiftColors.glassFill,
        shape: const CircleBorder(side: BorderSide(color: SiftColors.glassStroke)),
        child: InkWell(
          customBorder: const CircleBorder(),
          onTap: onPressed,
          child: SizedBox.square(
            dimension: 40,
            child: Icon(icon, size: 20, color: SiftColors.text),
          ),
        ),
      ),
    );
  }
}

/// Small frosted pill with the sparkle, e.g. "✦ SIFT ID".
class HeaderChip extends StatelessWidget {
  const HeaderChip(this.label, {super.key});
  final String label;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: const ShapeDecoration(
        shape: StadiumBorder(side: BorderSide(color: SiftColors.glassStroke)),
        color: SiftColors.glassFill,
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const SparkleMark(size: 12),
          const SizedBox(width: 6),
          Text(label.toUpperCase(), style: SiftText.labelSm),
        ],
      ),
    );
  }
}

/// The frosted card every auth step sits in.
class AuthCard extends StatelessWidget {
  const AuthCard({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) => GlassPanel(
        radius: const BorderRadius.all(Radius.circular(SiftRadii.sheet)),
        fill: const Color(0x99FFFFFF),
        shadow: SiftShadows.floating,
        child: child,
      );
}

/// Soft tinted pill tag, e.g. "Passwordless sign-in".
class TagPill extends StatelessWidget {
  const TagPill({super.key, required this.icon, required this.label});
  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: Alignment.centerLeft,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        decoration: ShapeDecoration(
          shape: const StadiumBorder(),
          color: SiftColors.goldMid.withValues(alpha: 0.16),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 14, color: SiftColors.goldDeep),
            const SizedBox(width: 6),
            Text(
              label,
              style: SiftText.labelMd.copyWith(color: SiftColors.goldDeep),
            ),
          ],
        ),
      ),
    );
  }
}

/// Small uppercase label above a field, with an optional trailing note.
class FieldLabel extends StatelessWidget {
  const FieldLabel(this.text, {super.key, this.trailing});
  final String text;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(left: 4, bottom: 8),
      child: Row(
        children: [
          Expanded(
            child: Text(
              text.toUpperCase(),
              style: SiftText.labelSm.copyWith(color: SiftColors.textSecondary),
            ),
          ),
          ?trailing,
        ],
      ),
    );
  }
}

/// Muted line with a small leading dot, e.g. hints under a field.
class DotNote extends StatelessWidget {
  const DotNote(this.text, {super.key, this.color = SiftColors.goldMid});
  final String text;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(left: 4, top: 10),
      child: Row(
        children: [
          Container(
            width: 6,
            height: 6,
            decoration: BoxDecoration(color: color, shape: BoxShape.circle),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              text,
              style: SiftText.bodySm.copyWith(color: SiftColors.textSecondary),
            ),
          ),
        ],
      ),
    );
  }
}

/// The email being used, in a pill, with an edit action.
class EmailPill extends StatelessWidget {
  const EmailPill({super.key, required this.email, required this.onEdit});
  final String email;
  final VoidCallback onEdit;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 4, 4, 4),
      decoration: ShapeDecoration(
        shape: const StadiumBorder(side: BorderSide(color: SiftColors.glassStroke)),
        color: SiftColors.goldHighlight.withValues(alpha: 0.45),
      ),
      child: Row(
        children: [
          const Icon(Icons.alternate_email_rounded,
              size: 16, color: SiftColors.textSecondary),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              email,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: SiftText.labelLg.copyWith(color: SiftColors.text),
            ),
          ),
          TextButton.icon(
            onPressed: onEdit,
            iconAlignment: IconAlignment.end,
            icon: const Icon(Icons.edit_outlined, size: 14),
            label: const Text('Edit'),
            style: TextButton.styleFrom(
              visualDensity: VisualDensity.compact,
              padding: const EdgeInsets.symmetric(horizontal: 10),
            ),
          ),
        ],
      ),
    );
  }
}

/// Espresso pill (or gold, when [radiant]) with an optional trailing arrow
/// or leading icon, and a spinner while [loading].
class PrimaryButton extends StatelessWidget {
  const PrimaryButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.loading = false,
    this.radiant = false,
    this.arrow = true,
    this.icon,
  });

  final String label;
  final VoidCallback? onPressed;
  final bool loading;

  /// Gold gradient CTA for the step that completes a flow.
  final bool radiant;
  final bool arrow;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    // keep the enabled look while loading, just ignore taps
    final onTap = loading ? () {} : onPressed;
    final content = AnimatedSwitcher(
      duration: const Duration(milliseconds: 180),
      child: loading
          ? SizedBox.square(
              key: const ValueKey('loading'),
              dimension: 22,
              child: CircularProgressIndicator(
                strokeWidth: 2.4,
                color: radiant ? SiftColors.text : SiftColors.textInverted,
              ),
            )
          : Row(
              key: ValueKey(label),
              mainAxisSize: MainAxisSize.min,
              children: [
                if (icon != null) ...[Icon(icon, size: 18), const SizedBox(width: 8)],
                Text(label),
                if (arrow && icon == null) ...[
                  const SizedBox(width: 8),
                  const Icon(Icons.arrow_forward_rounded, size: 18),
                ],
              ],
            ),
    );
    if (radiant) return RadiantButton(onPressed: onTap, child: content);
    return PressScale(
      enabled: onTap != null,
      child: FilledButton(onPressed: onTap, child: content),
    );
  }
}

/// Inline error with an optional action.
class InlineError extends StatelessWidget {
  const InlineError({super.key, required this.message, this.action});

  final String message;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: Row(
        children: [
          const Icon(Icons.error_outline, size: 18, color: SiftColors.error),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              message,
              style: SiftText.bodyMd.copyWith(color: SiftColors.error),
            ),
          ),
          ?action,
        ],
      ),
    );
  }
}

/// Glass text field with a leading icon; labels live above it ([FieldLabel]).
class SiftTextField extends StatelessWidget {
  const SiftTextField({
    super.key,
    required this.controller,
    required this.hint,
    required this.icon,
    this.autofocus = false,
    this.keyboardType,
    this.textInputAction,
    this.autofillHints,
    this.textCapitalization = TextCapitalization.none,
    this.inputFormatters,
    this.errorText,
    this.onChanged,
    this.onSubmitted,
    this.suffix,
  });

  final TextEditingController controller;
  final String hint;
  final IconData icon;
  final bool autofocus;
  final TextInputType? keyboardType;
  final TextInputAction? textInputAction;
  final Iterable<String>? autofillHints;
  final TextCapitalization textCapitalization;
  final List<TextInputFormatter>? inputFormatters;
  final String? errorText;
  final ValueChanged<String>? onChanged;
  final ValueChanged<String>? onSubmitted;
  final Widget? suffix;

  @override
  Widget build(BuildContext context) {
    return TextField(
      controller: controller,
      autofocus: autofocus,
      keyboardType: keyboardType,
      textInputAction: textInputAction,
      autofillHints: autofillHints,
      autocorrect: false,
      textCapitalization: textCapitalization,
      inputFormatters: inputFormatters,
      style: SiftText.bodyLg,
      onChanged: onChanged,
      onSubmitted: onSubmitted,
      decoration: InputDecoration(
        hintText: hint,
        errorText: errorText,
        prefixIcon: Icon(icon, size: 20),
        prefixIconColor: SiftColors.textSecondary,
        suffixIcon: suffix,
        border: _pill(SiftColors.glassStroke),
        enabledBorder: _pill(SiftColors.glassStroke),
        focusedBorder: _pill(SiftColors.goldMid, 1.5),
        errorBorder: _pill(SiftColors.error),
        focusedErrorBorder: _pill(SiftColors.error, 1.5),
        fillColor: const Color(0xB3FFFFFF),
      ),
    );
  }

  static OutlineInputBorder _pill(Color c, [double w = 1]) => OutlineInputBorder(
        borderRadius: BorderRadius.circular(SiftRadii.pill),
        borderSide: BorderSide(color: c, width: w),
      );
}

class PasswordField extends StatefulWidget {
  const PasswordField({
    super.key,
    required this.controller,
    required this.hint,
    this.autofocus = false,
    this.textInputAction = TextInputAction.done,
    this.onSubmitted,
    this.onChanged,
    this.errorText,
    this.autofillHints = const [AutofillHints.password],
    this.trailing,
  });

  final TextEditingController controller;
  final String hint;
  final bool autofocus;
  final TextInputAction textInputAction;
  final ValueChanged<String>? onSubmitted;
  final ValueChanged<String>? onChanged;
  final String? errorText;
  final Iterable<String> autofillHints;

  /// Replaces the show/hide toggle (e.g. a "matches" check).
  final Widget? trailing;

  @override
  State<PasswordField> createState() => _PasswordFieldState();
}

class _PasswordFieldState extends State<PasswordField> {
  bool _obscure = true;

  @override
  Widget build(BuildContext context) {
    return TextField(
      controller: widget.controller,
      autofocus: widget.autofocus,
      obscureText: _obscure,
      enableSuggestions: false,
      autocorrect: false,
      autofillHints: widget.autofillHints,
      textInputAction: widget.textInputAction,
      onSubmitted: widget.onSubmitted,
      onChanged: widget.onChanged,
      style: SiftText.bodyLg,
      decoration: InputDecoration(
        hintText: widget.hint,
        errorText: widget.errorText,
        prefixIcon: const Icon(Icons.lock_outline_rounded, size: 20),
        prefixIconColor: SiftColors.textSecondary,
        border: SiftTextField._pill(SiftColors.glassStroke),
        enabledBorder: SiftTextField._pill(SiftColors.glassStroke),
        focusedBorder: SiftTextField._pill(SiftColors.goldMid, 1.5),
        errorBorder: SiftTextField._pill(SiftColors.error),
        focusedErrorBorder: SiftTextField._pill(SiftColors.error, 1.5),
        fillColor: const Color(0xB3FFFFFF),
        suffixIcon: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            ?widget.trailing,
            IconButton(
              tooltip: _obscure ? 'Show password' : 'Hide password',
              icon: Icon(
                _obscure ? Icons.visibility_outlined : Icons.visibility_off_outlined,
                size: 20,
              ),
              onPressed: () => setState(() => _obscure = !_obscure),
            ),
            const SizedBox(width: 4),
          ],
        ),
      ),
    );
  }
}

/// Password rules shared by sign-up and reset.
class PasswordRules {
  PasswordRules(this.password);
  final String password;

  bool get longEnough => password.length >= 8;
  bool get hasLetter => RegExp(r'\p{L}', unicode: true).hasMatch(password);
  bool get hasDigit => RegExp(r'\d').hasMatch(password);
  bool get hasMixedCase =>
      RegExp(r'\p{Lu}', unicode: true).hasMatch(password) &&
      RegExp(r'\p{Ll}', unicode: true).hasMatch(password);
  bool get hasSymbol => RegExp(r'[^\p{L}\d\s]', unicode: true).hasMatch(password);

  /// Required to submit.
  bool get ok => longEnough && hasLetter && hasDigit;

  /// 0–4 for the strength meter.
  int get score {
    if (password.isEmpty) return 0;
    if (!ok) return 1;
    var s = 2;
    if (hasMixedCase || hasSymbol) s++;
    if (password.length >= 12 && (hasMixedCase || hasSymbol)) s++;
    return s;
  }
}

/// Four gold segments plus a label, under a new-password field.
class StrengthMeter extends StatelessWidget {
  const StrengthMeter({super.key, required this.password});
  final String password;

  @override
  Widget build(BuildContext context) {
    final rules = PasswordRules(password);
    final score = rules.score;
    final (label, color) = switch (score) {
      0 => ('8+ characters with a letter and a number', SiftColors.textSecondary),
      1 => ('Needs 8+ characters, a letter and a number', SiftColors.error),
      2 => ('Good password', SiftColors.goldDeep),
      3 => ('Strong password', SiftColors.goldDeep),
      _ => ('Very strong password', SiftColors.success),
    };
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              for (var i = 0; i < 4; i++) ...[
                if (i > 0) const SizedBox(width: 6),
                Expanded(
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 220),
                    height: 4,
                    // always a gradient: ShapeDecoration can't animate
                    // between a solid colour and a gradient
                    decoration: ShapeDecoration(
                      shape: const StadiumBorder(),
                      gradient: i < score && score > 1
                          ? SiftGradients.gold
                          : SiftGradients.solid(i < score ? SiftColors.error : SiftColors.hairline),
                    ),
                  ),
                ),
              ],
            ],
          ),
          DotNote(label, color: color),
        ],
      ),
    );
  }
}

/// Compact check row, used in the "security standards" grid.
class RequirementRow extends StatelessWidget {
  const RequirementRow({super.key, required this.label, required this.met});

  final String label;
  final bool met;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          AnimatedSwitcher(
            duration: const Duration(milliseconds: 200),
            transitionBuilder: (c, a) => ScaleTransition(scale: a, child: c),
            child: Icon(
              met ? Icons.check_circle_rounded : Icons.radio_button_unchecked,
              key: ValueKey(met),
              size: 16,
              color: met ? SiftColors.success : SiftColors.outlineVariant,
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: AnimatedDefaultTextStyle(
              duration: const Duration(milliseconds: 200),
              style: SiftText.bodySm.copyWith(
                color: met ? SiftColors.text : SiftColors.textSecondary,
              ),
              child: Text(label),
            ),
          ),
        ],
      ),
    );
  }
}

/// Six boxes backed by one invisible text field, so paste, SMS/email code
/// autofill and backspace all behave natively.
class OtpField extends StatefulWidget {
  const OtpField({
    super.key,
    required this.controller,
    this.length = 6,
    this.onCompleted,
    this.onChanged,
    this.hasError = false,
    this.enabled = true,
    this.autofocus = true,
  });

  final TextEditingController controller;
  final int length;
  final ValueChanged<String>? onCompleted;
  final ValueChanged<String>? onChanged;
  final bool hasError;
  final bool enabled;
  final bool autofocus;

  @override
  State<OtpField> createState() => _OtpFieldState();
}

class _OtpFieldState extends State<OtpField> {
  final _focus = FocusNode();

  @override
  void initState() {
    super.initState();
    _focus.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _focus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: [
        ListenableBuilder(
          listenable: widget.controller,
          builder: (context, _) {
            final text = widget.controller.text;
            return Row(
              children: [
                for (var i = 0; i < widget.length; i++) ...[
                  if (i > 0) const SizedBox(width: 8),
                  Expanded(child: _box(i, text)),
                ],
              ],
            );
          },
        ),
        Positioned.fill(
          child: Opacity(
            opacity: 0,
            child: TextField(
              controller: widget.controller,
              focusNode: _focus,
              autofocus: widget.autofocus,
              enabled: widget.enabled,
              keyboardType: TextInputType.number,
              autofillHints: const [AutofillHints.oneTimeCode],
              inputFormatters: [
                FilteringTextInputFormatter.digitsOnly,
                LengthLimitingTextInputFormatter(widget.length),
              ],
              showCursor: false,
              enableInteractiveSelection: false,
              decoration: const InputDecoration(
                filled: false,
                border: InputBorder.none,
                enabledBorder: InputBorder.none,
                focusedBorder: InputBorder.none,
                counterText: '',
              ),
              onChanged: (v) {
                widget.onChanged?.call(v);
                if (v.length == widget.length) widget.onCompleted?.call(v);
              },
            ),
          ),
        ),
      ],
    );
  }

  Widget _box(int i, String text) {
    final filled = i < text.length;
    final active = _focus.hasFocus &&
        (i == text.length || (i == widget.length - 1 && text.length == widget.length));
    final borderColor = widget.hasError
        ? SiftColors.error
        : active
            ? SiftColors.goldMid
            : SiftColors.glassStroke;

    return AnimatedContainer(
      duration: const Duration(milliseconds: 160),
      height: 52,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: filled || active ? const Color(0xE6FFFFFF) : SiftColors.glassFieldFill,
        borderRadius: BorderRadius.circular(SiftRadii.badge),
        border: Border.all(color: borderColor, width: active ? 1.6 : 1),
        boxShadow: active
            ? const [BoxShadow(color: Color(0x33F0AE4C), blurRadius: 16)]
            : null,
      ),
      child: AnimatedSwitcher(
        duration: const Duration(milliseconds: 140),
        transitionBuilder: (c, a) => ScaleTransition(scale: a, child: c),
        child: filled
            ? Text(
                text[i],
                key: ValueKey('$i:${text[i]}'),
                style: SiftText.headlineSm,
              )
            : active
                ? Container(
                    key: ValueKey('$i:cursor'),
                    width: 12,
                    height: 2,
                    color: SiftColors.goldDeep,
                  )
                : Container(
                    key: ValueKey('$i:empty'),
                    width: 5,
                    height: 5,
                    decoration: const BoxDecoration(
                      color: SiftColors.outlineVariant,
                      shape: BoxShape.circle,
                    ),
                  ),
      ),
    );
  }
}

/// Counts down the resend delay of an [OtpTicket].
mixin ResendCountdown<T extends StatefulWidget> on State<T> {
  Timer? _timer;
  int secondsLeft = 0;

  void startCountdown(Duration d) {
    _timer?.cancel();
    setState(() => secondsLeft = d.inSeconds);
    _timer = Timer.periodic(const Duration(seconds: 1), (t) {
      if (secondsLeft <= 1) t.cancel();
      if (mounted) setState(() => secondsLeft--);
    });
  }

  String get countdownText {
    final m = secondsLeft ~/ 60;
    final s = (secondsLeft % 60).toString().padLeft(2, '0');
    return '$m:$s';
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }
}

/// "Verification code" card: six boxes, resend countdown and a gold
/// "Verify & Proceed". Shared by sign-up and code sign-in.
class VerifyCard extends StatefulWidget {
  const VerifyCard({
    super.key,
    required this.ticket,
    required this.onResend,
    required this.onVerified,
  });

  final OtpTicket ticket;
  final Future<OtpTicket> Function() onResend;

  /// Called once the code checks out. May throw [AuthException].
  final Future<void> Function() onVerified;

  @override
  State<VerifyCard> createState() => _VerifyCardState();
}

class _VerifyCardState extends State<VerifyCard> with ResendCountdown {
  final _code = TextEditingController();
  late OtpTicket _ticket = widget.ticket;
  bool _busy = false;
  bool _resending = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    startCountdown(_ticket.resendAfter);
  }

  @override
  void dispose() {
    _code.dispose();
    super.dispose();
  }

  Future<void> _verify() async {
    final code = _code.text;
    if (code.length != 6 || _busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final ok = await AuthService.instance.verifyOtp(_ticket.email, code, purpose: _ticket.purpose);
      if (!mounted) return;
      if (!ok) {
        setState(() => _error = "That code isn't right. Check it and try again.");
        _code.clear();
        return;
      }
      await widget.onVerified();
    } on AuthException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _resend() async {
    setState(() {
      _resending = true;
      _error = null;
    });
    try {
      _ticket = await widget.onResend();
      _code.clear();
      if (!mounted) return;
      startCountdown(_ticket.resendAfter);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('New code sent. Check your inbox.')),
      );
    } on AuthException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _resending = false);
    }
  }

  Future<void> _openMail() async {
    final opened = await openMailbox();
    if (!opened && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text("Couldn't find a mail app on this device.")),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return AuthCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Row(
            children: [
              IconTile(icon: Icons.mark_email_read_outlined),
              Spacer(),
              StatusChip(status: SiftStatus.pending, label: 'Code sent'),
            ],
          ),
          const SizedBox(height: SiftSpace.md),
          Text('Verification code', style: SiftText.headlineSm),
          const SizedBox(height: 6),
          Text.rich(
            TextSpan(children: [
              const TextSpan(text: 'Enter the 6-digit code sent to\n'),
              TextSpan(
                text: _ticket.email,
                style: const TextStyle(
                  color: SiftColors.text,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ]),
            style: SiftText.bodyMd.copyWith(color: SiftColors.textSecondary),
          ),
          const SizedBox(height: SiftSpace.md),
          OtpField(
            controller: _code,
            hasError: _error != null,
            enabled: !_busy,
            onChanged: (_) {
              if (_error != null) setState(() => _error = null);
            },
            onCompleted: (_) => _verify(),
          ),
          if (_error != null) InlineError(message: _error!),
          if (_ticket.debugCode != null) DemoCodeNote(code: _ticket.debugCode!),
          const SizedBox(height: 4),
          Row(
            children: [
              const Icon(Icons.schedule_rounded,
                  size: 16, color: SiftColors.textSecondary),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  _resending
                      ? 'Sending…'
                      : secondsLeft > 0
                          ? 'Resend code in $countdownText'
                          : "Didn't get it?",
                  style: SiftText.bodySm.copyWith(color: SiftColors.textSecondary),
                ),
              ),
              TextButton(
                onPressed: secondsLeft > 0 || _resending ? null : _resend,
                child: const Text('Resend now'),
              ),
            ],
          ),
          const SizedBox(height: SiftSpace.xs),
          ListenableBuilder(
            listenable: _code,
            builder: (context, _) => PrimaryButton(
              label: 'Verify & Proceed',
              icon: Icons.verified_user_rounded,
              radiant: true,
              loading: _busy,
              onPressed: _code.text.length == 6 ? _verify : null,
            ),
          ),
          const SizedBox(height: 4),
          Center(
            child: TextButton.icon(
              onPressed: _openMail,
              icon: const Icon(Icons.mail_outline_rounded, size: 18),
              label: const Text('Open mail app'),
            ),
          ),
        ],
      ),
    );
  }
}

/// 40px soft-gold rounded square holding an icon.
class IconTile extends StatelessWidget {
  const IconTile({super.key, required this.icon, this.size = 40});
  final IconData icon;
  final double size;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: SiftColors.goldHighlight.withValues(alpha: 0.7),
        borderRadius: BorderRadius.circular(SiftRadii.badge),
      ),
      child: Icon(icon, size: size * 0.5, color: SiftColors.goldDeep),
    );
  }
}

/// Shown only while running on the local (no-email) auth service.
class DemoCodeNote extends StatelessWidget {
  const DemoCodeNote({super.key, required this.code});
  final String code;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(top: 12),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: SiftColors.pending.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(SiftRadii.badge),
        border: Border.all(color: SiftColors.pending.withValues(alpha: 0.3)),
      ),
      child: Row(
        children: [
          const Icon(Icons.science_outlined, size: 18, color: SiftColors.goldDeep),
          const SizedBox(width: 10),
          Expanded(
            child: Text.rich(
              TextSpan(children: [
                const TextSpan(text: 'Demo mode, no email is sent. Your code is '),
                TextSpan(
                  text: code,
                  style: const TextStyle(
                    fontWeight: FontWeight.w700,
                    letterSpacing: 2,
                    color: SiftColors.text,
                  ),
                ),
              ]),
              style: SiftText.bodySm.copyWith(color: SiftColors.onPrimaryContainer),
            ),
          ),
        ],
      ),
    );
  }
}
