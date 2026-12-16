import 'package:flutter/material.dart';
import '../../core/api/metra_api_client.dart';
import '../../core/widgets/metra_adaptive_navigation.dart';
import '../observations/observation_review_screen.dart';
import '../stations/station_directory_screen.dart';
import '../stations/station_selection.dart';
import '../stations/station_catalogue_review_screen.dart';
import '../observations/observation_submit_screen.dart';
import '../forecasting/forecasting_center_screen.dart';
import '../account/account_profile_screen.dart';
import '../admin/registration_review_screen.dart';
import '../admin/station_assignment_screen.dart';
import '../admin/station_audit_log_screen.dart';
import '../admin/authority_access_screen.dart';

const _navy = Color(0xFF061B4A);
const _blue = Color(0xFF087CF0);

class MetraHome extends StatefulWidget {
  const MetraHome({super.key, required this.api, this.onSignOut, this.userEmail});
  final MetraApiClient api;
  final Future<void> Function()? onSignOut;
  final String? userEmail;
  @override
  State<MetraHome> createState() => _MetraHomeState();
}
class _MetraHomeState extends State<MetraHome> {
  int _index = 0;
  String? _selectedStationId;
  String? _selectedStationLabel;
  StationCapabilities? _stationCapabilities;
  bool _capabilitiesLoading = false;

  Future<void> _selectStation(String stationId, {String? label}) async {
    setState(() {
      _selectedStationId = stationId;
      _selectedStationLabel = label;
      _stationCapabilities = null;
      _capabilitiesLoading = true;
    });
    try {
      final capabilities = await widget.api.getStationCapabilities(stationId);
      if (!mounted || _selectedStationId != stationId) return;
      setState(() {
        _stationCapabilities = capabilities;
        _capabilitiesLoading = false;
      });
    } catch (_) {
      if (!mounted || _selectedStationId != stationId) return;
      setState(() {
        _stationCapabilities = null;
        _capabilitiesLoading = false;
      });
    }
  }

  Widget _permissionGate({
    required List<String> anyPermissionCodes,
    required String title,
    required Widget child,
  }) {
    if (_selectedStationId == null) {
      return _InformationPage(
        icon: Icons.location_on_outlined,
        title: title,
        message: 'اختر محطة أولاً للتحقق من صلاحياتك الفعلية على هذه المحطة.',
      );
    }
    if (_capabilitiesLoading) {
      return const Center(child: CircularProgressIndicator());
    }
    final capabilities = _stationCapabilities;
    if (capabilities == null) {
      return const _InformationPage(
        icon: Icons.lock_outline,
        title: 'تعذر التحقق من الصلاحيات',
        message: 'لم يتمكن التطبيق من جلب صلاحيات المحطة من الخادم. أُخفيت الوظيفة احترازياً؛ أعد اختيار المحطة أو تحقق من الاتصال.',
      );
    }
    if (!anyPermissionCodes.any(capabilities.allows)) {
      return const _InformationPage(
        icon: Icons.lock_outline,
        title: 'لا توجد صلاحية لهذه الوظيفة',
        message: 'لم يمنح الخادم حسابك أياً من الصلاحيات المطلوبة لهذه الوظيفة على المحطة المحددة.',
      );
    }
    return child;
  }

