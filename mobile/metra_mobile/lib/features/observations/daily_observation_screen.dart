import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../../core/api/metra_api_client.dart';
import '../../core/catalog/observation_field_catalogs.dart';
import '../../core/drafts/observation_draft_store.dart';
import '../../core/drafts/observation_draft_ui.dart';
import '../../core/observations/observation_submit_flow.dart';
import '../../core/widgets/metra_observation_form.dart';

/// Daily observation entry bound to the approved .NET validation/submit API.
class DailyObservationScreen extends StatefulWidget {
  const DailyObservationScreen({
    super.key,
    required this.api,
    required this.stationId,
  });

  final MetraApiClient api;
  final String stationId;

  @override
  State<DailyObservationScreen> createState() => _DailyObservationScreenState();
}

class _DailyObservationScreenState extends State<DailyObservationScreen> {
  static const _formType = 'daily';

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
  void didUpdateWidget(covariant DailyObservationScreen oldWidget) {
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

  Widget? _draftBanner() => ObservationDraftUi.banner(_draft);

  Map<String, Object?> _initialValues() {
    final values = Map<String, Object?>.from(
      _draft?.values ?? const <String, Object?>{},
    );
    const validTypes = {'24h', '06utc', '18utc'};
    final currentType = values['reportType']?.toString().trim().toLowerCase();

    if (values.containsKey('reportType')) {
      // An explicit but invalid selector is not eligible for legacy fallback.
      // Default to the strict 24-hour rule so stale draft keys cannot weaken
      // validation after a partially completed migration.
      values['reportType'] =
          currentType != null && validTypes.contains(currentType)
          ? currentType
          : '24h';
    } else {
      const legacySelectors = {
        'report24h': '24h',
        'report06UTC': '06utc',
        'report18UTC': '18utc',
      };
      final selected = legacySelectors.entries
          .where((entry) {
            final value = values[entry.key];
            return value != null && value.toString().trim().isNotEmpty;
          })
          .map((entry) => entry.value)
          .toList();
      values['reportType'] = selected.length == 1 ? selected.single : '24h';
    }

    // Migrate old draft selector keys to the single typed selector.
    values.remove('report24h');
    values.remove('report06UTC');
    values.remove('report18UTC');
    return values;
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
        successMessageAr:
            'أُرسلت الرصدة اليومية إلى الخادم. يمكنك متابعتها من تبويب المراجعة.',
        validationFallbackAr: 'رفض الخادم بيانات الرصد اليومي.',
        stillCurrent: () =>
            mounted &&
            stationId == widget.stationId &&
            generation == _formGeneration &&
            accountKey == drafts.activeAccountKey,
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

  void _insertSampleData() {
    final now = DateTime.now();
    final date = '${now.year.toString().padLeft(4, '0')}-'
        '${now.month.toString().padLeft(2, '0')}-'
        '${now.day.toString().padLeft(2, '0')}';
    final sample = <String, Object?>{
      'currentDate': date,
      'report24h': '24h',
      'minTemp': '12.3',
      'maxTemp': '28.4',
      'precipitation': '000.0',
      'snowThickness': '000',
      'precipitationTrace': '',
      'thunderstorm': false,
      'hail': false,
      'snow': false,
      'rain': true,
      'frost': false,
      'fog': false,
      'mist': false,
      'dustStorm': false,
      'blowingDust': false,
      'haze': false,
      'stormyWind': false,
      'evaporation': '03.2',
      'sunshineDuration': '08.5',
      'sunshinePercentage': '071',
      'maxGustSpeed': '12',
      'maxGustDirection': '18',
      'maxGustTime': '14.5',
      'maxHumidity': '090',
      'maxHumidityTime': '06.0',
      'minHumidity': '035',
      'minHumidityTime': '14.0',
      'observerNotes': 'بيانات تجريبية للتدريب فقط — لا تمثل رصداً حقيقياً.',
      'responsibilityAgreement': true,
    };
    ObservationDraftStore.instance.save(
      stationId: widget.stationId,
      formType: _formType,
      values: sample,
    );
    setState(() {
      _draft = ObservationDraftStore.instance.get(widget.stationId, _formType);
      _fieldErrors = const {};
      _formGeneration++;
    });
  }

  Future<void> _previewReport() async {
    final values = _draft?.values ?? const <String, Object?>{};
    final rows = ObservationFieldCatalogs.daily
        .where((field) => values[field.id] != null &&
            values[field.id].toString().trim().isNotEmpty)
        .map((field) {
      final raw = values[field.id];
      final value = raw is bool ? (raw ? 'نعم' : 'لا') : raw.toString();
      final unit = field.unit == null ? '' : ' ${field.unit}';
      return (label: field.label, value: '$value$unit');
    }).toList(growable: false);

    await showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('معاينة النشرة اليومية'),
        content: SizedBox(
          width: 520,
          child: rows.isEmpty
              ? const Text('لا توجد بيانات محفوظة للمعاينة. أدخل البيانات أولاً.')
              : SingleChildScrollView(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const Text(
                        'معاينة محلية للمراجعة فقط — لا يتم إرسالها أو اعتمادها.',
                        style: TextStyle(fontWeight: FontWeight.w600),
                      ),
                      const SizedBox(height: 12),
                      for (final row in rows)
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 5),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Expanded(
                                flex: 5,
                                child: Text(row.label,
                                    style: const TextStyle(fontWeight: FontWeight.w600)),
                              ),
                              const SizedBox(width: 8),
                              Expanded(flex: 4, child: Text(row.value)),
                            ],
                          ),
                        ),
                    ],
                  ),
                ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const Text('إغلاق'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Padding(
          padding: const EdgeInsetsDirectional.fromSTEB(16, 8, 16, 0),
          child: Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              // Synthetic meteorological values are a development aid only.
              // Never expose sample-data insertion in production builds, where
              // a user could accidentally submit fabricated observations.
              if (kDebugMode)
                OutlinedButton.icon(
                  key: const Key('daily-sample-data'),
                  onPressed: _submitting ? null : _insertSampleData,
                  icon: const Icon(Icons.science_outlined),
                  label: const Text('إدخال بيانات تجريبية'),
                ),
              OutlinedButton.icon(
                key: const Key('daily-preview-report'),
                onPressed: _previewReport,
                icon: const Icon(Icons.preview_outlined),
                label: const Text('معاينة النشرة'),
              ),
            ],
          ),
        ),
        Expanded(
          child: MetraObservationForm(
      key: ValueKey('daily-form-${widget.stationId}-$_formGeneration'),
      title: 'الرصد اليومي',
      fields: ObservationFieldCatalogs.daily,
      initialValues: _initialValues(),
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
          : 'التحقق وإرسال الرصد اليومي',
      embedded: true,
          ),
        ),
      ],
    );
  }
}
