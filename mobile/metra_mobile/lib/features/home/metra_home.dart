import 'package:material_ui/material_ui.dart';

import '../../core/api/metra_api_client.dart';
import '../../core/auth/metra_access_context.dart';
import '../../core/catalog_integration/local_catalog_record_store.dart';
import '../../core/drafts/observation_draft_store.dart';
import '../../core/errors/metra_error_presenter.dart';
import '../../core/notifications/local_notification_store.dart';
import '../../core/widgets/metra_adaptive_navigation.dart';
import '../../core/widgets/metra_permission_denied_page.dart';
import '../observations/observation_workspace_screen.dart';
import '../stations/station_directory_screen.dart';
import '../forecast_centres/forecast_centre_screen.dart';
import '../admin/station_administration_screen.dart';
import '../authorities/authority_access_screen.dart';
import '../workspaces/metra_workspaces.dart';
import '../settings/system_settings_screen.dart';

const _navy = Color(0xFF061B4A);

class MetraHome extends StatefulWidget {
  const MetraHome({
    super.key,
    required this.api,
    this.onSignOut,
    this.userEmail,
    this.accessContextOverride,
  });

  final MetraApiClient api;
  final Future<void> Function()? onSignOut;
  final String? userEmail;
  final MetraAccessContext? accessContextOverride;

  @override
  State<MetraHome> createState() => _MetraHomeState();
}

class _MetraHomeState extends State<MetraHome> {
  int _index = 0;
  String? _selectedStationId;
  String? _selectedStationLabel;
  MetraAccessContext _access = MetraAccessContext.unresolved();
  bool _loadingAccess = true;
  String? _accessError;

  @override
  void initState() {
    super.initState();
    ObservationDraftStore.instance.ensureLoaded();
    LocalCatalogRecordStore.instance.ensureLoaded();
    LocalNotificationStore.instance.ensureLoaded();
    if (widget.accessContextOverride != null) {
      _access = widget.accessContextOverride!;
      _loadingAccess = false;
    } else {
      _loadAccessContext();
    }
  }

  Future<void> _loadAccessContext() async {
    setState(() {
      _loadingAccess = true;
      _accessError = null;
    });
    try {
      final context = await widget.api.getAccessContext();
      if (!mounted) return;
      setState(() {
        _access = context;
        _loadingAccess = false;
        _index = 0;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _access = MetraAccessContext.unresolved();
        _loadingAccess = false;
        _accessError = MetraErrorPresenter.messageFor(error);
        _index = 0;
      });
    }
  }

  Widget _needStation(String title) => Center(child: Text(title));

  void _openDestination(MetraDestinationId destination) {
    if (_loadingAccess) return;
    final visible = MetraDestinationId.values
        .where(_access.isDestinationVisible)
        .toList(growable: false);
    final targetIndex = visible.indexOf(destination);
    if (targetIndex >= 0 && mounted) {
      setState(() => _index = targetIndex);
    }
  }

  Widget _gateObservation() {
    if (_loadingAccess || !_access.isResolved) {
      return MetraPermissionDeniedPage(
        title: 'الصلاحيات',
        message: _accessError ?? MetraPermissionDeniedMessages.contextUnavailable,
      );
    }
    if (_selectedStationId == null) return _needStation('اختر محطة');
    final stationId = _selectedStationId!;
    if (!_access.canAccessObservationWorkspace(stationId)) {
      return MetraPermissionDeniedPage(
        title: 'غير مصرح',
        message: _access.hasKnownActiveAccount
            ? MetraPermissionDeniedMessages.observations
            : MetraPermissionDeniedMessages.accountNotActive,
      );
    }
    return ObservationWorkspaceScreen(
      key: ValueKey('obs-workspace-$stationId'),
      api: widget.api,
      stationId: stationId,
      accessContext: _access,
    );
  }

  Widget _gateAdmin() {
    if (_loadingAccess || !_access.isResolved) {
      return MetraPermissionDeniedPage(
        title: 'الصلاحيات',
        message: _accessError ?? MetraPermissionDeniedMessages.contextUnavailable,
      );
    }
    if (_selectedStationId == null) return _needStation('اختر محطة');
    final stationId = _selectedStationId!;
    if (!_access.canAdministerStation(stationId)) {
      return MetraPermissionDeniedPage(
        title: 'غير مصرح',
        message: _access.hasKnownActiveAccount
            ? MetraPermissionDeniedMessages.administration
            : MetraPermissionDeniedMessages.accountNotActive,
      );
    }
    return StationAdministrationScreen(
      key: ValueKey('admin-$stationId'),
      api: widget.api,
      stationId: stationId,
    );
  }

