import 'package:flutter/material.dart';

import '../../core/catalog_integration/catalog_form_type.dart';
import '../../core/catalog_integration/catalog_observation_repository.dart';
import '../../core/catalog_integration/local_catalog_observation_repository.dart';
import '../../core/catalog_integration/local_catalog_record_store.dart';
import '../../core/drafts/observation_draft_store.dart';
import '../../core/drafts/observation_draft_ui.dart';
import '../../core/notifications/local_notification_store.dart';
import '../../core/widgets/metra_observation_form.dart';

/// Catalogue form that is explicitly local-only.
///
/// Validates locally through [CatalogObservationRepository] and never claims
/// to save or submit to the server. Session drafts are station-scoped only.
class CatalogObservationScreen extends StatefulWidget {
  const CatalogObservationScreen({
    super.key,
    required this.title,
    required this.fields,
    this.formCode,
    this.stationId,
    this.formType,
    this.repository,
    this.existingRecordId,
    this.initialRecordValues,
  });

  final String title;
  final List<MetraObservationField> fields;

  /// Optional stable code for documentation (e.g. agricultural).
  final String? formCode;

  /// Station scope for session drafts. Drafts never cross stations.
  final String? stationId;

  /// When set, submit goes through the catalogue repository layer.
  final CatalogFormType? formType;

  final CatalogObservationRepository? repository;

  /// When set, successful local save updates this record id (no duplicate).
  final String? existingRecordId;

  /// Seed form values when editing an existing local record.
  final Map<String, Object?>? initialRecordValues;

  @override
  State<CatalogObservationScreen> createState() =>
      _CatalogObservationScreenState();
}

class _CatalogObservationScreenState extends State<CatalogObservationScreen> {
  ObservationDraft? _draft;
  Map<String, String> _fieldErrors = const {};
  int _formGeneration = 0;

  int get _requiredCount => widget.fields.where((f) => f.required).length;

  CatalogObservationRepository get _repo =>
      widget.repository ?? LocalCatalogObservationRepository();

  /// Draft key: prefer catalogue form type code, else formCode, else title slug.
  String? get _draftFormType {
    if (widget.formType != null) return widget.formType!.code;
    final code = widget.formCode?.trim();
    if (code != null && code.isNotEmpty) return code.toLowerCase();
    return null;
  }

  bool get _canDraft {
    final station = widget.stationId?.trim() ?? '';
    final type = _draftFormType;
    return station.isNotEmpty && type != null && type.isNotEmpty;
  }

  @override
  void initState() {
    super.initState();
    ObservationDraftStore.instance.addListener(_onLocalStorageChanged);
    LocalCatalogRecordStore.instance.addListener(_onLocalStorageChanged);
    _loadDraft();
  }

  @override
  void dispose() {
    ObservationDraftStore.instance.removeListener(_onLocalStorageChanged);
    LocalCatalogRecordStore.instance.removeListener(_onLocalStorageChanged);
    super.dispose();
  }

  void _onLocalStorageChanged() {
    if (mounted) setState(() {});
  }

  @override
  void didUpdateWidget(covariant CatalogObservationScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    final stationChanged =
        oldWidget.stationId?.trim() != widget.stationId?.trim();
    final typeChanged =
        oldWidget.formType != widget.formType ||
        oldWidget.formCode != widget.formCode;
    if (stationChanged || typeChanged) {
      _loadDraft(resetForm: true);
    }
  }

  void _loadDraft({bool resetForm = false}) {
    if (!_canDraft) {
      _draft = null;
      if (resetForm) _formGeneration++;
      return;
    }
    final draft = ObservationDraftStore.instance.get(
      widget.stationId!,
      _draftFormType!,
    );
    setState(() {
      _draft = draft;
      if (resetForm) _formGeneration++;
    });
  }

  void _persistDraft(Map<String, Object?> values) {
    if (!_canDraft) return;
    ObservationDraftStore.instance.save(
      stationId: widget.stationId!,
      formType: _draftFormType!,
      values: values,
    );
    _draft = ObservationDraftStore.instance.get(
      widget.stationId!,
      _draftFormType!,
    );
  }

  Future<void> _discardDraft() async {
    if (!_canDraft) return;
    final store = ObservationDraftStore.instance;
    final stationId = widget.stationId!.trim();
    final formType = _draftFormType!;
    final accountKey = store.activeAccountKey;
    final generation = _formGeneration;
    final draftAtConfirmation = store.get(stationId, formType);
    final confirmed = await ObservationDraftUi.confirmDiscard(context);
    if (!confirmed || !mounted) return;

    // The confirmation belongs to the exact account/station/form/draft that
    // opened it. A station switch, account switch, or newer field edit while
    // the dialog is open must never delete the newly visible draft.
    if (stationId != widget.stationId?.trim() ||
        formType != _draftFormType ||
        accountKey != store.activeAccountKey ||
        generation != _formGeneration ||
        !identical(store.get(stationId, formType), draftAtConfirmation)) {
      return;
    }

    store.clear(stationId, formType);
    setState(() {
      _draft = null;
      _formGeneration++;
    });
    ObservationDraftUi.showDiscardedSnack(context);
  }

