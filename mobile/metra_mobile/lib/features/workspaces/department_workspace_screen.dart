import 'package:flutter/material.dart';

/// Role-oriented department workspace shell.
///
/// This screen deliberately separates the requested department UI from live
/// operational data. A section is never presented as active until an approved
/// API contract and server-side permission check are available.
class DepartmentWorkspaceScreen extends StatelessWidget {
  const DepartmentWorkspaceScreen({
    super.key,
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.sections,
  });

  final String title;
  final String subtitle;
  final IconData icon;
  final List<DepartmentWorkspaceSection> sections;

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: TextDirection.rtl,
      child: DefaultTabController(
        length: 3,
        child: Scaffold(
          appBar: AppBar(
            title: Text(title),
            bottom: const TabBar(
              isScrollable: true,
              tabs: [
                Tab(icon: Icon(Icons.dashboard_outlined), text: 'نظرة عامة'),
                Tab(icon: Icon(Icons.account_tree_outlined), text: 'مسارات العمل'),
                Tab(icon: Icon(Icons.policy_outlined), text: 'الصلاحيات والتدقيق'),
              ],
            ),
          ),
          body: TabBarView(
            children: [
              _overview(context),
              _workflows(context),
              _governance(context),
            ],
          ),
        ),
      ),
    );
  }

  Widget _overview(BuildContext context) => ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Card(
            elevation: 0,
            child: Padding(
              padding: const EdgeInsets.all(18),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(icon, size: 34, color: Theme.of(context).colorScheme.primary),
                  const SizedBox(height: 12),
                  Text(title, style: Theme.of(context).textTheme.titleLarge),
                  const SizedBox(height: 8),
                  Text(subtitle, style: Theme.of(context).textTheme.bodyMedium),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
          const _ContractGate(),
          const SizedBox(height: 12),
          Text('نطاق مسؤولية الواجهة',
              style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 8),
          for (final section in sections)
            Card(
              elevation: 0,
              child: ListTile(
                leading: Icon(section.icon),
                title: Text(section.title),
                subtitle: Text(section.description),
                trailing: const Icon(Icons.lock_outline),
              ),
            ),
        ],
      );

  Widget _workflows(BuildContext context) => ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Text('مسارات العمل', style: Theme.of(context).textTheme.titleLarge),
          const SizedBox(height: 8),
          const Text(
            'توضح هذه المسارات نقاط الاستلام والمراجعة والتصعيد والإغلاق المطلوبة. '
            'تبقى أزرار التنفيذ غير متاحة إلى أن يوفّر الخادم عمليات موثقة ومصرحاً بها.',
          ),
          const SizedBox(height: 12),
          for (var index = 0; index < sections.length; index++)
            Card(
              elevation: 0,
              child: ListTile(
                leading: CircleAvatar(child: Text('${index + 1}')),
                title: Text(sections[index].title),
                subtitle: Text(sections[index].description),
                trailing: const Icon(Icons.hourglass_empty),
              ),
            ),
        ],
      );

  Widget _governance(BuildContext context) => ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Text('ضوابط التشغيل', style: Theme.of(context).textTheme.titleLarge),
          const SizedBox(height: 12),
          const _GovernanceItem(
            title: 'الصلاحيات',
            detail: 'يحدد الخادم هوية المستخدم ودوره ونطاق المحطات؛ لا تمنح هذه الواجهة صلاحيات محلية.',
          ),
          const _GovernanceItem(
            title: 'مصدر البيانات',
            detail: 'لا تُعرض أرقام أو بلاغات أو حالات افتراضية. يجب أن تتضمن كل قراءة مصدرها ووقت تحديثها.',
          ),
          const _GovernanceItem(
            title: 'سجل التدقيق',
            detail: 'تتطلب القرارات الحساسة سجلاً خادمياً غير قابل للتعديل مع هوية المنفذ وسبب القرار.',
          ),
          const _GovernanceItem(
            title: 'التصدير والمرفقات',
            detail: 'يبقى التصدير ورفع المرفقات معطلين حتى اعتماد عقود API وفحوصات الوصول وحماية الملفات.',
          ),
          const SizedBox(height: 12),
          const _ContractGate(),
        ],
      );
}

class DepartmentWorkspaceSection {
  const DepartmentWorkspaceSection({
    required this.title,
    required this.description,
    this.icon = Icons.work_outline,
  });

  final String title;
  final String description;
  final IconData icon;
}

class _ContractGate extends StatelessWidget {
  const _ContractGate();

  @override
  Widget build(BuildContext context) => Card(
        elevation: 0,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Icon(Icons.lock_clock_outlined),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  'واجهة القسم متاحة للمراجعة. بيانات التشغيل والإجراءات المركزية '
                  'موقوفة حتى وجود عقد API موثق واختبار صلاحيات الخادم. '
                  'لا يتم إنشاء أو تعديل سجلات أو صلاحيات من هذه الشاشة.',
                  style: Theme.of(context).textTheme.bodyMedium,
                ),
              ),
            ],
          ),
        ),
      );
}

class _GovernanceItem extends StatelessWidget {
  const _GovernanceItem({required this.title, required this.detail});

  final String title;
  final String detail;

  @override
  Widget build(BuildContext context) => Card(
        elevation: 0,
        child: ListTile(
          leading: const Icon(Icons.verified_user_outlined),
          title: Text(title),
          subtitle: Text(detail),
        ),
      );
}
