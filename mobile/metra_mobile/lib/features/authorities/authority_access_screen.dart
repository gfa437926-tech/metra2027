import 'package:material_ui/material_ui.dart';

import '../../core/api/metra_api_client.dart';
import '../../core/auth/metra_access_context.dart';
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
    required this.accessContext,
  });

  final MetraApiClient api;
  final MetraAccessContext accessContext;

  @override
  State<AuthorityAccessScreen> createState() => _AuthorityAccessScreenState();
}

class _AuthorityAccessScreenState extends State<AuthorityAccessScreen> {
  late Future<List<Map<String, dynamic>>> _authoritiesFuture;
  String? _selectedAuthorityId;
  String _kind = 'membership';
  Future<List<Map<String, dynamic>>>? _queueFuture;
  final _reason = TextEditingController();
  String? _busyId;
  int _decisionGeneration = 0;
  String? _error;
  String? _notice;

  @override
  void initState() {
    super.initState();
    _authoritiesFuture = widget.api.getAuthorities();
  }

  @override
  void didUpdateWidget(covariant AuthorityAccessScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.api != widget.api ||
        oldWidget.accessContext != widget.accessContext) {
      _decisionGeneration++;
      _busyId = null;
      final selected = _selectedAuthorityId;
      final stillReviewable = selected != null &&
          widget.accessContext.canReviewAuthorityAccess(selected);
      setState(() {
        if (oldWidget.api != widget.api) {
          _authoritiesFuture = widget.api.getAuthorities();
        }
        if (!stillReviewable) {
          _selectedAuthorityId = null;
          _queueFuture = null;
        } else if (selected != null) {
          _queueFuture = widget.api.getAuthorityAccessQueue(
            selected,
            kind: _kind,
          );
        }
        _error = null;
        _notice = null;
      });
    }
  }

  @override
  void dispose() {
    _reason.dispose();
    super.dispose();
  }

  List<Map<String, dynamic>> _reviewableOnly(List<Map<String, dynamic>> rows) {
    return rows.where((row) {
      final id = _stringField(row, const ['id', 'authority_id', 'authorityId']);
      if (id == null) return false;
      return widget.accessContext.canReviewAuthorityAccess(id);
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
    final code = _stringField(row, const ['authority_code', 'authorityCode', 'code']);
    if (ar != null && code != null) return '$ar ($code)';
    return ar ?? code ?? _stringField(row, const ['id']) ?? '—';
  }

  void _selectAuthority(String? id) {
    setState(() {
      _decisionGeneration++;
      _busyId = null;
      _selectedAuthorityId = id;
      _error = null;
      _notice = null;
      _queueFuture = id == null
          ? null
          : widget.api.getAuthorityAccessQueue(id, kind: _kind);
    });
  }

  void _reloadQueue() {
    final id = _selectedAuthorityId;
    if (id == null) return;
    setState(() {
      _error = null;
      _notice = null;
      _queueFuture = widget.api.getAuthorityAccessQueue(id, kind: _kind);
    });
  }

  Future<void> _decide(Map<String, dynamic> item, String decision) async {
    final authorityId = _selectedAuthorityId;
    final decisionKind = _kind;
    final generation = _decisionGeneration;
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
      if (decisionKind == 'permission_grant' ||
          decisionKind == 'permission_grant_active') {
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
      if (!mounted ||
          generation != _decisionGeneration ||
          authorityId != _selectedAuthorityId ||
          decisionKind != _kind) {
        return;
      }
      _reason.clear();
      setState(() {
        _notice = decision == 'approve'
            ? 'تم إرسال قرار الاعتماد إلى الخادم.'
            : 'تم إرسال قرار الرفض إلى الخادم.';
        _queueFuture = widget.api.getAuthorityAccessQueue(
          authorityId,
          kind: decisionKind,
        );
      });
    } catch (e) {
      if (!mounted ||
          generation != _decisionGeneration ||
          authorityId != _selectedAuthorityId ||
          decisionKind != _kind) {
        return;
      }
      setState(() => _error = MetraErrorPresenter.messageFor(e));
    } finally {
      if (mounted && generation == _decisionGeneration) {
        setState(() => _busyId = null);
      }
    }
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
                  final error = snapshot.error;
                  return MetraAsyncStatePanel.error(
                    title: authorityLoadErrorTitle(error, 'تعذر تحميل السلطات'),
                    subtitle: error == null
                        ? 'تعذر تحميل البيانات.'
                        : MetraErrorPresenter.messageFor(error),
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
                          value: _selectedAuthorityId,
                          hint: const Text('اختر سلطة'),
                          items: [
                            for (final row in reviewable)
                              if (_stringField(row, const [
                                    'id',
                                    'authority_id',
                                    'authorityId',
                                  ]) !=
                                  null)
                                DropdownMenuItem(
                                  value: _stringField(row, const [
                                    'id',
                                    'authority_id',
                                    'authorityId',
                                  ]),
                                  child: Text(_label(row)),
                                ),
                          ],
                          onChanged: _selectAuthority,
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                    SegmentedButton<String>(
                      segments: const [
                        ButtonSegment(
                          value: 'membership',
                          label: Text('عضوية'),
                        ),
                        ButtonSegment(
                          value: 'permission_grant',
                          label: Text('منح صلاحية'),
                        ),
                      ],
                      selected: {_kind},
                      onSelectionChanged: (s) {
                        setState(() {
                          _decisionGeneration++;
                          _busyId = null;
                          _kind = s.first;
                          _error = null;
                          _notice = null;
                          if (_selectedAuthorityId != null) {
                            _queueFuture = widget.api.getAuthorityAccessQueue(
                              _selectedAuthorityId!,
                              kind: _kind,
                            );
                          }
                        });
                      },
                    ),
                  ],
                );
              },
            ),
            if (_error != null) ...[
              const SizedBox(height: 12),
              Text(_error!, style: const TextStyle(color: Color(0xFFB91C1C))),
            ],
            if (_notice != null) ...[
              const SizedBox(height: 12),
              Text(_notice!, style: const TextStyle(color: Color(0xFF047857))),
            ],
            const SizedBox(height: 12),
            TextField(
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
                    final error = snapshot.error;
                    return MetraAsyncStatePanel.error(
                      title: authorityLoadErrorTitle(error, 'تعذر تحميل الطابور'),
                      subtitle: error == null
                          ? 'تعذر تحميل البيانات.'
                          : MetraErrorPresenter.messageFor(error),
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
                                const SizedBox(height: 8),
                                Row(
                                  children: [
                                    Expanded(
                                      child: FilledButton(
                                        onPressed: _busyId == null
                                            ? () => _decide(item, 'approve')
                                            : null,
                                        child: Text(
                                          _busyId ==
                                                  _stringField(item, const [
                                                    'id',
                                                  ])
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
