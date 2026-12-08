import '../api/metra_api_client.dart';

/// Central Arabic error mapping for connected screens.
///
/// Never surfaces stack traces, tokens, or internal exception details to operators.
class MetraErrorPresenter {
  const MetraErrorPresenter._();

  /// Maps any thrown object to a short Arabic operator message.
  static String messageFor(Object error) {
    if (error is MetraApiException) {
      return forApiException(error);
    }
    final text = error.toString().toLowerCase();
    // Check timeout before generic connection keywords (e.g. "connection timed out").
    if (text.contains('timeout') || text.contains('timed out')) {
      return 'انتهت مهلة الاتصال بالخادم. أعد المحاولة لاحقاً.';
    }
    if (text.contains('socket') ||
        text.contains('network') ||
        text.contains('failed host lookup') ||
        text.contains('connection refused') ||
        text.contains('connection')) {
      return 'تعذر الاتصال بالخادم. تحقق من الشبكة ثم أعد المحاولة.';
    }
    return 'تعذر إتمام العملية. أعد المحاولة أو تواصل مع الدعم.';
  }

  /// Status-aware mapping for [MetraApiException].
  static String forApiException(MetraApiException error) {
    final specialized = switch (error.code) {
      'api_not_configured' => 'عنوان خدمة METRA غير مضبوط. راجع إعدادات الاتصال.',
      'authentication_required' => 'انتهت الجلسة أو يلزم تسجيل الدخول مجدداً.',
      'invalid_station_id' => 'معرف المحطة غير صالح.',
      'invalid_observation_id' => 'معرف الرصدة غير صالح.',
      'invalid_idempotency_key' => 'مفتاح العملية غير صالح؛ احتفظ بالمسودة واطلب المساعدة.',
      'unsupported_observation_type' => 'نوع الرصد غير مدعوم للإرسال.',
      'unsupported_observation_validation' => 'نوع الرصد غير مدعوم للتحقق.',
      'network_unavailable' => 'تعذر الاتصال بالخادم. احتُفظ بالمسودة ويمكن إعادة المحاولة.',
      'timeout' => 'انتهت مهلة الطلب، ولا يمكن الجزم إن كان الخادم قد قبله. احتفظ بالمسودة وأعد المحاولة بالعملية نفسها لتجنب التكرار.',
      'invalid_limit' || 'invalid_pagination' => 'معاملات التصفح غير صالحة.',
      'invalid_observation_decision' => 'قرار المراجعة غير مدعوم.',
      'decision_note_required' => 'يجب إدخال سبب الإرجاع للتصحيح.',
      'registration_rejection_reason_required' => 'يجب إدخال سبب رفض طلب التسجيل.',
      _ => null,
    };
    if (specialized != null) return specialized;

    return switch (error.statusCode) {
      400 || 422 => 'البيانات المرسلة غير صالحة. راجع الحقول وأعد المحاولة.',
      401 => 'انتهت الجلسة أو يلزم تسجيل الدخول مجدداً.',
      403 => 'لا تملك صلاحية تنفيذ هذه العملية.',
      404 => 'المورد المطلوب غير موجود أو لم يعد متاحاً.',
      408 => 'انتهت مهلة الطلب؛ احتفظ بالمسودة وأعد المحاولة بنفس مفتاح العملية.',
      409 => 'تعارض في الطلب. قد تكون العملية نُفذت مسبقاً.',
      429 => 'تم تجاوز حد الطلبات. انتظر قليلاً ثم أعد المحاولة.',
      >= 500 => 'حدث خطأ في الخادم. احتفظ بالمسودة وحاول لاحقاً.',
      _ => 'تعذر إتمام العملية. أعد المحاولة أو تواصل مع الدعم.',
    };
  }

  /// Observation submit (hourly / daily / phenomenon).
  static String submitMessage(MetraApiException error) {
    if (error.statusCode == 409) {
      return 'تعارض في الإرسال. قد تكون الرصدة مُرسلة مسبقاً.';
    }
    if (error.statusCode == 403) {
      return 'لا تملك صلاحية إرسال أرصاد لهذه المحطة.';
    }
    if (error.statusCode == 401) {
      return 'انتهت الجلسة. سجّل الدخول مجدداً ثم أعد الإرسال.';
    }
    return forApiException(error);
  }

  /// Review decisions (approve / return).
  static String reviewDecisionMessage(MetraApiException error) {
    final code = error.code.toLowerCase();
    if (code == 'observation_decision_rejected' || error.statusCode == 409) {
      return 'تمت معالجة النشرة مسبقاً أو تغيرت حالتها';
    }
    if (error.statusCode == 401 || code == 'authentication_required') {
      return 'انتهت الجلسة. سجّل الدخول مجدداً ثم أعد المحاولة.';
    }
    if (error.statusCode == 403) {
      return 'ليست لديك صلاحية تنفيذ هذا القرار';
    }
    if (error.statusCode == 404) {
      return 'النشرة غير موجودة أو لم تعد متاحة.';
    }
    if (code == 'decision_note_required') {
      return 'يجب إدخال سبب الإرجاع للتصحيح.';
    }
    if (code == 'decision_note_too_long' || code == 'invalid_decision_note') {
      return 'نص الملاحظة غير صالح أو أطول من الحد المسموح.';
    }
    return forApiException(error);
  }

  /// Queue / list load (review screen, station admin observations tab).
  static String queueLoadMessage(Object error) {
    if (error is MetraApiException) {
      if (error.statusCode == 401) {
        return 'يرجى تسجيل الدخول أولاً';
      }
      if (error.statusCode == 403) {
        return 'ليس لديك صلاحية مراجعة نشرات هذه المحطة';
      }
      if (error.statusCode == 404) {
        return 'طابور المراجعة غير متاح لهذه المحطة.';
      }
      return forApiException(error);
    }
    return messageFor(error);
  }

  /// Station registration review (admin).
  static String registrationDecisionMessage(MetraApiException error) {
    return switch (error.statusCode) {
      401 => 'انتهت الجلسة. سجّل الدخول مجدداً.',
      403 => 'لا تملك صلاحية مراجعة طلبات هذه المحطة.',
      404 => 'طلب التسجيل غير موجود.',
      409 => 'تم اتخاذ قرار مسبقاً على هذا الطلب.',
      503 => 'خدمة مراجعة التسجيل غير متاحة حالياً.',
      _ => forApiException(error),
    };
  }

  /// Station role assignment request / decision / revoke.
  static String assignmentMessage(MetraApiException error) {
    final code = error.code.toLowerCase();
    if (code.contains('invalid_assignment_role') ||
        code == 'assignment_role_unavailable') {
      return 'الدور المطلوب غير متاح للتعيين على هذه المحطة.';
    }
    if (code == 'target_account_not_active') {
      return 'حساب المستخدم المستهدف غير نشط.';
    }
    if (code == 'target_authority_membership_required') {
      return 'المستخدم المستهدف يفتقد عضوية الجهة المطلوبة.';
    }
    if (code == 'station_not_available') {
      return 'المحطة غير متاحة لطلب التعيين.';
    }
    return switch (error.statusCode) {
      401 => 'انتهت الجلسة. سجّل الدخول مجدداً.',
      403 => 'لا تملك صلاحية إدارة تعيينات هذه المحطة.',
      404 => 'طلب التعيين غير موجود.',
      409 => 'تعارض في طلب التعيين. قد يكون مُعالجاً مسبقاً.',
      503 => 'خدمة تعيين المستخدمين غير متاحة حالياً.',
      _ => forApiException(error),
    };
  }
}
