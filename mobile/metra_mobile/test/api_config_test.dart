import 'package:flutter_test/flutter_test.dart';
import 'package:metra_mobile/api_config.dart';

void main() {
  group('METRA API origin configuration', () {
    test('accepts only an HTTPS origin', () {
      expect(ApiConfig.isValidUrl('https://api.metra.example'), isTrue);
      expect(ApiConfig.isValidUrl(' https://api.metra.example/ '), isTrue);
    });

    test('rejects insecure, credentialed, or path-scoped URLs', () {
      for (final value in [
        'http://api.metra.example',
        'https://user:password@api.metra.example',
        'https://api.metra.example/v1',
        'https://api.metra.example?token=secret',
        'https://api.metra.example#fragment',
        'https://',
        'not-a-url',
      ]) {
        expect(ApiConfig.isValidUrl(value), isFalse, reason: value);
      }
    });
  });
}