  @override
  Widget build(BuildContext context) {
    final pages = [
      _HomeOverview(
        capabilities: _stationCapabilities,
        capabilitiesLoading: _capabilitiesLoading,
        selectedStationId: _selectedStationId,
        selectedStationLabel: _selectedStationLabel,
        onOpenStations: () => setState(() => _index = 1),
        onOpenForecasting: () => setState(() => _index = 5),
        onOpenEntry: () => setState(() => _index = 3),
        onOpenReview: () => setState(() => _index = 2),
        onOpenOps: () => setState(() => _index = 4),
      ),
      StationDirectoryScreen(
        api: widget.api,
        selectedStationId: _selectedStationId,
        onStationSelected: (id) => _selectStation(id),
        onStationItemSelected: (station) => _selectStation(
          station.id,
          label: formatSelectedStationLabel(station),
        ),
      ),

      _permissionGate(
        anyPermissionCodes: const [
          'observation.review',
          'observation.approve',
          'observation.return_for_correction',
          'observation.submit',
        ],
        title: 'الرصدات والمراجعة',
        child: ObservationReviewScreen(
          api: widget.api,
          stationId: _selectedStationId ?? '',
          capabilities: _stationCapabilities,
        ),
      ),
      _permissionGate(
        anyPermissionCodes: const ['observation.create'],
        title: 'إدخال نشرة',
        child: ObservationSubmitScreen(api: widget.api, stationId: _selectedStationId ?? ''),
      ),
      const _InformationPage(
        icon: Icons.lock_outline,
        title: 'الصيانة والدعم',
        message: 'لم تُربط هذه الوحدة بعد بقدرات خادمية موثقة لعرضها حسب الدور. تبقى جميع عملياتها محمية على الخادم.',
      ),
      ForecastingCenterScreen(api: widget.api),
      MetraAccountProfileScreen(
        email: widget.userEmail,
        onSignOut: widget.onSignOut,
        loadAccountStatus: widget.api.getMyRegistrationStatus,
      ),
      _MoreMenuPage(
        selectedStationId: _selectedStationId,
        capabilities: _stationCapabilities,
        capabilitiesLoading: _capabilitiesLoading,
        onReview: () => setState(() => _index = 2),
        onDailyEntry: () => setState(() => _index = 3),
        onReturnedObservations: () => setState(() => _index = 2),
        onRegistrationReview: () {
          final stationId = _selectedStationId;
          final capabilities = _stationCapabilities;
          if (stationId == null || capabilities == null) return;
          Navigator.of(context).push(MaterialPageRoute<void>(
            builder: (_) => RegistrationReviewScreen(
              api: widget.api,
              stationId: stationId,
              allowStationStage: capabilities.allows('registrations.station.approve'),
              allowSystemStage: capabilities.allows('registrations.system.approve'),
            ),
          ));
        },
        onStationAssignments: () {
          final stationId = _selectedStationId;
          if (stationId == null) return;
          Navigator.of(context).push(MaterialPageRoute<void>(
            builder: (_) => StationAssignmentScreen(api: widget.api, stationId: stationId),
          ));
        },
        onStationAuditLog: () {
          final stationId = _selectedStationId;
          if (stationId == null) return;
          Navigator.of(context).push(MaterialPageRoute<void>(
            builder: (_) => StationAuditLogScreen(api: widget.api, stationId: stationId),
          ));
        },
        onCatalogueReview: () {
          Navigator.of(context).push(MaterialPageRoute<void>(
            builder: (_) => StationCatalogueReviewScreen(
              api: widget.api,
              stationId: _selectedStationId ?? '',
            ),
          ));
        },
        onAuthorityAccess: () {
          Navigator.of(context).push(MaterialPageRoute<void>(
            builder: (_) => AuthorityAccessScreen(api: widget.api),
          ));
        },
        onSettings: () => setState(() => _index = 6),
      ),
    ];
    return Directionality(textDirection: TextDirection.rtl, child: Scaffold(
      appBar: AppBar(backgroundColor: _navy, foregroundColor: Colors.white,
        title: const Text('METRA 2027'),
        actions: [Padding(padding: const EdgeInsetsDirectional.only(end: 16),
          child: Center(child: Text('منصة الأرصاد', style: TextStyle(color: Colors.white.withValues(alpha: .78), fontSize: 12))))]),
      body: MetraAdaptiveNavigation(
        selectedIndex: switch (_index) {
          0 => 0,
          1 => 1,
          3 => 2,
          5 => 3,
          _ => 4,
        },
        onDestinationSelected: (value) => setState(() {
          _index = switch (value) {
            0 => 0,
            1 => 1,
            2 => 3,
            3 => 5,
            _ => 7,
          };
        }),
        destinations: const [
          NavigationDestination(icon: Icon(Icons.home_outlined), selectedIcon: Icon(Icons.home), label: 'الرئيسية'),
          NavigationDestination(icon: Icon(Icons.map_outlined), selectedIcon: Icon(Icons.map), label: 'المحطات'),
          NavigationDestination(icon: Icon(Icons.edit_note_outlined), selectedIcon: Icon(Icons.edit_note), label: 'إدخال'),
          NavigationDestination(icon: Icon(Icons.cloud_outlined), selectedIcon: Icon(Icons.cloud), label: 'التنبؤ'),
          NavigationDestination(icon: Icon(Icons.grid_view_outlined), selectedIcon: Icon(Icons.grid_view), label: 'المزيد'),
        ],
        child: IndexedStack(index: _index, children: pages),
      ),
    ));
  }
}
class _MoreMenuPage extends StatelessWidget {
  const _MoreMenuPage({
    required this.selectedStationId,
    required this.capabilities,
    required this.capabilitiesLoading,
    required this.onReview,
    required this.onDailyEntry,
    required this.onReturnedObservations,
    required this.onRegistrationReview,
    required this.onStationAssignments,
    required this.onStationAuditLog,
    required this.onCatalogueReview,
    required this.onAuthorityAccess,
    required this.onSettings,
  });

