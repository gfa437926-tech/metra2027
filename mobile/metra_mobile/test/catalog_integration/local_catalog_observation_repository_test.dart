import 'package:flutter_test/flutter_test.dart';
import 'package:metra_mobile/core/catalog_integration/catalog_form_type.dart';
import 'package:metra_mobile/core/catalog/observation_field_catalogs.dart';
import 'package:metra_mobile/core/catalog_integration/catalog_submission_state.dart';
import 'package:metra_mobile/core/catalog_integration/local_catalog_observation_repository.dart';
import 'package:metra_mobile/core/drafts/observation_draft_store.dart';
import 'package:metra_mobile/core/security/metra_local_secure_store.dart';
import 'package:metra_mobile/core/widgets/metra_observation_form.dart';

void main() {
  MetraLocalSecureStore.useSharedPreferencesForTesting();
  late ObservationDraftStore drafts;
  late LocalCatalogObservationRepository repo;

  setUp(() {
    drafts = ObservationDraftStore.instance;
    drafts.clearAll();
    repo = LocalCatalogObservationRepository(draftStore: drafts);
  });

  tearDown(() => drafts.clearAll());

  test('rainfall required fields block local accept', () async {
    final result = await repo.submitLocal(
      type: CatalogFormType.rainfall,
      stationId: 'station-a',
      values: const {},
    );

    expect(result.phase, CatalogSubmissionPhase.failed);
    expect(result.claimsServerPersistence, isFalse);
    expect(result.validationErrors, isNotEmpty);
  });

  test(
    'valid rainfall values await API contract and keep station-scoped draft',
    () async {
      final fields = repo.fieldsFor(CatalogFormType.rainfall);
      final values = <String, Object?>{};
      for (final field in fields) {
        if (field.kind == MetraFieldKind.boolean) {
          values[field.id] = true;
        } else if (field.id == 'observationDate') {
          values[field.id] = '2026-11-17';
        } else if (field.id == 'rainAmount') {
          values[field.id] = '001.0';
        } else if (field.id == 'snowDepth') {
          values[field.id] = '001';
        } else {
          values[field.id] = '1';
        }
      }

      final result = await repo.submitLocal(
        type: CatalogFormType.rainfall,
        stationId: 'station-a',
        values: values,
      );

      expect(result.phase, CatalogSubmissionPhase.awaitingApiContract);
      expect(result.claimsServerPersistence, isFalse);
      expect(result.messageAr, contains('عقد API'));
      expect(drafts.get('station-a', 'rainfall'), isNotNull);
      expect(drafts.get('station-b', 'rainfall'), isNull);
    },
  );

  test('empty station id is rejected', () async {
    final result = await repo.submitLocal(
      type: CatalogFormType.soil,
      stationId: '  ',
      values: const {},
    );
    expect(result.phase, CatalogSubmissionPhase.failed);
    expect(result.messageAr, contains('المحطة'));
  });

  test('all seven catalogue types expose non-empty field lists', () {
    for (final type in CatalogFormType.values) {
      expect(repo.fieldsFor(type), isNotEmpty, reason: type.code);
    }
  });



  test('hourly, daily, and rainfall catalogues preserve legacy field IDs', () {
    final hourlyObservation = ObservationFieldCatalogs.hourly.map((field) => field.id).toSet();
    final daily = ObservationFieldCatalogs.daily.map((field) => field.id).toSet();
    final rainfall = ObservationFieldCatalogs.rainfall.map((field) => field.id).toSet();

    expect(hourlyObservation, containsAll([
      'currentDate', 'currentTime', 'utcTime',
      'dryTemp', 'wetTemp', 'stationPressure', 'seaLevelPressure',
      'pressureSlope', 'pressureShape', 'relativeHumidity',
      'vaporPressure', 'dewPoint', 'vaporPressureDiff',
      'windDirection', 'windSpeed', 'avgWindDirection', 'avgWindSpeed',
      'visibility', 'currentWeather', 'pastWeather', 'precipitationAmount',
      'totalCloudCover', 'cloud1Amount', 'cloud1Type', 'cloud1Height',
      'cloud2Amount', 'cloud2Type', 'cloud2Height',
      'cloud3Amount', 'cloud3Type', 'cloud3Height',
      'cloud4Amount', 'cover12', 'cover123',
      'observerNotes', 'responsibilityAgreement',
    ]));
    expect(hourlyObservation.length, 36);
    expect(daily, containsAll([
      'currentDate', 'report24h', 'report06UTC', 'report18UTC',
      'minTemp', 'maxTemp', 'precipitation', 'snowThickness',
      'precipitationTrace', 'thunderstorm', 'hail', 'snow', 'rain',
      'frost', 'fog', 'mist', 'dustStorm', 'blowingDust', 'haze',
      'stormyWind', 'evaporation', 'sunshineDuration', 'sunshinePercentage',
      'maxGustSpeed', 'maxGustDirection', 'maxGustTime',
      'maxHumidity', 'maxHumidityTime', 'minHumidity', 'minHumidityTime',
      'observerNotes', 'responsibilityAgreement',
    ]));
    expect(daily.length, 32);
    expect(rainfall, containsAll([
      'currentDate', 'localTime', 'utcTime', 'rainAmount',
      'snowDepth', 'observationDate', 'responsibilityAgreement',
    ]));
    expect(rainfall.length, 7);
  });

  test('IT fault catalogue preserves the original conditional legacy fields', () {
    final ids = ObservationFieldCatalogs.faultit.map((field) => field.id).toSet();
    expect(ids, containsAll([
      'fieldName', 'suggestedName',
      'currentValue', 'expectedValue',
      'currentUnit', 'correctUnit',
      'currentMask', 'suggestedMask',
      'fieldConditions', 'conditionIssue',
      'extraFieldName', 'whyExtra',
      'missingFieldName', 'fieldImportance',
      'extraDetails',
    ]));
    expect(ids, isNot(contains('correctFieldName')));
    expect(ids, isNot(contains('minValue')));
    expect(ids, isNot(contains('maxValue')));
    expect(ids, isNot(contains('inputMask')));
    expect(ids, isNot(contains('missingConditions')));
    expect(ids, isNot(contains('extraFieldDetails')));
    expect(ids, isNot(contains('missingFieldDetails')));
    expect(ids, isNot(contains('otherProblemDetails')));
    final affectedField = ObservationFieldCatalogs.faultit
        .singleWhere((field) => field.id == 'problemField');
    expect(
      affectedField.choiceLabels['الرطوبة النسبية %'],
      contains('105'),
    );
    expect(
      affectedField.choiceLabels['درجة حرارة التربة على عمق 50سم'],
      contains('75'),
    );
  });

  test('IT fault validates details for the selected problem category', () async {
    final result = await repo.submitLocal(
      type: CatalogFormType.faultIt,
      stationId: 'station-a',
      values: const {
        'reporterName': 'مستخدم الاختبار',
        'reporterPosition': 'راصد',
        'reporterPhone': '0912345678',
        'bulletinType': 'يومي مناخي',
        'problemField': 'القيمة الصغرى في النهايات',
        'problemType': 'قيمة الحقل',
        'problemDescription': 'القيمة المسجلة غير صحيحة',
        'problemUrgency': 'عالية',
        'currentValue': '10',
      },
    );
    expect(result.phase, CatalogSubmissionPhase.failed);
    expect(result.validationErrors.containsKey('expectedValue'), isTrue);
  });

  test('IT fault requires both original values in every conditional detail pair', () async {
    const base = {
      'reporterName': 'مستخدم الاختبار',
      'reporterPosition': 'راصد',
      'reporterPhone': '0912345678',
      'bulletinType': 'يومي مناخي',
      'problemField': 'القيمة الصغرى في النهايات',
      'problemDescription': 'يوجد اختلاف في تفاصيل الحقل المحدد',
      'problemUrgency': 'متوسطة',
    };
    const branches = <String, Map<String, String>>{
      'اسم الحقل': {'fieldName': 'الاسم الحالي', 'suggestedName': 'الاسم المقترح'},
      'قيمة الحقل': {'currentValue': '10', 'expectedValue': '12'},
      'الوحدة المستخدمة': {'currentUnit': 'متر', 'correctUnit': 'مليمتر'},
      'قناع الإدخال': {'currentMask': 'dd', 'suggestedMask': 'dd.d'},
      'الشروط الخاصة بالحقل': {
        'fieldConditions': 'الشرط الحالي المطبق على الحقل',
        'conditionIssue': 'الشرط الحالي لا يغطي هذه الحالة',
      },
      'حقل زائد': {
        'extraFieldName': 'اسم الحقل الزائد',
        'whyExtra': 'هذا الحقل لا يستخدم في النشرة الحالية',
      },
      'حقل ناقص': {
        'missingFieldName': 'اسم الحقل المطلوب',
        'fieldImportance': 'هذا الحقل ضروري لاستكمال الرصد',
      },
    };
    for (final branch in branches.entries) {
      final result = await repo.submitLocal(
        type: CatalogFormType.faultIt,
        stationId: 'station-a',
        values: {...base, 'problemType': branch.key, ...branch.value},
      );
      expect(
        result.phase,
        CatalogSubmissionPhase.awaitingApiContract,
        reason: branch.key,
      );
      expect(result.claimsServerPersistence, isFalse, reason: branch.key);
    }
  });

  test('IT fault accepts the legacy other-problem branch with optional details', () async {
    final result = await repo.submitLocal(
      type: CatalogFormType.faultIt,
      stationId: 'station-a',
      values: const {
        'reporterName': 'مستخدم الاختبار',
        'reporterPosition': 'راصد',
        'reporterPhone': '0912345678',
        'bulletinType': 'يومي مناخي',
        'problemField': 'القيمة الصغرى في النهايات',
        'problemType': 'مشكلة أخرى',
        'problemDescription': 'توجد مشكلة أخرى في هذا الحقل',
        'problemUrgency': 'منخفضة',
      },
    );
    expect(result.phase, CatalogSubmissionPhase.awaitingApiContract);
    expect(result.validationErrors, isEmpty);
    expect(result.values.containsKey('extraDetails'), isFalse);
    expect(result.claimsServerPersistence, isFalse);
  });

  test('IT fault fails closed for hourly climate bulletin with no legacy field list', () async {
    final result = await repo.submitLocal(
      type: CatalogFormType.faultIt,
      stationId: 'station-a',
      values: const {
        'reporterName': 'مستخدم الاختبار',
        'reporterPosition': 'راصد',
        'reporterPhone': '0912345678',
        'bulletinType': 'ساعي مناخي',
        'problemType': 'مشكلة أخرى',
        'problemDescription': 'توجد مشكلة في حقول النشرة',
        'problemUrgency': 'متوسطة',
        'extraDetails': 'لا تتوفر قائمة حقول مرجعية لهذا النوع في المصدر القديم',
      },
    );
    expect(result.phase, CatalogSubmissionPhase.failed);
    expect(result.validationErrors.containsKey('problemField'), isTrue);
    expect(result.claimsServerPersistence, isFalse);
  });

  test('IT fault enforces legacy minimum lengths and phone format', () async {
    final result = await repo.submitLocal(
      type: CatalogFormType.faultIt,
      stationId: 'station-a',
      values: const {
        'reporterName': 'أ',
        'reporterPosition': 'راصد',
        'reporterPhone': '12345',
        'bulletinType': 'يومي مناخي',
        'problemType': 'اسم الحقل',
        'problemDescription': 'قصير',
        'problemUrgency': 'متوسطة',
        'fieldName': 'اسم حالي',
        'suggestedName': 'اسم مقترح',
      },
    );
    expect(result.phase, CatalogSubmissionPhase.failed);
    expect(result.validationErrors.containsKey('reporterName'), isTrue);
    expect(result.validationErrors.containsKey('reporterPhone'), isTrue);
    expect(result.validationErrors.containsKey('problemDescription'), isTrue);
  });

  test('IT fault rejects a field that is not in the selected bulletin', () async {
    final result = await repo.submitLocal(
      type: CatalogFormType.faultIt,
      stationId: 'station-a',
      values: const {
        'reporterName': 'مستخدم الاختبار',
        'reporterPosition': 'راصد',
        'reporterPhone': '0912345678',
        'bulletinType': 'يومي مناخي',
        'problemField': 'الرطوبة النسبية %',
        'problemType': 'اسم الحقل',
        'problemDescription': 'اسم الحقل في النشرة غير صحيح',
        'problemUrgency': 'متوسطة',
        'fieldName': 'الرطوبة النسبية',
        'suggestedName': 'الرطوبة',
      },
    );
    expect(result.phase, CatalogSubmissionPhase.failed);
    expect(result.validationErrors.containsKey('problemField'), isTrue);
    expect(result.claimsServerPersistence, isFalse);
  });

  test('rainfall accepts legacy # marker without coercing it to zero', () async {
    final result = await repo.submitLocal(
      type: CatalogFormType.rainfall,
      stationId: 'station-a',
      values: const {
        'observationDate': '2026-11-17',
        'responsibilityAgreement': true,
        'rainAmount': '#',
        'snowDepth': '000',
      },
    );
    expect(result.phase, CatalogSubmissionPhase.awaitingApiContract);
    expect(result.values['rainAmount'], '#');
  });

  test('rainfall rejects non-numeric rainAmount after decimal kind', () async {
    final result = await repo.submitLocal(
      type: CatalogFormType.rainfall,
      stationId: 'station-a',
      values: {
        'observationDate': '2026-11-17',
        'responsibilityAgreement': true,
        'rainAmount': 'abc',
      },
    );
    expect(result.phase, CatalogSubmissionPhase.failed);
    expect(result.validationErrors.containsKey('rainAmount'), isTrue);
    expect(result.claimsServerPersistence, isFalse);
  });

  test('soil accepts finite depth decimals and awaits API contract', () async {
    final result = await repo.submitLocal(
      type: CatalogFormType.soil,
      stationId: 'station-a',
      values: {
        'utcTime': '06',
        'responsibilityConfirmed': true,
        'soilTemp5cm': '18.5',
        'soilTemp10cm': '17',
        'soilTemp20cm': '#',
        'soilTemp50cm': '16.2',
      },
    );
    expect(result.phase, CatalogSubmissionPhase.awaitingApiContract);
    expect(result.claimsServerPersistence, isFalse);
    expect(drafts.get('station-a', 'soil'), isNotNull);
  });

  test('agricultural empty values fail required fields', () async {
    final result = await repo.submitLocal(
      type: CatalogFormType.agricultural,
      stationId: 'station-a',
      values: const {},
    );
    expect(result.phase, CatalogSubmissionPhase.failed);
    expect(result.claimsServerPersistence, isFalse);
    expect(result.validationErrors, isNotEmpty);
  });


  test('hidden equipment fields do not invalidate the selected report mode', () async {
    final result = await repo.submitLocal(
      type: CatalogFormType.faultEquipment,
      stationId: 'station-a',
      values: const {
        'reportMode': 'بلاغ عطل قياس يدوي',
        'manualMeasurementType': 'مقياس الحرارة',
        'manualMeasurementProblem': 'عدم دقة',
        'manualMeasurementDescription': 'توجد قراءة غير دقيقة في القياس اليدوي',
        'manualMeasurementDate': '2026-12-08T10:00',
        'manualMeasurementSeverity': 'متوسطة',
        // Stale values from the hidden automatic-device branch must be ignored.
        'stationType': 'not-a-station-type',
        'measurementType': 'not-a-device-for-this-station',
        'failureSeverity': 'not-a-severity',
      },
    );

    expect(result.phase, CatalogSubmissionPhase.awaitingApiContract);
    expect(result.validationErrors, isEmpty);
    expect(result.claimsServerPersistence, isFalse);
  });

  test('hidden and unknown caller values are excluded from result and draft', () async {
    const visible = {
      'reportMode': 'بلاغ عطل قياس يدوي',
      'manualMeasurementType': 'مقياس الحرارة',
      'manualMeasurementProblem': 'عدم دقة',
      'manualMeasurementDescription': 'توجد قراءة غير دقيقة في القياس اليدوي',
      'manualMeasurementDate': '2026-12-08T10:00',
      'manualMeasurementSeverity': 'متوسطة',
    };
    final result = await repo.submitLocal(
      type: CatalogFormType.faultEquipment,
      stationId: 'station-a',
      values: {
        ...visible,
        'stationType': 'automatic',
        'measurementType': 'temperature_sensor',
        'failureDescription': 'قيمة قديمة من فرع مخفي',
        'unknownInjectedKey': 'must-not-persist',
      },
    );

    expect(result.phase, CatalogSubmissionPhase.awaitingApiContract);
    expect(result.values.keys, unorderedEquals(visible.keys));
    final saved = drafts.get('station-a', CatalogFormType.faultEquipment.code)!;
    expect(saved.values.keys, unorderedEquals(visible.keys));
    expect(saved.values, isNot(contains('unknownInjectedKey')));
    expect(saved.values, isNot(contains('failureDescription')));
  });

  test('fault form required fields follow selected device or report mode',
      () {
    final equipment = repo.fieldsFor(CatalogFormType.faultEquipment);
    final telecom = repo.fieldsFor(CatalogFormType.faultTelecom);
    bool required(List<MetraObservationField> fields, String id) =>
        fields.singleWhere((field) => field.id == id).required;

    expect(required(equipment, 'reportMode'), isTrue);
    expect(required(equipment, 'stationType'), isFalse);
    expect(required(equipment, 'measurementType'), isFalse);
    expect(required(equipment, 'manualMeasurementDescription'), isFalse);
    expect(required(telecom, 'deviceCategory'), isTrue);
    expect(required(telecom, 'problemType'), isTrue);
    expect(required(telecom, 'description'), isTrue);
    expect(required(telecom, 'phoneBrand'), isFalse);
    expect(required(telecom, 'towerHeight'), isFalse);
  });

  test('fault equipment rejects unknown choice values', () async {
    final fields = repo.fieldsFor(CatalogFormType.faultEquipment);
    final values = <String, Object?>{};
    for (final field in fields) {
      if (field.kind == MetraFieldKind.boolean) {
        values[field.id] = true;
      } else if (field.kind == MetraFieldKind.choice &&
          field.choices.isNotEmpty) {
        values[field.id] = '__invalid_choice__';
      } else if (field.required) {
        values[field.id] = 'x';
      }
    }
    final result = await repo.submitLocal(
      type: CatalogFormType.faultEquipment,
      stationId: 'station-a',
      values: values,
    );
    expect(result.phase, CatalogSubmissionPhase.failed);
    expect(result.claimsServerPersistence, isFalse);
  });

  test(
    'fault telecom accepts filled required fields and awaits contract',
    () async {
      final fields = repo.fieldsFor(CatalogFormType.faultTelecom);
      final values = <String, Object?>{};
      for (final field in fields) {
        if (field.kind == MetraFieldKind.boolean) {
          values[field.id] = true;
        } else if (field.kind == MetraFieldKind.choice &&
            field.choices.isNotEmpty) {
          values[field.id] = field.choices.first;
        } else if (field.required) {
          values[field.id] = switch (field.kind) {
            MetraFieldKind.integer => '1',
            MetraFieldKind.decimal => '1.5',
            _ => 'note',
          };
        }
      }
      values['phoneType'] = 'هاتف أرضي';
      values['phoneBrand'] = 'Cisco';
      final result = await repo.submitLocal(
        type: CatalogFormType.faultTelecom,
        stationId: 'station-a',
        values: values,
      );
      expect(result.phase, CatalogSubmissionPhase.awaitingApiContract);
      expect(result.claimsServerPersistence, isFalse);
      expect(
        drafts.get('station-a', CatalogFormType.faultTelecom.code),
        isNotNull,
      );
    },
  );


  test('equipment fault restores the legacy description and 30-day date window', () async {
    final base = <String, Object?>{
      'reportMode': 'بلاغ عطل جهاز',
      'stationType': 'automatic',
      'measurementType': 'temperature_sensor',
      'failureDescription': 'وصف تفصيلي صالح للعطل',
      'failureDate': DateTime.now().subtract(const Duration(days: 31)).toIso8601String(),
      'failureSeverity': 'متوسط',
    };
    final tooOld = await repo.submitLocal(
      type: CatalogFormType.faultEquipment,
      stationId: 'station-a',
      values: base,
    );
    expect(tooOld.phase, CatalogSubmissionPhase.failed);
    expect(tooOld.validationErrors.containsKey('failureDate'), isTrue);

    final tooFarAhead = await repo.submitLocal(
      type: CatalogFormType.faultEquipment,
      stationId: 'station-a',
      values: {
        ...base,
        'failureDate': DateTime.now().add(const Duration(hours: 25)).toIso8601String(),
      },
    );
    expect(tooFarAhead.phase, CatalogSubmissionPhase.failed);
    expect(tooFarAhead.validationErrors.containsKey('failureDate'), isTrue);

    final shortDescription = await repo.submitLocal(
      type: CatalogFormType.faultEquipment,
      stationId: 'station-a',
      values: {
        ...base,
        'failureDescription': 'قصير',
        'failureDate': DateTime.now().subtract(const Duration(days: 1)).toIso8601String(),
      },
    );
    expect(shortDescription.phase, CatalogSubmissionPhase.failed);
    expect(shortDescription.validationErrors.containsKey('failureDescription'), isTrue);
  });

  test('manual equipment fault requires a meaningful description', () async {
    final result = await repo.submitLocal(
      type: CatalogFormType.faultEquipment,
      stationId: 'station-a',
      values: {
        'reportMode': 'بلاغ عطل قياس يدوي',
        'manualMeasurementType': 'مقياس الحرارة',
        'manualMeasurementProblem': 'عدم دقة',
        'manualMeasurementDescription': 'قصير',
        'manualMeasurementDate': DateTime.now().toIso8601String(),
        'manualMeasurementSeverity': 'متوسطة',
      },
    );
    expect(result.phase, CatalogSubmissionPhase.failed);
    expect(result.validationErrors.containsKey('manualMeasurementDescription'), isTrue);
  });

  test('equipment fault requires only fields for the selected report mode',
      () async {
    final result = await repo.submitLocal(
      type: CatalogFormType.faultEquipment,
      stationId: 'station-a',
      values: {
        'reportMode': 'بلاغ عطل جهاز',
        'stationType': 'automatic',
        'measurementType': 'temperature_sensor',
        'failureDescription': 'انقطاع القراءة',
        'failureDate': '2026-12-08T02:00',
        'failureSeverity': 'متوسط',
      },
    );

    expect(result.phase, CatalogSubmissionPhase.awaitingApiContract);
    expect(result.claimsServerPersistence, isFalse);
  });

  test('manual equipment fault branch does not require station device selection', () async {
    final result = await repo.submitLocal(
      type: CatalogFormType.faultEquipment,
      stationId: 'station-a',
      values: const {
        'reportMode': 'بلاغ عطل قياس يدوي',
        'manualMeasurementType': 'مقياس الحرارة',
        'manualMeasurementProblem': 'عدم دقة',
        'manualMeasurementDescription': 'القراءة غير مستقرة',
        'manualMeasurementDate': '2026-12-08T02:00',
        'manualMeasurementSeverity': 'متوسطة',
      },
    );
    expect(result.phase, CatalogSubmissionPhase.awaitingApiContract);
    expect(result.claimsServerPersistence, isFalse);
  });

  test('equipment measurement selection must match selected station type', () async {
    final result = await repo.submitLocal(
      type: CatalogFormType.faultEquipment,
      stationId: 'station-a',
      values: const {
        'reportMode': 'بلاغ عطل جهاز',
        'stationType': 'classic',
        'measurementType': 'temperature_sensor',
        'failureDescription': 'تعطل جهاز القياس',
        'failureDate': '2026-12-08T02:00',
        'failureSeverity': 'متوسط',
      },
    );
    expect(result.phase, CatalogSubmissionPhase.failed);
    expect(result.validationErrors.containsKey('measurementType'), isTrue);
  });

  test('telecom fault catalogue preserves every original named input', () {
    final ids = ObservationFieldCatalogs.faulttelecom
        .map((field) => field.id).toSet();
    expect(ids, containsAll([
      'phoneType', 'phoneBrand', 'problemType', 'description', 'urgent',
      'towerType', 'towerHeight', 'satelliteType', 'satelliteBrand',
      'faxType', 'faxBrand', 'computerType', 'computerBrand',
      'laptopType', 'laptopBrand', 'printerType', 'printerBrand',
      'networkType', 'networkBrand', 'wifiType', 'wifiBrand',
    ]));
    expect(ids, contains('deviceCategory'));
  });

  test('telecom fault requires the selected device category fields only',
      () async {
    final result = await repo.submitLocal(
      type: CatalogFormType.faultTelecom,
      stationId: 'station-a',
      values: {
        'deviceCategory': 'برج اتصالات',
        'problemType': 'تلف ميكانيكي',
        'description': 'تضرر هيكل البرج',
        'towerType': 'برج اتصالات',
        'towerHeight': '25',
      },
    );

    expect(result.phase, CatalogSubmissionPhase.awaitingApiContract);
    expect(result.claimsServerPersistence, isFalse);
  });

  test('telecom fault rejects missing selected device details', () async {
    final result = await repo.submitLocal(
      type: CatalogFormType.faultTelecom,
      stationId: 'station-a',
      values: {
        'deviceCategory': 'فاكس',
        'problemType': 'لا يستقبل',
        'description': 'لا يستقبل المستندات',
      },
    );

    expect(result.phase, CatalogSubmissionPhase.failed);
    expect(result.validationErrors.containsKey('faxType'), isTrue);
    expect(result.validationErrors.containsKey('faxBrand'), isTrue);
  });

  test('agricultural catalogue uses the legacy field IDs', () {
    final ids = repo.fieldsFor(CatalogFormType.agricultural)
        .map((field) => field.id).toSet();
    expect(ids, containsAll([
      'reportDate', 'avgAirTemp', 'maxAirTemp', 'minAirTemp', 'minTemp2m',
      'maxSoilSurfaceTemp', 'minSoilSurfaceTemp', 'avgHumidity', 'minHumidity',
      'avgEsE', 'minEsE', 'sunshineHours', 'totalCloudCover', 'lowCloudCover',
      'precipitation', 'maxWindSpeed', 'classAEvaporation', 'avgWindSpeed2m',
      'avgSoilTemp5cm', 'avgSoilTemp10cm', 'avgSoilTemp20cm', 'avgSoilTemp50cm',
      'fieldSoilTemp5cm', 'fieldSoilTemp10cm', 'logEvaporation', 'dew', 'fog',
      'hail', 'sandstorm', 'observerNotes', 'responsibilityAgreement',
    ]));
    expect(ids.length, 31);
  });

  test('hourly climate catalogue matches the legacy field IDs', () {
    final ids = repo.fieldsFor(CatalogFormType.hourlyClimate)
        .map((field) => field.id).toSet();
    expect(ids, containsAll([
      'utcTime', 'dryTemp', 'wetTemp', 'relativeHumidity', 'vaporPressure',
      'dewPoint', 'windDirection', 'windSpeed', 'avgWindDirection',
      'avgWindSpeed', 'totalCloudCover', 'observerNotes',
      'responsibilityAgreement',
    ]));
    expect(ids.length, 13);
  });
  test('soil catalogue matches legacy controls and preserves missing marker', () async {
    final fields = repo.fieldsFor(CatalogFormType.soil);
    final ids = fields.map((field) => field.id).toSet();
    expect(ids, containsAll([
      'utcTime', 'soilTemp5cm', 'soilTemp10cm', 'soilTemp20cm',
      'soilTemp50cm', 'observerNotes', 'responsibilityConfirmed',
    ]));
    expect(ids.length, 7);
    for (final id in ['soilTemp5cm', 'soilTemp10cm', 'soilTemp20cm', 'soilTemp50cm']) {
      final field = fields.singleWhere((field) => field.id == id);
      expect(field.specialValues, contains('#'));
      expect(field.required, isTrue);
    }
    final result = await repo.submitLocal(
      type: CatalogFormType.soil,
      stationId: 'station-a',
      values: const {
        'utcTime': '12',
        'soilTemp5cm': '#',
        'soilTemp10cm': '-2.5',
        'soilTemp20cm': '0',
        'soilTemp50cm': '50',
        'responsibilityConfirmed': true,
      },
    );
    expect(result.phase, CatalogSubmissionPhase.awaitingApiContract);
    expect(result.values['soilTemp5cm'], '#');
  });

  test('soil rejects invalid UTC and out-of-range temperatures', () async {
    final result = await repo.submitLocal(
      type: CatalogFormType.soil,
      stationId: 'station-a',
      values: const {
        'utcTime': '03',
        'soilTemp5cm': '50.1',
        'soilTemp10cm': '0',
        'soilTemp20cm': '#',
        'soilTemp50cm': '-20',
        'responsibilityConfirmed': true,
      },
    );
    expect(result.phase, CatalogSubmissionPhase.failed);
    expect(result.validationErrors.containsKey('utcTime'), isTrue);
    expect(result.validationErrors.containsKey('soilTemp5cm'), isTrue);
  });

}