  Widget _gateAuthorities() {
    if (_loadingAccess || !_access.isResolved) {
      return MetraPermissionDeniedPage(
        title: 'الصلاحيات',
        message: _accessError ?? MetraPermissionDeniedMessages.contextUnavailable,
      );
    }
    if (!_access.canAccessAnyAuthorityAccess) {
      return MetraPermissionDeniedPage(
        title: 'غير مصرح',
        message: _access.hasKnownActiveAccount
            ? MetraPermissionDeniedMessages.authorities
            : MetraPermissionDeniedMessages.accountNotActive,
      );
    }
    return AuthorityAccessScreen(
      key: const ValueKey('authority-access'),
      api: widget.api,
      accessContext: _access,
    );
  }

  List<NavigationDestination> get _destinations {
    final accessForNav = _loadingAccess ? MetraAccessContext.unresolved() : _access;
    final items = <(MetraDestinationId, NavigationDestination)>[
      (MetraDestinationId.home, const NavigationDestination(icon: Icon(Icons.home_outlined), selectedIcon: Icon(Icons.home), label: 'الرئيسية')),
      (MetraDestinationId.stations, const NavigationDestination(icon: Icon(Icons.map_outlined), selectedIcon: Icon(Icons.map), label: 'المحطات')),
      (MetraDestinationId.forecast, const NavigationDestination(icon: Icon(Icons.query_stats_outlined), selectedIcon: Icon(Icons.query_stats), label: 'التنبؤ')),
      (MetraDestinationId.observations, const NavigationDestination(icon: Icon(Icons.fact_check_outlined), selectedIcon: Icon(Icons.fact_check), label: 'الرصد')),
      (MetraDestinationId.climatol, const NavigationDestination(icon: Icon(Icons.science_outlined), selectedIcon: Icon(Icons.science), label: 'CLIMATOL')),
      (MetraDestinationId.recordsAi, const NavigationDestination(icon: Icon(Icons.image_search_outlined), selectedIcon: Icon(Icons.image_search), label: 'سجلات/AI')),
      (MetraDestinationId.operations, const NavigationDestination(icon: Icon(Icons.build_outlined), selectedIcon: Icon(Icons.build), label: 'أجهزة')),
      (MetraDestinationId.reports, const NavigationDestination(icon: Icon(Icons.analytics_outlined), selectedIcon: Icon(Icons.analytics), label: 'تقارير')),
      (MetraDestinationId.admin, const NavigationDestination(icon: Icon(Icons.admin_panel_settings_outlined), selectedIcon: Icon(Icons.admin_panel_settings), label: 'إدارة')),
      (MetraDestinationId.authorities, const NavigationDestination(icon: Icon(Icons.account_balance_outlined), selectedIcon: Icon(Icons.account_balance), label: 'سلطات')),
      (MetraDestinationId.settings, const NavigationDestination(icon: Icon(Icons.settings_outlined), selectedIcon: Icon(Icons.settings), label: 'إعدادات')),
    ];
    return [
      for (final (id, dest) in items)
        if (accessForNav.isDestinationVisible(id)) dest
    ];
  }

  List<Widget> get _pages {
    final accessForNav = _loadingAccess ? MetraAccessContext.unresolved() : _access;
    final builders = <(MetraDestinationId, Widget Function())>[
      (MetraDestinationId.home, () => _HomeDashboard(
        access: accessForNav,
        userEmail: widget.userEmail,
        selectedStationLabel: _selectedStationLabel,
        onOpen: _openDestination,
        onRefresh: _loadAccessContext,
      )),
      (MetraDestinationId.stations, () => StationDirectoryScreen(
        api: widget.api,
        selectedStationId: _selectedStationId,
        accessContext: accessForNav,
        onStationSelected: (s) => setState(() {
          _selectedStationId = s.id;
          _selectedStationLabel = s.label;
        }),
      )),
      (MetraDestinationId.forecast, () => ForecastCentreScreen(api: widget.api)),
      (MetraDestinationId.observations, _gateObservation),
      (MetraDestinationId.climatol, () => _selectedStationId == null ? _needStation('CLIMATOL') : ClimatolWorkspaceScreen(stationId: _selectedStationId!)),
      (MetraDestinationId.recordsAi, () => _selectedStationId == null ? _needStation('سجلات') : RecordsAiWorkspaceScreen(stationId: _selectedStationId!)),
      (MetraDestinationId.operations, () => _selectedStationId == null ? _needStation('أجهزة') : OperationsWorkspaceScreen(stationId: _selectedStationId!)),
      (MetraDestinationId.reports, () => _selectedStationId == null ? _needStation('تقارير') : ReportsWorkspaceScreen(stationId: _selectedStationId!)),
      (MetraDestinationId.admin, _gateAdmin),
      (MetraDestinationId.authorities, _gateAuthorities),
      (MetraDestinationId.settings, () => SystemSettingsScreen(userEmail: widget.userEmail, onSignOut: widget.onSignOut, api: widget.api)),
    ];
    return [
      for (final (id, builder) in builders)
        if (accessForNav.isDestinationVisible(id)) builder()
    ];
  }

