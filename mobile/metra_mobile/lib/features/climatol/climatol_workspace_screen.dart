import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/api/metra_api_client.dart';
import '../../core/widgets/metra_async_state.dart';
import 'climatol_job_draft.dart';
import 'climatol_variable_catalog.dart';

const _navy = Color(0xFF061B4A);
const _amberBg = Color(0xFFFFF7E8);
const _amberFg = Color(0xFF9A6700);

/// CLIMATOL workspace: job configuration and QC checklist.
///
/// Does **not** run homogenization or invent results. Run/export actions stay
/// disabled until the isolated R worker is connected through an approved API contract.
class ClimatolWorkspaceScreen extends StatefulWidget {
  const ClimatolWorkspaceScreen({
    super.key,
    required this.stationId,
    required this.api,
  });

  final String stationId;
  final MetraApiClient api;

  @override
  State<ClimatolWorkspaceScreen> createState() =>
      _ClimatolWorkspaceScreenState();
}

class _ClimatolWorkspaceScreenState extends State<ClimatolWorkspaceScreen>
    with SingleTickerProviderStateMixin {
  late TabController _tabs;
  late ClimatolJobDraft _draft;
  late Future<List<StationDirectoryItem>> _referenceStationsFuture;
  final Set<String> _selectedReferenceStationIds = <String>{};
  final _notes = TextEditingController();
  final _startYear = TextEditingController();
  final _endYear = TextEditingController();

  @override
  void initState() {
    super.initState();
    _tabs = TabController(length: 3, vsync: this);
    _draft = ClimatolJobDraft(stationId: widget.stationId);
    _referenceStationsFuture = widget.api.getAllStationDirectory();
  }

  @override
  void didUpdateWidget(covariant ClimatolWorkspaceScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.stationId != widget.stationId ||
        !identical(oldWidget.api, widget.api)) {
      _draft = ClimatolJobDraft(stationId: widget.stationId);
      _selectedReferenceStationIds.clear();
      _referenceStationsFuture = widget.api.getAllStationDirectory();
      _notes.clear();
      _startYear.clear();
      _endYear.clear();
      setState(() {});
    }
  }

  @override
  void dispose() {
    _tabs.dispose();
    _notes.dispose();
    _startYear.dispose();
    _endYear.dispose();
    super.dispose();
  }

  void _toggleVariable(String code) {
    final next = Set<String>.from(_draft.variableCodes);
    if (next.contains(code)) {
      next.remove(code);
    } else {
      next.add(code);
    }
    setState(() => _draft = _draft.copyWith(variableCodes: next));
  }

  void _applyYears() {
    final a = int.tryParse(_startYear.text.trim());
    final b = int.tryParse(_endYear.text.trim());
    setState(
      () => _draft = _draft.copyWith(
        startYear: a,
        endYear: b,
        clearStartYear: a == null,
        clearEndYear: b == null,
      ),
    );
  }

  void _applyRefsAndNotes() {
    final refs = _selectedReferenceStationIds.toList()..sort();
    setState(
      () => _draft = _draft.copyWith(
        referenceStationIds: refs,
        notes: _notes.text.trim(),
      ),
    );
  }

  Future<void> _copyDraftSnapshot() async {
    _applyYears();
    _applyRefsAndNotes();
    final payload = const JsonEncoder.withIndent('  ').convert(_draft.toJson());
    try {
      await Clipboard.setData(ClipboardData(text: payload));
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('تم نسخ إعداد المهمة بصيغة JSON. لم يتم تشغيل التحليل أو إرساله للخادم.'),
        ),
      );
    } on PlatformException {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('تعذر الوصول إلى الحافظة. حاول مرة أخرى.')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Material(
        color: Colors.transparent,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'CLIMATOL والتجانس المناخي',
                    style: Theme.of(context).textTheme.titleLarge?.copyWith(
                          fontWeight: FontWeight.bold,
                          color: _navy,
                        ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'المحطة المستهدفة: ${widget.stationId}',
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                  const SizedBox(height: 10),
                  Material(
                    color: _amberBg,
                    borderRadius: BorderRadius.circular(8),
                    child: const Padding(
                      padding: EdgeInsets.all(12),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Icon(Icons.info_outline, color: _amberFg),
                          SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'عامل CLIMATOL الأولي موجود — غير مربوط بالتطبيق',
                                  style: TextStyle(
                                    fontWeight: FontWeight.bold,
                                    color: Color(0xFF9A6700),
                                  ),
                                ),
                                SizedBox(height: 4),
                                Text(
                                  'أُضيف عامل R/CLIMATOL كأداة تشغيل محلية أولية، لكنه غير متصل بعد بواجهة METRA. '
                                  'لا تُرسل المهام ولا تُنتج نتائج حتى اعتماد API وتصدير بيانات .dat/.est واستكمال المراجعة.',
                                  style: TextStyle(
                                    color: Color(0xFF7C5E10),
                                    height: 1.4,
                                    fontSize: 13,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
            TabBar(
              controller: _tabs,
              labelColor: _navy,
              tabs: const [
                Tab(text: 'إعداد المهمة'),
                Tab(text: 'فحص الجودة'),
                Tab(text: 'النتائج والإصدارات'),
              ],
            ),
            Expanded(
              child: TabBarView(
                controller: _tabs,
                children: [
                  _buildSetupTab(),
                  _buildQcTab(),
                  _buildResultsTab(),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSetupTab() {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Text(
          'المتغيرات المناخية',
          style: Theme.of(context).textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w700,
                color: _navy,
              ),
        ),
        const SizedBox(height: 4),
        const Text(
          'الاختيار يحدد نطاق المهمة المستقبلية. لا يعني أن السلسلة متوفرة على الخادم.',
          style: TextStyle(fontSize: 12.5, color: Color(0xFF64748B), height: 1.35),
        ),
        const SizedBox(height: 10),
        const Text(
          'رمز العنصر المناخي',
          style: TextStyle(fontWeight: FontWeight.w600, color: _navy),
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final v in kClimatolVariableOptions)
              FilterChip(
                label: Text('${v.code} · ${v.labelAr}'),
                selected: _draft.variableCodes.contains(v.code),
                onSelected: v.climatolCompatible
                    ? (_) => _toggleVariable(v.code)
                    : null,
              ),
          ],
        ),
        const SizedBox(height: 16),
        Text(
          'التواتر',
          style: Theme.of(context).textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w700,
                color: _navy,
              ),
        ),
        const SizedBox(height: 8),
        SegmentedButton<ClimatolFrequency>(
          segments: [
            for (final f in ClimatolFrequency.values)
              ButtonSegment(value: f, label: Text(f.labelAr)),
          ],
          selected: {_draft.frequency},
          onSelectionChanged: (s) => setState(
            () => _draft = _draft.copyWith(frequency: s.first),
          ),
        ),
        const SizedBox(height: 16),
        Text(
          'الفترة (سنوات ميلادية)',
          style: Theme.of(context).textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w700,
                color: _navy,
              ),
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            Expanded(
              child: TextField(
                controller: _startYear,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(
                  labelText: 'من سنة',
                  border: OutlineInputBorder(),
                  isDense: true,
                ),
                onChanged: (_) => _applyYears(),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: TextField(
                controller: _endYear,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(
                  labelText: 'إلى سنة',
                  border: OutlineInputBorder(),
                  isDense: true,
                ),
                onChanged: (_) => _applyYears(),
              ),
            ),
          ],
        ),
        if (_draft.startYear != null &&
            _draft.endYear != null &&
            !_draft.hasValidYears)
          const Padding(
            padding: EdgeInsets.only(top: 8),
            child: Text(
              'سنوات غير صالحة. المطلوب: 1800–2200 والترتيب من ≤ إلى.',
              style: TextStyle(color: Color(0xFFB45309), height: 1.35),
            ),
          ),
        const SizedBox(height: 16),
        Text(
          'المحطات المرجعية (اختياري)',
          style: Theme.of(context).textTheme.titleSmall?.copyWith(
                fontWeight: FontWeight.w700,
                color: _navy,
              ),
        ),
        const SizedBox(height: 6),
        FutureBuilder<List<StationDirectoryItem>>(
          future: _referenceStationsFuture,
          builder: (context, snapshot) {
            if (snapshot.connectionState == ConnectionState.waiting) {
              return MetraAsyncStatePanel.loading(
                message: 'تحميل المحطات المرجعية من دليل الخادم…',
              );
            }
            if (snapshot.hasError) {
              return MetraAsyncStatePanel.error(
                title: 'تعذر تحميل المحطات المرجعية',
                subtitle: 'لم تُقبل معرفات يدوية. أعد المحاولة بعد التحقق من الاتصال والصلاحيات.',
                onRetry: () => setState(() {
                  _referenceStationsFuture = widget.api.getAllStationDirectory();
                }),
              );
            }
            final rows = (snapshot.data ?? const <StationDirectoryItem>[])
                .where((station) =>
                    !station.isDemo &&
                    station.id != widget.stationId &&
                    station.approvalStatus.trim().toLowerCase() == 'approved')
                .toList(growable: false);
            if (rows.isEmpty) {
              return MetraAsyncStatePanel.empty(
                title: 'لا توجد محطات مرجعية معتمدة',
                subtitle: 'يمكن متابعة إعداد المسودة دون تحديد محطات مرجعية.',
              );
            }
            return Card(
              elevation: 0,
              child: Column(
                children: [
                  for (final station in rows)
                    CheckboxListTile(
                      value: _selectedReferenceStationIds.contains(station.id),
                      onChanged: (selected) {
                        setState(() {
                          if (selected == true) {
                            _selectedReferenceStationIds.add(station.id);
                          } else {
                            _selectedReferenceStationIds.remove(station.id);
                          }
                          final refs = _selectedReferenceStationIds.toList()..sort();
                          _draft = _draft.copyWith(
                            referenceStationIds: refs,
                            notes: _notes.text.trim(),
                          );
                        });
                      },
                      title: Text(station.nameArabic),
                      subtitle: Text(
                        '${station.localCode} • ${station.stationType}',
                      ),
                      controlAffinity: ListTileControlAffinity.leading,
                    ),
                ],
              ),
            );
          },
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _notes,
          maxLines: 3,
          decoration: const InputDecoration(
            labelText: 'ملاحظات للمراجع (محلية)',
            border: OutlineInputBorder(),
          ),
          onChanged: (_) => _applyRefsAndNotes(),
        ),
        const SizedBox(height: 16),
        _ReadinessCard(draft: _draft),
        const SizedBox(height: 12),
        Tooltip(
          message:
              'عامل R متاح كأداة CLI منفصلة، لكن لا يوجد مسار API معتمد لإرسال المهمة أو جلب نتائجها',
          child: FilledButton.icon(
            onPressed: null,
            icon: const Icon(Icons.science_outlined),
            label: const Text('إرسال مهمة التجانس إلى المحرك'),
          ),
        ),
        const SizedBox(height: 8),
        OutlinedButton.icon(
          onPressed: _copyDraftSnapshot,
          icon: const Icon(Icons.copy_all_outlined),
          label: const Text('نسخ إعداد المهمة (JSON)'),
        ),
        const SizedBox(height: 6),
        const Text(
          'هذا ملف إعداد محلي قابل للنقل فقط، وليس ملفات CLIMATOL التنفيذية (.dat / .est) ولا نتيجة تحليل.',
          style: TextStyle(fontSize: 12, color: Color(0xFF64748B), height: 1.35),
        ),
      ],
    );
  }

  Widget _buildQcTab() {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        const Text(
          'قائمة فحص الجودة المطلوبة قبل/مع التحليل. القيم العددية تظهر فقط بعد '
          'تشغيل المحرك على بيانات حقيقية عبر الخدمة المعتمدة.',
          style: TextStyle(height: 1.4, color: Color(0xFF475569)),
        ),
        const SizedBox(height: 12),
        for (final item in kClimatolQcChecklist) ...[
          Card(
            elevation: 0,
            color: const Color(0xFFF8FAFC),
            child: ListTile(
              leading: const Icon(Icons.rule_folder_outlined, color: _navy),
              title: Text(
                item.titleAr,
                style: const TextStyle(fontWeight: FontWeight.w600),
              ),
              subtitle: Text(item.detailAr),
              trailing: const Chip(
                label: Text('بانتظار المحرك', style: TextStyle(fontSize: 11)),
                visualDensity: VisualDensity.compact,
              ),
            ),
          ),
          const SizedBox(height: 8),
        ],
        MetraAsyncStatePanel.empty(
          icon: Icons.insights_outlined,
          title: 'لا توجد مقاييس جودة حية',
          subtitle:
              'بعد ربط عامل R بالخادم ستُعرض نسب الاكتمال والشواذ والفجوات لكل متغير دون تعديل الأصل.',
        ),
      ],
    );
  }

  Widget _buildResultsTab() {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        MetraAsyncStatePanel.empty(
          icon: Icons.inventory_2_outlined,
          title: 'لا توجد نتائج أو إصدارات',
          subtitle:
              'السلسلة الأصلية لا تُستبدل أبداً. كل تصحيح مستقبلي يُنشئ إصداراً مشتقاً '
              'بعد مراجعة بشرية عبر API معتمد.',
        ),
        const SizedBox(height: 12),
        const Text(
          'عند التفعيل ستظهر هنا: نقاط الانقطاع، المحطات المرجعية المستخدمة، '
          'قيم التصحيح، ومقارنة قبل/بعد التجانس، وسجل الاعتماد/الرفض.',
          style: TextStyle(height: 1.45, color: Color(0xFF64748B)),
        ),
      ],
    );
  }
}

