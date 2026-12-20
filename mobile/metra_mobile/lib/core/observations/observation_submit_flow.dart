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

  factory ObservationSubmitOutcome.success(
    String messageAr, {
    bool clearedDraft = true,
  }) =>
      ObservationSubmitOutcome._(
        succeeded: true,
        messageAr: messageAr,
        clearedDraft: clearedDraft,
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

  /// Test-only phase observer; emits no user data or payload contents.
  static void Function(String phase)? phaseObserverForTesting;

  void _tracePhase(String phase) {
    phaseObserverForTesting?.call(phase);
  }

  // Coalesce identical concurrent submissions from this flow instance. The
  // durable identity store still protects retries after the future completes
  // or the application restarts.
  final Map<String, Future<ObservationSubmitOutcome>> _inFlight = {};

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

  /// Produces a stable JSON representation so equivalent payload maps with
  /// different insertion order retain the same retry identity.
  Object? _canonicalize(Object? value) {
    if (value is Map) {
      final rawKeys = value.keys.toList();
      if (rawKeys.any((key) => key is! String)) {
        throw const FormatException('Observation payload keys must be strings');
      }
      final keys = rawKeys.cast<String>()..sort();
      final normalized = <String, Object?>{};
      for (final key in keys) {
        normalized[key] = _canonicalize(value[key]);
      }
      return normalized;
    }
    if (value is List) return value.map(_canonicalize).toList(growable: false);
    return value;
  }

  Future<ObservationSubmitOutcome> validateAndSubmit({
    required String formType,
    required String stationId,
    required Map<String, Object?> values,
    required String successMessageAr,
    required String validationFallbackAr,
    bool Function()? stillCurrent,
  }) {
    final accountAtStart = _drafts.activeAccountKey;
    if (accountAtStart == null || accountAtStart.isEmpty) {
      return Future.value(ObservationSubmitOutcome.failure(
        'تعذر تحديد الحساب النشط بأمان؛ لم يتم حفظ المسودة أو إرسال الرصد. سجّل الدخول مجدداً ثم أعد المحاولة.',
      ));
    }

    late final Map<String, Object?> submissionValues;
    late final String inFlightKey;
    try {
      // Snapshot and canonicalize before registering the in-flight operation.
      submissionValues =
          Map<String, Object?>.from(_canonicalize(values) as Map);
      inFlightKey = jsonEncode([
        accountAtStart,
        formType,
        stationId,
        _canonicalize(submissionValues),
      ]);
    } catch (error) {
      return Future.value(ObservationSubmitOutcome.failure(
        MetraErrorPresenter.messageFor(error),
      ));
    }

    final existing = _inFlight[inFlightKey];
    if (existing != null) return existing;

    final operation = _validateAndSubmitSnapshot(
      accountAtStart: accountAtStart,
      formType: formType,
      stationId: stationId,
      submissionValues: submissionValues,
      successMessageAr: successMessageAr,
      validationFallbackAr: validationFallbackAr,
      stillCurrent: stillCurrent,
    );
    _inFlight[inFlightKey] = operation;
    return operation.whenComplete(() {
      if (identical(_inFlight[inFlightKey], operation)) {
        _inFlight.remove(inFlightKey);
      }
    });
  }

  Future<ObservationSubmitOutcome> _validateAndSubmitSnapshot({
    required String accountAtStart,
    required String formType,
    required String stationId,
    required Map<String, Object?> submissionValues,
    required String successMessageAr,
    required String validationFallbackAr,
    bool Function()? stillCurrent,
  }) async {
    bool contextIsCurrent() =>
        _drafts.activeAccountKey == accountAtStart &&
        (stillCurrent == null || stillCurrent());

    // The caller may have switched station/account immediately before this
    // method was entered. Reject that stale invocation before it can write a
    // draft into a context that is no longer selected.
    if (!contextIsCurrent()) {
      return ObservationSubmitOutcome.failure(
        'تغيّر الحساب أو سياق المحطة قبل بدء العملية؛ لم تُحفظ المسودة ولم يبدأ الإرسال.',
      );
    }

    try {
      _tracePhase('draft-save:start');
      _retainDraft(stationId, formType, submissionValues);
      _tracePhase('draft-flush:start');
      await _drafts.flush();
      _tracePhase('draft-flush:done');
      if (!_drafts.isPersistenceHealthy) {
        return ObservationSubmitOutcome.failure(
          'تعذر حفظ المسودة في التخزين المحلي الآمن؛ لم يتم إرسال الرصد. تحقق من مساحة الجهاز وإعدادات التخزين ثم أعد المحاولة.',
        );
      }
      final retainedDraft = _drafts.getForAccount(
        stationId,
        formType,
        accountKey: accountAtStart,
      );
      if (retainedDraft == null) {
        return ObservationSubmitOutcome.failure(
          'تعذر استعادة لقطة المسودة المحفوظة؛ لم يتم إرسال الرصد.',
        );
      }
      if (!contextIsCurrent()) {
        return ObservationSubmitOutcome.failure(
          'تغيّر الحساب أو سياق المحطة أثناء العملية؛ أُوقف الإرسال وحُفظت المسودة للحساب الأصلي.',
        );
      }

      // Pin both validation and submission to the same authenticated session.
      // Otherwise a token refresh/account switch between requests could submit
      // the payload under a different user's credentials.
      _tracePhase('token:start');
      final accessToken = await api.requireAccessToken();
      _tracePhase('token:done');
      if (!contextIsCurrent()) {
        return ObservationSubmitOutcome.failure(
          'تغيّر الحساب أو سياق المحطة أثناء تجهيز الجلسة؛ لم يبدأ التحقق أو الإرسال.',
        );
      }

      _tracePhase('validation:start');
      final validation = await api.validateObservation(
        observationType: formType,
        values: submissionValues,
        accessToken: accessToken,
      );
      _tracePhase('validation:done(valid=${validation.isValid})');
      if (!contextIsCurrent()) {
        return ObservationSubmitOutcome.failure(
          'تغيّر الحساب أو سياق المحطة أثناء التحقق؛ لم يتم إرسال الرصد.',
        );
      }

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

      if (!contextIsCurrent()) {
        return ObservationSubmitOutcome.failure(
          'تغيّر الحساب أو سياق المحطة؛ لم يتم إرسال الرصد.',
        );
      }

      final fingerprint = jsonEncode({
        'formType': formType,
        'stationId': stationId,
        'values': _canonicalize(submissionValues),
      });
      final accountScope = accountAtStart;
      _tracePhase('identity:start');
      final pending = await _identities.getOrCreate(
        accountScope: accountScope,
        fingerprint: fingerprint,
        formType: formType,
        stationId: stationId,
      );
      _tracePhase('identity:done');

      if (!contextIsCurrent()) {
        return ObservationSubmitOutcome.failure(
          'تغيّر الحساب أو سياق المحطة قبل الإرسال؛ لم يتم إرسال الرصد.',
        );
      }

      _tracePhase('submit:start');
      await api.submitObservation(
        stationId: stationId,
        idempotencyKey: pending.idempotencyKey,
        observationType: formType,
        observedAt: pending.observedAt,
        payload: submissionValues,
        submit: true,
        accessToken: accessToken,
      );
      _tracePhase('submit:done');

      // The request may have completed while the user switched accounts or
      // stations. Preserve the original draft and retry identity in that case.
      if (!contextIsCurrent()) {
        return ObservationSubmitOutcome.failure(
          'تغيّر الحساب أو سياق المحطة أثناء الإرسال؛ لم تُحذف المسودة أو هوية المحاولة. تحقق من سجل الإرسال قبل إعادة المحاولة.',
        );
      }

      // The server has confirmed success. First make the draft deletion
      // durable; only then retire the retry identity. This ordering prevents
      // a failed disk write from leaving a recoverable draft without its
      // original idempotency key.
      final draftCleared = await _drafts.clearForAccountAndFlush(
        stationId,
        formType,
        accountKey: accountAtStart,
        expectedDraft: retainedDraft,
      );
      if (!draftCleared) {
        return ObservationSubmitOutcome.success(
          '$successMessageAr تعذّر تثبيت حذف المسودة محلياً؛ احتُفظ بهوية المحاولة لتفادي إعادة الإرسال المكرر.',
          clearedDraft: false,
        );
      }

      try {
        await _identities.remove(
          accountScope: accountScope,
          fingerprint: fingerprint,
        );
      } catch (_) {
        // Keep the original retry identity and restore the accepted payload
        // as a draft when possible. The server has already accepted it.
        _drafts.save(
          stationId: stationId,
          formType: formType,
          values: submissionValues,
        );
        await _drafts.flush();
        return ObservationSubmitOutcome.success(
          '$successMessageAr تعذّر إكمال تنظيف هوية المحاولة؛ راجع المسودة المحفوظة.',
          clearedDraft: false,
        );
      }

      return ObservationSubmitOutcome.success(
        successMessageAr,
        clearedDraft: true,
      );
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
