import 'package:borrowsafe/core/config/env.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('Env.isValidUrl', () {
    test('accepts hosted https URLs', () {
      expect(Env.isValidUrl('https://abcd.supabase.co'), isTrue);
    });
    test('accepts local http URLs', () {
      expect(Env.isValidUrl('http://127.0.0.1:54321'), isTrue);
      expect(Env.isValidUrl('http://localhost:54321'), isTrue);
      expect(Env.isValidUrl('http://10.0.2.2:54321'), isTrue);
    });
    test('rejects http for non-local hosts, placeholders and garbage', () {
      expect(Env.isValidUrl('http://abcd.supabase.co'), isFalse);
      expect(Env.isValidUrl('https://YOUR-PROJECT-ID.supabase.co'), isFalse);
      expect(Env.isValidUrl(''), isFalse);
      expect(Env.isValidUrl('not a url'), isFalse);
    });
  });

  group('Env.resolveUrl', () {
    test('maps loopback to 10.0.2.2 on Android', () {
      expect(
        Env.resolveUrl('http://127.0.0.1:54321', isAndroid: true),
        'http://10.0.2.2:54321',
      );
    });
    test('leaves URLs unchanged elsewhere', () {
      expect(
        Env.resolveUrl('http://127.0.0.1:54321', isAndroid: false),
        'http://127.0.0.1:54321',
      );
      expect(
        Env.resolveUrl('https://abcd.supabase.co', isAndroid: true),
        'https://abcd.supabase.co',
      );
    });
  });
}
