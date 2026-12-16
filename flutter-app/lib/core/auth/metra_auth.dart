import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import '../../api_config.dart';
import '../../core/api/metra_api_client.dart';
import '../../features/account/account_access_state_screen.dart';
import '../../features/account/account_state_gate.dart';
import '../../features/auth/registration_screen.dart';
import '../../features/home/metra_home.dart';
import 'metra_local_auth_service.dart';
import 'metra_secure_session_store.dart';

bool get isMetraApiConfigured => ApiConfig.isConfigured;

/// Authenticates only against METRA's own API. The API remains authoritative
/// for account state, memberships, station assignments and permissions.
class MetraAuthGate extends StatefulWidget {
  const MetraAuthGate({super.key, this.authService});

  final MetraLocalAuthService? authService;

  @override
  State<MetraAuthGate> createState() => _MetraAuthGateState();
}

class _MetraAuthGateState extends State<MetraAuthGate> {
  late final MetraLocalAuthService _auth;
  late final MetraApiClient _api;
  MetraAuthSession? _session;
  Future<Map<String, dynamic>>? _accountStatusFuture;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _auth = widget.authService ??
        MetraLocalAuthService(
          sessionStore: MetraSecureSessionStore(
            secrets: FlutterMetraSecretStore(),
          ),
        );
    _api = _auth.createApiClient();
    _restoreSession();
  }

  Future<void> _restoreSession() async {
    try {
      final session = await _auth.restoreSession();
      if (!mounted) return;
      setState(() {
        _session = session;
        _accountStatusFuture =
            session == null ? null : _api.getMyRegistrationStatus();
        _loading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _session = null;
        _accountStatusFuture = null;
        _loading = false;
      });
    }
  }

  Future<void> _signIn(String email, String password) async {
    final session = await _auth.signIn(email: email, password: password);
    if (!mounted) return;
    setState(() {
      _session = session;
      _accountStatusFuture = _api.getMyRegistrationStatus();
    });
  }

  Future<void> _signOut() async {
    await _auth.signOut();
    if (!mounted) return;
    setState(() {
      _session = null;
      _accountStatusFuture = null;
    });
  }

  void _retryAccountStatus() {
    if (!mounted || _session == null) return;
    setState(() => _accountStatusFuture = _api.getMyRegistrationStatus());
  }

  @override
  void dispose() {
    _api.close();
    _auth.close();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return const Directionality(
        textDirection: TextDirection.rtl,
        child: Scaffold(body: Center(child: CircularProgressIndicator())),
      );
    }
    if (_session == null) {
      return MetraLoginScreen(onSignIn: _signIn);
    }
    final statusFuture = _accountStatusFuture;
    if (statusFuture == null) {
      return MetraAccountAccessStateScreen(
        title: 'تعذر التحقق من حالة الحساب',
        message: 'لم تبدأ عملية التحقق من حسابك. أعد المحاولة أو سجّل الخروج.',
        onRetry: _retryAccountStatus,
        onSignOut: _signOut,
      );
    }
    return MetraAccountStateGate(
      statusFuture: statusFuture,
      activeChild: MetraAccessContextGate(
        api: _api,
        userEmail: _session?.email,
        onSignOut: _signOut,
      ),
      pendingChild: MetraRegistrationScreen(
        api: _api,
        initiallyAuthenticated: true,
      ),
      onRetry: _retryAccountStatus,
      onSignOut: _signOut,
    );
  }
}

class MetraAccessContextGate extends StatefulWidget {
  const MetraAccessContextGate({
    super.key,
    required this.api,
    required this.onSignOut,
    this.userEmail,
  });

  final MetraApiClient api;
  final Future<void> Function() onSignOut;
  final String? userEmail;

  @override
  State<MetraAccessContextGate> createState() => _MetraAccessContextGateState();
}

class _MetraAccessContextGateState extends State<MetraAccessContextGate> {
  late Future<Map<String, dynamic>> _future;

  @override
  void initState() {
    super.initState();
    _future = widget.api.getMyAccessContext();
  }

  void _retry() => setState(() => _future = widget.api.getMyAccessContext());

  @override
  Widget build(BuildContext context) => FutureBuilder<Map<String, dynamic>>(
        future: _future,
        builder: (context, snapshot) {
          if (snapshot.connectionState != ConnectionState.done) {
            return const Directionality(
              textDirection: TextDirection.rtl,
              child: Scaffold(body: Center(child: CircularProgressIndicator())),
            );
          }
          if (snapshot.hasError || !snapshot.hasData) {
            return MetraAccountAccessStateScreen(
              title: 'تعذر تحميل صلاحيات الحساب',
              message: 'لم يتم التحقق من نطاق المحطات والصلاحيات من الخادم. تم إيقاف مساحات العمل احترازياً.',
              onRetry: _retry,
              onSignOut: widget.onSignOut,
            );
          }
          return MetraHome(
            api: widget.api,
            accessContext: snapshot.data!,
            userEmail: widget.userEmail,
            onSignOut: widget.onSignOut,
          );
        },
      );
}

