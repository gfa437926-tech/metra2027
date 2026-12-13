import 'package:flutter/material.dart';

enum SpecializedDepartmentKind { informationTechnology, communications, workshop }

/// Department-specific operational map. Live queues and mutations stay gated
/// until a reviewed API contract and server-side authorization are available.
class SpecializedDepartmentWorkspaceScreen extends StatelessWidget {
  const SpecializedDepartmentWorkspaceScreen({
    super.key,
    required this.kind,
    required this.title,
  });

  final SpecializedDepartmentKind kind;
  final String title;

  String get _subtitle => switch (kind) {
        SpecializedDepartmentKind.informationTechnology =>
          'إدارة أعطال الأنظمة والحسابات والأجهزة والبيانات وخدمات المستخدمين.',
        SpecializedDepartmentKind.communications =>
          'إدارة روابط المحطات ووسائط الاتصال واستمرارية نقل النشرات والملفات.',
        SpecializedDepartmentKind.workshop =>
          'إدارة صيانة أجهزة الرصد والمعايرة وقطع الغيار وإعادة الأجهزة للخدمة.',
      };

  List<_DepartmentArea> get _areas => switch (kind) {
        SpecializedDepartmentKind.informationTechnology => const [
            _DepartmentArea('الأجهزة ومحطات العمل', 'الحواسيب والطابعات والماسحات والأجهزة الطرفية.', Icons.computer_outlined),
            _DepartmentArea('الأنظمة والبرمجيات', 'أعطال التطبيقات والتحديثات والتوافق وإصدارات البرامج.', Icons.apps_outlined),
            _DepartmentArea('الحسابات والوصول', 'مشكلات تسجيل الدخول والعضويات والوصول؛ القرار النهائي للخادم.', Icons.manage_accounts_outlined),
            _DepartmentArea('الشبكات والبيانات', 'اتصال الشبكة ومشكلات قواعد البيانات وتكامل البيانات.', Icons.storage_outlined),
            _DepartmentArea('استمرارية الخدمة', 'الأثر التشغيلي والأولوية وخطة الاستعادة والتوثيق.', Icons.health_and_safety_outlined),
          ],
        SpecializedDepartmentKind.communications => const [
            _DepartmentArea('الروابط والمحطات', 'نوع الرابط ومعرّف الاتصال والمحطة الطرفية ومصدر القياس.', Icons.hub_outlined),
            _DepartmentArea('وسائط الاتصال', 'الألياف والاتصال الخلوي واللاسلكي والأقمار الصناعية والربط السلكي.', Icons.settings_input_antenna_outlined),
            _DepartmentArea('نقل النشرات والملفات', 'اتجاه النقل ومرجع الرسالة والتأخير والرفض وإقرار الاستلام.', Icons.swap_horiz_outlined),
            _DepartmentArea('التصعيد والاستعادة', 'تحديد أثر الانقطاع ومسار التصعيد وإثبات عودة الخدمة.', Icons.route_outlined),
            _DepartmentArea('جودة الاتصال', 'مصدر القياس وتوقيت آخر تحديث وفترة الانقطاع؛ لا توجد مراقبة حية حالياً.', Icons.monitor_heart_outlined),
          ],
        SpecializedDepartmentKind.workshop => const [
            _DepartmentArea('أوامر الصيانة', 'طلب الصيانة والفحص والتشخيص والإصلاح والاختبار وإعادة الخدمة.', Icons.build_outlined),
            _DepartmentArea('الصيانة الوقائية', 'خطط الفحص الدوري والاستحقاقات القادمة وسجل التنفيذ.', Icons.event_repeat_outlined),
            _DepartmentArea('المعايرة', 'تاريخ المعايرة والمرجع والنتيجة وحدود القبول.', Icons.tune_outlined),
            _DepartmentArea('قطع الغيار', 'رقم القطعة والكمية المطلوبة والتوفر والبدائل المعتمدة.', Icons.inventory_2_outlined),
            _DepartmentArea('جاهزية أجهزة الرصد', 'حالة الجهاز وأثر خروجه من الخدمة على اكتمال الرصد.', Icons.sensors_outlined),
          ],
      };

  List<String> get _lifecycle => switch (kind) {
        SpecializedDepartmentKind.informationTechnology => const [
            'استلام البلاغ وتحديد الخدمة المتأثرة',
            'تصنيف المشكلة والأولوية والأثر',
            'التشخيص والإحالة إلى الفريق المختص',
            'اختبار الحل والتحقق من المستخدم',
            'توثيق الإغلاق وسبب الحل',
          ],
        SpecializedDepartmentKind.communications => const [
            'استلام بلاغ الاتصال وربطه بالمحطة والرابط',
            'تحديد اتجاه النقل ووسيط الاتصال والأثر',
            'التشخيص والتصعيد إلى مزود أو فريق الربط',
            'التحقق من عودة الاتصال وتسليم الرسائل',
            'توثيق مدة الانقطاع وإقرار الاستعادة',
          ],
        SpecializedDepartmentKind.workshop => const [
            'استلام طلب الصيانة وتحديد الأصل',
            'الفحص وتقدير الأولوية وقطع الغيار',
            'الإصلاح أو المعايرة وتوثيق العمل',
            'اختبار ما بعد الإصلاح والتحقق الفني',
            'اعتماد إعادة الجهاز للخدمة وتحديث السجل',
          ],
      };

