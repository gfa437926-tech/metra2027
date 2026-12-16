import 'package:flutter/material.dart';
import '../../core/api/metra_api_client.dart';
import 'observation_api_messages.dart';
import 'returned_observation_editor.dart';
import 'observation_detail_sheet.dart';

/// Host app supplies an authenticated API client and an authorized station UUID.
class ObservationReviewScreen extends StatefulWidget {
  const ObservationReviewScreen({
    super.key,
    required this.api,
    required this.stationId,
    required this.capabilities,
  });

  final MetraApiClient api;
  final String stationId;
  final StationCapabilities? capabilities;

  @override
  State<ObservationReviewScreen> createState() =>
      _ObservationReviewScreenState();
}

class _ObservationReviewScreenState extends State<ObservationReviewScreen>
    with SingleTickerProviderStateMixin {
  late final TabController _tabs;
  late Future<List<ObservationQueueItem>> _queue;
  late Future<List<ObservationQueueItem>> _returned;
  String? _typeFilter;

  bool get _canReviewQueue =>
      widget.capabilities?.allows('observation.review') == true ||
      widget.capabilities?.allows('observation.approve') == true ||
      widget.capabilities?.allows('observation.return_for_correction') == true;

  bool get _canSubmit =>
      widget.capabilities?.allows('observation.submit') == true;

  @override
  void initState() {
    super.initState();
    _tabs = TabController(
      length: _canReviewQueue && _canSubmit ? 2 : 1,
      vsync: this,
    );
    _queue = _canReviewQueue
        ? widget.api.getReviewQueue(widget.stationId)
        : Future.value(const <ObservationQueueItem>[]);
    _returned = _canSubmit
        ? widget.api.getReturnedObservations(widget.stationId)
        : Future.value(const <ObservationQueueItem>[]);
  }

  @override
  void dispose() {
    _tabs.dispose();
    super.dispose();
  }

  Future<void> _refreshReview() async {
    setState(() => _queue = widget.api.getReviewQueue(widget.stationId));
    await _queue;
  }

  Future<void> _refreshReturned() async {
    setState(
        () => _returned = widget.api.getReturnedObservations(widget.stationId));
    await _returned;
  }

  @override
  Widget build(BuildContext context) {
    if (!_canReviewQueue && !_canSubmit) {
      return const Scaffold(
        body: Center(
          child: Text('لا توجد صلاحيات رصد أو تقديم فعالة لهذه المحطة.'),
        ),
      );
    }
    return Scaffold(
        appBar: AppBar(
          title: const Text('مراجعة النشرات'),
          bottom: TabBar(
            controller: _tabs,
            tabs: [
              if (_canReviewQueue) const Tab(text: 'طابور المراجعة'),
              if (_canSubmit) const Tab(text: 'مُرجَعة لي'),
            ],
          ),
          actions: [
            IconButton(
              tooltip: 'تحديث',
              onPressed: () async {
                if (_canReviewQueue && _tabs.index == 0) {
                  await _refreshReview();
                } else if (_canSubmit) {
                  await _refreshReturned();
                }
              },
              icon: const Icon(Icons.refresh),
            ),
          ],
        ),
        body: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
              child: Wrap(
                spacing: 8,
                children: [
                  for (final entry in <(String?, String)>[
                    (null, 'الكل'),
                    ('hourly', 'ساعي'),
                    ('daily', 'يومي'),
                    ('phenomenon', 'ظواهر'),
                  ])
                    FilterChip(
                      label: Text(entry.$2),
                      selected: _typeFilter == entry.$1,
                      onSelected: (_) => setState(() => _typeFilter = entry.$1),
                    ),
                ],
              ),
            ),
            Expanded(
              child: TabBarView(
                controller: _tabs,
                children: [
                  if (_canReviewQueue)
                    _QueueBody(
                      future: _queue,
                      typeFilter: _typeFilter,
                      onRefresh: _refreshReview,
                      emptyText: 'لا توجد نشرات بانتظار المراجعة',
                      itemBuilder: (item) => _ReviewActions(
                        item: item,
                        onDecide: _decide,
                        canApprove: widget.capabilities?.allows('observation.approve') == true,
                        canReturn: widget.capabilities?.allows('observation.return_for_correction') == true,
                      ),
                    ),
                  if (_canSubmit)
                    _QueueBody(
                      future: _returned,
                      typeFilter: _typeFilter,
                      onRefresh: _refreshReturned,
                      emptyText: 'لا توجد نشرات مُرجَعة لك في هذه المحطة',
                      itemBuilder: (item) => _ReturnedActions(
                        item: item,
                        onResubmit: _resubmit,
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
      );
  }

  Future<void> _decide(ObservationQueueItem item, String decision) async {
    if (decision == 'approve' &&
        widget.capabilities?.allows('observation.approve') != true) {
      return;
    }
    if (decision == 'return_for_correction' &&
        widget.capabilities?.allows('observation.return_for_correction') != true) {
      return;
    }
    String? note;
    if (decision == 'return_for_correction') {
      final controller = TextEditingController();
      note = await showDialog<String>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: const Text('سبب الإرجاع'),
          content: TextField(
            controller: controller,
            autofocus: true,
            maxLength: 2000,
            maxLines: 3,
            decoration: const InputDecoration(
              hintText: 'اكتب الملاحظات المطلوبة لاستكمال النشرة',
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text('إلغاء'),
            ),
            FilledButton(
              onPressed: () {
                final value = controller.text.trim();
                if (value.isNotEmpty) Navigator.pop(dialogContext, value);
              },
              child: const Text('تأكيد الإرجاع'),
            ),
          ],
        ),
      );
      controller.dispose();
      if (note == null || note.isEmpty) return;
    } else {
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: const Text('اعتماد النشرة'),
          content: const Text('هل تريد اعتماد هذه النشرة؟'),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: const Text('إلغاء'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(dialogContext, true),
              child: const Text('اعتماد'),
            ),
          ],
        ),
      );
      if (confirmed != true) return;
    }

    try {
      await widget.api.decideObservation(
        stationId: widget.stationId,
        observationId: item.id,
        decision: decision,
        note: note,
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('تم إرسال قرار المراجعة')),
      );
      await _refreshReview();
    } on MetraApiException catch (error) {
      if (!mounted) return;
      final message = observationDecisionErrorMessage(error.statusCode);
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
    }
  }

  Future<void> _resubmit(ObservationQueueItem item) async {
    if (!_canSubmit) return;
    final edited = await showReturnedObservationEditor(
      context: context,
      item: item,
    );
    if (edited == null) return;

    try {
      await widget.api.resubmitObservation(
        stationId: widget.stationId,
        observationId: item.id,
        payload: edited,
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('أُعيد تقديم النشرة للمراجعة')),
      );
      await _refreshReturned();
      await _refreshReview();
    } on MetraApiException catch (error) {
      if (!mounted) return;
      final message = observationResubmitErrorMessage(error.statusCode);
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
    }
  }
}

