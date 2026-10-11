/// An error whose message is written for the user and can be shown as-is.
class AppException implements Exception {
  const AppException(this.message);

  final String message;

  @override
  String toString() => message;
}
