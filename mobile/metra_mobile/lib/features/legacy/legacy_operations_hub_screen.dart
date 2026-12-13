import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/api/metra_api_client.dart';
import '../observations/daily_observation_screen.dart';
import '../observations/hourly_observation_screen.dart';
import '../observations/observation_review_screen.dart';
import '../observations/phenomenon_observation_screen.dart';
import '../reports/observation_reports_screen.dart';
import '../admin/station_administration_screen.dart';
import '../stations/station_directory_screen.dart';
import '../forecast_centres/forecast_centre_screen.dart';
import '../authorities/authority_access_screen.dart';

import '../../core/catalog/observation_field_catalogs.dart';
import '../../core/catalog_integration/catalog_form_type.dart';
import '../../core/catalog_integration/local_catalog_observation_repository.dart';
import '../../core/catalog_integration/local_catalog_record.dart';
import '../../core/catalog_integration/local_catalog_record_store.dart';
import '../observations/catalog_observation_screen.dart';

/// Legacy METRA workspaces. Data actions remain disabled until verified APIs exist.
class LegacyOperationsHubScreen extends StatelessWidget {
  const LegacyOperationsHubScreen({super.key, this.stationId, this.api});

  final String? stationId;
  final MetraApiClient? api;

  static const _modules = <_LegacyModule>[
    _LegacyModule(title: 'الرصد الساعي', subtitle: 'نموذج الرصد الساعي المعتمد وإرساله للتحقق الخادمي', icon: Icons.schedule_outlined, source: 'pages/hourly/hourly_send/hourly_reports.html', serverForm: 'hourly', sections: ['وقت الرصد UTC', 'عناصر الرصد الساعي', 'التحقق والإرسال إلى الخادم', 'المسودة وحالة الإرسال']),
    _LegacyModule(title: 'الرصد اليومي', subtitle: 'نموذج النشرة اليومية وفترات الرصد', icon: Icons.calendar_today_outlined, source: 'pages/daily/daily_send/daily.html', serverForm: 'daily', sections: ['تاريخ التقرير', 'فترة 24 ساعة أو 06/18 UTC', 'الحرارة والهطول والثلوج', 'الظواهر والإقرار', 'التحقق والإرسال إلى الخادم']),
    _LegacyModule(title: 'تسجيل ظاهرة جوية', subtitle: 'تسجيل ظاهرة جوية وإرسالها ضمن مسار الرصد المعتمد', icon: Icons.thunderstorm_outlined, source: 'Flutter observation workflow (no separate legacy HTML entry)', serverForm: 'phenomenon', sections: ['نوع الظاهرة', 'وقت ومكان الحدوث', 'الشدة والوصف', 'التحقق والإرسال إلى الخادم']),
    _LegacyModule(title: 'مراجعة الرصدات الواردة', subtitle: 'مراجعة واعتماد الرصدات المرسلة من المحطات', icon: Icons.fact_check_outlined, source: 'view-data/rec-main.html', serverForm: 'review', sections: ['قائمة الرصدات الواردة', 'تصفية حسب المحطة والفترة', 'تفاصيل الرصدة والتحقق', 'قرار المراجع وملاحظاته']),
    _LegacyModule(title: 'السجلات المحلية', subtitle: 'عرض واستعادة وأرشفة سجلات النماذج المحفوظة على هذا الجهاز', icon: Icons.inventory_2_outlined, source: 'Flutter local catalogue record store', workspace: 'local_records', sections: ['السجلات المحفوظة لهذه المحطة والحساب', 'تفاصيل السجل وقيم الحقول', 'أرشفة السجل واستعادته', 'حذف السجل المحلي', 'نسخ نسخة JSON محلية احتياطية']),
    _LegacyModule(title: 'الرصد الزراعي', subtitle: 'نموذج الرصد الزراعي المحلي وحفظ المسودة', icon: Icons.agriculture_outlined, source: 'pages/arg/send-argicultural/agricultural_reports.html', formType: CatalogFormType.agricultural, sections: ['تاريخ التقرير', 'درجات حرارة الهواء والتربة', 'الرطوبة وضغط البخار', 'سطوع الشمس والغيوم', 'الهطول والتبخر والرياح', 'الظواهر الزراعية', 'ملاحظات الراصد وإقرار المسؤولية']),
    _LegacyModule(title: 'الرصد المناخي الساعي', subtitle: 'نموذج الرصد المناخي الساعي المحلي', icon: Icons.cloud_outlined, source: 'pages/h_climate/h_climate_send/h_climate_send.html', formType: CatalogFormType.hourlyClimate, sections: ['وقت الرصد UTC', 'درجات الحرارة الجافة والرطبة', 'الرطوبة وضغط البخار ونقطة الندى', 'الرياح والغيوم', 'ملاحظات الراصد وإقرار المسؤولية']),
    _LegacyModule(title: 'رصد الأمطار', subtitle: 'نموذج قياس الهطول المحلي', icon: Icons.water_drop_outlined, source: 'pages/rain/rain_send/rainfall_reports.html', formType: CatalogFormType.rainfall, sections: ['تاريخ ووقت الرصد', 'كمية الهطول', 'عمق الثلوج', 'إقرار المسؤولية']),
    _LegacyModule(title: 'رصد التربة', subtitle: 'نموذج درجات حرارة التربة المحلي', icon: Icons.thermostat_outlined, source: 'pages/soil/soil_send/soil-send.html', formType: CatalogFormType.soil, sections: ['وقت الرصد UTC', 'حرارة التربة عند 5 سم', 'حرارة التربة عند 10 سم', 'حرارة التربة عند 20 سم', 'حرارة التربة عند 50 سم', 'ملاحظات الراصد']),
    _LegacyModule(title: 'بلاغ أعطال الأجهزة', subtitle: 'نموذج بلاغ عطل المعدات المحلي', icon: Icons.build_outlined, source: 'pages/fix/fix.html', formType: CatalogFormType.faultEquipment, sections: ['بيانات الجهاز والعطل', 'وصف المشكلة', 'ملاحظات المبلّغ']),
    _LegacyModule(title: 'بلاغ أعطال الاتصالات', subtitle: 'نموذج بلاغ الاتصالات المحلي', icon: Icons.settings_input_antenna_outlined, source: 'pages/fix/fix-tel.html', formType: CatalogFormType.faultTelecom, sections: ['نوع عطل الاتصالات', 'وصف المشكلة', 'ملاحظات المبلّغ']),
    _LegacyModule(title: 'بلاغات تقنية المعلومات', subtitle: 'نموذج البلاغ التقني المحلي', icon: Icons.computer_outlined, source: 'pages/fix/it.html', formType: CatalogFormType.faultIt, sections: ['نوع المشكلة التقنية', 'وصف المشكلة', 'ملاحظات المبلّغ']),
    _LegacyModule(title: 'لوحة المدير العام', subtitle: 'المستخدمون والمحطات والرصدات المعلقة والتنبيهات', icon: Icons.dashboard_customize_outlined, source: 'managers/manager-dashboard.html', workspace: 'station_admin', sections: ['ملخص المستخدمين والصلاحيات', 'حالة المحطات', 'الرصدات الواردة والمعلقة', 'التنبيهات والتذكيرات', 'سجل النشاط', 'طلبات التسجيل', 'إحصائيات النظام']),
    _LegacyModule(title: 'إدارة الشبكة والمحطات', subtitle: 'متابعة المحطات والرصدين والنشرات والأعطال', icon: Icons.hub_outlined, source: 'managers/manag-net.html', workspace: 'station_directory', sections: ['إحصائيات المحطات النشطة', 'إحصائيات الرصدين', 'النشرات الجوية', 'أعطال المعدات', 'أعطال الاتصالات', 'مشاكل تقنية المعلومات', 'التذكيرات', 'سجل النشاط', 'رسائل المستخدمين', 'طلبات التسجيل']),
    _LegacyModule(title: 'إدارة تقنية المعلومات', subtitle: 'تحليل البلاغات التقنية وحالات المعالجة', icon: Icons.computer_outlined, source: 'managers/it-maneger.html', workspace: 'it_manager', sections: ['إجمالي البلاغات', 'متوسط زمن الحل', 'نسبة الحل', 'عدد المبلغين', 'البلاغات حسب الحالة والأهمية', 'التوزيع الشهري', 'التوزيع حسب نوع النشرة', 'المحطات الأكثر إبلاغاً']),
    _LegacyModule(title: 'إدارة الاتصالات', subtitle: 'متابعة بلاغات الاتصالات وجودة المعالجة', icon: Icons.settings_input_antenna_outlined, source: 'managers/telecom-manager.html', workspace: 'telecom_manager', sections: ['بلاغات الاتصالات', 'حالة البلاغات', 'الأولوية ومدة المعالجة', 'توزيع البلاغات حسب المحطة', 'سجل الإجراءات']),
    _LegacyModule(title: 'إدارة الورش والصيانة', subtitle: 'متابعة أعطال الأجهزة وأعمال الصيانة', icon: Icons.build_circle_outlined, source: 'managers/workshop-manager.html', workspace: 'workshop_manager', sections: ['بلاغات أعطال المعدات', 'حالة أعمال الصيانة', 'توزيع الأعطال حسب المحطة', 'الأجهزة المتكررة الأعطال', 'سجل الصيانة']),
    _LegacyModule(title: 'تقارير الرصد الساعي', subtitle: 'البحث في النشرات الساعية المعتمدة', icon: Icons.schedule_outlined, source: 'view-data/pages/hourly_reports.html', reportType: 'الرصد الساعي', sections: ['المحطة والفترة الزمنية', 'وقت الرصد UTC', 'عناصر الرصد الساعي', 'حالة الاعتماد', 'تفاصيل السجل']),
    _LegacyModule(title: 'تقارير الرصد اليومي', subtitle: 'عرض النشرات اليومية وفتراتها', icon: Icons.calendar_month_outlined, source: 'view-data/pages/daily_reports.html', reportType: 'الرصد اليومي', sections: ['المحطة وتاريخ التقرير', 'فترة 24 ساعة أو 06/18 UTC', 'الحرارة والهطول', 'الظواهر والثلوج', 'حالة الاعتماد']),
    _LegacyModule(title: 'تقارير المناخ الساعي', subtitle: 'استعراض بيانات الرصد المناخي الساعي', icon: Icons.cloud_outlined, source: 'view-data/pages/climate_hourly_reports.html', reportType: 'المناخ الساعي', sections: ['المحطة والتاريخ والساعة UTC', 'الحرارة والرطوبة', 'ضغط البخار ونقطة الندى', 'الرياح والغيوم', 'حالة الاعتماد']),
    _LegacyModule(title: 'التقارير الزراعية', subtitle: 'عرض المؤشرات الزراعية والحرارية', icon: Icons.agriculture_outlined, source: 'view-data/pages/agricultural_reports.html', reportType: 'الرصد الزراعي', sections: ['المحطة والفترة', 'درجات حرارة الهواء والتربة', 'الرطوبة والضغط البخاري', 'سطوع الشمس والغيوم', 'الهطول والتبخر والرياح', 'الظواهر الزراعية']),
    _LegacyModule(title: 'تقارير حرارة التربة', subtitle: 'استعراض القياسات حسب أعماق التربة', icon: Icons.thermostat_outlined, source: 'view-data/pages/soil_temperature.html', reportType: 'حرارة التربة', sections: ['المحطة والتاريخ والوقت UTC', 'عمق 5 سم', 'عمق 10 سم', 'عمق 20 سم', 'عمق 50 سم']),
    _LegacyModule(title: 'تقارير الأمطار', subtitle: 'مقارنة كميات الهطول حسب المحطة والفترة', icon: Icons.water_drop_outlined, source: 'view-data/pages/rainfall_reports.html', reportType: 'الأمطار', sections: ['تاريخ الرصد', 'المحطة والمحافظة', 'كمية الهطول', 'الثلوج وقياسات الأثر', 'التصفية والترتيب']),
    _LegacyModule(title: 'تقارير الظواهر الجوية', subtitle: 'البحث في الظواهر المطرية والثلجية', icon: Icons.thunderstorm_outlined, source: 'view-data/pages/phenomena.html', reportType: 'الظواهر الجوية', sections: ['نوع الظاهرة', 'المحطة والفترة', 'الشدة ووقت الحدوث', 'تفاصيل الرصد', 'جدول التأشيرات']),
    _LegacyModule(title: 'التحليل المناخي', subtitle: 'مقارنة السلاسل المناخية بين المحطات والفترات', icon: Icons.query_stats_outlined, source: 'view-data/pages/weather_analytics.html', reportType: 'التحليل المناخي', sections: ['اختيار محطة واحدة أو عدة محطات', 'الفترة من/إلى', 'النطاق الساعي UTC', 'الحرارة ونقطة الندى', 'الرياح والنشاط الجوي', 'الضغط والسطوع الشمسي', 'الرطوبة والمقارنات الإحصائية']),
    _LegacyModule(title: 'مقارنة مراكز التنبؤ والمحطات', subtitle: 'مقارنة جغرافية موثقة لمواقع المحطات وارتفاعاتها', icon: Icons.compare_arrows_outlined, source: 'Flutter forecast-centre workspace', workspace: 'forecast_centre', sections: ['اختيار محطتين إلى أربع محطات', 'الموقع والإحداثيات ومصدرها', 'الارتفاع ودقة الإحداثيات', 'المسافة من المحطة المرجعية']),
    _LegacyModule(title: 'مراجعة وصول السلطات', subtitle: 'مراجعة عضويات السلطات ومنح الصلاحيات وفق تفويض الخادم', icon: Icons.account_balance_outlined, source: 'Approved authority access API', workspace: 'authority_access', sections: ['قائمة السلطات المصرح بها', 'طابور العضويات', 'طابور منح الصلاحيات', 'قرار مسبب يفرضه الخادم']),
  ];

