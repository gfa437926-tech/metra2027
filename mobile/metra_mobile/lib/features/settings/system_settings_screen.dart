import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';

import '../../api_config.dart';
import '../../core/api/metra_api_client.dart';
import '../account/account_hub_screen.dart';
import '../notifications/notifications_center_screen.dart';
import '../data_recovery/legacy_data_recovery_screen.dart';
import '../authorities/authority_access_screen.dart';

/// Account and client configuration. Never displays secrets or service-role keys.
///
/// Embedded under [MetraHome] — no nested [Scaffold]/[AppBar] (shell owns chrome).
class SystemSettingsScreen extends StatefulWidget {
  const SystemSettingsScreen({
    super.key,
    required this.userEmail,
    required this.onSignOut,
    this.api,
    this.userId,
  });

  final String? userEmail;
  final String? userId;
  final Future<void> Function()? onSignOut;
  final MetraApiClient? api;

  /// Keep in sync with pubspec.yaml version until a platform package is approved.
  static const appVersionLabel = '0.2.1+3';

  @override
  State<SystemSettingsScreen> createState() => _SystemSettingsScreenState();
}

class _SystemSettingsScreenState extends State<SystemSettingsScreen> {
  bool _signingOut = false;

  Future<void> _confirmSignOut() async {
    if (_signingOut || widget.onSignOut == null) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => Directionality(
        textDirection: TextDirection.rtl,
        child: AlertDialog(
          title: const Text('تأكيد تسجيل الخروج'),
          content: const Text(
            'سيتم إنهاء الجلسة على هذا الجهاز. '
            'ستحتاج إلى تسجيل الدخول مجدداً للوصول إلى المحطات والرصد.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(false),
              child: const Text('إلغاء'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(ctx).pop(true),
              child: const Text('تسجيل الخروج'),
            ),
          ],
        ),
      ),
    );
    if (confirmed != true || !mounted) return;
    setState(() => _signingOut = true);
    try {
      await widget.onSignOut!();
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('تعذر تسجيل الخروج. تحقق من الاتصال وحاول مجدداً.'),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _signingOut = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final apiOk = ApiConfig.isConfigured;
    final email = widget.userEmail?.trim();
    final accountId = widget.userId?.trim();
    final identityLabel = email != null && email.isNotEmpty
        ? 'البريد الإلكتروني'
        : accountId != null && accountId.isNotEmpty
            ? 'معرّف الحساب (UUID)'
            : 'الحساب الحالي';
    final identityValue = email != null && email.isNotEmpty
        ? email
        : accountId != null && accountId.isNotEmpty
            ? accountId
            : 'بيانات الحساب غير متاحة';

    return Directionality(
      textDirection: TextDirection.rtl,
      child: Material(
        color: Colors.transparent,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Text(
              'إعدادات النظام والحساب',
              style: Theme.of(context).textTheme.titleLarge?.copyWith(
                fontWeight: FontWeight.bold,
                color: const Color(0xFF061B4A),
              ),
            ),
            const SizedBox(height: 4),
            const Text(
              'معلومات الحساب واتصال العميل. لا تُعرض أسرار أو مفاتيح خدمة.',
              style: TextStyle(color: Color(0xFF64748B), height: 1.4),
            ),
            const SizedBox(height: 16),
            Card(
              elevation: 0,
              child: ListTile(
                leading: const CircleAvatar(child: Icon(Icons.person_outline)),
                title: Text(identityLabel),
                subtitle: SelectableText(identityValue),
              ),
            ),
            const SizedBox(height: 12),
            const Card(
              elevation: 0,
              child: Column(
                children: [
                  ListTile(
                    leading: Icon(Icons.language),
                    title: Text('لغة الواجهة'),
                    subtitle: Text('العربية'),
                  ),
                  Divider(height: 1),
                  ListTile(
                    leading: Icon(Icons.format_textdirection_r_to_l),
                    title: Text('اتجاه الواجهة'),
                    subtitle: Text('من اليمين إلى اليسار (RTL)'),
                  ),
                  Divider(height: 1),
                  ListTile(
                    leading: Icon(Icons.info_outline),
                    title: Text('إصدار التطبيق'),
                    subtitle: Text(SystemSettingsScreen.appVersionLabel),
                  ),
                ],
              ),
            ),

            const SizedBox(height: 12),
            Card(
              elevation: 0,
              child: Column(
                children: [
                  ListTile(
                    leading: const Icon(Icons.manage_accounts_outlined),
                    title: const Text('الحساب الشخصي وكلمة المرور'),
                    trailing: const Icon(Icons.chevron_left),
                    onTap: () {
                      Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) => Scaffold(
                            appBar: AppBar(title: const Text('الحساب الشخصي')),
                            body: AccountHubScreen(
                              userEmail: widget.userEmail,
                              userId: widget.userId,
                              api: widget.api,
                              onOpenNotifications: () {
                                Navigator.of(context).push(
                                  MaterialPageRoute<void>(
                                    builder: (_) => Scaffold(
                                      appBar: AppBar(
                                        title: const Text('الإشعارات'),
                                      ),
                                      body: const NotificationsCenterScreen(),
                                    ),
                                  ),
                                );
                              },
                            ),
                          ),
                        ),
                      );
                    },
                  ),
                  const Divider(height: 1),
                  ListTile(
                    leading: const Icon(Icons.notifications_outlined),
                    title: const Text('مركز الإشعارات'),
                    trailing: const Icon(Icons.chevron_left),
                    onTap: () {
                      Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) => Scaffold(
                            appBar: AppBar(title: const Text('الإشعارات')),
                            body: const NotificationsCenterScreen(),
                          ),
                        ),
                      );
                    },
                  ),
                  const Divider(height: 1),
                  ListTile(
                    leading: const Icon(Icons.admin_panel_settings_outlined),
                    title: const Text('إدارة صلاحيات الجهات'),
                    subtitle: const Text(
                      'تُحسم صلاحيات العرض والقرارات على الخادم؛ قد يظهر رفض الوصول إذا لم يكن حسابك مخولاً.',
                    ),
                    trailing: const Icon(Icons.chevron_left),
                    onTap: widget.api == null
                        ? null
                        : () {
                            Navigator.of(context).push(
                              MaterialPageRoute<void>(
                                builder: (_) => Scaffold(
                                  appBar: AppBar(
                                    title: const Text('إدارة صلاحيات الجهات'),
                                  ),
                                  body: AuthorityAccessScreen(api: widget.api!),
                                ),
                              ),
                            );
                          },
                  ),
                  const Divider(height: 1),
                  ListTile(
                    leading: const Icon(Icons.inventory_2_outlined),
                    title: const Text('استرداد بيانات محلية غير منسوبة'),
                    subtitle: const Text(
                      'سجلات أو مسودات قديمة بلا حساب — استرداد صريح فقط',
                    ),
                    trailing: const Icon(Icons.chevron_left),
                    onTap: () {
                      Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) => const LegacyDataRecoveryScreen(),
                        ),
                      );
                    },
                  ),
                ],
              ),
            ),

            const SizedBox(height: 12),
            Card(
              elevation: 0,
              child: Column(
                children: [
                  ListTile(
                    leading: Icon(
                      apiOk
                          ? Icons.link_outlined
                          : Icons.link_off_outlined,
                      color: apiOk
                          ? const Color(0xFF087CF0)
                          : const Color(0xFFB45309),
                    ),
                    title: const Text('اتصال واجهة البرمجة (API)'),
                    subtitle: Text(
                      apiOk ? 'عنوان صالح في إعدادات البناء؛ لم يُختبر الاتصال اللحظي بالخادم.' : 'غير مضبوط — مرّر --dart-define=METRA_API_BASE_URL=https://…',
                    ),
                  ),
                  const Divider(height: 1),
                  ListTile(
                    leading: Icon(
                      ApiConfig.backendMode == 'local'
                          ? Icons.storage_outlined
                          : Icons.cloud_outlined,
                      color: ApiConfig.backendMode == 'local'
                          ? const Color(0xFF087CF0)
                          : const Color(0xFFB45309),
                    ),
                    title: const Text('موفر قاعدة البيانات'),
                    subtitle: Text(
                      ApiConfig.backendMode == 'local'
                          ? 'PostgreSQL محلي عبر واجهة .NET على loopback.'
                          : 'مصادقة PostgreSQL المستضافة غير متاحة حتى اكتمال مزود الهوية البعيد.',
                    ),
                  ),
                  const Divider(height: 1),
                  const ListTile(
                    leading: Icon(Icons.security_outlined),
                    title: Text('حماية الجلسة'),
                    subtitle: Text(
                      kIsWeb
                          ? 'جلسة الويب في الذاكرة فقط ولا تُحفظ محلياً بعد إغلاق الصفحة. لا تُخزن مفاتيح الخدمة السرية داخل تطبيق Flutter.'
                          : 'تُخزَّن الجلسة في التخزين الآمن للجهاز. لا تُخزن مفاتيح الخدمة السرية داخل تطبيق Flutter.',
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            FilledButton.icon(
              onPressed: widget.onSignOut == null || _signingOut
                  ? null
                  : _confirmSignOut,
              icon: _signingOut
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.logout),
              label: Text(_signingOut ? 'جاري تسجيل الخروج…' : 'تسجيل الخروج'),
            ),
          ],
        ),
      ),
    );
  }
}