  @override
  Widget build(BuildContext context) {
    final destinations = _destinations;
    final pages = _pages;
    final safeIndex = _index.clamp(0, destinations.isEmpty ? 0 : destinations.length - 1);
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        appBar: AppBar(
          backgroundColor: _navy,
          foregroundColor: Colors.white,
          title: const Text('METRA 2027 — منظومة الأرصاد'),
        ),
        body: MetraAdaptiveNavigation(
          selectedIndex: safeIndex,
          onDestinationSelected: (value) => setState(() => _index = value),
          destinations: destinations,
          child: IndexedStack(index: safeIndex, children: pages),
        ),
      ),
    );
  }
}

class _HomeDashboard extends StatelessWidget {
  const _HomeDashboard({
    required this.access,
    required this.userEmail,
    required this.selectedStationLabel,
    required this.onOpen,
    required this.onRefresh,
  });

  final MetraAccessContext access;
  final String? userEmail;
  final String? selectedStationLabel;
  final ValueChanged<MetraDestinationId> onOpen;
  final VoidCallback onRefresh;

  @override
  Widget build(BuildContext context) {
    final isActive = access.hasKnownActiveAccount;
    final stationCount = isActive
        ? access.stationPermissions.values
              .where((permissions) => permissions.isNotEmpty)
              .length
        : null;
    final quickLinks = <(MetraDestinationId, String, IconData)>[
      (MetraDestinationId.stations, 'دليل المحطات', Icons.map_outlined),
      (MetraDestinationId.forecast, 'مراكز التنبؤ', Icons.query_stats_outlined),
      if (access.isDestinationVisible(MetraDestinationId.observations))
        (MetraDestinationId.observations, 'مساحة الرصد', Icons.fact_check_outlined),
      (MetraDestinationId.settings, 'إعدادات الحساب', Icons.settings_outlined),
    ];

    return Directionality(
      textDirection: TextDirection.rtl,
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Card(
            elevation: 0,
            child: Padding(
              padding: const EdgeInsets.all(18),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Icon(Icons.cloud_outlined, size: 32, color: _navy),
                  const SizedBox(height: 10),
                  Text(
                    'مرحباً بك في METRA 2027',
                    style: Theme.of(context).textTheme.titleLarge?.copyWith(
                      color: _navy,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    userEmail ?? 'بيانات الحساب غير متاحة',
                    style: Theme.of(context).textTheme.bodyMedium,
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Icon(
                        isActive ? Icons.verified_user_outlined : Icons.gpp_bad_outlined,
                        color: isActive ? const Color(0xFF15803D) : const Color(0xFFB45309),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          isActive
                              ? 'الحساب نشط وفق سياق الصلاحيات الوارد من الخادم'
                              : 'الحساب غير نشط أو لم يتم التحقق من حالته؛ الوصول التشغيلي مقيد',
                          style: const TextStyle(height: 1.4),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
          Card(
            elevation: 0,
            child: Column(
              children: [
                ListTile(
                  leading: const Icon(Icons.location_on_outlined),
                  title: const Text('المحطة المحددة'),
                  subtitle: Text(
                    selectedStationLabel ?? 'لم يتم اختيار محطة بعد',
                  ),
                  trailing: TextButton(
                    onPressed: () => onOpen(MetraDestinationId.stations),
                    child: const Text('اختيار'),
                  ),
                ),
                const Divider(height: 1),
                ListTile(
                  leading: const Icon(Icons.domain_outlined),
                  title: const Text('نطاق المحطات المصرح بها'),
                  subtitle: Text(
                    stationCount == null
                        ? 'غير متاح قبل تأكيد نشاط الحساب'
                        : '$stationCount محطة ضمن سياق الصلاحيات',
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          Text(
            'الوصول السريع',
            style: Theme.of(context).textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.bold,
              color: _navy,
            ),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final link in quickLinks)
                OutlinedButton.icon(
                  onPressed: () => onOpen(link.$1),
                  icon: Icon(link.$3),
                  label: Text(link.$2),
                ),
            ],
          ),
          const SizedBox(height: 16),
          OutlinedButton.icon(
            onPressed: onRefresh,
            icon: const Icon(Icons.refresh),
            label: const Text('تحديث سياق الصلاحيات'),
          ),
          const SizedBox(height: 8),
          const Text(
            'تعرض هذه الصفحة حالة الحساب ونطاق الصلاحيات فقط. لا تعرض مؤشرات تشغيلية أو أعداد أرصاد إلا بعد توفر مصادر بيانات معتمدة.',
            style: TextStyle(color: Color(0xFF64748B), height: 1.45),
          ),
        ],
      ),
    );
  }
}
