import 'dart:convert';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/widgets/metra_async_state.dart';
import 'climatol_job_draft.dart';
import 'climatol_job_draft_store.dart';
import 'climatol_variable_catalog.dart';

const _navy = Color(0xFF061B4A);
const _amberBg = Color(0xFFFFF7E8);
const _amberFg = Color(0xFF9A6700);

/// CLIMATOL workspace: job configuration and QC checklist.
///
/// Does **not** run homogenization or invent results. Run/export actions stay
/// disabled until an approved API + R worker contract exists.
class ClimatolWorkspaceScreen extends StatefulWidget {
  const ClimatolWorkspaceScreen({
    super.key,
    required this.stationId,
    this.accountKey,
  });

  final String stationId;
  final String? accountKey;

  @override
  State<ClimatolWorkspaceScreen> createState() =>
      _ClimatolWorkspaceScreenState();
}

class _ClimatolWorkspaceScreenState extends State<ClimatolWorkspaceScreen>
    with SingleTickerProviderStateMixin {
  late TabController _tabs;
  late ClimatolJobDraft _draft;
  final _draftStore = ClimatolJobDraftStore();
  bool _loadingSavedDraft = false;
  bool _savingDraft = false;
  String? _draftStorageMessage;
  int _scopeGeneration = 0;
  final _refStations = TextEditingController();
  final _notes = TextEditingController();
  final _startYear = TextEditingController();
  final _endYear = TextEditingController();

  @override
  void initState() {
    super.initState();
    _tabs = TabController(length: 3, vsync: this);
    _draft = ClimatolJobDraft(stationId: widget.stationId);
    _loadSavedDraft();
  }

  @override
  void didUpdateWidget(covariant ClimatolWorkspaceScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.stationId != widget.stationId ||
        oldWidget.accountKey != widget.accountKey) {
      _scopeGeneration++;
      _draft = ClimatolJobDraft(stationId: widget.stationId);
      _draftStorageMessage = null;
      _loadingSavedDraft = false;
      _savingDraft = false;
      _refStations.clear();
      _notes.clear();
      _startYear.clear();
      _endYear.clear();
      setState(() {});
      _loadSavedDraft();
    }
  }

  Future<void> _loadSavedDraft() async {
    if (kIsWeb) {
      if (mounted) {
        setState(() => _draftStorageMessage = 'الحفظ الآمن للمسودات غير متاح في نسخة الويب حالياً.');
      }
      return;
    }
    final account = widget.accountKey;
    if (account == null || account.isEmpty || account != account.trim()) {
      if (mounted) setState(() => _draftStorageMessage = 'الحفظ الآمن يتطلب حساباً مسجلاً.');
      return;
    }
    final generation = ++_scopeGeneration;
    setState(() {
      _loadingSavedDraft = true;
      _draftStorageMessage = null;
    });
    try {
      final saved = await _draftStore.load(
        accountKey: account,
        stationId: widget.stationId,
      );
      if (!mounted || generation != _scopeGeneration) return;
      if (saved != null) {
        _draft = saved;
        _startYear.text = saved.startYear?.toString() ?? '';
        _endYear.text = saved.endYear?.toString() ?? '';
        _refStations.text = saved.referenceStationIds.join(', ');
        _notes.text = saved.notes;
      }
      setState(() {
        _loadingSavedDraft = false;
        _draftStorageMessage = saved == null
            ? 'لا توجد مسودة آمنة محفوظة لهذه المحطة والحساب.'
            : 'تم استرداد المسودة من التخزين المحلي الآمن.';
      });
    } catch (_) {
      if (!mounted || generation != _scopeGeneration) return;
      setState(() {
        _loadingSavedDraft = false;
        _draftStorageMessage = 'تعذر استرداد المسودة بأمان؛ لم يتم استبدال البيانات المحفوظة.';
      });
    }
  }

  Future<void> _saveDraftSecurely() async {
    final account = widget.accountKey;
    final station = widget.stationId;
    if (account == null || account.isEmpty || account != account.trim()) {
      setState(() => _draftStorageMessage = 'يجب تسجيل الدخول قبل حفظ المسودة الآمنة.');
      return;
    }
    _applyYears();
    _applyRefsAndNotes();
    final snapshot = _draft;
    final generation = _scopeGeneration;
    setState(() => _savingDraft = true);
    try {
      await _draftStore.save(
        accountKey: account,
        stationId: station,
        draft: snapshot,
      );
      if (!mounted ||
          generation != _scopeGeneration ||
          account != widget.accountKey ||
          station != widget.stationId) {
        return;
      }
      setState(() {
        _savingDraft = false;
        _draftStorageMessage = 'تم حفظ إعداد المهمة في التخزين المحلي الآمن لهذا الحساب والمحطة.';
      });
    } catch (_) {
      if (!mounted ||
          generation != _scopeGeneration ||
          account != widget.accountKey ||
          station != widget.stationId) {
        return;
      }
      setState(() {
        _savingDraft = false;
        _draftStorageMessage = 'فشل الحفظ الآمن؛ لم يتم تأكيد حفظ المسودة.';
      });
    }
  }

  Future<void> _clearSavedDraft() async {
    final account = widget.accountKey;
    final station = widget.stationId;
    if (account == null ||
        account.isEmpty ||
        account != account.trim() ||
        _loadingSavedDraft ||
        _savingDraft) {
      return;
    }
    final generation = _scopeGeneration;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('حذف المسودة المحفوظة؟'),
        content: const Text(
          'سيُحذف إعداد CLIMATOL المحفوظ لهذا الحساب وهذه المحطة من التخزين الآمن على هذا الجهاز. لا يمكن التراجع عن الحذف.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('إلغاء'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('حذف المسودة'),
          ),
        ],
      ),
    );
    if (confirmed != true ||
        !mounted ||
        generation != _scopeGeneration ||
        account != widget.accountKey ||
        station != widget.stationId) {
      return;
    }
    setState(() => _savingDraft = true);
    try {
      await _draftStore.clear(accountKey: account, stationId: station);
      if (!mounted ||
          generation != _scopeGeneration ||
          account != widget.accountKey ||
          station != widget.stationId) {
        return;
      }
      _refStations.clear();
      _notes.clear();
      _startYear.clear();
      _endYear.clear();
      setState(() {
        _draft = ClimatolJobDraft(stationId: station);
        _savingDraft = false;
        _draftStorageMessage = 'تم حذف المسودة المحفوظة لهذا الحساب والمحطة.';
      });
    } catch (_) {
      if (!mounted ||
          generation != _scopeGeneration ||
          account != widget.accountKey ||
          station != widget.stationId) {
        return;
      }
      setState(() {
        _savingDraft = false;
        _draftStorageMessage = 'تعذر حذف المسودة؛ لم يتم تأكيد الحذف.';
      });
    }
  }

  @override
  void dispose() {
    _tabs.dispose();
    _refStations.dispose();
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
    final refs = _refStations.text
        .split(RegExp(r'[\s,;]+'))
        .map((s) => s.trim())
        .where((s) => s.isNotEmpty)
        .toList();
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
                  if (_loadingSavedDraft)
                    const LinearProgressIndicator(),
                  if (_draftStorageMessage != null) ...[
                    const SizedBox(height: 6),
                    Text(_draftStorageMessage!, style: const TextStyle(fontSize: 12, color: Color(0xFF475569))),
                  ],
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
                                  'محرك التحليل غير متصل',
                                  style: TextStyle(
                                    fontWeight: FontWeight.bold,
                                    color: Color(0xFF9A6700),
                                  ),
                                ),
                                SizedBox(height: 4),
                                Text(
                                  'واجهة إعداد ومراجعة جاهزية فقط. لا يُشغَّل محرك CLIMATOL '
                                  'ولا تُنتج سلاسل مصححة حتى يتوفر عقد API معتمد وعمال R معزول.',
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
        TextField(
          controller: _refStations,
          decoration: const InputDecoration(
            labelText: 'معرفات محطات مرجعية (اختياري)',
            hintText: 'معرّفات مفصولة بفاصلة — ليست أسماء عرض',
            border: OutlineInputBorder(),
          ),
          onChanged: (_) => _applyRefsAndNotes(),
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
              'غير متاح — لا يوجد مسار API معتمد لإرسال مهمة إلى محرك R/CLIMATOL',
          child: FilledButton.icon(
            onPressed: null,
            icon: const Icon(Icons.science_outlined),
            label: const Text('إرسال مهمة التجانس إلى المحرك'),
          ),
        ),
        const SizedBox(height: 8),
        FilledButton.icon(
          onPressed: kIsWeb || _savingDraft || _loadingSavedDraft
              ? null
              : _saveDraftSecurely,
          icon: _savingDraft
              ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
              : const Icon(Icons.lock_outline),
          label: Text(kIsWeb
              ? 'الحفظ الآمن غير متاح على الويب'
              : 'حفظ المسودة بأمان على الجهاز'),
        ),
        const SizedBox(height: 8),
        OutlinedButton.icon(
          onPressed: kIsWeb ||
                  _savingDraft ||
                  _loadingSavedDraft ||
                  widget.accountKey == null
              ? null
              : _clearSavedDraft,
          icon: const Icon(Icons.delete_outline),
          label: const Text('حذف المسودة الآمنة المحفوظة'),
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
              'عند ربط عامل R ستُعرض نسب الاكتمال والشواذ والفجوات لكل متغير دون تعديل الأصل.',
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
