import 'package:flutter/material.dart';

import '../../core/api/metra_api_client.dart';
import '../../core/widgets/metra_adaptive_navigation.dart';
import '../account/account_profile_screen.dart';
import '../admin/authority_access_screen.dart';
import '../admin/registration_review_screen.dart';
import '../admin/station_assignment_screen.dart';
import '../admin/station_audit_log_screen.dart';
import '../observations/observation_review_screen.dart';
import '../observations/observation_submit_screen.dart';
import '../roles/metra_workspace_access.dart';
import '../stations/station_directory_screen.dart';
import '../stations/station_selection.dart';

const _navy = Color(0xFF061B4A);
const _blue = Color(0xFF087CF0);

class MetraHome extends StatefulWidget {
  const MetraHome({
    super.key,
    required this.api,
    required this.accessContext,
    this.onSignOut,
    this.userEmail,
  });

  final MetraApiClient api;
  final Map<String, dynamic> accessContext;
  final Future<void> Function()? onSignOut;
  final String? userEmail;

  @override
  State<MetraHome> createState() => _MetraHomeState();
}

class _MetraHomeState extends State<MetraHome> {
  int _index = 0;
  String? _selectedStationId;
  String? _selectedStationLabel;

  MetraWorkspaceAccess get _access =>
      MetraWorkspaceAccess(widget.accessContext);

  bool get _hasOperationsWorkspace =>
      _access.canCreateObservations ||
      _access.canReviewObservations ||
      _access.canUseMaintenance ||
      _access.canUseForecasting ||
      _access.canViewReports ||
      _access.canUseClimatol ||
      _access.canUseAi ||
      _access.canUseAftn;

  bool get _hasAdminWorkspace =>
      _access.canReviewStationRegistrations ||
      _access.canReviewSystemRegistrations ||
      _access.canManageStationUsers ||
      _access.canViewStationAudit ||
      _access.canReviewAuthorityAccess ||
      _access.canReviewStationCatalogue;

  void _selectStation(String id) {
    if (!_access.canUseStation(id)) return;
    setState(() => _selectedStationId = id);
  }

  void _selectStationItem(StationDirectoryItem station) {
    if (!_access.canUseStation(station.id)) return;
    setState(() {
      _selectedStationId = station.id;
      _selectedStationLabel = formatSelectedStationLabel(station);
    });
  }

  @override
  Widget build(BuildContext context) {
    final access = _access;
    final destinations = <_HomeDestination>[
      _HomeDestination(
        label: 'الرئيسية',
        icon: const Icon(Icons.home_outlined),
        selectedIcon: const Icon(Icons.home),
        page: _HomeOverview(
          access: access,
          selectedStationId: _selectedStationId,
          selectedStationLabel: _selectedStationLabel,
          onOpenStations: () => setState(() => _index = 1),
        ),
      ),
      _HomeDestination(
        label: 'المحطات',
        icon: const Icon(Icons.map_outlined),
        selectedIcon: const Icon(Icons.map),
        page: StationDirectoryScreen(
          api: widget.api,
          selectedStationId: _selectedStationId,
          allowedStationIds: access.allowedStationIds,
          onStationSelected: _selectStation,
          onStationItemSelected: _selectStationItem,
        ),
      ),
      if (_hasOperationsWorkspace)
        _HomeDestination(
          label: 'العمليات',
          icon: const Icon(Icons.assignment_outlined),
          selectedIcon: const Icon(Icons.assignment),
          page: _OperationsMenuPage(
            api: widget.api,
            access: access,
            stationId: _selectedStationId,
            stationLabel: _selectedStationLabel,
            onChooseStation: () => setState(() => _index = 1),
          ),
        ),
      if (_hasAdminWorkspace)
        _HomeDestination(
          label: 'الإدارة',
          icon: const Icon(Icons.admin_panel_settings_outlined),
          selectedIcon: const Icon(Icons.admin_panel_settings),
          page: _AdminMenuPage(
            api: widget.api,
            access: access,
            stationId: _selectedStationId,
            stationLabel: _selectedStationLabel,
            onChooseStation: () => setState(() => _index = 1),
          ),
        ),
      _HomeDestination(
        label: 'الحساب',
        icon: const Icon(Icons.account_circle_outlined),
        selectedIcon: const Icon(Icons.account_circle),
        page: MetraAccountProfileScreen(
          email: widget.userEmail,
          onSignOut: widget.onSignOut,
          loadAccountStatus: widget.api.getMyRegistrationStatus,
        ),
      ),
    ];

    if (_index >= destinations.length) _index = 0;

    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        appBar: AppBar(
          backgroundColor: _navy,
          foregroundColor: Colors.white,
          title: const Text('METRA 2027'),
          actions: [
            Padding(
              padding: const EdgeInsetsDirectional.only(end: 16),
              child: Center(
                child: Text(
                  'منصة الرصد والأرصاد',
                  style: TextStyle(
                    color: Colors.white.withValues(alpha: .78),
                    fontSize: 12,
                  ),
                ),
              ),
            ),
          ],
        ),
        body: MetraAdaptiveNavigation(
          selectedIndex: _index,
          onDestinationSelected: (value) => setState(() => _index = value),
          destinations: [
            for (final destination in destinations)
              NavigationDestination(
                icon: destination.icon,
                selectedIcon: destination.selectedIcon,
                label: destination.label,
              ),
          ],
          child: IndexedStack(
            index: _index,
            children: [for (final destination in destinations) destination.page],
          ),
        ),
      ),
    );
  }
}

