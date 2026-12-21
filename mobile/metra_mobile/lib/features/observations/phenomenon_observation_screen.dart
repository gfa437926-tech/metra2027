import 'package:flutter/material.dart';

import '../../core/api/metra_api_client.dart';
import '../../core/catalog/phenomenon_field_catalog.dart';
import '../../core/drafts/observation_draft_store.dart';
import '../../core/drafts/observation_draft_ui.dart';
import '../../core/observations/observation_submit_flow.dart';
import '../../core/widgets/metra_observation_form.dart';
import '../reports/observation_archive_screen.dart';

/// Weather phenomenon report bound to WeatherPhenomenonValidator contract.
class PhenomenonObservationScreen extends StatefulWidget {
  const PhenomenonObservationScreen({
    super.key,
    required this.api,
    required this.stationId,
  });

  final MetraApiClient api;
  final String stationId;

  @override
  State<PhenomenonObservationScreen> createState() =>
      _PhenomenonObservationScreenState();
}

class _PhenomenonObservationScreenState
    extends State<PhenomenonObservationScreen> {
  static const _formType = 'phenomenon';

  late final ObservationSubmitFlow _flow = ObservationSubmitFlow(
    api: widget.api,
  );
  bool _submitting = false;
  ObservationDraft? _draft;
  Map<String, String> _fieldErrors = const {};
  int _formGeneration = 0;

  String? _observedAccountKey;

  @override
  void initState() {
    super.initState();
    final drafts = ObservationDraftStore.instance;
    _observedAccountKey = drafts.activeAccountKey;
    drafts.addListener(_handleDraftStoreChanged);
    _loadDraftForStation();
  }

  void _handleDraftStoreChanged() {
    final drafts = ObservationDraftStore.instance;
    final nextAccountKey = drafts.activeAccountKey;
    if (_observedAccountKey == nextAccountKey) return;
    _observedAccountKey = nextAccountKey;
    _submitting = false;
    _loadDraftForStation(resetForm: true);
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    ObservationDraftStore.instance.removeListener(_handleDraftStoreChanged);
    super.dispose();
  }

  @override
  void didUpdateWidget(covariant PhenomenonObservationScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.stationId != widget.stationId) {
      _flow.resetPending();
      _submitting = false;
      _loadDraftForStation(resetForm: true);
    }
  }

  void _loadDraftForStation({bool resetForm = false}) {
    _draft = ObservationDraftStore.instance.get(widget.stationId, _formType);
    if (resetForm) {
      _fieldErrors = const {};
      _formGeneration++;
    }
  }

  void _persistDraft(Map<String, Object?> values) {
    ObservationDraftStore.instance.save(
      stationId: widget.stationId,
      formType: _formType,
      values: values,
    );
    if (mounted) {
      setState(() {
        _draft = ObservationDraftStore.instance.get(
          widget.stationId,
          _formType,
        );
      });
    }
  }

  Future<void> _discardDraft() async {
    // Bind the confirmation dialog to the exact draft/account/form context
    // that opened it. A station/account switch or a newer edit while the
    // dialog is visible must never delete a different draft.
    final stationId = widget.stationId;
    final generation = _formGeneration;
    final drafts = ObservationDraftStore.instance;
    final accountKey = drafts.activeAccountKey;
    final draftAtConfirmation = drafts.get(stationId, _formType);
    if (draftAtConfirmation == null) return;

    final confirmed = await ObservationDraftUi.confirmDiscard(context);
    if (!confirmed ||
        !mounted ||
        stationId != widget.stationId ||
        generation != _formGeneration ||
        accountKey != drafts.activeAccountKey ||
        !identical(drafts.get(stationId, _formType), draftAtConfirmation)) {
      return;
    }

    drafts.clearForAccount(
      stationId,
      _formType,
      accountKey: accountKey,
    );
    setState(() {
      _draft = null;
      _formGeneration++;
    });
    ObservationDraftUi.showDiscardedSnack(context);
  }


  static String _utcDate(DateTime value) {
    final date = value.toUtc();
    return date.year.toString().padLeft(4, '0') + '-' +
        date.month.toString().padLeft(2, '0') + '-' +
        date.day.toString().padLeft(2, '0');
  }

  static String _utcTime(DateTime value) {
    final time = value.toUtc();
    return time.hour.toString().padLeft(2, '0') + ':' +
        time.minute.toString().padLeft(2, '0') + ':' +
        time.second.toString().padLeft(2, '0');
  }

  static String? _normalizedClock(String value) {
    final v = value.trim();
    if (RegExp('^[0-9]{2}:[0-9]{2}

  Future<void> _submit(Map<String, Object?> values) async {
    if (_submitting) return;

    final stationId = widget.stationId;
    final generation = _formGeneration;
    final drafts = ObservationDraftStore.instance;
    final accountKey = drafts.activeAccountKey;
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _submitting = true);
    try {
      final outcome = await _flow.validateAndSubmit(
        formType: _formType,
        stationId: stationId,
        values: values,
        stillCurrent: () =>
            mounted &&
            stationId == widget.stationId &&
            generation == _formGeneration &&
            accountKey == drafts.activeAccountKey,
        successMessageAr:
            'أُرسل بلاغ الظاهرة إلى الخادم. يمكنك متابعته من تبويب المراجعة.',
        validationFallbackAr: 'رفض الخادم بيانات الظاهرة الجوية.',
      );

      if (!mounted ||
          generation != _formGeneration ||
          stationId != widget.stationId ||
          accountKey != drafts.activeAccountKey) {
        return;
      }

      if (outcome.clearedDraft) {
        setState(() {
          _draft = null;
          _fieldErrors = const {};
          _submitting = false;
          _formGeneration++;
        });
      } else {
        // Keep this operation's generation stable so finally can release the
        // busy state. A failed attempt must not leave the submit button stuck.
        setState(() {
          _fieldErrors = Map<String, String>.from(outcome.fieldErrors);
          _draft = ObservationDraftStore.instance.get(stationId, _formType);
        });
      }
      messenger.showSnackBar(SnackBar(content: Text(outcome.messageAr)));
    } finally {
      if (mounted &&
          generation == _formGeneration &&
          stationId == widget.stationId &&
          accountKey == drafts.activeAccountKey &&
          _submitting) {
        setState(() => _submitting = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return MetraObservationForm(
      key: ValueKey('phenomenon-form-${widget.stationId}-$_formGeneration'),
      title: 'بلاغ ظاهرة جوية',
      fields: PhenomenonFieldCatalog.fields,
      initialValues: _draft?.values ?? const {},
      fieldErrors: _fieldErrors,
      onSubmit: _submit,
      onValuesChanged: (values) {
        if (_fieldErrors.isNotEmpty) {
          setState(() => _fieldErrors = const {});
        }
        _persistDraft(values);
      },
      draftBanner: _draftBanner(),
      secondaryActionLabel: _draft != null && !_draft!.isEmpty
          ? ObservationDraftUi.discardActionLabel
          : null,
      onSecondaryAction: _draft != null && !_draft!.isEmpty
          ? _discardDraft
          : null,
      submitLabel: _submitting
          ? 'جارٍ الإرسال...'
          : 'التحقق وإرسال بلاغ الظاهرة',
      embedded: true,
    );
  }
}
).hasMatch(v)) return v + ':00';
    if (RegExp('^[0-9]{2}:[0-9]{2}:[0-9]{2}

  Future<void> _submit(Map<String, Object?> values) async {
    if (_submitting) return;

    final stationId = widget.stationId;
    final generation = _formGeneration;
    final drafts = ObservationDraftStore.instance;
    final accountKey = drafts.activeAccountKey;
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _submitting = true);
    try {
      final outcome = await _flow.validateAndSubmit(
        formType: _formType,
        stationId: stationId,
        values: values,
        stillCurrent: () =>
            mounted &&
            stationId == widget.stationId &&
            generation == _formGeneration &&
            accountKey == drafts.activeAccountKey,
        successMessageAr:
            'أُرسل بلاغ الظاهرة إلى الخادم. يمكنك متابعته من تبويب المراجعة.',
        validationFallbackAr: 'رفض الخادم بيانات الظاهرة الجوية.',
      );

      if (!mounted ||
          generation != _formGeneration ||
          stationId != widget.stationId ||
          accountKey != drafts.activeAccountKey) {
        return;
      }

      if (outcome.clearedDraft) {
        setState(() {
          _draft = null;
          _fieldErrors = const {};
          _submitting = false;
          _formGeneration++;
        });
      } else {
        // Keep this operation's generation stable so finally can release the
        // busy state. A failed attempt must not leave the submit button stuck.
        setState(() {
          _fieldErrors = Map<String, String>.from(outcome.fieldErrors);
          _draft = ObservationDraftStore.instance.get(stationId, _formType);
        });
      }
      messenger.showSnackBar(SnackBar(content: Text(outcome.messageAr)));
    } finally {
      if (mounted &&
          generation == _formGeneration &&
          stationId == widget.stationId &&
          accountKey == drafts.activeAccountKey &&
          _submitting) {
        setState(() => _submitting = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return MetraObservationForm(
      key: ValueKey('phenomenon-form-${widget.stationId}-$_formGeneration'),
      title: 'بلاغ ظاهرة جوية',
      fields: PhenomenonFieldCatalog.fields,
      initialValues: _draft?.values ?? const {},
      fieldErrors: _fieldErrors,
      onSubmit: _submit,
      onValuesChanged: (values) {
        if (_fieldErrors.isNotEmpty) {
          setState(() => _fieldErrors = const {});
        }
        _persistDraft(values);
      },
      draftBanner: _draftBanner(),
      secondaryActionLabel: _draft != null && !_draft!.isEmpty
          ? ObservationDraftUi.discardActionLabel
          : null,
      onSecondaryAction: _draft != null && !_draft!.isEmpty
          ? _discardDraft
          : null,
      submitLabel: _submitting
          ? 'جارٍ الإرسال...'
          : 'التحقق وإرسال بلاغ الظاهرة',
      embedded: true,
    );
  }
}
).hasMatch(v)) return v;
    return null;
  }

  Future<void> _recordCurrentUtcTime({required bool ending}) async {
    if (_submitting) return;
    final stationId = widget.stationId;
    final drafts = ObservationDraftStore.instance;
    final accountKey = drafts.activeAccountKey;
    await drafts.ensureLoaded();
    if (!mounted || stationId != widget.stationId ||
        accountKey != drafts.activeAccountKey) return;

    final existing = drafts.get(stationId, _formType);
    final values = <String, Object?>{...?existing?.values};
    final now = DateTime.now().toUtc();
    final date = _utcDate(now);
    final clock = _utcTime(now);
    if (!ending) {
      final start = values['startTime']?.toString().trim() ?? '';
      if (start.isNotEmpty) {
        _showCaptureMessage(
          values['endTime'] == null
            ? 'وقت البداية مسجل بالفعل. سجّل النهاية أو تجاهل المسودة قبل بلاغ جديد.'
            : 'المسودة تحتوي بداية ونهاية. أرسلها أو تجاهلها قبل بلاغ جديد.',
          isError: true,
        );
        return;
      }
      values['phenomenonDate'] = date;
      values['startTime'] = clock;
      values.remove('endTime');
    } else {
      final start = values['startTime']?.toString().trim() ?? '';
      final startDate = values['phenomenonDate']?.toString().trim() ?? '';
      if (start.isEmpty || startDate.isEmpty) {
        _showCaptureMessage('سجّل وقت البداية أولاً.', isError: true);
        return;
      }
      if (values['endTime'] != null) {
        _showCaptureMessage('وقت النهاية مسجل بالفعل لهذه المسودة.', isError: true);
        return;
      }
      if (startDate != date) {
        _showCaptureMessage(
          'لا يستطيع عقد API الحالي تمثيل تاريخ نهاية مختلف بعد عبور منتصف الليل؛ لم يُحفظ وقت النهاية.',
          isError: true,
        );
        return;
      }
      final normalizedStart = _normalizedClock(start);
      final startAt = normalizedStart == null
          ? null
          : DateTime.tryParse(startDate + 'T' + normalizedStart + 'Z');
      if (startAt == null || !now.isAfter(startAt)) {
        _showCaptureMessage('يجب أن يأتي وقت النهاية بعد وقت البداية بتوقيت UTC.', isError: true);
        return;
      }
      values['endTime'] = clock;
    }

    drafts.save(stationId: stationId, formType: _formType, values: values);
    await drafts.flush();
    if (!mounted || stationId != widget.stationId ||
        accountKey != drafts.activeAccountKey) return;

    setState(() {
      _draft = drafts.get(stationId, _formType);
      _fieldErrors = const {};
      _formGeneration++;
    });
    final healthy = drafts.isPersistenceHealthy;
    _showCaptureMessage(
      healthy
        ? (ending
          ? 'حُفظ وقت النهاية في المسودة المحلية الآمنة. لم يُرسل البلاغ بعد.'
          : 'حُفظ وقت البداية في المسودة المحلية الآمنة. أكمل البيانات ثم سجّل النهاية وأرسل البلاغ.')
        : 'لم يتم تأكيد حفظ المسودة في التخزين المحلي الآمن.',
      isError: !healthy,
    );
  }

  void _showCaptureMessage(String message, {required bool isError}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(message),
      backgroundColor: isError ? const Color(0xFFB91C1C) : null,
    ));
  }

  void _openPhenomenonArchive() {
    Navigator.of(context).push(MaterialPageRoute<void>(
      builder: (_) => Scaffold(
        appBar: AppBar(title: const Text('سجل الظواهر الجوية المعتمدة')),
        body: ObservationArchiveScreen(
          api: widget.api,
          stationId: widget.stationId,
          initialObservationType: 'phenomenon',
        ),
      ),
    ));
  }

  Widget _captureControls() {
    final values = _draft?.values ?? const <String, Object?>{};
    final start = values['startTime']?.toString();
    final end = values['endTime']?.toString();
    final hasStart = start != null && start.trim().isNotEmpty;
    final hasEnd = end != null && end.trim().isNotEmpty;
    final status = !hasStart
        ? 'لم يتم التقاط وقت البداية بعد.'
        : hasEnd
            ? 'المسودة تحتوي على البداية والنهاية بتوقيت UTC.'
            : 'وقت البداية مسجل محلياً؛ لم يُرسل البلاغ بعد.';

    return Card(
      margin: const EdgeInsets.fromLTRB(12, 8, 12, 8),
      elevation: 0,
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text('التقاط بداية ونهاية الظاهرة',
                style: TextStyle(fontWeight: FontWeight.bold)),
            const SizedBox(height: 6),
            Text(status, style: const TextStyle(color: Color(0xFF475569))),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                FilledButton.tonalIcon(
                  key: const Key('phenomenon-record-start'),
                  onPressed: _submitting || hasStart
                      ? null
                      : () => _recordCurrentUtcTime(ending: false),
                  icon: const Icon(Icons.play_arrow),
                  label: const Text('تسجيل البداية الآن UTC'),
                ),
                OutlinedButton.icon(
                  key: const Key('phenomenon-record-end'),
                  onPressed: _submitting || !hasStart || hasEnd
                      ? null
                      : () => _recordCurrentUtcTime(ending: true),
                  icon: const Icon(Icons.stop),
                  label: const Text('تسجيل النهاية الآن UTC'),
                ),
                TextButton.icon(
                  key: const Key('phenomenon-open-archive'),
                  onPressed: _openPhenomenonArchive,
                  icon: const Icon(Icons.history),
                  label: const Text('سجل الظواهر المعتمدة'),
                ),
              ],
            ),
            const SizedBox(height: 4),
            const Text(
              'أوقات البداية والنهاية تحفظ كمسودة محلية حتى ترسل البلاغ عبر واجهة .NET. لا توجد حالياً عملية إيقاف مؤقت أو تعديل سجل بعد إرساله؛ لا تستخدم المسودة كأنها سجل مركزي معتمد.',
              style: TextStyle(fontSize: 11, color: Color(0xFF64748B), height: 1.35),
            ),
            if (hasStart && !hasEnd)
              const Padding(
                padding: EdgeInsets.only(top: 4),
                child: Text(
                  'تنبيه: الإرسال دون وقت نهاية يعني أن النهاية غير محددة، ولا توفر واجهة API الحالية إغلاق السجل المرسل لاحقاً.',
                  style: TextStyle(fontSize: 11, color: Color(0xFF9A6700), height: 1.35),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget? _draftBanner() {
    final savedDraftBanner = ObservationDraftUi.banner(_draft);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        _captureControls(),
        if (savedDraftBanner != null) savedDraftBanner,
      ],
    );
  }

  Future<void> _submit(Map<String, Object?> values) async {
    if (_submitting) return;

    final stationId = widget.stationId;
    final generation = _formGeneration;
    final drafts = ObservationDraftStore.instance;
    final accountKey = drafts.activeAccountKey;
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _submitting = true);
    try {
      final outcome = await _flow.validateAndSubmit(
        formType: _formType,
        stationId: stationId,
        values: values,
        stillCurrent: () =>
            mounted &&
            stationId == widget.stationId &&
            generation == _formGeneration &&
            accountKey == drafts.activeAccountKey,
        successMessageAr:
            'أُرسل بلاغ الظاهرة إلى الخادم. يمكنك متابعته من تبويب المراجعة.',
        validationFallbackAr: 'رفض الخادم بيانات الظاهرة الجوية.',
      );

      if (!mounted ||
          generation != _formGeneration ||
          stationId != widget.stationId ||
          accountKey != drafts.activeAccountKey) {
        return;
      }

      if (outcome.clearedDraft) {
        setState(() {
          _draft = null;
          _fieldErrors = const {};
          _submitting = false;
          _formGeneration++;
        });
      } else {
        // Keep this operation's generation stable so finally can release the
        // busy state. A failed attempt must not leave the submit button stuck.
        setState(() {
          _fieldErrors = Map<String, String>.from(outcome.fieldErrors);
          _draft = ObservationDraftStore.instance.get(stationId, _formType);
        });
      }
      messenger.showSnackBar(SnackBar(content: Text(outcome.messageAr)));
    } finally {
      if (mounted &&
          generation == _formGeneration &&
          stationId == widget.stationId &&
          accountKey == drafts.activeAccountKey &&
          _submitting) {
        setState(() => _submitting = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return MetraObservationForm(
      key: ValueKey('phenomenon-form-${widget.stationId}-$_formGeneration'),
      title: 'بلاغ ظاهرة جوية',
      fields: PhenomenonFieldCatalog.fields,
      initialValues: _draft?.values ?? const {},
      fieldErrors: _fieldErrors,
      onSubmit: _submit,
      onValuesChanged: (values) {
        if (_fieldErrors.isNotEmpty) {
          setState(() => _fieldErrors = const {});
        }
        _persistDraft(values);
      },
      draftBanner: _draftBanner(),
      secondaryActionLabel: _draft != null && !_draft!.isEmpty
          ? ObservationDraftUi.discardActionLabel
          : null,
      onSecondaryAction: _draft != null && !_draft!.isEmpty
          ? _discardDraft
          : null,
      submitLabel: _submitting
          ? 'جارٍ الإرسال...'
          : 'التحقق وإرسال بلاغ الظاهرة',
      embedded: true,
    );
  }
}
