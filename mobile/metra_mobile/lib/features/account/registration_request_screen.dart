import 'package:flutter/material.dart';

import '../../core/api/metra_api_client.dart';
import '../../core/auth/registration_field_rules.dart';
import '../../core/errors/metra_error_presenter.dart';
import '../../core/theme/metra_theme.dart';
import '../../core/widgets/metra_async_state.dart';

/// Station access registration request — authenticated users only.
/// Fields match `RegistrationSubmissionRequest` on the server.
class RegistrationRequestScreen extends StatefulWidget {
  const RegistrationRequestScreen({super.key, required this.api});

  final MetraApiClient api;

  @override
  State<RegistrationRequestScreen> createState() =>
      _RegistrationRequestScreenState();
}

class _RegistrationRequestScreenState extends State<RegistrationRequestScreen> {
  final _formKey = GlobalKey<FormState>();
  final _first = TextEditingController();
  final _father = TextEditingController();
  final _last = TextEditingController();
  final _phone = TextEditingController();

  List<Map<String, dynamic>> _roles = const [];
  List<StationDirectoryItem> _stations = const [];
  String? _selectedStationId;
  String? _stationError;
  bool _loadingStations = true;
  int _apiGeneration = 0;
  String? _roleCode;
  bool _loadingRoles = true;
  bool _submitting = false;
  bool _terms = false;
  String? _error;
  String? _success;

  @override
  void initState() {
    super.initState();
    _loadRoles();
    _loadStations();
  }

