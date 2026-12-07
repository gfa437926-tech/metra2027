import '../widgets/metra_observation_form.dart';
import 'observation_field_catalogs_local.dart';

/// Flutter definitions mapped to the approved 174-row catalogue in PR #53.
/// Server-aligned bounds for daily/hourly match DailyObservationValidator
/// and HourlyObservationValidator.
class ObservationFieldCatalogs {
  const ObservationFieldCatalogs._();

  static const List<MetraObservationField> hourly = [
    MetraObservationField(catalogId: 'FLD-HOURLY-001', id: 'currentDate', label: 'التاريخ (ميلادي)'),
    MetraObservationField(catalogId: 'FLD-HOURLY-002', id: 'currentTime', label: 'الوقت الحالي', unit: 'ساعة'),
    MetraObservationField(
      catalogId: 'FLD-HOURLY-003', id: 'utcTime', label: 'التوقيت العالمي UTC',
      kind: MetraFieldKind.choice, required: true,
      choices: ['00','01','02','03','04','05','06','07','08','09','10','11','12','13','14','15','16','17','18','19','20','21','22','23'],
    ),
    MetraObservationField(catalogId: 'FLD-HOURLY-004', id: 'dryTemp', label: 'درجة الحرارة الجافة', kind: MetraFieldKind.decimal, required: true, unit: '°C', minimum: -20, maximum: 50),
    MetraObservationField(catalogId: 'FLD-HOURLY-005', id: 'wetTemp', label: 'درجة الحرارة الرطبة', kind: MetraFieldKind.decimal, required: true, unit: '°C', minimum: -20, maximum: 50),
    MetraObservationField(catalogId: 'FLD-HOURLY-006', id: 'stationPressure', label: 'ضغط المحطة', kind: MetraFieldKind.decimal, required: true, unit: 'mbar', minimum: 850, maximum: 1050),
    MetraObservationField(catalogId: 'FLD-HOURLY-007', id: 'seaLevelPressure', label: 'ضغط سطح البحر', kind: MetraFieldKind.decimal, required: true, unit: 'mbar', minimum: 0, maximum: 1050),
    MetraObservationField(catalogId: 'FLD-HOURLY-008', id: 'pressureSlope', label: 'ميل الضغط', kind: MetraFieldKind.decimal, unit: 'mbar', minimum: 0, maximum: 99),
    MetraObservationField(catalogId: 'FLD-HOURLY-009', id: 'pressureShape', label: 'شكل الضغط', kind: MetraFieldKind.choice, choices: ['0','1','2','3','4','5','6','7','8']),
    MetraObservationField(catalogId: 'FLD-HOURLY-010', id: 'relativeHumidity', label: 'الرطوبة النسبية', kind: MetraFieldKind.integer, required: true, unit: '%', minimum: 1, maximum: 100),
    MetraObservationField(catalogId: 'FLD-HOURLY-011', id: 'vaporPressure', label: 'ضغط بخار الماء', kind: MetraFieldKind.decimal, unit: 'mbar', minimum: 0, maximum: 99),
    MetraObservationField(catalogId: 'FLD-HOURLY-012', id: 'dewPoint', label: 'درجة الندى', kind: MetraFieldKind.decimal, required: true, unit: '°C', minimum: -20, maximum: 50),
    MetraObservationField(catalogId: 'FLD-HOURLY-013', id: 'vaporPressureDiff', label: 'فرق ضغط بخار'),
    MetraObservationField(catalogId: 'FLD-HOURLY-014', id: 'windDirection', label: 'اتجاه الرياح', kind: MetraFieldKind.integer, required: true, unit: 'رمز/درجات', minimum: 0, maximum: 36),
    MetraObservationField(catalogId: 'FLD-HOURLY-015', id: 'windSpeed', label: 'سرعة الرياح', kind: MetraFieldKind.integer, required: true, unit: 'm/s', minimum: 0, maximum: 99),
    MetraObservationField(catalogId: 'FLD-HOURLY-016', id: 'avgWindDirection', label: 'متوسط الاتجاه'),
    MetraObservationField(catalogId: 'FLD-HOURLY-017', id: 'avgWindSpeed', label: 'متوسط السرعة', kind: MetraFieldKind.integer, unit: 'm/s', minimum: 0, maximum: 99),
    MetraObservationField(catalogId: 'FLD-HOURLY-018', id: 'visibility', label: 'الرؤية', kind: MetraFieldKind.integer, required: true, unit: 'مئات الأمتار', minimum: 0, maximum: 200),
    MetraObservationField(catalogId: 'FLD-HOURLY-019', id: 'currentWeather', label: 'الطقس الحاضر', kind: MetraFieldKind.integer, minimum: 0, maximum: 99),
    MetraObservationField(catalogId: 'FLD-HOURLY-020', id: 'pastWeather', label: 'الطقس الغابر', kind: MetraFieldKind.integer, minimum: 0, maximum: 9),
    MetraObservationField(catalogId: 'FLD-HOURLY-021', id: 'precipitationAmount', label: 'كمية الهطول', unit: 'mm'),
    MetraObservationField(catalogId: 'FLD-HOURLY-022', id: 'totalCloudCover', label: 'التغطية الكلية', kind: MetraFieldKind.choice, required: true, choices: ['0','1','2','3','4','5','6','7','8']),
    MetraObservationField(catalogId: 'FLD-HOURLY-023', id: 'cloud1Amount', label: 'كمية السحب 1'),
    MetraObservationField(catalogId: 'FLD-HOURLY-024', id: 'cloud1Type', label: 'نوع السحب 1'),
    MetraObservationField(catalogId: 'FLD-HOURLY-025', id: 'cloud1Height', label: 'ارتفاع السحب 1'),
    MetraObservationField(catalogId: 'FLD-HOURLY-026', id: 'cloud2Amount', label: 'كمية السحب 2'),
    MetraObservationField(catalogId: 'FLD-HOURLY-027', id: 'cloud2Type', label: 'نوع السحب 2'),
    MetraObservationField(catalogId: 'FLD-HOURLY-028', id: 'cloud2Height', label: 'ارتفاع السحب 2'),
    MetraObservationField(catalogId: 'FLD-HOURLY-029', id: 'cloud3Amount', label: 'كمية السحب 3'),
    MetraObservationField(catalogId: 'FLD-HOURLY-030', id: 'cloud3Type', label: 'نوع السحب 3'),
    MetraObservationField(catalogId: 'FLD-HOURLY-031', id: 'cloud3Height', label: 'ارتفاع السحب 3'),
    MetraObservationField(catalogId: 'FLD-HOURLY-032', id: 'cloud4Amount', label: 'كمية السحب 4'),
    MetraObservationField(catalogId: 'FLD-HOURLY-033', id: 'cover12', label: 'مجموع السحب 1+2', kind: MetraFieldKind.choice, required: true, choices: ['0','1','2','3','4','5','6','7','8']),
    MetraObservationField(catalogId: 'FLD-HOURLY-034', id: 'cover123', label: 'مجموع السحب 1+2+3', kind: MetraFieldKind.choice, required: true, choices: ['0','1','2','3','4','5','6','7','8']),
    MetraObservationField(catalogId: 'FLD-HOURLY-035', id: 'observerNotes', label: 'ملاحظات الراصد', kind: MetraFieldKind.multiline),
    MetraObservationField(catalogId: 'FLD-HOURLY-036', id: 'responsibilityAgreement', label: 'أقر بصحة بيانات الرصد', kind: MetraFieldKind.boolean, required: true),
  ];

