import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/theme.dart';
import '../../../core/errors/friendly_error.dart';
import '../../../core/utils/validators.dart';
import '../providers/auth_providers.dart';

/// Remembers when a verification/reset email was last sent to each address,
/// so the resend button cannot be spammed (even after reopening a dialog).
class ResendCooldown {
  ResendCooldown._();

  static const duration = Duration(seconds: 60);
  static final _lastSent = <String, DateTime>{};

  /// Clock used for the cooldown (replaceable in tests).
  @visibleForTesting
  static DateTime Function() now = DateTime.now;

  static void markSent(String email) =>
      _lastSent[email.trim().toLowerCase()] = DateTime.now();

  static int secondsLeft(String email) {
    final last = _lastSent[email.trim().toLowerCase()];
    if (last == null) return 0;
    final left = duration - now().difference(last);
    return left.isNegative ? 0 : left.inSeconds + 1;
  }

  @visibleForTesting
  static void reset() {
    _lastSent.clear();
    now = DateTime.now;
  }
}

/// Large, centred card used by all auth dialogs.
class _AuthDialogCard extends StatelessWidget {
  const _AuthDialogCard({
    required this.icon,
    required this.iconColor,
    required this.title,
    required this.children,
  });

  final IconData icon;
  final Color iconColor;
  final String title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Dialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 24),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 420),
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(24, 32, 24, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(
                child: Container(
                  width: 84,
                  height: 84,
                  decoration: BoxDecoration(
                    color: iconColor.withValues(alpha: 0.14),
                    shape: BoxShape.circle,
                  ),
                  child: Icon(icon, size: 42, color: iconColor),
                ),
              ),
              const SizedBox(height: 20),
              Text(
                title,
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.headlineSmall,
              ),
              const SizedBox(height: 12),
              ...children,
            ],
          ),
        ),
      ),
    );
  }
}

/// "Didn't receive the email? Resend" with a cooldown countdown.
class _ResendButton extends ConsumerStatefulWidget {
  const _ResendButton({required this.email, required this.send});

  final String email;
  final Future<void> Function() send;

  @override
  ConsumerState<_ResendButton> createState() => _ResendButtonState();
}

class _ResendButtonState extends ConsumerState<_ResendButton> {
  Timer? _ticker;
  bool _sending = false;
  String? _feedback;
  bool _feedbackIsError = false;

  int get _left => ResendCooldown.secondsLeft(widget.email);

  @override
  void initState() {
    super.initState();
    _startTicker();
  }

  void _startTicker() {
    _ticker?.cancel();
    if (_left == 0) return;
    _ticker = Timer.periodic(const Duration(seconds: 1), (t) {
      if (!mounted) return;
      setState(() {});
      if (_left == 0) t.cancel();
    });
  }

  @override
  void dispose() {
    _ticker?.cancel();
    super.dispose();
  }

  Future<void> _resend() async {
    setState(() {
      _sending = true;
      _feedback = null;
    });
    try {
      await widget.send();
      ResendCooldown.markSent(widget.email);
      _feedback = 'Email sent again. Please check your inbox and spam folder.';
      _feedbackIsError = false;
    } catch (e) {
      _feedback = friendlyError(e);
      _feedbackIsError = true;
    } finally {
      if (mounted) {
        setState(() => _sending = false);
        _startTicker();
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final left = _left;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Text(
          "Didn't receive the email?",
          textAlign: TextAlign.center,
          style: TextStyle(color: AppColors.textSecondary, fontSize: 13),
        ),
        TextButton(
          key: const Key('resend-email'),
          onPressed: _sending || left > 0 ? null : _resend,
          child: Text(
            _sending
                ? 'Sending…'
                : left > 0
                ? 'Resend email in ${left}s'
                : 'Resend verification email',
          ),
        ),
        if (_feedback != null)
          Text(
            _feedback!,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 13,
              color: _feedbackIsError ? AppColors.danger : AppColors.success,
            ),
          ),
      ],
    );
  }
}

/// Shown right after sign-up. Returns when the user taps "Go to Login".
Future<void> showCheckEmailDialog(
  BuildContext context, {
  required String email,
}) {
  ResendCooldown.markSent(email); // the sign-up itself just sent one
  return showDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (ctx) => Consumer(
      builder: (ctx, ref, _) => _AuthDialogCard(
        icon: Icons.mark_email_unread_outlined,
        iconColor: AppColors.primaryInk,
        title: 'Check your email',
        children: [
          const Text(
            'We sent a verification link to',
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 4),
          Text(
            email,
            key: const Key('check-email-address'),
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontWeight: FontWeight.w700,
              color: AppColors.forest,
              fontSize: 16,
            ),
          ),
          const SizedBox(height: 12),
          const Text(
            'Open the email and confirm your account before logging in.',
            textAlign: TextAlign.center,
            style: TextStyle(color: AppColors.textSecondary),
          ),
          const SizedBox(height: 24),
          FilledButton(
            key: const Key('go-to-login'),
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Go to Login'),
          ),
          const SizedBox(height: 8),
          _ResendButton(
            email: email,
            send: () =>
                ref.read(authRepositoryProvider).resendVerificationEmail(email),
          ),
        ],
      ),
    ),
  );
}

