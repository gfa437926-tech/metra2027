import 'package:flutter_test/flutter_test.dart';
import 'package:metra_mobile/core/auth/metra_local_auth.dart';

void main() {
  group('Local first-run status parsing', () {
    test('reports when first administrator setup is still required', () {
      final status = MetraLocalSetupStatus.fromJson({
        'state': 'administrator_setup_required',
        'canCreateAdministrator': false,
        'canSignIn': false,
        'firstAdministratorProvisioningAvailable': false,
        'multiUserCredentialStoreAvailable': false,
        'authenticationBlockers': ['bootstrap_user_id_not_provisioned'],
        'administratorProvisioningBlockers': [
          'first_admin_provisioning_endpoint_not_implemented',
          'multi_user_password_credential_store_missing',
          'one_time_setup_state_record_missing',
          'initial_authority_scope_not_selected',
          'initial_system_admin_assignment_not_approved',
        ],
        'recommendedAction': 'complete_reviewed_first_admin_provisioning',
      });

      expect(status.state, 'administrator_setup_required');
      expect(status.canCreateAdministrator, isFalse);
      expect(status.canSignIn, isFalse);
      expect(status.firstAdministratorProvisioningAvailable, isFalse);
      expect(status.multiUserCredentialStoreAvailable, isFalse);
      expect(status.userMessage, contains('لم يُربط حساب دخول محلي نشط'));
      expect(status.authenticationBlockerMessages,
          contains('لم يُنشأ أو يُربط UUID لحساب محلي نشط؛ لذلك لا يمكن إصدار رمز دخول.'));
      expect(status.administratorProvisioningBlockerMessages, hasLength(5));
      expect(status.recommendedActionMessage,
          contains('اعتماد تصميم إنشاء المدير الأول'));
    });

    test('distinguishes an inactive or missing bootstrap account', () {
      final status = MetraLocalSetupStatus.fromJson({
        'state': 'bootstrap_account_unavailable',
        'canCreateAdministrator': false,
        'authenticationBlockers': ['bootstrap_account_not_active'],
      });

      expect(status.canSignIn, isFalse);
      expect(status.authenticationBlockerMessages,
          contains('الحساب المرتبط غير نشط في سجل حسابات METRA.'));
    });

    test('reports a verified local account distinctly', () {
      final status = MetraLocalSetupStatus.fromJson({
        'state': 'legacy_auth_configured',
        'canCreateAdministrator': false,
        'canSignIn': true,
        'recommendedAction': 'sign_in',
      });

      expect(status.canSignIn, isTrue);
      expect(status.userMessage, contains('تم التحقق من حساب الدخول المحلي'));
      expect(status.recommendedActionMessage, contains('تسجيل الدخول'));
    });

    test('backwards-compatible payloads default new diagnostics safely', () {
      final status = MetraLocalSetupStatus.fromJson({
        'state': 'administrator_setup_required',
        'canCreateAdministrator': false,
      });

      expect(status.canSignIn, isFalse);
      expect(status.firstAdministratorProvisioningAvailable, isFalse);
      expect(status.authenticationBlockers, isEmpty);
      expect(status.administratorProvisioningBlockers, isEmpty);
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
      expect(
        () => MetraLocalSetupStatus.fromJson({
          'state': 'administrator_setup_required',
          'authenticationBlockers': ['safe', 4],
        }),
        throwsFormatException,
      );
    });
  });
}