  static const List<MetraObservationField> daily = [
    MetraObservationField(catalogId: 'FLD-DAILY-001', id: 'currentDate', label: 'التاريخ', kind: MetraFieldKind.date, required: true),
    MetraObservationField(catalogId: 'FLD-DAILY-002', id: 'report24h', label: 'نوع التقرير 24 ساعة', kind: MetraFieldKind.choice),
    MetraObservationField(catalogId: 'FLD-DAILY-003', id: 'report06UTC', label: 'تقرير 06 UTC', kind: MetraFieldKind.choice),
    MetraObservationField(catalogId: 'FLD-DAILY-004', id: 'report18UTC', label: 'تقرير 18 UTC', kind: MetraFieldKind.choice),
    MetraObservationField(catalogId: 'FLD-DAILY-005', id: 'minTemp', label: 'درجة الحرارة الصغرى', kind: MetraFieldKind.decimal, required: true, unit: '°C', minimum: -20, maximum: 50),
    MetraObservationField(catalogId: 'FLD-DAILY-006', id: 'maxTemp', label: 'درجة الحرارة العظمى', kind: MetraFieldKind.decimal, required: true, unit: '°C', minimum: -20, maximum: 50),
    MetraObservationField(catalogId: 'FLD-DAILY-007', id: 'precipitation', label: 'كمية الهطول', kind: MetraFieldKind.decimal, required: true, unit: 'mm', minimum: 0, maximum: 999.9),
    MetraObservationField(catalogId: 'FLD-DAILY-008', id: 'snowThickness', label: 'سماكة الثلج', kind: MetraFieldKind.integer, required: true, unit: 'cm', minimum: 0, maximum: 999),
    MetraObservationField(catalogId: 'FLD-DAILY-009', id: 'precipitationTrace', label: 'أثر الهطول'),
    MetraObservationField(catalogId: 'FLD-DAILY-010', id: 'thunderstorm', label: 'رعد', kind: MetraFieldKind.boolean),
    MetraObservationField(catalogId: 'FLD-DAILY-011', id: 'hail', label: 'برد', kind: MetraFieldKind.boolean),
    MetraObservationField(catalogId: 'FLD-DAILY-012', id: 'snow', label: 'ثلج', kind: MetraFieldKind.boolean),
    MetraObservationField(catalogId: 'FLD-DAILY-013', id: 'rain', label: 'مطر', kind: MetraFieldKind.boolean),
    MetraObservationField(catalogId: 'FLD-DAILY-014', id: 'frost', label: 'صقيع', kind: MetraFieldKind.boolean),
    MetraObservationField(catalogId: 'FLD-DAILY-015', id: 'fog', label: 'ضباب', kind: MetraFieldKind.boolean),
    MetraObservationField(catalogId: 'FLD-DAILY-016', id: 'mist', label: 'شابورة', kind: MetraFieldKind.boolean),
    MetraObservationField(catalogId: 'FLD-DAILY-017', id: 'dustStorm', label: 'عاصفة غبار', kind: MetraFieldKind.boolean),
    MetraObservationField(catalogId: 'FLD-DAILY-018', id: 'blowingDust', label: 'غبار مثار', kind: MetraFieldKind.boolean),
    MetraObservationField(catalogId: 'FLD-DAILY-019', id: 'haze', label: 'ضباب دخاني', kind: MetraFieldKind.boolean),
    MetraObservationField(catalogId: 'FLD-DAILY-020', id: 'stormyWind', label: 'ريح عاصفة', kind: MetraFieldKind.boolean),
    MetraObservationField(catalogId: 'FLD-DAILY-021', id: 'evaporation', label: 'التبخر', kind: MetraFieldKind.decimal, required: true, unit: 'mm', minimum: 0, maximum: 99.9),
    MetraObservationField(catalogId: 'FLD-DAILY-022', id: 'sunshineDuration', label: 'مدة السطوع', kind: MetraFieldKind.decimal, required: true, unit: 'ساعة', minimum: 0, maximum: 24),
    MetraObservationField(catalogId: 'FLD-DAILY-023', id: 'sunshinePercentage', label: 'نسبة السطوع', kind: MetraFieldKind.integer, required: true, unit: '%', minimum: 0, maximum: 100),
    MetraObservationField(catalogId: 'FLD-DAILY-024', id: 'maxGustSpeed', label: 'أكبر نفحة', kind: MetraFieldKind.integer, required: true, unit: 'm/s', minimum: 0, maximum: 36),
    MetraObservationField(catalogId: 'FLD-DAILY-025', id: 'maxGustDirection', label: 'اتجاه النفحة', kind: MetraFieldKind.integer, required: true, unit: 'رمز/درجات', minimum: 0, maximum: 36),
    MetraObservationField(catalogId: 'FLD-DAILY-026', id: 'maxGustTime', label: 'وقت النفحة', kind: MetraFieldKind.decimal, required: true, unit: 'ساعة', minimum: 0, maximum: 23.9),
    MetraObservationField(catalogId: 'FLD-DAILY-027', id: 'maxHumidity', label: 'الرطوبة العظمى', kind: MetraFieldKind.integer, required: true, unit: '%', minimum: 0, maximum: 100),
    MetraObservationField(catalogId: 'FLD-DAILY-028', id: 'maxHumidityTime', label: 'وقت الرطوبة العظمى', kind: MetraFieldKind.decimal, required: true, unit: 'ساعة', minimum: 0, maximum: 23.9),
    MetraObservationField(catalogId: 'FLD-DAILY-029', id: 'minHumidity', label: 'الرطوبة الصغرى', kind: MetraFieldKind.integer, required: true, unit: '%', minimum: 0, maximum: 99),
    MetraObservationField(catalogId: 'FLD-DAILY-030', id: 'minHumidityTime', label: 'وقت الرطوبة الصغرى', kind: MetraFieldKind.decimal, required: true, unit: 'ساعة', minimum: 0, maximum: 23.9),
    MetraObservationField(catalogId: 'FLD-DAILY-031', id: 'observerNotes', label: 'ملاحظات', kind: MetraFieldKind.multiline),
    MetraObservationField(catalogId: 'FLD-DAILY-032', id: 'responsibilityAgreement', label: 'أقر بصحة بيانات الرصد', kind: MetraFieldKind.boolean, required: true),
  ];

  static const List<MetraObservationField> agricultural =
      ObservationFieldCatalogsLocal.agricultural;
  static const List<MetraObservationField> hourlyclimate =
      ObservationFieldCatalogsLocal.hourlyclimate;
  static const List<MetraObservationField> rainfall =
      ObservationFieldCatalogsLocal.rainfall;
  static const List<MetraObservationField> soil =
      ObservationFieldCatalogsLocal.soil;
  static const List<MetraObservationField> faultequipment =
      ObservationFieldCatalogsLocal.faultequipment;
  static const List<MetraObservationField> faulttelecom =
      ObservationFieldCatalogsLocal.faulttelecom;
  static const List<MetraObservationField> faultit =
      ObservationFieldCatalogsLocal.faultit;
}
