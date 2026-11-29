import 'package:material_ui/material_ui.dart';

import '../../core/notifications/local_notification_store.dart';
import '../../core/preferences/notification_preferences_store.dart';
import '../../core/theme/metra_theme.dart';
import '../../core/widgets/metra_async_state.dart';

/// Notifications centre — local feed only until a server contract exists.
///
/// Items come from on-device events (e.g. local catalogue saves). Preferences
/// remain session/local flags and do not enable push delivery.
class NotificationsCenterScreen extends StatefulWidget {
  const NotificationsCenterScreen({super.key});

  @override
  State<NotificationsCenterScreen> createState() =>
      _NotificationsCenterScreenState();
}

class _NotificationsCenterScreenState extends State<NotificationsCenterScreen> {
  String _filter = 'all';
  bool _loading = false;

  @override
  void initState() {
    super.initState();
    NotificationPreferencesStore.instance.addListener(_onChanged);
    LocalNotificationStore.instance.addListener(_onChanged);
    // Show a short loading state until local store finishes the first read.
    // An empty list after load is a real empty state, not a failure.
    _loading = true;
    _bootstrap();
  }

  @override
  void dispose() {
    NotificationPreferencesStore.instance.removeListener(_onChanged);
    LocalNotificationStore.instance.removeListener(_onChanged);
    super.dispose();
  }

  void _onChanged() {
    if (mounted) setState(() {});
  }

  Future<void> _bootstrap() async {
    await LocalNotificationStore.instance.ensureLoaded();
    if (mounted) setState(() => _loading = false);
  }

  NotificationPreferences get _prefs =>
      NotificationPreferencesStore.instance.current;

  void _setFilter(String value) {
    if (_filter == value) return;
    setState(() => _filter = value);
  }

  @override
  Widget build(BuildContext context) {
    final prefs = _prefs;
    final items = LocalNotificationStore.instance.filtered(_filter);
    final unread = LocalNotificationStore.instance.unreadCount;

    return Directionality(
      textDirection: TextDirection.rtl,
      child: Material(
        color: Colors.transparent,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Text(
              'مركز الإشعارات',
              style: Theme.of(context).textTheme.titleLarge?.copyWith(
                    fontWeight: FontWeight.bold,
                    color: MetraColors.navy,
                  ),
            ),
            const SizedBox(height: 8),
            const Text(
              'مصدر محلي على الجهاز فقط. لا يوجد بث خادمي أو إشعارات دفع حتى يوجد عقد معتمد.',
              style: TextStyle(height: 1.45, color: Color(0xFF475569)),
            ),
            const SizedBox(height: 16),
            if (_loading)
              MetraAsyncStatePanel.loading(
                message: 'جاري تحميل الإشعارات المحلية…',
              )
            else ...[
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  FilterChip(
                    label: const Text('الكل'),
                    selected: _filter == 'all',
                    onSelected: (_) => _setFilter('all'),
                  ),
                  FilterChip(
                    label: Text('غير مقروء ($unread)'),
                    selected: _filter == 'unread',
                    onSelected: (_) => _setFilter('unread'),
                  ),
                  FilterChip(
                    label: const Text('مقروء'),
                    selected: _filter == 'read',
                    onSelected: (_) => _setFilter('read'),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              if (items.isEmpty)
                MetraAsyncStatePanel.empty(
                  title: 'لا توجد إشعارات',
                  subtitle: _filter == 'unread'
                      ? 'لا يوجد غير مقروء. ستظهر إشعارات عند حفظ سجلات كتالوج محلية.'
                      : _filter == 'read'
                          ? 'لا يوجد مقروء. الأحداث المحلية فقط تُعرض هنا.'
                          : 'لا يوجد مصدر خادمي. الأحداث المحلية فقط تُعرض هنا.',
                )
              else
                ...items.map((item) {
                  return Card(
                    margin: const EdgeInsets.only(bottom: 8),
                    child: ListTile(
                      leading: Icon(
                        item.isRead
                            ? Icons.mark_email_read_outlined
                            : Icons.mark_email_unread_outlined,
                        color: item.isRead
                            ? const Color(0xFF64748B)
                            : MetraColors.navy,
                      ),
                      title: Text(item.titleAr),
                      subtitle: Text(item.bodyAr),
                      trailing: item.isRead
                          ? null
                          : IconButton(
                              tooltip: 'تعيين كمقروء',
                              onPressed: () =>
                                  LocalNotificationStore.instance.markRead(item.id),
                              icon: const Icon(Icons.done),
                            ),
                      onTap: () =>
                          LocalNotificationStore.instance.markRead(item.id),
                    ),
                  );
                }),
            ],
            const SizedBox(height: 16),
            Text(
              'تفضيلات العرض المحلية (لا تفعّل دفعاً)',
              style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w600,
                    color: MetraColors.navy,
                  ),
            ),
            SwitchListTile(
              title: const Text('إشعارات الأرصاد المحلية'),
              value: prefs.observationsEnabled,
              onChanged: (v) => NotificationPreferencesStore.instance
                  .update(prefs.copyWith(observationsEnabled: v)),
            ),
            SwitchListTile(
              title: const Text('إشعارات الأعطال المحلية'),
              value: prefs.faultsEnabled,
              onChanged: (v) => NotificationPreferencesStore.instance
                  .update(prefs.copyWith(faultsEnabled: v)),
            ),
          ],
        ),
      ),
    );
  }
}
