import 'package:flutter/material.dart';
import '../../core/api/metra_api_client.dart';
import '../observations/observation_review_screen.dart';
import '../observations/returned_observations_screen.dart';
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
import '../admin/user_management_screen.dart';
import '../audit/electronic_audit_screen.dart';
import '../account/account_hub_screen.dart';
import '../climatol/climatol_workspace_screen.dart';
import '../settings/system_settings_screen.dart';
import '../stations/station_directory_screen.dart';
import '../reports/metra_reports_workspace_screen.dart';
import '../reports/observation_archive_screen.dart';
import '../legacy/legacy_operations_hub_screen.dart';
import '../workspaces/scientific_workspaces_hub_screen.dart';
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
  String? _selectedStationId;
  int _observationTabIndex = 0;
  int? _pendingObservationTabIndex;

  void _openPage(int pageIndex) {
    setState(() => _index = pageIndex);
  }

  void _openObservationTab(int tabIndex) {
    final stationSelected = _selectedStationId != null;
    setState(() {
      if (stationSelected) {
        _observationTabIndex = tabIndex;
        _pendingObservationTabIndex = null;
        _index = 2;
      } else {
        _pendingObservationTabIndex = tabIndex;
        _index = 1;
      }
    });
    if (!stationSelected) {
      ScaffoldMessenger.maybeOf(context)?.showSnackBar(
        const SnackBar(
          content: Text('اختر محطة من الدليل أولاً، ثم ستفتح مساحة العمل المطلوبة.'),
        ),
      );
    }
  }

  void _onStationSelected(String stationId) {
    setState(() {
      _selectedStationId = stationId;
      final pendingTab = _pendingObservationTabIndex;
      if (pendingTab != null) {
        _observationTabIndex = pendingTab;
        _pendingObservationTabIndex = null;
        _index = 2;
      }
    });
  }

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
    if (oldWidget.userId != widget.userId) {
      _applyAccountScope(widget.userId);
      // A station selected in the previous account must never remain active
      // in the new account's workspace, even if the station id is unchanged.
      _selectedStationId = null;
      _index = 0;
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
        accountLabel: widget.userEmail ??
            (widget.userId == null || widget.userId!.isEmpty
                ? 'بيانات الحساب غير متاحة'
                : 'معرّف الحساب: ${widget.userId}'),
        selectedStationId: _selectedStationId,
        apiConfigured: widget.api.isConfigured,
        onOpenStations: () => _openPage(1),
        onOpenObservations: () => _openObservationTab(0),
        onOpenReview: () => _openObservationTab(2),
        onOpenClimatol: () => _openObservationTab(3),
        onOpenNotifications: () => _openPage(3),
        onOpenReports: () => _openPage(4),
        onOpenStationAdmin: () => _openPage(5),
      ),
      StationDirectoryScreen(
        key: ValueKey('station-directory:${widget.userId ?? "signed-out"}'),
        api: widget.api,
        selectedStationId: _selectedStationId,
        onStationSelected: _onStationSelected,
      ),
      _selectedStationId == null
        ? const _InformationPage(
            icon: Icons.fact_check_outlined,
            title: 'الرصد',
            message: 'اختر محطة أولاً من دليل المحطات لفتح نماذج الرصد والسجلات المحلية ومراجعة الرصدات المعتمدة.',
          )
        : _ObservationWorkspace(
            key: ValueKey(
              'observation:${widget.userId ?? "signed-out"}:$_selectedStationId:$_observationTabIndex',
            ),
            api: widget.api,
            stationId: _selectedStationId!,
            accountKey: widget.userId,
            initialTabIndex: _observationTabIndex,
          ),
      const NotificationsCenterScreen(),
      MetraReportsWorkspaceScreen(api: widget.api, stationId: _selectedStationId),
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
        userEmail: widget.userEmail,
        userId: widget.userId,
        onSignOut: widget.onSignOut,
        api: widget.api,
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
                  body: LegacyOperationsHubScreen(api: widget.api, stationId: _selectedStationId),
                ),
              ),
            ),
            icon: const Icon(Icons.account_tree_outlined),
          ),
          IconButton(
            tooltip: 'المختبرات العلمية والأرشيف',
            onPressed: () => Navigator.of(context).push<void>(
              MaterialPageRoute(
                builder: (_) => Scaffold(
                  appBar: AppBar(title: const Text('المختبرات العلمية والأرشيف')),
                  body: ScientificWorkspacesHubScreen(stationId: _selectedStationId),
                ),
              ),
            ),
            icon: const Icon(Icons.science_outlined),
          ),
          PopupMenuButton<String>(
            tooltip: 'إدارة المستخدمين والتدقيق',
            onSelected: (value) {
              if (value == 'users') {
                Navigator.of(context).push<void>(
                  MaterialPageRoute(
                    builder: (_) => Scaffold(
                      appBar: AppBar(title: const Text('إدارة الحسابات والمستخدمين')),
                      body: UserManagementScreen(
                        api: widget.api,
                        stationId: _selectedStationId,
                      ),
                    ),
                  ),
                );
              } else if (value == 'audit') {
                Navigator.of(context).push<void>(
                  MaterialPageRoute(
                    builder: (_) => Scaffold(
                      appBar: AppBar(title: const Text('التدقيق الإلكتروني')),
                      body: ElectronicAuditScreen(
                        api: widget.api,
                        stationId: _selectedStationId,
                      ),
                    ),
                  ),
                );
              }
            },
            itemBuilder: (context) => const [
              PopupMenuItem(
                value: 'users',
                child: Row(
                  children: [
                    Icon(Icons.manage_accounts_outlined),
                    SizedBox(width: 10),
                    Text('إدارة المستخدمين والجهات'),
                  ],
                ),
              ),
              PopupMenuItem(
                value: 'audit',
                child: Row(
                  children: [
                    Icon(Icons.fact_check_outlined),
                    SizedBox(width: 10),
                    Text('التدقيق الإلكتروني'),
                  ],
                ),
              ),
            ],
            icon: const Icon(Icons.admin_panel_settings_outlined),
          ),
          IconButton(
            tooltip: 'الحساب الشخصي',
            onPressed: () => Navigator.of(context).push<void>(
              MaterialPageRoute(
                builder: (_) => Scaffold(
                  appBar: AppBar(title: const Text('الحساب الشخصي')),
                  body: AccountHubScreen(
                    userEmail: widget.userEmail,
                    userId: widget.userId,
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
    this.initialTabIndex = 0,
  });

  final MetraApiClient api;
  final String stationId;
  final String? accountKey;
  final int initialTabIndex;

  @override
  Widget build(BuildContext context) => DefaultTabController(
        length: 6,
        initialIndex: initialTabIndex.clamp(0, 3).toInt(),
        child: Column(
          children: [
            const Material(
              color: Colors.white,
              child: TabBar(
                isScrollable: true,
                tabs: [
                  Tab(icon: Icon(Icons.edit_note), text: 'نماذج محلية'),
                  Tab(icon: Icon(Icons.cloud_upload_outlined), text: 'نماذج الإرسال'),
                  Tab(icon: Icon(Icons.fact_check_outlined), text: 'مراجعة الخادم'),
                  Tab(icon: Icon(Icons.assignment_return_outlined), text: 'المعادة للتصحيح'),
                  Tab(icon: Icon(Icons.science_outlined), text: 'CLIMATOL'),
                  Tab(icon: Icon(Icons.archive_outlined), text: 'الأرشيف'),
                ],
              ),
            ),
            Expanded(
              child: TabBarView(
                children: [
                  _LocalCatalogWorkspace(stationId: stationId, accountKey: accountKey),
                  _ServerObservationWorkspace(api: api, stationId: stationId, accountKey: accountKey),
                  ObservationReviewScreen(api: api, stationId: stationId),
                  ReturnedObservationsScreen(api: api, stationId: stationId),
                  ClimatolWorkspaceScreen(stationId: stationId),
                  ObservationArchiveScreen(api: api, stationId: stationId),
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
    required this.accountLabel,
    required this.selectedStationId,
    required this.apiConfigured,
    required this.onOpenStations,
    required this.onOpenObservations,
    required this.onOpenReview,
    required this.onOpenClimatol,
    required this.onOpenNotifications,
    required this.onOpenReports,
    required this.onOpenStationAdmin,
  });

  final String accountLabel;
  final String? selectedStationId;
  final bool apiConfigured;
  final VoidCallback onOpenStations;
  final VoidCallback onOpenObservations;
  final VoidCallback onOpenReview;
  final VoidCallback onOpenClimatol;
  final VoidCallback onOpenNotifications;
  final VoidCallback onOpenReports;
  final VoidCallback onOpenStationAdmin;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
        builder: (context, constraints) {
          final columns = constraints.maxWidth >= 980
              ? 3
              : constraints.maxWidth >= 620
                  ? 2
                  : 1;
          const gap = 12.0;
          final cardWidth =
              (constraints.maxWidth - gap * (columns - 1)) / columns;
          final hasStation = selectedStationId != null;

          final actions = <_DashboardAction>[
            _DashboardAction(
              icon: Icons.map_outlined,
              title: 'دليل المحطات',
              description: 'عرض المحطات واختيار محطة العمل من الدليل المعتمد.',
              onTap: onOpenStations,
            ),
            _DashboardAction(
              icon: Icons.edit_note,
              title: 'بدء الرصد',
              description: 'فتح النماذج المحلية والساعية واليومية والظواهر.',
              onTap: onOpenObservations,
            ),
            _DashboardAction(
              icon: Icons.fact_check_outlined,
              title: 'مراجعة الرصدات',
              description: 'الوصول إلى طابور المراجعة وقرارات الخادم المصرح بها.',
              onTap: onOpenReview,
            ),
            _DashboardAction(
              icon: Icons.science_outlined,
              title: 'CLIMATOL',
              description: 'إعداد مهام التجانس وفحوص الجودة الأولية.',
              onTap: onOpenClimatol,
            ),
            _DashboardAction(
              icon: Icons.analytics_outlined,
              title: 'التقارير',
              description: 'استعراض السجلات المتاحة والتمييز بين المحلي والمركزي.',
              onTap: onOpenReports,
            ),
            _DashboardAction(
              icon: Icons.manage_accounts_outlined,
              title: 'إدارة المحطة',
              description: 'المستخدمون والتعيينات والتدقيق وفق صلاحيات الخادم.',
              onTap: onOpenStationAdmin,
            ),
            _DashboardAction(
              icon: Icons.notifications_outlined,
              title: 'الإشعارات',
              description: 'عرض الإشعارات المحلية المحفوظة على هذا الجهاز.',
              onTap: onOpenNotifications,
            ),
          ];

          return ListView(
            key: const ValueKey('metra-home-overview-scroll'),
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
                    Text(
                      'مركز تشغيل METRA 2027 للرصد والمراجعة والتوثيق المناخي.',
                      style: TextStyle(color: Color(0xFFD6E8FF), height: 1.4),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  _DashboardStatusPill(
                    icon: Icons.person_outline,
                    label: accountLabel,
                  ),
                  _DashboardStatusPill(
                    icon: apiConfigured
                        ? Icons.link_outlined
                        : Icons.link_off_outlined,
                    label: apiConfigured
                        ? 'عنوان API مضبوط'
                        : 'عنوان API غير مضبوط',
                    warning: !apiConfigured,
                  ),
                  _DashboardStatusPill(
                    icon: hasStation
                        ? Icons.location_on_outlined
                        : Icons.location_searching_outlined,
                    label: hasStation ? 'محطة محددة' : 'لم تُحدد محطة',
                    warning: !hasStation,
                  ),
                ],
              ),
              const SizedBox(height: 18),
              _SelectedStationPanel(
                stationId: selectedStationId,
                onChangeStation: onOpenStations,
              ),
              const SizedBox(height: 22),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      'الوصول السريع',
                      style: Theme.of(context).textTheme.titleLarge?.copyWith(
                            color: _navy,
                            fontWeight: FontWeight.bold,
                          ),
                    ),
                  ),
                  TextButton.icon(
                    onPressed: onOpenStations,
                    icon: const Icon(Icons.arrow_back, size: 18),
                    label: const Text('المحطات'),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: gap,
                runSpacing: gap,
                children: [
                  for (final action in actions)
                    SizedBox(
                      width: cardWidth,
                      child: _DashboardActionCard(action: action),
                    ),
                ],
              ),
              const SizedBox(height: 20),
              Text(
                'حالة مصادر البيانات',
                style: Theme.of(context).textTheme.titleMedium?.copyWith(
                      color: _navy,
                      fontWeight: FontWeight.bold,
                    ),
              ),
              const SizedBox(height: 8),
              const _StatusCard(
                icon: Icons.verified_outlined,
                title: 'البيانات المعروضة مرتبطة بمصدرها',
                description:
                    'لا تعرض هذه الصفحة قيماً أرصادية أو أعداداً تقديرية. ضبط عنوان API لا يعني أن الاتصال بالخادم أو مصادر القياس قد اختُبر في هذه اللحظة.',
              ),
              const SizedBox(height: 8),
              const _StatusCard(
                icon: Icons.storage_outlined,
                title: 'السجلات المحلية منفصلة عن الأرشيف المركزي',
                description:
                    'نماذج الكتالوج المحلية والإشعارات تبقى على الجهاز، ولا تُعرض على أنها أُرسلت إلى PostgreSQL أو اعتُمدت مركزياً.',
              ),
              const SizedBox(height: 20),
              Text(
                'تسلسل العمل',
                style: Theme.of(context).textTheme.titleMedium?.copyWith(
                      color: _navy,
                      fontWeight: FontWeight.bold,
                    ),
              ),
              const SizedBox(height: 8),
              const _WorkflowStep(
                number: '1',
                title: 'اختيار المحطة',
                detail: 'حدد محطة مصرحاً بها من الدليل.',
              ),
              const _WorkflowStep(
                number: '2',
                title: 'تسجيل الرصد',
                detail: 'أدخل القيم واحفظ المسودة أو أرسل عبر المسار المتاح.',
              ),
              const _WorkflowStep(
                number: '3',
                title: 'المراجعة',
                detail: 'تُحسم قرارات الاعتماد والإرجاع على الخادم.',
              ),
              const _WorkflowStep(
                number: '4',
                title: 'التقارير والأرشفة',
                detail: 'اعرض فقط النتائج التي وفرها مصدر البيانات المصرح.',
              ),
            ],
          );
        },
      );
}

class _DashboardAction {
  const _DashboardAction({
    required this.icon,
    required this.title,
    required this.description,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final String description;
  final VoidCallback onTap;
}

class _DashboardActionCard extends StatelessWidget {
  const _DashboardActionCard({required this.action});

  final _DashboardAction action;

  @override
  Widget build(BuildContext context) => Card(
        elevation: 0,
        clipBehavior: Clip.antiAlias,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(18),
          side: const BorderSide(color: Color(0xFFE2E8F0)),
        ),
        child: InkWell(
          onTap: action.onTap,
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                DecoratedBox(
                  decoration: BoxDecoration(
                    color: const Color(0xFFEAF3FF),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.all(10),
                    child: Icon(action.icon, color: _blue, size: 24),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        action.title,
                        style: const TextStyle(
                          color: _navy,
                          fontWeight: FontWeight.bold,
                          fontSize: 15,
                        ),
                      ),
                      const SizedBox(height: 5),
                      Text(
                        action.description,
                        style: const TextStyle(
                          color: Color(0xFF64748B),
                          height: 1.4,
                          fontSize: 12,
                        ),
                      ),
                    ],
                  ),
                ),
                const Icon(Icons.chevron_left, color: Color(0xFF64748B)),
              ],
            ),
          ),
        ),
      );
}