class _ReadinessCard extends StatelessWidget {
  const _ReadinessCard({required this.draft});

  final ClimatolJobDraft draft;

  @override
  Widget build(BuildContext context) {
    final ready = draft.isStructurallyReady;
    return Card(
      elevation: 0,
      color: ready ? const Color(0xFFECFDF5) : const Color(0xFFF1F5F9),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              ready
                  ? 'الجاهزية الهيكلية: مكتملة (طلب فقط)'
                  : 'الجاهزية الهيكلية: ناقصة',
              style: TextStyle(
                fontWeight: FontWeight.bold,
                color: ready ? const Color(0xFF065F46) : _navy,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              'متغيرات: ${draft.variableCodes.isEmpty ? '—' : draft.variableCodes.join(', ')}',
            ),
            Text(
              'الفترة: ${draft.startYear ?? '—'} – ${draft.endYear ?? '—'} · ${draft.frequency.labelAr}',
            ),
            Text(
              'مرجعية: ${draft.referenceStationIds.isEmpty ? 'غير محددة' : draft.referenceStationIds.join(', ')}',
            ),
            const SizedBox(height: 6),
            const Text(
              'الاكتمال الهيكلي لا يعني تشغيل التحليل أو توفر البيانات على الخادم.',
              style: TextStyle(fontSize: 12, color: Color(0xFF64748B), height: 1.35),
            ),
          ],
        ),
      ),
    );
  }
}
