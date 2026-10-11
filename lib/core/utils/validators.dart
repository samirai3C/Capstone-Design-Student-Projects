/// Form validators. Each returns an error message, or null when valid.
class Validators {
  const Validators._();

  static final _email = RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$');

  static String? required(String? value, [String field = 'This field']) =>
      (value == null || value.trim().isEmpty) ? '$field is required' : null;

  static String? email(String? value) {
    if (value == null || value.trim().isEmpty) return 'Email is required';
    if (!_email.hasMatch(value.trim())) return 'Enter a valid email address';
    return null;
  }

  static String? password(String? value) {
    if (value == null || value.isEmpty) return 'Password is required';
    if (value.length < 8) return 'Use at least 8 characters';
    return null;
  }

  static String? fullName(String? value) {
    final v = value?.trim() ?? '';
    if (v.isEmpty) return 'Name is required';
    if (v.length > 50) return 'Name is too long';
    return null;
  }

  static String? studentNumber(String? value) {
    final v = value?.trim() ?? '';
    if (v.isEmpty) return 'Student number is required';
    if (!RegExp(r'^[A-Za-z0-9-]{4,20}$').hasMatch(v)) {
      return 'Enter 4–20 letters or digits';
    }
    return null;
  }
}
