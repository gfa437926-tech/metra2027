import 'package:flutter/material.dart';

/// Executive workspace for the general director.
///
/// The screen deliberately separates strategic oversight areas from live
/// operational data. No totals, rankings, alerts, or decisions are fabricated.
class GeneralDirectorWorkspaceScreen extends StatelessWidget {
  const GeneralDirectorWorkspaceScreen({super.key});

  static const _areas = <_ExecutiveArea>[
    _ExecutiveArea(
      'شبكة المحطات',
      'نظرة إشرافية على المحطات ومراكز الرصد والتغطية الجغرافية.',
      Icons.hub_outlined,
    ),
    _ExecutiveArea(
      'جودة الرصد والنشرات',
      'اكتمال الرصد الساعي واليومي، المراجعة، الإرجاع، والاعتماد.',
      Icons.fact_check_outlined,
    ),
    _ExecutiveArea(
      'الإدارات والشعب',
      'متابعة مسؤوليات الرصد والمناخ والشبكة والاتصالات وتقنية المعلومات.',
      Icons.account_tree_outlined,
    ),
    _ExecutiveArea(
      'الأعطال واستمرارية العمل',
      'الإشراف على أعطال أجهزة الرصد والاتصالات وFTN والصيانة.',
      Icons.health_and_safety_outlined,
    ),
    _ExecutiveArea(
      'التقارير والمؤشرات',
      'التقارير التشغيلية والمناخية ومؤشرات الأداء المعتمدة ومصادرها.',
      Icons.query_stats_outlined,
    ),
    _ExecutiveArea(
      'الحوكمة والتدقيق',
      'قرارات الاعتماد والصلاحيات وسجل التدقيق والامتثال.',
      Icons.policy_outlined,
    ),
  ];

  static const _principles = <String>[
    'لا تظهر أعداد المحطات أو المستخدمين أو الرصدات قبل تحميلها من API موثوق.',
    'كل مؤشر يجب أن يوضح مصدره وفترة تغطيته ووقت آخر تحديث.',
    'المدير العام يطّلع على النتائج ولا يتجاوز صلاحيات الأدوار الفنية المعتمدة.',
    'لا تُنفذ قرارات اعتماد أو منح صلاحيات أو إسناد مهام من لوحة غير موصولة.',
    'التصدير والمرفقات لا تتاح إلا بعد التحقق من التفويض ونطاق البيانات.',
  ];

  @override
  Widget build(BuildContext context) => Directionality(
        textDirection: TextDirection.rtl,
        child: DefaultTabController(
          length: 4,
          child: Scaffold(
            appBar: AppBar(
              title: const Text('لوحة المدير العام'),
              bottom: const TabBar(
                isScrollable: true,
                tabs: [
                  Tab(icon: Icon(Icons.dashboard_outlined), text: 'الرؤية العامة'),
                  Tab(icon: Icon(Icons.account_tree_outlined), text: 'قطاعات العمل'),
                  Tab(icon: Icon(Icons.insights_outlined), text: 'المؤشرات والتقارير'),
                  Tab(icon: Icon(Icons.verified_user_outlined), text: 'الحوكمة'),
                ],
              ),
            ),
            body: const TabBarView(
              children: [
                _ExecutiveOverview(),
                _ExecutiveAreas(),
                _ExecutiveIndicators(),
                _ExecutiveGovernance(),
              ],
            ),
          ),
        ),
      );
}

class _ExecutiveOverview extends StatelessWidget {
  const _ExecutiveOverview();

