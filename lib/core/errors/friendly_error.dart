import 'dart:async';
import 'dart:io';

import 'package:supabase_flutter/supabase_flutter.dart';

import 'app_exception.dart';

/// Turns any error into a short message that can be shown to the user.
/// Database functions raise readable messages, so those are shown as-is.
String friendlyError(Object error) {
  if (error is AppException) return error.message;
  if (error is SocketException || error is TimeoutException) {
    return 'No connection. Check your internet and try again.';
  }
  if (error is AuthException) {
    final msg = error.message.toLowerCase();
    if (msg.contains('invalid login credentials')) {
      return 'Incorrect email or password.';
    }
    if (msg.contains('already registered') ||
        msg.contains('already been registered')) {
      return 'An account with this email already exists. Try logging in.';
    }
    if (msg.contains('jwt expired') || msg.contains('refresh token')) {
      return 'Your session has expired. Please log in again.';
    }
    return error.message;
  }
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
  final text = error.toString();
  if (text.contains('ClientException') || text.contains('Connection refused')) {
    return 'Cannot reach the server. Check your connection and try again.';
  }
  return 'Something went wrong. Please try again.';
}