class _HomeDestination {
  const _HomeDestination({
    required this.label,
    required this.icon,
    required this.selectedIcon,
    required this.page,
  });

  final String label;
  final Widget icon;
  final Widget selectedIcon;
  final Widget page;
}

class _HomeOverview extends StatelessWidget {
  const _HomeOverview({
    required this.access,
    required this.onOpenStations,
    this.selectedStationId,
    this.selectedStationLabel,
  });

  final MetraWorkspaceAccess access;
  final VoidCallback onOpenStations;
  final String? selectedStationId;
  final String? selectedStationLabel;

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
                  'METRA — منصة الرصد',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 22,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                SizedBox(height: 8),
                Text(
                  'تظهر مساحات العمل وفق الصلاحيات الفعلية التي أعادها خادم METRA. لا تمنح الواجهة أي صلاحية بذاتها.',
                  style: TextStyle(color: Colors.white70, height: 1.5),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          Card(
            color: selectedStationId == null
                ? const Color(0xFFFFF4E5)
                : const Color(0xFFE8F7EE),
            child: ListTile(
              leading: Icon(
                selectedStationId == null
                    ? Icons.warning_amber_outlined
                    : Icons.check_circle_outline,
                color: selectedStationId == null
                    ? Colors.orange.shade800
                    : Colors.green.shade800,
              ),
              title: Text(
                selectedStationId == null
                    ? 'لم تُحدد محطة ضمن تعيينات حسابك'
                    : 'محطة العمل محددة',
              ),
              subtitle: Text(
                selectedStationLabel ?? selectedStationId ?? '',
              ),
              trailing: TextButton(
                onPressed: onOpenStations,
                child: Text(selectedStationId == null ? 'اختيار' : 'تغيير'),
              ),
            ),
          ),
          const SizedBox(height: 12),
          if (!access.canCreateObservations && !access.canReviewObservations)
            const Card(
              child: ListTile(
                leading: Icon(Icons.lock_outline, color: Colors.orange),
                title: Text('مساحات الرصد غير مفعلة لهذا الحساب'),
                subtitle: Text(
                  'قاعدة البيانات الحالية لا تحتوي على تعيينات صلاحيات الرصد. لن تظهر شاشات الإدخال أو المراجعة حتى تعتمد الصلاحيات وتُختبر في PostgreSQL.',
                ),
              ),
            ),
          if (!access.canManageStationUsers &&
              !access.canViewStationAudit &&
              !access.canReviewAuthorityAccess &&
              !access.canReviewStationRegistrations &&
              !access.canReviewSystemRegistrations &&
              !access.canReviewStationCatalogue)
            const Card(
              child: ListTile(
                leading: Icon(Icons.info_outline),
                title: Text('لا توجد مساحة إدارية فعالة'),
                subtitle: Text(
                  'تعرض هذه الصفحة المحطات وحالة الحساب فقط. تُفتح وظائف الإدارة عند وجود صلاحيات خادمية فعالة.',
                ),
              ),
            ),
          const SizedBox(height: 8),
          Text(
            'المحطات المعيّنة: ' + access.allowedStationIds.length.toString(),
            style: const TextStyle(color: Colors.blueGrey, fontSize: 12),
          ),
          const Text(
            'التوقيت التشغيلي UTC. لا تُعرض بيانات وهمية عند غياب مصدر معتمد.',
            style: TextStyle(color: Colors.blueGrey, fontSize: 12),
          ),
        ],
      );
}

