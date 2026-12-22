import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';

import '../../api_config.dart';
import '../../features/home/metra_home.dart';
import '../api/metra_api_client.dart';
import 'metra_local_auth.dart';

/// The Flutter client currently supports only the PostgreSQL local API
/// identity flow. A remote PostgreSQL identity provider is not yet available,
/// so hosted modes fail closed instead of falling back to another provider.
bool isLocalAuthEnabledForMode(
  String backendMode, {
  required bool isWeb,
}) =>
    backendMode == 'local' && !isWeb;

bool get isMetraLocalAuthConfigured =>
    isLocalAuthEnabledForMode(ApiConfig.backendMode, isWeb: kIsWeb) &&
    ApiConfig.isLocalMode &&
    ApiConfig.isConfigured;

bool get isMetraApiConfigured => ApiConfig.isConfigured;

bool get isMetraAppAuthConfigured =>
    isMetraLocalAuthConfigured && isMetraApiConfigured;

class MetraAuthGate extends StatefulWidget {
  const MetraAuthGate({super.key});

  @override
  State<MetraAuthGate> createState() => _MetraAuthGateState();
}

class _MetraAuthGateState extends State<MetraAuthGate> {
  MetraLocalAuthSession? _localSession;
  MetraApiClient? _api;
  bool _signedIn = false;
  bool _restoring = false;
  MetraLocalSetupStatus? _localSetupStatus;
  String? _localSetupStatusMessage;

  @override
  void initState() {
    super.initState();
    if (!isMetraAppAuthConfigured) return;

    _localSession = MetraLocalAuthSession();
    _api = MetraApiClient(
      accessTokenProvider: () => _localSession!.accessToken(),
    );
    _restoring = true;
    _restoreLocalSession();
  }

  Future<void> _restoreLocalSession() async {
    final session = _localSession;
    if (session == null) {
      if (mounted) setState(() => _restoring = false);
      return;
    }

    try {
      await session.restore();
    } catch (_) {
      try {
        await session.signOut();
      } catch (_) {}
    }

    // A stored token is never accepted as proof that its account remains
    // active. Re-check the PostgreSQL identity on every app start.
    try {
      _localSetupStatus = await session.fetchSetupStatus();
      if (session.isSignedIn && _localSetupStatus?.canSignIn != true) {
        await session.signOut();
      }
    } on MetraLocalAuthException {
      _localSetupStatus = null;
      _localSetupStatusMessage =
          'تعذر التحقق من حالة الخادم المحلي. أُغلقت الجلسة المحلية حتى يعود الاتصال الآمن.';
      try {
        await session.signOut();
      } catch (_) {}
    } catch (_) {
      _localSetupStatus = null;
      _localSetupStatusMessage =
          'تعذر قراءة حالة التهيئة المحلية. أُغلقت الجلسة المحلية حتى يكتمل التحقق.';
      try {
        await session.signOut();
      } catch (_) {}
    }

    if (!mounted) return;
    setState(() {
      _signedIn = session.isSignedIn;
      _restoring = false;
    });
  }

  Future<void> _refreshLocalSetupStatus() async {
    final session = _localSession;
    if (_restoring || session == null) return;

    setState(() => _restoring = true);
    _localSetupStatus = null;
    _localSetupStatusMessage = null;
    try {
      _localSetupStatus = await session.fetchSetupStatus();
    } on MetraLocalAuthException {
      _localSetupStatusMessage =
          'تعذر التحقق من حالة الخادم المحلي. تحقق من تشغيل PostgreSQL وواجهة METRA المحلية.';
    } catch (_) {
      _localSetupStatusMessage = 'تعذر قراءة حالة التهيئة المحلية.';
    } finally {
      if (mounted) setState(() => _restoring = false);
    }
  }

  Future<void> _signInLocal(String password) async {
    final session = _localSession;
    if (session == null) {
      throw const MetraLocalAuthException(503, 'local_auth_unavailable');
    }

    // A read-only server readiness check must authorize sign-in first.
    final status = await session.fetchSetupStatus();
    _localSetupStatus = status;
    if (!status.canSignIn) {
      throw const MetraLocalAuthException(503, 'local_auth_not_ready');
    }

    await session.signIn(password);
    if (mounted) setState(() => _signedIn = true);
  }

  Future<void> _signOutLocal() async {
    final session = _localSession;
    if (session == null) return;
    try {
      await session.signOut();
    } finally {
      if (mounted) setState(() => _signedIn = false);
    }
  }