  @override
  Widget build(BuildContext context) => Directionality(
    textDirection: TextDirection.rtl,
    child: ListView(padding: const EdgeInsets.all(16), children: [
      Card(elevation: 0, child: Padding(padding: const EdgeInsets.all(16), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const Row(children: [Icon(Icons.account_tree_outlined, color: Color(0xFF087CF0)), SizedBox(width: 10), Expanded(child: Text('مركز واجهات METRA القديم', style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold)))]),
        const SizedBox(height: 8),
        Text('تم حصر 27 وجهة عمل وواجهة تشغيلية في مركز METRA، مع إتاحة تسجيل الظواهر الجوية كوظيفة رصد إضافية. النماذج المحلية تعمل دون خادم، أما التقارير والإدارة فتنتظر عقوداً موثقة.'),
      ]))),
      const SizedBox(height: 12),
      for (final module in _modules)
        Card(elevation: 0, margin: const EdgeInsets.only(bottom: 10), child: ListTile(
          leading: CircleAvatar(child: Icon(module.icon)),
          title: Text(module.title, style: const TextStyle(fontWeight: FontWeight.w600)),
          subtitle: Text(module.subtitle),
          trailing: const Icon(Icons.chevron_left),
          onTap: () => Navigator.of(context).push<void>(MaterialPageRoute<void>(builder: (_) => _LegacyOperationsModuleScreen(module: module, stationId: stationId, api: api))),
        )),
    ]),
  );
}

class _LegacyModule {
  const _LegacyModule({required this.title, required this.subtitle, required this.icon, required this.source, required this.sections, this.formType, this.serverForm, this.reportType, this.workspace});
  final String title;
  final String subtitle;
  final IconData icon;
  final String source;
  final List<String> sections;
  final CatalogFormType? formType;
  final String? serverForm;
  final String? reportType;
  final String? workspace;
}



/// Network manager workspace using only the approved station-directory API.
/// Observation, ticket, and communication analytics remain visibly unavailable.
class _LegacyNetworkManagerScreen extends StatefulWidget {
  const _LegacyNetworkManagerScreen({required this.api, this.stationId});
  final MetraApiClient api;
  final String? stationId;

  @override
  State<_LegacyNetworkManagerScreen> createState() => _LegacyNetworkManagerScreenState();
}

class _LegacyNetworkManagerScreenState extends State<_LegacyNetworkManagerScreen> {
  late Future<List<StationDirectoryItem>> _stations;

  @override
  void initState() {
    super.initState();
    _stations = widget.api.getAllStationDirectory();
  }

  void _refresh() => setState(() => _stations = widget.api.getAllStationDirectory());

  Widget _metric(BuildContext context, String label, String value, IconData icon) => Card(
    elevation: 0,
    child: ListTile(
      leading: Icon(icon),
      title: Text(label),
      trailing: Text(value, style: Theme.of(context).textTheme.titleLarge),
    ),
  );

  Widget _groupMetrics(
    BuildContext context,
    String title,
    List<StationDirectoryItem> stations,
    String Function(StationDirectoryItem) keyOf,
  ) {
    final counts = <String, int>{};
    for (final station in stations) {
      final key = keyOf(station).trim().isEmpty ? 'غير محدد' : keyOf(station);
      counts.update(key, (value) => value + 1, ifAbsent: () => 1);
    }
    return Card(
      elevation: 0,
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(title, style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 8),
            for (final entry in counts.entries)
              ListTile(
                dense: true,
                title: Text(entry.key),
                trailing: Text(entry.value.toString()),
              ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => DefaultTabController(
    length: 3,
    child: Scaffold(
      appBar: AppBar(
        title: const Text('إدارة الشبكة والمحطات'),
        actions: [
          IconButton(
            tooltip: 'تحديث بيانات المحطات',
            onPressed: _refresh,
            icon: const Icon(Icons.refresh),
          ),
        ],
        bottom: const TabBar(
          isScrollable: true,
          tabs: [
            Tab(icon: Icon(Icons.dashboard_outlined), text: 'لوحة الشبكة'),
            Tab(icon: Icon(Icons.map_outlined), text: 'دليل المحطات'),
            Tab(icon: Icon(Icons.monitor_heart_outlined), text: 'الرصد والأعطال'),
          ],
        ),
      ),
      body: Directionality(
        textDirection: TextDirection.rtl,
        child: TabBarView(
          children: [
            FutureBuilder<List<StationDirectoryItem>>(
              future: _stations,
              builder: (context, snapshot) {
                if (snapshot.connectionState == ConnectionState.waiting) {
                  return const Center(child: CircularProgressIndicator());
                }
                if (snapshot.hasError) {
                  return Center(
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Text('تعذر تحميل مؤشرات دليل المحطات.'),
                          TextButton(onPressed: _refresh, child: const Text('إعادة المحاولة')),
                        ],
                      ),
                    ),
                  );
                }
                final rows = snapshot.data ?? const <StationDirectoryItem>[];
                return ListView(
                  padding: const EdgeInsets.all(16),
                  children: [
                    Text('مؤشرات دليل المحطات', style: Theme.of(context).textTheme.titleLarge),
                    const SizedBox(height: 6),
                    const Text('هذه الأرقام مستخرجة من دليل المحطات المصرح به، ولا تمثل حالة الرصد أو الأعطال.'),
                    const SizedBox(height: 12),
                    _metric(context,'إجمالي المحطات المعروضة', rows.length.toString(), Icons.location_on_outlined),
                    _metric(context,'محطات تجريبية', rows.where((row) => row.isDemo).length.toString(), Icons.science_outlined),
                    _metric(context,'محطات بإحداثيات صالحة', rows.where((row) => row.hasValidCoordinates).length.toString(), Icons.gps_fixed),
                    _groupMetrics(context, 'حسب نوع المحطة', rows, (row) => row.stationType),
                    _groupMetrics(context, 'حسب الحالة التشغيلية المسجلة', rows, (row) => row.operationalStatus),
                    _groupMetrics(context, 'حسب حالة الاعتماد', rows, (row) => row.approvalStatus),
                  ],
                );
              },
            ),
            StationDirectoryScreen(api: widget.api, selectedStationId: widget.stationId),
            ListView(
              padding: const EdgeInsets.all(16),
              children: [
                Text('متابعة الرصد والأعطال', style: Theme.of(context).textTheme.titleLarge),
                const SizedBox(height: 12),
                for (final title in [
                  'إحصائيات الرصدين والنشرات الجوية',
                  'الأرصاد المرسلة والمعتمدة حسب المحطة',
                  'بلاغات أعطال أجهزة الرصد',
                  'بلاغات أعطال الاتصالات',
                  'مشاكل تقنية المعلومات',
                  'التذكيرات ورسائل المستخدمين',
                  'سجل نشاط الشبكة',
                ])
                  Card(
                    elevation: 0,
                    child: ListTile(
                      leading: const Icon(Icons.lock_outline),
                      title: Text(title),
                      subtitle: const Text('غير متاح — لا يوجد عقد استعلام معتمد في API الحالي'),
                    ),
                  ),
                const SizedBox(height: 8),
                const Text('لن تُستبدل هذه المؤشرات ببيانات محلية أو أرقام تجريبية.'),
              ],
            ),
          ],
        ),
      ),
    ),
  );
}

/// Complete legacy manager page layout. Live rows and actions remain disabled
/// until the backend exposes approved, permission-checked incident contracts.
class _LegacyManagerWorkspaceScreen extends StatelessWidget {
  const _LegacyManagerWorkspaceScreen({required this.module});

  final _LegacyModule module;

  bool get _it => module.workspace == 'it_manager';
  bool get _telecom => module.workspace == 'telecom_manager';

  List<String> get _statuses => _it
      ? const ['قيد الانتظار', 'قيد المعالجة', 'تم الحل', 'مغلق']
      : _telecom
          ? const ['معلق', 'قيد المراجعة', 'تم الإصلاح', 'ملغي']
          : const ['قيد المعالجة', 'في انتظار المراجعة', 'قيد التنفيذ', 'تم الإصلاح', 'ملغي'];

  List<String> get _priorities => _it
      ? const ['منخفضة', 'متوسطة', 'عالية', 'حرجة']
      : const ['غير عاجل', 'عاجل'];

  @override
  Widget build(BuildContext context) {
    final title = module.title;
    return DefaultTabController(
      length: 3,
      child: Scaffold(
        appBar: AppBar(
          title: Text(title),
          bottom: const TabBar(
            isScrollable: true,
            tabs: [
              Tab(icon: Icon(Icons.dashboard_outlined), text: 'المؤشرات'),
              Tab(icon: Icon(Icons.list_alt), text: 'قائمة البلاغات'),
              Tab(icon: Icon(Icons.edit_note), text: 'إدارة البلاغ'),
            ],
          ),
        ),
        body: Directionality(
          textDirection: TextDirection.rtl,
          child: TabBarView(
            children: [
              _overview(context),
              _queue(context),
              _editor(context),
            ],
          ),
        ),
      ),
    );
  }

