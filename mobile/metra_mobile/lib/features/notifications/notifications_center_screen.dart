import 'package:flutter/material.dart';

import '../../core/notifications/local_notification_item.dart';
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
            if (LocalNotificationStore.instance.lastPersistError != null)
              Card(
                color: const Color(0xFFFFF1F0),
                child: ListTile(
                  leading: const Icon(Icons.lock_outline, color: Color(0xFFB42318)),
                  title: Text(
                    LocalNotificationStore.instance.lastPersistError!,
                    style: const TextStyle(fontSize: 13),
                  ),
                ),
              ),
            const SizedBox(height: 12),
            Card(
              elevation: 0,
              child: Column(
                children: [
                  SwitchListTile(
                    title: const Text('تنبيهات الرصد'),
                    subtitle: const Text('تفضيل محلي للجلسة؛ لا يفعّل إشعارات الدفع'),
                    value: prefs.observationAlerts,
                    onChanged: (v) => NotificationPreferencesStore.instance
                        .setObservationAlerts(v),
                  ),
                  SwitchListTile(
                    title: const Text('تنبيهات المراجعة'),
                    subtitle: const Text('تفضيل محلي للجلسة؛ لا يفعّل إشعارات الدفع'),
                    value: prefs.reviewAlerts,
                    onChanged: (v) => NotificationPreferencesStore.instance
                        .setReviewAlerts(v),
                  ),
                  SwitchListTile(
                    title: const Text('تنبيهات الأعطال'),
                    subtitle: const Text('تفضيل محلي للجلسة؛ لا يفعّل إشعارات الدفع'),
                    value: prefs.faultAlerts,
                    onChanged: (v) =>
                        NotificationPreferencesStore.instance.setFaultAlerts(v),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            if (_loading)
              MetraAsyncStatePanel.loading(
                message: 'جاري تحميل الإشعارات المحلية…',
              )
            else ...[
              Wrap(
                spacing: 8,
                children: [
                  ChoiceChip(
                    label: const Text('الكل'),
                    selected: _filter == 'all',
                    onSelected: (_) => _setFilter('all'),
                  ),
                  ChoiceChip(
                    label: Text(
                      unread == 0 ? 'غير مقروء' : 'غير مقروء ($unread)',
                    ),
                    selected: _filter == 'unread',
                    onSelected: (_) => _setFilter('unread'),
                  ),
                  ChoiceChip(
                    label: const Text('مقروء'),
                    selected: _filter == 'read',
                    onSelected: (_) => _setFilter('read'),
                  ),
                ],
              ),
              if (items.isNotEmpty) ...[
                const SizedBox(height: 8),
                Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: Wrap(
                    spacing: 8,
                    runSpacing: 4,
                    children: [
                      TextButton.icon(
                        onPressed: unread == 0
                            ? null
                            : LocalNotificationStore.instance.markAllRead,
                        icon: const Icon(Icons.done_all),
                        label: const Text('تعيين الكل كمقروء'),
                      ),
                      TextButton.icon(
                        onPressed: _confirmClearAll,
                        icon: const Icon(Icons.delete_outline),
                        label: const Text('مسح الإشعارات'),
                      ),
                    ],
                  ),
                ),
              ],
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
                ...items.map(_tile),
            ],
          ],
        ),
      ),
    );
  }

  Future<void> _confirmClearAll() async {
    final store = LocalNotificationStore.instance;
    final accountAtConfirmation = store.activeAccountKey;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('مسح الإشعارات المحلية؟'),
        content: const Text(
          'سيتم حذف إشعارات هذا الحساب من هذا الجهاز فقط. لا يمكن التراجع عن هذا الإجراء.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('إلغاء'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('مسح'),
          ),
        ],
      ),
    );
    // The confirmation is scoped to the account shown when it opened. If the
    // active account changed while the dialog was visible, fail closed rather
    // than clearing the newly active account's notification feed.
    if (confirmed == true &&
        mounted &&
        store.activeAccountKey == accountAtConfirmation) {
      store.clearAll();
    }
  }

  Widget _tile(LocalNotificationItem item) {
    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      child: ListTile(
        leading: Icon(
          item.read
              ? Icons.mark_email_read_outlined
              : Icons.mark_email_unread_outlined,
          color: item.read ? const Color(0xFF64748B) : MetraColors.navy,
        ),
        title: Text(item.titleAr),
        subtitle: Text(item.bodyAr),
        trailing: item.read
            ? null
            : IconButton(
                tooltip: 'تعيين كمقروء',
                onPressed: () =>
                    LocalNotificationStore.instance.markRead(item.id),
                icon: const Icon(Icons.done),
              ),
        onTap: () => LocalNotificationStore.instance.markRead(item.id),
      ),
    );
  }
}