class _QueueBody extends StatelessWidget {
  const _QueueBody({
    required this.future,
    required this.onRefresh,
    required this.emptyText,
    required this.itemBuilder,
    this.typeFilter,
  });

  final Future<List<ObservationQueueItem>> future;
  final Future<void> Function() onRefresh;
  final String emptyText;
  final Widget Function(ObservationQueueItem item) itemBuilder;
  final String? typeFilter;

  @override
  Widget build(BuildContext context) => FutureBuilder<List<ObservationQueueItem>>(
        future: future,
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snapshot.hasError) {
            final error = snapshot.error;
            final message = error is MetraApiException && error.statusCode == 401
                ? 'يرجى تسجيل الدخول أولاً'
                : error is MetraApiException && error.statusCode == 403
                    ? 'ليس لديك صلاحية الوصول إلى نشرات هذه المحطة'
                    : 'تعذر تحميل النشرات. تحقق من الاتصال والإعدادات ثم أعد المحاولة.';
            return Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.cloud_off_outlined, size: 42),
                    const SizedBox(height: 12),
                    Text(message, textAlign: TextAlign.center),
                    const SizedBox(height: 12),
                    FilledButton.icon(
                      onPressed: onRefresh,
                      icon: const Icon(Icons.refresh),
                      label: const Text('إعادة المحاولة'),
                    ),
                  ],
                ),
              ),
            );
          }
          final allRows = snapshot.data ?? const <ObservationQueueItem>[];
          final rows = typeFilter == null
              ? allRows
              : allRows
                  .where((item) => item.observationType == typeFilter)
                  .toList();
          if (allRows.isEmpty) {
            return Center(child: Text(emptyText));
          }
          if (rows.isEmpty) {
            return const Center(child: Text('لا نتائج لنوع النشرة المحدد'));
          }
          return RefreshIndicator(
            onRefresh: onRefresh,
            child: ListView.separated(
              padding: const EdgeInsets.all(16),
              itemCount: rows.length,
              separatorBuilder: (_, __) => const SizedBox(height: 10),
              itemBuilder: (context, index) {
                final item = rows[index];
                return Card(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 6),
                    child: Column(
                      children: [
                        ListTile(
                          leading: const CircleAvatar(
                            child: Icon(Icons.assignment_outlined),
                          ),
                          title: Text(_typeLabel(item.observationType)),
                          subtitle: Text(
                            [
                              _formatUtc(item.observedAt),
                              item.status,
                              if (item.reviewNote != null &&
                                  item.reviewNote!.isNotEmpty)
                                'ملاحظة: ${item.reviewNote}',
                            ].join(' • '),
                            maxLines: 3,
                            overflow: TextOverflow.ellipsis,
                          ),
                          trailing: const Icon(Icons.info_outline),
                          onTap: () => showObservationDetailSheet(
                            context: context,
                            item: item,
                          ),
                        ),
                        itemBuilder(item),
                      ],
                    ),
                  ),
                );
              },
            ),
          );
        },
      );

  static String _typeLabel(String type) => switch (type) {
        'daily' => 'نشرة يومية',
        'hourly' => 'نشرة ساعية',
        'phenomenon' => 'بلاغ ظاهرة جوية',
        _ => 'نشرة: $type',
      };

  /// Always render UTC; never convert to the device local timezone.
  static String _formatUtc(DateTime value) {
    final utc = value.toUtc();
    String two(int n) => n.toString().padLeft(2, '0');
    return '${utc.year}-${two(utc.month)}-${two(utc.day)} '
        '${two(utc.hour)}:${two(utc.minute)}:${two(utc.second)} UTC';
  }
}

