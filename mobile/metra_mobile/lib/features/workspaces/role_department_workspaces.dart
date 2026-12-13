import 'package:flutter/material.dart';

enum RoleDepartmentKind {
  auditor,
  stationChief,
  observationManager,
  climateManager,
  systemManager,
  networkChief,
  observationEquipmentFaults,
}

/// Role-specific workspace for operational leadership and assurance roles.
/// It describes responsibilities and required evidence without inventing
/// live queues, metrics, permissions, or server-side actions.
class RoleDepartmentWorkspaceScreen extends StatelessWidget {
  const RoleDepartmentWorkspaceScreen({
    super.key,
    required this.kind,
    required this.title,
    required this.subtitle,
    required this.sections,
    required this.icon,
  });

  final RoleDepartmentKind kind;
  final String title;
  final String subtitle;
  final List<String> sections;
  final IconData icon;

  List<String> get _workflow => switch (kind) {
        RoleDepartmentKind.auditor => const [
            'تحديد نطاق المراجعة ومصدر السجل',
            'مطابقة الحقول والتوقيت وهوية المحطة',
            'فحص الأدلة وسجل التعديلات السابق',
            'توثيق نتيجة المراجعة وسببها',
            'إحالة الملاحظات إلى الجهة المخولة دون تعديل المصدر',
          ],
        RoleDepartmentKind.stationChief => const [
            'اختيار المحطة ضمن نطاق التفويض',
            'مراجعة اكتمال الرصدات الساعية واليومية',
            'متابعة تسليم المناوبة وملاحظات الراصدين',
            'تحديد أثر الأعطال على استمرارية الرصد',
            'توثيق المتابعة ورفع ما يتطلب اعتماداً مركزياً',
          ],
        RoleDepartmentKind.observationManager => const [
            'استلام الرصدات ضمن نطاق الصلاحية',
            'التحقق من الاكتمال والاتساق الزمني',
            'تحديد الرصدات التي تحتاج تصحيحاً',
            'توزيع المراجعة وفق صلاحيات الخادم',
            'توثيق قرار الاعتماد أو الإرجاع وسببه',
          ],
        RoleDepartmentKind.climateManager => const [
            'تحديد السلسلة المناخية ومصدرها',
            'مراجعة الفجوات والقيم الشاذة وجودة البيانات',
            'إعداد مهمة CLIMATOL دون افتراض تنفيذها',
            'مراجعة التشخيصات والنتائج بعد اكتمال المعالجة',
            'توثيق اعتماد النتائج والتقارير',
          ],
        RoleDepartmentKind.systemManager => const [
            'مراجعة طلبات التسجيل وفق سياسة الخادم',
            'مراجعة عضويات السلطات ونطاقاتها',
            'التحقق من الأدوار ونطاق المحطات المصرح',
            'مراجعة سجل الدخول والإجراءات',
            'توثيق تغييرات الإعدادات عبر مسار اعتماد مستقل',
          ],
        RoleDepartmentKind.networkChief => const [
            'تحديد المحطات وروابطها ضمن النطاق',
            'مراجعة أدلة جاهزية الاتصال وتوقيت القياس',
            'تحديد أثر الانقطاع على وصول النشرات',
            'تنسيق التصعيد مع الاتصالات وفرق الدعم',
            'توثيق استعادة الخدمة وقرار المتابعة',
          ],
        RoleDepartmentKind.observationEquipmentFaults => const [
            'تحديد الجهاز والمحطة ورقم الأصل',
            'تسجيل وصف العطل وأثره على الرصد',
            'تحديد الأولوية والإحالة الفنية',
            'توثيق الفحص والإصلاح والاختبار',
            'إثبات إعادة الجهاز للخدمة من الجهة المخولة',
          ],
      };

  List<String> get _controls => switch (kind) {
        RoleDepartmentKind.auditor => const [
            'المراجعة لا تمنح صلاحية تعديل السجل الأصلي.',
            'كل ملاحظة يجب أن ترتبط بدليل ومصدر وسبب واضح.',
            'التصدير يتطلب عقداً معتمداً وفحص صلاحية الوصول.',
          ],
        RoleDepartmentKind.stationChief => const [
            'تقتصر البيانات على المحطة والنطاق المخولين من الخادم.',
            'لا يُعتمد رصد أو مناوبة من دون صلاحية صريحة.',
            'حالة العطل لا تُستنتج من غياب البيانات.',
          ],
        RoleDepartmentKind.observationManager => const [
            'التحقق العلمي لا يتجاوز قواعد الخادم المعتمدة.',
            'قرار الاعتماد أو الإرجاع يجب أن يحمل هوية وسبباً.',
            'لا تُعرض طوابير أو مؤشرات غير محملة من مصدر موثوق.',
          ],
        RoleDepartmentKind.climateManager => const [
            'لا تُعرض نتائج تجانس أو تحليل قبل تنفيذ فعلي موثق.',
            'مصدر السلسلة والفترة والوحدات يجب أن تكون واضحة.',
            'لا يتم تشغيل محرك R أو اعتماد نتائجه من شاشة غير موصولة.',
          ],
        RoleDepartmentKind.systemManager => const [
            'الواجهة لا تمنح الأدوار أو العضويات ولا توسع نطاقاتها.',
            'قرارات الوصول وتغيير الإعدادات خادمية ومسجلة تدقيقياً.',
            'لا تُعرض أسرار أو رموز وصول أو بيانات اعتماد.',
          ],
        RoleDepartmentKind.networkChief => const [
            'حالة الرابط تتطلب قياساً موثقاً وتوقيت تحديث.',
            'لا تنفذ الواجهة فحص اتصال أو إعادة إرسال.',
            'تغيير الإسناد أو التصعيد يتطلب صلاحية خادمية.',
          ],
        RoleDepartmentKind.observationEquipmentFaults => const [
            'لا يُعلن الإصلاح مكتملاً دون اختبار موثق.',
            'لا يتم تغيير حالة الأصل أو مخزون القطع محلياً.',
            'إعادة الخدمة قرار فني مخول ومسجل.',
          ],
      };

