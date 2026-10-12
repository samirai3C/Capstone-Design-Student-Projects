import 'dart:async';

import 'package:http/http.dart' as http;

/// HTTP client used by Supabase that gives up after [timeout], so a dead or
/// very slow connection shows "No connection – try again" instead of an
/// endless spinner. Uploads get a longer limit than normal requests.
class TimeoutClient extends http.BaseClient {
  TimeoutClient({
    this.timeout = const Duration(seconds: 20),
    this.uploadTimeout = const Duration(seconds: 60),
  });

  final Duration timeout;
  final Duration uploadTimeout;
  final http.Client _inner = http.Client();

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) {
    final isUpload =
        request.url.path.contains('/storage/v1/object') &&
        request.method != 'GET';
    return _inner.send(request).timeout(isUpload ? uploadTimeout : timeout);
  }

  @override
  void close() => _inner.close();
}
