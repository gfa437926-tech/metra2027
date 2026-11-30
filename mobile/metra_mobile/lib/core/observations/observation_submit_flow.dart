import 'dart:convert';

import '../api/metra_api_client.dart';
import '../drafts/observation_draft_store.dart';
import '../errors/metra_error_presenter.dart';
import 'observation_submission_identity_store.dart';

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
  ObservationSubmitFlow({
    required this.api,
    ObservationDraftStore? draftStore,
    ObservationSubmissionIdentityStore? identityStore,
  })  : _drafts = draftStore ?? ObservationDraftStore.instance,
        _identities = identityStore ?? ObservationSubmissionIdentityStore.instance;

  final MetraApiClient api;
  final ObservationDraftStore _drafts;
  final ObservationSubmissionIdentityStore _identities;

  /// Durable identities intentionally survive flow recreation and app restart.
  /// This legacy hook remains as a no-op for callers compiled against it.
  void resetPending() {}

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
      await _drafts.flush();
      if (!_drafts.isPersistenceHealthy) {
        return ObservationSubmitOutcome.failure(
          'تعذر حفظ المسودة في التخزين المحلي الآمن؛ لم يتم إرسال الرصد. تحقق من مساحة الجهاز وإعدادات التخزين ثم أعد المحاولة.',
        );
      }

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
      final accountScope = _drafts.activeAccountKey ?? 'unassigned-account';
      final pending = await _identities.getOrCreate(
        accountScope: accountScope,
        fingerprint: fingerprint,
        formType: formType,
        stationId: stationId,
      );

      await api.submitObservation(
        stationId: stationId,
        idempotencyKey: pending.idempotencyKey,
        observationType: formType,
        observedAt: pending.observedAt,
        payload: values,
        submit: true,
      );

      // The server has confirmed success. If local cleanup fails, retain the
      // same key so a later retry cannot silently become a new submission.
      try {
        await _identities.remove(
          accountScope: accountScope,
          fingerprint: fingerprint,
        );
      } catch (_) {
        // Do not report a failed submission after the server accepted it.
      }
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