  @override
  Widget build(BuildContext context) => Directionality(
        textDirection: TextDirection.rtl,
        child: DefaultTabController(
          length: 4,
          child: Scaffold(
            appBar: AppBar(
              title: Text(title),
              bottom: const TabBar(
                isScrollable: true,
                tabs: [
                  Tab(icon: Icon(Icons.dashboard_outlined), text: 'الرئيسية'),
                  Tab(icon: Icon(Icons.view_list_outlined), text: 'اختصاصات الدور'),
                  Tab(icon: Icon(Icons.account_tree_outlined), text: 'سير العمل'),
                  Tab(icon: Icon(Icons.verified_user_outlined), text: 'الحوكمة'),
                ],
              ),
            ),
            body: TabBarView(
              children: [
                _home(context),
                _sectionList(context),
                _workflowPage(context),
                _controlsPage(context),
              ],
            ),
          ),
        ),
      );

  Widget _home(BuildContext context) => ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Card(
            elevation: 0,
            child: Padding(
              padding: const EdgeInsets.all(18),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(icon, size: 36, color: Theme.of(context).colorScheme.primary),
                  const SizedBox(height: 10),
                  Text(title, style: Theme.of(context).textTheme.titleLarge),
                  const SizedBox(height: 8),
                  Text(subtitle),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
          const _RoleGate(),
          const SizedBox(height: 12),
          Text('مجالات المسؤولية', style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 8),
          for (final section in sections)
            Card(
              elevation: 0,
              child: ListTile(
                leading: const Icon(Icons.task_alt_outlined),
                title: Text(section),
              ),
            ),
        ],
      );

  Widget _sectionList(BuildContext context) => ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Text('اختصاصات الدور', style: Theme.of(context).textTheme.titleLarge),
          const SizedBox(height: 8),
          const Text('توضح هذه القائمة نطاق المسؤولية الوظيفية ولا تمثل بيانات تشغيلية أو صلاحيات ممنوحة.'),
          const SizedBox(height: 12),
          for (var i = 0; i < sections.length; i++)
            Card(
              elevation: 0,
              child: ListTile(
                leading: CircleAvatar(child: Text('${i + 1}')),
                title: Text(sections[i]),
              ),
            ),
        ],
      );

  Widget _workflowPage(BuildContext context) => ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Text('سير العمل المرجعي', style: Theme.of(context).textTheme.titleLarge),
          const SizedBox(height: 8),
          const Text('المراحل التالية توضح التسلسل المطلوب. لا تُنفذ انتقالات أو قرارات مركزية قبل توفر عقد API معتمد.'),
          const SizedBox(height: 12),
          for (var i = 0; i < _workflow.length; i++)
            Card(
              elevation: 0,
              child: ListTile(
                leading: CircleAvatar(child: Text('${i + 1}')),
                title: Text(_workflow[i]),
                subtitle: const Text('إجراء مركزي غير موصول حالياً'),
                trailing: const Icon(Icons.lock_outline),
              ),
            ),
          const SizedBox(height: 12),
          const _RoleGate(),
        ],
      );

  Widget _controlsPage(BuildContext context) => ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Text('ضوابط الصلاحيات والتدقيق', style: Theme.of(context).textTheme.titleLarge),
          const SizedBox(height: 12),
          for (final control in _controls)
            Card(
              elevation: 0,
              child: ListTile(
                leading: const Icon(Icons.policy_outlined),
                title: Text(control),
              ),
            ),
          const SizedBox(height: 12),
          const _RoleGate(),
        ],
      );
}

class _RoleGate extends StatelessWidget {
  const _RoleGate();

  @override
  Widget build(BuildContext context) => Card(
        elevation: 0,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Icon(Icons.lock_clock_outlined),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  'مصدر البيانات التشغيلية لهذا الدور غير موصول بالكامل. لا توجد طوابير أو أرقام افتراضية، وتبقى القرارات والإسناد والتعديل والتصدير موقوفة حتى اعتماد عقد API والتحقق من صلاحيات الخادم.',
                  style: Theme.of(context).textTheme.bodyMedium,
                ),
              ),
            ],
          ),
        ),
      );
}
