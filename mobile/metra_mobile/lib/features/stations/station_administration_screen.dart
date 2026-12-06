import 'package:flutter/material.dart';

import '../../core/api/metra_api_client.dart';

/// Station-scoped administration. The API remains the authority for every
/// permission; this screen never infers an operator's role from local state.
class StationAdministrationScreen extends StatefulWidget {
  const StationAdministrationScreen({
    super.key,
    required this.api,
    required this.stationId,
  });

  final MetraApiClient api;
  final String? stationId;

  @override
  State<StationAdministrationScreen> createState() =>
      _StationAdministrationScreenState();
}

class _StationAdministrationScreenState
    extends State<StationAdministrationScreen> {
  Future<List<Map<String, dynamic>>>? _users;
  Future<List<Map<String, dynamic>>>? _registrations;
  Future<List<Map<String, dynamic>>>? _audit;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(covariant StationAdministrationScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.stationId != widget.stationId) _load();
  }

  void _load() {
    final stationId = widget.stationId;
    if (stationId == null || stationId.trim().isEmpty) {
      _users = null;
      _registrations = null;
      _audit = null;
      return;
    }
    _users = widget.api.getStationUsers(stationId);
    _registrations = widget.api.getStationRegistrationRequests(stationId);
    _audit = widget.api.getStationAuditLog(stationId);
  }

  Future<void> _refresh() async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _load();
    });
    try {
      await Future.wait([_users!, _registrations!, _audit!]);
    } catch (_) {
      // Each tab presents its own error and retry action.
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _decideRegistration(
    Map<String, dynamic> request,
    String decision,
  ) async {
    final stationId = widget.stationId;
    if (stationId == null || stationId.trim().isEmpty) return;
    final requestId = request['request_id'] ?? request['id'];
    if (requestId is! String || requestId.isEmpty) {
      _showMessage('تعذر تحديد معرّف طلب التسجيل؛ لم يتم إرسال أي إجراء.');
      return;
    }

    final noteController = TextEditingController();
    final note = await showDialog<String?>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(decision == 'approve' ? 'اعتماد طلب التسجيل' : 'رفض طلب التسجيل'),
        content: TextField(
          controller: noteController,
          autofocus: true,
          maxLength: 2000,
          minLines: 2,
          maxLines: 4,
          decoration: InputDecoration(
            labelText: decision == 'reject' ? 'سبب الرفض (إلزامي)' : 'ملاحظة (اختيارية)',
            border: const OutlineInputBorder(),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('إلغاء'),
          ),
          FilledButton(
            onPressed: () {
              final value = noteController.text.trim();
              if (decision == 'reject' && value.isEmpty) return;
              Navigator.pop(dialogContext, value);
            },
            child: const Text('تأكيد'),
          ),
        ],
      ),
    );
    noteController.dispose();
    if (note == null || !mounted || widget.stationId != stationId) return;

    try {
      await widget.api.decideStationRegistrationRequest(
        stationId: stationId,
        requestId: requestId,
        decision: decision,
        note: note.isEmpty ? null : note,
      );
      if (!mounted) return;
      _showMessage('تم إرسال القرار إلى الخادم.');
      setState(_load);
    } on MetraApiException catch (error) {
      if (mounted) _showMessage(_apiError(error));
    } catch (_) {
      if (mounted) _showMessage('تعذر إكمال الإجراء. تحقق من الاتصال ثم حدّث القائمة.');
    }
  }

  void _showMessage(String message) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
  }

  String _apiError(MetraApiException error) => switch (error.statusCode) {
    401 => 'انتهت الجلسة؛ سجّل الدخول مجدداً.',
    403 => 'لا تملك الصلاحية المطلوبة لهذا الإجراء.',
    404 => 'لم يعد الطلب موجوداً.',
    409 => 'تغيرت حالة الطلب؛ حدّث القائمة قبل المحاولة.',
    503 => 'خدمة الإدارة غير متاحة حالياً.',
    _ => 'تعذر تنفيذ الطلب (\${error.code}).',
  };

  String _recordTitle(Map<String, dynamic> record) {
    for (final key in [
      'display_name',
      'name_ar',
      'full_name',
      'first_name',
      'email',
      'user_email',
      'event_type',
      'action',
      'role_code',
    ]) {
      final value = record[key];
      if (value is String && value.trim().isNotEmpty) return value;
    }
    return 'سجل إداري';
  }

  String _recordDetails(Map<String, dynamic> record) {
    const ignored = {'id', 'request_id', 'user_id', 'station_id'};
    final entries = record.entries
        .where((entry) => !ignored.contains(entry.key) && entry.value != null)
        .take(5)
        .map((entry) => '\${entry.key}: \${entry.value}')
        .toList(growable: false);
    return entries.isEmpty ? 'لا توجد تفاصيل إضافية' : entries.join(' • ');
  }

  Widget _records({
    required Future<List<Map<String, dynamic>>>? future,
    required String emptyMessage,
    bool registrationQueue = false,
  }) {
    if (future == null) {
      return const Center(child: Text('اختر محطة من دليل المحطات أولاً.'));
    }
    return FutureBuilder<List<Map<String, dynamic>>>(
      future: future,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Center(child: CircularProgressIndicator());
        }
        if (snapshot.hasError) {
          return Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(Icons.lock_outline, size: 36),
                  const SizedBox(height: 12),
                  const Text(
                    'تعذر تحميل البيانات. قد لا تملك صلاحية الوصول أو أن الخدمة غير متاحة.',
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 8),
                  OutlinedButton.icon(
                    onPressed: () => setState(_load),
                    icon: const Icon(Icons.refresh),
                    label: const Text('إعادة المحاولة'),
                  ),
                ],
              ),
            ),
          );
        }
        final records = snapshot.data ?? const <Map<String, dynamic>>[];
        if (records.isEmpty) return Center(child: Text(emptyMessage));
        return ListView.separated(
          padding: const EdgeInsets.all(12),
          itemCount: records.length,
          separatorBuilder: (_, __) => const SizedBox(height: 8),
          itemBuilder: (context, index) {
            final record = records[index];
            return Card(
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      _recordTitle(record),
                      style: const TextStyle(fontWeight: FontWeight.bold),
                    ),
                    const SizedBox(height: 6),
                    Text(_recordDetails(record)),
                    if (registrationQueue) ...[
                      const SizedBox(height: 10),
                      Wrap(
                        spacing: 8,
                        children: [
                          FilledButton.tonalIcon(
                            onPressed: () => _decideRegistration(record, 'approve'),
                            icon: const Icon(Icons.check),
                            label: const Text('اعتماد'),
                          ),
                          OutlinedButton.icon(
                            onPressed: () => _decideRegistration(record, 'reject'),
                            icon: const Icon(Icons.close),
                            label: const Text('رفض'),
                          ),
                        ],
                      ),
                    ],
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    if (widget.stationId == null || widget.stationId!.trim().isEmpty) {
      return const Center(
        child: Padding(
          padding: EdgeInsets.all(24),
          child: Text(
            'اختر محطة أولاً من دليل المحطات لعرض المستخدمين وطلبات التسجيل وسجل التدقيق.',
            textAlign: TextAlign.center,
          ),
        ),
      );
    }
    return DefaultTabController(
      length: 3,
      child: Column(
        children: [
          Material(
            color: Theme.of(context).colorScheme.surface,
            child: Row(
              children: [
                const Expanded(
                  child: TabBar(
                    isScrollable: true,
                    tabs: [
                      Tab(icon: Icon(Icons.people_outline), text: 'المستخدمون'),
                      Tab(icon: Icon(Icons.how_to_reg_outlined), text: 'طلبات التسجيل'),
                      Tab(icon: Icon(Icons.history), text: 'سجل التدقيق'),
                    ],
                  ),
                ),
                IconButton(
                  tooltip: 'تحديث بيانات الإدارة',
                  onPressed: _busy ? null : _refresh,
                  icon: const Icon(Icons.refresh),
                ),
              ],
            ),
          ),
          Expanded(
            child: TabBarView(
              children: [
                _records(future: _users, emptyMessage: 'لا يوجد مستخدمون لهذه المحطة.'),
                _records(
                  future: _registrations,
                  emptyMessage: 'لا توجد طلبات تسجيل معلقة.',
                  registrationQueue: true,
                ),
                _records(future: _audit, emptyMessage: 'لا توجد أحداث تدقيق لعرضها.'),
              ],
            ),
          ),
          if (_busy) const LinearProgressIndicator(),
        ],
      ),
    );
  }
}
