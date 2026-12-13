import 'package:flutter/material.dart';
import '../../core/api/metra_api_client.dart';
import '../observations/observation_review_screen.dart';
import '../observations/hourly_observation_screen.dart';
import '../observations/daily_observation_screen.dart';
import '../observations/phenomenon_observation_screen.dart';
import '../observations/catalog_observation_screen.dart';
import '../observations/local_catalog_records_screen.dart';
import '../../core/catalog/observation_field_catalogs.dart';
import '../../core/catalog_integration/catalog_form_type.dart';
import '../../core/catalog_integration/local_catalog_observation_repository.dart';
import '../../core/widgets/metra_observation_form.dart';
import '../../core/drafts/observation_draft_store.dart';
import '../../core/catalog_integration/local_catalog_record_store.dart';
import '../../core/notifications/local_notification_store.dart';
import '../../core/preferences/notification_preferences_store.dart';
import '../notifications/notifications_center_screen.dart';
import '../admin/station_administration_screen.dart';
import '../account/account_hub_screen.dart';
import '../climatol/climatol_workspace_screen.dart';
import '../settings/system_settings_screen.dart';
import '../stations/station_directory_screen.dart';
import '../reports/observation_reports_screen.dart';
import '../legacy/legacy_operations_hub_screen.dart';
import '../../core/widgets/metra_adaptive_navigation.dart';

const _navy = Color(0xFF061B4A);
const _blue = Color(0xFF087CF0);

class MetraHome extends StatefulWidget {
  const MetraHome({
    super.key,
    required this.api,
    this.onSignOut,
    this.userEmail,
    this.userId,
    this.localAuthMode = false,
  });
  final MetraApiClient api;
  final Future<void> Function()? onSignOut;
  final String? userEmail;
  final String? userId;
  final bool localAuthMode;
  @override
  State<MetraHome> createState() => _MetraHomeState();
}
class _MetraHomeState extends State<MetraHome> {
  int _index = 0;
  int _apiGeneration = 0;
  String? _selectedStationId;

  @override
  void initState() {
    super.initState();
    _applyAccountScope(widget.userId);
  }

  @override
  void dispose() {
    // A signed-out tree must not leave the previous user's local data scope
    // active while the login screen is displayed.
    _applyAccountScope(null);
    super.dispose();
  }

  @override
  void didUpdateWidget(covariant MetraHome oldWidget) {
    super.didUpdateWidget(oldWidget);
    final accountChanged = oldWidget.userId != widget.userId;
    final apiChanged = oldWidget.api != widget.api;
    if (accountChanged) {
      _applyAccountScope(widget.userId);
    }
    if (accountChanged || apiChanged) {
      // A station selection and any open observation workflow belong to the
      // authenticated API context that loaded them. Never carry them into a
      // replacement account or API session.
      _selectedStationId = null;
      _index = 0;
    }
    if (apiChanged) {
      // Force API-backed observation forms to dispose their pending futures
      // and controllers rather than retaining a prior client's state.
      _apiGeneration++;
    }
  }

