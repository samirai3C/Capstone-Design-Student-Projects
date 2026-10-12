import 'package:flutter/foundation.dart';

/// Supabase connection settings, read at build time from `env.json`:
///
///   flutter run --dart-define-from-file=env.json
///
/// Only the public publishable (or legacy "anon") key belongs here.
/// The service-role / secret key must never be put in the app.
class Env {
  const Env._();

  static const supabaseUrl = String.fromEnvironment('SUPABASE_URL');
  static const supabasePublishableKey = String.fromEnvironment(
    'SUPABASE_PUBLISHABLE_KEY',
  );

  /// Presentation/demo mode: shows one-tap demo-account chips on the login
  /// screen. Off unless the app is started with
  /// `--dart-define=ENABLE_DEMO_MODE=true`. Never enable it for real users.
  static const demoMode = bool.fromEnvironment('ENABLE_DEMO_MODE');

  static const _localHosts = {'127.0.0.1', 'localhost', '10.0.2.2'};

  static bool get isConfigured =>
      isValidUrl(supabaseUrl) &&
      supabasePublishableKey.isNotEmpty &&
      !supabasePublishableKey.startsWith('YOUR-');

  /// Hosted projects must use https. Plain http is accepted only for a
  /// local Supabase stack (`supabase start`) on this computer.
  static bool isValidUrl(String url) {
    final uri = Uri.tryParse(url);
    if (uri == null || uri.host.isEmpty || uri.host.contains('your-project')) {
      return false;
    }
    if (uri.scheme == 'https') return true;
    return uri.scheme == 'http' && _localHosts.contains(uri.host);
  }

  /// The URL the app should actually call. The Android emulator reaches the
  /// host computer at 10.0.2.2, not 127.0.0.1, so local URLs are rewritten.
  /// Works on every platform, including the web (no dart:io).
  static String resolvedSupabaseUrl({bool? isAndroid}) => resolveUrl(
    supabaseUrl,
    isAndroid:
        isAndroid ??
        (!kIsWeb && defaultTargetPlatform == TargetPlatform.android),
  );

  static String resolveUrl(String url, {required bool isAndroid}) {
    final uri = Uri.parse(url);
    if (isAndroid && (uri.host == '127.0.0.1' || uri.host == 'localhost')) {
      return uri.replace(host: '10.0.2.2').toString();
    }
    return url;
  }
}
