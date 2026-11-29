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
      (MetraDestinationId.home, () => Center(child: Text(_selectedStationId == null ? 'اختر محطة' : 'محطة: $_selectedStationLabel'))),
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
