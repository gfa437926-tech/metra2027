import 'package:flutter/material.dart';
import '../../core/api/metra_api_client.dart';

class StationDirectoryScreen extends StatefulWidget {
  const StationDirectoryScreen({
    super.key,
    required this.api,
    this.selectedStationId,
    this.onStationSelected,
    this.initialShowMap = true,
  });
  final MetraApiClient api;
  final String? selectedStationId;
  final ValueChanged<String>? onStationSelected;
  final bool initialShowMap;
  @override
  State<StationDirectoryScreen> createState() => _StationDirectoryScreenState();
}
class _StationDirectoryScreenState extends State<StationDirectoryScreen> {
  String? _type;
  late bool _showMap;
  final TextEditingController _searchController = TextEditingController();
  String _query = '';
  late Future<List<StationDirectoryItem>> _stations;

  @override
  void initState() {
    super.initState();
    _showMap = widget.initialShowMap;
    _load();
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  List<StationDirectoryItem> _filterRows(
    List<StationDirectoryItem> rows,
  ) {
    final query = _query.trim().toLowerCase();
    if (query.isEmpty) return rows;
    return rows.where((station) {
      final searchable = <String>[
        station.nameArabic,
        station.nameEnglish,
        station.localCode,
        station.wmoStationId ?? '',
      ];
      return searchable.any(
        (value) => value.toLowerCase().contains(query),
      );
    }).toList(growable: false);
  }

  void _clearSearch() {
    _searchController.clear();
    setState(() => _query = '');
  }

  @override
  void didUpdateWidget(covariant StationDirectoryScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.api != widget.api) {
      _load();
    }
  }

