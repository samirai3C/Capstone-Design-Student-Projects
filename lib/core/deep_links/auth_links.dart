import 'package:app_links/app_links.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/router.dart';

/// In-app routes for the links in Supabase auth emails.
const _authLinkRoutes = {
  'auth-callback': '/auth-callback', // email verified
  'reset-password': '/reset-password', // password reset
};

/// Supabase puts results in the query (`?code=…`) and errors sometimes in
/// the fragment (`#error=…&error_code=otp_expired`). Merge both.
Map<String, String> authLinkParams(Uri uri) {
  final params = <String, String>{...uri.queryParameters};
  final fragment = uri.fragment;
  if (fragment.contains('=')) {
    // A web hash route such as "/auth-callback?x=1" or a plain "a=1&b=2".
    final query = fragment.contains('?')
        ? fragment.substring(fragment.indexOf('?') + 1)
        : fragment;
    try {
      params.addAll(Uri.splitQueryString(query));
    } on FormatException {
      // Ignore malformed fragments.
    }
  }
  return params;
}

/// `borrowsafe://auth-callback?code=…` → `/auth-callback?code=…`.
/// Returns null for links that are not BorrowSafe auth links.
String? routeForAuthLink(Uri uri) {
  if (uri.scheme != 'borrowsafe') return null;
  final target = uri.host.isNotEmpty
      ? uri.host
      : (uri.pathSegments.isEmpty ? '' : uri.pathSegments.first);
  final path = _authLinkRoutes[target];
  if (path == null) return null;
  final params = authLinkParams(uri);
  return Uri(
    path: path,
    queryParameters: params.isEmpty ? null : params,
  ).toString();
}

/// Parameters for an auth screen: the route's own query plus, on the web,
/// the page URL (Supabase appends `?code=` before the `#/route`).
Map<String, String> authScreenParams(Uri routeUri) => {
  if (kIsWeb) ...authLinkParams(Uri.base),
  ...routeUri.queryParameters,
};

/// Opens the matching screen when the app is launched or resumed from an
/// email link (Android/iOS). On the web, links open the web app directly.
final authLinkListenerProvider = Provider<void>((ref) {
  if (kIsWeb) return;
  final router = ref.watch(routerProvider);
  final appLinks = AppLinks();
  String? lastHandled;

  void handle(Uri uri) {
    final key = uri.toString();
    if (key == lastHandled) {
      return; // initial link may also arrive on the stream
    }
    lastHandled = key;
    final route = routeForAuthLink(uri);
    if (route != null) router.go(route);
  }

  appLinks.getInitialLink().then((uri) {
    if (uri != null) handle(uri);
  }, onError: (Object _) {});
  final sub = appLinks.uriLinkStream.listen(handle, onError: (Object _) {});
  ref.onDispose(sub.cancel);
});
