import 'package:flutter/material.dart';

import '../../core/api/metra_api_client.dart';
import '../../core/errors/metra_error_presenter.dart';
import '../../core/widgets/metra_async_state.dart';

/// Prefer explicit Unauthorized/Forbidden titles for operator clarity.
String stationAdminLoadErrorTitle(Object? error, String fallback) {
  if (error is MetraApiException) {
    if (error.statusCode == 401) return 'يلزم تسجيل الدخول';
    if (error.statusCode == 403) return 'غير مصرح بهذا الإجراء على المحطة';
  }
  return fallback;
}

String stationAdminPersonName(Map<String, dynamic> record) {
  final parts = [
    record['name_ar'],
    record['name'],
    record['full_name'],
    record['display_name'],
    record['first_name'],
    record['father_name'],
    record['last_name'],
  ].where((part) => part != null && part.toString().trim().isNotEmpty);
  final joined = parts.join(' ');
  if (joined.isNotEmpty) return joined;
  for (final key in ['email', 'user_id', 'id']) {
    final value = record[key];
    if (value != null && value.toString().trim().isNotEmpty) {
      return value.toString();
    }
  }
  return '—';
}

bool stationAdminRecordMatchesQuery(
  Map<String, dynamic> record,
  String rawQuery,
) {
  final q = rawQuery.trim().toLowerCase();
  if (q.isEmpty) return true;
  String all(List<String> keys) => keys
      .map((key) => record[key])
      .where((value) => value != null && value.toString().trim().isNotEmpty)
      .map((value) => value.toString())
      .join(' ');

  final haystack = [
    stationAdminPersonName(record),
    all(['role_code', 'requested_role_code', 'role']),
    all(['status', 'request_status', 'account_status']),
    all(['phone', 'email', 'user_id', 'id']),
  ].join(' ').toLowerCase();
  return haystack.contains(q);
}

bool stationAdminAuditMatchesQuery(
  Map<String, dynamic> record,
  String rawQuery,
) {
  final q = rawQuery.trim().toLowerCase();
  if (q.isEmpty) return true;
  String first(List<String> keys) {
    for (final key in keys) {
      final value = record[key];
      if (value != null && value.toString().trim().isNotEmpty) {
        return value.toString();
      }
    }
    return '';
  }

  final haystack = [
    first(['event_type', 'action', 'event', 'id']),
    first(['created_at', 'occurred_at']),
    first(['actor_user_id', 'actor_name', 'actor']),
    first(['target_user_id', 'target', 'details', 'message']),
  ].join(' ').toLowerCase();
  return haystack.contains(q);
}

class StationAdministrationScreen extends StatefulWidget {
  const StationAdministrationScreen({
    super.key,
    required this.api,
    required this.stationId,
  });

  final MetraApiClient api;
  final String stationId;

  @override
  State<StationAdministrationScreen> createState() =>
      _StationAdministrationScreenState();
}

