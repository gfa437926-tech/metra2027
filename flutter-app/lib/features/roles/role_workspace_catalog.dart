/// Catalog of operational role workspaces. Server remains source of truth for
/// permissions; this only organizes navigation and honest capability status.
class RoleWorkspaceDefinition {
  const RoleWorkspaceDefinition({
    required this.code,
    required this.titleAr,
    required this.summaryAr,
    required this.availableNow,
    required this.blockedUntilContract,
  });

  final String code;
  final String titleAr;
  final String summaryAr;
  final List<String> availableNow;
  final List<String> blockedUntilContract;
}

const List<RoleWorkspaceDefinition> kRoleWorkspaces = [
  RoleWorkspaceDefinition(
    code: 'observer',
    titleAr: 'الراصد الجوي',
    summaryAr: 'إدخال الرصدات وتصحيح النشرات المعادة ضمن المحطة المعيّنة.',
    availableNow: [
      'دليل المحطات واختيار محطة العمل',
      'إدخال نشرة ضمن المحطة المخوّلة',
      'عرض النشرات المعادة وتصحيحها وإعادة تقديمها',
    ],
    blockedUntilContract: [
      'لا يملك صلاحيات مراجعة أو اعتماد نشرات الآخرين',
    ],
  ),
  RoleWorkspaceDefinition(
    code: 'station_auditor',
    titleAr: 'مدقق المحطة',
    summaryAr: 'مراجعة النشرات وإرجاعها للتصحيح دون صلاحية الاعتماد النهائي.',
    availableNow: [
      'طابور مراجعة النشرات ضمن المحطة المخوّلة',
      'إرجاع النشرات للتصحيح مع ملاحظة إلزامية',
    ],
    blockedUntilContract: [
      'الاعتماد النهائي غير ممنوح لهذا الدور',
    ],
  ),
  RoleWorkspaceDefinition(
    code: 'chief_auditor',
    titleAr: 'المدقق الرئيسي',
    summaryAr: 'المراجعة والاعتماد النهائي أو الإرجاع ضمن نطاق المحطة المخوّلة.',
    availableNow: [
      'طابور مراجعة النشرات',
      'اعتماد النشرات',
      'إرجاع النشرات للتصحيح مع السبب',
    ],
    blockedUntilContract: [
      'لا توجد صلاحية تلقائية لتجاوز نطاق المحطة أو اعتماد نشرات محطة غير مخوّلة',
    ],
  ),
  RoleWorkspaceDefinition(
    code: 'network_director',
    titleAr: 'رئيس دائرة الشبكات',
    summaryAr: 'مراجعة دليل المحطات ضمن الجهة المالكة فقط.',
    availableNow: [
      'عرض المحطات المعلّقة التابعة للجهة المخوّلة',
      'اعتماد المحطة أو رفضها أو طلب تعديلها مع توثيق السبب',
    ],
    blockedUntilContract: [
      'إدارة الرصدات أو اعتمادها غير ممنوح لهذا الدور',
      'إدارة وطنية لمحطات جهات أخرى غير مسموحة',
    ],
  ),
  RoleWorkspaceDefinition(
    code: 'statistics_director',
    titleAr: 'رئيس دائرة الإحصاء',
    summaryAr: 'الدور موجود في سجل الخادم، لكن لا توجد حالياً صلاحيات إحصائية تشغيلية مثبتة في مصفوفة الصلاحيات.',
    availableNow: [],
    blockedUntilContract: [
      'لا توجد صلاحيات تقارير أو إحصاء فعالة مثبتة لهذا الدور',
      'اعتماد عقود التقارير والاستعلامات والمؤشرات قبل إظهار بيانات تشغيلية',
    ],
  ),
  RoleWorkspaceDefinition(
    code: 'aftn_operator',
    titleAr: 'مسؤول تشغيل AFTN',
    summaryAr: 'الدور موجود في سجل الخادم دون صلاحيات رصد أو نقل AFTN مثبتة حالياً.',
    availableNow: [],
    blockedUntilContract: [
      'لا توجد صلاحيات AFTN تشغيلية فعالة مثبتة لهذا الدور',
      'قناة إرسال واستقبال خادمية وسجل تسليم قبل تفعيل الوحدة',
    ],
  ),

  RoleWorkspaceDefinition(
    code: 'station_head',
    titleAr: 'رئيس المحطة',
    summaryAr: 'إشراف على محطة العمل: مراجعة النشرات والتسجيلات والتعيينات ضمن المحطة.',
    availableNow: [
      'دليل المحطات واختيار محطة العمل',
      'مراجعة النشرات والإرجاع ضمن المحطة المخوّلة',
      'مراجعة طلبات التسجيل في مرحلة المحطة',
      'إدارة تعيينات الراصدين ومدققي المحطة',
      'سجل تدقيق المحطة',
    ],
    blockedUntilContract: [
      'أعطال المعدات وبلاغات الدعم: لم يُثبت ربط أذوناتها بهذا الدور في مصفوفة الدور الحالية',
      'أرشفة Excel: تتطلب صلاحيات archive.read/archive.confirm مثبتة للمستخدم',
      'تقارير إدارية مجمّعة خارج عقود API الحالية',
    ],
  ),
  RoleWorkspaceDefinition(
    code: 'observation_dept_head',
    titleAr: 'رئيس دائرة الرصد',
    summaryAr: 'متابعة جودة الإدخال والمراجعة عبر المحطات المخوّلة من الخادم فقط.',
    availableNow: [],
    blockedUntilContract: [
      'هذا الرمز غير موجود ضمن أدوار الخادم المعتمدة؛ الوظائف التالية مقترحة ومحجوبة.',
      'مراجعة النشرات ضمن المحطات المخوّلة',
      'حالة النشرات المُرجَعة والمعلّقة',
    
      'لوحة مؤشرات وطنية دون عقد تقارير معتمد',
      'اعتماد جماعي عبر محطات غير مخوّلة',
    
    ],
  ),
  RoleWorkspaceDefinition(
    code: 'communications_head',
    titleAr: 'رئيس دائرة الاتصالات',
    summaryAr: 'متابعة قنوات الاتصال والبلاغات المرتبطة بالمحطة — بلا وصول لبيانات محطة غير مخوّلة.',
    availableNow: [],
    blockedUntilContract: [
      'هذا الرمز غير موجود ضمن أدوار الخادم المعتمدة؛ لا توجد صلاحيات تشغيلية مثبتة له.',
      'بلاغات الدعم الفني المرتبطة بالمحطة',
      'ملخص التشغيل عند اختيار محطة',
    
      'لوحة اتصالات وطنية / AFTN تشغيلية كاملة',
    
    ],
  ),
  RoleWorkspaceDefinition(
    code: 'networks_head',
    titleAr: 'رئيس دائرة الشبكات',
    summaryAr: 'إشراف على جاهزية الشبكة والأعطات ذات الصلة عند توفر المسارات.',
    availableNow: [],
    blockedUntilContract: [
      'هذا الرمز غير موجود ضمن أدوار الخادم المعتمدة؛ لا توجد صلاحيات تشغيلية مثبتة له.',
      'أعطال المعدات ضمن المحطة المخوّلة',
      'بلاغات الدعم',
    
      'خريطة شبكة وطنية ومراقبة SLA',
    
    ],
  ),
  RoleWorkspaceDefinition(
    code: 'system_admin',
    titleAr: 'مدير النظام',
    summaryAr: 'إدارة الحسابات والصلاحيات والتعيينات وفق ما يفرضه Backend.',
    availableNow: [
      'مراجعة طلبات التسجيل في المرحلة النظامية الثانية',
      'إدارة تعيينات المحطة ضمن الصلاحيات والنطاق المعتمد',
      'سجل تدقيق المحطة',
      'إدارة عضويات وصلاحيات الجهة ضمن الجهة المخوّلة عند تأكيد الخادم',
    ],
    blockedUntilContract: [
      'إدارة مستخدمين وطنية كاملة أو تجاوز نطاق المحطة/الجهة (غير مسموح)',
    ],
  ),
  RoleWorkspaceDefinition(
    code: 'forecaster',
    titleAr: 'المتنبئ الجوي',
    summaryAr: 'اطلاع على دليل المحطات والمقارنة الجغرافية؛ الرصد اللحظي بعد اعتماد العقد.',
    availableNow: [],
    blockedUntilContract: [
      'هذا الرمز ليس دوراً خادمياً معتمداً؛ مركز التنبؤ واجهة اطلاع مشتركة وليس صلاحية دور.',
      'مركز التنبؤ: الدليل والمقارنة والملف الكتالوجي',
      'لا تعديل أو اعتماد نشرات من واجهة الاطلاع',
    
      'لقطة الرصد اللحظية (Weather Observation Snapshot)',
      'رسوم بيانية زمنية من مصدر معتمد',
    
    ],
  ),
  RoleWorkspaceDefinition(
    code: 'aftn_recipient',
    titleAr: 'مستقبل AFTN',
    summaryAr: 'استقبال ومراجعة رسائل AFTN التشغيلية بعد اعتماد القناة والعقد.',
    availableNow: [],
    blockedUntilContract: [
      'لا يوجد حالياً role_code وصلاحيات وواجهات API تشغيلية معتمدة لهذا المكتب.',
      'قناة AFTN خادمية',
      'قوالب الرسائل والتحقق والتخزين',
      'عزل المحطة/المركز في رسائل AFTN',
    
    ],
  ),
  RoleWorkspaceDefinition(
    code: 'climatol_officer',
    titleAr: 'تجانس Climatol / المناخ',
    summaryAr: 'تشغيل التجانس على عامل معزول؛ النتائج منتج مستقل دون تعديل السجلات الأصلية.',
    availableNow: [],
    blockedUntilContract: [
      'لا يوجد حالياً role_code وصلاحيات وواجهات API تشغيلية معتمدة لهذا المكتب.',
      'عامل Climatol معزول',
      'بصمة مجموعة البيانات وإصدار البرنامج',
      'مسار اعتماد بشري للنتائج',
    
    ],
  ),
  RoleWorkspaceDefinition(
    code: 'register_uploader',
    titleAr: 'رافع السجلات الورقية والمخططات',
    summaryAr: 'رفع أصول السجلات والمخططات وربطها بالمحطة والفترة مع الحفاظ على النسخة الأصلية.',
    availableNow: [],
    blockedUntilContract: [
      'لا يوجد حالياً role_code وصلاحيات وواجهات API تشغيلية معتمدة لهذا المكتب.',
      'API رفع وتخزين خاص وآمن مع بصمة SHA-256',
      'صلاحية رفع ضمن المحطة المعيّنة فقط',
      'سياسة الاحتفاظ بالأصول ومشتقاتها',
    
    ],
  ),
  RoleWorkspaceDefinition(
    code: 'electronic_auditor',
    titleAr: 'المدقق الإلكتروني',
    summaryAr: 'مراجعة الاستخراج والفروقات والأدلة ضمن نطاق المحطات المخوّلة.',
    availableNow: [],
    blockedUntilContract: [
      'لا يوجد حالياً role_code وصلاحيات وواجهات API تشغيلية معتمدة لهذا المكتب.',
      'API حالات التدقيق والاستخراج والمقارنة',
      'صلاحيات قراءة وتصحيح منفصلة عن قرار الاعتماد',
      'سجل أحداث append-only',
    
    ],
  ),
  RoleWorkspaceDefinition(
    code: 'audit_approver',
    titleAr: 'معتمد التدقيق',
    summaryAr: 'اتخاذ القرار النهائي بعد مراجعة الأدلة والاختلافات مع توثيق السبب.',
    availableNow: [],
    blockedUntilContract: [
      'لا يوجد حالياً role_code وصلاحيات وواجهات API تشغيلية معتمدة لهذا المكتب.',
      'صلاحية audit.decide مستقلة ومحددة النطاق',
      'دورة قرارات مع أسباب وسجل غير قابل للتعديل',
    
    ],
  ),
  RoleWorkspaceDefinition(
    code: 'ai_analyst',
    titleAr: 'محلل الذكاء الاصطناعي',
    summaryAr: 'طلب التحليل والتفسير واكتشاف الشذوذ دون اعتبار النتائج رصدات أو قرارات معتمدة.',
    availableNow: [],
    blockedUntilContract: [
      'لا يوجد حالياً role_code وصلاحيات وواجهات API تشغيلية معتمدة لهذا المكتب.',
      'AI Gateway خادمي مع صلاحيات المحطة',
      'تسجيل المصدر والفترة وإصدار النموذج وعدم اليقين',
      'مراجعة بشرية ومنع التعديل التلقائي على الرصدات',
    
    ],
  ),
  RoleWorkspaceDefinition(
    code: 'model_manager',
    titleAr: 'مدير نماذج الذكاء الاصطناعي',
    summaryAr: 'إدارة مجموعات البيانات والوسوم والتدريب والتقييم في بيئة معزولة.',
    availableNow: [],
    blockedUntilContract: [
      'لا يوجد حالياً role_code وصلاحيات وواجهات API تشغيلية معتمدة لهذا المكتب.',
      'بيئة تدريب منفصلة عن API الإنتاج',
      'مجموعات اختبار مستقلة ومنع تسرب البيانات',
      'حوكمة الوسوم المرجعية البشرية',
    
    ],
  ),
  RoleWorkspaceDefinition(
    code: 'model_approver',
    titleAr: 'معتمد إصدارات النماذج',
    summaryAr: 'اعتماد إصدار النموذج أو التراجع عنه بعد مراجعة المقاييس والسلامة.',
    availableNow: [],
    blockedUntilContract: [
      'لا يوجد حالياً role_code وصلاحيات وواجهات API تشغيلية معتمدة لهذا المكتب.',
      'صلاحية ترقية/تراجع مستقلة',
      'سجل إصدار ومقاييس وبصمة مجموعة البيانات',
      'اعتماد بشري وخطة تراجع',
    
    ],
  ),
  RoleWorkspaceDefinition(
    code: 'aftn_sender',
    titleAr: 'مرسل AFTN',
    summaryAr: 'إنشاء الرسائل ومراجعتها وإرسالها عبر القناة المركزية المعتمدة فقط.',
    availableNow: [],
    blockedUntilContract: [
      'لا يوجد حالياً role_code وصلاحيات وواجهات API تشغيلية معتمدة لهذا المكتب.',
      'بوابة إرسال خادمية معتمدة',
      'قوالب وترميز وتحقق للرسائل',
      'تأكيد التسليم وسجل التدقيق',
    
    ],
  ),
];