  void _applyAccountScope(String? userId) {
    // Preserve the auth provider's exact subject. Never trim a malformed ID
    // into a different local-data ownership scope.
    final scopedAccount = userId == null ||
            userId.isEmpty ||
            userId != userId.trim()
        ? null
        : userId;
    ObservationDraftStore.instance.setActiveAccountKey(scopedAccount);
    LocalCatalogRecordStore.instance.setActiveAccountKey(scopedAccount);
    LocalNotificationStore.instance.setActiveAccountKey(scopedAccount);
    NotificationPreferencesStore.instance.reset();
  }
  @override
  Widget build(BuildContext context) {
    final pages = [
      _HomeOverview(
        onOpenStations: () => setState(() => _index = 1),
        onOpenDestination: (index) => setState(() => _index = index),
        onOpenAllModules: () => Navigator.of(context).push<void>(
          MaterialPageRoute(
            builder: (_) => Scaffold(
              appBar: AppBar(title: const Text('جميع واجهات ووحدات METRA')),
              body: LegacyOperationsHubScreen(
                api: widget.api,
                stationId: _selectedStationId,
                onStationSelected: (id) =>
                    setState(() => _selectedStationId = id),
              ),
            ),
          ),
        ),
      ),
      StationDirectoryScreen(
        key: ValueKey('station-directory:${widget.userId ?? "signed-out"}'),
        api: widget.api,
        selectedStationId: _selectedStationId,
        onStationSelected: (id) => setState(() => _selectedStationId = id),
      ),
      _selectedStationId == null
        ? const _InformationPage(
            icon: Icons.fact_check_outlined,
            title: 'الرصد',
            message: 'اختر محطة أولاً من دليل المحطات لفتح نماذج الرصد والسجلات المحلية ومراجعة الرصدات المعتمدة.',
          )
        : _ObservationWorkspace(
            key: ValueKey('observation:${widget.userId ?? "signed-out"}:$_selectedStationId:$_apiGeneration'),
            api: widget.api,
            stationId: _selectedStationId!,
            accountKey: widget.userId,
          ),
      NotificationsCenterScreen(
        key: ValueKey('notifications:${widget.userId ?? "signed-out"}'),
      ),
      ObservationReportsScreen(
        key: ValueKey('reports:${widget.userId ?? "signed-out"}'),
        api: widget.api,
        initialStationId: _selectedStationId,
      ),
      _selectedStationId == null
          ? const _InformationPage(
              icon: Icons.admin_panel_settings_outlined,
              title: 'إدارة المحطة',
              message: 'اختر محطة من دليل المحطات أولاً لعرض أدوات الإدارة. يحدد الخادم الصلاحيات المتاحة لحسابك.',
            )
          : StationAdministrationScreen(
              key: ValueKey('station-admin:${widget.userId ?? "signed-out"}:$_selectedStationId'),
              api: widget.api,
              stationId: _selectedStationId!,
            ),
      SystemSettingsScreen(
        key: ValueKey('settings:${widget.userId ?? "signed-out"}'),
        userEmail: widget.userEmail,
        onSignOut: widget.onSignOut,
        api: widget.api,
        localAuthMode: widget.localAuthMode,
      ),
    ];
    return Directionality(textDirection: TextDirection.rtl, child: Scaffold(
      appBar: AppBar(backgroundColor: _navy, foregroundColor: Colors.white,
        title: const Text('METRA 2027'),
        actions: [
          IconButton(
            tooltip: 'واجهات الإدارة والتقارير القديمة',
            onPressed: () => Navigator.of(context).push<void>(
              MaterialPageRoute(
                builder: (_) => Scaffold(
                  appBar: AppBar(title: const Text('مركز العمليات والتقارير')),
                  body: LegacyOperationsHubScreen(
                    api: widget.api,
                    stationId: _selectedStationId,
                    onStationSelected: (id) =>
                        setState(() => _selectedStationId = id),
                  ),
                ),
              ),
            ),
            icon: const Icon(Icons.account_tree_outlined),
          ),
          IconButton(
            tooltip: 'الحساب الشخصي',
            onPressed: () => Navigator.of(context).push<void>(
              MaterialPageRoute(
                builder: (_) => Scaffold(
                  appBar: AppBar(title: const Text('الحساب الشخصي')),
                  body: AccountHubScreen(
                    userEmail: widget.userEmail,
                    api: widget.api,
                    localAuthMode: widget.localAuthMode,
                    onOpenNotifications: () {
                      Navigator.of(context).pop();
                      setState(() => _index = 3);
                    },
                  ),
                ),
              ),
            ),
            icon: const Icon(Icons.account_circle_outlined),
          ),
          Padding(padding: const EdgeInsetsDirectional.only(end: 16),
            child: Center(child: Text('منصة الأرصاد', style: TextStyle(color: Colors.white.withValues(alpha: .78), fontSize: 12)))),
        ]),
      body: MetraAdaptiveNavigation(
        selectedIndex: _index,
        onDestinationSelected: (value) => setState(() => _index = value),
        child: IndexedStack(index: _index, children: pages),
        destinations: const [
          NavigationDestination(icon: Icon(Icons.home_outlined), selectedIcon: Icon(Icons.home), label: 'الرئيسية'),
          NavigationDestination(icon: Icon(Icons.map_outlined), selectedIcon: Icon(Icons.map), label: 'المحطات'),
          NavigationDestination(icon: Icon(Icons.fact_check_outlined), selectedIcon: Icon(Icons.fact_check), label: 'الرصد'),
          NavigationDestination(icon: Icon(Icons.notifications_outlined), selectedIcon: Icon(Icons.notifications), label: 'الإشعارات'),
          NavigationDestination(icon: Icon(Icons.analytics_outlined), selectedIcon: Icon(Icons.analytics), label: 'التقارير'),
          NavigationDestination(icon: Icon(Icons.manage_accounts_outlined), selectedIcon: Icon(Icons.manage_accounts), label: 'إدارة المحطة'),
          NavigationDestination(icon: Icon(Icons.settings_outlined), selectedIcon: Icon(Icons.settings), label: 'الإعدادات'),
        ],
      ),
    ));
  }
}