  List<String> get _governance => switch (kind) {
        SpecializedDepartmentKind.informationTechnology => const [
            'لا تُعرض كلمات مرور أو أسرار أو رموز وصول في البلاغات.',
            'إسناد البلاغات وإدارة الحسابات يتطلبان صلاحية خادمية صريحة.',
            'تغييرات الأنظمة والبيانات تحتاج موافقة وسجل تدقيق.',
            'لا يُعلن إغلاق البلاغ قبل اختبار الحل وتوثيق النتيجة.',
          ],
        SpecializedDepartmentKind.communications => const [
            'لا تُنفذ اختبارات اتصال أو إعادة إرسال من هذه الواجهة.',
            'لا تُعرض حالة رابط حية دون مصدر قياس ووقت تحديث موثق.',
            'إعادة الإرسال والتوجيه والتصعيد إجراءات خادمية فقط.',
            'يجب حفظ مرجع الرسالة وإقرار التسليم ضمن سجل تدقيق.',
          ],
        SpecializedDepartmentKind.workshop => const [
            'لا يُعلن الجهاز معاداً للخدمة دون اختبار موثق.',
            'لا تُخصم قطع غيار أو تُنشأ أوامر مركزية دون API معتمد.',
            'المعايرة تحتاج مرجعاً ونتيجة وتاريخاً موثقاً.',
            'تُربط أولوية الصيانة بأثر الجهاز على الرصد دون اختلاق بيانات.',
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
                  Tab(icon: Icon(Icons.dashboard_outlined), text: 'نظرة عامة'),
                  Tab(icon: Icon(Icons.account_tree_outlined), text: 'نطاق القسم'),
                  Tab(icon: Icon(Icons.timeline_outlined), text: 'دورة المعالجة'),
                  Tab(icon: Icon(Icons.policy_outlined), text: 'الضوابط'),
                ],
              ),
            ),
            body: TabBarView(
              children: [
                _overview(context),
                _areasPage(context),
                _lifecyclePage(context),
                _governancePage(context),
              ],
            ),
          ),
        ),
      );

  Widget _overview(BuildContext context) => ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Card(
            elevation: 0,
            child: Padding(
              padding: const EdgeInsets.all(18),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(_icon, size: 36, color: Theme.of(context).colorScheme.primary),
                  const SizedBox(height: 10),
                  Text(title, style: Theme.of(context).textTheme.titleLarge),
                  const SizedBox(height: 8),
                  Text(_subtitle),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
          const _UnavailableGate(),
          const SizedBox(height: 12),
          Text('مكونات القسم', style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 8),
          for (final area in _areas)
            Card(
              elevation: 0,
              child: ListTile(
                leading: Icon(area.icon),
                title: Text(area.title),
                subtitle: Text(area.description),
                trailing: const Icon(Icons.chevron_left),
              ),
            ),
        ],
      );

  IconData get _icon => switch (kind) {
        SpecializedDepartmentKind.informationTechnology => Icons.computer_outlined,
        SpecializedDepartmentKind.communications => Icons.settings_input_antenna_outlined,
        SpecializedDepartmentKind.workshop => Icons.build_circle_outlined,
      };

  Widget _areasPage(BuildContext context) => ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Text('نطاق مسؤولية القسم', style: Theme.of(context).textTheme.titleLarge),
          const SizedBox(height: 8),
          const Text('هذه المجالات تحدد حدود عمل القسم ولا تمثل سجلات أو مؤشرات تشغيلية محملة من الخادم.'),
          const SizedBox(height: 12),
          for (var i = 0; i < _areas.length; i++)
            Card(
              elevation: 0,
              child: ListTile(
                leading: CircleAvatar(child: Text('${i + 1}')),
                title: Text(_areas[i].title),
                subtitle: Text(_areas[i].description),
              ),
            ),
        ],
      );

  Widget _lifecyclePage(BuildContext context) => ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Text('دورة المعالجة المعتمدة المطلوبة', style: Theme.of(context).textTheme.titleLarge),
          const SizedBox(height: 8),
          const Text('المراحل التالية توصيف لسير العمل المستهدف. لا يمكن تنفيذها أو تسجيل انتقالاتها مركزياً قبل اعتماد عقود الخادم.'),
          const SizedBox(height: 12),
          for (var i = 0; i < _lifecycle.length; i++)
            Card(
              elevation: 0,
              child: ListTile(
                leading: CircleAvatar(child: Text('${i + 1}')),
                title: Text(_lifecycle[i]),
                subtitle: const Text('غير موصول — بانتظار عقد API وصلاحية خادمية'),
                trailing: const Icon(Icons.lock_outline),
              ),
            ),
          const SizedBox(height: 12),
          const _UnavailableGate(),
        ],
      );

  Widget _governancePage(BuildContext context) => ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Text('ضوابط التشغيل والتدقيق', style: Theme.of(context).textTheme.titleLarge),
          const SizedBox(height: 12),
          for (final item in _governance)
            Card(
              elevation: 0,
              child: ListTile(
                leading: const Icon(Icons.verified_user_outlined),
                title: Text(item),
              ),
            ),
          const SizedBox(height: 12),
          const _UnavailableGate(),
        ],
      );
}

class _DepartmentArea {
  const _DepartmentArea(this.title, this.description, this.icon);
  final String title;
  final String description;
  final IconData icon;
}

class _UnavailableGate extends StatelessWidget {
  const _UnavailableGate();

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
                  'بيانات البلاغات والمهام والإجراءات المركزية غير متاحة حالياً لعدم وجود عقد API معتمد لهذه الوظائف. لا توجد أرقام تجريبية أو إجراءات وهمية، وتبقى القراءة والتعديل والإسناد والإغلاق والتصدير موقوفة.',
                  style: Theme.of(context).textTheme.bodyMedium,
                ),
              ),
            ],
          ),
        ),
      );
}