  Widget _overview(BuildContext context) => ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Card(
            elevation: 0,
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(module.subtitle,
                      style: Theme.of(context).textTheme.titleMedium),
                  const SizedBox(height: 8),
                  const Text('المؤشرات الحية غير متاحة قبل ربط مصدر البلاغات المعتمد.'),
                  const SizedBox(height: 12),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final period in ['اليوم', 'هذا الأسبوع', 'هذا الشهر', 'هذه السنة', 'الكل'])
                        Chip(label: Text(period)),
                    ],
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
          GridView.count(
            crossAxisCount: MediaQuery.sizeOf(context).width > 700 ? 3 : 2,
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            childAspectRatio: 1.8,
            children: [
              _metric(context, 'إجمالي البلاغات', '—', Icons.assignment_outlined),
              _metric(context, 'قيد المعالجة', '—', Icons.pending_actions_outlined),
              _metric(context, _it ? 'متوسط زمن الحل' : 'تم الإصلاح', '—', Icons.timer_outlined),
              _metric(context, _it ? 'نسبة الحل' : 'عاجل', '—', Icons.task_alt_outlined),
              _metric(context, 'عدد المبلغين', '—', Icons.people_outline),
              _metric(context, 'المحطات المتأثرة', '—', Icons.location_on_outlined),
            ],
          ),
          const SizedBox(height: 12),
          _unavailableNotice(),
          const SizedBox(height: 12),
          for (final section in module.sections.where((section) =>
              !{
                'إجمالي البلاغات',
                'قيد المعالجة',
                'متوسط زمن الحل',
                'نسبة الحل',
                'عدد المبلغين',
                'المحطات المتأثرة',
                'تم الإصلاح',
                'عاجل',
              }.contains(section)))
            ListTile(
              leading: const Icon(Icons.analytics_outlined),
              title: Text(section),
              subtitle: const Text('تظهر بعد توفر بيانات البلاغات المصرح بها'),
            ),
        ],
      );

  Widget _metric(BuildContext context, String label, String value, IconData icon) => Card(
        elevation: 0,
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon),
              const Spacer(),
              Text(value, style: Theme.of(context).textTheme.headlineSmall),
              Text(label, maxLines: 2, overflow: TextOverflow.ellipsis),
            ],
          ),
        ),
      );

  Widget _queue(BuildContext context) => ListView(
        padding: const EdgeInsets.all(16),
        children: [
          TextField(
            decoration: InputDecoration(
              labelText: _it ? 'البحث في البلاغات التقنية' : 'البحث في البلاغات',
              prefixIcon: const Icon(Icons.search),
              border: const OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 12),
          DropdownButtonFormField<String>(
            decoration: const InputDecoration(
              labelText: 'حالة البلاغ',
              border: OutlineInputBorder(),
            ),
            items: _statuses.map((value) =>
              DropdownMenuItem(value: value, child: Text(value))).toList(),
            onChanged: null,
          ),
          const SizedBox(height: 12),
          DropdownButtonFormField<String>(
            decoration: const InputDecoration(
              labelText: 'الأهمية / الشدة',
              border: OutlineInputBorder(),
            ),
            items: _priorities.map((value) =>
              DropdownMenuItem(value: value, child: Text(value))).toList(),
            onChanged: null,
          ),
          const SizedBox(height: 12),
          TextField(
            decoration: const InputDecoration(
              labelText: 'المحطة',
              prefixIcon: Icon(Icons.location_on_outlined),
              border: OutlineInputBorder(),
            ),
            enabled: false,
          ),
          const SizedBox(height: 12),
          DropdownButtonFormField<String>(
            decoration: const InputDecoration(
              labelText: 'الفترة الزمنية',
              border: OutlineInputBorder(),
            ),
            items: const ['اليوم', 'آخر أسبوع', 'آخر شهر', 'آخر 3 أشهر', 'الكل']
                .map((value) => DropdownMenuItem(value: value, child: Text(value)))
                .toList(),
            onChanged: null,
          ),
          const SizedBox(height: 16),
          const Card(
            elevation: 0,
            child: Padding(
              padding: EdgeInsets.all(20),
              child: Column(
                children: [
                  Icon(Icons.cloud_off_outlined, size: 36),
                  SizedBox(height: 8),
                  Text('قائمة البلاغات غير متاحة'),
                  SizedBox(height: 6),
                  Text(
                    'لا يوجد عقد API معتمد لقراءة بلاغات الأعطال أو تصفيتها. لن نعرض سجلات محلية أو أرقاماً تجريبية على أنها بلاغات مركزية.',
                    textAlign: TextAlign.center,
                  ),
                ],
              ),
            ),
          ),
          Wrap(
            spacing: 8,
            children: [
              OutlinedButton.icon(
                onPressed: null,
                icon: const Icon(Icons.refresh),
                label: const Text('تحديث'),
              ),
              OutlinedButton.icon(
                onPressed: null,
                icon: const Icon(Icons.table_view_outlined),
                label: const Text('Excel'),
              ),
              OutlinedButton.icon(
                onPressed: null,
                icon: const Icon(Icons.picture_as_pdf_outlined),
                label: const Text('PDF'),
              ),
              OutlinedButton.icon(
                onPressed: null,
                icon: const Icon(Icons.print_outlined),
                label: const Text('طباعة'),
              ),
            ],
          ),
        ],
      );

  Widget _editor(BuildContext context) => ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Text('تسجيل / تحديث بلاغ', style: Theme.of(context).textTheme.titleLarge),
          const SizedBox(height: 12),
          DropdownButtonFormField<String>(
            decoration: const InputDecoration(
              labelText: 'نوع الجهاز أو المشكلة',
              border: OutlineInputBorder(),
            ),
            items: (_telecom
                    ? const ['هاتف', 'كمبيوتر', 'طابعة', 'لابتوب', 'شبكة سلكية', 'واي فاي', 'برج اتصالات', 'قمر صناعي', 'فاكس']
                    : _it
                        ? const ['برمجيات', 'بيانات', 'حسابات وصلاحيات', 'شبكة', 'أجهزة', 'حقل أو نموذج']
                        : const ['مستشعر حرارة', 'مستشعر رطوبة', 'بارومتر', 'أنيمومتر', 'مقياس مطر', 'مرسل لاسلكي', 'مودم اتصالات', 'لوحة شمسية'])
                .map((value) => DropdownMenuItem(value: value, child: Text(value)))
                .toList(),
            onChanged: null,
          ),
          const SizedBox(height: 12),
          TextField(
            decoration: const InputDecoration(
              labelText: 'وصف العطل / المشكلة',
              border: OutlineInputBorder(),
            ),
            minLines: 3,
            maxLines: 5,
            enabled: false,
          ),
          const SizedBox(height: 12),
          TextField(
            decoration: const InputDecoration(
              labelText: 'بيانات الجهاز / JSON أو الرقم التسلسلي',
              border: OutlineInputBorder(),
            ),
            minLines: 2,
            maxLines: 4,
            enabled: false,
          ),
          const SizedBox(height: 12),
          DropdownButtonFormField<String>(
            decoration: const InputDecoration(
              labelText: 'تحديث حالة البلاغ',
              border: OutlineInputBorder(),
            ),
            items: _statuses.map((value) =>
              DropdownMenuItem(value: value, child: Text(value))).toList(),
            onChanged: null,
          ),
          const SizedBox(height: 12),
          if (!_it) ...[
            const Text('نسبة تقدم الإصلاح'),
            const Slider(value: 0, onChanged: null),
            TextField(
              decoration: const InputDecoration(
                labelText: 'الفني المسؤول',
                border: OutlineInputBorder(),
              ),
              enabled: false,
            ),
            const SizedBox(height: 12),
            TextField(
              decoration: const InputDecoration(
                labelText: 'تاريخ الإصلاح المتوقع',
                border: OutlineInputBorder(),
              ),
              enabled: false,
            ),
          ],
          const SizedBox(height: 12),
          TextField(
            decoration: const InputDecoration(
              labelText: 'ملاحظات التحديث والإجراء المتخذ',
              border: OutlineInputBorder(),
            ),
            minLines: 2,
            maxLines: 4,
            enabled: false,
          ),
          const SizedBox(height: 12),
          OutlinedButton.icon(
            onPressed: null,
            icon: const Icon(Icons.attach_file),
            label: const Text('إرفاق صور أو ملفات داعمة'),
          ),
          const SizedBox(height: 12),
          SwitchListTile(
            value: false,
            onChanged: null,
            title: const Text('بلاغ عاجل / يحتاج متابعة'),
          ),
          const SizedBox(height: 12),
          FilledButton.icon(
            onPressed: null,
            icon: const Icon(Icons.save_outlined),
            label: const Text('حفظ التغييرات'),
          ),
          const SizedBox(height: 12),
          _unavailableNotice(),
        ],
      );

  Widget _unavailableNotice() => const Card(
        elevation: 0,
        child: Padding(
          padding: EdgeInsets.all(16),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(Icons.lock_outline),
              SizedBox(width: 10),
              Expanded(
                child: Text(
                  'التشغيل والبيانات غير موصولين بعد. يتطلب تفعيل القراءة والإنشاء والتكليف وتحديث الحالة والإغلاق عقد خادم موثقاً وصلاحيات مفروضة من الخادم واختبارات قبول. لا تُعرض بيانات وهمية ولا تُرسل أي تغييرات.',
                ),
              ),
            ],
          ),
        ),
      );
}

class _LegacyOperationsModuleScreen extends StatelessWidget {
  const _LegacyOperationsModuleScreen({required this.module, this.api, this.stationId});
  final _LegacyModule module;
  final MetraApiClient? api;
  final String? stationId;

  Widget _unavailable(BuildContext context, String message) => Scaffold(
    appBar: AppBar(title: Text(module.title)),
    body: Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Text(message, textAlign: TextAlign.center),
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    if (const {'it_manager', 'telecom_manager', 'workshop_manager'}
        .contains(module.workspace)) {
      return _LegacyManagerWorkspaceScreen(module: module);
    }
    if (module.workspace == 'local_records') {
      if (!(stationId?.trim().isNotEmpty ?? false)) {
        return _unavailable(context, 'اختر محطة أولاً لعرض السجلات المحلية المرتبطة بها.');
      }
      return _LocalCatalogRecordsScreen(stationId: stationId!);
    }
    if (module.workspace == 'station_directory') {
      if (api == null) return _unavailable(context, 'تعذر فتح إدارة الشبكة: لا يوجد عميل API موثوق.');
      return _LegacyNetworkManagerScreen(api: api!, stationId: stationId);
    }
    if (module.workspace == 'forecast_centre') {
      if (api == null) {
        return _unavailable(context, 'تتطلب مقارنة المحطات اتصالاً بواجهة API موثوقة؛ لم يتم تحميل بيانات تجريبية.');
      }
      return Scaffold(
        appBar: AppBar(title: Text(module.title)),
        body: ForecastCentreScreen(api: api!),
      );
    }
    if (module.workspace == 'authority_access') {
      if (api == null) {
        return _unavailable(context, 'تتطلب مراجعة وصول السلطات جلسة مصادقاً عليها وواجهة API موثوقة. لم تُمنح أي صلاحيات محلياً.');
      }
      return Scaffold(
        appBar: AppBar(title: Text(module.title)),
        body: AuthorityAccessScreen(api: api!),
      );
    }
    if (module.workspace == 'station_admin') {
      if (api == null || !(stationId?.trim().isNotEmpty ?? false)) {
        return _unavailable(context, 'تتطلب إدارة المحطة حساباً مخولاً ومحطة محددة وعميل API صالحاً.');
      }
      return Scaffold(
        appBar: AppBar(title: Text(module.title)),
        body: StationAdministrationScreen(api: api!, stationId: stationId!),
      );
    }
    if (module.reportType != null) {
      return Scaffold(
        appBar: AppBar(title: Text(module.title)),
        body: ObservationReportsScreen(initialType: module.reportType!, api: api, initialStationId: stationId),
      );
    }
    if (module.serverForm != null && api != null && (stationId?.trim().isNotEmpty ?? false)) {
      final screen = switch (module.serverForm) {
        'hourly' => HourlyObservationScreen(api: api!, stationId: stationId!),
        'daily' => DailyObservationScreen(api: api!, stationId: stationId!),
        'review' => ObservationReviewScreen(api: api!, stationId: stationId!),
        'phenomenon' => PhenomenonObservationScreen(api: api!, stationId: stationId!),
        _ => const SizedBox.shrink(),
      };
      return Scaffold(appBar: AppBar(title: Text(module.title)), body: screen);
    }
    if (module.serverForm != null && (stationId?.trim().isNotEmpty ?? false) && api == null) {
      return Scaffold(appBar: AppBar(title: Text(module.title)), body: const Center(child: Padding(padding: EdgeInsets.all(24), child: Text('تعذر فتح نموذج الإرسال: لم يتم تمرير عميل API موثوق. أُوقف الإرسال احترازياً.', textAlign: TextAlign.center))));
    }
    if (module.serverForm != null && !(stationId?.trim().isNotEmpty ?? false)) {
      return Scaffold(appBar: AppBar(title: Text(module.title)), body: const Center(child: Padding(padding: EdgeInsets.all(24), child: Text('اختر محطة من دليل المحطات أولاً لفتح نموذج الرصد.', textAlign: TextAlign.center))));
    }
    if (module.formType != null && (stationId?.trim().isNotEmpty ?? false)) {
      final type = module.formType!;
      final fields = switch (type) {
        CatalogFormType.agricultural => ObservationFieldCatalogs.agricultural,
        CatalogFormType.hourlyClimate => ObservationFieldCatalogs.hourlyclimate,
        CatalogFormType.rainfall => ObservationFieldCatalogs.rainfall,
        CatalogFormType.soil => ObservationFieldCatalogs.soil,
        CatalogFormType.faultEquipment => ObservationFieldCatalogs.faultequipment,
        CatalogFormType.faultTelecom => ObservationFieldCatalogs.faulttelecom,
        CatalogFormType.faultIt => ObservationFieldCatalogs.faultit,
      };
      return Scaffold(
        appBar: AppBar(title: Text(module.title)),
        body: CatalogObservationScreen(
          title: module.title,
          fields: fields,
          formCode: type.code,
          stationId: stationId,
          formType: type,
          repository: LocalCatalogObservationRepository(),
        ),
      );
    }
    if (module.formType != null) {
      return Scaffold(
        appBar: AppBar(title: Text(module.title)),
        body: const Center(
          child: Padding(
            padding: EdgeInsets.all(24),
            child: Text('اختر محطة من دليل المحطات أولاً لفتح نموذج الرصد. لا يمكن حفظ مسودة دون نطاق محطة وحساب صالح.', textAlign: TextAlign.center),
          ),
        ),
      );
    }
    return Directionality(
      textDirection: TextDirection.rtl,
      child: ListView(padding: const EdgeInsets.all(16), children: [
        Card(elevation: 0, child: Padding(padding: const EdgeInsets.all(16), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [Icon(module.icon, color: const Color(0xFF087CF0)), const SizedBox(width: 10), Expanded(child: Text(module.title, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold)))]),
          const SizedBox(height: 8),
          Text(module.subtitle),
        ]))),
        const SizedBox(height: 12),
        const Card(elevation: 0, child: Padding(padding: EdgeInsets.all(16), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [Icon(Icons.lock_outline), SizedBox(width: 8), Expanded(child: Text('التشغيل والبيانات غير موصولين بعد', style: TextStyle(fontWeight: FontWeight.bold)))]),
          SizedBox(height: 8),
          Text('هذه مساحة واجهة محصورة من النظام القديم. لم يُعثر بعد على عقد خادم 2027 موثق ومختبر لهذه الوظائف؛ لذلك تبقى القراءة والتعديل والتصدير معطلة حتى لا تُعرض بيانات وهمية أو تُتجاوز صلاحيات الخادم.'),
        ]))),
        const SizedBox(height: 12),
        Text('عناصر الواجهة المطلوبة', style: Theme.of(context).textTheme.titleMedium),
        const SizedBox(height: 8),
        for (final section in module.sections)
          Card(elevation: 0, child: ListTile(dense: true, leading: const Icon(Icons.view_agenda_outlined), title: Text(section), trailing: const Icon(Icons.hourglass_top, size: 18), subtitle: const Text('بانتظار عقد البيانات والصلاحيات المعتمد'))),
        const SizedBox(height: 12),
        SelectableText('مرجع المطابقة: ' + module.source, style: Theme.of(context).textTheme.bodySmall),
      ]),
    );
  }
}


