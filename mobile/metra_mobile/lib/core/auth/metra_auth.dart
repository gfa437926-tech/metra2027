import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import '../api/metra_api_client.dart';
import '../../api_config.dart';
import '../../features/home/metra_home.dart';
import 'metra_local_auth.dart';

const metraSupabaseUrl = String.fromEnvironment('METRA_SUPABASE_URL');
const metraSupabasePublishableKey = String.fromEnvironment('METRA_SUPABASE_PUBLISHABLE_KEY');

class MetraSecureSessionStorage extends LocalStorage {
  MetraSecureSessionStorage({FlutterSecureStorage? storage})
      : _storage = storage ?? const FlutterSecureStorage();

  static const _sessionKey = 'metra2027_supabase_auth_session';
  final FlutterSecureStorage _storage;

  @override
  Future<void> initialize() async {}

  @override
  Future<bool> hasAccessToken() async =>
      await _storage.read(key: _sessionKey) != null;

  @override
  Future<String?> accessToken() => _storage.read(key: _sessionKey);

  @override
  Future<void> persistSession(String persistSessionString) =>
      _storage.write(key: _sessionKey, value: persistSessionString);

  @override
  Future<void> removePersistedSession() => _storage.delete(key: _sessionKey);
}

bool isSupabasePublishableKey(String value) {
  final key = value.trim();
  if (key.startsWith('sb_publishable_')) {
    return key.length > 'sb_publishable_'.length;
  }
  // Backward compatibility for Supabase's legacy anon JWT keys. A service
  // role JWT must never be embedded in a client application.
  final parts = key.split('.');
  if (parts.length != 3) return false;
  try {
    final payload = jsonDecode(
      utf8.decode(base64Url.decode(base64Url.normalize(parts[1]))),
    );
    return payload is Map && payload['role'] == 'anon';
  } catch (_) {
    return false;
  }
}

/// Only explicit Supabase mode may initialize Supabase authentication.
/// Local and NITC require their own authentication providers; until those
/// providers are implemented, both modes must fail closed even when stale
/// Supabase credentials are present in the build environment.
bool isSupabaseAuthEnabledForMode(String backendMode) =>
    backendMode == 'supabase';

bool get isMetraSupabaseConfigured =>
    isSupabaseAuthEnabledForMode(ApiConfig.backendMode) &&
    ApiConfig.isValidUrl(metraSupabaseUrl) &&
    isSupabasePublishableKey(metraSupabasePublishableKey);
bool get isMetraLocalAuthConfigured =>
    ApiConfig.isLocalMode && ApiConfig.isConfigured && !kIsWeb;
bool get isMetraApiConfigured => ApiConfig.isConfigured;
bool get isMetraAppAuthConfigured =>
    isMetraApiConfigured &&
    (isMetraSupabaseConfigured || isMetraLocalAuthConfigured);

class MetraAuthGate extends StatefulWidget {
  const MetraAuthGate({super.key});
  @override
  State<MetraAuthGate> createState() => _MetraAuthGateState();
}

class _MetraAuthGateState extends State<MetraAuthGate> {
  SupabaseClient? _supabase;
  MetraLocalAuthSession? _localSession;
  late final MetraApiClient _api;
  StreamSubscription<AuthState>? _subscription;
  bool _signedIn = false;
  bool _restoring = false;
  MetraLocalSetupStatus? _localSetupStatus;
  String? _localSetupStatusMessage;

  @override
  void initState() {
    super.initState();
    if (isMetraLocalAuthConfigured) {
      _localSession = MetraLocalAuthSession();
      _api = MetraApiClient(
        accessTokenProvider: () => _localSession!.accessToken(),
      );
      _restoring = true;
      _restoreLocalSession();
      return;
    }

    _supabase = Supabase.instance.client;
    _signedIn = _supabase!.auth.currentSession != null;
    _api = MetraApiClient(
      accessTokenProvider: () async => _supabase?.auth.currentSession?.accessToken,
    );
    _subscription = _supabase!.auth.onAuthStateChange.listen((state) {
      if (mounted) setState(() => _signedIn = state.session != null);
    }, onError: (Object error, StackTrace stackTrace) {});
  }

