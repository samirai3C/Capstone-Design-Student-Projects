import 'dart:async';

import 'package:supabase_flutter/supabase_flutter.dart';

import 'app_exception.dart';

/// Turns any error into a short message that can be shown to the user.
/// Database functions raise readable messages, so those are shown as-is.
String friendlyError(Object error) {
  if (error is AppException) return error.message;
  // Network failures look different on mobile (SocketException) and web
  // (ClientException: XMLHttpRequest error), so match on the text.
  final text = error.toString();
  if (error is TimeoutException ||
      text.contains('SocketException') ||
      text.contains('Failed host lookup') ||
      text.contains('XMLHttpRequest') ||
      text.contains('Connection refused') ||
      text.contains('Connection closed') ||
      text.contains('ClientException')) {
    return 'No connection. Check your internet and try again.';
  }
  if (error is AuthException) return friendlyAuthError(error);
  if (error is PostgrestException) {
    if (error.code == '42501' || error.message.contains('row-level security')) {
      return 'You are not allowed to do that.';
    }
    if (error.code == '23505') return 'This already exists.';
    if (error.code == 'PGRST301' || error.message.contains('JWT expired')) {
      return 'Your session has expired. Please log in again.';
    }
    return error.message;
  }
  if (error is StorageException) {
    return 'Upload failed: ${error.message}';
  }
  return 'Something went wrong. Please try again.';
}

/// Supabase Auth errors → plain language. Raw Supabase text is never shown.
String friendlyAuthError(AuthException error) {
  final code = error.code ?? '';
  final msg = error.message.toLowerCase();
  bool any(List<String> codes, List<String> texts) =>
      codes.contains(code) || texts.any(msg.contains);

  if (any(['invalid_credentials'], ['invalid login credentials'])) {
    return "We couldn't log you in. Please check your email and password.";
  }
  if (any(['email_not_confirmed'], ['email not confirmed'])) {
    return 'Please verify your email before logging in.';
  }
  if (any(
    ['user_already_exists', 'email_exists'],
    ['already registered', 'already been registered'],
  )) {
    return 'An account already exists with this email.';
  }
  if (any(
        ['over_email_send_rate_limit', 'over_request_rate_limit'],
        ['rate limit', 'security purposes'],
      ) ||
      error.statusCode == '429') {
    return 'Too many emails were sent. Please wait a minute and try again.';
  }
  if (any(['weak_password'], ['password should be', 'weak password'])) {
    return 'Please choose a stronger password (at least 8 characters).';
  }
  if (any(['same_password'], ['should be different'])) {
    return 'Your new password must be different from your current password.';
  }
  if (any(
    [
      'otp_expired',
      'flow_state_expired',
      'flow_state_not_found',
      'bad_code_verifier',
    ],
    ['expired', 'invalid flow state', 'code verifier'],
  )) {
    return 'This link has expired or was already used. Please request a new one.';
  }
  if (any(
    ['email_address_invalid', 'validation_failed'],
    ['invalid format', 'unable to validate email'],
  )) {
    return 'Please enter a valid email address.';
  }
  if (any(
    ['session_not_found', 'refresh_token_not_found', 'session_expired'],
    ['jwt expired', 'refresh token'],
  )) {
    return 'Your session has expired. Please log in again.';
  }
  if (any(['signup_disabled'], ['signups not allowed'])) {
    return 'New sign-ups are currently closed.';
  }
  return 'Something went wrong with your account request. Please try again.';
}
