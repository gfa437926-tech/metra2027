/// Documentation-only mirror of the actual PostgreSQL seed allow-list.
/// Observation permission codes appear in policy prose but are intentionally
/// NOT seeded in the checked-in database. This catalogue never grants access.
class RoleWorkspaceDefinition {
  const RoleWorkspaceDefinition({
    required this.code,
    required this.titleAr,
    required this.summaryAr,
    required this.serverPermissions,
    required this.availableNow,
    required this.blockedUntilContract,
  });

  final String code;
  final String titleAr;
  final String summaryAr;
  final List<String> serverPermissions;
  final List<String> availableNow;
  final List<String> blockedUntilContract;
}

const List<RoleWorkspaceDefinition> kRoleWorkspaces = [
  RoleWorkspaceDefinition(
    code: 'observer',
    titleAr: 'الراصد',
    summaryAr: 'إدخال الرصد ضمن محطة معتمدة بعد منح الصلاحيات صراحة في قاعدة البيانات.',
    serverPermissions: [],
    availableNow: [],
    blockedUntilContract: [
      'observation.create و observation.edit_own_draft و observation.submit غير مزروعة في قاعدة البيانات حالياً',
      'لا يمكن تشغيل إدخال الرصد حتى اعتماد mapping رسمي للدور واختباره في PostgreSQL',
    ],
  ),
  RoleWorkspaceDefinition(
    code: 'station_head',
    titleAr: 'رئيس المحطة',
    summaryAr: 'إدارة مستخدمي المحطة وطلبات التسجيل الأولية ضمن نطاق المحطة.',
    serverPermissions: [
      'registrations.station.approve',
      'users.station.view',
      'users.station.manage',
    ],
    availableNow: [
      'واجهات طلبات التسجيل الأولية',
      'واجهات مستخدمي المحطة والتعيينات ضمن النطاق',
    ],
    blockedUntilContract: [
      'observation.review و observation.return_for_correction غير مزروعتين في قاعدة البيانات حالياً',
      'لا تفتح طوابير الرصد قبل اعتماد mapping رسمي للصلاحيات',
      'إدارة مستخدمين خارج المحطة أو تجاوز موافقات الشخصين',
    ],
  ),
  RoleWorkspaceDefinition(
    code: 'station_auditor',
    titleAr: 'مدقق المحطة',
    summaryAr: 'مراجعة النشرات وإرجاعها بعد اعتماد mapping للصلاحيات في PostgreSQL.',
    serverPermissions: [],
    availableNow: [],
    blockedUntilContract: [
      'observation.review و observation.return_for_correction غير مزروعتين في قاعدة البيانات حالياً',
      'لا تفتح شاشة مراجعة الرصد قبل اعتماد mapping رسمي واختبارات PostgreSQL',
      'قراءة أو تعديل بيانات محطة أخرى',
    ],
  ),
  RoleWorkspaceDefinition(
    code: 'chief_auditor',
    titleAr: 'المدقق العام',
    summaryAr: 'اعتماد النشرات أو إرجاعها بعد اعتماد صلاحيات القرار النهائي في PostgreSQL.',
    serverPermissions: [],
    availableNow: [],
    blockedUntilContract: [
      'observation.approve و observation.return_for_correction غير مزروعتين في قاعدة البيانات حالياً',
      'رحلة Flutter مستقلة بعد اعتماد mapping رسمي واختبارات PostgreSQL',
      'اختبارات السماح والمنع لكل محطة ولكل قرار',
    ],
  ),
  RoleWorkspaceDefinition(
    code: 'network_director',
    titleAr: 'مدير الشبكة',
    summaryAr: 'مراجعة كتالوج المحطات فقط وفق صلاحية الخادم.',
    serverPermissions: [
      'stations.catalogue.review',
    ],
    availableNow: [],
    blockedUntilContract: [
      'شاشة مراجعة كتالوج مخصصة مرتبطة بمسار API واختبارها من هذا الدور',
      'أي صلاحية مراجعة أو اعتماد للنشرات الجوية',
    ],
  ),
  RoleWorkspaceDefinition(
    code: 'statistics_director',
    titleAr: 'مدير الإحصاء',
    summaryAr: 'لا توجد صلاحيات تشغيلية مزروعة لهذا الدور في allow-list الحالي.',
    serverPermissions: [],
    availableNow: [],
    blockedUntilContract: [
      'اعتماد صلاحيات التقارير والإحصاء صراحة في سياسة الخادم قبل إظهار بيانات تشغيلية',
      'عقد API للتقارير مع مصدر بيانات معتمد واختبارات نطاق',
    ],
  ),
  RoleWorkspaceDefinition(
    code: 'aftn_operator',
    titleAr: 'مشغل AFTN',
    summaryAr: 'لا توجد صلاحيات AFTN تشغيلية مزروعة لهذا الدور في allow-list الحالي.',
    serverPermissions: [],
    availableNow: [],
    blockedUntilContract: [
      'صلاحيات AFTN محددة للإرسال والاستقبال والمراجعة',
      'قناة خادمية موثقة وتخزين وسجل تدقيق واختبارات منع الوصول',
    ],
  ),
  RoleWorkspaceDefinition(
    code: 'system_admin',
    titleAr: 'مدير النظام',
    summaryAr: 'اعتماد المرحلة النظامية الثانية وإدارة مستخدمي المحطات ضمن النطاق؛ لا يوجد تجاوز شامل.',
    serverPermissions: [
      'registrations.system.approve',
      'users.station.view',
      'users.station.manage',
      'authority.access.review',
      'authority.access.revoke',
    ],
    availableNow: [
      'مسارات API لإدارة العضويات ومنح الصلاحيات وسجل التدقيق',
      'مسارات إدارة مستخدمي المحطات ضمن النطاق',
    ],
    blockedUntilContract: [
      'شاشة اعتماد المرحلة الثانية وربطها بصلاحية registrations.system.approve',
      'تهيئة أول مدير نظام بطريقة آمنة ومراجعة مستقلة',
      'أي تجاوز عام لنطاق المحطة أو الصلاحيات',
    ],
  ),
];