  final String? selectedStationId;
  final StationCapabilities? capabilities;
  final bool capabilitiesLoading;
  final VoidCallback onReview;
  final VoidCallback onDailyEntry;
  final VoidCallback onReturnedObservations;
  final VoidCallback onRegistrationReview;
  final VoidCallback onStationAssignments;
  final VoidCallback onStationAuditLog;
  final VoidCallback onCatalogueReview;
  final VoidCallback onAuthorityAccess;
  final VoidCallback onSettings;

  @override
  Widget build(BuildContext context) {
    final canReview = capabilities?.allows('observation.review') == true;
    final canApprove = capabilities?.allows('observation.approve') == true;
    final canReturn = capabilities?.allows('observation.return_for_correction') == true;
    final canCreate = capabilities?.allows('observation.create') == true;
    final canSubmit = capabilities?.allows('observation.submit') == true;
    final canReviewStationRegistration =
        capabilities?.allows('registrations.station.approve') == true;
    final canReviewSystemRegistration =
        capabilities?.allows('registrations.system.approve') == true;
    final canManageStationUsers =
        capabilities?.allows('users.station.manage') == true &&
        capabilities?.allows('users.station.view') == true;
    final canViewStationUsers = capabilities?.allows('users.station.view') == true;
    final canReviewCatalogue = capabilities?.allows('stations.catalogue.review') == true;

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        const Text('المزيد', style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold)),
        const SizedBox(height: 12),
        if (selectedStationId == null)
          const _InformationPage(
            icon: Icons.location_on_outlined,
            title: 'اختر محطة العمل',
            message: 'لا تظهر وظائف الرصد والمراجعة قبل اختيار محطة والتحقق من الصلاحيات الفعلية من الخادم.',
          )
        else if (capabilitiesLoading)
          const Center(child: Padding(
            padding: EdgeInsets.all(24),
            child: CircularProgressIndicator(),
          ))
        else if (capabilities == null)
          const _InformationPage(
            icon: Icons.lock_outline,
            title: 'الصلاحيات غير متاحة',
            message: 'تعذر جلب قدرات المحطة من الخادم. أُخفيت الوظائف المحمية حتى نجاح التحقق.',
          )
        else ...[
          if (canReview || canApprove || canReturn)
            _ActionCard(
              icon: Icons.fact_check_outlined,
              title: 'مراجعة الرصدات',
              description: 'تظهر لأن الخادم أكد صلاحية مراجعة أو اعتماد أو إرجاع الرصدات لهذه المحطة.',
              onTap: onReview,
            ),
          if (canSubmit)
            _ActionCard(
              icon: Icons.assignment_returned_outlined,
              title: 'النشرات المُرجَعة لي',
              description: 'عرض النشرات التي أعادها المراجع إليك وتصحيحها وإعادة تقديمها.',
              onTap: onReturnedObservations,
            ),
          if (canReviewStationRegistration || canReviewSystemRegistration)
            _ActionCard(
              icon: Icons.person_add_alt_1_outlined,
              title: 'مراجعة طلبات التسجيل',
              description: canReviewStationRegistration && canReviewSystemRegistration
                  ? 'مراجعة مرحلتي المحطة والاعتماد النظامي حسب صلاحياتك.'
                  : canReviewStationRegistration
                      ? 'مراجعة طلبات الانضمام في مرحلة المحطة.'
                      : 'مراجعة الطلبات في مرحلة الاعتماد النظامي فقط.',
              onTap: onRegistrationReview,
            ),
          if (canReviewCatalogue)
            _ActionCard(
              icon: Icons.fact_check_outlined,
              title: 'مراجعة دليل المحطات',
              description: 'مراجعة المحطات المعلّقة واعتمادها أو رفضها أو طلب تعديلها وفق نطاق الجهة.',
              onTap: onCatalogueReview,
            ),
          if (canManageStationUsers)
            _ActionCard(
              icon: Icons.manage_accounts_outlined,
              title: 'إدارة تعيينات المحطة',
              description: 'عرض المستخدمين وطلبات تعيين الراصدين ومدققي المحطة ومراجعتها وإلغاؤها ضمن نطاق المحطة.',
              onTap: onStationAssignments,
            ),
          if (canViewStationUsers)
            _ActionCard(
              icon: Icons.history_outlined,
              title: 'سجل تدقيق المحطة',
              description: 'قراءة أحداث المحطة والتعيينات ضمن النطاق المخوّل.',
              onTap: onStationAuditLog,
            ),
          if (canCreate) ...[
            if (canReview || canApprove || canReturn)
              const SizedBox(height: 10),
            _ActionCard(
              icon: Icons.edit_note_outlined,
              title: 'إدخال نشرة',
              description: 'تظهر لأن الخادم أكد صلاحية إنشاء الرصدات لهذه المحطة.',
              onTap: onDailyEntry,
            ),
          ],
          if (!canReview && !canApprove && !canReturn && !canCreate && !canSubmit &&
              !canReviewStationRegistration && !canReviewSystemRegistration &&
              !canManageStationUsers && !canViewStationUsers && !canReviewCatalogue)
            const _InformationPage(
              icon: Icons.lock_outline,
              title: 'لا توجد وظائف رصد متاحة',
              message: 'لا توجد صلاحيات رصد أو مراجعة فعالة لهذا الحساب على المحطة المحددة.',
            ),
        ],
        const SizedBox(height: 10),
        _ActionCard(
          icon: Icons.admin_panel_settings_outlined,
          title: 'إدارة عضويات وصلاحيات الجهة',
          description: 'تُعرض قوائم المراجعة والتدقيق فقط بعد التحقق من صلاحيات الجهة من الخادم.',
          onTap: onAuthorityAccess,
        ),
        const SizedBox(height: 10),
        _ActionCard(
          icon: Icons.settings_outlined,
          title: 'إعدادات الحساب',
          description: 'بيانات الحساب والجلسة وتسجيل الخروج.',
          onTap: onSettings,
        ),
        const SizedBox(height: 12),
        const Text(
          'تُعرض الوظائف التشغيلية فقط بعد تأكيد صلاحياتها من الخادم. الوحدات التي لا تملك عقد API وصلاحيات معتمدة لا تُعرض كوظائف متاحة.',
          style: TextStyle(fontSize: 12, color: Colors.black54),
        ),
      ],
    );
  }
}