/// On-device record manager. It never reads from or writes to the METRA API.
class _LocalCatalogRecordsScreen extends StatefulWidget {
  const _LocalCatalogRecordsScreen({required this.stationId});
  final String stationId;

  @override
  State<_LocalCatalogRecordsScreen> createState() =>
      _LocalCatalogRecordsScreenState();
}

class _LocalCatalogRecordsScreenState extends State<_LocalCatalogRecordsScreen> {
  final _store = LocalCatalogRecordStore.instance;
  final _search = TextEditingController();
  late Future<void> _load;
  bool _includeArchived = false;

  @override
  void initState() {
    super.initState();
    _store.addListener(_onStoreChanged);
    _load = _store.ensureLoaded().then((_) {});
  }

  @override
  void dispose() {
    _store.removeListener(_onStoreChanged);
    _search.dispose();
    super.dispose();
  }

  void _onStoreChanged() {
    if (mounted) setState(() {});
  }

  Future<void> _reload() async {
    setState(() => _load = _store.ensureLoaded().then((_) {}));
    await _load;
  }

  Future<void> _delete(LocalCatalogRecord record) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('حذف السجل المحلي؟'),
        content: const Text('سيُحذف هذا السجل من التخزين المحلي لهذا الحساب والجهاز. لا يؤثر ذلك في أي سجل خادمي.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('إلغاء')),
          FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('حذف محلياً')),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    final removed = _store.delete(record.id);
    final saved = removed && await _store.flush();
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(saved ? 'تم حذف السجل من الجهاز.' : 'تعذر تأكيد الحذف الدائم؛ تحقق من التخزين المحلي.')),
    );
  }

  Future<void> _toggleArchive(LocalCatalogRecord record) async {
    final changed = record.status == LocalCatalogRecordStatus.localArchived
        ? _store.restore(record.id)
        : _store.archive(record.id);
    final saved = changed && await _store.flush();
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(saved ? 'تم تحديث حالة السجل المحلي.' : 'تعذر تأكيد حفظ التغيير محلياً.')),
    );
  }

  Future<void> _copyBackup() async {
    final raw = _store.exportJson(
      stationId: widget.stationId,
      query: _search.text,
      includeArchived: _includeArchived,
    );
    await Clipboard.setData(ClipboardData(text: raw));
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('نُسخت نسخة JSON للسجلات المطابقة للبحث والمحطة والحساب.')),
    );
  }


  Future<void> _importBackupFromClipboard() async {
    final clipboard = await Clipboard.getData('text/plain');
    final controller = TextEditingController(text: clipboard?.text ?? '');
    final raw = await showDialog<String>(
      context: context,
      builder: (context) => Directionality(
        textDirection: TextDirection.rtl,
        child: AlertDialog(
          title: const Text('استعادة نسخة JSON محلية'),
          content: SizedBox(
            width: 520,
            child: TextField(
              controller: controller,
              minLines: 6,
              maxLines: 12,
              decoration: const InputDecoration(
                hintText: 'الصق محتوى نسخة METRA المحلية هنا',
                border: OutlineInputBorder(),
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('إلغاء'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, controller.text),
              child: const Text('فحص واستعادة السجلات الجديدة'),
            ),
          ],
        ),
      ),
    );
    controller.dispose();
    if (raw == null || !mounted) return;
    if (raw.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('لم يتم إدخال محتوى JSON.')),
      );
      return;
    }

    final result = _store.importJson(raw, stationId: widget.stationId);
    final changed = result['added']! + result['updated']! > 0;
    final saved = !changed || await _store.flush();
    if (!mounted) return;
    final message = saved
        ? 'استعادة محلية: أضيف ${result['added']}، تم تحديث ${result['updated']}، تم تجاوز ${result['skipped']}، غير صالح ${result['corrupt']}.'
        : 'قُرئت النسخة لكن تعذر تأكيد حفظها الدائم. لا تغلق التطبيق قبل التحقق من التخزين.';
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message), duration: const Duration(seconds: 6)),
    );
  }

  void _showDetails(LocalCatalogRecord record) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (context) => Directionality(
        textDirection: TextDirection.rtl,
        child: SafeArea(
          child: DraggableScrollableSheet(
            expand: false,
            initialChildSize: 0.7,
            builder: (context, controller) => ListView(
              controller: controller,
              padding: const EdgeInsets.all(20),
              children: [
                Text('تفاصيل السجل المحلي', style: Theme.of(context).textTheme.titleLarge),
                const SizedBox(height: 8),
                SelectableText('المعرّف: ${record.id}'),
                Text('النموذج: ${record.formType}'),
                Text('المحطة: ${record.stationId}'),
                Text('الحالة: ${record.status == LocalCatalogRecordStatus.localArchived ? 'مؤرشف محلياً' : 'محفوظ محلياً'}'),
                Text('آخر تحديث: ${record.updatedAt.toLocal()}'),
                const Divider(),
                for (final entry in record.values.entries)
                  ListTile(
                    dense: true,
                    title: Text(entry.key),
                    subtitle: SelectableText(entry.value?.toString() ?? '—'),
                  ),
                const SizedBox(height: 12),
                const Text('هذه البيانات محفوظة على الجهاز فقط وليست مرسلة أو معتمدة من الخادم.'),
              ],
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final rows = _store.list(
      stationId: widget.stationId,
      query: _search.text,
      includeArchived: _includeArchived,
    );
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('السجلات المحلية'),
          actions: [
            IconButton(tooltip: 'نسخ نسخة JSON', onPressed: _store.isLoaded ? _copyBackup : null, icon: const Icon(Icons.copy_all_outlined)),
            IconButton(tooltip: 'استعادة من JSON', onPressed: _store.isLoaded ? _importBackupFromClipboard : null, icon: const Icon(Icons.restore_page_outlined)),
            IconButton(tooltip: 'تحديث', onPressed: _reload, icon: const Icon(Icons.refresh)),
          ],
        ),
        body: !_store.isLoaded
            ? const Center(child: CircularProgressIndicator())
            : _store.lastPersistError != null
                ? Center(
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(Icons.lock_outline),
                          Text(_store.lastPersistError!),
                          TextButton(
                            onPressed: _reload,
                            child: const Text('إعادة المحاولة'),
                          ),
                        ],
                      ),
                    ),
                  )
                : ListView(
              padding: const EdgeInsets.all(16),
              children: [
                const Card(
                  elevation: 0,
                  child: ListTile(
                    leading: Icon(Icons.phonelink_lock_outlined),
                    title: Text('تخزين محلي خاص بالحساب والمحطة'),
                    subtitle: Text('لا يوجد مزامنة أو إرسال إلى الخادم. السجلات لا تمثل أرشيف METRA المركزي.'),
                  ),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: _search,
                  decoration: InputDecoration(
                    labelText: 'بحث في السجلات المحلية',
                    prefixIcon: const Icon(Icons.search),
                    suffixIcon: IconButton(
                      tooltip: 'مسح البحث',
                      onPressed: () { _search.clear(); setState(() {}); },
                      icon: const Icon(Icons.clear),
                    ),
                    border: const OutlineInputBorder(),
                  ),
                  onChanged: (_) => setState(() {}),
                ),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('إظهار السجلات المؤرشفة'),
                  value: _includeArchived,
                  onChanged: (value) => setState(() => _includeArchived = value),
                ),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('عدد السجلات المعروضة'),
                  trailing: Text(rows.length.toString(), style: Theme.of(context).textTheme.titleLarge),
                ),
                if (rows.isEmpty)
                  const Card(
                    elevation: 0,
                    child: Padding(
                      padding: EdgeInsets.all(20),
                      child: Text('لا توجد سجلات محلية مطابقة لهذه المحطة والحساب.'),
                    ),
                  ),
                for (final record in rows)
                  Card(
                    elevation: 0,
                    child: ListTile(
                      leading: Icon(record.status == LocalCatalogRecordStatus.localArchived ? Icons.archive_outlined : Icons.description_outlined),
                      title: Text(record.formType),
                      subtitle: Text('آخر تحديث: ${record.updatedAt.toLocal()} · ${record.status == LocalCatalogRecordStatus.localArchived ? 'مؤرشف' : 'محفوظ محلياً'}'),
                      onTap: () => _showDetails(record),
                      trailing: PopupMenuButton<String>(
                        tooltip: 'إجراءات السجل المحلي',
                        onSelected: (value) {
                          if (value == 'archive' || value == 'restore') {
                            _toggleArchive(record);
                          } else if (value == 'delete') {
                            _delete(record);
                          }
                        },
                        itemBuilder: (_) => [
                          PopupMenuItem(value: record.status == LocalCatalogRecordStatus.localArchived ? 'restore' : 'archive', child: Text(record.status == LocalCatalogRecordStatus.localArchived ? 'استعادة' : 'أرشفة محلية')),
                          const PopupMenuItem(value: 'delete', child: Text('حذف محلي')),
                        ],
                      ),
                    ),
                  ),
              ],
            );,
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/api/metra_api_client.dart';
import '../observations/daily_observation_screen.dart';
import '../observations/hourly_observation_screen.dart';
import '../observations/observation_review_screen.dart';
import '../observations/phenomenon_observation_screen.dart';
import '../reports/observation_reports_screen.dart';
import '../admin/station_administration_screen.dart';
import '../stations/station_directory_screen.dart';
import '../forecast_centres/forecast_centre_screen.dart';
import '../authorities/authority_access_screen.dart';

