import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import '../../core/api/metra_api_client.dart';

class StationDirectoryScreen extends StatefulWidget {
  const StationDirectoryScreen({super.key, required this.api, this.selectedStationId, this.onStationSelected});
  final MetraApiClient api;
  final String? selectedStationId;
  final ValueChanged<String>? onStationSelected;
  @override
  State<StationDirectoryScreen> createState() => _StationDirectoryScreenState();
}
class _StationDirectoryScreenState extends State<StationDirectoryScreen> {
  String? _type;
  bool _showMap = true;
  late Future<List<StationDirectoryItem>> _stations;
  @override
  void initState() { super.initState(); _load(); }
  void _load() { _stations = widget.api.getAllStationDirectory(stationType: _type); }
  @override
  Widget build(BuildContext context) => Column(children: [
    Padding(padding: const EdgeInsets.fromLTRB(12, 12, 12, 4), child: Column(children: [
      Wrap(spacing: 8, children: [
        _chip('الكل', null), _chip('الكلاسيكية', 'classic'),
        _chip('الآلية', 'automatic'), _chip('السينوبتيكية', 'synoptic'),
      ]),
      const SizedBox(height: 8),
      SegmentedButton<bool>(segments: const [
        ButtonSegment(value: true, icon: Icon(Icons.map_outlined), label: Text('الخريطة')),
        ButtonSegment(value: false, icon: Icon(Icons.list_alt), label: Text('القائمة')),
      ], selected: {_showMap}, onSelectionChanged: (v) => setState(() => _showMap = v.first)),
    ])),
    Expanded(child: FutureBuilder<List<StationDirectoryItem>>(future: _stations, builder: (context, snapshot) {
      if (snapshot.connectionState == ConnectionState.waiting) return const Center(child: CircularProgressIndicator());
      if (snapshot.hasError) {
        return _empty(Icons.cloud_off, 'تعذر تحميل دليل المحطات',
          'تحقق من تسجيل الدخول والاتصال بواجهة API.',
          TextButton(onPressed: () => setState(_load), child: const Text('إعادة المحاولة')));
      }
      final rows = snapshot.data ?? const <StationDirectoryItem>[];
      if (rows.isEmpty) return _empty(Icons.location_off, 'لا توجد محطات', 'لا توجد سجلات مطابقة.');
      final located = rows.where((s) => s.hasValidCoordinates).toList();
      if (_showMap) return _map(rows, located);
      return RefreshIndicator(onRefresh: () async => setState(_load),
        child: ListView.separated(padding: const EdgeInsets.all(12), itemCount: rows.length,
          separatorBuilder: (_, __) => const SizedBox(height: 8),
          itemBuilder: (context, i) => _card(rows[i])));
    })),
  ]);
  Widget _map(List<StationDirectoryItem> rows, List<StationDirectoryItem> located) {
    if (located.isEmpty) {
      return _empty(Icons.location_off, 'لا توجد إحداثيات موثقة',
        'يعرض الدليل ${rows.length} محطة، لكن لا توجد إحداثيات صالحة لرسمها. راجع القائمة للتفاصيل.');
    }
    final center = LatLng(
      located.map((s) => s.latitude!).reduce((a,b) => a+b) / located.length,
      located.map((s) => s.longitude!).reduce((a,b) => a+b) / located.length);
    return Stack(children: [
      FlutterMap(options: MapOptions(
        initialCenter: center,
        initialZoom: located.length == 1 ? 6 : 5,
        initialCameraFit: located.length > 1
          ? CameraFit.bounds(
              bounds: LatLngBounds.fromPoints(located
                .map((s) => LatLng(s.latitude!, s.longitude!)).toList()),
              padding: const EdgeInsets.all(48),
            )
          : null,
      ), children: [
        TileLayer(urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
          userAgentPackageName: 'org.metra.metra2027'),
        MarkerLayer(markers: located.map((station) => Marker(
          point: LatLng(station.latitude!, station.longitude!), width: 48, height: 58,
          alignment: Alignment.topCenter,
          child: Tooltip(message: '${station.nameArabic} • ${station.localCode}',
            child: GestureDetector(
              onTap: widget.onStationSelected == null ? null : () => widget.onStationSelected!(station.id),
              child: Icon(station.stationType == 'classic' ? Icons.cell_tower : Icons.sensors,
                size: 38, color: station.stationType == 'classic'
                  ? const Color(0xFF2463B5) : const Color(0xFF16835D)),
            )),
        )).toList()),
        const RichAttributionWidget(attributions: [TextSourceAttribution('OpenStreetMap contributors')]),
      ]),
      PositionedDirectional(start: 12, top: 12, child: Card(child: Padding(
        padding: const EdgeInsets.all(10), child: Column(crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _legend(Icons.cell_tower, const Color(0xFF2463B5), 'كلاسيكية'),
            _legend(Icons.sensors, const Color(0xFF16835D), 'آلية / أخرى'),
            const SizedBox(height: 4),
            Text('المعروضة: ${located.length} من ${rows.length}',
              style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12)),
            if (located.length != rows.length)
              Text('بلا إحداثيات: ${rows.length-located.length}', style: const TextStyle(fontSize: 11)),
          ],
        ),
      ))),
      PositionedDirectional(end: 12, bottom: 12, child: FloatingActionButton.small(
        heroTag: 'refresh-station-map', onPressed: () => setState(_load), child: const Icon(Icons.refresh))),
    ]);
  }
  Widget _legend(IconData icon, Color color, String label) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 2), child: Row(mainAxisSize: MainAxisSize.min,
      children: [Icon(icon, color: color, size: 19), const SizedBox(width: 6), Text(label)]));
  Widget _chip(String label, String? value) => ChoiceChip(label: Text(label),
    selected: _type == value, onSelected: (_) => setState(() { _type = value; _load(); }));
  Widget _card(StationDirectoryItem station) {
    final classic = station.stationType == 'classic';
    final type = classic ? 'كلاسيكية' : station.stationType == 'automatic' ? 'آلية' : 'سينوبتيكية';
    final approval = station.approvalStatus == 'approved' ? 'معتمدة' :
      station.approvalStatus == 'pending' ? 'بانتظار الاعتماد' : station.approvalStatus;
    final operation = station.operationalStatus == 'unverified' ? 'غير متحقق منها' : station.operationalStatus;
    final coords = station.hasValidCoordinates ? 'إحداثيات صالحة' : station.hasCoordinates ? 'إحداثيات غير صالحة — لن تظهر على الخريطة' : 'لا توجد إحداثيات موثقة';
    return Card(elevation: 0, child: ListTile(
      selected: station.id == widget.selectedStationId,
      onTap: widget.onStationSelected == null ? null : () => widget.onStationSelected!(station.id),
      leading: CircleAvatar(backgroundColor: classic ? const Color(0xFFEAF2FF) : const Color(0xFFE7F8F2),
        child: Icon(classic ? Icons.cell_tower : Icons.sensors,
          color: classic ? const Color(0xFF2463B5) : const Color(0xFF16835D))),
      title: Text(station.nameArabic, style: const TextStyle(fontWeight: FontWeight.bold)),
      subtitle: Text('$type • ${station.localCode}\\n$approval • $operation\\n$coords'),
      isThreeLine: true,
      trailing: Row(mainAxisSize: MainAxisSize.min, children: [
        IconButton(
          tooltip: 'تفاصيل المحطة',
          onPressed: () => _showStationDetails(station),
          icon: const Icon(Icons.info_outline),
        ),
        if (widget.onStationSelected != null)
          Icon(station.id == widget.selectedStationId ? Icons.check_circle : Icons.chevron_left),
      ])));
  }

  void _showStationDetails(StationDirectoryItem station) {
    final coordinates = station.hasValidCoordinates
        ? '${station.latitude!.toStringAsFixed(5)}, ${station.longitude!.toStringAsFixed(5)}'
        : 'غير متاحة أو غير صالحة';
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (context) => Directionality(
        textDirection: TextDirection.rtl,
        child: SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 28),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(station.nameArabic,
                    style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.bold)),
                const SizedBox(height: 4),
                Text(station.nameEnglish, style: Theme.of(context).textTheme.bodyMedium),
                const Divider(height: 24),
                _detailRow('الرمز المحلي', station.localCode),
                _detailRow('معرّف WMO', station.wmoStationId ?? 'غير متوفر'),
                _detailRow('نوع المحطة', _stationTypeLabel(station.stationType)),
                _detailRow('الارتفاع عن سطح البحر', station.elevationM == null
                    ? 'غير متوفر' : '${station.elevationM!.toStringAsFixed(1)} م'),
                _detailRow('الإحداثيات', coordinates),
                _detailRow('مصدر الإحداثيات', station.coordinateSource ?? 'غير موثق'),
                _detailRow('دقة الإحداثيات', station.coordinateAccuracyM == null
                    ? 'غير متوفرة' : '${station.coordinateAccuracyM!.toStringAsFixed(1)} م'),
                _detailRow('حالة الاعتماد', _approvalLabel(station.approvalStatus)),
                _detailRow('الحالة التشغيلية', _operationLabel(station.operationalStatus)),
                const SizedBox(height: 8),
                const Text(
                  'هذه بيانات دليل المحطات. لا تمثل قياسات جوية لحظية أو حالة اتصال أجهزة الرصد.',
                  style: TextStyle(color: Color(0xFF64748B), height: 1.5),
                ),
                const SizedBox(height: 16),
                SizedBox(
                  width: double.infinity,
                  child: OutlinedButton.icon(
                    onPressed: () {
                      Navigator.of(context).pop();
                      _showStationUsers(station);
                    },
                    icon: const Icon(Icons.groups_outlined),
                    label: const Text('عرض مستخدمي المحطة'),
                  ),
                ),
                const SizedBox(height: 8),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton.tonalIcon(
                    onPressed: () {
                      Navigator.of(context).pop();
                      _showStationRegistrationRequests(station);
                    },
                    icon: const Icon(Icons.how_to_reg_outlined),
                    label: const Text('طلبات تسجيل المستخدمين'),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  void _showStationRegistrationRequests(StationDirectoryItem station) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => _StationRegistrationRequestsSheet(
        api: widget.api,
        station: station,
      ),
    );
  }

  void _showStationUsers(StationDirectoryItem station) {
    final users = widget.api.getStationUsers(station.id);
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (sheetContext) => Directionality(
        textDirection: TextDirection.rtl,
        child: SafeArea(
          child: SizedBox(
            height: MediaQuery.sizeOf(sheetContext).height * 0.78,
            child: Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 8, 20, 12),
                  child: Row(
                    children: [
                      const Icon(Icons.groups_outlined),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          'مستخدمو ${station.nameArabic}',
                          style: Theme.of(sheetContext).textTheme.titleMedium,
                        ),
                      ),
                    ],
                  ),
                ),
                const Divider(height: 1),
                Expanded(
                  child: FutureBuilder<List<Map<String, dynamic>>>(
                    future: users,
                    builder: (context, snapshot) {
                      if (snapshot.connectionState == ConnectionState.waiting) {
                        return const Center(child: CircularProgressIndicator());
                      }
                      if (snapshot.hasError) {
                        final error = snapshot.error;
                        final message = error is MetraApiException &&
                                error.statusCode == 403
                            ? 'لا يملك حسابك صلاحية عرض مستخدمي هذه المحطة.'
                            : error is MetraApiException &&
                                    error.statusCode == 401
                                ? 'انتهت الجلسة. سجّل الدخول مجدداً.'
                                : 'تعذر تحميل قائمة المستخدمين. حاول مجدداً.';
                        return Center(
                          child: Padding(
                            padding: const EdgeInsets.all(24),
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const Icon(Icons.lock_outline, size: 40),
                                const SizedBox(height: 12),
                                Text(message, textAlign: TextAlign.center),
                                const SizedBox(height: 12),
                                OutlinedButton.icon(
                                  onPressed: () {
                                    Navigator.of(sheetContext).pop();
                                    _showStationUsers(station);
                                  },
                                  icon: const Icon(Icons.refresh),
                                  label: const Text('إعادة المحاولة'),
                                ),
                              ],
                            ),
                          ),
                        );
                      }
                      final rows = snapshot.data ?? const [];
                      if (rows.isEmpty) {
                        return const Center(
                          child: Text('لا يوجد مستخدمون مسجلون لهذه المحطة.'),
                        );
                      }
                      return ListView.separated(
                        padding: const EdgeInsets.all(12),
                        itemCount: rows.length,
                        separatorBuilder: (_, __) => const SizedBox(height: 6),
                        itemBuilder: (context, index) =>
                            _stationUserCard(rows[index]),
                      );
                    },
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _stationUserCard(Map<String, dynamic> user) {
    final name = [
      user['first_name'],
      user['father_name'],
      user['last_name'],
    ].whereType<String>().map((value) => value.trim())
        .where((value) => value.isNotEmpty).join(' ');
    final role = user['role_name_ar'] ?? user['assignment_role_code'] ?? '';
    final assignment = _userStatus(user['assignment_status']);
    final account = _userStatus(user['account_state']);
    final phone = user['phone'] is String ? (user['phone'] as String).trim() : '';
    final details = [
      if (role.toString().isNotEmpty) role.toString(),
      if (assignment.isNotEmpty) 'التكليف: $assignment',
      if (account.isNotEmpty) 'الحساب: $account',
      if (phone.isNotEmpty) phone,
    ].join(' • ');
    return Card(
      elevation: 0,
      child: ListTile(
        leading: const CircleAvatar(
          child: Icon(Icons.person_outline),
        ),
        title: Text(name.isEmpty ? 'مستخدم' : name),
        subtitle: details.isEmpty ? null : Text(details),
        isThreeLine: details.contains(' • '),
      ),
    );
  }

  String _userStatus(dynamic value) {
    if (value is! String || value.isEmpty) return '';
    return switch (value) {
      'approved' => 'معتمد',
      'pending' => 'بانتظار الموافقة',
      'rejected' => 'مرفوض',
      'revoked' => 'ملغى',
      'active' => 'فعال',
      'suspended' => 'موقوف',
      'disabled' => 'معطل',
      _ => value,
    };
  }

  Widget _detailRow(String label, String value) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 6),
    child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
      SizedBox(width: 132, child: Text(label, style: const TextStyle(color: Color(0xFF64748B)))),
      Expanded(child: Text(value, style: const TextStyle(fontWeight: FontWeight.w600))),
    ]),
  );

  String _stationTypeLabel(String type) => switch (type) {
    'classic' => 'كلاسيكية',
    'automatic' => 'آلية',
    'synoptic' => 'سينوبتيكية',
    _ => type,
  };

  String _approvalLabel(String status) => switch (status) {
    'approved' => 'معتمدة',
    'pending' => 'بانتظار الاعتماد',
    _ => status,
  };

  String _operationLabel(String status) => switch (status) {
    'active' => 'فعالة',
    'inactive' => 'غير فعالة',
    'unverified' => 'غير متحقق منها',
    _ => status,
  };

  Widget _empty(IconData icon, String title, String detail, [Widget? action]) =>
    Center(child: Padding(padding: const EdgeInsets.all(24), child: Column(mainAxisSize: MainAxisSize.min, children: [
      Icon(icon, size: 42), const SizedBox(height: 12),
      Text(title, style: const TextStyle(fontWeight: FontWeight.bold)),
      const SizedBox(height: 6), Text(detail, textAlign: TextAlign.center),
      if (action != null) action,
    ])));
}


