import 'package:flutter_test/flutter_test.dart';
import 'package:metra_mobile/core/auth/metra_auth.dart';

void main() {
  group('PostgreSQL-only Flutter authentication boundary', () {
    test('local authentication is enabled only in explicit local mode', () {
      expect(isLocalAuthEnabledForMode('local', isWeb: false), isTrue);
    });

    test('hosted and unknown providers fail closed without a remote PG identity provider', () {
      for (final mode in ['', 'nitc', 'production', 'supabase', 'typo']) {
        expect(
          isLocalAuthEnabledForMode(mode, isWeb: false),
          isFalse,
          reason: 'Mode $mode must not enable local credentials.',
        );
      }
    });

    test('local authentication is unavailable on Flutter Web', () {
      expect(isLocalAuthEnabledForMode('local', isWeb: true), isFalse);
    });
  });
}