import '../../core/catalog/observation_field_catalogs.dart';
import '../../core/catalog_integration/catalog_form_type.dart';
import '../../core/catalog_integration/local_catalog_observation_repository.dart';
import '../../core/catalog_integration/local_catalog_record.dart';
import '../../core/catalog_integration/local_catalog_record_store.dart';
import '../observations/catalog_observation_screen.dart';

/// Legacy METRA workspaces. Data actions remain disabled until verified APIs exist.
class LegacyOperationsHubScreen extends StatelessWidget {
  const LegacyOperationsHubScreen({super.key, this.stationId, this.api});

  final String? stationId;
  final MetraApiClient? api;

  static const _modules = <_LegacyModule>[
    _LegacyModule(title: 'الرصد الساعي', subtitle: 'نموذج الرصد الساعي المعتمد وإرساله للتحقق الخادمي', icon: Icons.schedule_outlined, source: 'pages/hourly/hourly_send/hourly_reports.html', serverForm: 'hourly', sections: ['وقت الرصد UTC', 'عناصر الرصد الساعي', 'التحقق والإرسال إلى الخادم', 'المسودة وحالة الإرسال']),
    _LegacyModule(title: 'الرصد اليومي', subtitle: 'نموذج النشرة اليومية وفترات الرصد', icon: Icons.calendar_today_outlined, source: 'pages/daily/daily_send/daily.html', serverForm: 'daily', sections: ['تاريخ التقرير', 'فترة 24 ساعة أو 06/18 UTC', 'الحرارة والهطول والثلوج', 'الظواهر والإقرار', 'التحقق والإرسال إلى الخادم']),
    _LegacyModule(title: 'تسجيل ظاهرة جوية', subtitle: 'تسجيل ظاهرة جوية وإرسالها ضمن مسار الرصد المعتمد', icon: Icons.thunderstorm_outlined, source: 'Flutter observation workflow (no separate legacy HTML entry)', serverForm: 'phenomenon', sections: ['نوع الظاهرة', 'وقت ومكان الحدوث', 'الشدة والوصف', 'التحقق والإرسال إلى الخادم']),
    _LegacyModule(title: 'مراجعة الرصدات الواردة', subtitle: 'مراجعة واعتماد الرصدات المرسلة من المحطات', icon: Icons.fact_check_outlined, source: 'view-data/rec-main.html', serverForm: 'review', sections: ['قائمة الرصدات الواردة', 'تصفية حسب المحطة والفترة', 'تفاصيل الرصدة والتحقق', 'قرار المراجع وملاحظاته']),
    _LegacyModule(title: 'السجلات المحلية', subtitle: 'عرض واستعادة وأرشفة سجلات النماذج المحفوظة على هذا الجهاز', icon: Icons.inventory_2_outlined, source: 'Flutter local catalogue record store', workspace: 'local_records', sections: ['السجلات المحفوظة لهذه المحطة والحساب', 'تفاصيل السجل وقيم الحقول', 'أرشفة السجل واستعادته', 'حذف السجل المحلي', 'نسخ نسخة JSON محلية احتياطية']),
    _LegacyModule(title: 'الرصد الزراعي', subtitle: 'نموذج الرصد الزراعي المحلي وحفظ المسودة', icon: Icons.agriculture_outlined, source: 'pages/arg/send-argicultural/agricultural_reports.html', formType: CatalogFormType.agricultural, sections: ['تاريخ التقرير', 'درجات حرارة الهواء والتربة', 'الرطوبة وضغط البخار', 'سطوع الشمس والغيوم', 'الهطول والتبخر والرياح', 'الظواهر الزراعية', 'ملاحظات الراصد وإقرار المسؤولية']),
    _LegacyModule(title: 'الرصد المناخي الساعي', subtitle: 'نموذج الرصد المناخي الساعي المحلي', icon: Icons.cloud_outlined, source: 'pages/h_climate/h_climate_send/h_climate_send.html', formType: CatalogFormType.hourlyClimate, sections: ['وقت الرصد UTC', 'درجات الحرارة الجافة والرطبة', 'الرطوبة وضغط البخار ونقطة الندى', 'الرياح والغيوم', 'ملاحظات الراصد وإقرار المسؤولية']),
    _LegacyModule(title: 'رصد الأمطار', subtitle: 'نموذج قياس الهطول المحلي', icon: Icons.water_drop_outlined, source: 'pages/rain/rain_send/rainfall_reports.html', formType: CatalogFormType.rainfall, sections: ['تاريخ ووقت الرصد', 'كمية الهطول', 'عمق الثلوج', 'إقرار المسؤولية']),
    _LegacyModule(title: 'رصد التربة', subtitle: 'نموذج درجات حرارة التربة المحلي', icon: Icons.thermostat_outlined, source: 'pages/soil/soil_send/soil-send.html', formType: CatalogFormType.soil, sections: ['وقت الرصد UTC', 'حرارة التربة عند 5 سم', 'حرارة التربة عند 10 سم', 'حرارة التربة عند 20 سم', 'حرارة التربة عند 50 سم', 'ملاحظات الراصد']),
    _LegacyModule(title: 'بلاغ أعطال الأجهزة', subtitle: 'نموذج بلاغ عطل المعدات المحلي', icon: Icons.build_outlined, source: 'pages/fix/fix.html', formType: CatalogFormType.faultEquipment, sections: ['بيانات الجهاز والعطل', 'وصف المشكلة', 'ملاحظات المبلّغ']),
    _LegacyModule(title: 'بلاغ أعطال الاتصالات', subtitle: 'نموذج بلاغ الاتصالات المحلي', icon: Icons.settings_input_antenna_outlined, source: 'pages/fix/fix-tel.html', formType: CatalogFormType.faultTelecom, sections: ['نوع عطل الاتصالات', 'وصف المشكلة', 'ملاحظات المبلّغ']),
    _LegacyModule(title: 'بلاغات تقنية المعلومات', subtitle: 'نموذج البلاغ التقني المحلي', icon: Icons.computer_outlined, source: 'pages/fix/it.html', formType: CatalogFormType.faultIt, sections: ['نوع المشكلة التقنية', 'وصف المشكلة', 'ملاحظات المبلّغ']),
    _LegacyModule(title: 'لوحة المدير العام', subtitle: 'المستخدمون والمحطات والرصدات المعلقة والتنبيهات', icon: Icons.dashboard_customize_outlined, source: 'managers/manager-dashboard.html', workspace: 'station_admin', sections: ['ملخص المستخدمين والصلاحيات', 'حالة المحطات', 'الرصدات الواردة والمعلقة', 'التنبيهات والتذكيرات', 'سجل النشاط', 'طلبات التسجيل', 'إحصائيات النظام']),
    _LegacyModule(title: 'إدارة الشبكة والمحطات', subtitle: 'متابعة المحطات والرصدين والنشرات والأعطال', icon: Icons.hub_outlined, source: 'managers/manag-net.html', workspace: 'station_directory', sections: ['إحصائيات المحطات النشطة', 'إحصائيات الرصدين', 'النشرات الجوية', 'أعطال المعدات', 'أعطال الاتصالات', 'مشاكل تقنية المعلومات', 'التذكيرات', 'سجل النشاط', 'رسائل المستخدمين', 'طلبات التسجيل']),
    _LegacyModule(title: 'إدارة تقنية المعلومات', subtitle: 'تحليل البلاغات التقنية وحالات المعالجة', icon: Icons.computer_outlined, source: 'managers/it-maneger.html', workspace: 'it_manager', sections: ['إجمالي البلاغات', 'متوسط زمن الحل', 'نسبة الحل', 'عدد المبلغين', 'البلاغات حسب الحالة والأهمية', 'التوزيع الشهري', 'التوزيع حسب نوع النشرة', 'المحطات الأكثر إبلاغاً']),
    _LegacyModule(title: 'إدارة الاتصالات', subtitle: 'متابعة بلاغات الاتصالات وجودة المعالجة', icon: Icons.settings_input_antenna_outlined, source: 'managers/telecom-manager.html', workspace: 'telecom_manager', sections: ['بلاغات الاتصالات', 'حالة البلاغات', 'الأولوية ومدة المعالجة', 'توزيع البلاغات حسب المحطة', 'سجل الإجراءات']),
    _LegacyModule(title: 'إدارة الورش والصيانة', subtitle: 'متابعة أعطال الأجهزة وأعمال الصيانة', icon: Icons.build_circle_outlined, source: 'managers/workshop-manager.html', workspace: 'workshop_manager', sections: ['بلاغات أعطال المعدات', 'حالة أعمال الصيانة', 'توزيع الأعطال حسب المحطة', 'الأجهزة المتكررة الأعطال', 'سجل الصيانة']),
    _LegacyModule(title: 'تقارير الرصد الساعي', subtitle: 'البحث في النشرات الساعية المعتمدة', icon: Icons.schedule_outlined, source: 'view-data/pages/hourly_reports.html', reportType: 'الرصد الساعي', sections: ['المحطة والفترة الزمنية', 'وقت الرصد UTC', 'عناصر الرصد الساعي', 'حالة الاعتماد', 'تفاصيل السجل']),
    _LegacyModule(title: 'تقارير الرصد اليومي', subtitle: 'عرض النشرات اليومية وفتراتها', icon: Icons.calendar_month_outlined, source: 'view-data/pages/daily_reports.html', reportType: 'الرصد اليومي', sections: ['المحطة وتاريخ التقرير', 'فترة 24 ساعة أو 06/18 UTC', 'الحرارة والهطول', 'الظواهر والثلوج', 'حالة الاعتماد']),
    _LegacyModule(title: 'تقارير المناخ الساعي', subtitle: 'استعراض بيانات الرصد المناخي الساعي', icon: Icons.cloud_outlined, source: 'view-data/pages/climate_hourly_reports.html', reportType: 'المناخ الساعي', sections: ['المحطة والتاريخ والساعة UTC', 'الحرارة والرطوبة', 'ضغط البخار ونقطة الندى', 'الرياح والغيوم', 'حالة الاعتماد']),
    _LegacyModule(title: 'التقارير الزراعية', subtitle: 'عرض المؤشرات الزراعية والحرارية', icon: Icons.agriculture_outlined, source: 'view-data/pages/agricultural_reports.html', reportType: 'الرصد الزراعي', sections: ['المحطة والفترة', 'درجات حرارة الهواء والتربة', 'الرطوبة والضغط البخاري', 'سطوع الشمس والغيوم', 'الهطول والتبخر والرياح', 'الظواهر الزراعية']),
    _LegacyModule(title: 'تقارير حرارة التربة', subtitle: 'استعراض القياسات حسب أعماق التربة', icon: Icons.thermostat_outlined, source: 'view-data/pages/soil_temperature.html', reportType: 'حرارة التربة', sections: ['المحطة والتاريخ والوقت UTC', 'عمق 5 سم', 'عمق 10 سم', 'عمق 20 سم', 'عمق 50 سم']),
    _LegacyModule(title: 'تقارير الأمطار', subtitle: 'مقارنة كميات الهطول حسب المحطة والفترة', icon: Icons.water_drop_outlined, source: 'view-data/pages/rainfall_reports.html', reportType: 'الأمطار', sections: ['تاريخ الرصد', 'المحطة والمحافظة', 'كمية الهطول', 'الثلوج وقياسات الأثر', 'التصفية والترتيب']),
    _LegacyModule(title: 'تقارير الظواهر الجوية', subtitle: 'البحث في الظواهر المطرية والثلجية', icon: Icons.thunderstorm_outlined, source: 'view-data/pages/phenomena.html', reportType: 'الظواهر الجوية', sections: ['نوع الظاهرة', 'المحطة والفترة', 'الشدة ووقت الحدوث', 'تفاصيل الرصد', 'جدول التأشيرات']),
    _LegacyModule(title: 'التحليل المناخي', subtitle: 'مقارنة السلاسل المناخية بين المحطات والفترات', icon: Icons.query_stats_outlined, source: 'view-data/pages/weather_analytics.html', reportType: 'التحليل المناخي', sections: ['اختيار محطة واحدة أو عدة محطات', 'الفترة من/إلى', 'النطاق الساعي UTC', 'الحرارة ونقطة الندى', 'الرياح والنشاط الجوي', 'الضغط والسطوع الشمسي', 'الرطوبة والمقارنات الإحصائية']),
    _LegacyModule(title: 'مقارنة مراكز التنبؤ والمحطات', subtitle: 'مقارنة جغرافية موثقة لمواقع المحطات وارتفاعاتها', icon: Icons.compare_arrows_outlined, source: 'Flutter forecast-centre workspace', workspace: 'forecast_centre', sections: ['اختيار محطتين إلى أربع محطات', 'الموقع والإحداثيات ومصدرها', 'الارتفاع ودقة الإحداثيات', 'المسافة من المحطة المرجعية']),
    _LegacyModule(title: 'مراجعة وصول السلطات', subtitle: 'مراجعة عضويات السلطات ومنح الصلاحيات وفق تفويض الخادم', icon: Icons.account_balance_outlined, source: 'Approved authority access API', workspace: 'authority_access', sections: ['قائمة السلطات المصرح بها', 'طابور العضويات', 'طابور منح الصلاحيات', 'قرار مسبب يفرضه الخادم']),
  ];