class _DashboardStatusPill extends StatelessWidget {
  const _DashboardStatusPill({
    required this.icon,
    required this.label,
    this.warning = false,
  });

  final IconData icon;
  final String label;
  final bool warning;

  @override
  Widget build(BuildContext context) => Chip(
        avatar: Icon(
          icon,
          size: 17,
          color: warning ? const Color(0xFF9A6700) : _blue,
        ),
        label: Text(label),
        side: BorderSide(
          color: warning ? const Color(0xFFF1D39A) : const Color(0xFFD8E7F8),
        ),
        backgroundColor:
            warning ? const Color(0xFFFFF7E8) : const Color(0xFFEAF3FF),
      );
}

class _SelectedStationPanel extends StatelessWidget {
  const _SelectedStationPanel({
    required this.stationId,
    required this.onChangeStation,
  });

  final String? stationId;
  final VoidCallback onChangeStation;

  @override
  Widget build(BuildContext context) {
    final selected = stationId != null;
    return Card(
      elevation: 0,
      color: Colors.white,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: const BorderSide(color: Color(0xFFE2E8F0)),
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Row(
          children: [
            const Icon(Icons.location_on_outlined, color: _blue, size: 28),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    selected ? 'محطة العمل الحالية' : 'لم يتم اختيار محطة',
                    style: const TextStyle(
                      color: _navy,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    selected
                        ? 'معرّف المحطة: $stationId'
                        : 'اختر محطة من الدليل لفتح الرصد والمراجعة والإدارة.',
                    style: const TextStyle(
                      color: Color(0xFF64748B),
                      fontSize: 12,
                      height: 1.4,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            OutlinedButton(
              onPressed: onChangeStation,
              child: Text(selected ? 'تغيير' : 'اختيار'),
            ),
          ],
        ),
      ),
    );
  }
}

class _WorkflowStep extends StatelessWidget {
  const _WorkflowStep({
    required this.number,
    required this.title,
    required this.detail,
  });

  final String number;
  final String title;
  final String detail;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            CircleAvatar(
              radius: 14,
              backgroundColor: const Color(0xFFEAF3FF),
              foregroundColor: _blue,
              child: Text(
                number,
                style: const TextStyle(fontWeight: FontWeight.bold),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: const TextStyle(
                      color: _navy,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  Text(
                    detail,
                    style: const TextStyle(
                      color: Color(0xFF64748B),
                      height: 1.35,
                      fontSize: 12,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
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

