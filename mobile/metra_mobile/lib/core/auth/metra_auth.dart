import 'package:flutter/material.dart';

import '../api/metra_api_client.dart';
import '../../api_config.dart';
import '../../features/home/metra_home.dart';
import 'metra_local_auth_service.dart';
import 'metra_secure_session_store.dart';

bool get isMetraApiConfigured => ApiConfig.isConfigured;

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
    final session = await _auth.restoreSession();
    if (!mounted) return;
    setState(() {
      _session = session;
      _loading = false;
    });
  }

  Future<void> _signIn(String email, String password) async {
    final session = await _auth.signIn(email: email, password: password);
    if (!mounted) return;
    setState(() => _session = session);
  }

  Future<void> _signOut() async {
    await _auth.signOut();
    if (!mounted) return;
    setState(() => _session = null);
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
        child: Scaffold(
          body: Center(child: CircularProgressIndicator()),
        ),
      );
    }
    if (_session == null) {
      return MetraLoginScreen(onSignIn: _signIn);
    }
    return MetraHome(
      api: _api,
      userEmail: _session!.email,
      onSignOut: _signOut,
    );
  }
}

class MetraLoginScreen extends StatefulWidget {
  const MetraLoginScreen({super.key, this.onSignIn});

  final Future<void> Function(String email, String password)? onSignIn;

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

  Future<void> _requestPasswordReset() async {
    if (_busy) return;
    final email = _email.text.trim();
    if (!email.contains('@') || email.length > 254) {
      setState(() => _error = 'أدخل البريد الإلكتروني أولاً لاستلام رابط الاستعادة.');
      return;
    }
    setState(() => _error =
        'استعادة كلمة المرور المحلية غير مفعلة بعد. تواصل مع مسؤول النظام.');
  }

  Future<void> _signIn() async {
    if (!_formKey.currentState!.validate() || _busy) return;
    final signIn = widget.onSignIn;
    if (signIn == null) {
      setState(() => _error = 'خدمة تسجيل الدخول المحلية غير مهيأة.');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await signIn(_email.text.trim(), _password.text);
    } on MetraAuthException catch (error) {
      final message = switch (error.code) {
        'invalid_credentials' => 'بيانات الدخول غير صحيحة أو الحساب غير مفعل.',
        'too_many_attempts' => 'محاولات كثيرة. انتظر قبل إعادة المحاولة.',
        'api_not_configured' => 'عنوان خادم METRA غير مضبوط.',
        'authentication_service_unavailable' =>
          'تعذر الاتصال بخدمة المصادقة. حاول لاحقاً.',
        _ => 'تعذر تسجيل الدخول. تحقق من البيانات وإعدادات الحساب.',
      };
      if (mounted) setState(() => _error = message);
    } catch (_) {
      if (mounted) setState(() => _error = 'تعذر تسجيل الدخول. حاول لاحقاً.');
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
                          'سجّل الدخول بحسابك المعتمد للوصول إلى المحطات والرصد.',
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
                              icon: Icon(
                                _obscure
                                    ? Icons.visibility
                                    : Icons.visibility_off,
                              ),
                            ),
                          ),
                          validator: (value) =>
                              (value?.isNotEmpty ?? false)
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
                            onPressed: _busy ? null : _requestPasswordReset,
                            child: const Text('نسيت كلمة المرور؟'),
                          ),
                        ),
                        const SizedBox(height: 4),
                        const Text(
                          'لا يتم إنشاء حسابات من التطبيق. اطلب تفعيل حسابك من مسؤول النظام.',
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
                        'لا يمكن تشغيل التطبيق قبل ضبط عنوان خادم METRA عبر HTTPS.',
                        textAlign: TextAlign.center,
                      ),
                      const SizedBox(height: 12),
                      const Text(
                        'الإعداد المطلوب:\n• METRA_API_BASE_URL',
                        textAlign: TextAlign.center,
                      ),
                      const SizedBox(height: 16),
                      const Text(
                        'استخدم عنوان API الحقيقي المنشور عبر HTTPS، دون إضافة /api/v1. لا تضع أي مفاتيح سرية داخل تطبيق الهاتف.',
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
