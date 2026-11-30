import 'package:flutter_test/flutter_test.dart';
import 'package:metra_mobile/core/api/metra_api_client.dart';
import 'package:metra_mobile/features/authorities/authority_access_screen.dart';

void main() {
  test('authority load errors distinguish unauthenticated and forbidden', () {
    expect(
      authorityLoadErrorTitle(
        const MetraApiException(401, 'request_failed'),
        'تعذر التحميل',
      ),
      'يلزم تسجيل الدخول',
    );
    expect(
      authorityLoadErrorTitle(
        const MetraApiException(403, 'request_failed'),
        'تعذر التحميل',
      ),
      'غير مصرح بهذا الإجراء',
    );
  });

  test('authority load errors preserve fallback for other failures', () {
    expect(
      authorityLoadErrorTitle(
        const MetraApiException(500, 'request_failed'),
        'تعذر التحميل',
      ),
      'تعذر التحميل',
    );
    expect(
      authorityLoadErrorTitle(null, 'تعذر التحميل'),
      'تعذر التحميل',
    );
  });
}
