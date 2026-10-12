import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../app/theme.dart';
import '../../../core/errors/friendly_error.dart';
import '../../../core/utils/validators.dart';
import '../../../core/widgets/common.dart';
import '../providers/auth_providers.dart';
import 'auth_dialogs.dart';

/// Plain-language message for an error carried in an auth link.
String authLinkErrorMessage(Map<String, String> params) {
  final code = params['error_code'] ?? '';
  final description = (params['error_description'] ?? '').toLowerCase();
  if (code == 'otp_expired' ||
      description.contains('expired') ||
      description.contains('invalid')) {
    return 'This link has expired or was already used. Please request a new one.';
  }
  if (code == 'email_address_not_authorized') {
    return 'This email address is not allowed to sign up.';
  }
  return "We couldn't complete this request from the link. Please try again.";
}

/// Centered result page used by the link screens.
class _LinkResult extends StatelessWidget {
  const _LinkResult({
    required this.icon,
    required this.color,
    required this.title,
    required this.message,
    required this.actions,
  });

  final IconData icon;
  final Color color;
  final String title;
  final String message;
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) => Scaffold(
    body: SafeArea(
      child: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 420),
            child: Card(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(24, 32, 24, 24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Center(
                      child: Container(
                        width: 84,
                        height: 84,
                        decoration: BoxDecoration(
                          color: color.withValues(alpha: 0.14),
                          shape: BoxShape.circle,
                        ),
                        child: Icon(icon, size: 42, color: color),
                      ),
                    ),
                    const SizedBox(height: 20),
                    Text(
                      title,
                      textAlign: TextAlign.center,
                      style: Theme.of(context).textTheme.headlineSmall,
                    ),
                    const SizedBox(height: 12),
                    Text(
                      message,
                      key: const Key('link-result-message'),
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 24),
                    ...actions,
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    ),
  );
}

/// Opened from the verification email (borrowsafe://auth-callback).
/// Supabase has already confirmed the email before redirecting here, so the
/// app only reports the result; the user then logs in with their password.
class AuthCallbackScreen extends ConsumerWidget {
  const AuthCallbackScreen({super.key, required this.params});

  final Map<String, String> params;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final loggedIn = ref.read(authRepositoryProvider).currentUserId != null;
    if (params.containsKey('error') || params.containsKey('error_code')) {
      return _LinkResult(
        icon: Icons.link_off_rounded,
        color: AppColors.accent,
        title: 'Link not valid',
        message: authLinkErrorMessage(params),
        actions: [
          FilledButton(
            onPressed: () => context.go(loggedIn ? '/home' : '/login'),
            child: Text(loggedIn ? 'Continue' : 'Go to Login'),
          ),
          const SizedBox(height: 8),
          const Text(
            'Tip: try logging in – if your email is still unverified you can request a new link there.',
            textAlign: TextAlign.center,
            style: TextStyle(color: AppColors.textSecondary, fontSize: 13),
          ),
        ],
      );
    }
    return _LinkResult(
      icon: Icons.verified_rounded,
      color: AppColors.success,
      title: 'Email verified',
      message: 'Email verified successfully. You can now log in.',
      actions: [
        FilledButton(
          key: const Key('verified-go-to-login'),
          onPressed: () =>
              context.go(loggedIn ? '/home' : '/login?notice=verified'),
          child: Text(loggedIn ? 'Continue' : 'Go to Login'),
        ),
      ],
    );
  }
}

/// Opened from the password-reset email (borrowsafe://reset-password).
class ResetPasswordScreen extends ConsumerStatefulWidget {
  const ResetPasswordScreen({super.key, required this.params});

  final Map<String, String> params;

  @override
  ConsumerState<ResetPasswordScreen> createState() =>
      _ResetPasswordScreenState();
}

enum _ResetStage { checking, form, failed }