  @override
  Widget build(BuildContext context) => Directionality(
    textDirection: TextDirection.rtl,
    child: ListView(padding: const EdgeInsets.all(16), children: [
      Card(elevation: 0, child: Padding(padding: const EdgeInsets.all(16), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const Row(children: [Icon(Icons.account_tree_outlined, color: Color(0xFF087CF0)), SizedBox(width: 10), Expanded(child: Text('مركز واجهات METRA القديم', style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold)))]),
        const SizedBox(height: 8),
        Text('تم حصر 27 وجهة عمل وواجهة تشغيلية في مركز METRA، مع إتاحة تسجيل الظواهر الجوية كوظيفة رصد إضافية. النماذج المحلية تعمل دون خادم، أما التقارير والإدارة فتنتظر عقوداً موثقة.'),
      ]))),
      const SizedBox(height: 12),
      for (final module in _modules)
        Card(elevation: 0, margin: const EdgeInsets.only(bottom: 10), child: ListTile(
          leading: CircleAvatar(child: Icon(module.icon)),
          title: Text(module.title, style: const TextStyle(fontWeight: FontWeight.w600)),
          subtitle: Text(module.subtitle),
          trailing: const Icon(Icons.chevron_left),
          onTap: () => Navigator.of(context).push<void>(MaterialPageRoute<void>(builder: (_) => _LegacyOperationsModuleScreen(module: module, stationId: stationId, api: api))),
        )),
    ]),
  );
}

class _LegacyModule {
  const _LegacyModule({required this.title, required this.subtitle, required this.icon, required this.source, required this.sections, this.formType, this.serverForm, this.reportType, this.workspace});
  final String title;
  final String subtitle;
  final IconData icon;
  final String source;
  final List<String> sections;
  final CatalogFormType? formType;
  final String? serverForm;
  final String? reportType;
  final String? workspace;
}



/// Network manager workspace using only the approved station-directory API.
/// Observation, ticket, and communication analytics remain visibly unavailable.
class _LegacyNetworkManagerScreen extends StatefulWidget {
  const _LegacyNetworkManagerScreen({required this.api, this.stationId});
  final MetraApiClient api;
  final String? stationId;

  @override
  State<_LegacyNetworkManagerScreen> createState() => _LegacyNetworkManagerScreenState();
}

class _LegacyNetworkManagerScreenState extends State<_LegacyNetworkManagerScreen> {
  late Future<List<StationDirectoryItem>> _stations;

  @override
  void initState() {
    super.initState();
    _stations = widget.api.getAllStationDirectory();
  }

  void _refresh() => setState(() => _stations = widget.api.getAllStationDirectory());

  Widget _metric(BuildContext context, String label, String value, IconData icon) => Card(
    elevation: 0,
    child: ListTile(
      leading: Icon(icon),
      title: Text(label),
      trailing: Text(value, style: Theme.of(context).textTheme.titleLarge),
    ),
  );

  Widget _groupMetrics(
    BuildContext context,
    String title,
    List<StationDirectoryItem> stations,
    String Function(StationDirectoryItem) keyOf,
  ) {
    final counts = <String, int>{};
    for (final station in stations) {
      final key = keyOf(station).trim().isEmpty ? 'غير محدد' : keyOf(station);
      counts.update(key, (value) => value + 1, ifAbsent: () => 1);
    }
    return Card(
      elevation: 0,
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(title, style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 8),
            for (final entry in counts.entries)
              ListTile(
                dense: true,
                title: Text(entry.key),
                trailing: Text(entry.value.toString()),
              ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => DefaultTabController(
    length: 3,
    child: Scaffold(
      appBar: AppBar(
        title: const Text('إدارة الشبكة والمحطات'),
        actions: [
          IconButton(
            tooltip: 'تحديث بيانات المحطات',
            onPressed: _refresh,
            icon: const Icon(Icons.refresh),
          ),
        ],
        bottom: const TabBar(
          isScrollable: true,
          tabs: [
            Tab(icon: Icon(Icons.dashboard_outlined), text: 'لوحة الشبكة'),
            Tab(icon: Icon(Icons.map_outlined), text: 'دليل المحطات'),
            Tab(icon: Icon(Icons.monitor_heart_outlined), text: 'الرصد والأعطال'),
          ],
        ),
      ),
      body: Directionality(
        textDirection: TextDirection.rtl,
        child: TabBarView(
          children: [
            FutureBuilder<List<StationDirectoryItem>>(
              future: _stations,
              builder: (context, snapshot) {
                if (snapshot.connectionState == ConnectionState.waiting) {
                  return const Center(child: CircularProgressIndicator());
                }
                if (snapshot.hasError) {
                  return Center(
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Text('تعذر تحميل مؤشرات دليل المحطات.'),
                          TextButton(onPressed: _refresh, child: const Text('إعادة المحاولة')),
                        ],
                      ),
                    ),
                  );
                }
                final rows = snapshot.data ?? const <StationDirectoryItem>[];
                return ListView(
                  padding: const EdgeInsets.all(16),
                  children: [
                    Text('مؤشرات دليل المحطات', style: Theme.of(context).textTheme.titleLarge),
                    const SizedBox(height: 6),
                    const Text('هذه الأرقام مستخرجة من دليل المحطات المصرح به، ولا تمثل حالة الرصد أو الأعطال.'),
                    const SizedBox(height: 12),
                    _metric(context,'إجمالي المحطات المعروضة', rows.length.toString(), Icons.location_on_outlined),
                    _metric(context,'محطات تجريبية', rows.where((row) => row.isDemo).length.toString(), Icons.science_outlined),
                    _metric(context,'محطات بإحداثيات صالحة', rows.where((row) => row.hasValidCoordinates).length.toString(), Icons.gps_fixed),
                    _groupMetrics(context, 'حسب نوع المحطة', rows, (row) => row.stationType),
                    _groupMetrics(context, 'حسب الحالة التشغيلية المسجلة', rows, (row) => row.operationalStatus),
                    _groupMetrics(context, 'حسب حالة الاعتماد', rows, (row) => row.approvalStatus),
                  ],
                );
              },
            ),
            StationDirectoryScreen(api: widget.api, selectedStationId: widget.stationId),
            ListView(
              padding: const EdgeInsets.all(16),
              children: [
                Text('متابعة الرصد والأعطال', style: Theme.of(context).textTheme.titleLarge),
                const SizedBox(height: 12),
                for (final title in [
                  'إحصائيات الرصدين والنشرات الجوية',
                  'الأرصاد المرسلة والمعتمدة حسب المحطة',
                  'بلاغات أعطال أجهزة الرصد',
                  'بلاغات أعطال الاتصالات',
                  'مشاكل تقنية المعلومات',
                  'التذكيرات ورسائل المستخدمين',
                  'سجل نشاط الشبكة',
                ])
                  Card(
                    elevation: 0,
                    child: ListTile(
                      leading: const Icon(Icons.lock_outline),
                      title: Text(title),
                      subtitle: const Text('غير متاح — لا يوجد عقد استعلام معتمد في API الحالي'),
                    ),
                  ),
                const SizedBox(height: 8),
                const Text('لن تُستبدل هذه المؤشرات ببيانات محلية أو أرقام تجريبية.'),
              ],
            ),
          ],
        ),
      ),
    ),
  );
}

/// Complete legacy manager page layout. Live rows and actions remain disabled
/// until the backend exposes approved, permission-checked incident contracts.
class _LegacyManagerWorkspaceScreen extends StatelessWidget {
  const _LegacyManagerWorkspaceScreen({required this.module});

  final _LegacyModule module;

  bool get _it => module.workspace == 'it_manager';
  bool get _telecom => module.workspace == 'telecom_manager';

  List<String> get _statuses => _it
      ? const ['قيد الانتظار', 'قيد المعالجة', 'تم الحل', 'مغلق']
      : _telecom
          ? const ['معلق', 'قيد المراجعة', 'تم الإصلاح', 'ملغي']
          : const ['قيد المعالجة', 'في انتظار المراجعة', 'قيد التنفيذ', 'تم الإصلاح', 'ملغي'];

  List<String> get _priorities => _it
      ? const ['منخفضة', 'متوسطة', 'عالية', 'حرجة']
      : const ['غير عاجل', 'عاجل'];

  @override
  Widget build(BuildContext context) {
    final title = module.title;
    return DefaultTabController(
      length: 3,
      child: Scaffold(
        appBar: AppBar(
          title: Text(title),
          bottom: const TabBar(
            isScrollable: true,
            tabs: [
              Tab(icon: Icon(Icons.dashboard_outlined), text: 'المؤشرات'),
              Tab(icon: Icon(Icons.list_alt), text: 'قائمة البلاغات'),
              Tab(icon: Icon(Icons.edit_note), text: 'إدارة البلاغ'),
            ],
          ),
        ),
        body: Directionality(
          textDirection: TextDirection.rtl,
          child: TabBarView(
            children: [
              _overview(context),
              _queue(context),
              _editor(context),
            ],
          ),
        ),
      ),
    );
  }

