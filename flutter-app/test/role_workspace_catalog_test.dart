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

  test('station head workspace exposes only seeded station-scoped capabilities', () {
    final stationHead = kRoleWorkspaces.singleWhere((r) => r.code == 'station_head');
    expect(stationHead.availableNow, contains('مراجعة طلبات التسجيل في مرحلة المحطة'));
    expect(stationHead.availableNow, contains('عرض وإدارة مستخدمي المحطة والتعيينات المسموحة'));
    expect(stationHead.availableNow, isNot(contains('مراجعة النشرات والإرجاع ضمن المحطة المخوّلة')));
    expect(stationHead.blockedUntilContract, contains(
      'أعطال المعدات وبلاغات الدعم: لم يُثبت ربط أذوناتها بهذا الدور في مصفوفة الدور الحالية',
    ));
  });


  test('role capability labels match the checked-in PostgreSQL allow-list', () {
    for (final code in ['observer', 'station_auditor', 'chief_auditor']) {
      final role = kRoleWorkspaces.singleWhere((r) => r.code == code);
      expect(role.availableNow, isEmpty, reason: '$code has no seeded observation permission');
      expect(role.blockedUntilContract, isNotEmpty);
      expect(role.summaryAr, contains('مسندة'));
    }

    final network = kRoleWorkspaces.singleWhere((r) => r.code == 'network_director');
    expect(network.availableNow, contains('اعتماد المحطة أو رفضها أو طلب تعديلها مع توثيق السبب'));
    expect(network.availableNow, isNot(contains('إدخال نشرة')));

    final stationHead = kRoleWorkspaces.singleWhere((r) => r.code == 'station_head');
    expect(stationHead.availableNow, contains('مراجعة طلبات التسجيل في مرحلة المحطة'));
    expect(stationHead.availableNow, isNot(contains('مراجعة النشرات والإرجاع ضمن المحطة المخوّلة')));

    final systemAdmin = kRoleWorkspaces.singleWhere((r) => r.code == 'system_admin');
    expect(systemAdmin.availableNow, contains('مراجعة طلبات التسجيل في المرحلة النظامية الثانية'));
    expect(systemAdmin.availableNow, isNot(contains('إدارة مستخدمين وطنية كاملة')));

    final statistics = kRoleWorkspaces.singleWhere((r) => r.code == 'statistics_director');
    final aftn = kRoleWorkspaces.singleWhere((r) => r.code == 'aftn_operator');
    expect(statistics.availableNow, isEmpty);
    expect(aftn.availableNow, isEmpty);
  });
  test('role workspace codes and Arabic titles are unique', () {
    final codes = kRoleWorkspaces.map((role) => role.code).toSet();
    final titles = kRoleWorkspaces.map((role) => role.titleAr).toSet();
    expect(codes.length, kRoleWorkspaces.length);
    expect(titles.length, kRoleWorkspaces.length);
  });

}
