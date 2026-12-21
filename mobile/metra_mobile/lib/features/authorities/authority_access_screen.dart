import 'package:flutter/material.dart';

import '../../core/api/metra_api_client.dart';
import '../../core/errors/metra_error_presenter.dart';
import '../../core/widgets/metra_async_state.dart';

String authorityLoadErrorTitle(Object? error, String fallback) {
  if (error is MetraApiException) {
    if (error.statusCode == 401) return 'يلزم تسجيل الدخول';
    if (error.statusCode == 403) return 'غير مصرح بهذا الإجراء';
  }
  return fallback;
}

/// Authority membership / permission-grant review against approved API contracts.
///
/// Does not invent endpoints. Decisions require a reason (server: 5–2000 chars).
class AuthorityAccessScreen extends StatefulWidget {
  const AuthorityAccessScreen({
    super.key,
    required this.api,
  });

  final MetraApiClient api;

  @override
  State<AuthorityAccessScreen> createState() => _AuthorityAccessScreenState();
}

class _AuthorityAccessScreenState extends State<AuthorityAccessScreen> {
  late Future<List<Map<String, dynamic>>> _authoritiesFuture;
  String? _selectedAuthorityId;
  String _kind = 'membership';
  Future<List<Map<String, dynamic>>>? _queueFuture;
  Future<List<Map<String, dynamic>>>? _membershipRolesFuture;
  Future<List<Map<String, dynamic>>>? _permissionOptionsFuture;
  String? _selectedRoleCode;
  String? _selectedPermissionCode;
  final _reason = TextEditingController();
  final _membershipReason = TextEditingController();
  final _permissionReason = TextEditingController();
  String? _busyId;
  String? _error;
  String? _notice;
  int _selectionGeneration = 0;

  @override
  void initState() {
    super.initState();
    _authoritiesFuture = widget.api.getAuthorities();
  }