class _ReviewActions extends StatelessWidget {
  const _ReviewActions({
    required this.item,
    required this.onDecide,
    required this.canApprove,
    required this.canReturn,
  });

  final ObservationQueueItem item;
  final Future<void> Function(ObservationQueueItem item, String decision) onDecide;
  final bool canApprove;
  final bool canReturn;

  @override
  Widget build(BuildContext context) {
    if (!canApprove && !canReturn) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
      child: Row(
        children: [
          if (canReturn)
            Expanded(
              child: OutlinedButton.icon(
                onPressed: () => onDecide(item, 'return_for_correction'),
                icon: const Icon(Icons.replay),
                label: const Text('إرجاع للتصحيح'),
              ),
            ),
          if (canReturn && canApprove) const SizedBox(width: 8),
          if (canApprove)
            Expanded(
              child: FilledButton.icon(
                onPressed: () => onDecide(item, 'approve'),
                icon: const Icon(Icons.check),
                label: const Text('اعتماد'),
              ),
            ),
        ],
      ),
    );
  }
}

class _ReturnedActions extends StatelessWidget {
  const _ReturnedActions({required this.item, required this.onResubmit});

  final ObservationQueueItem item;
  final Future<void> Function(ObservationQueueItem item) onResubmit;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
        child: SizedBox(
          width: double.infinity,
          child: FilledButton.icon(
            onPressed: () => onResubmit(item),
            icon: const Icon(Icons.upload),
            label: const Text('تصحيح وإعادة التقديم'),
          ),
        ),
      );
}
