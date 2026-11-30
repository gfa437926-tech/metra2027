import 'package:flutter_test/flutter_test.dart';
import 'package:metra_mobile/core/api/metra_api_client.dart';
import 'package:metra_mobile/features/admin/station_administration_screen.dart';

void main() {
  test('empty query matches all admin records', () {
    expect(stationAdminRecordMatchesQuery({'email': 'a@b.c'}, ''), isTrue);
  });

  test('matches name, role, status, phone, and email', () {
    final record = {
      'first_name': 'أحمد',
      'last_name': 'علي',
      'role_code': 'observer',
      'status': 'active',
      'phone': '0912345678',
      'email': 'ahmad@example.com',
    };
    expect(stationAdminRecordMatchesQuery(record, 'أحمد'), isTrue);
    expect(stationAdminRecordMatchesQuery(record, 'observer'), isTrue);
    expect(stationAdminRecordMatchesQuery(record, 'ACTIVE'), isTrue);
    expect(stationAdminRecordMatchesQuery(record, '0912'), isTrue);
    expect(stationAdminRecordMatchesQuery(record, 'example.com'), isTrue);
    expect(stationAdminRecordMatchesQuery(record, 'missing'), isFalse);
  });

  test('person name falls back to email when names absent', () {
    expect(
      stationAdminPersonName({'email': 'solo@metra.local'}),
      'solo@metra.local',
    );
  });

  test('stationAdminAuditMatchesQuery matches event and actor fields', () {
    final record = {
      'event_type': 'registration.approved',
      'created_at': '2026-11-20T10:00:00Z',
      'actor_name': 'مدقق المحطة',
    };
    expect(stationAdminAuditMatchesQuery(record, ''), isTrue);
    expect(stationAdminAuditMatchesQuery(record, 'approved'), isTrue);
    expect(stationAdminAuditMatchesQuery(record, 'مدقق'), isTrue);
    expect(stationAdminAuditMatchesQuery(record, 'missing'), isFalse);
  });

  test('stationAdminLoadErrorTitle distinguishes 401 and 403', () {
    expect(
      stationAdminLoadErrorTitle(
        const MetraApiException(401, 'request_failed'),
        'تعذر التحميل',
      ),
      'يلزم تسجيل الدخول',
    );
    expect(
      stationAdminLoadErrorTitle(
        const MetraApiException(403, 'request_failed'),
        'تعذر التحميل',
      ),
      'غير مصرح بهذا الإجراء على المحطة',
    );
    expect(
      stationAdminLoadErrorTitle(
        const MetraApiException(500, 'request_failed'),
        'تعذر التحميل',
      ),
      'تعذر التحميل',
    );
    expect(stationAdminLoadErrorTitle(null, 'تعذر التحميل'), 'تعذر التحميل');
  });
}