/// Shown when someone tries to log in before verifying their email.
Future<void> showEmailNotVerifiedDialog(
  BuildContext context, {
  required String email,
}) {
  return showDialog<void>(
    context: context,
    builder: (ctx) => Consumer(
      builder: (ctx, ref, _) => _AuthDialogCard(
        icon: Icons.mark_email_unread_outlined,
        iconColor: AppColors.accent,
        title: 'Email not verified',
        children: [
          const Text(
            'Please verify your email before logging in.',
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 8),
          Text(
            'Open the link we sent to $email, then come back and log in.',
            textAlign: TextAlign.center,
            style: const TextStyle(color: AppColors.textSecondary),
          ),
          const SizedBox(height: 24),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('OK'),
          ),
          const SizedBox(height: 8),
          _ResendButton(
            email: email,
            send: () =>
                ref.read(authRepositoryProvider).resendVerificationEmail(email),
          ),
        ],
      ),
    ),
  );
}

/// Asks for an email address and sends a password-reset link.
Future<void> showForgotPasswordDialog(
  BuildContext context, {
  String initialEmail = '',
}) {
  return showDialog<void>(
    context: context,
    builder: (_) => _ForgotPasswordDialog(initialEmail: initialEmail),
  );
}

class _ForgotPasswordDialog extends ConsumerStatefulWidget {
  const _ForgotPasswordDialog({required this.initialEmail});

  final String initialEmail;

  @override
  ConsumerState<_ForgotPasswordDialog> createState() =>
      _ForgotPasswordDialogState();
}

class _ForgotPasswordDialogState extends ConsumerState<_ForgotPasswordDialog> {
  final _formKey = GlobalKey<FormState>();
  late final _email = TextEditingController(text: widget.initialEmail);
  bool _sending = false;
  bool _sent = false;
  String? _error;

  @override
  void dispose() {
    _email.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    if (!_formKey.currentState!.validate()) return;
    final left = ResendCooldown.secondsLeft(_email.text);
    if (left > 0) {
      setState(
        () => _error = 'Please wait ${left}s before requesting another email.',
      );
      return;
    }
    setState(() {
      _sending = true;
      _error = null;
    });
    try {
      await ref.read(authRepositoryProvider).sendPasswordReset(_email.text);
      ResendCooldown.markSent(_email.text);
      if (mounted) setState(() => _sent = true);
    } catch (e) {
      if (mounted) setState(() => _error = friendlyError(e));
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_sent) {
      return _AuthDialogCard(
        icon: Icons.mark_email_read_outlined,
        iconColor: AppColors.primaryInk,
        title: 'Check your email',
        children: [
          Text(
            'If an account exists for ${_email.text.trim()}, we sent a link to reset your password.',
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 8),
          const Text(
            'Open the link on this device to choose a new password.',
            textAlign: TextAlign.center,
            style: TextStyle(color: AppColors.textSecondary),
          ),
          const SizedBox(height: 24),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Done'),
          ),
        ],
      );
    }
    return _AuthDialogCard(
      icon: Icons.lock_reset_rounded,
      iconColor: AppColors.primaryInk,
      title: 'Forgot password?',
      children: [
        const Text(
          "Enter your email and we'll send you a link to choose a new password.",
          textAlign: TextAlign.center,
          style: TextStyle(color: AppColors.textSecondary),
        ),
        const SizedBox(height: 20),
        Form(
          key: _formKey,
          child: TextFormField(
            key: const Key('forgot-email'),
            controller: _email,
            keyboardType: TextInputType.emailAddress,
            autofocus: widget.initialEmail.isEmpty,
            decoration: const InputDecoration(
              labelText: 'Email',
              prefixIcon: Icon(Icons.mail_outline_rounded),
            ),
            validator: Validators.email,
            onFieldSubmitted: (_) => _send(),
          ),
        ),
        if (_error != null) ...[
          const SizedBox(height: 10),
          Text(
            _error!,
            textAlign: TextAlign.center,
            style: const TextStyle(color: AppColors.danger),
          ),
        ],
        const SizedBox(height: 20),
        FilledButton(
          key: const Key('send-reset'),
          onPressed: _sending ? null : _send,
          child: Text(_sending ? 'Sending…' : 'Send reset link'),
        ),
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
      ],
    );
  }
}
