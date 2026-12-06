import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:metra_mobile/api_config.dart';

String _legacyJwtWithRole(String role) {
  final header = base64Url.encode(utf8.encode('{"alg":"HS256","typ":"JWT"}')).replaceAll('=', '');
  final payload = base64Url.encode(utf8.encode(jsonEncode({'role': role}))).replaceAll('=', '');
  return '$header.$payload.signature';
}

void main() {
  group('ApiConfig.isValidUrl', () {
    test('accepts HTTPS origins with an optional port', () {
      expect(ApiConfig.isValidUrl('https://api.metra.example'), isTrue);
      expect(ApiConfig.isValidUrl('https://api.metra.example:8443'), isTrue);
      expect(ApiConfig.isValidUrl('https://api.metra.example/'), isTrue);
    });

    test('accepts loopback HTTP for local API only', () {
      expect(ApiConfig.isValidUrl('http://127.0.0.1:5000'), isTrue);
      expect(ApiConfig.isValidUrl('http://localhost:5000'), isTrue);
      expect(ApiConfig.isValidUrl('http://127.0.0.1:5000/'), isTrue);
    });

    test('rejects non-loopback HTTP and non-HTTP schemes', () {
      expect(ApiConfig.isValidUrl('http://api.metra.example'), isFalse);
      expect(ApiConfig.isValidUrl('http://192.168.1.10:5000'), isFalse);
      expect(ApiConfig.isValidUrl('http://10.0.2.2:5000'), isFalse);
      expect(ApiConfig.isValidUrl('ftp://api.metra.example'), isFalse);
    });

    test('rejects API paths, query strings, and fragments', () {
      expect(ApiConfig.isValidUrl('https://api.metra.example/api/v1'), isFalse);
      expect(ApiConfig.isValidUrl('https://api.metra.example?token=x'), isFalse);
      expect(ApiConfig.isValidUrl('https://api.metra.example#section'), isFalse);
    });

    test('rejects embedded credentials and missing hosts', () {
      expect(ApiConfig.isValidUrl('https://user:pass@api.metra.example'), isFalse);
      expect(ApiConfig.isValidUrl('https:///api'), isFalse);
      expect(ApiConfig.isValidUrl(''), isFalse);
    });

    test('trims surrounding whitespace before validation', () {
      expect(ApiConfig.isValidUrl('  https://api.metra.example  '), isTrue);
    });
  });

  group('ApiConfig.isValidSupabaseUrl', () {
    test('accepts a clean HTTPS project origin', () {
      expect(ApiConfig.isValidSupabaseUrl('https://project.supabase.co'), isTrue);
      expect(ApiConfig.isValidSupabaseUrl('https://supabase.example:8443/'), isTrue);
    });

    test('accepts local Supabase CLI loopback HTTP', () {
      expect(ApiConfig.isValidSupabaseUrl('http://127.0.0.1:54321'), isTrue);
      expect(ApiConfig.isValidSupabaseUrl('http://localhost:54321'), isTrue);
    });

    test('rejects unsafe or malformed Supabase URLs', () {
      for (final value in [
        '',
        ' http://project.supabase.co',
        'https://',
        'https:///project',
        'https://user:pass@project.supabase.co',
        'https://project.supabase.co/rest/v1',
        'https://project.supabase.co?apikey=secret',
        'https://project.supabase.co#fragment',
        'https://project.supabase.co ',
        'http://project.supabase.co',
        'http://192.168.1.10:54321',
      ]) {
        expect(ApiConfig.isValidSupabaseUrl(value), isFalse, reason: value);
      }
    });
  });

  group('ApiConfig.isValidSupabasePublishableKey', () {
    test('accepts Supabase publishable keys', () {
      expect(
        ApiConfig.isValidSupabasePublishableKey('sb_publishable_public-key'),
        isTrue,
      );
    });

    test('accepts legacy anon JWT keys only', () {
      expect(
        ApiConfig.isValidSupabasePublishableKey(_legacyJwtWithRole('anon')),
        isTrue,
      );
      expect(
        ApiConfig.isValidSupabasePublishableKey(
          _legacyJwtWithRole('service_role'),
        ),
        isFalse,
      );
    });

    test('rejects secret, malformed, blank and whitespace-padded keys', () {
      for (final value in [
        '',
        ' ',
        ' sb_publishable_public-key',
        'sb_publishable_',
        'sb_secret_private-key',
        'not-a-supabase-key',
        'a.b.c',
      ]) {
        expect(
          ApiConfig.isValidSupabasePublishableKey(value),
          isFalse,
          reason: value,
        );
      }
    });
  });
}