  void _load() { _stations = widget.api.getAllStationDirectory(stationType: _type); }
  @override
  Widget build(BuildContext context) => Column(children: [
    Padding(padding: const EdgeInsets.fromLTRB(12, 12, 12, 4), child: Column(children: [
      Wrap(spacing: 8, children: [
        _chip('الكل', null), _chip('الكلاسيكية', 'classic'),
        _chip('الآلية', 'automatic'), _chip('السينوبتيكية', 'synoptic'),
      ]),
      const SizedBox(height: 10),
      TextField(
        controller: _searchController,
        textInputAction: TextInputAction.search,
        decoration: InputDecoration(
          labelText: 'بحث في دليل المحطات',
          hintText: 'الاسم أو الرمز المحلي أو معرف WMO',
          prefixIcon: const Icon(Icons.search),
          suffixIcon: _query.isEmpty
              ? null
              : IconButton(
                  key: const Key('station-directory-clear-search'),
                  tooltip: 'مسح البحث',
                  onPressed: _clearSearch,
                  icon: const Icon(Icons.close),
                ),
          border: const OutlineInputBorder(),
          isDense: true,
        ),
        onChanged: (value) => setState(() => _query = value),
      ),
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
      final allRows = snapshot.data ?? const <StationDirectoryItem>[];
      if (allRows.isEmpty) {
        return _empty(
          Icons.location_off,
          'لا توجد محطات',
          'لم يُرجع دليل المحطات أي سجلات متاحة لهذا الحساب.',
        );
      }
      final rows = _filterRows(allRows);
      if (rows.isEmpty) {
        return _empty(
          Icons.search_off,
          'لا توجد نتائج مطابقة',
          'لم يطابق البحث الاسم أو الرمز المحلي أو معرف WMO ضمن المحطات التي يسمح الخادم بعرضها.',
          OutlinedButton.icon(
            onPressed: _clearSearch,
            icon: const Icon(Icons.clear),
            label: const Text('مسح البحث'),
          ),
        );
      }
      final located = rows.where((s) => s.hasValidCoordinates).toList();
      return Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 8, 14, 0),
            child: Align(
              alignment: AlignmentDirectional.centerStart,
              child: Text(
                'المحطات المعروضة: ${rows.length} من ${allRows.length}',
                style: const TextStyle(
                  color: Color(0xFF64748B),
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ),
          Expanded(
            child: _showMap
                ? _map(rows, located)
                : RefreshIndicator(
                    onRefresh: () async => setState(_load),
                    child: ListView.separated(
                      padding: const EdgeInsets.all(12),
                      itemCount: rows.length,
                      separatorBuilder: (_, __) => const SizedBox(height: 8),
                      itemBuilder: (context, i) => _card(rows[i]),
                    ),
                  ),
          ),
        ],
      );
    })),
  ]);
  Widget _map(List<StationDirectoryItem> rows, List<StationDirectoryItem> located) {
    if (located.isEmpty) {
      return _empty(Icons.location_off, 'لا توجد إحداثيات موثقة',
        'يعرض الدليل ${rows.length} محطة، لكن لا توجد إحداثيات صالحة لرسمها. راجع القائمة للتفاصيل.');
    }

    final minLat = located.map((station) => station.latitude!).reduce((a, b) => a < b ? a : b);
    final maxLat = located.map((station) => station.latitude!).reduce((a, b) => a > b ? a : b);
    final minLon = located.map((station) => station.longitude!).reduce((a, b) => a < b ? a : b);
    final maxLon = located.map((station) => station.longitude!).reduce((a, b) => a > b ? a : b);

    return LayoutBuilder(builder: (context, constraints) {
      const inset = 42.0;
      final width = constraints.maxWidth;
      final height = constraints.maxHeight;
      final plotWidth = (width - inset * 2).clamp(1.0, double.infinity).toDouble();
      final plotHeight = (height - inset * 2).clamp(1.0, double.infinity).toDouble();
      Offset pointFor(StationDirectoryItem station) {
        final xRatio = maxLon == minLon ? 0.5 : (station.longitude! - minLon) / (maxLon - minLon);
        final yRatio = maxLat == minLat ? 0.5 : (maxLat - station.latitude!) / (maxLat - minLat);
        return Offset(inset + xRatio * plotWidth, inset + yRatio * plotHeight);
      }

      return Stack(fit: StackFit.expand, children: [
        const CustomPaint(painter: _OfflineCoordinateGridPainter()),
        for (final station in located)
          Positioned(
            left: (pointFor(station).dx - 22).clamp(0.0, (width - 44).clamp(0.0, double.infinity)).toDouble(),
            top: (pointFor(station).dy - 26).clamp(0.0, (height - 52).clamp(0.0, double.infinity)).toDouble(),
            child: Tooltip(
              message: '${station.nameArabic} • ${station.localCode}\n${station.latitude!.toStringAsFixed(5)}, ${station.longitude!.toStringAsFixed(5)}',
              child: InkWell(
                onTap: widget.onStationSelected == null ? null : () => widget.onStationSelected!(station.id),
                borderRadius: BorderRadius.circular(24),
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  Icon(
                    station.stationType == 'classic' ? Icons.cell_tower : Icons.sensors,
                    size: 34,
                    color: station.stationType == 'classic'
                        ? const Color(0xFF2463B5)
                        : const Color(0xFF16835D),
                  ),
                  Container(
                    constraints: const BoxConstraints(maxWidth: 132),
                    padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.94),
                      borderRadius: BorderRadius.circular(6),
                      border: Border.all(color: const Color(0xFFCBD5E1)),
                    ),
                    child: Text(station.localCode.isEmpty ? station.nameArabic : station.localCode,
                      maxLines: 1, overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w600)),
                  ),
                ]),
              ),
            ),
          ),
        PositionedDirectional(start: 12, top: 12, child: Card(child: Padding(
          padding: const EdgeInsets.all(10), child: Column(crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('مخطط إحداثيات محلي', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12)),
              const SizedBox(height: 5),
              _legend(Icons.cell_tower, const Color(0xFF2463B5), 'كلاسيكية'),
              _legend(Icons.sensors, const Color(0xFF16835D), 'آلية / أخرى'),
              const SizedBox(height: 4),
              Text('المعروضة: ${located.length} من ${rows.length}',
                style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 11)),
              if (located.length != rows.length)
                Text('بلا إحداثيات: ${rows.length-located.length}', style: const TextStyle(fontSize: 11)),
              const Text('يعمل دون تحميل خرائط خارجية', style: TextStyle(fontSize: 10, color: Color(0xFF64748B))),
            ],
          ),
        ))),
        PositionedDirectional(end: 12, bottom: 12, child: FloatingActionButton.small(
          heroTag: 'refresh-station-map', onPressed: () => setState(_load), child: const Icon(Icons.refresh))),
      ]);
    });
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
      subtitle: Text('$type • ${station.localCode}\n$approval • $operation\n$coords'),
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
                Row(
                  children: [
                    Expanded(
                      child: Text(station.nameArabic,
                          style: Theme.of(context).textTheme.titleLarge?.copyWith(
                                fontWeight: FontWeight.bold,
                              )),
                    ),
                    IconButton(
                      tooltip: 'إغلاق تفاصيل المحطة',
                      onPressed: () => Navigator.of(context).pop(),
                      icon: const Icon(Icons.close),
                    ),
                  ],
                ),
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
              ],
            ),
          ),
        ),
      ),
    );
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

class _OfflineCoordinateGridPainter extends CustomPainter {
  const _OfflineCoordinateGridPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final background = Paint()..color = const Color(0xFFF4F8FC);
    canvas.drawRect(Offset.zero & size, background);
    final grid = Paint()
      ..color = const Color(0xFFD8E2EE)
      ..strokeWidth = 1;
    const divisions = 6;
    for (var i = 0; i <= divisions; i++) {
      final x = size.width * i / divisions;
      final y = size.height * i / divisions;
      canvas.drawLine(Offset(x, 0), Offset(x, size.height), grid);
      canvas.drawLine(Offset(0, y), Offset(size.width, y), grid);
    }
    final border = Paint()
      ..color = const Color(0xFFB8C7D8)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5;
    canvas.drawRect(Offset.zero & size, border);
  }

  @override
  bool shouldRepaint(covariant _OfflineCoordinateGridPainter oldDelegate) => false;
}
