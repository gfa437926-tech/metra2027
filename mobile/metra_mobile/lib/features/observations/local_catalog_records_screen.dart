import 'package:material_ui/material_ui.dart';

import '../../core/catalog_integration/catalog_form_type.dart';
import '../../core/catalog_integration/local_catalog_record.dart';
import '../../core/catalog_integration/local_catalog_record_store.dart';
import '../../core/widgets/metra_async_state.dart';
import 'catalog_observation_screen.dart';

/// On-device catalogue history for one form type and station.
///
/// Does not call the network and never presents rows as server-backed.
class LocalCatalogRecordsScreen extends StatefulWidget {
  const LocalCatalogRecordsScreen({
    super.key,
    required this.stationId,
    required this.formType,
    required this.titleAr,
    required this.fields,
  });

  final String stationId;
  final CatalogFormType formType;
  final String titleAr;
  final List fields;

  @override
  State<LocalCatalogRecordsScreen> createState() =>
      _LocalCatalogRecordsScreenState();
}

class _LocalCatalogRecordsScreenState extends State<LocalCatalogRecordsScreen> {
  final _query = TextEditingController();
  bool _includeArchived = false;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    LocalCatalogRecordStore.instance.addListener(_onChanged);
    _bootstrap();
  }

  @override
  void dispose() {
    LocalCatalogRecordStore.instance.removeListener(_onChanged);
    _query.dispose();
    super.dispose();
  }

  void _onChanged() {
    if (mounted) setState(() {});
  }

  Future<void> _bootstrap() async {
    await LocalCatalogRecordStore.instance.ensureLoaded();
    if (mounted) setState(() => _loading = false);
  }

  List<LocalCatalogRecord> get _rows {
    final q = _query.text.trim().toLowerCase();
    final all = LocalCatalogRecordStore.instance.forStationAndType(
      stationId: widget.stationId,
      formType: widget.formType.code,
      includeArchived: _includeArchived,
    );
    if (q.isEmpty) return all;
    return all.where((r) {
      final blob = r.values.values.map((v) => '$v').join(' ').toLowerCase();
      return blob.contains(q) || r.id.toLowerCase().contains(q);
    }).toList();
  }

  @override
  Widget build(BuildContext context) {
    final rows = _rows;
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        appBar: AppBar(
          title: Text('سجلات محلية — ${widget.titleAr}'),
        ),
        body: Column(
          children: [
            const Material(
              color: Color(0xFFFFF7E8),
              child: Padding(
                padding: EdgeInsets.all(12),
                child: Text(
                  'سجلات على هذا الجهاز فقط. لا تُرسل إلى الخادم. لن تظهر لراصدين آخرين أو على أجهزة أخرى.',
                  style: TextStyle(fontSize: 13, height: 1.4, color: Color(0xFF7C5E10)),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 10, 12, 0),
              child: TextField(
                controller: _query,
                decoration: InputDecoration(
                  labelText: 'بحث محلي',
                  prefixIcon: const Icon(Icons.search),
                  border: const OutlineInputBorder(),
                  suffixIcon: _query.text.isEmpty
                      ? null
                      : IconButton(
                          onPressed: () {
                            _query.clear();
                            setState(() {});
                          },
                          icon: const Icon(Icons.clear),
                        ),
                ),
                onChanged: (_) => setState(() {}),
              ),
            ),
            SwitchListTile(
              title: const Text('إظهار المؤرشفة محلياً'),
              value: _includeArchived,
              onChanged: (v) => setState(() => _includeArchived = v),
            ),
            Expanded(
              child: _loading
                  ? MetraAsyncStatePanel.loading(
                      message: 'جاري تحميل السجلات المحلية…',
                    )
                  : rows.isEmpty
                      ? MetraAsyncStatePanel.empty(
                          icon: Icons.folder_off_outlined,
                          title: _query.text.trim().isEmpty
                              ? 'لا توجد سجلات محلية'
                              : 'لا توجد سجلات مطابقة للبحث المحلي',
                          subtitle: _query.text.trim().isEmpty
                              ? 'بعد التحقق المحلي الناجح تُحفظ السجلات على هذا الجهاز فقط. لا إرسال للخادم.'
                              : 'البحث محلي على الجهاز فقط ولم يُستعلم أي خادم.',
                        )
                      : ListView.separated(
                          padding: const EdgeInsets.all(12),
                          itemCount: rows.length,
                          separatorBuilder: (_, __) => const SizedBox(height: 8),
                          itemBuilder: (context, index) {
                            final record = rows[index];
                            final date = record.values['observationDate'] ??
                                record.updatedAt.toIso8601String();
                            final archived = record.status ==
                                LocalCatalogRecordStatus.localArchived;
                            return Card(
                              elevation: 0,
                              child: ListTile(
                                title: Text(
                                  archived
                                      ? 'مؤرشف محلياً · $date'
                                      : 'محلي · $date',
                                ),
                                subtitle: Text(record.id),
                                onTap: () {},
                              ),
                            );
                          },
                        ),
            ),
          ],
        ),
      ),
    );
  }
}
