import 'package:flutter/material.dart';

/// Dedicated FTN communications workspace. Operational values and actions are
/// intentionally gated until a reviewed server contract and authorization
/// policy are available; this screen never fabricates transfer state.
class FtnCommunicationsWorkspaceScreen extends StatelessWidget {
  const FtnCommunicationsWorkspaceScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: TextDirection.rtl,
      child: DefaultTabController(
        length: 4,
        child: Scaffold(
          appBar: AppBar(
            title: const Text('مركز الاتصالات وFTN'),
            bottom: const TabBar(
              isScrollable: true,
              tabs: [
                Tab(icon: Icon(Icons.dashboard_outlined), text: 'نظرة عامة'),
                Tab(icon: Icon(Icons.sync_alt), text: 'طوابير النقل'),
                Tab(icon: Icon(Icons.router_outlined), text: 'الروابط والتشخيص'),
                Tab(icon: Icon(Icons.policy_outlined), text: 'التدقيق والصلاحيات'),
              ],
            ),
          ),
          body: const TabBarView(
            children: [
              _FtnOverview(),
              _FtnQueue(),
              _FtnLinks(),
              _FtnGovernance(),
            ],
          ),
        ),
      ),
    );
  }
}

class _FtnOverview extends StatelessWidget {
  const _FtnOverview();

  @override
  Widget build(BuildContext context) => ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Text('مراقبة نقل النشرات والملفات بين المحطات والمركز',
              style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 12),
          const _FtnContractGate(),
          const SizedBox(height: 12),
          const Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              _FtnMetric(label: 'آخر نقل ناجح', value: 'غير متاح'),
              _FtnMetric(label: 'ملفات بانتظار النقل', value: 'غير متاح'),
              _FtnMetric(label: 'ملفات مرفوضة', value: 'غير متاح'),
              _FtnMetric(label: 'روابط منقطعة', value: 'غير متاح'),
            ],
          ),
          const SizedBox(height: 12),
          const _FtnSection(
            title: 'مراقبة دورة النقل',
            lines: [
              'استلام الملف من المحطة',
              'التحقق من بنية الملف ومرجعه',
              'إرسال الملف إلى الوجهة المعتمدة',
              'استلام إقرار التسليم أو سبب الرفض',
            ],
          ),
        ],
      );
}

class _FtnQueue extends StatelessWidget {
  const _FtnQueue();

  @override
  Widget build(BuildContext context) => ListView(
        padding: const EdgeInsets.all(16),
        children: const [
          _FtnContractGate(),
          SizedBox(height: 12),
          _FtnSection(
            title: 'مرشحات طابور النقل',
            lines: [
              'المحطة ورمز FTN',
              'اتجاه النقل: إرسال أو استقبال',
              'نوع النشرة ومرجع الملف',
              'الفترة الزمنية بتوقيت UTC',
              'الحالة: بانتظار الإرسال أو مرسل أو مستلم أو مرفوض',
            ],
          ),
          SizedBox(height: 12),
          _FtnUnavailablePanel(
            title: 'طابور FTN غير متصل',
            detail: 'لا يوجد حالياً عقد API موثق لقراءة طوابير FTN أو إعادة المحاولة. لن تظهر ملفات أو حالات افتراضية.',
          ),
        ],
      );
}

class _FtnLinks extends StatelessWidget {
  const _FtnLinks();

  @override
  Widget build(BuildContext context) => ListView(
        padding: const EdgeInsets.all(16),
        children: const [
          _FtnContractGate(),
          SizedBox(height: 12),
          _FtnSection(
            title: 'بيانات فحص الاتصال المطلوبة',
            lines: [
              'رمز المحطة وعنوان نقطة الاتصال المعتمدة',
              'نوع الرابط ووسيلة الاتصال',
              'وقت آخر اتصال ناجح UTC',
              'زمن الاستجابة وفقد الحزم عند توفر القياس',
              'سبب الانقطاع ومرجع البلاغ الفني',
            ],
          ),
          SizedBox(height: 12),
          _FtnUnavailablePanel(
            title: 'تشخيص الروابط غير متاح',
            detail: 'لا تنفذ هذه الواجهة اختبارات اتصال أو أوامر شبكية. يلزم مصدر مراقبة معتمد وصلاحية خادمية قبل عرض الحالة أو تشغيل الفحص.',
          ),
        ],
      );
}

class _FtnGovernance extends StatelessWidget {
  const _FtnGovernance();

  @override
  Widget build(BuildContext context) => ListView(
        padding: const EdgeInsets.all(16),
        children: const [
          _FtnSection(
            title: 'ضوابط مسؤول FTN',
            lines: [
              'عرض الملفات يقتصر على المحطات والنطاقات المصرح بها.',
              'إعادة الإرسال أو إعادة المعالجة تتطلب صلاحية مستقلة وسبباً موثقاً.',
              'لا يجوز تعديل محتوى الملف الأصلي أو حذف سجل التسليم.',
              'تُحفظ هوية المنفذ ووقت الإجراء ونتيجته في سجل تدقيق خادمي.',
            ],
          ),
          SizedBox(height: 12),
          _FtnContractGate(),
        ],
      );
}

class _FtnMetric extends StatelessWidget {
  const _FtnMetric({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) => SizedBox(
        width: 155,
        child: Card(
          elevation: 0,
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(value, style: Theme.of(context).textTheme.titleLarge),
                const SizedBox(height: 6),
                Text(label),
              ],
            ),
          ),
        ),
      );
}

class _FtnSection extends StatelessWidget {
  const _FtnSection({required this.title, required this.lines});

  final String title;
  final List<String> lines;

  @override
  Widget build(BuildContext context) => Card(
        elevation: 0,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title, style: Theme.of(context).textTheme.titleMedium),
              const SizedBox(height: 8),
              for (final line in lines)
                ListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.radio_button_unchecked),
                  title: Text(line),
                ),
            ],
          ),
        ),
      );
}

class _FtnContractGate extends StatelessWidget {
  const _FtnContractGate();

  @override
  Widget build(BuildContext context) => const Card(
        elevation: 0,
        child: ListTile(
          leading: Icon(Icons.lock_clock_outlined),
          title: Text('مصدر FTN غير موصول'),
          subtitle: Text(
            'تُعرض بنية الواجهة فقط. بيانات النقل والإجراءات المركزية معطلة حتى اعتماد عقد API وفحوصات الصلاحيات.',
          ),
        ),
      );
}

class _FtnUnavailablePanel extends StatelessWidget {
  const _FtnUnavailablePanel({required this.title, required this.detail});

  final String title;
  final String detail;

  @override
  Widget build(BuildContext context) => Card(
        elevation: 0,
        child: Padding(
          padding: const EdgeInsets.all(18),
          child: Column(
            children: [
              const Icon(Icons.cloud_off_outlined, size: 32),
              const SizedBox(height: 8),
              Text(title, style: Theme.of(context).textTheme.titleMedium),
              const SizedBox(height: 6),
              Text(detail, textAlign: TextAlign.center),
            ],
          ),
        ),
      );
}