  Widget? _draftBanner() => ObservationDraftUi.banner(_draft);

  bool get _isRainfallForm =>
      widget.formType == CatalogFormType.rainfall ||
      widget.formCode?.toLowerCase() == 'rainfall';

  bool get _isSoilForm =>
      widget.formType == CatalogFormType.soil ||
      widget.formCode?.toLowerCase() == 'soil';

  Map<String, Object?> _defaultInitialValues() {
    if (_isSoilForm) return const {'utcTime': '06'};
    if (!_isRainfallForm) return const {};

    final now = DateTime.now();
    final date = '${now.year.toString().padLeft(4, '0')}-'
        '${now.month.toString().padLeft(2, '0')}-'
        '${now.day.toString().padLeft(2, '0')}';
    final localTime = '${now.hour.toString().padLeft(2, '0')}:'
        '${now.minute.toString().padLeft(2, '0')}';
    // The legacy station implementation uses Syria UTC+3.
    final utcHour = (now.hour - 3 + 24) % 24;
    final utcTime = '${utcHour.toString().padLeft(2, '0')}:'
        '${now.minute.toString().padLeft(2, '0')}';
    return {
      'currentDate': date,
      'localTime': localTime,
      'utcTime': utcTime,
    };
  }

  Map<String, Object?> _initialFormValues() => {
    ..._defaultInitialValues(),
    ...?widget.initialRecordValues,
    ...?_draft?.values,
  };

