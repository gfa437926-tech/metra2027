import 'dart:convert';

import '../api/metra_api_client.dart';
import '../drafts/observation_draft_store.dart';
import '../errors/metra_error_presenter.dart';

/// Result of a connected observation validate+submit attempt.
class ObservationSubmitOutcome {
  const ObservationSubmitOutcome._({
    required this.succeeded,
    required this.messageAr,
    this.clearedDraft = false,
    this.fieldErrors = const {},
  });

  factory ObservationSubmitOutcome.success(String messageAr) =>
      ObservationSubmitOutcome._(
        succeeded: true,
        messageAr: messageAr,
        clearedDraft: true,
      );

  factory ObservationSubmitOutcome.failure(
    String messageAr, {
    Map<String, String> fieldErrors = const {},
  }) =>
      ObservationSubmitOutcome._(
        succeeded: false,
        messageAr: messageAr,
        fieldErrors: fieldErrors,
      );

  final bool succeeded;
  final String messageAr;
  final bool clearedDraft;

  /// Server validation issues keyed by field id (may be empty for transport errors).
  final Map<String, String> fieldErrors;
}

/// Shared validate → submit → draft-clear flow for hourly/daily/phenomenon.
///
/// Station/generation guards remain the caller's responsibility around this
/// call so a late response never mutates a switched station.
class ObservationSubmitFlow {
  ObservationSubmitFlow({required this.api, ObservationDraftStore? draftStore})
      : _drafts = draftStore ?? ObservationDraftStore.instance;

  final MetraApiClient api;
  final ObservationDraftStore _drafts;

  String? _pendingPayloadFingerprint;
  String? _pendingIdempotencyKey;
  DateTime? _pendingObservedAt;

  void resetPending() {
    _pendingPayloadFingerprint = null;
    _pendingIdempotencyKey = null;
    _pendingObservedAt = null;
  }

  /// Persist values before network so a crash/offline mid-flight does not lose input.
  void _retainDraft(
    String stationId,
    String formType,
    Map<String, Object?> values,
  ) {
    _drafts.save(
      stationId: stationId,
      formType: formType,
      values: values,
    );
  }

  Map<String, String> _fieldErrorMap(List<MetraValidationIssue> issues) {
    final out = <String, String>{};
    for (final issue in issues) {
      final key = issue.field.trim();
      if (key.isEmpty) continue;
      out.putIfAbsent(key, () => issue.message);
    }
    return out;
  }

  Future<ObservationSubmitOutcome> validateAndSubmit({
    required String formType,
    required String stationId,
    required Map<String, Object?> values,
    required String successMessageAr,
    required String validationFallbackAr,
    bool Function()? stillCurrent,
  }) async {
    _retainDraft(stationId, formType, values);

    try {
      final validation = await api.validateObservation(
        observationType: formType,
        values: values,
      );
      if (!validation.isValid) {
        final fieldErrors = _fieldErrorMap(validation.issues);
        final message = validation.issues.isEmpty
            ? validationFallbackAr
            : validation.issues.first.message;
        return ObservationSubmitOutcome.failure(
          message,
          fieldErrors: fieldErrors,
        );
      }

      if (stillCurrent != null && !stillCurrent()) {
        return ObservationSubmitOutcome.failure(
          'تم إلغاء الإرسال لأن سياق المحطة أو النموذج تغيّر.',
        );
      }

      final fingerprint = jsonEncode({
        'formType': formType,
        'stationId': stationId,
        'values': values,
      });
      if (_pendingPayloadFingerprint != fingerprint ||
          _pendingIdempotencyKey == null) {
        _pendingPayloadFingerprint = fingerprint;
        _pendingIdempotencyKey = <String>[
          formType,
          stationId,
          DateTime.now().toUtc().microsecondsSinceEpoch.toString(),
        ].join('-');
        _pendingObservedAt = DateTime.now().toUtc();
      }

      await api.submitObservation(
        stationId: stationId,
        idempotencyKey: _pendingIdempotencyKey!,
        observationType: formType,
        observedAt: _pendingObservedAt!,
        payload: values,
        submit: true,
      );

      resetPending();
      _drafts.clear(stationId, formType);
      return ObservationSubmitOutcome.success(successMessageAr);
    } on MetraApiException catch (error) {
      return ObservationSubmitOutcome.failure(
        MetraErrorPresenter.submitMessage(error),
      );
    } catch (error) {
      return ObservationSubmitOutcome.failure(
        MetraErrorPresenter.messageFor(error),
      );
    }
  }
}