  @override
  void dispose() {
    _api?.close();
    _localSession?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!isMetraAppAuthConfigured || _api == null || _localSession == null) {
      return const MetraConfigurationScreen();
    }
    if (_restoring) {
      return const Scaffold(
        body: Center(child: CircularProgressIndicator()),
      );
    }
    if (!_signedIn) {
      return MetraLoginScreen(
        onLocalSignIn: _signInLocal,
        localSetupStatus: _localSetupStatus,
        localSetupStatusMessage: _localSetupStatusMessage,
        onLocalStatusRefresh: _refreshLocalSetupStatus,
      );
    }
    return MetraHome(
      api: _api!,
      userId: _localSession!.userId,
      localAuthMode: true,
      onSignOut: _signOutLocal,
    );
  }
}

class MetraLoginScreen extends StatefulWidget {
  const MetraLoginScreen({
    super.key,
    this.onLocalSignIn,
    this.localSetupStatus,
    this.localSetupStatusMessage,
    this.onLocalStatusRefresh,
  });

  final Future<void> Function(String password)? onLocalSignIn;
  final MetraLocalSetupStatus? localSetupStatus;
  final String? localSetupStatusMessage;
  final Future<void> Function()? onLocalStatusRefresh;

  @override
  State<MetraLoginScreen> createState() => _MetraLoginScreenState();
}

class _MetraLoginScreenState extends State<MetraLoginScreen> {
  final _formKey = GlobalKey<FormState>();
  final _password = TextEditingController();
  bool _busy = false;
  bool _obscure = true;
  String? _error;

  bool get _canSignIn =>
      widget.onLocalSignIn != null &&
      widget.localSetupStatus?.canSignIn == true;

