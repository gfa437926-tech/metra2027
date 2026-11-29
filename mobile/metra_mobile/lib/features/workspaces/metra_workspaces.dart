import 'package:material_ui/material_ui.dart';

import 'workspace_period.dart';

export '../climatol/climatol_workspace_screen.dart';

class _ServiceNotice extends StatelessWidget {
  const _ServiceNotice({required this.title, required this.message});

  final String title;
  final String message;

  @override
  Widget build(BuildContext context) => Card(
    elevation: 0,
    color: const Color(0xFFFFF7E8),
    child: Padding(
      padding: const EdgeInsets.all(14),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(Icons.info_outline, color: Color(0xFF9A6700)),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: const TextStyle(
                    fontWeight: FontWeight.bold,
                    color: Color(0xFF9A6700),
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  message,
                  style: const TextStyle(
                    height: 1.4,
                    color: Color(0xFF7C5E10),
                    fontSize: 13,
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

class RecordsAiWorkspaceScreen extends StatelessWidget {
  const RecordsAiWorkspaceScreen({super.key, required this.stationId});

  final String stationId;

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: TextDirection.rtl,
      child: DefaultTabController(
        length: 3,
        child: Material(
          color: Colors.transparent,
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
                child: Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: Text(
                    'الأرشيف والذكاء الاصطناعي',
                    style: Theme.of(context).textTheme.titleLarge?.copyWith(
                          fontWeight: FontWeight.bold,
                          color: const Color(0xFF061B4A),
                        ),
                  ),
                ),
              ),
              const TabBar(
                labelColor: Color(0xFF061B4A),
                tabs: [
                  Tab(text: 'الأرشيف المصور'),
                  Tab(text: 'مختبر الذكاء الاصطناعي'),
                  Tab(text: 'مقارنة النتائج'),
                ],
              ),
              Expanded(
                child: TabBarView(
                  children: [
                    _ArchiveTab(stationId: stationId),
                    _AiTab(stationId: stationId),
                    _ComparisonTab(stationId: stationId),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ArchiveTab extends StatefulWidget {
  const _ArchiveTab({required this.stationId});
  final String stationId;
  @override
  State<_ArchiveTab> createState() => _ArchiveTabState();
}

class _ArchiveTabState extends State<_ArchiveTab> {
  final _query = TextEditingController();

  @override
  void dispose() {
    _query.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        const _ServiceNotice(
          title: 'خدمة الأرشفة غير متصلة',
          message:
              'لا توجد خدمة تخزين/رفع ملفات معتمدة في API الحالي. لا يتم رفع الصور أو حفظها محلياً.',
        ),
        const SizedBox(height: 12),
        Text('المحطة: ${widget.stationId}'),
        const SizedBox(height: 12),
        TextField(
          controller: _query,
          decoration: const InputDecoration(
            labelText: 'بحث محلي في الواجهة فقط',
            border: OutlineInputBorder(),
            prefixIcon: Icon(Icons.search),
          ),
        ),
        const SizedBox(height: 12),
        Text(
          _query.text.trim().isEmpty
              ? 'لا توجد نتائج — خدمة الأرشفة غير متصلة ولن تُخترع سجلات محلية'
              : 'لا مطابقة محلية — لا مصدر بيانات',
          style: const TextStyle(color: Color(0xFF64748B), height: 1.4),
        ),
      ],
    );
  }
}

class _AiTab extends StatelessWidget {
  const _AiTab({required this.stationId});
  final String stationId;

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        const _ServiceNotice(
          title: 'الذكاء الاصطناعي غير مفعّل',
          message:
              'لا يوجد نموذج أو مسار API معتمد. لن تُعرض نتائج مستنتجة كأنها حقيقية.',
        ),
        const SizedBox(height: 12),
        Text('المحطة: $stationId'),
      ],
    );
  }
}

class _ComparisonTab extends StatelessWidget {
  const _ComparisonTab({required this.stationId});
  final String stationId;

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        const _ServiceNotice(
          title: 'المقارنة غير متاحة',
          message: 'تتطلب سلاسل وأرشيف معتمدين من الخادم.',
        ),
        const SizedBox(height: 12),
        Text('المحطة: $stationId'),
      ],
    );
  }
}

class OperationsWorkspaceScreen extends StatelessWidget {
  const OperationsWorkspaceScreen({super.key, required this.stationId});
  final String stationId;

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: TextDirection.rtl,
      child: DefaultTabController(
        length: 3,
        child: Material(
          color: Colors.transparent,
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.all(16),
                child: Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: Text(
                    'العمليات',
                    style: Theme.of(context).textTheme.titleLarge?.copyWith(
                          fontWeight: FontWeight.bold,
                          color: const Color(0xFF061B4A),
                        ),
                  ),
                ),
              ),
              const TabBar(
                tabs: [
                  Tab(text: 'الأجهزة والصيانة'),
                  Tab(text: 'الشبكات والاتصالات'),
                  Tab(text: 'تقنية المعلومات'),
                ],
              ),
              Expanded(
                child: TabBarView(
                  children: [
                    _OperationsCatalogTab(
                      stationId: stationId,
                      title: 'سجل الأجهزة',
                    ),
                    _OperationsCatalogTab(
                      stationId: stationId,
                      title: 'سجل الشبكات والاتصالات',
                    ),
                    _OperationsCatalogTab(
                      stationId: stationId,
                      title: 'سجل تقنية المعلومات',
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _OperationsCatalogTab extends StatelessWidget {
  const _OperationsCatalogTab({
    required this.stationId,
    required this.title,
  });

  final String stationId;
  final String title;

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Text('المحطة: $stationId'),
        const SizedBox(height: 12),
        const _ServiceNotice(
          title: 'الوحدة غير متصلة بالخادم',
          message: 'لا يوجد مسار API معتمد لهذه السجلات؛ لذلك لا يمكن حفظ بيانات تشغيلية.',
        ),
        const SizedBox(height: 12),
        FilledButton.icon(
          onPressed: null,
          icon: const Icon(Icons.add),
          label: Text('إضافة سجل — $title'),
        ),
      ],
    );
  }
}

class ReportsWorkspaceScreen extends StatefulWidget {
  const ReportsWorkspaceScreen({super.key, required this.stationId});
  final String stationId;
  @override
  State<ReportsWorkspaceScreen> createState() => _ReportsWorkspaceScreenState();
}

class _ReportsWorkspaceScreenState extends State<ReportsWorkspaceScreen> {
  DateTime? _start;
  DateTime? _end;

  Future<DateTime?> _pickDate(DateTime? current) => showDatePicker(
        context: context,
        initialDate: current ?? DateTime.now(),
        firstDate: DateTime(1900),
        lastDate: DateTime(2100),
      );

  String _dateLabel(DateTime? date) => date == null
      ? 'اختر التاريخ'
      : [
          date.year.toString().padLeft(4, '0'),
          date.month.toString().padLeft(2, '0'),
          date.day.toString().padLeft(2, '0'),
        ].join('-');

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Material(
        color: Colors.transparent,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Text(
              'التقارير والإحصائيات',
              style: Theme.of(context).textTheme.titleLarge?.copyWith(
                    fontWeight: FontWeight.bold,
                    color: const Color(0xFF061B4A),
                  ),
            ),
            const SizedBox(height: 12),
            const _ServiceNotice(
              title: 'التقارير غير متصلة',
              message:
                  'اختيار الفترة محلي فقط. لا يُنشأ تقرير خادمي دون مسار API معتمد.',
            ),
            const SizedBox(height: 12),
            OutlinedButton.icon(
              onPressed: () async {
                final date = await _pickDate(_start);
                if (date != null && mounted) setState(() => _start = date);
              },
              icon: const Icon(Icons.calendar_today),
              label: Text('من: ${_dateLabel(_start)}'),
            ),
            OutlinedButton.icon(
              onPressed: () async {
                final date = await _pickDate(_end);
                if (date != null && mounted) setState(() => _end = date);
              },
              icon: const Icon(Icons.event),
              label: Text('إلى: ${_dateLabel(_end)}'),
            ),
            if (workspacePeriodError(_start, _end) != null)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(
                  workspacePeriodError(_start, _end)!,
                  style: const TextStyle(color: Color(0xFFB45309)),
                ),
              ),
            const SizedBox(height: 12),
            Tooltip(
              message: 'غير متاح — لا يوجد مسار تقارير معتمد',
              child: FilledButton.icon(
                onPressed: null,
                icon: const Icon(Icons.picture_as_pdf_outlined),
                label: const Text('إنشاء التقرير'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