  Future<void> _restoreLocalSession() async {
    try {
      await _localSession!.restore();
    } catch (_) {
      try {
        await _localSession!.signOut();
      } catch (_) {}
    }

    // Never trust a locally stored token as proof that the account remains
    // active. Re-check the configured PostgreSQL identity on every app start.
    try {
      _localSetupStatus = await _localSession!.fetchSetupStatus();
      if (_localSession!.isSignedIn &&
          _localSetupStatus?.canSignIn != true) {
        await _localSession!.signOut();
      }
    } on MetraLocalAuthException {
      _localSetupStatus = null;
      _localSetupStatusMessage =
          'تعذر التحقق من حالة الخادم المحلي. أُغلقت الجلسة المحلية حتى يعود الاتصال الآمن.';
      try {
        await _localSession!.signOut();
      } catch (_) {}
    } catch (_) {
      _localSetupStatus = null;
      _localSetupStatusMessage =
          'تعذر قراءة حالة التهيئة المحلية. أُغلقت الجلسة المحلية حتى يكتمل التحقق.';
      try {
        await _localSession!.signOut();
      } catch (_) {}
    }

    if (!mounted) return;
    setState(() {
      _signedIn = _localSession!.isSignedIn;
      _restoring = false;
    });
  }

  Future<void> _refreshLocalSetupStatus() async {
    if (_restoring || _localSession == null) return;
    setState(() => _restoring = true);
    _localSetupStatus = null;
    _localSetupStatusMessage = null;
    try {
      _localSetupStatus = await _localSession!.fetchSetupStatus();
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
    await _localSession!.signIn(password);
    if (mounted) setState(() => _signedIn = true);
  }

  Future<void> _signOutLocal() async {
    try {
      await _localSession!.signOut();
    } finally {
      if (mounted) setState(() => _signedIn = false);
    }
  }

  @override
  void dispose() {
    _subscription?.cancel();
    _api.close();
    _localSession?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_restoring) {
      return const Scaffold(
        body: Center(child: CircularProgressIndicator()),
      );
    }
    if (!_signedIn) {
      return MetraLoginScreen(
        onLocalSignIn: isMetraLocalAuthConfigured ? _signInLocal : null,
        localSetupStatus: _localSetupStatus,
        localSetupStatusMessage: _localSetupStatusMessage,
        onLocalStatusRefresh: _refreshLocalSetupStatus,
      );
    }
    return MetraHome(
      api: _api,
      userId: _localSession?.userId ?? _supabase?.auth.currentUser?.id,
      userEmail: _supabase?.auth.currentUser?.email,
      localAuthMode: _localSession != null,
      onSignOut: _localSession != null
          ? _signOutLocal
          : () async {
              await _supabase?.auth.signOut();
            },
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
  final _email = TextEditingController();
  final _password = TextEditingController();
  bool _busy = false, _obscure = true;
  String? _error;

  bool get _canUseLocalPassword =>
      widget.onLocalSignIn == null || widget.localSetupStatus?.canSignIn == true;

  Future<void> _refreshLocalStatus() async {
    if (_busy || widget.onLocalStatusRefresh == null) return;
    setState(() { _busy = true; _error = null; });
    try {
      await widget.onLocalStatusRefresh!();
    } catch (_) {
      if (mounted) setState(() => _error = 'تعذرت إعادة فحص حالة الخادم المحلي.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }
  @override
  void dispose() { _email.dispose(); _password.dispose(); super.dispose(); }
  Future<void> _requestPasswordReset() async {
    if (_busy) return;
    final email = _email.text.trim();
    if (!email.contains('@') || email.length > 254) {
      setState(() => _error = 'أدخل البريد الإلكتروني أولاً لاستلام رابط الاستعادة.');
      return;
    }
    setState(() { _busy = true; _error = null; });
    try {
      await Supabase.instance.client.auth.resetPasswordForEmail(email);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('إذا كان البريد مسجلاً، فسيصلك رابط استعادة كلمة المرور. تحقق من صندوق الوارد والبريد غير المرغوب فيه.'),
            duration: Duration(seconds: 6),
          ),
        );
      }
    } on AuthException {
      if (mounted) setState(() => _error = 'تعذر إرسال طلب الاستعادة حالياً. تحقق من البريد وحاول لاحقاً.');
    } catch (_) {
      if (mounted) setState(() => _error = 'تعذر الاتصال بخدمة استعادة كلمة المرور.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _signIn() async {
    if (!_formKey.currentState!.validate() || _busy) return;
    setState(() { _busy = true; _error = null; });
    try {
      if (widget.onLocalSignIn != null) {
        await widget.onLocalSignIn!(_password.text);
      } else {
        await Supabase.instance.client.auth.signInWithPassword(
          email: _email.text.trim(), password: _password.text);
      }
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
    } on AuthException catch (error) {
      final message = error.message.toLowerCase();
      final safe = message.contains('invalid login credentials') ? 'بيانات الدخول غير صحيحة.' :
        message.contains('email not confirmed') ? 'يجب تأكيد البريد الإلكتروني قبل الدخول.' :
        message.contains('too many requests') ? 'محاولات كثيرة. انتظر قليلاً.' :
        'تعذر تسجيل الدخول. تحقق من البيانات أو إعدادات الحساب.';
      if (mounted) setState(() => _error = safe);
    } catch (_) {
      if (mounted) setState(() => _error = 'تعذر الاتصال بخدمة تسجيل الدخول.');
    } finally { if (mounted) setState(() => _busy = false); }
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
                          style: TextStyle(fontSize: 24, fontWeight: FontWeight.bold),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          widget.onLocalSignIn != null
                              ? 'دخول محلي آمن إلى خادم METRA على هذا الجهاز.'
                              : 'سجّل الدخول بحسابك المعتمد للوصول إلى المحطات والرصد.',
                          textAlign: TextAlign.center,
                        ),
                        if (widget.onLocalSignIn != null) ...[
                          const SizedBox(height: 12),
                          Text(
                            widget.localSetupStatus?.userMessage ??
                                widget.localSetupStatusMessage ??
                                'جارٍ التحقق من حالة الخادم المحلي...',
                            textAlign: TextAlign.center,
                            style: const TextStyle(fontSize: 12, color: Colors.black54),
                          ),
                        ],
                        const SizedBox(height: 24),
                        if (widget.onLocalSignIn == null)
                          TextFormField(
                            controller: _email,
                            keyboardType: TextInputType.emailAddress,
                            autofillHints: const [AutofillHints.username, AutofillHints.email],
                            decoration: const InputDecoration(
                              labelText: 'البريد الإلكتروني',
                              border: OutlineInputBorder(),
                            ),
                            validator: (value) =>
                                (value?.trim().contains('@') ?? false)
                                    ? null
                                    : 'أدخل بريداً إلكترونياً صحيحاً',
                          ),
                        const SizedBox(height: 14),
                        if (_canUseLocalPassword)
                          TextFormField(
                          controller: _password,
                          obscureText: _obscure,
                          autofillHints: const [AutofillHints.password],
                          onFieldSubmitted: (_) => _signIn(),
                          decoration: InputDecoration(
                            labelText: widget.onLocalSignIn != null
                                ? 'كلمة مرور الدخول المحلي'
                                : 'كلمة المرور',
                            border: const OutlineInputBorder(),
                            suffixIcon: IconButton(
                              onPressed: () => setState(() => _obscure = !_obscure),
                              icon: Icon(_obscure ? Icons.visibility : Icons.visibility_off),
                            ),
                          ),
                          validator: (value) {
                            final password = value ?? '';
                            if (password.isEmpty) return 'أدخل كلمة المرور';
                            if (widget.onLocalSignIn != null &&
                                (password.length < 16 || password.length > 256)) {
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
                        if (_canUseLocalPassword)
                          FilledButton(
                            onPressed: _busy ? null : _signIn,
                            child: _busy
                                ? const SizedBox(
                                    width: 20,
                                    height: 20,
                                    child: CircularProgressIndicator(strokeWidth: 2),
                                  )
                                : const Text('تسجيل الدخول'),
                          ),
                        if (widget.onLocalSignIn != null && !_canUseLocalPassword)
                          OutlinedButton.icon(
                            onPressed: _busy ? null : _refreshLocalStatus,
                            icon: _busy
                                ? const SizedBox(
                                    width: 18,
                                    height: 18,
                                    child: CircularProgressIndicator(strokeWidth: 2),
                                  )
                                : const Icon(Icons.refresh),
                            label: const Text('إعادة فحص حالة التهيئة'),
                          ),
                        if (widget.onLocalSignIn == null)
                          Align(
                            alignment: AlignmentDirectional.centerStart,
                            child: TextButton(
                              onPressed: _busy ? null : _requestPasswordReset,
                              child: const Text('نسيت كلمة المرور؟'),
                            ),
                          ),
                        const SizedBox(height: 4),
                        Text(
                          widget.onLocalSignIn != null
                              ? (_canUseLocalPassword
                                  ? 'يُحفظ رمز الدخول في التخزين الآمن للجهاز، ولا تُحفظ كلمة المرور.'
                                  : 'لن يظهر خيار الدخول قبل تأكيد جاهزية الحساب من خادم PostgreSQL.')
                              : 'لا يتم إنشاء حسابات من التطبيق. اطلب تفعيل حسابك من مسؤول النظام.',
                          textAlign: TextAlign.center,
                          style: const TextStyle(fontSize: 12, color: Colors.black54),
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
    final remoteAuthMode = isSupabaseAuthEnabledForMode(ApiConfig.backendMode);
    final localAuthMode = ApiConfig.isLocalMode && !kIsWeb;
    if (!remoteAuthMode && !localAuthMode) {
      missing.add(
        'وضع الخادم "${ApiConfig.backendMode}" غير مدعوم؛ اختر supabase أو local في إعدادات البناء.',
      );
    } else if (remoteAuthMode && !isMetraSupabaseConfigured) {
      missing.add('METRA_SUPABASE_URL و METRA_SUPABASE_PUBLISHABLE_KEY');
    } else if (ApiConfig.isLocalMode && kIsWeb) {
      missing.add('المصادقة المحلية الآمنة غير متاحة على الويب؛ استخدم تطبيق الهاتف أو سطح المكتب.');
    }
    if (!isMetraApiConfigured) {
      missing.add(
        ApiConfig.isLocalMode
            ? 'METRA_API_BASE_URL (عنوان loopback المحلي)'
            : 'METRA_API_BASE_URL (عنوان API منشور يعمل عبر HTTPS)',
      );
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
                      const Text('إعداد تطبيق METRA 2027',
                        style: TextStyle(fontSize: 21, fontWeight: FontWeight.bold)),
                      const SizedBox(height: 12),
                      const Text('لا يمكن تشغيل التطبيق تشغيلياً قبل ضبط إعدادات الاتصال المطلوبة.',
                        textAlign: TextAlign.center),
                      const SizedBox(height: 12),
                      Text('الإعدادات الناقصة أو غير الصالحة:\n• ${missing.join('\n• ')}',
                        textAlign: TextAlign.center),
                      const SizedBox(height: 16),
                      Text(
                        remoteAuthMode
                            ? 'استخدم عنوان API الحقيقي المنشور عبر HTTPS. لا تستخدم عنوان المحاكي الافتراضي، ولا تضع مفتاح service_role داخل تطبيق الهاتف.'
                            : localAuthMode
                                ? 'الوضع المحلي يستخدم API على loopback؛ وعلى محاكي Android يمكن استخدام 10.0.2.2 للوصول إلى خادم الكمبيوتر. يُقبل HTTP محلياً فقط في البناء غير الإنتاجي، مع تخزين آمن للرمز. لا تُدخل مفاتيح Supabase.'
                                : 'لا تُدخل مفاتيح Supabase لتجاوز هذا التنبيه. اختر وضعاً مدعوماً واضبط خادم API.',
                        textAlign: TextAlign.center,
                        style: TextStyle(fontSize: 12, color: Colors.black54)),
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
