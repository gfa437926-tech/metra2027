import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/api/metra_api_client.dart';
import '../../core/catalog_integration/local_catalog_record.dart';
import '../../core/catalog_integration/local_catalog_record_store.dart';

/// Reporting workspace. Central reports stay disabled until an approved API
/// contract exists; device-local records are shown separately and station-scoped.
class ObservationReportsScreen extends StatefulWidget {
  const ObservationReportsScreen({
    super.key,
    this.initialType = 'كل الأنواع',
    this.api,
    this.initialStationId,
    this.localStore,
  });

  final String initialType;
  final MetraApiClient? api;
  final String? initialStationId;
  final LocalCatalogRecordStore? localStore;

  @override
  State<ObservationReportsScreen> createState() =>
      _ObservationReportsScreenState();
}

class _ObservationReportsScreenState extends State<ObservationReportsScreen> {
  static const _types = <String>[
    'كل الأنواع',
    'الرصد الساعي',
    'الرصد اليومي',
    'الأمطار',
    'حرارة التربة',
    'المناخ الساعي',
    'الرصد الزراعي',
    'الظواهر الجوية',
    'التحليل المناخي',
  ];

  static const _soilDepthFields = <String, String>{
    '5 سم': 'soilTemp5cm',
    '10 سم': 'soilTemp10cm',
    '20 سم': 'soilTemp20cm',
    '50 سم': 'soilTemp50cm',
  };

  late String _selectedType = _types.contains(widget.initialType)
      ? widget.initialType
      : _types.first;
  DateTimeRange? _period;
  String? _stationId;
  Future<List<StationDirectoryItem>>? _stationsFuture;
  final TextEditingController _searchController = TextEditingController();
  final Map<String, String?> _filterValues = <String, String?>{};
  late final LocalCatalogRecordStore _localStore;
  late Future<void> _localLoad;
  String? _localStationId;

  @override
  void initState() {
    super.initState();
    _stationId = widget.initialStationId;
    _localStationId = widget.initialStationId;
    _localStore = widget.localStore ?? LocalCatalogRecordStore.instance;
    _localLoad = _localStore.ensureLoaded().then((_) {});
    if (widget.api != null) {
      _stationsFuture = widget.api!.getAllStationDirectory();
    }
  }

  @override
  void didUpdateWidget(covariant ObservationReportsScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.initialStationId != widget.initialStationId) {
      _stationId = widget.initialStationId;
      _localStationId = widget.initialStationId;
    }
    if (oldWidget.api != widget.api) {
      _stationsFuture = widget.api?.getAllStationDirectory();
    }
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _choosePeriod() async {
    final now = DateTime.now();
    final selected = await showDateRangePicker(
      context: context,
      firstDate: DateTime(2000),
      lastDate: DateTime(now.year, now.month, now.day),
      initialDateRange: _period,
      helpText: 'تحديد فترة التقرير',
      saveText: 'اختيار الفترة',
    );
    if (selected != null && mounted) {
      setState(() => _period = selected);
    }
  }

  void _retryLocalStore() {
    setState(() => _localLoad = _localStore.retryLoad().then((_) {}));
  }

  Future<bool> _copyTextToClipboard(
    String text, {
    required String? expectedAccountKey,
  }) async {
    // A clipboard write can complete after the operator switches accounts.
    // Never leave the previous account's local records in the shared clipboard.
    if (_localStore.activeAccountKey != expectedAccountKey) return false;
    try {
      await Clipboard.setData(ClipboardData(text: text));
    } on PlatformException {
      return false;
    }
    if (_localStore.activeAccountKey != expectedAccountKey) {
      // Clear only if our payload is still on the clipboard; preserve anything
      // the operator copied independently while the platform call was pending.
      try {
        final current = await Clipboard.getData('text/plain');
        if (current?.text == text) {
          await Clipboard.setData(const ClipboardData(text: ''));
        }
      } on PlatformException {
        // Fail closed: report that the copy did not remain account-scoped.
      }
      return false;
    }
    return true;
  }

