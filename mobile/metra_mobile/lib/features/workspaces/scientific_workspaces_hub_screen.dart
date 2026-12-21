import 'package:flutter/material.dart';

import '../../core/widgets/metra_ui.dart';
import '../ai/ai_workspace_screen.dart';
import '../climatol/climatol_workspace_screen.dart';
import '../instruments/instrument_management_screen.dart';
import '../records/records_review_workspace_screen.dart';

/// Restored scientific and instrument workspaces from the earlier METRA UI
/// branch. This hub deliberately distinguishes interface readiness from
/// server-backed operational readiness.
class ScientificWorkspacesHubScreen extends StatelessWidget {
  const ScientificWorkspacesHubScreen({super.key, this.stationId});

  final String? stationId;

  void _open(BuildContext context, String title, Widget child) {
    Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (_) => Scaffold(
          appBar: AppBar(title: Text(title)),
          body: child,
        ),
      ),
    );
  }

  void _requireStation(BuildContext context) {
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('اختر محطة من دليل المحطات أولاً لفتح مساحة CLIMATOL.'),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final hasStation = stationId != null && stationId!.trim().isNotEmpty;
    return Directionality(
      textDirection: TextDirection.rtl,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
        children: [
          const MetraPageHeader(
            title: 'المختبرات العلمية والأرشيف',
            subtitle:
                'مساحات السجلات الورقية والميكانيكية، تدقيق الصور، دورة حياة الذكاء الاصطناعي، الأجهزة والتجانس المناخي.',
          ),
          const SizedBox(height: 8),
          const MetraStatusBanner(
            tone: MetraBannerTone.warning,
            message:
                'تمت استعادة واجهات العمل من فرع METRA السابق. إنشاء المسودات وبعض أدوات المراجعة متاح محلياً؛ رفع الصور والتخزين وOCR والذكاء الاصطناعي وتنفيذ CLIMATOL وحفظ الأجهزة مركزياً لم تُربط بعد بخدمات الإنتاج.',
          ),
          const SizedBox(height: 14),
          _WorkspaceTile(
            title: 'أرشيف السجلات الورقية وصور الأجهزة',
            subtitle:
                'Thermograph وHygrograph وBarograph وPluviograph، مراجعة الصور والمقارنة الثلاثية وضبط الجودة.',
            icon: Icons.document_scanner_outlined,
            status: 'واجهة ومسودة محلية',
            onTap: () => _open(
              context,
              'أرشيف السجلات وتدقيق الصور',
              const RecordsReviewWorkspaceScreen(),
            ),
          ),
          _WorkspaceTile(
            title: 'مختبر الذكاء الاصطناعي',
            subtitle:
                'مجموعات البيانات والوسم والتقسيم والتدريب والتقييم وسجل النماذج والاعتماد والمراقبة.',
            icon: Icons.psychology_outlined,
            status: 'واجهة إدارة فقط',
            onTap: () => _open(
              context,
              'مختبر الذكاء الاصطناعي',
              const AiWorkspaceScreen(),
            ),
          ),
          _WorkspaceTile(
            title: 'CLIMATOL والتجانس المناخي',
            subtitle:
                'تهيئة المهام والسلاسل الزمنية ونقاط الانقطاع والمحطات المرجعية ومراجعة الإصدارات والتقارير.',
            icon: Icons.query_stats_outlined,
            status: hasStation ? 'يتطلب ربط محرك R' : 'يتطلب اختيار محطة',
            onTap: hasStation
                ? () => _open(
                      context,
                      'CLIMATOL والتجانس المناخي',
                      ClimatolWorkspaceScreen(stationId: stationId!),
                    )
                : () => _requireStation(context),
          ),
          _WorkspaceTile(
            title: 'إدارة الأجهزة والمعايرة والصيانة',
            subtitle:
                'جرد الأجهزة وربطها بالمحطات وفترات التشغيل والمعايرة وسجل الصيانة.',
            icon: Icons.precision_manufacturing_outlined,
            status: 'واجهة ومسودات محلية',
            onTap: () => _open(
              context,
              'إدارة الأجهزة والمعايرة',
              const InstrumentManagementScreen(),
            ),
          ),
        ],
      ),
    );
  }
}

class _WorkspaceTile extends StatelessWidget {
  const _WorkspaceTile({
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.status,
    required this.onTap,
  });

  final String title;
  final String subtitle;
  final IconData icon;
  final String status;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Card(
        elevation: 0,
        margin: const EdgeInsets.only(bottom: 10),
        child: ListTile(
          contentPadding:
              const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          leading: CircleAvatar(
            backgroundColor: metraBlue.withValues(alpha: .10),
            child: Icon(icon, color: metraBlue),
          ),
          title: Text(title,
              style: const TextStyle(fontWeight: FontWeight.w800)),
          subtitle: Padding(
            padding: const EdgeInsets.only(top: 5),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(subtitle),
                const SizedBox(height: 6),
                MetraStatusBadge(
                    label: status, tone: MetraBannerTone.warning),
              ],
            ),
          ),
          trailing: const Icon(Icons.chevron_left),
          onTap: onTap,
        ),
      );
}
