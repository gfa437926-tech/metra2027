import 'package:flutter/material.dart';

import '../../core/api/metra_api_client.dart';
import '../../core/catalog/phenomenon_field_catalog.dart';
import '../../core/drafts/observation_draft_store.dart';
import '../../core/drafts/observation_draft_ui.dart';
import '../../core/observations/observation_submit_flow.dart';
import '../../core/widgets/metra_observation_form.dart';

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

  late ObservationSubmitFlow _flow;
  bool _submitting = false;
  ObservationDraft? _draft;
  Map<String, String> _fieldErrors = const {};
  int _formGeneration = 0;

  String? _observedAccountKey;

  @override
  void initState() {
    super.initState();
    _flow = ObservationSubmitFlow(api: widget.api);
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
    final apiChanged = !identical(oldWidget.api, widget.api);
    final stationChanged = oldWidget.stationId != widget.stationId;
    if (apiChanged || stationChanged) {
      // Bind future submissions to the replacement authenticated API client.
      // Incrementing the form generation makes every in-flight response from
      // the previous client/station stale before it can mutate this screen.
      _flow = ObservationSubmitFlow(api: widget.api);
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
