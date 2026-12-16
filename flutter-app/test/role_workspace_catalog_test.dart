import 'package:flutter_test/flutter_test.dart';
import 'package:metra_mobile/features/roles/role_workspace_catalog.dart';

void main() {
  test('role catalog includes station head, forecaster, aftn, climatol', () {
    final codes = kRoleWorkspaces.map((r) => r.code).toSet();
    expect(codes.contains('observer'), isTrue);
    expect(codes.contains('station_auditor'), isTrue);
    expect(codes.contains('chief_auditor'), isTrue);
    expect(codes.contains('network_director'), isTrue);
    expect(codes.contains('statistics_director'), isTrue);
    expect(codes.contains('aftn_operator'), isTrue);
    expect(codes.contains('station_head'), isTrue);
    expect(codes.contains('forecaster'), isTrue);
    expect(codes.contains('aftn_recipient'), isTrue);
    expect(codes.contains('climatol_officer'), isTrue);
    expect(codes.contains('system_admin'), isTrue);
    expect(codes.contains('system_manager'), isFalse);
    expect(codes.contains('communications_head'), isTrue);
    expect(codes.contains('networks_head'), isTrue);
    expect(codes.contains('observation_dept_head'), isTrue);
    expect(codes.contains('register_uploader'), isTrue);
    expect(codes.contains('electronic_auditor'), isTrue);
    expect(codes.contains('audit_approver'), isTrue);
    expect(codes.contains('ai_analyst'), isTrue);
    expect(codes.contains('model_manager'), isTrue);
    expect(codes.contains('model_approver'), isTrue);
    expect(codes.contains('aftn_sender'), isTrue);
  });

  test('unregistered workspace aliases are never advertised as operational', () {
    const serverRoles = {
      'observer',
      'station_head',
      'station_auditor',
      'chief_auditor',
      'network_director',
      'statistics_director',
      'aftn_operator',
      'system_admin',
    };
    for (final workspace in kRoleWorkspaces) {
      if (!serverRoles.contains(workspace.code)) {
        expect(
          workspace.availableNow,
          isEmpty,
          reason: '${workspace.code} is not a server-authorized role',
        );
        expect(workspace.blockedUntilContract, isNotEmpty);
      }
    }
  });

  test('station head workspace lists only verified station-scoped capabilities', () {
    final stationHead = kRoleWorkspaces.singleWhere((r) => r.code == 'station_head');
    expect(stationHead.availableNow, contains('مراجعة النشرات والإرجاع ضمن المحطة المخوّلة'));
    expect(stationHead.availableNow, contains('إدارة تعيينات الراصدين ومدققي المحطة'));
    expect(stationHead.availableNow, isNot(contains('أعطال المعدات وبلاغات الدعم')));
    expect(stationHead.blockedUntilContract, contains(
      'أعطال المعدات وبلاغات الدعم: لم يُثبت ربط أذوناتها بهذا الدور في مصفوفة الدور الحالية',
    ));
  });


  test('verified backend roles expose only their documented capabilities', () {
    final observer = kRoleWorkspaces.singleWhere((r) => r.code == 'observer');
    expect(observer.availableNow, contains('إدخال نشرة ضمن المحطة المخوّلة'));
    expect(observer.availableNow, isNot(contains('مراجعة النشرات')));

    final auditor = kRoleWorkspaces.singleWhere((r) => r.code == 'station_auditor');
    expect(auditor.availableNow, contains('إرجاع النشرات للتصحيح مع ملاحظة إلزامية'));
    expect(auditor.availableNow, isNot(contains('اعتماد النشرات')));

    final chief = kRoleWorkspaces.singleWhere((r) => r.code == 'chief_auditor');
    expect(chief.availableNow, contains('اعتماد النشرات'));

    final network = kRoleWorkspaces.singleWhere((r) => r.code == 'network_director');
    expect(network.availableNow, contains('اعتماد المحطة أو رفضها أو طلب تعديلها مع توثيق السبب'));
    expect(network.availableNow, isNot(contains('إدخال نشرة')));

    final systemAdmin = kRoleWorkspaces.singleWhere((r) => r.code == 'system_admin');
    expect(systemAdmin.availableNow, contains(
      'إدارة عضويات وصلاحيات الجهة ضمن الجهة المخوّلة عند تأكيد الخادم',
    ));

    final statistics = kRoleWorkspaces.singleWhere((r) => r.code == 'statistics_director');
    final aftn = kRoleWorkspaces.singleWhere((r) => r.code == 'aftn_operator');
    expect(statistics.availableNow, isEmpty);
    expect(aftn.availableNow, isEmpty);
  });
}
