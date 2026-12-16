import 'package:flutter/material.dart';

import '../../core/api/metra_api_client.dart';

/// Station catalogue review is shown only when the server confirms the
/// owner-authority scoped stations.catalogue.review capability.
class StationCatalogueReviewScreen extends StatefulWidget {
  const StationCatalogueReviewScreen({super.key, required this.api, required this.stationId});

  final MetraApiClient api;
  final String stationId;

  @override
  State<StationCatalogueReviewScreen> createState() =>
      _StationCatalogueReviewScreenState();
}

class _StationCatalogueReviewScreenState
    extends State<StationCatalogueReviewScreen> {
  late Future<List<StationDirectoryItem>> _stations;
  final Set<String> _busyStations = <String>{};
  String? _error;
  String? _feedback;

  @override
  void initState() {
    super.initState();
    _load();
  }

  void _load() {
    _stations = widget.api.getAllStationDirectory();
  }

  Future<String?> _reason(String title) => showDialog<String>(
        context: context,
        builder: (_) => _StationCatalogueReviewReasonDialog(title: title),
      );

  Future<void> _decide(StationDirectoryItem station, String decision) async {
    if (_busyStations.contains(station.id)) return;
    final reason = await _reason(switch (decision) {
      'approved' => 'سبب اعتماد المحطة',
      'rejected' => 'سبب رفض المحطة',
      _ => 'التعديلات المطلوبة',
    });
    if (reason == null || !mounted) return;

    setState(() {
      _busyStations.add(station.id);
      _error = null;
      _feedback = null;
    });
    try {
      await widget.api.reviewStationCatalogue(
        stationId: station.id,
        decision: decision,
        reason: reason,
      );
      if (!mounted) return;
      setState(() {
        _feedback = 'تم إرسال قرار المحطة إلى الخادم.';
        _load();
      });
    } on MetraApiException catch (error) {
      if (!mounted) return;
      setState(() {
        _error = switch (error.statusCode) {
          401 => 'انتهت الجلسة. سجّل الدخول مجدداً.',
          403 => 'لا تملك صلاحية مراجعة دليل المحطات.',
          404 => 'المحطة غير موجودة.',
          409 => 'تغيرت حالة المحطة. حدّث القائمة.',
          503 => 'خدمة مراجعة المحطات غير متاحة.',
          _ => 'تعذر حفظ قرار المحطة (HTTP ${error.statusCode}).',
        };
      });
    } catch (_) {
      if (mounted) setState(() => _error = 'تعذر الاتصال بخدمة مراجعة المحطات.');
    } finally {
      if (mounted) setState(() => _busyStations.remove(station.id));
    }
  }

  @override
  Widget build(BuildContext context) => Directionality(
        textDirection: TextDirection.rtl,
        child: Scaffold(
          appBar: AppBar(
            title: const Text('مراجعة دليل المحطات'),
            actions: [
              IconButton(
                tooltip: 'تحديث',
                onPressed: () => setState(_load),
                icon: const Icon(Icons.refresh),
              ),
            ],
          ),
          body: FutureBuilder<List<StationDirectoryItem>>(
            future: _stations,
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
                        const Text('تعذر تحميل دليل المحطات من الخادم.'),
                        TextButton(
                          onPressed: () => setState(_load),
                          child: const Text('إعادة المحاولة'),
                        ),
                      ],
                    ),
                  ),
                );
              }
              final pending = (snapshot.data ?? const <StationDirectoryItem>[])
                  .where((station) => station.id == widget.stationId && station.approvalStatus == 'pending')
                  .toList(growable: false);
              return ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  const Card(
                    child: ListTile(
                      leading: Icon(Icons.verified_user_outlined),
                      title: Text('صلاحية مراجعة خادمية'),
                      subtitle: Text(
                        'تُعرض المحطات المعلّقة فقط. يتحقق الخادم من صلاحية network director ونطاق الجهة قبل حفظ أي قرار.',
                      ),
                    ),
                  ),
                  if (_error != null)
                    Text(_error!, style: const TextStyle(color: Colors.red)),
                  if (_feedback != null)
                    Text(_feedback!, style: const TextStyle(color: Colors.green)),
                  if (pending.isEmpty)
                    const Padding(
                      padding: EdgeInsets.all(24),
                      child: Center(child: Text('لا توجد محطات بانتظار الاعتماد.')),
                    ),
                  for (final station in pending)
                    Card(
                      child: Padding(
                        padding: const EdgeInsets.all(12),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Text(
                              station.nameArabic,
                              style: const TextStyle(fontWeight: FontWeight.bold),
                            ),
                            const SizedBox(height: 4),
                            Text('${station.localCode} • ${station.stationType}'),
                            Text('الحالة التشغيلية: ${station.operationalStatus}'),
                            const SizedBox(height: 10),
                            if (_busyStations.contains(station.id))
                              const Center(child: CircularProgressIndicator())
                            else
                              Wrap(
                                spacing: 8,
                                runSpacing: 8,
                                children: [
                                  OutlinedButton(
                                    onPressed: () => _decide(station, 'changes_requested'),
                                    child: const Text('طلب تعديلات'),
                                  ),
                                  OutlinedButton(
                                    onPressed: () => _decide(station, 'rejected'),
                                    child: const Text('رفض'),
                                  ),
                                  FilledButton(
                                    onPressed: () => _decide(station, 'approved'),
                                    child: const Text('اعتماد'),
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
        ),
      );
}

class _StationCatalogueReviewReasonDialog extends StatefulWidget {
  const _StationCatalogueReviewReasonDialog({required this.title});

  final String title;

  @override
  State<_StationCatalogueReviewReasonDialog> createState() =>
      _StationCatalogueReviewReasonDialogState();
}

class _StationCatalogueReviewReasonDialogState
    extends State<_StationCatalogueReviewReasonDialog> {
  final TextEditingController _controller = TextEditingController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        title: Text(widget.title),
        content: TextField(
          controller: _controller,
          autofocus: true,
          minLines: 2,
          maxLines: 4,
          maxLength: 2000,
          decoration: const InputDecoration(
            hintText: 'اكتب سبب القرار (خمسة أحرف على الأقل)',
            border: OutlineInputBorder(),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('إلغاء'),
          ),
          FilledButton(
            onPressed: () {
              final value = _controller.text.trim();
              if (value.length >= 5) Navigator.pop(context, value);
            },
            child: const Text('تأكيد'),
          ),
        ],
      );
}