class _OperationsMenuPage extends StatelessWidget {
  const _OperationsMenuPage({
    required this.api,
    required this.access,
    required this.onChooseStation,
    this.stationId,
    this.stationLabel,
  });

  final MetraApiClient api;
  final MetraWorkspaceAccess access;
  final VoidCallback onChooseStation;
  final String? stationId;
  final String? stationLabel;

  void _open(BuildContext context, Widget page) {
    Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => page));
  }

  @override
  Widget build(BuildContext context) {
    final station = stationId;
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        const Text('مساحات العمليات', style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold)),
        if (station == null)
          Card(
            child: ListTile(
              leading: const Icon(Icons.warning_amber_outlined),
              title: const Text('اختر محطة معيّنة أولاً'),
              subtitle: const Text('لا يمكن تنفيذ عمليات محطة خارج نطاق تعيينك.'),
              trailing: TextButton(onPressed: onChooseStation, child: const Text('اختيار محطة')),
            ),
          )
        else
          ListTile(
            leading: const Icon(Icons.location_on_outlined),
            title: Text(stationLabel ?? station),
            subtitle: const Text('محطة العمل الحالية ضمن نطاق الحساب'),
          ),
        if (access.canCreateObservations && station != null)
          _ActionCard(
            icon: Icons.edit_note_outlined,
            title: 'إدخال نشرة ساعية',
            description: 'إدخال وإرسال الرصد عبر عقد API المعتمد.',
            onTap: () => _open(
              context,
              ObservationSubmitScreen(api: api, stationId: station),
            ),
          ),
        if (access.canReviewObservations && station != null)
          _ActionCard(
            icon: Icons.fact_check_outlined,
            title: 'مراجعة الرصدات',
            description: 'طابور المراجعة والقرارات المسموحة للدور.',
            onTap: () => _open(
              context,
              ObservationReviewScreen(api: api, stationId: station),
            ),
          ),
        if (access.canUseForecasting)
          const _UnavailableCapabilityCard(
            title: 'مركز التنبؤ',
            reason: 'لا يوجد عقد API وصلاحية تنبؤ فعالة في إصدار الخادم الحالي.',
          ),
        if (access.canViewReports)
          const _UnavailableCapabilityCard(
            title: 'التقارير',
            reason: 'واجهة التقارير تحتاج عقد قراءة ومصدر بيانات معتمداً.',
          ),
        if (access.canUseMaintenance)
          const _UnavailableCapabilityCard(
            title: 'الصيانة والدعم',
            reason: 'مسارات الأعطال والدعم غير موجودة في عقد API المحلي الحالي.',
          ),
        if (access.canUseClimatol)
          const _UnavailableCapabilityCard(
            title: 'CLIMATOL',
            reason: 'يلزم عامل معالجة وعقد API ونتائج محفوظة قبل إتاحة التشغيل.',
          ),
        if (access.canUseAi)
          const _UnavailableCapabilityCard(
            title: 'الذكاء الاصطناعي',
            reason: 'يلزم مسار تحليل خادمي موثق وحفظ النتائج وسجل تدقيق.',
          ),
        if (access.canUseAftn)
          const _UnavailableCapabilityCard(
            title: 'AFTN',
            reason: 'يلزم عقد إرسال/استقبال خادمي وقناة موثقة وسجل تسليم.',
          ),
      ],
    );
  }
}

class _AdminMenuPage extends StatelessWidget {
  const _AdminMenuPage({
    required this.api,
    required this.access,
    required this.onChooseStation,
    this.stationId,
    this.stationLabel,
  });

  final MetraApiClient api;
  final MetraWorkspaceAccess access;
  final VoidCallback onChooseStation;
  final String? stationId;
  final String? stationLabel;

