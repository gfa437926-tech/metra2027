import 'package:flutter_test/flutter_test.dart';
import 'package:metra_mobile/core/auth/metra_local_auth.dart';

void main() {
  group('Local first-run status parsing', () {
    test('reports when first administrator setup is still required', () {
      final status = MetraLocalSetupStatus.fromJson({
        'state': 'administrator_setup_required',
        'canCreateAdministrator': false,
      });

      expect(status.state, 'administrator_setup_required');
      expect(status.canCreateAdministrator, isFalse);
      expect(status.canSignIn, isFalse);
      expect(status.userMessage, contains('تهيئة المدير الأول غير مكتملة'));
    });

    test('distinguishes an inactive or missing bootstrap account', () {
      final status = MetraLocalSetupStatus.fromJson({
        'state': 'bootstrap_account_unavailable',
        'canCreateAdministrator': false,
      });

      expect(status.canSignIn, isFalse);
      expect(status.userMessage, contains('غير موجود أو غير نشط'));
    });

    test('reports a verified local account distinctly', () {
      final status = MetraLocalSetupStatus.fromJson({
        'state': 'legacy_auth_configured',
        'canCreateAdministrator': false,
      });

      expect(status.canSignIn, isTrue);
      expect(status.userMessage, contains('تم التحقق من حساب الدخول المحلي'));
    });

    test('rejects malformed status payloads', () {
      expect(
        () => MetraLocalSetupStatus.fromJson({'canCreateAdministrator': false}),
        throwsFormatException,
      );
      expect(
        () => MetraLocalSetupStatus.fromJson({'state': 4}),
        throwsFormatException,
      );
    });
  });
}
