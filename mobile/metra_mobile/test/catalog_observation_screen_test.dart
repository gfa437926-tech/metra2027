import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:flutter/material.dart';
import 'package:metra_mobile/core/catalog/observation_field_catalogs.dart';
import 'package:metra_mobile/core/catalog_integration/catalog_form_type.dart';
import 'package:metra_mobile/core/catalog_integration/catalog_observation_repository.dart';
import 'package:metra_mobile/core/catalog_integration/catalog_submission_state.dart';
import 'package:metra_mobile/core/catalog_integration/local_catalog_record_store.dart';
import 'package:metra_mobile/core/drafts/observation_draft_store.dart';
import 'package:metra_mobile/core/security/metra_local_secure_store.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:metra_mobile/core/widgets/metra_observation_form.dart';
import 'package:metra_mobile/features/observations/catalog_observation_screen.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    MetraLocalSecureStore.useSharedPreferencesForTesting();
    LocalCatalogRecordStore.resetForTesting();
    ObservationDraftStore.resetForTesting();
  });

  testWidgets(
    'agricultural catalogue shows local-only banner and field count',
    (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: CatalogObservationScreen(
              title: 'الرصد الزراعي',
              fields: ObservationFieldCatalogs.agricultural,
              formCode: 'agricultural',
            ),
          ),
        ),
      );
      await tester.pump();

      expect(find.textContaining('حفظ على الجهاز فقط'), findsOneWidget);
      expect(find.textContaining('agricultural'), findsOneWidget);
      expect(
        find.textContaining('${ObservationFieldCatalogs.agricultural.length}'),
        findsWidgets,
      );
      expect(find.text('حفظ محلي (بدون خادم)'), findsOneWidget);
    },
  );

  testWidgets('local validate does not claim server persistence', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: CatalogObservationScreen(
            title: 'رصد الأمطار',
            fields: ObservationFieldCatalogs.rainfall,
            formCode: 'rainfall',
          ),
        ),
      ),
    );
    await tester.pump();

    // Banner and submit label already declare local-only behaviour.
    expect(find.textContaining('الحفظ الإنتاجي يتطلب عقد API معتمداً وموافقة صريحة.'), findsOneWidget);
    expect(find.textContaining('حفظ على الجهاز فقط — لا اتصال بخادم METRA'), findsOneWidget);
    expect(find.text('حفظ محلي (بدون خادم)'), findsOneWidget);

    final submit = find.byKey(const Key('metra-observation-submit'));
    expect(submit, findsOneWidget);

    // Empty submit must stay on the client: required-field validation fires and
    // no snackbar claims a server write.
    await tester.ensureVisible(submit);
    await tester.tap(submit);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    expect(find.text('هذا الحقل مطلوب'), findsWidgets);
    expect(find.textContaining('أُرسل'), findsNothing);
    expect(find.textContaining('تم الحفظ على الخادم'), findsNothing);
    expect(find.textContaining('غير متاح لعدم وجود عقد API'), findsNothing);
  });

  testWidgets('catalog drafts stay station-scoped and restore banner', (
    tester,
  ) async {
    const stationA = 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa';
    const stationB = 'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb';

    ObservationDraftStore.instance.clearAll();
    ObservationDraftStore.instance.save(
      stationId: stationA,
      formType: 'rainfall',
      values: {'amount_mm': 12.5},
    );

    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: CatalogObservationScreen(
            title: 'رصد الأمطار',
            fields: ObservationFieldCatalogs.rainfall,
            formCode: 'rainfall',
            formType: CatalogFormType.rainfall,
            stationId: stationA,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.textContaining('مسودة محلية فقط'), findsOneWidget);
    expect(find.text('تجاهل المسودة المحلية'), findsOneWidget);

    // Switch station via a new pump: station B must not show station A draft.
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: CatalogObservationScreen(
            title: 'رصد الأمطار',
            fields: ObservationFieldCatalogs.rainfall,
            formCode: 'rainfall',
            formType: CatalogFormType.rainfall,
            stationId: stationB,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.textContaining('مسودة محلية فقط'), findsNothing);
    expect(
      ObservationDraftStore.instance.hasDraft(stationA, 'rainfall'),
      isTrue,
    );
    expect(
      ObservationDraftStore.instance.hasDraft(stationB, 'rainfall'),
      isFalse,
    );

    ObservationDraftStore.instance.clearAll();
  });
  testWidgets(
    'successful catalogue save is durable before the form reports completion',
    (tester) async {
      const station = 'cccccccc-cccc-4ccc-8ccc-cccccccccccc';
      const account = '33333333-3333-4333-8333-333333333333';
      SharedPreferences.setMockInitialValues({});
      final records = LocalCatalogRecordStore.instance;
      await records.clearAll(persist: true);
      records.setActiveAccountKey(account);
      await records.ensureLoaded();
      final drafts = ObservationDraftStore.instance;
      drafts.setActiveAccountKey(account);
      await drafts.ensureLoaded();
      drafts.clearAll();
      await drafts.flush();
      drafts.save(
        stationId: station,
        formType: 'rainfall',
        values: const {'note': 'قراءة اختبارية'},
      );
      await drafts.flush();
      final repository = _ImmediateCatalogueRepository();

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: CatalogObservationScreen(
              title: 'اختبار الحفظ المحلي',
              fields: const [
                MetraObservationField(id: 'note', label: 'ملاحظة'),
              ],
              formCode: 'test',
              formType: CatalogFormType.rainfall,
              stationId: station,
              repository: repository,
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      await tester.tap(find.byKey(const Key('metra-observation-submit')));
      // The form intentionally shows an animated progress indicator while
      // durable storage and draft retirement complete. pumpAndSettle would
      // wait forever for that animation; pump bounded frames until the draft
      // is cleared by the successful save transaction instead.
      await tester.pump();
      var elapsed = Duration.zero;
      while (drafts.hasDraft(station, 'rainfall') &&
          elapsed < const Duration(seconds: 10)) {
        await tester.pump(const Duration(milliseconds: 50));
        elapsed += const Duration(milliseconds: 50);
      }
      await tester.pump();

      final saved = records.list(stationId: station, formType: 'rainfall');
      expect(saved, hasLength(1));
      expect(saved.single.accountKey, account);
      expect(drafts.hasDraft(station, 'rainfall'), isFalse);
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString('metra2027.local_catalog_records.v1');
      expect(raw, isNotNull);
      expect(
        (jsonDecode(raw!) as List).cast<Map<String, dynamic>>().any(
          (row) => row['id'] == saved.single.id,
        ),
        isTrue,
      );

      drafts.setActiveAccountKey(null);
      drafts.clearAll();
      await drafts.flush();
      records.setActiveAccountKey(null);
      await records.clearAll(persist: true);
    },
  );

  testWidgets(
    'late local catalogue validation cannot save after the active account changes',
    (tester) async {
      const station = 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa';
      const accountA = '11111111-1111-4111-8111-111111111111';
      const accountB = '22222222-2222-4222-8222-222222222222';
      const fields = <MetraObservationField>[
        MetraObservationField(id: 'note', label: 'ملاحظة'),
      ];
      final repository = _PendingCatalogueRepository();
      final records = LocalCatalogRecordStore.instance;
      records.clearAll();
      records.setActiveAccountKey(accountA);
      await records.ensureLoaded();

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: CatalogObservationScreen(
              title: 'اختبار الكتالوج',
              fields: fields,
              formCode: 'test',
              formType: CatalogFormType.rainfall,
              stationId: station,
              repository: repository,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final submit = find.byKey(const Key('metra-observation-submit'));
      await tester.tap(submit);
      await tester.pump();
      expect(repository.wasCalled, isTrue);
      expect(repository.pending.isCompleted, isFalse);

      // Simulate an authenticated account switch while validation is pending.
      records.setActiveAccountKey(accountB);
      repository.pending.complete(
        const CatalogSubmissionResult(
          phase: CatalogSubmissionPhase.localAccepted,
          messageAr: 'تم التحقق محلياً',
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));

      records.setActiveAccountKey(accountA);
      expect(records.list(stationId: station, formType: 'rainfall'), isEmpty);
      records.setActiveAccountKey(accountB);
      expect(records.list(stationId: station, formType: 'rainfall'), isEmpty);
      records.setActiveAccountKey(null);
      records.clearAll();
    },
  );

  testWidgets(
    'late local catalogue validation cannot save into a newly selected station',
    (tester) async {
      const stationA = 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa';
      const stationB = 'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb';
      const fields = <MetraObservationField>[
        MetraObservationField(id: 'note', label: 'ملاحظة'),
      ];
      final repository = _PendingCatalogueRepository();
      final records = LocalCatalogRecordStore.instance;
      records.clearAll();
      await records.ensureLoaded();

      Widget screen(String stationId) => MaterialApp(
        home: Scaffold(
          body: CatalogObservationScreen(
            title: 'اختبار الكتالوج',
            fields: fields,
            formCode: 'test',
            formType: CatalogFormType.rainfall,
            stationId: stationId,
            repository: repository,
          ),
        ),
      );

      await tester.pumpWidget(screen(stationA));
      await tester.pumpAndSettle();
      final submit = find.byKey(const Key('metra-observation-submit'));
      expect(submit, findsOneWidget);
      await tester.tap(submit);
      await tester.pump();
      expect(repository.wasCalled, isTrue);
      expect(repository.pending.isCompleted, isFalse);

      // Reuse the same State with a different station while validation waits.
      await tester.pumpWidget(screen(stationB));
      await tester.pumpAndSettle();
      repository.pending.complete(
        const CatalogSubmissionResult(
          phase: CatalogSubmissionPhase.localAccepted,
          messageAr: 'تم التحقق محلياً',
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));

      expect(
        records.list(stationId: stationA, formType: 'rainfall'),
        isEmpty,
      );
      expect(
        records.list(stationId: stationB, formType: 'rainfall'),
        isEmpty,
      );
      records.clearAll();
    },
  );


  testWidgets(
    'discard confirmation cannot clear a different station draft after station switch',
    (tester) async {
      const stationA = 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa';
      const stationB = 'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb';
      final drafts = ObservationDraftStore.instance;
      drafts.save(
        stationId: stationA,
        formType: 'rainfall',
        values: const {'amount_mm': 12.5},
      );
      drafts.save(
        stationId: stationB,
        formType: 'rainfall',
        values: const {'amount_mm': 24.0},
      );

      Widget screen(String stationId) => MaterialApp(
            home: Scaffold(
              body: CatalogObservationScreen(
                title: 'رصد الأمطار',
                fields: ObservationFieldCatalogs.rainfall,
                formCode: 'rainfall',
                formType: CatalogFormType.rainfall,
                stationId: stationId,
              ),
            ),
          );

      await tester.pumpWidget(screen(stationA));
      await tester.pumpAndSettle();
      await tester.tap(find.text('تجاهل المسودة المحلية'));
      await tester.pumpAndSettle();
      expect(find.text('تجاهل المسودة المحلية؟'), findsOneWidget);

      // Keep the confirmation visible while reusing the form State for B.
      await tester.pumpWidget(screen(stationB));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'تجاهل المسودة'));
      await tester.pumpAndSettle();

      expect(drafts.hasDraft(stationA, 'rainfall'), isTrue);
      expect(drafts.hasDraft(stationB, 'rainfall'), isTrue);
    },
  );

  testWidgets(
    'discard confirmation preserves a newer edit to the same local draft',
    (tester) async {
      const station = 'cccccccc-cccc-4ccc-8ccc-cccccccccccc';
      final drafts = ObservationDraftStore.instance;
      drafts.save(
        stationId: station,
        formType: 'rainfall',
        values: const {'amount_mm': 12.5},
      );

      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: CatalogObservationScreen(
              title: 'رصد الأمطار',
              fields: ObservationFieldCatalogs.rainfall,
              formCode: 'rainfall',
              formType: CatalogFormType.rainfall,
              stationId: station,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('تجاهل المسودة المحلية'));
      await tester.pumpAndSettle();

      // Simulate a later field save while the confirmation dialog is open.
      drafts.save(
        stationId: station,
        formType: 'rainfall',
        values: const {'amount_mm': 27.5},
      );
      await tester.tap(find.widgetWithText(FilledButton, 'تجاهل المسودة'));
      await tester.pumpAndSettle();

      expect(drafts.hasDraft(station, 'rainfall'), isTrue);
      expect(drafts.get(station, 'rainfall')!.values['amount_mm'], 27.5);
    },
  );

}


class _PendingCatalogueRepository implements CatalogObservationRepository {
  final Completer<CatalogSubmissionResult> pending =
      Completer<CatalogSubmissionResult>();
  bool wasCalled = false;

  @override
  List<MetraObservationField> fieldsFor(CatalogFormType type) =>
      const <MetraObservationField>[];

  @override
  Future<CatalogSubmissionResult> submitLocal({
    required CatalogFormType type,
    required String stationId,
    required Map<String, Object?> values,
  }) {
    wasCalled = true;
    return pending.future;
  }
}

class _ImmediateCatalogueRepository implements CatalogObservationRepository {
  @override
  List<MetraObservationField> fieldsFor(CatalogFormType type) =>
      const <MetraObservationField>[];

  @override
  Future<CatalogSubmissionResult> submitLocal({
    required CatalogFormType type,
    required String stationId,
    required Map<String, Object?> values,
  }) async =>
      const CatalogSubmissionResult(
        phase: CatalogSubmissionPhase.localAccepted,
        messageAr: 'حُفظ محلياً',
      );






}