class _ObservationWorkspace extends StatelessWidget {
  const _ObservationWorkspace({
    super.key,
    required this.api,
    required this.stationId,
    required this.accountKey,
  });

  final MetraApiClient api;
  final String stationId;
  final String? accountKey;

  @override
  Widget build(BuildContext context) => DefaultTabController(
        length: 4,
        child: Column(
          children: [
            const Material(
              color: Colors.white,
              child: TabBar(
                tabs: [
                  Tab(icon: Icon(Icons.edit_note), text: 'نماذج محلية'),
                  Tab(icon: Icon(Icons.cloud_upload_outlined), text: 'نماذج الإرسال'),
                  Tab(icon: Icon(Icons.fact_check_outlined), text: 'مراجعة الخادم'),
                  Tab(icon: Icon(Icons.science_outlined), text: 'إعداد CLIMATOL / QC'),
                ],
              ),
            ),
            Expanded(
              child: TabBarView(
                children: [
                  _LocalCatalogWorkspace(stationId: stationId, accountKey: accountKey),
                  _ServerObservationWorkspace(api: api, stationId: stationId, accountKey: accountKey),
                  ObservationReviewScreen(api: api, stationId: stationId),
                  ClimatolWorkspaceScreen(stationId: stationId, api: api),
                ],
              ),
            ),
          ],
        ),
      );
}

class _ServerObservationWorkspace extends StatelessWidget {
  const _ServerObservationWorkspace({
    required this.api,
    required this.stationId,
    required this.accountKey,
  });

  final MetraApiClient api;
  final String stationId;
  final String? accountKey;