class _StationRegistrationRequestsSheet extends StatefulWidget {
  const _StationRegistrationRequestsSheet({
    required this.api,
    required this.station,
  });

  final MetraApiClient api;
  final StationDirectoryItem station;

  @override
  State<_StationRegistrationRequestsSheet> createState() =>
      _StationRegistrationRequestsSheetState();
}

class _StationRegistrationRequestsSheetState
    extends State<_StationRegistrationRequestsSheet> {
  late Future<List<Map<String, dynamic>>> _requests;

  @override
  void initState() {
    super.initState();
    _load();
  }

  void _load() {
    _requests = widget.api.getStationRegistrationRequests(widget.station.id);
  }

  Future<void> _refresh() async {
    setState(_load);
    await _requests;
  }

  @override
  Widget build(BuildContext context) => Directionality(
        textDirection: TextDirection.rtl,
        child: SafeArea(
          child: SizedBox(
            height: MediaQuery.sizeOf(context).height * 0.82,
            child: Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 8, 20, 12),
                  child: Row(
                    children: [
                      const Icon(Icons.how_to_reg_outlined),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          'طلبات التسجيل • ${widget.station.nameArabic}',
                          style: Theme.of(context).textTheme.titleMedium,
                        ),
                      ),
                      IconButton(
                        tooltip: 'تحديث',
                        onPressed: _refresh,
                        icon: const Icon(Icons.refresh),
                      ),
                    ],
                  ),
                ),
                const Divider(height: 1),
                Expanded(
                  child: FutureBuilder<List<Map<String, dynamic>>>(
                    future: _requests,
                    builder: (context, snapshot) {
                      if (snapshot.connectionState == ConnectionState.waiting) {
                        return const Center(child: CircularProgressIndicator());
                      }
                      if (snapshot.hasError) {
                        final error = snapshot.error;
                        final message = error is MetraApiException &&
                                error.statusCode == 403
                            ? 'لا يملك حسابك صلاحية مراجعة طلبات التسجيل لهذه المحطة.'
                            : error is MetraApiException &&
                                    error.statusCode == 401
                                ? 'يلزم تسجيل الدخول لمتابعة الطلبات.'
                                : 'تعذر تحميل طلبات التسجيل. تحقق من الاتصال وحاول مجدداً.';
                        return Center(
                          child: Padding(
                            padding: const EdgeInsets.all(24),
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const Icon(Icons.lock_outline, size: 40),
                                const SizedBox(height: 12),
                                Text(message, textAlign: TextAlign.center),
                                const SizedBox(height: 12),
                                OutlinedButton.icon(
                                  onPressed: _refresh,
                                  icon: const Icon(Icons.refresh),
                                  label: const Text('إعادة المحاولة'),
                                ),
                              ],
                            ),
                          ),
                        );
                      }
                      final rows = snapshot.data ?? const [];
                      if (rows.isEmpty) {
                        return const Center(
                          child: Text('لا توجد طلبات تسجيل بانتظار مراجعة المحطة.'),
                        );
                      }
                      return RefreshIndicator(
                        onRefresh: _refresh,
                        child: ListView.separated(
                          padding: const EdgeInsets.all(12),
                          itemCount: rows.length,
                          separatorBuilder: (_, __) => const SizedBox(height: 8),
                          itemBuilder: (context, index) =>
                              _registrationRequestCard(rows[index]),
                        ),
                      );
                    },
                  ),
                ),
              ],
            ),
          ),
        ),
      );

  Widget _registrationRequestCard(Map<String, dynamic> request) {
    final profile = request['metra_user_profiles'] is Map
        ? Map<String, dynamic>.from(request['metra_user_profiles'] as Map)
        : const <String, dynamic>{};
    final role = request['metra_role_catalogue'] is Map
        ? Map<String, dynamic>.from(request['metra_role_catalogue'] as Map)
        : const <String, dynamic>{};
    final station = request['station_catalogue'] is Map
        ? Map<String, dynamic>.from(request['station_catalogue'] as Map)
        : const <String, dynamic>{};
    final name = [
      profile['first_name'],
      profile['father_name'],
      profile['last_name'],
    ].whereType<String>().map((value) => value.trim())
        .where((value) => value.isNotEmpty).join(' ');
    final roleName = role['name_ar'] ?? request['requested_role_code'] ?? '';
    final stationName = station['name_ar'] ?? widget.station.nameArabic;
    final phone = request['phone_snapshot'] is String
        ? request['phone_snapshot'] as String
        : '';
    final submitted = request['submitted_at'] is String
        ? request['submitted_at'] as String
        : '';
    final requestId = request['id'] is String ? request['id'] as String : '';
    final details = [
      if (roleName.toString().isNotEmpty) 'الدور: $roleName',
      'المحطة: $stationName',
      if (phone.isNotEmpty) 'الهاتف: $phone',
      if (submitted.isNotEmpty) 'تاريخ الطلب: $submitted',
    ].join(' • ');
    return Card(
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Column(
          children: [
            ListTile(
              leading: const CircleAvatar(
                child: Icon(Icons.person_add_alt_1_outlined),
              ),
              title: Text(name.isEmpty ? 'طلب تسجيل جديد' : name),
              subtitle: Text(details),
              isThreeLine: true,
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
              child: Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: requestId.isEmpty
                          ? null
                          : () => _decide(requestId, 'reject'),
                      icon: const Icon(Icons.close),
                      label: const Text('رفض'),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: FilledButton.icon(
                      onPressed: requestId.isEmpty
                          ? null
                          : () => _decide(requestId, 'approve'),
                      icon: const Icon(Icons.check),
                      label: const Text('موافقة'),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _decide(String requestId, String decision) async {
    String note = '';
    if (decision == 'reject') {
      final controller = TextEditingController();
      final result = await showDialog<String>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: const Text('سبب رفض طلب التسجيل'),
          content: TextField(
            controller: controller,
            autofocus: true,
            maxLength: 2000,
            maxLines: 3,
            decoration: const InputDecoration(
              hintText: 'اكتب سبب الرفض بوضوح',
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text('إلغاء'),
            ),
            FilledButton(
              onPressed: () {
                final value = controller.text.trim();
                if (value.isNotEmpty) Navigator.pop(dialogContext, value);
              },
              child: const Text('تأكيد الرفض'),
            ),
          ],
        ),
      );
      controller.dispose();
      if (result == null || result.isEmpty) return;
      note = result;
    } else {
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: const Text('الموافقة على طلب التسجيل'),
          content: const Text(
            'هل تريد الموافقة على طلب إلحاق هذا المستخدم بالمحطة؟',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: const Text('إلغاء'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(dialogContext, true),
              child: const Text('موافقة'),
            ),
          ],
        ),
      );
      if (confirmed != true) return;
    }

    try {
      await widget.api.decideStationRegistrationRequest(
        stationId: widget.station.id,
        requestId: requestId,
        decision: decision,
        note: note,
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('تم إرسال قرار طلب التسجيل')),
      );
      await _refresh();
    } on MetraApiException catch (error) {
      if (!mounted) return;
      final message = error.statusCode == 403
          ? 'ليست لديك صلاحية تنفيذ قرار التسجيل'
          : error.statusCode == 409
              ? 'تغيرت حالة الطلب أو تمت مراجعته مسبقاً'
              : 'تعذر حفظ قرار التسجيل. حاول مجدداً';
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(message)),
      );
    }
  }
}
