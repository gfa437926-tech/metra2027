import 'package:flutter/material.dart';

import '../../core/api/metra_api_client.dart';
import 'observation_archive_screen.dart';
import 'observation_reports_screen.dart';
import 'reports_hub_screen.dart';

/// Combines the restored reports capability hub with the current account- and
/// station-scoped local-record reports. Central reports remain gated until a
/// permission-checked API contract is available.
class MetraReportsWorkspaceScreen extends StatelessWidget {
  const MetraReportsWorkspaceScreen({
    super.key,
    required this.api,
    required this.stationId,
  });

  final MetraApiClient api;
  final String? stationId;

  void _openArchive(BuildContext context) {
    Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (_) => Scaffold(
          appBar: AppBar(title: const Text('أرشيف الرصدات المعتمدة')),
          body: ObservationArchiveScreen(api: api, stationId: stationId),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => Directionality(
        textDirection: TextDirection.rtl,
        child: DefaultTabController(
          length: 2,
          child: Column(
            children: [
              const Material(
                color: Colors.white,
                child: TabBar(
                  isScrollable: true,
                  tabs: [
                    Tab(icon: Icon(Icons.analytics_outlined), text: 'مركز التقارير'),
                    Tab(icon: Icon(Icons.folder_copy_outlined), text: 'التقارير المحلية'),
                  ],
                ),
              ),
              Expanded(
                child: TabBarView(
                  children: [
                    Builder(
                      builder: (tabContext) => ReportsHubScreen(
                        onOpenArchive: () => _openArchive(tabContext),
                      ),
                    ),
                    ObservationReportsScreen(
                      api: api,
                      initialStationId: stationId,
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      );
}
