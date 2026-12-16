/// Documentation-only mirror of the PostgreSQL server allow-list.
/// This catalogue never grants access. The API must authorize every request.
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
    summaryAr: 'إدخال الرصد وتعديل المسودات الخاصة به وإرسالها للمراجعة ضمن المحطة المعتمدة.',
    serverPermissions: [
      'observation.create',
      'observation.edit_own_draft',
      'observation.submit',
    ],
    availableNow: [
      'نماذج الرصد اليومية والساعية والظواهر في واجهة Flutter',
      'التحقق من المدخلات وإرسال معرّف منع التكرار إلى API',
    ],
    blockedUntilContract: [
      'أي اعتماد أو تعديل لسجل مستخدم آخر',
      'العمل دون حساب ومحطة وتعيين وصلاحية معتمدة من الخادم',
    ],
  ),
  RoleWorkspaceDefinition(
    code: 'station_head',
    titleAr: 'رئيس المحطة',
    summaryAr: 'مراجعة الرصد وإرجاعه، واعتماد طلبات التسجيل الأولية، وإدارة مستخدمي المحطة ضمن نطاقها.',
    serverPermissions: [
      'observation.review',
      'observation.return_for_correction',
      'registrations.station.approve',
      'users.station.view',
      'users.station.manage',
    ],
    availableNow: [
      'طابور مراجعة النشرات وإرجاعها بسبب موثق',
      'واجهات طلبات التسجيل وتعيينات المحطة وسجل التدقيق',
    ],
    blockedUntilContract: [
      'اعتماد نهائي لا يخص مرحلة رئيس المحطة',
      'إدارة مستخدمين خارج المحطة أو تجاوز موافقات الشخصين',
    ],
  ),
  RoleWorkspaceDefinition(
    code: 'station_auditor',
    titleAr: 'مدقق المحطة',
    summaryAr: 'مراجعة النشرات وإرجاعها للتصحيح داخل نطاق المحطة المعتمدة؛ لا يُمنح اعتماداً نهائياً تلقائياً.',
    serverPermissions: [
      'observation.review',
      'observation.return_for_correction',
    ],
    availableNow: [
      'عرض طابور المراجعة عند سماح API',
      'إرجاع النشرة مع سبب التصحيح',
    ],
    blockedUntilContract: [
      'زر الاعتماد النهائي ما لم يمنحه الخادم صراحة',
      'قراءة أو تعديل بيانات محطة أخرى',
    ],
  ),
  RoleWorkspaceDefinition(
    code: 'chief_auditor',
    titleAr: 'المدقق العام',
    summaryAr: 'اعتماد النشرات أو إرجاعها وفق الصلاحية النهائية المحددة من الخادم.',
    serverPermissions: [
      'observation.approve',
      'observation.return_for_correction',
    ],
    availableNow: [],
    blockedUntilContract: [
      'رحلة Flutter مستقلة للمدقق العام وربط قرار الاعتماد بصلاحية observation.approve',
      'اختبارات السماح والمنع لكل محطة ولكل قرار',
    ],
  ),
  RoleWorkspaceDefinition(
    code: 'network_director',
    titleAr: 'مدير الشبكة',
    summaryAr: 'مراجعة دليل المحطات وتغييرات كتالوج المحطات فقط وفق صلاحية الخادم.',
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
    summaryAr: 'لا توجد صلاحيات رصد ممنوحة لهذا الدور في allow-list الحالي.',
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
    summaryAr: 'لا توجد صلاحية AFTN تشغيلية ممنوحة لهذا الدور في allow-list الحالي.',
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
    summaryAr: 'اعتماد المرحلة النظامية الثانية وإدارة مستخدمي المحطات ضمن النطاق؛ لا يوجد تجاوز شامل للصلاحيات.',
    serverPermissions: [
      'registrations.system.approve',
      'users.station.view',
      'users.station.manage',
    ],
    availableNow: [],
    blockedUntilContract: [
      'شاشة اعتماد المرحلة الثانية وربطها بصلاحية registrations.system.approve',
      'تهيئة أول مدير نظام بطريقة آمنة ومراجعة مستقلة',
      'أي تجاوز عام لنطاق المحطة أو الصلاحيات',
    ],
  ),
];