  void _open(BuildContext context, Widget page) {
    Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => page));
  }

  @override
  Widget build(BuildContext context) {
    final station = stationId;
    final authorityId = access.primaryAuthorityId;
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        const Text('مساحات الإدارة والتدقيق', style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold)),
        if (station == null && (access.canReviewStationRegistrations || access.canManageStationUsers || access.canViewStationAudit))
          Card(
            child: ListTile(
              leading: const Icon(Icons.warning_amber_outlined),
              title: const Text('لا توجد محطة معيّنة حالياً'),
              subtitle: const Text('اختر محطة من تعييناتك المعتمدة قبل فتح إدارة المحطة.'),
              trailing: TextButton(onPressed: onChooseStation, child: const Text('اختيار محطة')),
            ),
          ),
        if (station != null)
          ListTile(
            leading: const Icon(Icons.location_on_outlined),
            title: Text(stationLabel ?? station),
            subtitle: const Text('نطاق الإدارة الحالي'),
          ),
        if (access.canReviewStationRegistrations && station != null)
          _ActionCard(
            icon: Icons.person_search_outlined,
            title: 'مراجعة طلبات التسجيل — المرحلة الأولى',
            description: 'اعتماد رئيس المحطة أو إرجاع الطلب حسب صلاحية الخادم.',
            onTap: () => _open(
              context,
              RegistrationReviewScreen(api: api, stationId: station),
            ),
          ),
        if (access.canManageStationUsers && station != null)
          _ActionCard(
            icon: Icons.manage_accounts_outlined,
            title: 'إدارة تعيينات مستخدمي المحطة',
            description: 'طلبات التعيين والموافقة الثنائية والإلغاء ضمن المحطة.',
            onTap: () => _open(
              context,
              StationAssignmentScreen(api: api, stationId: station),
            ),
          ),
        if (access.canViewStationAudit && station != null)
          _ActionCard(
            icon: Icons.history_outlined,
            title: 'سجل تدقيق المحطة',
            description: 'أحداث المحطة والتعيينات ضمن النطاق المسموح.',
            onTap: () => _open(
              context,
              StationAuditLogScreen(api: api, stationId: station),
            ),
          ),
        if (access.canReviewAuthorityAccess && authorityId != null)
          _ActionCard(
            icon: Icons.admin_panel_settings_outlined,
            title: 'إدارة عضويات الجهة والصلاحيات',
            description: 'مراجعة العضويات ومنح الصلاحيات وإلغاؤها للجهة المعتمدة.',
            onTap: () => _open(
              context,
              AuthorityAccessScreen(
                api: api,
                allowedAuthorityIds: access.authorityIds,
                initialAuthorityId: authorityId,
              ),
            ),
          ),
        if (access.canReviewSystemRegistrations)
          const _UnavailableCapabilityCard(
            title: 'الاعتماد النظامي النهائي',
            reason: 'مسار الاعتماد النهائي يحتاج شاشة مخصصة مرتبطة بنطاق الجهة والمحطة.',
          ),
        if (access.canReviewStationCatalogue)
          const _UnavailableCapabilityCard(
            title: 'مراجعة كتالوج المحطات',
            reason: 'صلاحية الخادم موجودة، لكن شاشة القرار المخصصة غير موصولة بعد.',
          ),
      ],
    );
  }
}

class _UnavailableCapabilityCard extends StatelessWidget {
  const _UnavailableCapabilityCard({
    required this.title,
    required this.reason,
  });

  final String title;
  final String reason;

  @override
  Widget build(BuildContext context) => Card(
        child: ListTile(
          leading: const Icon(Icons.pending_outlined, color: Colors.orange),
          title: Text(title),
          subtitle: Text(reason),
        ),
      );
}

class _ActionCard extends StatelessWidget {
  const _ActionCard({
    required this.icon,
    required this.title,
    required this.description,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final String description;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Card(
        elevation: 0,
        color: Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        child: ListTile(
          contentPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
          leading: Icon(icon, color: _blue, size: 28),
          title: Text(title, style: const TextStyle(color: _navy, fontWeight: FontWeight.bold)),
          subtitle: Text(description),
          trailing: const Icon(Icons.chevron_left),
          onTap: onTap,
        ),
      );
}