  Widget _overview(BuildContext context) => ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Card(
            elevation: 0,
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(module.subtitle,
                      style: Theme.of(context).textTheme.titleMedium),
                  const SizedBox(height: 8),
                  const Text('المؤشرات الحية غير متاحة قبل ربط مصدر البلاغات المعتمد.'),
                  const SizedBox(height: 12),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final period in ['اليوم', 'هذا الأسبوع', 'هذا الشهر', 'هذه السنة', 'الكل'])
                        Chip(label: Text(period)),
                    ],
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
          GridView.count(
            crossAxisCount: MediaQuery.sizeOf(context).width > 700 ? 3 : 2,
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            childAspectRatio: 1.8,
            children: [
              _metric(context, 'إجمالي البلاغات', '—', Icons.assignment_outlined),
              _metric(context, 'قيد المعالجة', '—', Icons.pending_actions_outlined),
              _metric(context, _it ? 'متوسط زمن الحل' : 'تم الإصلاح', '—', Icons.timer_outlined),
              _metric(context, _it ? 'نسبة الحل' : 'عاجل', '—', Icons.task_alt_outlined),
              _metric(context, 'عدد المبلغين', '—', Icons.people_outline),
              _metric(context, 'المحطات المتأثرة', '—', Icons.location_on_outlined),
            ],
          ),
          const SizedBox(height: 12),
          _unavailableNotice(),
          const SizedBox(height: 12),
          for (final section in module.sections.where((section) =>
              !{
                'إجمالي البلاغات',
                'قيد المعالجة',
                'متوسط زمن الحل',
                'نسبة الحل',
                'عدد المبلغين',
                'المحطات المتأثرة',
                'تم الإصلاح',
                'عاجل',
              }.contains(section)))
            ListTile(
              leading: const Icon(Icons.analytics_outlined),
              title: Text(section),
              subtitle: const Text('تظهر بعد توفر بيانات البلاغات المصرح بها'),
            ),
        ],
      );

  Widget _metric(BuildContext context, String label, String value, IconData icon) => Card(
        elevation: 0,
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon),
              const Spacer(),
              Text(value, style: Theme.of(context).textTheme.headlineSmall),
              Text(label, maxLines: 2, overflow: TextOverflow.ellipsis),
            ],
          ),
        ),
      );

  Widget _queue(BuildContext context) => ListView(
        padding: const EdgeInsets.all(16),
        children: [
          TextField(
            decoration: InputDecoration(
              labelText: _it ? 'البحث في البلاغات التقنية' : 'البحث في البلاغات',
              prefixIcon: const Icon(Icons.search),
              border: const OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 12),
          DropdownButtonFormField<String>(
            decoration: const InputDecoration(
              labelText: 'حالة البلاغ',
              border: OutlineInputBorder(),
            ),
            items: _statuses.map((value) =>
              DropdownMenuItem(value: value, child: Text(value))).toList(),
            onChanged: null,
          ),
          const SizedBox(height: 12),
          DropdownButtonFormField<String>(
            decoration: const InputDecoration(
              labelText: 'الأهمية / الشدة',
              border: OutlineInputBorder(),
            ),
            items: _priorities.map((value) =>
              DropdownMenuItem(value: value, child: Text(value))).toList(),
            onChanged: null,
          ),
          const SizedBox(height: 12),
          TextField(
            decoration: const InputDecoration(
              labelText: 'المحطة',
              prefixIcon: Icon(Icons.location_on_outlined),
              border: OutlineInputBorder(),
            ),
            enabled: false,
          ),
          const SizedBox(height: 12),
          DropdownButtonFormField<String>(
            decoration: const InputDecoration(
              labelText: 'الفترة الزمنية',
              border: OutlineInputBorder(),
            ),
            items: const ['اليوم', 'آخر أسبوع', 'آخر شهر', 'آخر 3 أشهر', 'الكل']
                .map((value) => DropdownMenuItem(value: value, child: Text(value)))
                .toList(),
            onChanged: null,
          ),
          const SizedBox(height: 16),
          const Card(
            elevation: 0,
            child: Padding(
              padding: EdgeInsets.all(20),
              child: Column(
                children: [
                  Icon(Icons.cloud_off_outlined, size: 36),
                  SizedBox(height: 8),
                  Text('قائمة البلاغات غير متاحة'),
                  SizedBox(height: 6),
                  Text(
                    'لا يوجد عقد API معتمد لقراءة بلاغات الأعطال أو تصفيتها. لن نعرض سجلات محلية أو أرقاماً تجريبية على أنها بلاغات مركزية.',
                    textAlign: TextAlign.center,
                  ),
                ],
              ),
            ),
          ),
          Wrap(
            spacing: 8,
            children: [
              OutlinedButton.icon(
                onPressed: null,
                icon: const Icon(Icons.refresh),
                label: const Text('تحديث'),
              ),
              OutlinedButton.icon(
                onPressed: null,
                icon: const Icon(Icons.table_view_outlined),
                label: const Text('Excel'),
              ),
              OutlinedButton.icon(
                onPressed: null,
                icon: const Icon(Icons.picture_as_pdf_outlined),
                label: const Text('PDF'),
              ),
              OutlinedButton.icon(
                onPressed: null,
                icon: const Icon(Icons.print_outlined),
                label: const Text('طباعة'),
              ),
            ],
          ),
        ],
      );

  Widget _editor(BuildContext context) => ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Text('تسجيل / تحديث بلاغ', style: Theme.of(context).textTheme.titleLarge),
          const SizedBox(height: 12),
          DropdownButtonFormField<String>(
            decoration: const InputDecoration(
              labelText: 'نوع الجهاز أو المشكلة',
              border: OutlineInputBorder(),
            ),
            items: (_telecom
                    ? const ['هاتف', 'كمبيوتر', 'طابعة', 'لابتوب', 'شبكة سلكية', 'واي فاي', 'برج اتصالات', 'قمر صناعي', 'فاكس']
                    : _it
                        ? const ['برمجيات', 'بيانات', 'حسابات وصلاحيات', 'شبكة', 'أجهزة', 'حقل أو نموذج']
                        : const ['مستشعر حرارة', 'مستشعر رطوبة', 'بارومتر', 'أنيمومتر', 'مقياس مطر', 'مرسل لاسلكي', 'مودم اتصالات', 'لوحة شمسية'])
                .map((value) => DropdownMenuItem(value: value, child: Text(value)))
                .toList(),
            onChanged: null,
          ),
          const SizedBox(height: 12),
          TextField(
            decoration: const InputDecoration(
              labelText: 'وصف العطل / المشكلة',
              border: OutlineInputBorder(),
            ),
            minLines: 3,
            maxLines: 5,
            enabled: false,
          ),
          const SizedBox(height: 12),
          TextField(
            decoration: const InputDecoration(
              labelText: 'بيانات الجهاز / JSON أو الرقم التسلسلي',
              border: OutlineInputBorder(),
            ),
            minLines: 2,
            maxLines: 4,
            enabled: false,
          ),
          const SizedBox(height: 12),
          DropdownButtonFormField<String>(
            decoration: const InputDecoration(
              labelText: 'تحديث حالة البلاغ',
              border: OutlineInputBorder(),
            ),
            items: _statuses.map((value) =>
              DropdownMenuItem(value: value, child: Text(value))).toList(),
            onChanged: null,
          ),
          const SizedBox(height: 12),
          if (!_it) ...[
            const Text('نسبة تقدم الإصلاح'),
            const Slider(value: 0, onChanged: null),
            TextField(
              decoration: const InputDecoration(
                labelText: 'الفني المسؤول',
                border: OutlineInputBorder(),
              ),
              enabled: false,
            ),
            const SizedBox(height: 12),
            TextField(
              decoration: const InputDecoration(
                labelText: 'تاريخ الإصلاح المتوقع',
                border: OutlineInputBorder(),
              ),
              enabled: false,
            ),
          ],
          const SizedBox(height: 12),
          TextField(
            decoration: const InputDecoration(
              labelText: 'ملاحظات التحديث والإجراء المتخذ',
              border: OutlineInputBorder(),
            ),
            minLines: 2,
            maxLines: 4,
            enabled: false,
          ),
          const SizedBox(height: 12),
          OutlinedButton.icon(
            onPressed: null,
            icon: const Icon(Icons.attach_file),
            label: const Text('إرفاق صور أو ملفات داعمة'),
          ),
          const SizedBox(height: 12),
          SwitchListTile(
            value: false,
            onChanged: null,
            title: const Text('بلاغ عاجل / يحتاج متابعة'),
          ),
          const SizedBox(height: 12),
          FilledButton.icon(
            onPressed: null,
            icon: const Icon(Icons.save_outlined),
            label: const Text('حفظ التغييرات'),
          ),
          const SizedBox(height: 12),
          _unavailableNotice(),
        ],
      );

  Widget _unavailableNotice() => const Card(
        elevation: 0,
        child: Padding(
          padding: EdgeInsets.all(16),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(Icons.lock_outline),
              SizedBox(width: 10),
              Expanded(
                child: Text(
                  'التشغيل والبيانات غير موصولين بعد. يتطلب تفعيل القراءة والإنشاء والتكليف وتحديث الحالة والإغلاق عقد خادم موثقاً وصلاحيات مفروضة من الخادم واختبارات قبول. لا تُعرض بيانات وهمية ولا تُرسل أي تغييرات.',
                ),
              ),
            ],
          ),
        ),
      );
}

class _LegacyOperationsModuleScreen extends StatelessWidget {
  const _LegacyOperationsModuleScreen({required this.module, this.api, this.stationId});
  final _LegacyModule module;
  final MetraApiClient? api;
  final String? stationId;

  Widget _unavailable(BuildContext context, String message) => Scaffold(
    appBar: AppBar(title: Text(module.title)),
    body: Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Text(message, textAlign: TextAlign.center),
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    if (const {'it_manager', 'telecom_manager', 'workshop_manager'}
        .contains(module.workspace)) {
      return _LegacyManagerWorkspaceScreen(module: module);
    }
    if (module.workspace == 'local_records') {
      if (!(stationId?.trim().isNotEmpty ?? false)) {
        return _unavailable(context, 'اختر محطة أولاً لعرض السجلات المحلية المرتبطة بها.');
      }
      return _LocalCatalogRecordsScreen(stationId: stationId!);
    }
    if (module.workspace == 'station_directory') {
      if (api == null) return _unavailable(context, 'تعذر فتح إدارة الشبكة: لا يوجد عميل API موثوق.');
      return _LegacyNetworkManagerScreen(api: api!, stationId: stationId);
    }
    if (module.workspace == 'forecast_centre') {
      if (api == null) {
        return _unavailable(context, 'تتطلب مقارنة المحطات اتصالاً بواجهة API موثوقة؛ لم يتم تحميل بيانات تجريبية.');
      }
      return Scaffold(
        appBar: AppBar(title: Text(module.title)),
        body: ForecastCentreScreen(api: api!),
      );
    }
    if (module.workspace == 'authority_access') {
      if (api == null) {
        return _unavailable(context, 'تتطلب مراجعة وصول السلطات جلسة مصادقاً عليها وواجهة API موثوقة. لم تُمنح أي صلاحيات محلياً.');
      }
      return Scaffold(
        appBar: AppBar(title: Text(module.title)),
        body: AuthorityAccessScreen(api: api!),
      );
    }
    if (module.workspace == 'station_admin') {
      if (api == null || !(stationId?.trim().isNotEmpty ?? false)) {
        return _unavailable(context, 'تتطلب إدارة المحطة حساباً مخولاً ومحطة محددة وعميل API صالحاً.');
      }
      return Scaffold(
        appBar: AppBar(title: Text(module.title)),
        body: StationAdministrationScreen(api: api!, stationId: stationId!),
      );
    }
    if (module.reportType != null) {
      return Scaffold(
        appBar: AppBar(title: Text(module.title)),
        body: ObservationReportsScreen(initialType: module.reportType!, api: api, initialStationId: stationId),
      );
    }
    if (module.serverForm != null && api != null && (stationId?.trim().isNotEmpty ?? false)) {
      final screen = switch (module.serverForm) {
        'hourly' => HourlyObservationScreen(api: api!, stationId: stationId!),
        'daily' => DailyObservationScreen(api: api!, stationId: stationId!),
        'review' => ObservationReviewScreen(api: api!, stationId: stationId!),
        'phenomenon' => PhenomenonObservationScreen(api: api!, stationId: stationId!),
        _ => const SizedBox.shrink(),
      };
      return Scaffold(appBar: AppBar(title: Text(module.title)), body: screen);
    }
    if (module.serverForm != null && (stationId?.trim().isNotEmpty ?? false) && api == null) {
      return Scaffold(appBar: AppBar(title: Text(module.title)), body: const Center(child: Padding(padding: EdgeInsets.all(24), child: Text('تعذر فتح نموذج الإرسال: لم يتم تمرير عميل API موثوق. أُوقف الإرسال احترازياً.', textAlign: TextAlign.center))));
    }
    if (module.serverForm != null && !(stationId?.trim().isNotEmpty ?? false)) {
      return Scaffold(appBar: AppBar(title: Text(module.title)), body: const Center(child: Padding(padding: EdgeInsets.all(24), child: Text('اختر محطة من دليل المحطات أولاً لفتح نموذج الرصد.', textAlign: TextAlign.center))));
    }
    if (module.formType != null && (stationId?.trim().isNotEmpty ?? false)) {
      final type = module.formType!;
      final fields = switch (type) {
        CatalogFormType.agricultural => ObservationFieldCatalogs.agricultural,
        CatalogFormType.hourlyClimate => ObservationFieldCatalogs.hourlyclimate,
        CatalogFormType.rainfall => ObservationFieldCatalogs.rainfall,
        CatalogFormType.soil => ObservationFieldCatalogs.soil,
        CatalogFormType.faultEquipment => ObservationFieldCatalogs.faultequipment,
        CatalogFormType.faultTelecom => ObservationFieldCatalogs.faulttelecom,
        CatalogFormType.faultIt => ObservationFieldCatalogs.faultit,
      };
      return Scaffold(
        appBar: AppBar(title: Text(module.title)),
        body: CatalogObservationScreen(
          title: module.title,
          fields: fields,
          formCode: type.code,
          stationId: stationId,
          formType: type,
          repository: LocalCatalogObservationRepository(),
        ),
      );
    }
    if (module.formType != null) {
      return Scaffold(
        appBar: AppBar(title: Text(module.title)),
        body: const Center(
          child: Padding(
            padding: EdgeInsets.all(24),
            child: Text('اختر محطة من دليل المحطات أولاً لفتح نموذج الرصد. لا يمكن حفظ مسودة دون نطاق محطة وحساب صالح.', textAlign: TextAlign.center),
          ),
        ),
      );
    }
    return Directionality(
      textDirection: TextDirection.rtl,
      child: ListView(padding: const EdgeInsets.all(16), children: [
        Card(elevation: 0, child: Padding(padding: const EdgeInsets.all(16), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [Icon(module.icon, color: const Color(0xFF087CF0)), const SizedBox(width: 10), Expanded(child: Text(module.title, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold)))]),
          const SizedBox(height: 8),
          Text(module.subtitle),
        ]))),
        const SizedBox(height: 12),
        const Card(elevation: 0, child: Padding(padding: EdgeInsets.all(16), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [Icon(Icons.lock_outline), SizedBox(width: 8), Expanded(child: Text('التشغيل والبيانات غير موصولين بعد', style: TextStyle(fontWeight: FontWeight.bold)))]),
          SizedBox(height: 8),
          Text('هذه مساحة واجهة محصورة من النظام القديم. لم يُعثر بعد على عقد خادم 2027 موثق ومختبر لهذه الوظائف؛ لذلك تبقى القراءة والتعديل والتصدير معطلة حتى لا تُعرض بيانات وهمية أو تُتجاوز صلاحيات الخادم.'),
        ]))),
        const SizedBox(height: 12),
        Text('عناصر الواجهة المطلوبة', style: Theme.of(context).textTheme.titleMedium),
        const SizedBox(height: 8),
        for (final section in module.sections)
          Card(elevation: 0, child: ListTile(dense: true, leading: const Icon(Icons.view_agenda_outlined), title: Text(section), trailing: const Icon(Icons.hourglass_top, size: 18), subtitle: const Text('بانتظار عقد البيانات والصلاحيات المعتمد'))),
        const SizedBox(height: 12),
        SelectableText('مرجع المطابقة: ' + module.source, style: Theme.of(context).textTheme.bodySmall),
      ]),
    );
  }
}