  Future<void> _refreshLocalStatus() async {
    if (_busy || widget.onLocalStatusRefresh == null) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await widget.onLocalStatusRefresh!();
    } catch (_) {
      if (mounted) {
        setState(() => _error = 'تعذرت إعادة فحص حالة الخادم المحلي.');
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  void dispose() {
    _password.dispose();
    super.dispose();
  }

  Future<void> _signIn() async {
    if (!_canSignIn || !_formKey.currentState!.validate() || _busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await widget.onLocalSignIn!(_password.text);
    } on MetraLocalAuthException catch (error) {
      final safe = switch (error.statusCode) {
        400 => 'كلمة مرور الدخول المحلي غير صالحة.',
        401 => 'كلمة مرور الدخول المحلي غير صحيحة.',
        408 => 'انتهت مهلة الاتصال بالخادم المحلي.',
        429 => 'محاولات كثيرة. انتظر دقيقة ثم حاول مجدداً.',
        503 => 'المصادقة المحلية غير جاهزة. تحقق من إعدادات الخادم وقاعدة البيانات.',
        _ => 'تعذر تسجيل الدخول المحلي.',
      };
      if (mounted) setState(() => _error = safe);
    } catch (_) {
      if (mounted) {
        setState(() => _error = 'تعذر الاتصال بخدمة تسجيل الدخول المحلية.');
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        body: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: Card(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Form(
                    key: _formKey,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        const Icon(Icons.cloud_outlined, size: 48),
                        const SizedBox(height: 12),
                        const Text(
                          'METRA 2027',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 24,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        const SizedBox(height: 8),
                        const Text(
                          'دخول محلي آمن إلى خادم METRA عبر PostgreSQL.',
                          textAlign: TextAlign.center,
                        ),
                        const SizedBox(height: 12),
                        Text(
                          widget.localSetupStatus?.userMessage ??
                              widget.localSetupStatusMessage ??
                              'جارٍ التحقق من حالة الخادم المحلي...',
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            fontSize: 12,
                            color: Colors.black54,
                          ),
                        ),
                        const SizedBox(height: 24),
                        if (!_canSignIn &&
                            widget.localSetupStatus?.isFirstAdministratorBlocked == true) ...[
                          Align(
                            alignment: Alignment.centerRight,
                            child: Text(
                              'ما الذي يمنع تهيئة الحساب الأول؟',
                              style: Theme.of(context).textTheme.titleSmall,
                            ),
                          ),
                          const SizedBox(height: 8),
                          if (widget.localSetupStatus!.authenticationBlockerMessages.isNotEmpty)
                            ...widget.localSetupStatus!.authenticationBlockerMessages.map(
                              (message) => Padding(
                                padding: const EdgeInsets.only(bottom: 6),
                                child: Row(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    const Icon(Icons.info_outline, size: 16),
                                    const SizedBox(width: 8),
                                    Expanded(child: Text(message, style: const TextStyle(fontSize: 12))),
                                  ],
                                ),
                              ),
                            ),
                          if (widget.localSetupStatus!.administratorProvisioningBlockerMessages.isNotEmpty)
                            ...widget.localSetupStatus!.administratorProvisioningBlockerMessages.map(
                              (message) => Padding(
                                padding: const EdgeInsets.only(bottom: 6),
                                child: Row(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    const Icon(Icons.lock_outline, size: 16),
                                    const SizedBox(width: 8),
                                    Expanded(child: Text(message, style: const TextStyle(fontSize: 12))),
                                  ],
                                ),
                              ),
                            ),
                          Text(
                            widget.localSetupStatus!.recommendedActionMessage,
                            textAlign: TextAlign.center,
                            style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
                          ),
                          const SizedBox(height: 12),
                        ],
                        if (_canSignIn)
                          TextFormField(
                            controller: _password,
                            obscureText: _obscure,
                            autofillHints: const [AutofillHints.password],
                            onFieldSubmitted: (_) => _signIn(),
                            decoration: InputDecoration(
                              labelText: 'كلمة مرور الدخول المحلي',
                              border: const OutlineInputBorder(),
                              suffixIcon: IconButton(
                                onPressed: () => setState(
                                  () => _obscure = !_obscure,
                                ),
                                icon: Icon(
                                  _obscure
                                      ? Icons.visibility
                                      : Icons.visibility_off,
                                ),
                              ),
                            ),
                            validator: (value) {
                              final password = value ?? '';
                              if (password.isEmpty) return 'أدخل كلمة المرور';
                              if (password.length < 16 || password.length > 256) {
                                return 'يجب أن تتراوح كلمة مرور الدخول المحلي بين 16 و256 محرفاً.';
                              }
                              return null;
                            },
                          ),
                        if (_error != null) ...[
                          const SizedBox(height: 12),
                          Text(
                            _error!,
                            textAlign: TextAlign.center,
                            style: const TextStyle(color: Colors.red),
                          ),
                        ],
                        const SizedBox(height: 20),
                        if (_canSignIn)
                          FilledButton(
                            onPressed: _busy ? null : _signIn,
                            child: _busy
                                ? const SizedBox(
                                    width: 20,
                                    height: 20,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                    ),
                                  )
                                : const Text('تسجيل الدخول'),
                          )
                        else
                          OutlinedButton.icon(
                            onPressed:
                                _busy || widget.onLocalStatusRefresh == null
                                    ? null
                                    : _refreshLocalStatus,
                            icon: _busy
                                ? const SizedBox(
                                    width: 18,
                                    height: 18,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                    ),
                                  )
                                : const Icon(Icons.refresh),
                            label: const Text('إعادة فحص حالة التهيئة'),
                          ),
                        const SizedBox(height: 8),
                        Text(
                          _canSignIn
                              ? 'يُحفظ رمز الدخول في التخزين الآمن للجهاز، ولا تُحفظ كلمة المرور.'
                              : 'لن يظهر خيار الدخول قبل تأكيد جاهزية الحساب من خادم PostgreSQL.',
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            fontSize: 12,
                            color: Colors.black54,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class MetraConfigurationScreen extends StatelessWidget {
  const MetraConfigurationScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final missing = <String>[];
    if (ApiConfig.backendMode != 'local') {
      missing.add('مزود مصادقة PostgreSQL البعيد غير مهيأ لهذا الإصدار.');
    }
    if (ApiConfig.backendMode == 'local' && kIsWeb) {
      missing.add('المصادقة المحلية غير متاحة على الويب.');
    } else if (ApiConfig.backendMode == 'local' && !ApiConfig.isLocalMode) {
      missing.add('وضع PostgreSQL المحلي غير متاح في نوع البناء الحالي.');
    }
    if (!ApiConfig.isConfigured) {
      missing.add('METRA_API_BASE_URL (عنوان API صالح).');
    }

    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        body: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(28),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 560),
              child: Card(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(Icons.settings_suggest_outlined, size: 48),
                      const SizedBox(height: 16),
                      const Text(
                        'إعداد تطبيق METRA 2027',
                        style: TextStyle(
                          fontSize: 21,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(height: 12),
                      const Text(
                        'لا يمكن تشغيل التطبيق تشغيلياً قبل ضبط مزود المصادقة وعنوان API.',
                        textAlign: TextAlign.center,
                      ),
                      const SizedBox(height: 12),
                      Text(
                        'الإعدادات الناقصة أو غير المتاحة:\n• ' +
                            missing.join('\n• '),
                        textAlign: TextAlign.center,
                      ),
                      const SizedBox(height: 16),
                      const Text(
                        'لا تُدخل بيانات اعتماد قاعدة البيانات داخل تطبيق Flutter. يجب أن تمر جميع العمليات عبر واجهة .NET الموثوقة.',
                        textAlign: TextAlign.center,
                        style: TextStyle(fontSize: 12, color: Colors.black54),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