class _ResetPasswordScreenState extends ConsumerState<ResetPasswordScreen> {
  final _formKey = GlobalKey<FormState>();
  final _password = TextEditingController();
  final _confirm = TextEditingController();
  _ResetStage _stage = _ResetStage.checking;
  String? _failure;
  bool _saving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _start();
  }

  @override
  void dispose() {
    _password.dispose();
    _confirm.dispose();
    super.dispose();
  }

  /// One-time token from the reset email (token-hash flow). It is checked
  /// only when the user saves, so link previews and email scanners that
  /// open the page cannot use it up. Never logged or shown.
  String? _tokenHash;
  bool _verified = false;

  static const _expiredMessage =
      'This reset link has expired or was already used. Each link works once, '
      'and only the newest reset email is valid. Please request a new link.';

  void _fail(String message) {
    if (!mounted) return;
    setState(() {
      _stage = _ResetStage.failed;
      _failure = message;
      _saving = false;
    });
  }

  Future<void> _start() async {
    final p = widget.params;
    if (p.containsKey('error') || p.containsKey('error_code')) {
      _fail(authLinkErrorMessage(p));
      return;
    }
    final tokenHash = p['token_hash'];
    if (tokenHash != null) {
      if (tokenHash.isEmpty || p['type'] != 'recovery') {
        _fail(
          'This reset link is incomplete. Please request a new link and '
          'open the newest email.',
        );
        return;
      }
      _tokenHash = tokenHash;
      setState(() => _stage = _ResetStage.form);
      return;
    }
    // Older links: PKCE code, valid only in the browser that requested it.
    final code = p['code'];
    try {
      if (code != null) {
        await ref.read(authRepositoryProvider).exchangeResetCode(code);
      } else if (ref.read(authRepositoryProvider).currentUserId == null) {
        throw StateError('no code');
      }
      if (mounted) setState(() => _stage = _ResetStage.form);
    } catch (_) {
      _fail(
        'This reset link is invalid or has expired, or it was opened on a '
        'different device. Please request a new link.',
      );
    }
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    FocusScope.of(context).unfocus();
    setState(() {
      _saving = true;
      _error = null;
    });
    final repo = ref.read(authRepositoryProvider);
    final tokenHash = _tokenHash;
    if (tokenHash != null && !_verified) {
      try {
        await repo.verifyRecoveryToken(tokenHash);
        _verified = true;
      } on AuthException catch (e) {
        final expired =
            e.code == 'otp_expired' ||
            e.statusCode == '403' ||
            e.message.toLowerCase().contains('expired') ||
            e.message.toLowerCase().contains('invalid');
        _fail(expired ? _expiredMessage : friendlyError(e));
        return;
      } catch (e) {
        // Network problems: keep the form so the user can try again.
        if (mounted) {
          setState(() {
            _error = friendlyError(e);
            _saving = false;
          });
        }
        return;
      }
    }
    try {
      await repo.updatePassword(_password.text);
      await repo.signOut();
      if (mounted) context.go('/login?notice=password-updated');
    } catch (e) {
      if (mounted) setState(() => _error = friendlyError(e));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    switch (_stage) {
      case _ResetStage.checking:
        return const Scaffold(body: LoadingView());
      case _ResetStage.failed:
        return _LinkResult(
          icon: Icons.link_off_rounded,
          color: AppColors.accent,
          title: 'Link not valid',
          message: _failure!,
          actions: [
            FilledButton.icon(
              key: const Key('request-new-link'),
              onPressed: () => showForgotPasswordDialog(context),
              icon: const Icon(Icons.forward_to_inbox_rounded),
              label: const Text('Request a new link'),
            ),
            TextButton(
              onPressed: () => context.go('/login'),
              child: const Text('Go to Login'),
            ),
          ],
        );
      case _ResetStage.form:
        return Scaffold(
          appBar: AppBar(title: const Text('Set a new password')),
          body: SafeArea(
            child: Center(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(24),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 440),
                  child: Form(
                    key: _formKey,
                    autovalidateMode: AutovalidateMode.onUserInteraction,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        const Text(
                          'Choose a new password for your BorrowSafe account.',
                          style: TextStyle(color: AppColors.textSecondary),
                        ),
                        const SizedBox(height: 20),
                        TextFormField(
                          key: const Key('new-password'),
                          controller: _password,
                          obscureText: true,
                          decoration: const InputDecoration(
                            labelText: 'New password',
                            helperText: 'At least 8 characters',
                            prefixIcon: Icon(Icons.lock_outline_rounded),
                          ),
                          validator: Validators.password,
                        ),
                        const SizedBox(height: 14),
                        TextFormField(
                          key: const Key('new-password-confirm'),
                          controller: _confirm,
                          obscureText: true,
                          decoration: const InputDecoration(
                            labelText: 'Confirm new password',
                            prefixIcon: Icon(Icons.lock_outline_rounded),
                          ),
                          validator: (v) => v != _password.text
                              ? 'Passwords do not match'
                              : null,
                        ),
                        if (_error != null) ...[
                          const SizedBox(height: 14),
                          Text(
                            _error!,
                            style: const TextStyle(color: AppColors.danger),
                          ),
                        ],
                        const SizedBox(height: 24),
                        FilledButton(
                          onPressed: _saving ? null : _save,
                          child: Text(
                            _saving ? 'Saving…' : 'Save new password',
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
}