class MetraLoginScreen extends StatefulWidget {
  const MetraLoginScreen({super.key, required this.onSignIn});

  final Future<void> Function(String email, String password) onSignIn;

  @override
  State<MetraLoginScreen> createState() => _MetraLoginScreenState();
}

class _MetraLoginScreenState extends State<MetraLoginScreen> {
  final _formKey = GlobalKey<FormState>();
  final _email = TextEditingController();
  final _password = TextEditingController();
  bool _busy = false;
  bool _obscure = true;
  String? _error;

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _signIn() async {
    if (_busy || !(_formKey.currentState?.validate() ?? false)) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await widget.onSignIn(_email.text.trim(), _password.text);
    } on MetraAuthException catch (error) {
      final message = switch (error.code) {
        'invalid_credentials' =>
          'بيانات الدخول غير صحيحة أو الحساب غير مفعل.',
        'too_many_attempts' => 'محاولات كثيرة. انتظر قبل إعادة المحاولة.',
        'api_not_configured' => 'عنوان خادم METRA غير مضبوط.',
        'authentication_service_unavailable' =>
          'تعذر الاتصال بخدمة المصادقة. حاول لاحقاً.',
        'invalid_credentials_format' =>
          'تحقق من البريد الإلكتروني وطول كلمة المرور.',
        _ => 'تعذر تسجيل الدخول. تحقق من البيانات وإعدادات الحساب.',
      };
      if (mounted) setState(() => _error = message);
    } on MetraApiException catch (error) {
      if (mounted) {
        setState(() => _error = error.statusCode == 403
            ? 'الحساب لا يملك صلاحية فتح مساحة العمل.'
            : 'تعذر التحقق من حالة الحساب بعد تسجيل الدخول.');
      }
    } catch (_) {
      if (mounted) setState(() => _error = 'تعذر تسجيل الدخول. حاول لاحقاً.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _passwordRecoveryNotice() {
    if (_busy) return;
    setState(() => _error =
        'استعادة كلمة المرور المحلية غير مفعلة بعد. تواصل مع مسؤول النظام.');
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
                          'سجّل الدخول بحساب METRA المعتمد للوصول إلى المحطات والرصد.',
                          textAlign: TextAlign.center,
                        ),
                        const SizedBox(height: 24),
                        TextFormField(
                          controller: _email,
                          keyboardType: TextInputType.emailAddress,
                          autofillHints: const [
                            AutofillHints.username,
                            AutofillHints.email,
                          ],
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
                        TextFormField(
                          controller: _password,
                          obscureText: _obscure,
                          autofillHints: const [AutofillHints.password],
                          onFieldSubmitted: (_) => _signIn(),
                          decoration: InputDecoration(
                            labelText: 'كلمة المرور',
                            border: const OutlineInputBorder(),
                            suffixIcon: IconButton(
                              onPressed: () =>
                                  setState(() => _obscure = !_obscure),
                              icon: Icon(_obscure
                                  ? Icons.visibility
                                  : Icons.visibility_off),
                            ),
                          ),
                          validator: (value) => (value?.isNotEmpty ?? false)
                              ? null
                              : 'أدخل كلمة المرور',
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
                        ),
                        Align(
                          alignment: AlignmentDirectional.centerStart,
                          child: TextButton(
                            onPressed: _busy ? null : _passwordRecoveryNotice,
                            child: const Text('نسيت كلمة المرور؟'),
                          ),
                        ),
                        const SizedBox(height: 4),
                        const Text(
                          'لا يتم إنشاء حسابات من التطبيق. اطلب تفعيل حسابك من مسؤول النظام. لا تُمنح الصلاحيات إلا بعد اعتماد الخادم.',
                          textAlign: TextAlign.center,
                          style: TextStyle(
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
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        body: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(28),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 560),
              child: const Card(
                child: Padding(
                  padding: EdgeInsets.all(24),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.settings_suggest_outlined, size: 48),
                      SizedBox(height: 16),
                      Text(
                        'إعداد تطبيق METRA 2027',
                        style: TextStyle(
                          fontSize: 21,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      SizedBox(height: 12),
                      Text(
                        'لا يمكن تشغيل التطبيق قبل ضبط عنوان خادم METRA عبر HTTPS.',
                        textAlign: TextAlign.center,
                      ),
                      SizedBox(height: 12),
                      Text(
                        'الإعداد المطلوب:\n• METRA_API_BASE_URL',
                        textAlign: TextAlign.center,
                      ),
                      SizedBox(height: 16),
                      Text(
                        'استخدم عنوان API الحقيقي المنشور عبر HTTPS، دون إضافة /api/v1. لا تضع مفاتيح سرية داخل تطبيق الهاتف.',
                        textAlign: TextAlign.center,
                        style: TextStyle(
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
    );
  }
}