  @override
  Widget build(BuildContext context) {
    final account = accountKey;
    if (account == null ||
        account.isEmpty ||
        account != account.trim()) {
      return const Center(
        child: Padding(
          padding: EdgeInsets.all(24),
          child: Text(
            'تعذر تحديد الحساب النشط؛ أُوقفت نماذج الإرسال حتى استعادة جلسة موثوقة.',
            textAlign: TextAlign.center,
          ),
        ),
      );
    }
    return DefaultTabController(
      length: 3,
      child: Column(
        children: [
          const Material(
            color: Colors.white,
            child: TabBar(
              isScrollable: true,
              tabs: [
                Tab(text: 'ساعي'),
                Tab(text: 'يومي'),
                Tab(text: 'ظواهر جوية'),
              ],
            ),
          ),
          Expanded(
            child: TabBarView(
              children: [
                HourlyObservationScreen(api: api, stationId: stationId),
                DailyObservationScreen(api: api, stationId: stationId),
                PhenomenonObservationScreen(api: api, stationId: stationId),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _LocalCatalogWorkspace extends StatefulWidget {
  const _LocalCatalogWorkspace({
    required this.stationId,
    required this.accountKey,
  });

  final String stationId;
  final String? accountKey;

  @override
  State<_LocalCatalogWorkspace> createState() => _LocalCatalogWorkspaceState();
}

class _LocalCatalogWorkspaceState extends State<_LocalCatalogWorkspace> {
  CatalogFormType _selected = CatalogFormType.rainfall;

  List<MetraObservationField> _fields(CatalogFormType type) => switch (type) {
        CatalogFormType.agricultural => ObservationFieldCatalogs.agricultural,
        CatalogFormType.hourlyClimate => ObservationFieldCatalogs.hourlyclimate,
        CatalogFormType.rainfall => ObservationFieldCatalogs.rainfall,
        CatalogFormType.soil => ObservationFieldCatalogs.soil,
        CatalogFormType.faultEquipment => ObservationFieldCatalogs.faultequipment,
        CatalogFormType.faultTelecom => ObservationFieldCatalogs.faulttelecom,
        CatalogFormType.faultIt => ObservationFieldCatalogs.faultit,
      };

  Future<void> _openRecords() async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => LocalCatalogRecordsScreen(
          stationId: widget.stationId,
          formType: _selected.code,
          titleAr: _selected.arabicTitle,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final account = widget.accountKey;
    if (account == null || account.isEmpty || account != account.trim()) {
      return const Center(
        child: Padding(
          padding: EdgeInsets.all(24),
          child: Text(
            'تعذر تحديد هوية الحساب؛ تم إيقاف النماذج والسجلات المحلية لحماية عزل البيانات.',
            textAlign: TextAlign.center,
          ),
        ),
      );
    }
    return Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 10, 12, 4),
            child: Row(
              children: [
                Expanded(
                  child: DropdownButtonFormField<CatalogFormType>(
                    value: _selected,
                    isExpanded: true,
                    decoration: const InputDecoration(
                      labelText: 'نوع النموذج',
                      border: OutlineInputBorder(),
                      isDense: true,
                    ),
                    items: CatalogFormType.values
                        .map((type) => DropdownMenuItem(
                              value: type,
                              child: Text(type.arabicTitle),
                            ))
                        .toList(growable: false),
                    onChanged: (value) {
                      if (value != null) setState(() => _selected = value);
                    },
                  ),
                ),
                const SizedBox(width: 8),
                IconButton.filledTonal(
                  tooltip: 'السجلات المحفوظة محلياً',
                  onPressed: _openRecords,
                  icon: const Icon(Icons.folder_open_outlined),
                ),
              ],
            ),
          ),
          Expanded(
            child: CatalogObservationScreen(
              key: ValueKey('${widget.stationId}-${_selected.code}'),
              title: _selected.arabicTitle,
              fields: _fields(_selected),
              formCode: _selected.code,
              stationId: widget.stationId,
              formType: _selected,
              repository: LocalCatalogObservationRepository(),
            ),
          ),
        ],
      );
  }
}

class _HomeOverview extends StatelessWidget {
  const _HomeOverview({
    required this.onOpenStations,
    required this.onOpenDestination,
    required this.onOpenAllModules,
  });

  final VoidCallback onOpenStations;
  final ValueChanged<int> onOpenDestination;
  final VoidCallback onOpenAllModules;

  @override
  Widget build(BuildContext context) => ListView(
        padding: const EdgeInsets.all(20),
        children: [
          Container(
            padding: const EdgeInsets.all(22),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(24),
              gradient: const LinearGradient(
                begin: Alignment.topRight,
                end: Alignment.bottomLeft,
                colors: [Color(0xFF061746), Color(0xFF0754B5)],
              ),
            ),
            child: const Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(Icons.cloud_outlined, color: Colors.white, size: 38),
                SizedBox(height: 16),
                Text(
                  'جودة الرصد تبدأ من بيانات موثوقة',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 22,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                SizedBox(height: 8),
                Text('واجهة METRA 2027', style: TextStyle(color: Color(0xFFD6E8FF))),
              ],
            ),
          ),
          const SizedBox(height: 18),
          const _StatusCard(
            icon: Icons.cloud_off_outlined,
            title: 'مصادر القياس المباشر غير متصلة',
            description:
                'لن تُعرض درجات حرارة أو رياح تجريبية على أنها قياسات فعلية. ستظهر القياسات عند ربط مصادر الرصد المعتمدة.',
          ),
          const SizedBox(height: 18),
          Text(
            'الوصول السريع',
            style: Theme.of(context).textTheme.titleLarge?.copyWith(
                  color: _navy,
                  fontWeight: FontWeight.bold,
                ),
          ),
          const SizedBox(height: 10),
          LayoutBuilder(
            builder: (context, constraints) {
              final columns = constraints.maxWidth >= 900
                  ? 3
                  : constraints.maxWidth >= 560
                      ? 2
                      : 1;
              return GridView.count(
                crossAxisCount: columns,
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                crossAxisSpacing: 10,
                mainAxisSpacing: 10,
                childAspectRatio: columns == 1 ? 3.4 : 1.9,
                children: [
                  _ActionCard(
                    icon: Icons.map_outlined,
                    title: 'دليل المحطات',
                    description: 'المحطات الكلاسيكية والآلية.',
                    onTap: onOpenStations,
                  ),
                  _ActionCard(
                    icon: Icons.fact_check_outlined,
                    title: 'نماذج الرصد',
                    description: 'افصل بين حفظ الجهاز وإرسال الرصد الساعي واليومي والظواهر للخادم.',
                    onTap: () => onOpenDestination(2),
                  ),
                  _ActionCard(
                    icon: Icons.notifications_outlined,
                    title: 'مركز الإشعارات',
                    description: 'إشعارات محلية على الجهاز فقط؛ لا يوجد دفع خادمي.',
                    onTap: () => onOpenDestination(3),
                  ),
                  _ActionCard(
                    icon: Icons.analytics_outlined,
                    title: 'تقارير الرصد',
                    description: 'عرض وتصدير السجلات المحلية؛ الأرشيف المركزي غير متصل.',
                    onTap: () => onOpenDestination(4),
                  ),
                  _ActionCard(
                    icon: Icons.admin_panel_settings_outlined,
                    title: 'إدارة المحطة',
                    description: 'أدوات الإدارة وفق صلاحيات الخادم.',
                    onTap: () => onOpenDestination(5),
                  ),
                  _ActionCard(
                    icon: Icons.settings_outlined,
                    title: 'إعدادات النظام',
                    description: 'الحساب والاتصال وإعدادات التطبيق.',
                    onTap: () => onOpenDestination(6),
                  ),
                  _ActionCard(
                    icon: Icons.apps_outlined,
                    title: 'جميع الواجهات والوحدات',
                    description: 'فتح مركز الوحدات التشغيلية والتقارير والإدارة.',
                    onTap: onOpenAllModules,
                  ),
                ],
              );
            },
          ),
        ],
      );
}
class _InformationPage extends StatelessWidget {
  const _InformationPage({required this.icon, required this.title, required this.message});
  final IconData icon; final String title; final String message;
  @override
  Widget build(BuildContext context) => Center(child: SingleChildScrollView(padding: const EdgeInsets.all(24),
    child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 520),
      child: _StatusCard(icon: icon, title: title, description: message))));
}
class _StatusCard extends StatelessWidget {
  const _StatusCard({required this.icon, required this.title, required this.description});
  final IconData icon; final String title; final String description;
  @override
  Widget build(BuildContext context) => Card(elevation: 0, color: Colors.white,
    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
    child: Padding(padding: const EdgeInsets.all(20), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Icon(icon, color: _blue, size: 30), const SizedBox(height: 12),
      Text(title, style: const TextStyle(color: _navy, fontSize: 17, fontWeight: FontWeight.bold)),
      const SizedBox(height: 8), Text(description, style: const TextStyle(color: Color(0xFF64748B), height: 1.6)),
    ])));
}
class _ActionCard extends StatelessWidget {
  const _ActionCard({required this.icon, required this.title, required this.description, required this.onTap});
  final IconData icon; final String title; final String description; final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => Card(elevation: 0, color: Colors.white,
    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
    child: ListTile(contentPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
      leading: Icon(icon, color: _blue, size: 28), title: Text(title, style: const TextStyle(color: _navy, fontWeight: FontWeight.bold)),
      subtitle: Text(description), trailing: const Icon(Icons.chevron_left), onTap: onTap));
}
