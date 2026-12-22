import 'dart:convert';

import 'package:flutter/material.dart';

import '../../core/api/metra_api_client.dart';

/// Owner-only workspace for observations returned by a reviewer.
/// The API remains authoritative for ownership, station scope and permissions.
class ReturnedObservationsScreen extends StatefulWidget {
  const ReturnedObservationsScreen({
    super.key,
    required this.api,
    required this.stationId,
  });

  final MetraApiClient api;
  final String stationId;

  @override
  State<ReturnedObservationsScreen> createState() =>
      _ReturnedObservationsScreenState();
}

class _ReturnedObservationsScreenState
    extends State<ReturnedObservationsScreen> {
  late Future<List<ReturnedObservationItem>> _returned;
  final Set<String> _pendingIds = <String>{};

  @override
  void initState() {
    super.initState();
    _returned = widget.api.getReturnedObservations(widget.stationId);
  }

  @override
  void didUpdateWidget(covariant ReturnedObservationsScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.api != widget.api || oldWidget.stationId != widget.stationId) {
      _pendingIds.clear();
      _returned = widget.api.getReturnedObservations(widget.stationId);
    }
  }

  Future<void> _refresh() async {
    if (!mounted) return;
    final next = widget.api.getReturnedObservations(widget.stationId);
    setState(() => _returned = next);
    try {
      await next;
    } catch (_) {
      // FutureBuilder renders the safe error state.
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(
          title: const Text('النشرات المعادة للتصحيح'),
          actions: [
            IconButton(
              tooltip: 'تحديث',
              onPressed: _refresh,
              icon: const Icon(Icons.refresh),
            ),
          ],
        ),
        body: FutureBuilder<List<ReturnedObservationItem>>(
          future: _returned,
          builder: (context, snapshot) {
            if (snapshot.connectionState == ConnectionState.waiting) {
              return const Center(child: CircularProgressIndicator());
            }
            if (snapshot.hasError) {
              final error = snapshot.error;
              final message = error is MetraApiException && error.statusCode == 401
                  ? 'يرجى تسجيل الدخول أولاً'
                  : error is MetraApiException && error.statusCode == 403
                      ? 'ليس لديك صلاحية استكمال رصدات هذه المحطة'
                      : 'تعذر تحميل النشرات المعادة. تحقق من الاتصال ثم أعد المحاولة.';
              return _MessageState(
                message: message,
                actionLabel: 'إعادة المحاولة',
                onAction: _refresh,
              );
            }

            final items = snapshot.data ?? const <ReturnedObservationItem>[];
            if (items.isEmpty) {
              return const _MessageState(
                message: 'لا توجد نشرات معادة للتصحيح',
                detail: 'ستظهر هنا الرصدات التي يعيدها المراجع مع سبب الإرجاع.',
              );
            }

            return RefreshIndicator(
              onRefresh: _refresh,
              child: ListView.separated(
                padding: const EdgeInsets.all(16),
                itemCount: items.length,
                separatorBuilder: (_, __) => const SizedBox(height: 12),
                itemBuilder: (context, index) => _buildCard(items[index]),
              ),
            );
          },
        ),
      );

  Widget _buildCard(ReturnedObservationItem item) {
    final busy = _pendingIds.contains(item.id);
    final entries = item.payload.entries.take(5).toList(growable: false);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(Icons.assignment_return_outlined),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    _typeLabel(item.observationType),
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                ),
                const Chip(
                  avatar: Icon(Icons.edit_note, size: 16),
                  label: Text('معادة'),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Text('وقت الرصد: ${item.observedAt.toLocal()}'),
            if (item.reviewNote != null && item.reviewNote!.isNotEmpty) ...[
              const SizedBox(height: 12),
              Text(
                'سبب الإرجاع',
                style: TextStyle(
                  color: Colors.orange.shade900,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 4),
              Text(item.reviewNote!),
            ],
            if (entries.isNotEmpty) ...[
              const Divider(height: 24),
              for (final entry in entries)
                Padding(
                  padding: const EdgeInsets.only(bottom: 4),
                  child: Text(
                    '${entry.key}: ${_displayValue(entry.value)}',
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              if (item.payload.length > entries.length)
                Text('وحقول أخرى: ${item.payload.length - entries.length}'),
            ],
            const SizedBox(height: 12),
            SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                onPressed: busy ? null : () => _openCorrection(item),
                icon: busy
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.edit_outlined),
                label: Text(busy ? 'جارٍ الإرسال...' : 'تصحيح وإعادة الإرسال'),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _openCorrection(ReturnedObservationItem item) async {
    final requestApi = widget.api;
    final requestStationId = widget.stationId;
    final controllers = <String, TextEditingController>{};
    final boolValues = <String, bool>{};
    for (final entry in item.payload.entries) {
      if (entry.value is bool) {
        boolValues[entry.key] = entry.value as bool;
      } else {
        final value = entry.value;
        final text = value == null
            ? ''
            : value is String
                ? value
                : (value is Map || value is List)
                    ? const JsonEncoder.withIndent('  ').convert(value)
                    : value.toString();
        controllers[entry.key] = TextEditingController(text: text);
      }
    }
    final observedAtController = TextEditingController(
      text: item.observedAt.toUtc().toIso8601String(),
    );
    Map<String, dynamic>? editedPayload;
    DateTime? editedObservedAt;
    String? validationMessage;

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, setDialogState) => AlertDialog(
          title: const Text('تصحيح النشرة المعادة'),
          content: SizedBox(
            width: 560,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'عدّل القيم المطلوبة وفق ملاحظة المراجع. سيُعاد إرسال السجل نفسه للمراجعة.',
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: observedAtController,
                    decoration: const InputDecoration(
                      labelText: 'وقت الرصد UTC (ISO 8601)',
                      helperText: 'مثال: 2026-12-23T12:00:00Z',
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 12),
                  for (final entry in item.payload.entries)
                    if (entry.value is bool)
                      SwitchListTile(
                        contentPadding: EdgeInsets.zero,
                        title: Text(entry.key),
                        value: boolValues[entry.key] ?? false,
                        onChanged: (value) => setDialogState(
                          () => boolValues[entry.key] = value,
                        ),
                      )
                    else
                      Padding(
                        padding: const EdgeInsets.only(bottom: 10),
                        child: TextField(
                          controller: controllers[entry.key],
                          minLines: entry.value is Map || entry.value is List ? 2 : 1,
                          maxLines: entry.value is Map || entry.value is List ? 5 : 1,
                          keyboardType: entry.value is num
                              ? const TextInputType.numberWithOptions(decimal: true, signed: true)
                              : TextInputType.text,
                          decoration: InputDecoration(
                            labelText: entry.key,
                            helperText: entry.value is Map || entry.value is List
                                ? 'أدخل قيمة JSON صالحة'
                                : entry.value is num
                                    ? 'حقل رقمي'
                                    : null,
                            border: const OutlineInputBorder(),
                          ),
                        ),
                      ),
                  if (validationMessage != null) ...[
                    const SizedBox(height: 8),
                    Text(
                      validationMessage!,
                      style: TextStyle(color: Theme.of(dialogContext).colorScheme.error),
                    ),
                  ],
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: const Text('إلغاء'),
            ),
            FilledButton.icon(
              onPressed: () {
                final parsedTime = DateTime.tryParse(
                  observedAtController.text.trim(),
                );
                if (parsedTime == null) {
                  setDialogState(() => validationMessage = 'وقت الرصد غير صالح؛ أدخل قيمة ISO 8601.');
                  return;
                }

                final nextPayload = <String, dynamic>{};
                for (final entry in item.payload.entries) {
                  if (entry.value is bool) {
                    nextPayload[entry.key] = boolValues[entry.key] ?? false;
                    continue;
                  }
                  final input = controllers[entry.key]!.text;
                  final original = entry.value;
                  if (original is num) {
                    final parsed = num.tryParse(input.trim());
                    if (parsed == null) {
                      setDialogState(() => validationMessage = 'القيمة الرقمية للحقل ${entry.key} غير صالحة.');
                      return;
                    }
                    nextPayload[entry.key] = parsed;
                  } else if (original is Map || original is List) {
                    try {
                      nextPayload[entry.key] = jsonDecode(input);
                    } on FormatException {
                      setDialogState(() => validationMessage = 'قيمة JSON للحقل ${entry.key} غير صالحة.');
                      return;
                    }
                  } else if (original == null) {
                    nextPayload[entry.key] = input.isEmpty ? null : input;
                  } else {
                    nextPayload[entry.key] = input;
                  }
                }

                editedPayload = nextPayload;
                editedObservedAt = parsedTime.toUtc();
                Navigator.pop(dialogContext, true);
              },
              icon: const Icon(Icons.send),
              label: const Text('إعادة الإرسال'),
            ),
          ],
        ),
      ),
    );

    observedAtController.dispose();
    for (final controller in controllers.values) {
      controller.dispose();
    }

    if (confirmed != true ||
        editedPayload == null ||
        editedObservedAt == null ||
        !mounted ||
        widget.api != requestApi ||
        widget.stationId != requestStationId ||
        _pendingIds.contains(item.id)) {
      return;
    }

    setState(() => _pendingIds.add(item.id));
    try {
      final result = await requestApi.resubmitReturnedObservation(
        stationId: requestStationId,
        observationId: item.id,
        observationType: item.observationType,
        observedAt: editedObservedAt!,
        payload: editedPayload!,
      );
      if (!mounted || widget.api != requestApi ||
          widget.stationId != requestStationId) {
        return;
      }
      final replayed = result['replayed'] == true;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(replayed
              ? 'تم تأكيد إعادة الإرسال السابقة'
              : 'تمت إعادة إرسال النشرة للمراجعة'),
        ),
      );
      await _refresh();
    } on MetraApiException catch (error) {
      if (!mounted || widget.api != requestApi ||
          widget.stationId != requestStationId) {
        return;
      }
      final message = error.statusCode == 403
          ? 'لا تملك صلاحية إعادة إرسال هذه النشرة'
          : error.statusCode == 404
              ? 'النشرة غير موجودة ضمن سجلاتك في هذه المحطة'
              : error.statusCode == 409
                  ? 'تغيرت حالة النشرة أو تمت معالجتها مسبقاً؛ حدّث القائمة'
                  : 'تعذر إعادة الإرسال. تحقق من الاتصال والبيانات';
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(message)),
      );
    } catch (_) {
      if (mounted && widget.api == requestApi &&
          widget.stationId == requestStationId) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('حدث خطأ أثناء إعادة إرسال النشرة')),
        );
      }
    } finally {
      if (mounted && widget.api == requestApi &&
          widget.stationId == requestStationId) {
        setState(() => _pendingIds.remove(item.id));
      }
    }
  }

  String _displayValue(Object? value) {
    if (value == null) return '—';
    if (value is Map || value is List) return jsonEncode(value);
    return value.toString();
  }

  String _typeLabel(String type) => switch (type) {
        'daily' => 'نشرة يومية',
        'hourly' => 'نشرة ساعية',
        'phenomenon' => 'بلاغ ظاهرة جوية',
        _ => 'نشرة: $type',
      };
}

class _MessageState extends StatelessWidget {
  const _MessageState({
    required this.message,
    this.detail,
    this.actionLabel,
    this.onAction,
  });

  final String message;
  final String? detail;
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) => Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.assignment_return_outlined, size: 42),
              const SizedBox(height: 12),
              Text(message, textAlign: TextAlign.center),
              if (detail != null) ...[
                const SizedBox(height: 8),
                Text(detail!, textAlign: TextAlign.center),
              ],
              if (actionLabel != null && onAction != null) ...[
                const SizedBox(height: 12),
                FilledButton(onPressed: onAction, child: Text(actionLabel!)),
              ],
            ],
          ),
        ),
      );
}