  @override
  void didUpdateWidget(covariant RegistrationRequestScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(oldWidget.api, widget.api)) {
      _apiGeneration++;
      _roles = const [];
      _stations = const [];
      _roleCode = null;
      _selectedStationId = null;
      _loadingRoles = true;
      _loadingStations = true;
      _submitting = false;
      _stationError = null;
      _error = null;
      _success = null;
      _loadRoles();
      _loadStations();
    }
  }

  @override
  void dispose() {
    _first.dispose();
    _father.dispose();
    _last.dispose();
    _phone.dispose();
    super.dispose();
  }

  Future<void> _loadRoles() async {
    final api = widget.api;
    final generation = _apiGeneration;
    setState(() {
      _loadingRoles = true;
      _error = null;
    });
    try {
      final roles = await api.getRegistrationRoles();
      if (!mounted ||
          !identical(api, widget.api) ||
          generation != _apiGeneration) {
        return;
      }
      final seenRoleCodes = <String>{};
      final availableRoles = roles.where((row) {
        final code = (row['role_code'] ?? row['roleCode'] ?? row['code'])
                ?.toString()
                .trim() ??
            '';
        return code.isNotEmpty && seenRoleCodes.add(code);
      }).toList(growable: false);
      setState(() {
        _roles = availableRoles;
        _loadingRoles = false;
        _roleCode = availableRoles.isEmpty
            ? null
            : (availableRoles.first['role_code'] ??
                    availableRoles.first['roleCode'] ??
                    availableRoles.first['code'])
                .toString()
                .trim();
      });
    } catch (e) {
      if (!mounted ||
          !identical(api, widget.api) ||
          generation != _apiGeneration) {
        return;
      }
      setState(() {
        _loadingRoles = false;
        _error = MetraErrorPresenter.messageFor(e);
      });
    }
  }

  Future<void> _loadStations() async {
    final api = widget.api;
    final generation = _apiGeneration;
    setState(() {
      _loadingStations = true;
      _stationError = null;
    });
    try {
      final stations = await api.getAllStationDirectory();
      if (!mounted ||
          !identical(api, widget.api) ||
          generation != _apiGeneration) {
        return;
      }
      final selectableStations = stations
          .where(
            (station) =>
                !station.isDemo &&
                station.approvalStatus.trim().toLowerCase() == 'approved',
          )
          .toList(growable: false);
      setState(() {
        _stations = selectableStations;
        _loadingStations = false;
        if (_selectedStationId != null &&
            !selectableStations.any(
              (station) => station.id == _selectedStationId,
            )) {
          _selectedStationId = null;
        }
      });
    } catch (error) {
      if (!mounted ||
          !identical(api, widget.api) ||
          generation != _apiGeneration) {
        return;
      }
      setState(() {
        _loadingStations = false;
        _stationError = MetraErrorPresenter.messageFor(error);
        _selectedStationId = null;
      });
    }
  }

  String _stationLabel(StationDirectoryItem station) {
    final type = switch (station.stationType) {
      'classic' => 'كلاسيكية',
      'automatic' => 'آلية',
      'synoptic' => 'سينوبتيكية',
      _ => station.stationType,
    };
    final code = station.localCode.trim();
    return code.isEmpty
        ? '${station.nameArabic} · $type'
        : '${station.nameArabic} · $code · $type';
  }

  Future<void> _submit() async {
    if (_submitting) return;
    final api = widget.api;
    final generation = _apiGeneration;
    if (!_formKey.currentState!.validate()) return;
    final stationId = _selectedStationId;
    if (stationId == null || stationId.isEmpty) return;
    if (!_terms) {
      setState(() => _error = 'يجب الموافقة على شروط الاستخدام المعتمدة.');
      return;
    }
    if (_roleCode == null || _roleCode!.isEmpty) {
      setState(() => _error = 'اختر الدور المطلوب.');
      return;
    }
    setState(() {
      _submitting = true;
      _error = null;
      _success = null;
    });
    try {
      final key =
          'reg-${DateTime.now().toUtc().millisecondsSinceEpoch}-$stationId';
      await api.submitRegistrationRequest(
        firstName: _first.text.trim(),
        fatherName: _father.text.trim(),
        lastName: _last.text.trim(),
        phone: _phone.text.trim(),
        roleCode: _roleCode!,
        stationId: stationId,
        idempotencyKey: key.length > 128 ? key.substring(0, 128) : key,
      );
      if (!mounted ||
          !identical(api, widget.api) ||
          generation != _apiGeneration) {
        return;
      }
      setState(() {
        _success = 'تم استلام طلب التسجيل. ستظهر الحالة بعد مراجعة مسؤول المحطة/النظام.';
      });
    } catch (e) {
      if (!mounted ||
          !identical(api, widget.api) ||
          generation != _apiGeneration) {
        return;
      }
      setState(() => _error = MetraErrorPresenter.messageFor(e));
    } finally {
      if (mounted && generation == _apiGeneration) {
        setState(() => _submitting = false);
      }
    }
  }

  String _roleLabel(Map<String, dynamic> row) {
    final code = (row['role_code'] ?? row['roleCode'] ?? row['code'] ?? '')
        .toString();
    final ar = (row['name_ar'] ?? row['nameAr'] ?? '').toString();
    if (ar.isNotEmpty) return '$ar ($code)';
    return code;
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
              'طلب تسجيل على محطة',
              style: Theme.of(context).textTheme.titleLarge?.copyWith(
                fontWeight: FontWeight.bold,
                color: MetraColors.navy,
              ),
            ),
            const SizedBox(height: 8),
            const Text(
              'يتطلب حساب مصادقة نشط. الحقول مطابقة لعقد الخادم: الاسم، الأب، العائلة، الهاتف، الدور، المحطة، وقبول الشروط.',
              style: TextStyle(color: MetraColors.muted, height: 1.45),
            ),
            const SizedBox(height: 16),
            if (_loadingRoles)
              MetraAsyncStatePanel.loading(message: 'جاري تحميل الأدوار…')
            else
              Form(
                key: _formKey,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    TextFormField(
                      controller: _first,
                      decoration: const InputDecoration(
                        labelText: 'الاسم الأول',
                        border: OutlineInputBorder(),
                      ),
                      validator: RegistrationFieldRules.requiredName,
                    ),
                    const SizedBox(height: 10),
                    TextFormField(
                      controller: _father,
                      decoration: const InputDecoration(
                        labelText: 'اسم الأب',
                        border: OutlineInputBorder(),
                      ),
                      validator: RegistrationFieldRules.requiredName,
                    ),
                    const SizedBox(height: 10),
                    TextFormField(
                      controller: _last,
                      decoration: const InputDecoration(
                        labelText: 'اسم العائلة',
                        border: OutlineInputBorder(),
                      ),
                      validator: RegistrationFieldRules.requiredName,
                    ),
                    const SizedBox(height: 10),
                    TextFormField(
                      controller: _phone,
                      keyboardType: TextInputType.phone,
                      decoration: const InputDecoration(
                        labelText: 'الهاتف',
                        border: OutlineInputBorder(),
                        helperText: 'أرقام فقط، 8 محارف على الأقل',
                      ),
                      validator: RegistrationFieldRules.phone,
                    ),
                    const SizedBox(height: 10),
                    if (_loadingStations)
                      MetraAsyncStatePanel.loading(
                        message: 'جاري تحميل المحطات من الدليل…',
                      )
                    else if (_stationError != null)
                      Card(
                        child: ListTile(
                          leading: const Icon(Icons.cloud_off_outlined),
                          title: const Text('تعذر تحميل دليل المحطات'),
                          subtitle: Text(_stationError!),
                          trailing: IconButton(
                            tooltip: 'إعادة المحاولة',
                            onPressed: _loadStations,
                            icon: const Icon(Icons.refresh),
                          ),
                        ),
                      )
                    else if (_stations.isEmpty)
                      const Card(
                        child: ListTile(
                          leading: Icon(Icons.location_off_outlined),
                          title: Text('لا توجد محطات متاحة للاختيار'),
                          subtitle: Text(
                            'لا يمكن إرسال طلب تسجيل دون اختيار محطة موجودة في دليل الخادم.',
                          ),
                        ),
                      )
                    else
                      DropdownButtonFormField<String>(
                        key: ValueKey(_selectedStationId),
                        initialValue: _selectedStationId,
                        isExpanded: true,
                        decoration: const InputDecoration(
                          labelText: 'المحطة المطلوبة',
                          border: OutlineInputBorder(),
                          helperText: 'اختر محطة معتمدة وغير تجريبية من دليل METRA',
                        ),
                        items: [
                          for (final station in _stations)
                            DropdownMenuItem<String>(
                              value: station.id,
                              child: Text(
                                _stationLabel(station),
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                        ],
                        onChanged: _submitting
                            ? null
                            : (value) => setState(() {
                                  _selectedStationId = value;
                                  _error = null;
                                  _success = null;
                                }),
                        validator: (value) =>
                            value == null || value.isEmpty
                                ? 'اختر محطة من الدليل.'
                                : null,
                      ),
                    const SizedBox(height: 10),
                    if (_roles.isEmpty)
                      MetraAsyncStatePanel.empty(
                        icon: Icons.badge_outlined,
                        title: 'لا توجد أدوار تسجيل متاحة',
                        subtitle:
                            'تحقق من صلاحيات الحساب أو أعد تحميل قائمة الأدوار.',
                      )
                    else
                      DropdownButtonFormField<String>(
                        initialValue: _roleCode,
                        decoration: const InputDecoration(
                          labelText: 'الدور المطلوب',
                          border: OutlineInputBorder(),
                        ),
                        items: _roles
                            .map(
                              (r) => DropdownMenuItem(
                                value: (r['role_code'] ??
                                        r['roleCode'] ??
                                        r['code'])
                                    ?.toString(),
                                child: Text(_roleLabel(r)),
                              ),
                            )
                            .where(
                              (e) => e.value != null && e.value!.isNotEmpty,
                            )
                            .toList(),
                        onChanged: (v) => setState(() => _roleCode = v),
                      ),
                    const SizedBox(height: 8),
                    CheckboxListTile(
                      value: _terms,
                      onChanged: (v) => setState(() => _terms = v ?? false),
                      title: const Text(
                        'أوافق على شروط METRA (الإصدار metra-terms-2026-11)',
                      ),
                      controlAffinity: ListTileControlAffinity.leading,
                    ),
                    if (_error != null)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: Text(
                          _error!,
                          style: const TextStyle(color: MetraColors.danger),
                        ),
                      ),
                    if (_success != null)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: Text(
                          _success!,
                          style: const TextStyle(color: MetraColors.success),
                        ),
                      ),
                    FilledButton.icon(
                      onPressed: _submitting ||
                              _loadingStations ||
                              _stationError != null ||
                              _stations.isEmpty ||
                              _roles.isEmpty
                          ? null
                          : _submit,
                      icon: _submitting
                          ? const SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Icon(Icons.send),
                      label: Text(
                        _submitting ? 'جاري الإرسال…' : 'إرسال طلب التسجيل',
                      ),
                    ),
                    Wrap(
                      alignment: WrapAlignment.spaceBetween,
                      children: [
                        TextButton(
                          onPressed: _loadingRoles ? null : _loadRoles,
                          child: const Text('تحديث قائمة الأدوار'),
                        ),
                        TextButton.icon(
                          onPressed: _loadingStations || _submitting
                              ? null
                              : _loadStations,
                          icon: const Icon(Icons.refresh),
                          label: const Text('تحديث المحطات'),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// Displays registration status from GET /api/v1/account/registration-status.
/// Operator-facing Arabic label for registration request status codes.
String registrationStatusLabel(Object? raw) {
  final s = raw?.toString().toLowerCase() ?? '';
  return switch (s) {
    'pending' ||
    'pending_station_approval' ||
    'pending_system_approval' => 'بانتظار الموافقة',
    'approved' || 'active' => 'معتمد',
    'rejected' || 'denied' => 'مرفوض',
    '' => 'غير محدد',
    _ => raw.toString(),
  };
}

class RegistrationStatusScreen extends StatefulWidget {
  const RegistrationStatusScreen({super.key, required this.api});

  final MetraApiClient api;

  @override
  State<RegistrationStatusScreen> createState() =>
      _RegistrationStatusScreenState();
}

class _RegistrationStatusScreenState extends State<RegistrationStatusScreen> {
  late Future<Map<String, dynamic>> _future;

  @override
  void initState() {
    super.initState();
    _future = widget.api.getMyRegistrationStatus();
  }

  @override
  void didUpdateWidget(covariant RegistrationStatusScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(oldWidget.api, widget.api)) {
      _future = widget.api.getMyRegistrationStatus();
    }
  }

  void _reload() {
    setState(() {
      _future = widget.api.getMyRegistrationStatus();
    });
  }

  String _statusLabel(Object? raw) => registrationStatusLabel(raw);

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Material(
        color: Colors.transparent,
        child: FutureBuilder<Map<String, dynamic>>(
          future: _future,
          builder: (context, snapshot) {
            if (snapshot.connectionState == ConnectionState.waiting) {
              return MetraAsyncStatePanel.loading(
                message: 'جاري تحميل حالة التسجيل…',
              );
            }
            if (snapshot.hasError) {
              return MetraAsyncStatePanel.error(
                title: 'تعذر تحميل حالة التسجيل',
                subtitle: MetraErrorPresenter.messageFor(snapshot.error!),
                onRetry: _reload,
              );
            }
            final data = snapshot.data ?? {};
            final status =
                data['status'] ??
                data['result_status'] ??
                data['approval_status'] ??
                data['state'];
            final reason =
                data['rejection_reason'] ??
                data['reason'] ??
                data['note'] ??
                data['review_note'];
            final role =
                data['requested_role_code'] ??
                data['role_code'] ??
                data['role'] ??
                data['requested_role'];
            final station =
                data['station_id'] ??
                data['requested_station_id'] ??
                data['stationId'];
            final submittedAt =
                data['submitted_at'] ??
                data['created_at'] ??
                data['requested_at'];
            // Never dump the entire response map: may include internal ids or notes.
            final safeDetails = <String, String>{};
            void put(String label, Object? value) {
              if (value == null) return;
              final text = value.toString().trim();
              if (text.isEmpty) return;
              safeDetails[label] = text;
            }

            put('الدور المطلوب', role);
            put('المحطة', station);
            put('تاريخ التقديم', submittedAt);
            return ListView(
              padding: const EdgeInsets.all(16),
              children: [
                Text(
                  'حالة طلب التسجيل',
                  style: Theme.of(context).textTheme.titleLarge?.copyWith(
                    fontWeight: FontWeight.bold,
                    color: MetraColors.navy,
                  ),
                ),
                const SizedBox(height: 8),
                const Text(
                  'تُعرض الحقول المعتمدة من الخادم فقط. لا تُنشأ حالات وهمية.',
                  style: TextStyle(color: MetraColors.muted, height: 1.4),
                ),
                const SizedBox(height: 12),
                Card(
                  child: ListTile(
                    leading: const Icon(Icons.assignment_turned_in_outlined),
                    title: const Text('الحالة'),
                    subtitle: Text(_statusLabel(status)),
                  ),
                ),
                if (reason != null && reason.toString().trim().isNotEmpty)
                  Card(
                    color: MetraColors.warningBg,
                    child: ListTile(
                      leading: const Icon(
                        Icons.info_outline,
                        color: MetraColors.warning,
                      ),
                      title: const Text('ملاحظة / سبب'),
                      subtitle: Text(reason.toString()),
                    ),
                  ),
                if (safeDetails.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  Card(
                    child: Column(
                      children: [
                        for (final entry in safeDetails.entries)
                          ListTile(
                            dense: true,
                            title: Text(entry.key),
                            subtitle: Text(entry.value),
                          ),
                      ],
                    ),
                  ),
                ],
                const SizedBox(height: 12),
                OutlinedButton.icon(
                  onPressed: _reload,
                  icon: const Icon(Icons.refresh),
                  label: const Text('تحديث الحالة'),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}
