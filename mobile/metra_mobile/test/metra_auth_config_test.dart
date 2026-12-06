import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:metra_mobile/core/auth/metra_auth.dart';

String legacyKey(String role) {
  final payload = base64Url.encode(utf8.encode(jsonEncode({'role': role})))
      .replaceAll('=', '');
  return 'header.$payload.signature';
}

void main() {
  group('Supabase client key validation', () {
    test('accepts a non-empty publishable key', () {
      expect(isSupabasePublishableKey('sb_publishable_example'), isTrue);
      expect(isSupabasePublishableKey('sb_publishable_'), isFalse);
    });

    test('accepts only legacy anon JWT role', () {
      expect(isSupabasePublishableKey(legacyKey('anon')), isTrue);
      expect(isSupabasePublishableKey(legacyKey('service_role')), isFalse);
      expect(isSupabasePublishableKey('not-a-jwt'), isFalse);
    });
  });
}