/// On-device record manager. It never reads from or writes to the METRA API.
class _LocalCatalogRecordsScreen extends StatefulWidget {
  const _LocalCatalogRecordsScreen({required this.stationId});
  final String stationId;

  @override
  State<_LocalCatalogRecordsScreen> createState() =>
      _LocalCatalogRecordsScreenState();
}

class _LocalCatalogRecordsScreenState extends State<_LocalCatalogRecordsScreen> {
  final _store = LocalCatalogRecordStore.instance;
  final _search = TextEditingController();
  late Future<void> _load;
  bool _includeArchived = false;

  @override
  void initState() {
    super.initState();
    _store.addListener(_onStoreChanged);
    _load = _store.ensureLoaded().then((_) {});
  }

  @override
  void dispose() {
    _store.removeListener(_onStoreChanged);
    _search.dispose();
    super.dispose();
  }

  void _onStoreChanged() {
    if (mounted) setState(() {});
  }

  Future<void> _reload() async {
    setState(() => _load = _store.ensureLoaded().then((_) {}));
    await _load;
  }

  Future<void> _delete(LocalCatalogRecord record) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('حذف السجل المحلي؟'),
        content: const Text('سيُحذف هذا السجل من التخزين المحلي لهذا الحساب والجهاز. لا يؤثر ذلك في أي سجل خادمي.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('إلغاء')),
          FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('حذف محلياً')),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    final removed = _store.delete(record.id);
    final saved = removed && await _store.flush();
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(saved ? 'تم حذف السجل من الجهاز.' : 'تعذر تأكيد الحذف الدائم؛ تحقق من التخزين المحلي.')),
    );
  }

  Future<void> _toggleArchive(LocalCatalogRecord record) async {
    final changed = record.status == LocalCatalogRecordStatus.localArchived
        ? _store.restore(record.id)
        : _store.archive(record.id);
    final saved = changed && await _store.flush();
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(saved ? 'تم تحديث حالة السجل المحلي.' : 'تعذر تأكيد حفظ التغيير محلياً.')),
    );
  }

  Future<void> _copyBackup() async {
    final raw = _store.exportJson(
      stationId: widget.stationId,
      query: _search.text,
      includeArchived: _includeArchived,
    );
    await Clipboard.setData(ClipboardData(text: raw));
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('نُسخت نسخة JSON للسجلات المطابقة للبحث والمحطة والحساب.')),
    );
  }


  Future<void> _importBackupFromClipboard() async {
    final clipboard = await Clipboard.getData('text/plain');
    final controller = TextEditingController(text: clipboard?.text ?? '');
    final raw = await showDialog<String>(
      context: context,
      builder: (context) => Directionality(
        textDirection: TextDirection.rtl,
        child: AlertDialog(
          title: const Text('استعادة نسخة JSON محلية'),
          content: SizedBox(
            width: 520,
            child: TextField(
              controller: controller,
              minLines: 6,
              maxLines: 12,
              decoration: const InputDecoration(
                hintText: 'الصق محتوى نسخة METRA المحلية هنا',
                border: OutlineInputBorder(),
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('إلغاء'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, controller.text),
              child: const Text('فحص واستعادة السجلات الجديدة'),
            ),
          ],
        ),
      ),
    );
    controller.dispose();
    if (raw == null || !mounted) return;
    if (raw.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('لم يتم إدخال محتوى JSON.')),
      );
      return;
    }

    final result = _store.importJson(raw, stationId: widget.stationId);
    final changed = result['added']! + result['updated']! > 0;
    final saved = !changed || await _store.flush();
    if (!mounted) return;
    final message = saved
        ? 'استعادة محلية: أضيف ${result['added']}، تم تحديث ${result['updated']}، تم تجاوز ${result['skipped']}، غير صالح ${result['corrupt']}.'
        : 'قُرئت النسخة لكن تعذر تأكيد حفظها الدائم. لا تغلق التطبيق قبل التحقق من التخزين.';
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message), duration: const Duration(seconds: 6)),
    );
  }

  void _showDetails(LocalCatalogRecord record) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (context) => Directionality(
        textDirection: TextDirection.rtl,
        child: SafeArea(
          child: DraggableScrollableSheet(
            expand: false,
            initialChildSize: 0.7,
            builder: (context, controller) => ListView(
              controller: controller,
              padding: const EdgeInsets.all(20),
              children: [
                Text('تفاصيل السجل المحلي', style: Theme.of(context).textTheme.titleLarge),
                const SizedBox(height: 8),
                SelectableText('المعرّف: ${record.id}'),
                Text('النموذج: ${record.formType}'),
                Text('المحطة: ${record.stationId}'),
                Text('الحالة: ${record.status == LocalCatalogRecordStatus.localArchived ? 'مؤرشف محلياً' : 'محفوظ محلياً'}'),
                Text('آخر تحديث: ${record.updatedAt.toLocal()}'),
                const Divider(),
                for (final entry in record.values.entries)
                  ListTile(
                    dense: true,
                    title: Text(entry.key),
                    subtitle: SelectableText(entry.value?.toString() ?? '—'),
                  ),
                const SizedBox(height: 12),
                const Text('هذه البيانات محفوظة على الجهاز فقط وليست مرسلة أو معتمدة من الخادم.'),
              ],
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final rows = _store.list(
      stationId: widget.stationId,
      query: _search.text,
      includeArchived: _includeArchived,
    );
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('السجلات المحلية'),
          actions: [
            IconButton(tooltip: 'نسخ نسخة JSON', onPressed: _store.isLoaded ? _copyBackup : null, icon: const Icon(Icons.copy_all_outlined)),
            IconButton(tooltip: 'استعادة من JSON', onPressed: _store.isLoaded ? _importBackupFromClipboard : null, icon: const Icon(Icons.restore_page_outlined)),
            IconButton(tooltip: 'تحديث', onPressed: _reload, icon: const Icon(Icons.refresh)),
          ],
        ),
        body: FutureBuilder<void>(
          future: _load,
          builder: (context, snapshot) {
            if (snapshot.connectionState == ConnectionState.waiting) {
              return const Center(child: CircularProgressIndicator());
            }
            if (snapshot.hasError || _store.lastPersistError != null) {
              return Center(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(Icons.lock_outline),
                      Text(_store.lastPersistError ?? 'تعذر تحميل السجلات المحلية بأمان.'),
                      TextButton(onPressed: _reload, child: const Text('إعادة المحاولة')),
                    ],
                  ),
                ),
              );
            }
            return ListView(
              padding: const EdgeInsets.all(16),
              children: [
                const Card(
                  elevation: 0,
                  child: ListTile(
                    leading: Icon(Icons.phonelink_lock_outlined),
                    title: Text('تخزين محلي خاص بالحساب والمحطة'),
                    subtitle: Text('لا يوجد مزامنة أو إرسال إلى الخادم. السجلات لا تمثل أرشيف METRA المركزي.'),
                  ),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: _search,
                  decoration: InputDecoration(
                    labelText: 'بحث في السجلات المحلية',
                    prefixIcon: const Icon(Icons.search),
                    suffixIcon: IconButton(
                      tooltip: 'مسح البحث',
                      onPressed: () { _search.clear(); setState(() {}); },
                      icon: const Icon(Icons.clear),
                    ),
                    border: const OutlineInputBorder(),
                  ),
                  onChanged: (_) => setState(() {}),
                ),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('إظهار السجلات المؤرشفة'),
                  value: _includeArchived,
                  onChanged: (value) => setState(() => _includeArchived = value),
                ),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('عدد السجلات المعروضة'),
                  trailing: Text(rows.length.toString(), style: Theme.of(context).textTheme.titleLarge),
                ),
                if (rows.isEmpty)
                  const Card(
                    elevation: 0,
                    child: Padding(
                      padding: EdgeInsets.all(20),
                      child: Text('لا توجد سجلات محلية مطابقة لهذه المحطة والحساب.'),
                    ),
                  ),
                for (final record in rows)
                  Card(
                    elevation: 0,
                    child: ListTile(
                      leading: Icon(record.status == LocalCatalogRecordStatus.localArchived ? Icons.archive_outlined : Icons.description_outlined),
                      title: Text(record.formType),
                      subtitle: Text('آخر تحديث: ${record.updatedAt.toLocal()} · ${record.status == LocalCatalogRecordStatus.localArchived ? 'مؤرشف' : 'محفوظ محلياً'}'),
                      onTap: () => _showDetails(record),
                      trailing: PopupMenuButton<String>(
                        tooltip: 'إجراءات السجل المحلي',
                        onSelected: (value) {
                          if (value == 'archive' || value == 'restore') {
                            _toggleArchive(record);
                          } else if (value == 'delete') {
                            _delete(record);
                          }
                        },
                        itemBuilder: (_) => [
                          PopupMenuItem(value: record.status == LocalCatalogRecordStatus.localArchived ? 'restore' : 'archive', child: Text(record.status == LocalCatalogRecordStatus.localArchived ? 'استعادة' : 'أرشفة محلية')),
                          const PopupMenuItem(value: 'delete', child: Text('حذف محلي')),
                        ],
                      ),
                    ),
                  ),
              ],
            );
          },
        ),
      ),
    );
  }
}