  Future<void> _copyLocalBackup() async {
    final stationId = _stationId ?? _localStationId;
    if (stationId == null || stationId.trim().isEmpty) return;
    final expectedAccountKey = _localStore.activeAccountKey;
    final raw = _localStore.exportJson(
      stationId: stationId,
      query: _searchController.text,
    );
    final copied = await _copyTextToClipboard(
      raw,
      expectedAccountKey: expectedAccountKey,
    );
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          copied
              ? 'نُسخت نسخة JSON للسجلات المحلية المطابقة للمحطة والحساب والبحث.'
              : 'تعذر الوصول إلى الحافظة. حاول مرة أخرى.',
        ),
      ),
    );
  }

  Future<void> _copyLocalCsv() async {
    final stationId = _stationId ?? _localStationId;
    if (stationId == null || stationId.trim().isEmpty) return;
    final expectedAccountKey = _localStore.activeAccountKey;
    try {
      await _localStore.ensureLoaded();
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('تعذر تحميل السجلات المحلية بأمان.')),
      );
      return;
    }
    if (!mounted) return;
    if (_localStore.activeAccountKey != expectedAccountKey) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('تغير الحساب؛ أُلغيت عملية التصدير لحماية البيانات.')),
      );
      return;
    }
    final period = _period;
    final records = _localStore
        .list(
          stationId: stationId,
          formType: _localFormTypeForSelectedType(),
          query: _searchController.text,
        )
        .where((record) {
          if (period != null) {
            final updated = record.updatedAt.toLocal();
            final start = DateTime(
              period.start.year,
              period.start.month,
              period.start.day,
            );
            final endExclusive = DateTime(
              period.end.year,
              period.end.month,
              period.end.day + 1,
            );
            if (updated.isBefore(start) || !updated.isBefore(endExclusive)) {
              return false;
            }
          }
          return _matchesSpecificFilters(record);
        })
        .toList(growable: false);
    if (!mounted) return;
    if (_localStore.activeAccountKey != expectedAccountKey) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('تغير الحساب؛ أُلغيت عملية التصدير لحماية البيانات.')),
      );
      return;
    }
    if (records.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('لا توجد سجلات محلية مطابقة لتصديرها.')),
      );
      return;
    }

    final fieldIds = <String>[];
    for (final record in records) {
      for (final key in record.values.keys) {
        if (!fieldIds.contains(key)) fieldIds.add(key);
      }
    }
    String cell(Object? value) {
      var raw = value == null ? '' : value.toString();
      // Prevent spreadsheet formula execution when local free-text fields are
      // opened in Excel/Calc. Keep ordinary numeric values (including negatives)
      // numeric; neutralize formula prefixes after leading whitespace/control chars.
      final isNumeric = num.tryParse(raw.trim()) != null;
      final formulaPrefix = RegExp(r'^[\s]*[=+\-@]').hasMatch(raw) ||
          raw.startsWith('\t') ||
          raw.startsWith('\r');
      if (formulaPrefix && !isNumeric) raw = "'$raw";
      return '"${raw.replaceAll('"', '""')}"';
    }

    final rows = <List<String>>[
      ['record_id', 'station_id', 'form_type', 'status', 'updated_at', ...fieldIds],
      for (final record in records)
        [
          record.id,
          record.stationId,
          record.formType,
          record.status.name,
          record.updatedAt.toIso8601String(),
          for (final field in fieldIds) record.values[field]?.toString() ?? '',
        ],
    ];
    final csv = '\uFEFF' +
        rows.map((row) => row.map(cell).join(',')).join('\r\n');
    final copied = await _copyTextToClipboard(
      csv,
      expectedAccountKey: expectedAccountKey,
    );
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          copied
              ? 'نُسخت بيانات CSV لـ ${records.length} سجل محلي. هذه ليست تقارير مركزية معتمدة.'
              : 'تعذر الوصول إلى الحافظة. حاول مرة أخرى.',
        ),
      ),
    );
  }

  bool _hasValue(Object? value) =>
      value != null && value.toString().trim().isNotEmpty;

  bool _matchesSpecificFilters(LocalCatalogRecord record) {
    if (_selectedType == 'المناخ الساعي') {
      final hour = _filterValues['ساعة الرصد UTC'];
      if (hour != null && record.values['utcTime']?.toString() != hour) {
        return false;
      }
    }

    if (_selectedType == 'حرارة التربة') {
      final hour = _filterValues['ساعة الرصد UTC'];
      if (hour != null && record.values['utcTime']?.toString() != hour) {
        return false;
      }
      final depth = _filterValues['عمق القياس'];
      final field = _soilDepthFields[depth];
      if (field != null && !_hasValue(record.values[field])) {
        return false;
      }
    }

    if (_selectedType == 'الأمطار') {
      final status = _filterValues['حالة البيانات'];
      if (status != null) {
        final rain = record.values['rainAmount']?.toString().trim();
        final snow = record.values['snowDepth']?.toString().trim();
        final hasMeasuredValue = [rain, snow].any(
          (value) => value != null && value.isNotEmpty && value != '#',
        );
        if (status == 'متوفرة' && !hasMeasuredValue) return false;
        if (status == 'مفقودة' && hasMeasuredValue) return false;
      }
    }

    return true;
  }


  Future<void> _showLocalRecordDetails(LocalCatalogRecord record) async {
    final payload = const JsonEncoder.withIndent('  ').convert({
      'id': record.id,
      'stationId': record.stationId,
      'formType': record.formType,
      'status': record.status.name,
      'updatedAt': record.updatedAt.toIso8601String(),
      'values': record.values,
    });
    await showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text('تفاصيل السجل المحلي — ${record.formType}'),
        content: SingleChildScrollView(
          child: SelectableText(payload, textDirection: TextDirection.ltr),
        ),
        actions: [
          TextButton(
            onPressed: () async {
              final copied = await _copyTextToClipboard(
                payload,
                expectedAccountKey: record.accountKey,
              );
              if (!dialogContext.mounted) return;
              Navigator.of(dialogContext).pop();
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(
                  content: Text(
                    copied
                        ? 'تم نسخ تفاصيل السجل المحلي بصيغة JSON.'
                        : 'تعذر الوصول إلى الحافظة. حاول مرة أخرى.',
                  ),
                ),
              );
            },
            child: const Text('نسخ JSON'),
          ),
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const Text('إغلاق'),
          ),
        ],
      ),
    );
  }

  Widget _localRecordsSection(BuildContext context) {
    final stationId = _stationId ?? _localStationId;
    return Card(
      elevation: 0,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: FutureBuilder<void>(
          future: _localLoad,
          builder: (context, snapshot) {
            if (snapshot.connectionState == ConnectionState.waiting) {
              return const Center(child: CircularProgressIndicator());
            }
            if (snapshot.hasError || _localStore.lastPersistError != null) {
              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('تعذر تحميل السجلات المحلية بأمان.'),
                  TextButton(
                    onPressed: _retryLocalStore,
                    child: const Text('إعادة المحاولة'),
                  ),
                ],
              );
            }
            final accountRecords = _localStore.list(includeArchived: false);
            final localStations = accountRecords
                .map((record) => record.stationId)
                .toSet()
                .toList()
              ..sort();
            final selectedStation =
                stationId != null && localStations.contains(stationId)
                    ? stationId
                    : (_localStationId != null &&
                            localStations.contains(_localStationId)
                        ? _localStationId
                        : null);
            final localFormType = _localFormTypeForSelectedType();
            final period = _period;
            final records = selectedStation == null
                ? const <LocalCatalogRecord>[]
                : _localStore
                    .list(
                      stationId: selectedStation,
                      formType: localFormType,
                      query: _searchController.text,
                    )
                    .where((record) {
                      if (period != null) {
                        // Local records have no common observation-date field.
                        // This period therefore filters their local update time.
                        final updated = record.updatedAt.toLocal();
                        final start = DateTime(
                          period.start.year,
                          period.start.month,
                          period.start.day,
                        );
                        final endExclusive = DateTime(
                          period.end.year,
                          period.end.month,
                          period.end.day + 1,
                        );
                        if (updated.isBefore(start) ||
                            !updated.isBefore(endExclusive)) {
                          return false;
                        }
                      }
                      return _matchesSpecificFilters(record);
                    }).toList(growable: false);
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Expanded(
                      child: Text(
                        'السجلات المحلية على هذا الجهاز',
                        style: TextStyle(fontWeight: FontWeight.bold),
                      ),
                    ),
                    IconButton(
                      tooltip: 'نسخ نسخة JSON محلية',
                      onPressed: _copyLocalBackup,
                      icon: const Icon(Icons.copy_all_outlined),
                    ),
                  ],
                ),
                const Text(
                  'هذه سجلات غير مرسلة وغير معتمدة؛ لا تمثل الأرشيف المركزي.',
                ),
                const SizedBox(height: 10),
                if (_stationId == null && localStations.isNotEmpty)
                  DropdownButtonFormField<String>(
                    key: const ValueKey('reports-local-station'),
                    value: selectedStation,
                    isExpanded: true,
                    decoration: const InputDecoration(
                      labelText: 'المحطة من السجلات المحلية',
                      border: OutlineInputBorder(),
                    ),
                    items: localStations
                        .map(
                          (id) => DropdownMenuItem(
                            value: id,
                            child: Text(id),
                          ),
                        )
                        .toList(),
                    onChanged: (value) =>
                        setState(() => _localStationId = value),
                  ),
                if (selectedStation == null)
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 12),
                    child: Text(
                      'لا توجد سجلات محلية بمحطة محددة لهذا الحساب.',
                    ),
                  ),
                if (selectedStation != null)
                  Text('عدد السجلات المطابقة: ${records.length}'),
                if (selectedStation != null && records.isEmpty)
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 12),
                    child: Text(
                      'لا توجد سجلات محلية مطابقة لهذه المحطة والبحث.',
                    ),
                  ),
                for (final record in records)
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: const Icon(Icons.description_outlined),
                    title: Text(record.formType),
                    subtitle: Text(
                      'المعرّف: ${record.id} · آخر تحديث: ${record.updatedAt.toLocal()} · ${record.values.length} حقول',
                    ),
                    trailing: const Icon(Icons.chevron_left),
                    onTap: () => _showLocalRecordDetails(record),
                  ),
              ],
            );
          },
        ),
      ),
    );
  }

  String? _localFormTypeForSelectedType() => switch (_selectedType) {
        'الأمطار' => 'rainfall',
        'حرارة التربة' => 'soil',
        'المناخ الساعي' => 'hourlyclimate',
        'الرصد الزراعي' => 'agricultural',
        // Server-backed report categories have no matching local catalogue form.
        'الرصد الساعي' ||
        'الرصد اليومي' ||
        'الظواهر الجوية' ||
        'التحليل المناخي' =>
          '__no_local_match__',
        _ => null,
      };

  void _retryStationDirectory() {
    final api = widget.api;
    if (api == null) return;
    // Start the request outside setState: setState callbacks must remain
    // synchronous and must never return a Future.
    final request = api.getAllStationDirectory();
    setState(() {
      _stationsFuture = request;
    });
  }

  Future<void> _applyLocalFilters() async {
    await _localStore.ensureLoaded();
    final stationId = _stationId ?? _localStationId;
    if (stationId == null || stationId.trim().isEmpty) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('حدد محطة لعرض نتائج المرشحات المحلية.')),
      );
      return;
    }
    final period = _period;
    final count = _localStore
        .list(
          stationId: stationId,
          formType: _localFormTypeForSelectedType(),
          query: _searchController.text,
        )
        .where((record) {
          if (period != null) {
            final updated = record.updatedAt.toLocal();
            final start = DateTime(
              period.start.year,
              period.start.month,
              period.start.day,
            );
            final endExclusive = DateTime(
              period.end.year,
              period.end.month,
              period.end.day + 1,
            );
            if (updated.isBefore(start) || !updated.isBefore(endExclusive)) {
              return false;
            }
          }
          return _matchesSpecificFilters(record);
        })
        .length;
    if (!mounted) return;
    setState(() {});
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          'طُبقت المرشحات المحلية: $count سجل مطابق. لا تشمل النتائج الأرشيف المركزي.',
        ),
      ),
    );
  }

  void _clearLocalFilters() {
    _searchController.clear();
    setState(() {
      _period = null;
      _stationId = widget.initialStationId;
      _localStationId = widget.initialStationId;
      _filterValues.clear();
    });
  }

  String _dateLabel() {
    final period = _period;
    if (period == null) return 'كل الفترات';
    final start = MaterialLocalizations.of(context).formatShortDate(period.start);
    final end = MaterialLocalizations.of(context).formatShortDate(period.end);
    return '$start — $end';
  }

  List<Widget> _specificFilters() {
    Widget select(
      String label,
      List<String> values, {
      bool enabled = false,
    }) =>
        Padding(
          padding: const EdgeInsets.only(top: 12),
          child: DropdownButtonFormField<String>(
            key: ValueKey('local-report-filter-$label'),
            decoration: InputDecoration(
              labelText: label,
              helperText: enabled ? null : 'غير متاح حتى تتوفر بيانات/عقد معتمد لهذا المرشح',
              border: const OutlineInputBorder(),
            ),
            value: values.contains(_filterValues[label])
                ? _filterValues[label]
                : null,
            hint: const Text('الكل'),
            items: values
                .map(
                  (value) => DropdownMenuItem(
                    value: value,
                    child: Text(value),
                  ),
                )
                .toList(),
            onChanged: enabled
                ? (value) => setState(() => _filterValues[label] = value)
                : null,
          ),
        );

    if (_selectedType == 'التحليل المناخي') {
      return [
        const SizedBox(height: 12),
        const TextField(
          enabled: false,
          decoration: InputDecoration(
            labelText: 'محطات المقارنة المتعددة',
            prefixIcon: Icon(Icons.compare_arrows),
            border: OutlineInputBorder(),
          ),
        ),
        select(
          'النطاق الساعي UTC',
          List.generate(24, (i) => i.toString().padLeft(2, '0')),
        ),
        select(
          'المتغير المناخي',
          ['الحرارة', 'نقطة الندى', 'الرطوبة', 'سرعة الرياح', 'الضغط', 'السطوع الشمسي'],
        ),
      ];
    }
    if (_selectedType == 'المناخ الساعي') {
      return [
        select(
          'ساعة الرصد UTC',
          ['00', '03', '06', '09', '12', '15', '18', '21'],
          enabled: true,
        ),
        select(
          'حالة الاعتماد',
          ['مسودة', 'مرسل', 'معتمد', 'مرفوض'],
          enabled: false,
        ),
      ];
    }
    if (_selectedType == 'الأمطار') {
      return [
        select('المحافظة', ['كل المحافظات']),
        select('فئة كمية الهطول', ['منخفضة', 'متوسطة', 'عالية']),
        select(
          'حالة البيانات',
          ['متوفرة', 'مفقودة'],
          enabled: true,
        ),
        const Padding(
          padding: EdgeInsets.only(top: 6),
          child: Text(
            'حالة البيانات محلياً تُستنتج فقط من حقلي rainAmount و snowDepth؛ لا يوجد تصنيف كميات أو محافظة محلي معتمد.',
          ),
        ),
      ];
    }
    if (_selectedType == 'حرارة التربة') {
      return [
        select(
          'عمق القياس',
          _soilDepthFields.keys.toList(growable: false),
          enabled: true,
        ),
        select(
          'ساعة الرصد UTC',
          ['00', '06', '12', '18'],
          enabled: true,
        ),
      ];
    }
    if (_selectedType == 'الظواهر الجوية') {
      return [
        select('نوع الظاهرة', ['مطر', 'ثلج', 'برد', 'ضباب', 'عاصفة']),
        select('الشدة', ['خفيفة', 'متوسطة', 'شديدة']),
      ];
    }
    if (_selectedType == 'الرصد الساعي' ||
        _selectedType == 'الرصد اليومي' ||
        _selectedType == 'الرصد الزراعي') {
      return [
        select('حالة الاعتماد', ['مسودة', 'مرسل', 'معتمد', 'مرفوض']),
      ];
    }
    return [];
  }

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: TextDirection.rtl,
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Card(
            elevation: 0,
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Row(
                    children: [
                      Icon(Icons.assessment_outlined, color: Color(0xFF087CF0)),
                      SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          'تقارير الرصد',
                          style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  const Text(
                    'الفترة والبحث والمحطة والمرشحات المعلّمة كمتاحة تطبّق على السجلات المحلية فقط. لا تُرسل هذه الاختيارات إلى الخادم.',
                  ),
                  const SizedBox(height: 16),
                  DropdownButtonFormField<String>(
                    value: _selectedType,
                    isExpanded: true,
                    decoration: const InputDecoration(
                      labelText: 'نوع التقرير',
                      border: OutlineInputBorder(),
                    ),
                    items: _types
                        .map(
                          (type) => DropdownMenuItem(
                            value: type,
                            child: Text(type),
                          ),
                        )
                        .toList(growable: false),
                    onChanged: (value) {
                      if (value != null) {
                        setState(() {
                          _selectedType = value;
                          _filterValues.clear();
                        });
                      }
                    },
                  ),
                  const SizedBox(height: 12),
                  OutlinedButton.icon(
                    onPressed: _choosePeriod,
                    icon: const Icon(Icons.date_range_outlined),
                    label: Text(_dateLabel()),
                  ),
                  if (_period != null)
                    Align(
                      alignment: AlignmentDirectional.centerStart,
                      child: TextButton.icon(
                        onPressed: () => setState(() => _period = null),
                        icon: const Icon(Icons.clear),
                        label: const Text('مسح الفترة'),
                      ),
                    ),
                  const SizedBox(height: 12),
                  TextFormField(
                    enabled: true,
                    controller: _searchController,
                    onChanged: (_) => setState(() {}),
                    decoration: const InputDecoration(
                      labelText: 'بحث في السجلات المحلية فقط',
                      prefixIcon: Icon(Icons.search),
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 12),
                  if (widget.api != null)
                    FutureBuilder<List<StationDirectoryItem>>(
                      future: _stationsFuture,
                      builder: (context, snapshot) {
                        if (snapshot.connectionState == ConnectionState.waiting &&
                            !snapshot.hasData) {
                          return const Padding(
                            padding: EdgeInsets.symmetric(vertical: 12),
                            child: Center(child: CircularProgressIndicator()),
                          );
                        }
                        if (snapshot.hasError) {
                          return Card(
                            elevation: 0,
                            child: ListTile(
                              leading: const Icon(Icons.error_outline),
                              title: const Text('تعذر تحميل دليل المحطات'),
                              subtitle: const Text(
                                'لم يتم تحميل قائمة المحطات؛ لن تُفترض أي محطة أو صلاحية تلقائياً.',
                              ),
                              trailing: TextButton(
                                onPressed: _retryStationDirectory,
                                child: const Text('إعادة المحاولة'),
                              ),
                            ),
                          );
                        }
                        final stations =
                            snapshot.data ?? const <StationDirectoryItem>[];
                        if (stations.isEmpty) {
                          return const ListTile(
                            leading: Icon(Icons.info_outline),
                            title: Text('لا توجد محطات متاحة للاختيار'),
                          );
                        }
                        return DropdownButtonFormField<String>(
                          value: stations.any((station) => station.id == _stationId)
                              ? _stationId
                              : null,
                          isExpanded: true,
                          decoration: const InputDecoration(
                            labelText: 'المحطة',
                            border: OutlineInputBorder(),
                          ),
                          hint: const Text('جميع المحطات'),
                          items: stations
                              .map(
                                (station) => DropdownMenuItem<String>(
                                  value: station.id,
                                  child: Text(
                                    '${station.nameArabic} — ${station.localCode}',
                                  ),
                                ),
                              )
                              .toList(),
                          onChanged: (value) =>
                              setState(() => _stationId = value),
                        );
                      },
                    ),
                  ..._specificFilters(),
                  const SizedBox(height: 12),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      OutlinedButton.icon(
                        key: const Key('reports-copy-local-csv'),
                        onPressed: _copyLocalCsv,
                        icon: const Icon(Icons.table_view_outlined),
                        label: const Text('نسخ CSV للسجلات المحلية'),
                      ),
                      OutlinedButton.icon(
                        onPressed: _applyLocalFilters,
                        icon: const Icon(Icons.filter_alt_outlined),
                        label: const Text('تطبيق عوامل التصفية'),
                      ),
                      Tooltip(
                        message:
                            'غير متاح: لا توجد واجهة API معتمدة للتقارير المركزية أو ملف Excel موثق.',
                        child: Semantics(
                          enabled: false,
                          hint:
                              'تصدير Excel متوقف حتى اعتماد عقد التقرير المركزي.',
                          child: OutlinedButton.icon(
                            key: const Key('reports-export-excel-unavailable'),
                            onPressed: null,
                            icon: const Icon(Icons.file_download_outlined),
                            label: const Text('تصدير Excel'),
                          ),
                        ),
                      ),
                      Tooltip(
                        message:
                            'غير متاح: لا توجد واجهة API معتمدة للتقارير المركزية أو ملف PDF موثق.',
                        child: Semantics(
                          enabled: false,
                          hint:
                              'تصدير PDF متوقف حتى اعتماد عقد التقرير المركزي.',
                          child: OutlinedButton.icon(
                            key: const Key('reports-export-pdf-unavailable'),
                            onPressed: null,
                            icon: const Icon(Icons.picture_as_pdf_outlined),
                            label: const Text('تصدير PDF'),
                          ),
                        ),
                      ),
                      TextButton.icon(
                        onPressed: _clearLocalFilters,
                        icon: const Icon(Icons.restart_alt),
                        label: const Text('إعادة ضبط الاختيارات'),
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
            color: Theme.of(context).colorScheme.surfaceContainerHighest,
            child: const Padding(
              padding: EdgeInsets.all(18),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(Icons.info_outline),
                      SizedBox(width: 8),
                      Text(
                        'مصدر التقارير غير مفعّل',
                        style: TextStyle(fontWeight: FontWeight.bold),
                      ),
                    ],
                  ),
                  SizedBox(height: 10),
                  Text(
                    'لا توجد ضمن عقود الخادم الحالية واجهة موثقة لجلب التقارير المعتمدة وأرشفتها. لذلك لا توجد نتائج أو أرقام أو ملفات تصدير معروضة هنا حالياً.',
                  ),
                  SizedBox(height: 8),
                  Text(
                    'لن تُستخدم السجلات المحفوظة على الجهاز بديلاً عن الأرشيف المركزي، ولن تُعرض بيانات تجريبية على أنها رصدات رسمية.',
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
          _localRecordsSection(context),
          const SizedBox(height: 12),
          const ListTile(
            leading: Icon(Icons.verified_user_outlined),
            title: Text('اعتماد البيانات'),
            subtitle: Text(
              'تعتمد التقارير النهائية على الرصدات التي يجيزها الخادم وصلاحيات الحساب والمحطة.',
            ),
          ),
        ],
      ),
    );
  }
}
