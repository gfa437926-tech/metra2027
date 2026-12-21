import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:metra_mobile/api_config.dart';

void main() {
  group('METRA API origin configuration', () {
    test('allows local mode in release only for native Windows desktop', () {
      expect(
        ApiConfig.supportsLocalMode(
          mode: 'local',
          releaseBuild: true,
          isWeb: false,
          platform: TargetPlatform.windows,
        ),
        isTrue,
      );
      for (final platform in [
        TargetPlatform.android,
        TargetPlatform.iOS,
        TargetPlatform.macOS,
        TargetPlatform.linux,
      ]) {
        expect(
          ApiConfig.supportsLocalMode(
            mode: 'local',
            releaseBuild: true,
            isWeb: false,
            platform: platform,
          ),
          isFalse,
          reason: '$platform release must not accept local HTTP',
        );
      }
      expect(
        ApiConfig.supportsLocalMode(
          mode: 'local',
          releaseBuild: true,
          isWeb: true,
          platform: TargetPlatform.windows,
        ),
        isFalse,
      );
    });

    test('allows loopback local mode in non-release native development', () {
      expect(
        ApiConfig.supportsLocalMode(
          mode: 'local',
          releaseBuild: false,
          isWeb: false,
          platform: TargetPlatform.android,
        ),
        isTrue,
      );
      expect(
        ApiConfig.supportsLocalMode(
          mode: 'supabase',
          releaseBuild: false,
          isWeb: false,
          platform: TargetPlatform.windows,
        ),
        isFalse,
      );
    });
    test('defaults to PostgreSQL local mode unless a provider is explicitly selected', () {
      expect(ApiConfig.backendMode, 'local');
      expect(ApiConfig.isLocalMode, isTrue);
    });

    test('accepts HTTPS origins for every backend mode', () {
      expect(ApiConfig.isValidUrl('https://api.metra.example'), isTrue);
      expect(ApiConfig.isValidUrl(' https://api.metra.example/ '), isTrue);
    });

    test('rejects insecure, credentialed, or path-scoped public URLs', () {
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

    test('allows only loopback and Android emulator host alias in local mode',
        () {
      for (final value in [
        'http://localhost:5080',
        'http://127.0.0.1:5080',
        'http://[::1]:5080',
        'http://10.0.2.2:5080',
      ]) {
        expect(
          ApiConfig.isValidUrl(value, allowLocalHttp: true),
          isTrue,
          reason: value,
        );
      }
      for (final value in [
        'http://10.0.2.3:5080',
        'http://192.168.1.20:5080',
        'http://api.metra.example',
        'http://localhost:5080/api',
        'http://user:pass@localhost:5080',
      ]) {
        expect(
          ApiConfig.isValidUrl(value, allowLocalHttp: true),
          isFalse,
          reason: value,
        );
      }
    });
  });
}
