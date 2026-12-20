import 'package:flutter/material.dart';

import '../../core/api/metra_api_client.dart';
import '../../core/theme/metra_theme.dart';
import 'registration_request_screen.dart';
import '../data_recovery/legacy_data_recovery_screen.dart';

/// Account hub shows the signed-in profile and server-backed account flows.
/// Password changes remain disabled until a reviewed PostgreSQL API contract
/// is available; this screen never calls an unconfigured hosted auth provider.
class AccountHubScreen extends StatelessWidget {
  const AccountHubScreen({
    super.key,
    required this.userEmail,
    this.userId,
    this.api,
    this.onOpenNotifications,
    this.localAuthMode = false,
  });

  final String? userEmail;
  final String? userId;
  final MetraApiClient? api;
  final VoidCallback? onOpenNotifications;
  final bool localAuthMode;

  @override
  Widget build(BuildContext context) {
    final email = userEmail?.trim();
    final accountId = userId?.trim();
    final identityLabel = email != null && email.isNotEmpty
        ? 'البريد الإلكتروني'
        : accountId != null && accountId.isNotEmpty
            ? 'معرّف الحساب (UUID)'
            : 'بيانات الحساب';
    final identityValue = email != null && email.isNotEmpty
        ? email
        : accountId != null && accountId.isNotEmpty
            ? accountId
            : 'غير متاح';
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Material(
        color: Colors.transparent,
        child: SingleChildScrollView(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              children: [
                Text(
                  'الحساب الشخصي',
                  style: Theme.of(context).textTheme.titleLarge?.copyWith(
                        fontWeight: FontWeight.bold,
                        color: MetraColors.navy,
                      ),
                ),
                const SizedBox(height: 8),
                const Text(
                  'معلومات الحساب وطلبات التسجيل. تعتمد الصلاحيات والقرارات على خادم METRA.',
                  style: TextStyle(color: MetraColors.muted, height: 1.45),
                ),
                const SizedBox(height: 16),
                Card(
                  child: ListTile(
                    leading: const CircleAvatar(
                      child: Icon(Icons.person_outline),
                    ),
                    title: Text(identityLabel),
                    subtitle: SelectableText(identityValue),
                  ),
                ),
                const SizedBox(height: 8),
                const Card(
                  color: MetraColors.warningBg,
                  child: ListTile(
                    leading: Icon(
                      Icons.verified_user_outlined,
                      color: MetraColors.warning,
                    ),
                    title: Text('حالة الحساب والصلاحيات'),
                    subtitle: Text(
                      'تُستمد من سياق الصلاحيات على الخادم بعد تسجيل الدخول. '
                      'الحساب غير المصرّح لا يظهر محطات تشغيلية.',
                    ),
                  ),
                ),
                if (api != null) ...[
                  const SizedBox(height: 8),
                  ListTile(
                    leading: const Icon(Icons.app_registration),
                    title: const Text('طلب تسجيل على محطة'),
                    trailing: const Icon(Icons.chevron_left),
                    onTap: () {
                      Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) => Scaffold(
                            appBar: AppBar(title: const Text('طلب تسجيل')),
                            body: RegistrationRequestScreen(api: api!),
                          ),
                        ),
                      );
                    },
                  ),
                  ListTile(
                    leading: const Icon(Icons.pending_actions_outlined),
                    title: const Text('حالة طلب التسجيل'),
                    trailing: const Icon(Icons.chevron_left),
                    onTap: () {
                      Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) => Scaffold(
                            appBar: AppBar(title: const Text('حالة التسجيل')),
                            body: RegistrationStatusScreen(api: api!),
                          ),
                        ),
                      );
                    },
                  ),
                  ListTile(
                    leading: const Icon(Icons.inventory_2_outlined),
                    title: const Text('استرداد بيانات محلية غير منسوبة'),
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
                if (onOpenNotifications != null) ...[
                  const SizedBox(height: 8),
                  ListTile(
                    leading: const Icon(Icons.notifications_outlined),
                    title: const Text('مركز الإشعارات'),
                    trailing: const Icon(Icons.chevron_left),
                    onTap: onOpenNotifications,
                  ),
                ],
                const SizedBox(height: 20),
                Card(
                  color: MetraColors.warningBg,
                  child: ListTile(
                    leading: const Icon(
                      Icons.lock_outline,
                      color: MetraColors.warning,
                    ),
                    title: const Text('تغيير كلمة المرور'),
                    subtitle: Text(
                      localAuthMode
                          ? 'تُدار كلمة مرور الدخول المحلي من إعدادات الخادم الآمنة. لا يغيّر تطبيق الهاتف أو سطح المكتب كلمة المرور مباشرة.'
                          : 'لم يتم توصيل واجهة .NET المعتمدة لتغيير كلمة مرور حساب PostgreSQL. تواصل مع مسؤول النظام.',
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