  @override
  void didUpdateWidget(covariant AuthorityAccessScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(oldWidget.api, widget.api)) {
      _selectionGeneration++;
      _selectedAuthorityId = null;
      _kind = 'membership';
      _queueFuture = null;
      _membershipRolesFuture = null;
      _permissionOptionsFuture = null;
      _selectedRoleCode = null;
      _selectedPermissionCode = null;
      _busyId = null;
      _error = null;
      _notice = null;
      _reason.clear();
      _membershipReason.clear();
      _permissionReason.clear();
      _authoritiesFuture = widget.api.getAuthorities();
    }
  }

  @override
  void dispose() {
    _reason.dispose();
    _membershipReason.dispose();
    _permissionReason.dispose();
    super.dispose();
  }

  List<Map<String, dynamic>> _reviewableOnly(List<Map<String, dynamic>> rows) {
    return rows.where((row) {
      final id = _stringField(row, const ['id', 'authority_id', 'authorityId']);
      if (id == null) return false;
      // The server is the authority for access. Do not infer or cache roles in
      // the client; protected queue/decision calls return 403 when not allowed.
      return true;
    }).toList(growable: false);
  }

  String? _stringField(Map<String, dynamic> row, List<String> keys) {
    for (final key in keys) {
      final value = row[key];
      if (value is String && value.trim().isNotEmpty) return value.trim();
    }
    return null;
  }

  String _label(Map<String, dynamic> row) {
    final ar = _stringField(row, const ['name_ar', 'nameAr', 'name']);
    final code =
        _stringField(row, const ['authority_code', 'authorityCode', 'code']);
    if (ar != null && code != null) return '$ar ($code)';
    return ar ?? code ?? _stringField(row, const ['id']) ?? '—';
  }

  void _selectAuthority(String? id) {
    setState(() {
      _selectionGeneration++;
      _selectedAuthorityId = id;
      _busyId = null;
      _error = null;
      _notice = null;
      _queueFuture =
          id == null ? null : widget.api.getAuthorityAccessQueue(id, kind: _kind);
      _membershipRolesFuture =
          id == null ? null : widget.api.getAuthorityMembershipRoles(id);
      _permissionOptionsFuture =
          id == null ? null : widget.api.getAuthorityPermissionOptions(id);
      _selectedRoleCode = null;
      _selectedPermissionCode = null;
      _membershipReason.clear();
      _permissionReason.clear();
      _reason.clear();
    });
  }

  void _reloadQueue() {
    final id = _selectedAuthorityId;
    if (id == null) return;
    setState(() {
      _selectionGeneration++;
      _busyId = null;
      _error = null;
      _notice = null;
      _queueFuture = widget.api.getAuthorityAccessQueue(id, kind: _kind);
    });
  }

  Future<void> _decide(Map<String, dynamic> item, String decision) async {
    final authorityId = _selectedAuthorityId;
    final selectionGeneration = _selectionGeneration;
    if (authorityId == null || _busyId != null) return;
    final itemId = _stringField(item, const ['id']);
    if (itemId == null) {
      setState(() => _error = 'عنصر الطابور بلا معرف صالح.');
      return;
    }
    final reason = _reason.text.trim();
    if (reason.length < 5) {
      setState(() => _error = 'أدخل سبب القرار (5 أحرف على الأقل).');
      return;
    }
    setState(() {
      _busyId = itemId;
      _error = null;
      _notice = null;
    });
    try {
      if (_kind == 'permission_grant' || _kind == 'permission_grant_active') {
        await widget.api.decideAuthorityPermissionGrant(
          authorityId: authorityId,
          grantId: itemId,
          decision: decision,
          reason: reason,
        );
      } else {
        await widget.api.decideAuthorityMembership(
          authorityId: authorityId,
          membershipId: itemId,
          decision: decision,
          reason: reason,
        );
      }
      if (!mounted || selectionGeneration != _selectionGeneration) return;
      _reason.clear();
      setState(() {
        _notice = decision == 'approve'
            ? 'تم إرسال قرار الاعتماد إلى الخادم.'
            : 'تم إرسال قرار الرفض إلى الخادم.';
        _queueFuture = widget.api.getAuthorityAccessQueue(
          authorityId,
          kind: _kind,
        );
      });
    } catch (e) {
      if (!mounted || selectionGeneration != _selectionGeneration) return;
      setState(() => _error = MetraErrorPresenter.messageFor(e));
    } finally {
      if (mounted && selectionGeneration == _selectionGeneration) {
        setState(() => _busyId = null);
      }
    }
  }


  Future<void> _requestMembership() async {
    final authorityId = _selectedAuthorityId;
    final generation = _selectionGeneration;
    final roleCode = _selectedRoleCode;
    final reason = _membershipReason.text.trim();
    if (authorityId == null || _busyId != null) return;
    if (roleCode == null || roleCode.trim().isEmpty) {
      setState(() => _error = 'اختر دور العضوية المطلوب أولاً.');
      return;
    }
    if (reason.length < 5) {
      setState(() => _error = 'أدخل سبب طلب العضوية (5 أحرف على الأقل).');
      return;
    }
    setState(() {
      _busyId = 'request-membership';
      _error = null;
      _notice = null;
    });
    try {
      await widget.api.requestAuthorityMembership(
        authorityId: authorityId,
        roleCode: roleCode,
        reason: reason,
      );
      if (!mounted || generation != _selectionGeneration) return;
      _membershipReason.clear();
      setState(() {
        _notice = 'أُرسل طلب العضوية إلى الخادم للمراجعة.';
        if (_kind == 'membership') {
          _queueFuture = widget.api.getAuthorityAccessQueue(
            authorityId,
            kind: _kind,
          );
        }
      });
    } catch (error) {
      if (!mounted || generation != _selectionGeneration) return;
      setState(() => _error = MetraErrorPresenter.messageFor(error));
    } finally {
      if (mounted && generation == _selectionGeneration) {
        setState(() => _busyId = null);
      }
    }
  }

  Future<void> _requestPermissionGrant() async {
    final authorityId = _selectedAuthorityId;
    final generation = _selectionGeneration;
    final permissionCode = _selectedPermissionCode;
    final reason = _permissionReason.text.trim();
    if (authorityId == null || _busyId != null) return;
    if (permissionCode == null || permissionCode.trim().isEmpty) {
      setState(() => _error = 'اختر الصلاحية المطلوبة أولاً.');
      return;
    }
    if (reason.length < 5) {
      setState(() => _error = 'أدخل سبب طلب الصلاحية (5 أحرف على الأقل).');
      return;
    }
    setState(() {
      _busyId = 'request-permission';
      _error = null;
      _notice = null;
    });
    try {
      await widget.api.requestAuthorityPermissionGrant(
        authorityId: authorityId,
        permissionCode: permissionCode,
        reason: reason,
      );
      if (!mounted || generation != _selectionGeneration) return;
      _permissionReason.clear();
      setState(() {
        _notice = 'أُرسل طلب منح الصلاحية إلى الخادم للمراجعة.';
        if (_kind == 'permission_grant') {
          _queueFuture = widget.api.getAuthorityAccessQueue(
            authorityId,
            kind: _kind,
          );
        }
      });
    } catch (error) {
      if (!mounted || generation != _selectionGeneration) return;
      setState(() => _error = MetraErrorPresenter.messageFor(error));
    } finally {
      if (mounted && generation == _selectionGeneration) {
        setState(() => _busyId = null);
      }
    }
  }

  Future<void> _revoke(Map<String, dynamic> item) async {
    final authorityId = _selectedAuthorityId;
    final generation = _selectionGeneration;
    final itemId = _stringField(item, const ['id']);
    final reason = _reason.text.trim();
    if (authorityId == null || _busyId != null) return;
    if (itemId == null) {
      setState(() => _error = 'العنصر النشط بلا معرف صالح.');
      return;
    }
    if (reason.length < 5) {
      setState(() => _error = 'أدخل سبب الإلغاء (5 أحرف على الأقل).');
      return;
    }
    setState(() {
      _busyId = itemId;
      _error = null;
      _notice = null;
    });
    try {
      if (_kind == 'permission_grant_active') {
        await widget.api.revokeAuthorityPermissionGrant(
          authorityId: authorityId,
          grantId: itemId,
          reason: reason,
        );
      } else if (_kind == 'membership_active') {
        await widget.api.revokeAuthorityMembership(
          authorityId: authorityId,
          membershipId: itemId,
          reason: reason,
        );
      } else {
        throw const MetraApiException(400, 'invalid_authority_revocation_kind');
      }
      if (!mounted || generation != _selectionGeneration) return;
      _reason.clear();
      setState(() {
        _notice = 'تم إرسال طلب الإلغاء إلى الخادم.';
        _queueFuture = widget.api.getAuthorityAccessQueue(
          authorityId,
          kind: _kind,
        );
      });
    } catch (error) {
      if (!mounted || generation != _selectionGeneration) return;
      setState(() => _error = MetraErrorPresenter.messageFor(error));
    } finally {
      if (mounted && generation == _selectionGeneration) {
        setState(() => _busyId = null);
      }
    }
  }

  Widget _requestForms() {
    if (_selectedAuthorityId == null) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: 16),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Text('طلب عضوية في السلطة',
                    style: TextStyle(fontWeight: FontWeight.bold)),
                const SizedBox(height: 8),
                FutureBuilder<List<Map<String, dynamic>>>(
                  future: _membershipRolesFuture,
                  builder: (context, snapshot) {
                    if (snapshot.connectionState == ConnectionState.waiting) {
                      return const LinearProgressIndicator();
                    }
                    if (snapshot.hasError) {
                      return Text(
                        MetraErrorPresenter.messageFor(snapshot.error!),
                        style: const TextStyle(color: Color(0xFFB91C1C)),
                      );
                    }
                    final roles = (snapshot.data ?? const <Map<String, dynamic>>[])
                        .where((row) => row['is_requestable'] == true)
                        .toList(growable: false);
                    final selected = roles.any((row) =>
                            _stringField(row, const ['role_code', 'roleCode']) ==
                            _selectedRoleCode)
                        ? _selectedRoleCode
                        : null;
                    if (roles.isEmpty) {
                      return const Text(
                        'لا توجد أدوار قابلة للطلب لهذه السلطة.',
                        style: TextStyle(color: Color(0xFF64748B)),
                      );
                    }
                    return DropdownButtonFormField<String>(
                      key: const Key('authority-membership-role'),
                      value: selected,
                      isExpanded: true,
                      decoration: const InputDecoration(
                        labelText: 'دور العضوية',
                        border: OutlineInputBorder(),
                      ),
                      items: [
                        for (final role in roles)
                          if (_stringField(role, const ['role_code', 'roleCode'])
                              case final String code)
                            DropdownMenuItem(
                              value: code,
                              child: Text(
                                _stringField(role, const ['name_ar', 'nameAr']) ??
                                    code,
                              ),
                            ),
                      ],
                      onChanged: _busyId == null
                          ? (value) => setState(() => _selectedRoleCode = value)
                          : null,
                    );
                  },
                ),
                const SizedBox(height: 8),
                TextField(
                  key: const Key('authority-membership-reason'),
                  controller: _membershipReason,
                  minLines: 2,
                  maxLines: 3,
                  decoration: const InputDecoration(
                    labelText: 'سبب طلب العضوية (5–2000 حرف)',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 8),
                Align(
                  alignment: AlignmentDirectional.centerEnd,
                  child: FilledButton.tonal(
                    key: const Key('authority-request-membership'),
                    onPressed: _busyId == null ? _requestMembership : null,
                    child: Text(_busyId == 'request-membership'
                        ? 'جارٍ الإرسال…'
                        : 'إرسال طلب العضوية'),
                  ),
                ),
              ],
            ),
          ),
        ),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Text('طلب منح صلاحية',
                    style: TextStyle(fontWeight: FontWeight.bold)),
                const SizedBox(height: 8),
                FutureBuilder<List<Map<String, dynamic>>>(
                  future: _permissionOptionsFuture,
                  builder: (context, snapshot) {
                    if (snapshot.connectionState == ConnectionState.waiting) {
                      return const LinearProgressIndicator();
                    }
                    if (snapshot.hasError) {
                      return Text(
                        MetraErrorPresenter.messageFor(snapshot.error!),
                        style: const TextStyle(color: Color(0xFFB91C1C)),
                      );
                    }
                    final options = snapshot.data ?? const <Map<String, dynamic>>[];
                    final codes = options
                        .map((row) => _stringField(row, const ['permission_code', 'permissionCode']))
                        .whereType<String>()
                        .toSet()
                        .toList(growable: false);
                    final selected = codes.contains(_selectedPermissionCode)
                        ? _selectedPermissionCode
                        : null;
                    if (codes.isEmpty) {
                      return const Text(
                        'لا توجد خيارات صلاحيات قابلة للطلب لهذا الحساب أو السلطة.',
                        style: TextStyle(color: Color(0xFF64748B)),
                      );
                    }
                    return DropdownButtonFormField<String>(
                      key: const Key('authority-permission-option'),
                      value: selected,
                      isExpanded: true,
                      decoration: const InputDecoration(
                        labelText: 'الصلاحية المطلوبة',
                        border: OutlineInputBorder(),
                      ),
                      items: [
                        for (final code in codes)
                          DropdownMenuItem(value: code, child: Text(code)),
                      ],
                      onChanged: _busyId == null
                          ? (value) => setState(() => _selectedPermissionCode = value)
                          : null,
                    );
                  },
                ),
                const SizedBox(height: 8),
                TextField(
                  key: const Key('authority-permission-reason'),
                  controller: _permissionReason,
                  minLines: 2,
                  maxLines: 3,
                  decoration: const InputDecoration(
                    labelText: 'سبب طلب الصلاحية (5–2000 حرف)',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 8),
                Align(
                  alignment: AlignmentDirectional.centerEnd,
                  child: FilledButton.tonal(
                    key: const Key('authority-request-permission'),
                    onPressed:
                        _busyId == null ? _requestPermissionGrant : null,
                    child: Text(_busyId == 'request-permission'
                        ? 'جارٍ الإرسال…'
                        : 'إرسال طلب الصلاحية'),
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _queueKindSelector() {
    const kinds = <(String, String)>[
      ('membership', 'طلبات العضوية'),
      ('permission_grant', 'طلبات الصلاحيات'),
      ('membership_active', 'العضويات الفعالة'),
      ('permission_grant_active', 'الصلاحيات الفعالة'),
    ];
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        for (final entry in kinds)
          ChoiceChip(
            key: Key('authority-kind-' + entry.$1),
            label: Text(entry.$2),
            selected: _kind == entry.$1,
            onSelected: _busyId != null
                ? null
                : (_) {
                    final id = _selectedAuthorityId;
                    setState(() {
                      _selectionGeneration++;
                      _busyId = null;
                      _kind = entry.$1;
                      _error = null;
                      _notice = null;
                      _queueFuture = id == null
                          ? null
                          : widget.api.getAuthorityAccessQueue(id, kind: _kind);
                    });
                  },
          ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Material(
        color: Colors.transparent,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Text(
              'مراجعة وصول السلطات',
              style: Theme.of(context).textTheme.titleLarge?.copyWith(
                    fontWeight: FontWeight.bold,
                    color: const Color(0xFF061B4A),
                  ),
            ),
            const SizedBox(height: 6),
            const Text(
              'الطوابير والقرارات تمر عبر عقود /api/v1/authorities فقط. '
              'لا تُمنح الصلاحيات من الواجهة مباشرة.',
              style: TextStyle(color: Color(0xFF4B5563), height: 1.35),
            ),
            const SizedBox(height: 16),
            FutureBuilder<List<Map<String, dynamic>>>(
              future: _authoritiesFuture,
              builder: (context, snapshot) {
                if (snapshot.connectionState == ConnectionState.waiting) {
                  return MetraAsyncStatePanel.loading(
                    message: 'جاري تحميل قائمة السلطات…',
                  );
                }
                if (snapshot.hasError) {
                  final error = snapshot.error!;
                  return MetraAsyncStatePanel.error(
                    title: authorityLoadErrorTitle(error, 'تعذر تحميل السلطات'),
                    subtitle: MetraErrorPresenter.messageFor(error),
                    onRetry: () => setState(() {
                      _authoritiesFuture = widget.api.getAuthorities();
                    }),
                  );
                }
                final all = snapshot.data ?? const <Map<String, dynamic>>[];
                final reviewable = _reviewableOnly(all);
                if (reviewable.isEmpty) {
                  return MetraAsyncStatePanel.empty(
                    icon: Icons.account_balance_outlined,
                    title: 'لا توجد سلطات ضمن صلاحية المراجعة',
                    subtitle:
                        'يلزم authority.access.review أو authority.access.revoke مع حساب نشط.',
                  );
                }
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    InputDecorator(
                      decoration: const InputDecoration(
                        labelText: 'السلطة',
                        border: OutlineInputBorder(),
                      ),
                      child: DropdownButtonHideUnderline(
                        child: DropdownButton<String>(
                          isExpanded: true,
                          key: const Key('authority-selector'),
                          value: _selectedAuthorityId,
                          hint: const Text('اختر سلطة'),
                          items: [
                            for (final row in reviewable)
                              if (_stringField(row, const [
                                    'id',
                                    'authority_id',
                                    'authorityId',
                                  ])
                                  case final String id)
                                DropdownMenuItem<String>(
                                  value: id,
                                  child: Text(_label(row)),
                                ),
                          ],
                          onChanged: _selectAuthority,
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                    _queueKindSelector(),
                  ],
                );
              },
            ),
            if (_selectedAuthorityId != null) _requestForms(),
            if (_error != null) ...[
              const SizedBox(height: 12),
              Text(_error!, style: const TextStyle(color: Color(0xFFB91C1C))),
            ],
            if (_notice != null) ...[
              const SizedBox(height: 12),
              Text(_notice!, style: const TextStyle(color: Color(0xFF047857))),
            ],
            const SizedBox(height: 12),
            if (_kind.endsWith('_active'))
              TextField(
                key: const Key('authority-revocation-reason'),
                controller: _reason,
                minLines: 2,
                maxLines: 3,
                decoration: const InputDecoration(
                  labelText: 'سبب إلغاء العضوية/الصلاحية (5–2000 حرف)',
                  border: OutlineInputBorder(),
                ),
              )
            else
              TextField(
                key: const Key('authority-decision-reason'),
                controller: _reason,
                minLines: 2,
                maxLines: 4,
                decoration: const InputDecoration(
                  labelText: 'سبب القرار (إلزامي عند الاعتماد/الرفض)',
                  border: OutlineInputBorder(),
                ),
              ),
            const SizedBox(height: 16),
            if (_queueFuture != null)
              FutureBuilder<List<Map<String, dynamic>>>(
                future: _queueFuture,
                builder: (context, snapshot) {
                  if (snapshot.connectionState == ConnectionState.waiting) {
                    return MetraAsyncStatePanel.loading(
                      message: 'جاري تحميل الطابور…',
                    );
                  }
                  if (snapshot.hasError) {
                    final error = snapshot.error!;
                    return MetraAsyncStatePanel.error(
                      title: authorityLoadErrorTitle(error, 'تعذر تحميل الطابور'),
                      subtitle: MetraErrorPresenter.messageFor(error),
                      onRetry: _reloadQueue,
                    );
                  }
                  final items = snapshot.data ?? const <Map<String, dynamic>>[];
                  if (items.isEmpty) {
                    return MetraAsyncStatePanel.empty(
                      icon: Icons.inbox_outlined,
                      title: 'الطابور فارغ',
                      subtitle: 'لا توجد عناصر بانتظار القرار لهذا النوع.',
                      action: TextButton(
                        onPressed: _reloadQueue,
                        child: const Text('تحديث'),
                      ),
                    );
                  }
                  return Column(
                    children: [
                      for (final item in items)
                        Card(
                          margin: const EdgeInsets.only(bottom: 10),
                          child: Padding(
                            padding: const EdgeInsets.all(12),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                Text(
                                  _stringField(item, const [
                                        'subject_label',
                                        'subjectLabel',
                                        'display_name',
                                        'displayName',
                                        'email',
                                      ]) ??
                                      _stringField(item, const ['id']) ??
                                      'عنصر',
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                                if (_stringField(item, const ['role_code', 'roleCode']) != null ||
                                    _stringField(item, const ['permission_code', 'permissionCode']) != null)
                                  Padding(
                                    padding: const EdgeInsets.only(top: 4),
                                    child: Text(
                                      _stringField(item, const ['role_code', 'roleCode']) ??
                                          _stringField(item, const ['permission_code', 'permissionCode'])!,
                                      style: const TextStyle(color: Color(0xFF64748B), fontSize: 12),
                                    ),
                                  ),
                                const SizedBox(height: 8),
                                if (_kind.endsWith('_active'))
                                  OutlinedButton.icon(
                                    key: const Key('authority-revoke-active'),
                                    onPressed: _busyId == null
                                        ? () => _revoke(item)
                                        : null,
                                    icon: const Icon(Icons.remove_circle_outline),
                                    label: Text(_busyId ==
                                            _stringField(item, const ['id'])
                                        ? 'جارٍ الإلغاء…'
                                        : 'إلغاء العضوية/الصلاحية'),
                                  )
                                else
                                  Row(
                                    children: [
                                      Expanded(
                                        child: FilledButton(
                                          onPressed: _busyId == null
                                              ? () => _decide(item, 'approve')
                                              : null,
                                          child: Text(
                                            _busyId ==
                                                    _stringField(item, const ['id'])
                                                ? '…'
                                                : 'اعتماد',
                                          ),
                                        ),
                                      ),
                                      const SizedBox(width: 8),
                                      Expanded(
                                        child: OutlinedButton(
                                          onPressed: _busyId == null
                                              ? () => _decide(item, 'reject')
                                              : null,
                                          child: const Text('رفض'),
                                        ),
                                      ),
                                    ],
                                  ),
                              ],
                            ),
                          ),
                        ),
                    ],
                  );
                },
              ),
          ],
        ),
      ),
    );
  }
}