class _HomeOverview extends StatelessWidget {
  const _HomeOverview({
    required this.onOpenStations,
    required this.onOpenForecasting,
    required this.onOpenEntry,
    required this.onOpenReview,
    required this.onOpenOps,
    required this.capabilities,
    required this.capabilitiesLoading,
    this.selectedStationId,
    this.selectedStationLabel,
  });
  final VoidCallback onOpenStations;
  final VoidCallback onOpenForecasting;
  final VoidCallback onOpenEntry;
  final VoidCallback onOpenReview;
  final VoidCallback onOpenOps;
  final StationCapabilities? capabilities;
  final bool capabilitiesLoading;
  final String? selectedStationId;
  final String? selectedStationLabel;

  @override
  Widget build(BuildContext context) {
    final canCreate = capabilities?.allows('observation.create') == true;
    final canReview = [
      'observation.review',
      'observation.approve',
      'observation.return_for_correction',
    ].any((permission) => capabilities?.allows(permission) == true);
    return ListView(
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
                  'ذكاء الأرصاد يبدأ من بيانات موثوقة',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 22,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                SizedBox(height: 8),
                Text(
                  'إدخال ومراجعة واعتماد النشرات عبر الخادم مع عزل المحطات وصلاحيات الدور.',
                  style: TextStyle(color: Colors.white70, height: 1.4),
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
                    ? 'لم تُحدد محطة العمل'
                    : 'محطة العمل محددة',
              ),
              subtitle: Text(
                selectedStationId == null
                    ? 'اختر محطة من الدليل للتحقق من الصلاحيات والوظائف المتاحة.'
                    : '${selectedStationLabel ?? selectedStationId} — تُعرض الوظائف وفق الصلاحيات التي يؤكدها الخادم.',
              ),
              trailing: TextButton(
                onPressed: onOpenStations,
                child: Text(selectedStationId == null ? 'اختيار' : 'تغيير'),
              ),
            ),
          ),
          const SizedBox(height: 12),
          if (selectedStationId != null && capabilitiesLoading)
            const Padding(
              padding: EdgeInsets.all(16),
              child: Center(child: CircularProgressIndicator()),
            ),
          if (selectedStationId != null && !capabilitiesLoading && capabilities == null)
            const _InformationPage(
              icon: Icons.lock_outline,
              title: 'تعذر التحقق من صلاحيات المحطة',
              message: 'أُخفيت وظائف الإدخال والمراجعة حتى نجاح التحقق من الخادم.',
            ),
          if (selectedStationId != null && canCreate)
            _QuickNavCard(
              icon: Icons.edit_note_outlined,
              title: 'إدخال نشرة ساعية',
              enabled: true,
              onTap: onOpenEntry,
            ),
          if (selectedStationId != null && canReview)
            _QuickNavCard(
              icon: Icons.fact_check_outlined,
              title: 'مراجعة النشرات',
              enabled: true,
              onTap: onOpenReview,
            ),
          if (selectedStationId != null &&
              !capabilitiesLoading &&
              capabilities != null &&
              !canCreate &&
              !canReview)
            const Padding(
              padding: EdgeInsets.all(16),
              child: Text('لا توجد وظائف رصد أو مراجعة متاحة لهذا الحساب على المحطة المحددة.'),
            ),
          _QuickNavCard(
            icon: Icons.public,
            title: 'مركز التنبؤ الجوي',
            enabled: true,
            onTap: onOpenForecasting,
          ),
          const SizedBox(height: 8),
          const Text(
            'التوقيت التشغيلي UTC فقط. لا تُعرض بيانات وهمية عند غياب الاستجابة.',
            style: TextStyle(color: Colors.blueGrey, fontSize: 12),
          ),
        ],
      );
}

class _QuickNavCard extends StatelessWidget {
  const _QuickNavCard({
    required this.icon,
    required this.title,
    required this.onTap,
    required this.enabled,
  });
  final IconData icon;
  final String title;
  final VoidCallback onTap;
  final bool enabled;

  @override
  Widget build(BuildContext context) => Card(
        child: ListTile(
          leading: Icon(icon, color: enabled ? _blue : Colors.grey),
          title: Text(title),
          subtitle: Text(
            enabled ? 'متاح للمحطة المحددة' : 'يتطلب اختيار محطة أولاً',
          ),
          trailing: const Icon(Icons.chevron_left),
          onTap: onTap,
        ),
      );
}

class _InformationPage extends StatelessWidget {
  const _InformationPage({required this.icon, required this.title, required this.message});
  final IconData icon;
  final String title;
  final String message;

  @override
  Widget build(BuildContext context) => Center(
    child: SingleChildScrollView(
      padding: const EdgeInsets.all(24),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 520),
        child: _StatusCard(icon: icon, title: title, description: message),
      ),
    ),
  );
}
class _StatusCard extends StatelessWidget {
  const _StatusCard({required this.icon, required this.title, required this.description});
  final IconData icon;
  final String title;
  final String description;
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