  @override
  Widget build(BuildContext context) => ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Card(
            elevation: 0,
            child: Padding(
              padding: const EdgeInsets.all(18),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(Icons.account_balance_outlined,
                      size: 38, color: Theme.of(context).colorScheme.primary),
                  const SizedBox(height: 12),
                  Text('الإشراف العام على أعمال الأرصاد',
                      style: Theme.of(context).textTheme.titleLarge),
                  const SizedBox(height: 8),
                  const Text(
                    'مساحة متابعة تنفيذية تربط قطاعات المحطات والرصد والمناخ والدعم الفني والتقارير ضمن حدود التفويض المعتمد.',
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
          const _ExecutiveDataGate(),
          const SizedBox(height: 12),
          Text('محاور الإشراف', style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 8),
          for (final area in GeneralDirectorWorkspaceScreen._areas)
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
}

class _ExecutiveAreas extends StatelessWidget {
  const _ExecutiveAreas();

  @override
  Widget build(BuildContext context) => ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Text('قطاعات العمل', style: Theme.of(context).textTheme.titleLarge),
          const SizedBox(height: 8),
          const Text(
            'توضح هذه الخريطة نطاقات الإشراف ولا تمثل تكليفات أو حالات تشغيلية فعلية.',
          ),
          const SizedBox(height: 12),
          for (var i = 0;
              i < GeneralDirectorWorkspaceScreen._areas.length;
              i++)
            Card(
              elevation: 0,
              child: ListTile(
                leading: CircleAvatar(child: Text('${i + 1}')),
                title: Text(GeneralDirectorWorkspaceScreen._areas[i].title),
                subtitle:
                    Text(GeneralDirectorWorkspaceScreen._areas[i].description),
              ),
            ),
        ],
      );
}

class _ExecutiveIndicators extends StatelessWidget {
  const _ExecutiveIndicators();

  @override
  Widget build(BuildContext context) => ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Text('المؤشرات والتقارير', style: Theme.of(context).textTheme.titleLarge),
          const SizedBox(height: 8),
          const Text(
            'المؤشرات التالية مطلوبة في لوحة المدير العام، لكنها لا تعرض قيماً قبل توفر مصدر بيانات معتمد.',
          ),
          const SizedBox(height: 12),
          for (final label in const [
            'تغطية المحطات وتوفر الرصد',
            'اكتمال النشرات الساعية واليومية',
            'زمن مراجعة الرصدات وقرارات الإرجاع',
            'جاهزية أجهزة الرصد ومعايرتها',
            'استمرارية روابط الاتصالات ونقل FTN',
            'مخرجات التحليل والتقارير المناخية',
          ])
            Card(
              elevation: 0,
              child: ListTile(
                leading: const Icon(Icons.query_stats_outlined),
                title: Text(label),
                subtitle: const Text('بانتظار مصدر بيانات API موثوق'),
                trailing: const Icon(Icons.lock_outline),
              ),
            ),
          const SizedBox(height: 12),
          const _ExecutiveDataGate(),
        ],
      );
}

class _ExecutiveGovernance extends StatelessWidget {
  const _ExecutiveGovernance();

  @override
  Widget build(BuildContext context) => ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Text('الحوكمة وحدود التفويض',
              style: Theme.of(context).textTheme.titleLarge),
          const SizedBox(height: 12),
          for (final principle in GeneralDirectorWorkspaceScreen._principles)
            Card(
              elevation: 0,
              child: ListTile(
                leading: const Icon(Icons.policy_outlined),
                title: Text(principle),
              ),
            ),
          const SizedBox(height: 12),
          const _ExecutiveDataGate(),
        ],
      );
}

class _ExecutiveDataGate extends StatelessWidget {
  const _ExecutiveDataGate();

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
              const Expanded(
                child: Text(
                  'لوحة المؤشرات والقرارات التنفيذية غير موصولة حالياً بعقد API معتمد متعدد المحطات. لذلك لا توجد أرقام أو تنبيهات افتراضية، ولا يمكن اعتماد قرارات أو إسناد مهام أو تصدير بيانات من هذه الشاشة.',
                ),
              ),
            ],
          ),
        ),
      );
}

class _ExecutiveArea {
  const _ExecutiveArea(this.title, this.description, this.icon);

  final String title;
  final String description;
  final IconData icon;
}