  Widget? _rainfallWindowNotice() {
    if (!_isRainfallForm) return null;
    return const Padding(
      padding: EdgeInsets.fromLTRB(16, 8, 16, 0),
      child: Card(
        elevation: 0,
        child: Padding(
          padding: EdgeInsets.all(12),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(Icons.schedule_outlined),
              SizedBox(width: 10),
              Expanded(
                child: Text(
                  'وفق النموذج القديم، نافذة إرسال النشرة المطرية هي من 08:30 إلى 09:30 صباحاً بتوقيت المحطة. هذا تنبيه مرجعي فقط؛ الحفظ الحالي محلي ولا ينفذ إرسالاً خادمياً أو تحققاً من وقت الخادم.',
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Object? _snapshotValue(Object? value) {
    if (value is Map) {
      final snapshot = <String, Object?>{};
      for (final entry in value.entries) {
        if (entry.key is! String) {
          throw const FormatException('Catalogue value keys must be strings');
        }
        snapshot[entry.key as String] = _snapshotValue(entry.value);
      }
      return Map<String, Object?>.unmodifiable(snapshot);
    }
    if (value is List) {
      return List<Object?>.unmodifiable(value.map(_snapshotValue));
    }
    return value;
  }

  Map<String, Object?> _snapshotValues(Map<String, Object?> values) {
    final snapshot = <String, Object?>{};
    for (final entry in values.entries) {
      snapshot[entry.key] = _snapshotValue(entry.value);
    }
    return Map<String, Object?>.unmodifiable(snapshot);
  }

  Future<void> _onSubmit(
    BuildContext context,
    Map<String, Object?> values,
  ) async {
    if (!context.mounted) return;

    final formTypeAtStart = widget.formType;
    final stationIdAtStart = widget.stationId?.trim();
    if (formTypeAtStart != null &&
        stationIdAtStart != null &&
        stationIdAtStart.isNotEmpty) {
      // Snapshot every mutable input before crossing the async validation
      // boundary. The form may be rebuilt or its values map may be reused
      // while the local repository is still validating.
      final valuesAtStart = _snapshotValues(values);
      final accountAtStart =
          LocalCatalogRecordStore.instance.activeAccountKey;
      final draftAtStart = ObservationDraftStore.instance.get(
        stationIdAtStart,
        formTypeAtStart.code,
      );
      final generationAtStart = _formGeneration;
      final titleAtStart = widget.title;
      final existingRecordIdAtStart = widget.existingRecordId;
      final result = await _repo.submitLocal(
        type: formTypeAtStart,
        stationId: stationIdAtStart,
        values: valuesAtStart,
      );
      if (!context.mounted) return;

      // A local catalogue validation may be asynchronous. Never let its late
      // completion write a record into a newly selected station, account, or
      // replacement form generation.
      bool operationIsCurrent() =>
          context.mounted &&
          widget.stationId?.trim() == stationIdAtStart &&
          widget.formType == formTypeAtStart &&
          _formGeneration == generationAtStart &&
          LocalCatalogRecordStore.instance.activeAccountKey == accountAtStart;

      if (!operationIsCurrent()) {
        // The result belongs to a context that is no longer visible. Do not
        // surface a stale message through the newly selected station/account.
        return;
      }
      assert(!result.claimsServerPersistence);

      if (result.isSuccess) {
        await LocalCatalogRecordStore.instance.ensureLoaded();
        if (!context.mounted) return;
        if (!operationIsCurrent()) return;
        final recordStore = LocalCatalogRecordStore.instance;
        // Persist only the repository's validated, field-catalogue-scoped
        // snapshot. The original widget map may still contain stale values
        // from hidden conditional branches or caller-injected keys.
        final record = recordStore.upsert(
          id: existingRecordIdAtStart,
          stationId: stationIdAtStart,
          formType: formTypeAtStart.code,
          values: result.values,
          accountKey: accountAtStart,
        );
        final durablySaved = await recordStore.flush();
        if (!context.mounted) return;
        if (!operationIsCurrent()) return;
        if (!durablySaved || recordStore.getById(record.id) == null) {
          ScaffoldMessenger.maybeOf(context)?.showSnackBar(
            SnackBar(
              content: Text(
                recordStore.lastPersistError ??
                    'تعذر تأكيد الحفظ الدائم على الجهاز؛ بقيت المسودة دون حذف.',
              ),
            ),
          );
          return;
        }
        LocalNotificationStore.instance.add(
          titleAr: 'سجل محلي جديد',
          bodyAr:
              'حُفظ «${titleAtStart}» محلياً على المحطة (لا إرسال للخادم).',
          category: formTypeAtStart.code.contains('fault')
              ? 'fault'
              : 'observation',
          sourceKey: record.id,
        );
        var draftCleared = true;
        if (draftAtStart != null) {
          draftCleared = await ObservationDraftStore.instance
              .clearForAccountAndFlush(
                stationIdAtStart,
                formTypeAtStart.code,
                accountKey: accountAtStart,
                expectedDraft: draftAtStart,
              );
          if (!context.mounted) return;
          if (!operationIsCurrent()) return;
        }
        if (!context.mounted) return;
        if (mounted && operationIsCurrent()) {
          setState(() {
            _draft = null;
            _fieldErrors = const {};
            _formGeneration++;
          });
        }
        ScaffoldMessenger.maybeOf(context)?.showSnackBar(
          SnackBar(
            content: Text(
              !draftCleared
                  ? 'حُفظ السجل محلياً، لكن تعذر تأكيد حذف المسودة؛ احتُفظ بها للاستعادة الآمنة.'
                  : result.messageAr.isNotEmpty
                      ? result.messageAr
                      : 'حُفظ السجل محلياً فقط. لا إرسال إلى خادم METRA.',
            ),
          ),
        );
        return;
      }

      if (mounted && operationIsCurrent()) {
        setState(() {
          _fieldErrors = Map<String, String>.from(result.validationErrors);
          _formGeneration++;
        });
      }
      ScaffoldMessenger.maybeOf(context)?.showSnackBar(
        SnackBar(
          content: Text(
            result.messageAr.isNotEmpty
                ? result.messageAr
                : 'تعذر التحقق المحلي من القيم.',
          ),
        ),
      );
      return;
    }

    ScaffoldMessenger.maybeOf(context)?.showSnackBar(
      const SnackBar(
        content: Text(
          'تحقق محلي من الحقول فقط. لا يوجد حفظ خادمي لهذا النموذج.',
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Material(
            color: const Color(0xFFFFF7E8),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Icon(Icons.info_outline, color: Color(0xFF9A6700)),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'حفظ على الجهاز فقط — لا اتصال بخادم METRA',
                          style: TextStyle(
                            color: Color(0xFF9A6700),
                            fontWeight: FontWeight.bold,
                            fontSize: 13,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          'عدد الحقول: ${widget.fields.length} · المطلوبة: $_requiredCount'
                          '${widget.formCode == null ? '' : ' · الرمز: ${widget.formCode}'}. '
                          'الحفظ الإنتاجي يتطلب عقد API معتمداً وموافقة صريحة.',
                          style: const TextStyle(
                            color: Color(0xFF7C5E10),
                            height: 1.45,
                            fontSize: 12,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
          if (_isRainfallForm) _rainfallWindowNotice()!,
          if (ObservationDraftStore.instance.lastPersistError != null ||
              LocalCatalogRecordStore.instance.lastPersistError != null)
            Material(
              color: const Color(0xFFFFF1F0),
              child: ListTile(
                leading: const Icon(Icons.lock_outline, color: Color(0xFFB42318)),
                title: Text(
                  ObservationDraftStore.instance.lastPersistError ??
                      LocalCatalogRecordStore.instance.lastPersistError!,
                  style: const TextStyle(fontSize: 13),
                ),
              ),
            ),
          Expanded(
            child: MetraObservationForm(
              key: ValueKey('catalog-form-$_formGeneration'),
              title: widget.title,
              fields: widget.fields,
              submitLabel: 'حفظ محلي (بدون خادم)',
              initialValues: _initialFormValues(),
              fieldErrors: _fieldErrors,
              onValuesChanged: (values) {
                if (_fieldErrors.isNotEmpty) {
                  setState(() => _fieldErrors = const {});
                }
                if (_canDraft) {
                  _persistDraft(values);
                }
              },
              draftBanner: _draftBanner(),
              secondaryActionLabel: _draft != null && !_draft!.isEmpty
                  ? ObservationDraftUi.discardActionLabel
                  : null,
              onSecondaryAction: _draft != null && !_draft!.isEmpty
                  ? _discardDraft
                  : null,
              onSubmit: (values) => _onSubmit(context, values),
              embedded: true,
            ),
          ),
        ],
      ),
    );
  }
}