class _StationAdministrationScreenState
    extends State<StationAdministrationScreen> {
  late Future<List<Map<String, dynamic>>> _users;
  late Future<List<Map<String, dynamic>>> _requests;
  late Future<List<Map<String, dynamic>>> _audit;
  late Future<List<ObservationQueueItem>> _observations;
  final Set<String> _processingRequestIds = <String>{};
  final TextEditingController _userFilterController = TextEditingController();
  String _userFilterQuery = '';
  final _assignUserId = TextEditingController();
  final _assignReason = TextEditingController();
  String? _assignRoleCode;
  List<Map<String, dynamic>> _assignableRoles = const [];
  bool _assignmentBusy = false;
  bool _rolesLoaded = false;
  int _scopeGeneration = 0;
  String? _assignmentMessage;
  bool _assignmentError = false;

  @override
  void initState() {
    super.initState();
    _userFilterController.addListener(() {
      final next = _userFilterController.text.trim();
      if (next == _userFilterQuery) return;
      setState(() => _userFilterQuery = next);
    });
    _refresh();
  }

  @override
  void didUpdateWidget(covariant StationAdministrationScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.stationId != widget.stationId ||
        oldWidget.api != widget.api) {
      _scopeGeneration++;
      _processingRequestIds.clear();
      _assignmentBusy = false;
      _userFilterController.clear();
      _userFilterQuery = '';
      _assignUserId.clear();
      _assignReason.clear();
      _assignRoleCode = null;
      _assignableRoles = const [];
      _rolesLoaded = false;
      _assignmentMessage = null;
      _assignmentError = false;
      _refresh();
    }
  }

  @override
  void dispose() {
    _userFilterController.dispose();
    _assignUserId.dispose();
    _assignReason.dispose();
    super.dispose();
  }

  Future<T> _observed<T>(Future<T> future) {
    future.then((_) {}, onError: (_) {});
    return future;
  }

  void _refresh() {
    _users = _observed(widget.api.getStationUsers(widget.stationId));
    _requests = _observed(
      widget.api.getStationRegistrationRequests(widget.stationId),
    );
    _audit = _observed(widget.api.getStationAuditLog(widget.stationId));
    _observations = _observed(widget.api.getReviewQueue(widget.stationId));
  }

  String _firstValue(Map<String, dynamic> record, List<String> keys) {
    for (final key in keys) {
      final value = record[key];
      if (value != null && value.toString().trim().isNotEmpty) {
        return value.toString();
      }
    }
    return '—';
  }

  String _personName(Map<String, dynamic> record) =>
      stationAdminPersonName(record);

  bool _matchesUserFilter(Map<String, dynamic> record) =>
      stationAdminRecordMatchesQuery(record, _userFilterQuery);

  Future<void> _decide(Map<String, dynamic> record, String decision) async {
    final api = widget.api;
    final stationId = widget.stationId;
    final scopeGeneration = _scopeGeneration;
    final requestId = _firstValue(record, ['id', 'request_id']);
    if (requestId == '—') {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('معرّف طلب التسجيل غير موجود في الاستجابة.'),
        ),
      );
      return;
    }

    final noteController = TextEditingController();
    bool confirmed = false;
    try {
      confirmed =
          await showDialog<bool>(
            context: context,
            builder: (dialogContext) => Directionality(
              textDirection: TextDirection.rtl,
              child: AlertDialog(
                title: Text(
                  decision == 'approve'
                      ? 'اعتماد طلب التسجيل'
                      : 'رفض طلب التسجيل',
                ),
                content: TextField(
                  controller: noteController,
                  minLines: 2,
                  maxLines: 4,
                  textDirection: TextDirection.rtl,
                  decoration: InputDecoration(
                    labelText: decision == 'reject'
                        ? 'سبب الرفض (إلزامي)'
                        : 'ملاحظة (اختيارية)',
                    border: const OutlineInputBorder(),
                  ),
                ),
                actions: [
                  TextButton(
                    onPressed: () => Navigator.pop(dialogContext, false),
                    child: const Text('إلغاء'),
                  ),
                  FilledButton(
                    onPressed: () {
                      if (decision == 'reject' &&
                          noteController.text.trim().isEmpty) {
                        ScaffoldMessenger.of(dialogContext).showSnackBar(
                          const SnackBar(content: Text('أدخل سبب الرفض.')),
                        );
                        return;
                      }
                      Navigator.pop(dialogContext, true);
                    },
                    child: const Text('تأكيد'),
                  ),
                ],
              ),
            ),
          ) ??
          false;
    } finally {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        noteController.dispose();
      });
    }
    if (!confirmed ||
        !mounted ||
        stationId != widget.stationId ||
        !identical(api, widget.api) ||
        scopeGeneration != _scopeGeneration) {
      return;
    }

    final processingKey = '$stationId::$requestId';
    if (_processingRequestIds.contains(processingKey)) return;
    setState(() => _processingRequestIds.add(processingKey));

    final note = noteController.text.trim();
    try {
      await api.decideStationRegistrationRequest(
        stationId: stationId,
        requestId: requestId,
        decision: decision,
        note: note.isEmpty ? null : note,
      );
      if (!mounted ||
          stationId != widget.stationId ||
          !identical(api, widget.api) ||
          scopeGeneration != _scopeGeneration) {
        return;
      }
      setState(_refresh);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('تم إرسال قرار المراجعة إلى الخادم.')),
      );
    } on MetraApiException catch (error) {
      if (!mounted ||
          stationId != widget.stationId ||
          !identical(api, widget.api) ||
          scopeGeneration != _scopeGeneration) {
        return;
      }
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(MetraErrorPresenter.registrationDecisionMessage(error)),
        ),
      );
    } catch (error) {
      if (mounted &&
          stationId == widget.stationId &&
          identical(api, widget.api) &&
          scopeGeneration == _scopeGeneration) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(MetraErrorPresenter.messageFor(error))),
        );
      }
    } finally {
      if (mounted && scopeGeneration == _scopeGeneration) {
        setState(() => _processingRequestIds.remove(processingKey));
      }
    }
  }

  Future<void> _ensureAssignableRoles() async {
    if (_rolesLoaded || _assignmentBusy) return;
    final api = widget.api;
    final stationId = widget.stationId;
    final scopeGeneration = _scopeGeneration;
    setState(() {
      _assignmentBusy = true;
      _assignmentMessage = null;
      _assignmentError = false;
    });
    try {
      final roles = await api.getStationAssignableRoles(stationId);
      if (!mounted ||
          stationId != widget.stationId ||
          !identical(api, widget.api) ||
          scopeGeneration != _scopeGeneration) {
        return;
      }
      setState(() {
        _assignableRoles = roles;
        _rolesLoaded = true;
        if (_assignRoleCode == null && roles.isNotEmpty) {
          final code = roles.first['role_code'] ?? roles.first['roleCode'];
          if (code != null) _assignRoleCode = code.toString();
        }
      });
    } catch (error) {
      if (!mounted ||
          stationId != widget.stationId ||
          !identical(api, widget.api) ||
          scopeGeneration != _scopeGeneration) {
        return;
      }
      setState(() {
        _assignmentError = true;
        _assignmentMessage = MetraErrorPresenter.messageFor(error);
        // Keep the operation retryable after transient network/permission errors.
        _rolesLoaded = false;
      });
    } finally {
      // Busy is shared by the current screen instance; always release it even
      // when the station changes while this request is in flight.
      if (mounted && scopeGeneration == _scopeGeneration) {
        setState(() => _assignmentBusy = false);
      }
    }
  }

  Future<void> _submitAssignmentRequest() async {
    if (_assignmentBusy) return;
    final api = widget.api;
    final stationId = widget.stationId;
    final scopeGeneration = _scopeGeneration;
    final userId = _assignUserId.text.trim();
    final role = _assignRoleCode?.trim() ?? '';
    final reason = _assignReason.text.trim();
    if (userId.isEmpty || role.isEmpty || reason.length < 5 || reason.length > 2000) {
      setState(() {
        _assignmentError = true;
        _assignmentMessage = 'أدخل معرّف المستخدم والدور وسبباً واضحاً لا يقل عن 5 أحرف.';
      });
      return;
    }
    setState(() {
      _assignmentBusy = true;
      _assignmentMessage = null;
      _assignmentError = false;
    });
    try {
      await api.requestStationAssignment(
        stationId: stationId,
        userId: userId,
        roleCode: role,
        reason: reason,
      );
      if (!mounted ||
          stationId != widget.stationId ||
          !identical(api, widget.api) ||
          scopeGeneration != _scopeGeneration) {
        return;
      }
      _assignUserId.clear();
      _assignReason.clear();
      setState(() {
        _assignmentMessage =
            'أُرسل طلب التعيين إلى الخادم. تظهر النتيجة بعد قرار المراجعة.';
        _assignmentError = false;
      });
      setState(_refresh);
    } on MetraApiException catch (error) {
      if (!mounted ||
          stationId != widget.stationId ||
          !identical(api, widget.api) ||
          scopeGeneration != _scopeGeneration) {
        return;
      }
      setState(() {
        _assignmentError = true;
        _assignmentMessage = MetraErrorPresenter.assignmentMessage(error);
      });
    } catch (error) {
      if (!mounted ||
          stationId != widget.stationId ||
          !identical(api, widget.api) ||
          scopeGeneration != _scopeGeneration) {
        return;
      }
      setState(() {
        _assignmentError = true;
        _assignmentMessage = MetraErrorPresenter.messageFor(error);
      });
    } finally {
      // Busy is shared by the current screen instance; always release it even
      // when the station changes while this request is in flight.
      if (mounted && scopeGeneration == _scopeGeneration) {
        setState(() => _assignmentBusy = false);
      }
    }
  }

  Widget _assignmentRequestCard() {
    return Card(
      elevation: 0,
      color: const Color(0xFFF8FAFC),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text(
              'طلب تعيين مستخدم على المحطة',
              style: TextStyle(fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 4),
            const Text(
              'يستخدم عقود التعيين المعتمدة على الخادم. لا يُنشأ حساب جديد من هنا.',
              style: TextStyle(
                fontSize: 12,
                color: Color(0xFF64748B),
                height: 1.35,
              ),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: _assignUserId,
              decoration: const InputDecoration(
                labelText: 'معرّف المستخدم (UUID)',
                border: OutlineInputBorder(),
                isDense: true,
              ),
            ),
            const SizedBox(height: 8),
            DropdownButtonFormField<String>(
              // ignore: deprecated_member_use
              value: _assignRoleCode,
              decoration: const InputDecoration(
                labelText: 'الدور',
                border: OutlineInputBorder(),
                isDense: true,
              ),
              items: [
                for (final role in _assignableRoles)
                  if (((role['role_code'] ?? role['roleCode'] ?? '')
                          .toString()
                          .trim())
                      case final String code when code.isNotEmpty)
                    DropdownMenuItem<String>(
                      value: code,
                      child: Text(
                        [
                          code,
                          if ((role['name_ar'] ?? role['nameAr']) != null)
                            '— ${role['name_ar'] ?? role['nameAr']}',
                        ].join(' '),
                      ),
                    ),
              ],
              onChanged: _assignmentBusy
                  ? null
                  : (value) => setState(() => _assignRoleCode = value),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: _assignReason,
              maxLines: 2,
              decoration: const InputDecoration(
                labelText: 'سبب الطلب (مطلوب، 5 أحرف على الأقل)',
                border: OutlineInputBorder(),
                isDense: true,
              ),
            ),
            if (_assignmentMessage != null) ...[
              const SizedBox(height: 8),
              Text(
                _assignmentMessage!,
                style: TextStyle(
                  color: _assignmentError
                      ? const Color(0xFFB91C1C)
                      : const Color(0xFF166534),
                  height: 1.35,
                ),
              ),
            ],
            const SizedBox(height: 8),
            Row(
              children: [
                TextButton(
                  onPressed: _assignmentBusy ? null : _ensureAssignableRoles,
                  child: const Text('تحميل الأدوار'),
                ),
                const Spacer(),
                FilledButton(
                  onPressed: _assignmentBusy ? null : _submitAssignmentRequest,
                  child: Text(_assignmentBusy ? 'جارٍ…' : 'إرسال طلب التعيين'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _usersTab(Future<List<Map<String, dynamic>>> future) {
    return FutureBuilder<List<Map<String, dynamic>>>(
      future: future,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return MetraAsyncStatePanel.loading(
            message: 'جاري تحميل مستخدمي المحطة…',
          );
        }
        if (snapshot.hasError) {
          final error = snapshot.error!;
          final message = MetraErrorPresenter.messageFor(error);
          return MetraAsyncStatePanel.error(
            title: stationAdminLoadErrorTitle(error, 'تعذر تحميل مستخدمي المحطة'),
            subtitle: message,
            onRetry: () => setState(_refresh),
          );
        }
        final all = snapshot.data ?? const <Map<String, dynamic>>[];
        if (all.isEmpty) {
          return ListView(
            padding: const EdgeInsets.all(12),
            children: [
              _assignmentRequestCard(),
              const SizedBox(height: 16),
              MetraAsyncStatePanel.empty(
                icon: Icons.group_off_outlined,
                title: 'لا توجد حسابات ظاهرة لهذه المحطة',
                subtitle:
                    'عند ربط مستخدمين بالمحطة ستظهر أسماؤهم وأدوارهم هنا.',
                action: TextButton(
                  onPressed: () => setState(_refresh),
                  child: const Text('تحديث'),
                ),
              ),
            ],
          );
        }
        final records = all.where(_matchesUserFilter).toList(growable: false);
        return ListView(
          padding: const EdgeInsets.all(12),
          children: [
            TextField(
              controller: _userFilterController,
              decoration: InputDecoration(
                labelText: 'بحث ضمن مستخدمي المحطة',
                hintText: 'الاسم أو الدور أو الحالة أو الهاتف',
                prefixIcon: const Icon(Icons.search),
                border: const OutlineInputBorder(),
                suffixIcon: _userFilterQuery.isEmpty
                    ? null
                    : IconButton(
                        onPressed: () {
                          _userFilterController.clear();
                        },
                        icon: const Icon(Icons.clear),
                      ),
              ),
            ),
            const SizedBox(height: 8),
            Text(
              records.isEmpty
                  ? 'لا نتائج مطابقة للبحث الحالي.'
                  : 'المعروض: ${records.length} من ${all.length}',
              style: const TextStyle(color: Color(0xFF64748B), fontSize: 12),
            ),
            const SizedBox(height: 8),
            _assignmentRequestCard(),
            const SizedBox(height: 12),
            for (final record in records)
              Card(
                child: ListTile(
                  leading: const CircleAvatar(child: Icon(Icons.person_outline)),
                  title: Text(_personName(record)),
                  subtitle: Text(
                    [
                      _firstValue(record, ['role_code', 'role']),
                      _firstValue(record, ['status', 'account_status']),
                      _firstValue(record, ['email', 'phone']),
                    ].where((v) => v != '—').join(' • '),
                  ),
                ),
              ),
          ],
        );
      },
    );
  }

  Widget _requestsTab() {
    return FutureBuilder<List<Map<String, dynamic>>>(
      future: _requests,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return MetraAsyncStatePanel.loading(
            message: 'جاري تحميل طلبات التسجيل…',
          );
        }
        if (snapshot.hasError) {
          final error = snapshot.error!;
          final message = MetraErrorPresenter.messageFor(error);
          return MetraAsyncStatePanel.error(
            title: stationAdminLoadErrorTitle(error, 'تعذر تحميل السجلات'),
            subtitle: message,
            onRetry: () => setState(_refresh),
          );
        }
        final all = snapshot.data ?? const <Map<String, dynamic>>[];
        final records = all
            .where((r) => stationAdminRecordMatchesQuery(r, _userFilterQuery))
            .toList(growable: false);
        if (all.isEmpty) {
          return MetraAsyncStatePanel.empty(
            icon: Icons.inbox_outlined,
            title: 'لا توجد طلبات تسجيل',
            subtitle: 'تظهر الطلبات بانتظار قرار الاعتماد أو الرفض هنا.',
            action: TextButton(
              onPressed: () => setState(_refresh),
              child: const Text('تحديث'),
            ),
          );
        }
        if (records.isEmpty) {
          return MetraAsyncStatePanel.empty(
            title: 'لا نتائج مطابقة',
            subtitle: 'البحث محلي على الصفحة المحمّلة.',
          );
        }
        return ListView.separated(
          padding: const EdgeInsets.all(12),
          itemCount: records.length,
          separatorBuilder: (_, __) => const SizedBox(height: 8),
          itemBuilder: (context, index) {
            final record = records[index];
            final requestId = _firstValue(record, ['id', 'request_id']);
            final processingKey = '${widget.stationId}::$requestId';
            final busy = _processingRequestIds.contains(processingKey);
            return Card(
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: Column(
                  children: [
                    ListTile(
                      title: Text(_personName(record)),
                      subtitle: Text(
                        [
                          _firstValue(record, [
                            'requested_role_code',
                            'role_code',
                            'role',
                          ]),
                          _firstValue(record, ['status', 'request_status']),
                        ].where((v) => v != '—').join(' • '),
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
                      child: Row(
                        children: [
                          Expanded(
                            child: OutlinedButton(
                              onPressed: busy
                                  ? null
                                  : () => _decide(record, 'reject'),
                              child: const Text('رفض'),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: FilledButton(
                              onPressed: busy
                                  ? null
                                  : () => _decide(record, 'approve'),
                              child: Text(busy ? 'جارٍ...' : 'اعتماد'),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }

  Widget _auditTab() {
    return FutureBuilder<List<Map<String, dynamic>>>(
      future: _audit,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return MetraAsyncStatePanel.loading(message: 'جاري تحميل السجلات…');
        }
        if (snapshot.hasError) {
          final error = snapshot.error!;
          final message = MetraErrorPresenter.messageFor(error);
          return MetraAsyncStatePanel.error(
            title: stationAdminLoadErrorTitle(error, 'تعذر تحميل السجلات'),
            subtitle: message,
            onRetry: () => setState(_refresh),
          );
        }
        final all = snapshot.data ?? const <Map<String, dynamic>>[];
        final records = all
            .where((record) =>
                stationAdminAuditMatchesQuery(record, _userFilterQuery))
            .toList(growable: false);
        if (all.isEmpty) {
          return MetraAsyncStatePanel.empty(
            title: 'لا توجد سجلات تدقيق',
            subtitle: 'اسحب للتحديث أو أعد فتح الشاشة بعد توفر بيانات جديدة.',
            action: TextButton(
              onPressed: () => setState(_refresh),
              child: const Text('تحديث'),
            ),
          );
        }
        if (records.isEmpty) {
          return MetraAsyncStatePanel.empty(
            title: 'لا نتائج مطابقة',
            subtitle: 'البحث محلي على السجلات المحمّلة.',
          );
        }
        return ListView.separated(
          padding: const EdgeInsets.all(12),
          itemCount: records.length,
          separatorBuilder: (_, __) => const SizedBox(height: 8),
          itemBuilder: (context, index) {
            final record = records[index];
            return Card(
              child: ListTile(
                title: Text(
                  _firstValue(record, ['event_type', 'action', 'event', 'id']),
                ),
                subtitle: Text(
                  [
                    _firstValue(record, ['created_at', 'occurred_at']),
                    _firstValue(record, ['actor_name', 'actor_user_id', 'actor']),
                  ].where((v) => v != '—').join(' • '),
                ),
              ),
            );
          },
        );
      },
    );
  }

  Widget _observationsTab() {
    return FutureBuilder<List<ObservationQueueItem>>(
      future: _observations,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return MetraAsyncStatePanel.loading(
            message: 'جاري تحميل أرصاد المراجعة…',
          );
        }
        if (snapshot.hasError) {
          final error = snapshot.error!;
          final message = MetraErrorPresenter.queueLoadMessage(error);
          return MetraAsyncStatePanel.error(
            title: stationAdminLoadErrorTitle(
              error,
              'تعذر تحميل أرصاد المراجعة',
            ),
            subtitle: message,
            onRetry: () => setState(_refresh),
          );
        }
        final rows = snapshot.data ?? const <ObservationQueueItem>[];
        if (rows.isEmpty) {
          return MetraAsyncStatePanel.empty(
            icon: Icons.fact_check_outlined,
            title: 'لا أرصاد بانتظار المراجعة',
            subtitle: 'عند إرسال نشرات من الراصدين تظهر هنا.',
            action: TextButton(
              onPressed: () => setState(_refresh),
              child: const Text('تحديث'),
            ),
          );
        }
        return ListView.separated(
          padding: const EdgeInsets.all(12),
          itemCount: rows.length,
          separatorBuilder: (_, __) => const SizedBox(height: 8),
          itemBuilder: (context, index) {
            final item = rows[index];
            return Card(
              child: ListTile(
                title: Text(item.observationType),
                subtitle: Text('${item.status} • ${item.observedAt.toLocal()}'),
              ),
            );
          },
        );
      },
    );
  }

  Widget _summaryMetric<T>({
    required String title,
    required Future<T> future,
    required int Function(T value) count,
  }) =>
      Card(
        elevation: 0,
        child: FutureBuilder<T>(
          future: future,
          builder: (context, snapshot) {
            final value = snapshot.data;
            final label = snapshot.hasError
                ? 'غير متاح'
                : value == null
                    ? '…'
                    : count(value).toString();
            return ListTile(
              leading: const Icon(Icons.analytics_outlined),
              title: Text(title),
              trailing: Text(
                label,
                style: Theme.of(context).textTheme.titleLarge,
              ),
            );
          },
        ),
      );

  Widget _summaryTab() => RefreshIndicator(
        onRefresh: () async => setState(_refresh),
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Text(
              'ملخص المحطة المحددة',
              style: Theme.of(context).textTheme.titleLarge,
            ),
            const SizedBox(height: 6),
            const Text(
              'الأرقام التالية تُحسب من استجابات API الحالية للمحطة المختارة فقط، ولا تمثل إحصاءات عامة على مستوى الشبكة.',
            ),
            const SizedBox(height: 12),
            _summaryMetric(
              title: 'عدد مستخدمي المحطة',
              future: _users,
              count: (rows) => rows.length,
            ),
            _summaryMetric(
              title: 'طلبات التسجيل المفتوحة',
              future: _requests,
              count: (rows) => rows.length,
            ),
            _summaryMetric(
              title: 'رصدات بانتظار المراجعة',
              future: _observations,
              count: (rows) => rows.length,
            ),
            _summaryMetric(
              title: 'سجلات التدقيق',
              future: _audit,
              count: (rows) => rows.length,
            ),
            const SizedBox(height: 12),
            const Card(
              elevation: 0,
              child: Padding(
                padding: EdgeInsets.all(14),
                child: Text(
                  'لا تتضمن هذه اللوحة مؤشرات الأعطال أو الاتصالات أو الأداء المناخي؛ لا توجد لها واجهات استعلام معتمدة ضمن API الحالي.',
                ),
              ),
            ),
          ],
        ),
      );

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: TextDirection.rtl,
      child: DefaultTabController(
        length: 5,
        child: Column(
          children: [
            const Material(
              color: Colors.white,
              child: TabBar(
                isScrollable: true,
                tabs: [
                  Tab(text: 'ملخص المحطة'),
                  Tab(text: 'مستخدمو المحطة'),
                  Tab(text: 'طلبات التسجيل'),
                  Tab(text: 'أرصاد للمراجعة'),
                  Tab(text: 'سجل التدقيق'),
                ],
              ),
            ),
            Expanded(
              child: TabBarView(
                children: [
                  _summaryTab(),
                  _usersTab(_users),
                  _requestsTab(),
                  _observationsTab(),
                  _auditTab(),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
