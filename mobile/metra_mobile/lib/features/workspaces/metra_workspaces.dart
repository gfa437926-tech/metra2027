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

class _MetricCard extends StatelessWidget {
  const _MetricCard({
    required this.label,
    required this.value,
    required this.icon,
  });

  final String label;
  final String value;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    return Card(
      elevation: 0,
      child: ListTile(
        leading: Icon(icon, color: const Color(0xFF061B4A)),
        title: Text(label),
        trailing: Text(
          value,
          style: const TextStyle(fontWeight: FontWeight.bold),
        ),
      ),
    );
  }
}

class RecordsAiWorkspaceScreen extends StatelessWidget {
  const RecordsAiWorkspaceScreen({super.key, required this.stationId});

  final String stationId;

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
              'الأرشيف والذكاء الاصطناعي',
              style: Theme.of(context).textTheme.titleLarge?.copyWith(
                    fontWeight: FontWeight.bold,
                    color: const Color(0xFF061B4A),
                  ),
            ),
            const SizedBox(height: 12),
            const _ServiceNotice(
              title: 'خدمات غير متصلة',
              message:
                  'لا توجد خدمة تخزين/رفع ملفات معتمدة في API الحالي. لا يتم رفع الصور أو حفظها محلياً كبديل للخادم.',
            ),
          ],
        ),
      ),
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
      child: Material(
        color: Colors.transparent,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Text(
              'العمليات',
              style: Theme.of(context).textTheme.titleLarge?.copyWith(
                    fontWeight: FontWeight.bold,
                    color: const Color(0xFF061B4A),
                  ),
            ),
            const SizedBox(height: 12),
            Text('المحطة: $stationId'),
            const SizedBox(height: 12),
            const _ServiceNotice(
              title: 'لوحة العمليات غير مربوطة',
              message: 'لا تُعرض مؤشرات تشغيلية حقيقية دون عقود API معتمدة.',
            ),
          ],
        ),
      ),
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
              'التقارير',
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
                label: const Text('إنشاء تقرير'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
