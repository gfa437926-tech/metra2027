import 'package:flutter/material.dart';

import '../../core/api/metra_api_client.dart';

String authorityLoadErrorTitle(MetraApiException? error, String fallback) {
  if (error?.statusCode == 401) return 'يلزم تسجيل الدخول';
  if (error?.statusCode == 403) return 'غير مصرح بهذا الإجراء';
  return fallback;
}

/// Read-only authority catalogue. Membership and permission changes are
/// intentionally not exposed until their complete review workflows are wired.
class AuthorityAccessScreen extends StatefulWidget {
  const AuthorityAccessScreen({super.key, required this.api});

  final MetraApiClient api;

  @override
  State<AuthorityAccessScreen> createState() => _AuthorityAccessScreenState();
}

class _AuthorityAccessScreenState extends State<AuthorityAccessScreen> {
  late Future<List<Map<String, dynamic>>> _catalogue;

  @override
  void initState() {
    super.initState();
    _catalogue = widget.api.getAuthorityCatalogue();
  }

  void _reload() {
    final nextCatalogue = widget.api.getAuthorityCatalogue();
    setState(() {
      _catalogue = nextCatalogue;
    });
  }

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('السلطات والصلاحيات'),
          actions: [
            IconButton(
              tooltip: 'تحديث',
              onPressed: _reload,
              icon: const Icon(Icons.refresh),
            ),
          ],
        ),
        body: FutureBuilder<List<Map<String, dynamic>>>(
          future: _catalogue,
          builder: (context, snapshot) {
            if (snapshot.connectionState == ConnectionState.waiting) {
              return const Center(child: CircularProgressIndicator());
            }
            if (snapshot.hasError) {
              final error = snapshot.error;
              final title = authorityLoadErrorTitle(
                error is MetraApiException ? error : null,
                'تعذر تحميل دليل السلطات',
              );
              return Center(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(Icons.error_outline, size: 40),
                      const SizedBox(height: 12),
                      Text(title, textAlign: TextAlign.center),
                      const SizedBox(height: 12),
                      OutlinedButton.icon(
                        onPressed: _reload,
                        icon: const Icon(Icons.refresh),
                        label: const Text('إعادة المحاولة'),
                      ),
                    ],
                  ),
                ),
              );
            }
            final rows = snapshot.data ?? const <Map<String, dynamic>>[];
            if (rows.isEmpty) {
              return const Center(child: Text('لا توجد سلطات متاحة لحسابك.'));
            }
            return ListView.separated(
              padding: const EdgeInsets.all(16),
              itemCount: rows.length,
              separatorBuilder: (_, __) => const SizedBox(height: 8),
              itemBuilder: (context, index) {
                final row = rows[index];
                final name = row['name_ar'] ?? row['name'] ??
                    row['authority_name'] ?? 'سلطة';
                final code = row['code'] ?? row['authority_code'] ?? '';
                return Card(
                  child: ListTile(
                    leading: const CircleAvatar(
                      child: Icon(Icons.account_balance_outlined),
                    ),
                    title: Text('$name'),
                    subtitle: code.toString().isEmpty ? null : Text('$code'),
                  ),
                );
              },
            );
          },
        ),
      ),
    );
  }
}
