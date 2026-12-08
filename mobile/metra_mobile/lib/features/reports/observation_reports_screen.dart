import 'package:flutter/material.dart';

import '../../core/api/metra_api_client.dart';

/// Reporting workspace shell. It intentionally does not fabricate report
/// rows or call undocumented endpoints; live reports remain unavailable until
/// the server exposes an approved reporting contract.
class ObservationReportsScreen extends StatefulWidget {
  const ObservationReportsScreen({super.key, this.initialType = 'كل الأنواع', this.api, this.initialStationId});

  final String initialType;
  final MetraApiClient? api;
  final String? initialStationId;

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

  late String _selectedType = _types.contains(widget.initialType)
      ? widget.initialType
      : _types.first;
  DateTimeRange? _period;
  String? _stationId;
  Future<List<StationDirectoryItem>>? _stationsFuture;
  final TextEditingController _searchController = TextEditingController();
  final Map<String, String?> _filterValues = <String, String?>{};

  @override
  void initState() {
    super.initState();
    _stationId = widget.initialStationId;
    if (widget.api != null) _stationsFuture = widget.api!.getAllStationDirectory();
  }

  @override
  void didUpdateWidget(covariant ObservationReportsScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.initialStationId != widget.initialStationId) {
      _stationId = widget.initialStationId;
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

  String _dateLabel() {
    final period = _period;
    if (period == null) return 'كل الفترات';
    final start = MaterialLocalizations.of(context).formatShortDate(period.start);
    final end = MaterialLocalizations.of(context).formatShortDate(period.end);
    return '$start — $end';
  }

  Future<void> _choosePeriod() async {
    final now = DateTime.now();
    final initial = _period ??
        DateTimeRange(
          start: DateTime(now.year, now.month, 1),
          end: DateTime(now.year, now.month, now.day),
        );
    final selected = await showDateRangePicker(
      context: context,
      firstDate: DateTime(2000),
      lastDate: DateTime(now.year + 1),
      initialDateRange: initial,
      helpText: 'تحديد فترة التقرير',
      saveText: 'تطبيق الفترة',
      cancelText: 'إلغاء',
      confirmText: 'تطبيق',
    );
    if (selected != null && mounted) {
      setState(() => _period = selected);
    }
  }

  List<Widget> _specificFilters() {
    Widget select(String label, List<String> values) => Padding(
      padding: const EdgeInsets.only(top: 12),
      child: DropdownButtonFormField<String>(
        enabled: false,
        decoration: InputDecoration(
          labelText: label,
          border: const OutlineInputBorder(),
        ),
        value: values.contains(_filterValues[label]) ? _filterValues[label] : null,
        hint: const Text('الكل'),
        items: values.map((value) =>
          DropdownMenuItem(value: value, child: Text(value))).toList(),
        onChanged: null,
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
        select('النطاق الساعي UTC', ['كل الساعات', ...List.generate(24, (i) => i.toString().padLeft(2, '0'))]),
        select('المتغير المناخي', ['الحرارة', 'نقطة الندى', 'الرطوبة', 'سرعة الرياح', 'الضغط', 'السطوع الشمسي']),
      ];
    }
    if (_selectedType == 'المناخ الساعي') {
      return [
        select('ساعة الرصد UTC', ['كل الساعات', ...List.generate(24, (i) => i.toString().padLeft(2, '0'))]),
        select('حالة الاعتماد', ['الكل', 'مسودة', 'مرسل', 'معتمد', 'مرفوض']),
      ];
    }
    if (_selectedType == 'الأمطار') {
      return [
        select('المحافظة', ['كل المحافظات']),
        select('فئة كمية الهطول', ['كل الكميات', 'منخفضة', 'متوسطة', 'عالية']),
        select('حالة البيانات', ['جميع البيانات', 'متوفرة', 'مفقودة', 'محسوبة']),
      ];
    }
    if (_selectedType == 'حرارة التربة') {
      return [
        select('عمق القياس', ['كل الأعماق', '5 سم', '10 سم', '20 سم', '50 سم']),
        select('ساعة الرصد UTC', ['كل الساعات', ...List.generate(24, (i) => i.toString().padLeft(2, '0'))]),
      ];
    }
    if (_selectedType == 'الظواهر الجوية') {
      return [
        select('نوع الظاهرة', ['كل الظواهر', 'مطر', 'ثلج', 'برد', 'ضباب', 'عاصفة']),
        select('الشدة', ['كل الشدات', 'خفيفة', 'متوسطة', 'شديدة']),
      ];
    }
    if (_selectedType == 'الرصد الساعي' || _selectedType == 'الرصد اليومي' || _selectedType == 'الرصد الزراعي') {
      return [
        select('حالة الاعتماد', ['الكل', 'مسودة', 'مرسل', 'معتمد', 'مرفوض']),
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
                          style: TextStyle(
                            fontSize: 20,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  const Text(
                    'اختر نوع التقرير لمعاينة حقوله. البحث والفترة والمحطة وعوامل التصفية والتصدير ستُفعّل بعد توفير واجهة التقارير المعتمدة.',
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
                        .map((type) => DropdownMenuItem(
                              value: type,
                              child: Text(type),
                            ))
                        .toList(growable: false),
                    onChanged: (value) {
                      if (value != null) setState(() => _selectedType = value);
                    },
                  ),
                  const SizedBox(height: 12),
                  OutlinedButton.icon(
                    onPressed: null,
                    icon: const Icon(Icons.date_range_outlined),
                    label: Text(_dateLabel()),
                  ),
                  if (_period != null)
                    Align(
                      alignment: AlignmentDirectional.centerStart,
                      child: TextButton.icon(
                        onPressed: null,
                        icon: const Icon(Icons.clear),
                        label: const Text('مسح الفترة'),
                      ),
                    ),
                  const SizedBox(height: 12),
                  TextFormField(
                    enabled: false,
                    controller: _searchController,
                    decoration: const InputDecoration(
                      labelText: 'بحث باسم المحطة أو الرمز أو ملاحظة (بانتظار مصدر النتائج)',
                      prefixIcon: Icon(Icons.search),
                      border: OutlineInputBorder(),
                    ),
                    onChanged: (_) => setState(() {}),
                  ),
                  const SizedBox(height: 12),
                  if (widget.api != null)
                    FutureBuilder<List<StationDirectoryItem>>(
                      future: _stationsFuture,
                      builder: (context, snapshot) {
                        final stations = snapshot.data ?? const <StationDirectoryItem>[];
                        return DropdownButtonFormField<String>(
                          enabled: false,
                          value: stations.any((station) => station.id == _stationId)
                              ? _stationId
                              : null,
                          isExpanded: true,
                          decoration: const InputDecoration(
                            labelText: 'المحطة',
                            border: OutlineInputBorder(),
                          ),
                          hint: const Text('جميع المحطات'),
                          items: stations.map((station) => DropdownMenuItem<String>(
                              value: station.id,
                              child: Text('${station.nameArabic} — ${station.localCode}'),
                            )).toList(),
                          onChanged: (value) => setState(() => _stationId = value),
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
                        onPressed: null,
                        icon: const Icon(Icons.filter_alt_outlined),
                        label: const Text('تطبيق عوامل التصفية'),
                      ),
                      OutlinedButton.icon(
                        onPressed: null,
                        icon: const Icon(Icons.file_download_outlined),
                        label: const Text('تصدير Excel'),
                      ),
                      OutlinedButton.icon(
                        onPressed: null,
                        icon: const Icon(Icons.picture_as_pdf_outlined),
                        label: const Text('تصدير PDF'),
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
                    'لم يتم العثور ضمن عقود الخادم الحالية على واجهة موثقة لجلب التقارير المعتمدة وأرشفتها. لذلك لا توجد نتائج أو أرقام أو ملفات تصدير معروضة هنا حالياً.',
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
