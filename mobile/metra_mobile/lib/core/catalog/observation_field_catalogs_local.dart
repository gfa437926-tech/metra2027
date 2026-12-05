import '../widgets/metra_observation_form.dart';

/// Local-only catalogues (no approved server submit contract yet).
class ObservationFieldCatalogsLocal {
  const ObservationFieldCatalogsLocal._();

  static const List<MetraObservationField> agricultural = [
    MetraObservationField(catalogId: 'FLD-AGRICULTURAL-001', id: 'currentDate', label: 'التاريخ', kind: MetraFieldKind.text),
    MetraObservationField(catalogId: 'FLD-AGRICULTURAL-002', id: 'stationName', label: 'المحطة', kind: MetraFieldKind.text),
    MetraObservationField(catalogId: 'FLD-AGRICULTURAL-003', id: 'avgTemp', label: 'معدل الحرارة', kind: MetraFieldKind.text, unit: '°C'),
    MetraObservationField(catalogId: 'FLD-AGRICULTURAL-004', id: 'maxTemp', label: 'عظمى', kind: MetraFieldKind.text, unit: '°C'),
    MetraObservationField(catalogId: 'FLD-AGRICULTURAL-005', id: 'minTemp', label: 'صغرى', kind: MetraFieldKind.text, unit: '°C'),
    MetraObservationField(catalogId: 'FLD-AGRICULTURAL-006', id: 'soilTemp', label: 'حرارة تربة', kind: MetraFieldKind.text, unit: '°C'),
    MetraObservationField(catalogId: 'FLD-AGRICULTURAL-007', id: 'dewPoint', label: 'ندى', kind: MetraFieldKind.text, unit: '°C'),
    MetraObservationField(catalogId: 'FLD-AGRICULTURAL-008', id: 'avgHumidity', label: 'رطوبة معدل', kind: MetraFieldKind.integer, unit: '%', minimum: 0, maximum: 100),
    MetraObservationField(catalogId: 'FLD-AGRICULTURAL-009', id: 'minHumidity', label: 'رطوبة صغرى', kind: MetraFieldKind.integer, unit: '%', minimum: 0, maximum: 100),
    MetraObservationField(catalogId: 'FLD-AGRICULTURAL-010', id: 'avgEsE', label: 'es-e معدل', kind: MetraFieldKind.text),
    MetraObservationField(catalogId: 'FLD-AGRICULTURAL-011', id: 'minEsE', label: 'es-e صغرى', kind: MetraFieldKind.text),
    MetraObservationField(catalogId: 'FLD-AGRICULTURAL-012', id: 'sunshineHours', label: 'سطوع', kind: MetraFieldKind.text, unit: 'hour'),
    MetraObservationField(catalogId: 'FLD-AGRICULTURAL-013', id: 'totalCloudCover', label: 'تغطية كلية', kind: MetraFieldKind.integer, minimum: 0, maximum: 8),
    MetraObservationField(catalogId: 'FLD-AGRICULTURAL-014', id: 'lowCloudCover', label: 'غيوم منخفضة', kind: MetraFieldKind.integer, minimum: 0, maximum: 8),
    MetraObservationField(catalogId: 'FLD-AGRICULTURAL-015', id: 'precipitation', label: 'هطول', kind: MetraFieldKind.decimal, unit: 'mm', minimum: 0, maximum: 999.9),
    MetraObservationField(catalogId: 'FLD-AGRICULTURAL-016', id: 'maxWindSpeed', label: 'سرعة رياح', kind: MetraFieldKind.integer, unit: 'm/s', minimum: 0, maximum: 36),
    MetraObservationField(catalogId: 'FLD-AGRICULTURAL-017', id: 'classAEvaporation', label: 'تبخر CLASS-A', kind: MetraFieldKind.text, unit: 'mm'),
    MetraObservationField(catalogId: 'FLD-AGRICULTURAL-018', id: 'avgWindSpeed2m', label: 'رياح 2م', kind: MetraFieldKind.text, unit: 'm/s'),
    MetraObservationField(catalogId: 'FLD-AGRICULTURAL-019', id: 'avgSoilTemp5cm', label: 'تربة 5سم', kind: MetraFieldKind.text, unit: '°C'),
    MetraObservationField(catalogId: 'FLD-AGRICULTURAL-020', id: 'avgSoilTemp10cm', label: 'تربة 10سم', kind: MetraFieldKind.text, unit: '°C'),
    MetraObservationField(catalogId: 'FLD-AGRICULTURAL-021', id: 'avgSoilTemp20cm', label: 'تربة 20سم', kind: MetraFieldKind.text, unit: '°C'),
    MetraObservationField(catalogId: 'FLD-AGRICULTURAL-022', id: 'avgSoilTemp50cm', label: 'تربة 50سم', kind: MetraFieldKind.text, unit: '°C'),
    MetraObservationField(catalogId: 'FLD-AGRICULTURAL-023', id: 'fieldSoilTemp5cm', label: 'تربة حقل 5سم', kind: MetraFieldKind.text, unit: '°C'),
    MetraObservationField(catalogId: 'FLD-AGRICULTURAL-024', id: 'fieldSoilTemp10cm', label: 'تربة حقل 10سم', kind: MetraFieldKind.text, unit: '°C'),
    MetraObservationField(catalogId: 'FLD-AGRICULTURAL-025', id: 'fieldSoilTemp20cm', label: 'تربة حقل 20سم', kind: MetraFieldKind.text, unit: '°C'),
    MetraObservationField(catalogId: 'FLD-AGRICULTURAL-026', id: 'leafWetness', label: 'بلل الأوراق', kind: MetraFieldKind.text),
    MetraObservationField(catalogId: 'FLD-AGRICULTURAL-027', id: 'cropStage', label: 'مرحلة المحصول', kind: MetraFieldKind.text),
    MetraObservationField(catalogId: 'FLD-AGRICULTURAL-028', id: 'pestNotes', label: 'آفات', kind: MetraFieldKind.multiline),
    MetraObservationField(catalogId: 'FLD-AGRICULTURAL-029', id: 'observerNotes', label: 'ملاحظات', kind: MetraFieldKind.multiline),
    MetraObservationField(catalogId: 'FLD-AGRICULTURAL-030', id: 'observationDate', label: 'تاريخ الرصد', kind: MetraFieldKind.date, required: true),
    MetraObservationField(catalogId: 'FLD-AGRICULTURAL-031', id: 'responsibilityAgreement', label: 'إقرار', kind: MetraFieldKind.boolean, required: true),
  ];

  static const List<MetraObservationField> hourlyclimate = [
    MetraObservationField(catalogId: 'FLD-HOURLY_CLIMATE-001', id: 'utcTime', label: 'UTC', kind: MetraFieldKind.choice, required: true, unit: 'hour', choices: ['00','03','06','09','12','15','18','21']),
    MetraObservationField(catalogId: 'FLD-HOURLY_CLIMATE-002', id: 'dryTemp', label: 'حرارة جافة', kind: MetraFieldKind.text, required: true, unit: '°C'),
    MetraObservationField(catalogId: 'FLD-HOURLY_CLIMATE-003', id: 'wetTemp', label: 'حرارة رطبة', kind: MetraFieldKind.text, required: true, unit: '°C'),
    MetraObservationField(catalogId: 'FLD-HOURLY_CLIMATE-004', id: 'stationPressure', label: 'ضغط محطة', kind: MetraFieldKind.text, required: true, unit: 'mbar'),
    MetraObservationField(catalogId: 'FLD-HOURLY_CLIMATE-005', id: 'seaLevelPressure', label: 'ضغط بحر', kind: MetraFieldKind.text, required: true, unit: 'mbar'),
    MetraObservationField(catalogId: 'FLD-HOURLY_CLIMATE-006', id: 'relativeHumidity', label: 'رطوبة', kind: MetraFieldKind.text, required: true, unit: '%'),
    MetraObservationField(catalogId: 'FLD-HOURLY_CLIMATE-007', id: 'dewPoint', label: 'ندى', kind: MetraFieldKind.text, required: true, unit: '°C'),
    MetraObservationField(catalogId: 'FLD-HOURLY_CLIMATE-008', id: 'windDirection', label: 'اتجاه', kind: MetraFieldKind.text, required: true),
    MetraObservationField(catalogId: 'FLD-HOURLY_CLIMATE-009', id: 'windSpeed', label: 'سرعة', kind: MetraFieldKind.text, required: true, unit: 'm/s'),
    MetraObservationField(catalogId: 'FLD-HOURLY_CLIMATE-010', id: 'visibility', label: 'رؤية', kind: MetraFieldKind.text, required: true),
    MetraObservationField(catalogId: 'FLD-HOURLY_CLIMATE-011', id: 'cloudCover', label: 'غطاء سحب', kind: MetraFieldKind.text),
    MetraObservationField(catalogId: 'FLD-HOURLY_CLIMATE-012', id: 'weatherCode', label: 'رمز طقس', kind: MetraFieldKind.text),
    MetraObservationField(catalogId: 'FLD-HOURLY_CLIMATE-013', id: 'observerNotes', label: 'ملاحظات', kind: MetraFieldKind.multiline),
    MetraObservationField(catalogId: 'FLD-HOURLY_CLIMATE-014', id: 'responsibilityAgreement', label: 'إقرار', kind: MetraFieldKind.boolean, required: true),
    MetraObservationField(catalogId: 'FLD-HOURLY_CLIMATE-015', id: 'observationDate', label: 'تاريخ', kind: MetraFieldKind.text),
  ];

  static const List<MetraObservationField> rainfall = [
    MetraObservationField(catalogId: 'FLD-RAINFALL-001', id: 'currentDate', label: 'تاريخ إرسال', kind: MetraFieldKind.text),
    MetraObservationField(catalogId: 'FLD-RAINFALL-002', id: 'localTime', label: 'وقت محلي', kind: MetraFieldKind.time, unit: 'hour'),
    MetraObservationField(catalogId: 'FLD-RAINFALL-003', id: 'utcTime', label: 'UTC', kind: MetraFieldKind.text, unit: 'hour'),
    MetraObservationField(catalogId: 'FLD-RAINFALL-004', id: 'rainAmount', label: 'هطول مم', kind: MetraFieldKind.decimal, unit: 'mm'),
    MetraObservationField(catalogId: 'FLD-RAINFALL-005', id: 'snowDepth', label: 'ثلج سم', kind: MetraFieldKind.decimal, unit: 'cm'),
    MetraObservationField(catalogId: 'FLD-RAINFALL-006', id: 'observationDate', label: 'تاريخ رصد', kind: MetraFieldKind.date, required: true),
    MetraObservationField(catalogId: 'FLD-RAINFALL-007', id: 'responsibilityAgreement', label: 'إقرار', kind: MetraFieldKind.boolean, required: true),
  ];

  static const List<MetraObservationField> soil = [
    MetraObservationField(catalogId: 'FLD-SOIL-001', id: 'observationDate', label: 'تاريخ', kind: MetraFieldKind.date, required: true),
    MetraObservationField(catalogId: 'FLD-SOIL-002', id: 'depth5', label: 'عمق5', kind: MetraFieldKind.decimal, unit: '°C'),
    MetraObservationField(catalogId: 'FLD-SOIL-003', id: 'depth10', label: 'عمق10', kind: MetraFieldKind.decimal, unit: '°C'),
    MetraObservationField(catalogId: 'FLD-SOIL-004', id: 'depth20', label: 'عمق20', kind: MetraFieldKind.decimal, unit: '°C'),
    MetraObservationField(catalogId: 'FLD-SOIL-005', id: 'depth50', label: 'عمق50', kind: MetraFieldKind.decimal, unit: '°C'),
    MetraObservationField(catalogId: 'FLD-SOIL-006', id: 'observerNotes', label: 'ملاحظات', kind: MetraFieldKind.multiline),
    MetraObservationField(catalogId: 'FLD-SOIL-007', id: 'responsibilityAgreement', label: 'إقرار', kind: MetraFieldKind.boolean, required: true),
  ];

  static const List<MetraObservationField> faultequipment = [
    MetraObservationField(catalogId: 'FLD-FAULT_EQUIPMENT-001', id: 'failureType', label: 'نوع العطل', kind: MetraFieldKind.choice, required: true, choices: ['ميزان حرارة', 'بارومتر', 'أنيمومتر', 'هيجرومتر', 'مقياس مطر', 'أخرى']),
    MetraObservationField(catalogId: 'FLD-FAULT_EQUIPMENT-002', id: 'failureDescription', label: 'وصف', kind: MetraFieldKind.multiline, required: true),
    MetraObservationField(catalogId: 'FLD-FAULT_EQUIPMENT-003', id: 'failureSeverity', label: 'شدة', kind: MetraFieldKind.choice, required: true, choices: ['منخفضة', 'متوسطة', 'عالية', 'حرجة']),
    MetraObservationField(catalogId: 'FLD-FAULT_EQUIPMENT-004', id: 'failureImage', label: 'صورة', kind: MetraFieldKind.file),
    MetraObservationField(catalogId: 'FLD-FAULT_EQUIPMENT-005', id: 'urgentRepair', label: 'عاجل', kind: MetraFieldKind.boolean),
    MetraObservationField(catalogId: 'FLD-FAULT_EQUIPMENT-006', id: 'manualMeasurementType', label: 'نوع مقياس', kind: MetraFieldKind.text),
    MetraObservationField(catalogId: 'FLD-FAULT_EQUIPMENT-007', id: 'manualMeasurementProblem', label: 'مشكلة', kind: MetraFieldKind.choice, required: true, choices: ['لا يوجد', 'عطل جزئي', 'عطل كلي']),
    MetraObservationField(catalogId: 'FLD-FAULT_EQUIPMENT-008', id: 'manualMeasurementDescription', label: 'وصف قياس', kind: MetraFieldKind.multiline, required: true),
    MetraObservationField(catalogId: 'FLD-FAULT_EQUIPMENT-009', id: 'manualMeasurementDate', label: 'وقت', kind: MetraFieldKind.datetime, required: true, unit: 'hour'),
    MetraObservationField(catalogId: 'FLD-FAULT_EQUIPMENT-010', id: 'manualMeasurementSeverity', label: 'شدة', kind: MetraFieldKind.choice, required: true, choices: ['منخفضة', 'متوسطة', 'عالية', 'حرجة']),
    MetraObservationField(catalogId: 'FLD-FAULT_EQUIPMENT-011', id: 'manualMeasurementImage', label: 'صورة', kind: MetraFieldKind.file),
    MetraObservationField(catalogId: 'FLD-FAULT_EQUIPMENT-012', id: 'manualMeasurementUrgent', label: 'عاجل', kind: MetraFieldKind.boolean),
    MetraObservationField(catalogId: 'FLD-FAULT_EQUIPMENT-013', id: 'includeDetails', label: 'تفاصيل', kind: MetraFieldKind.boolean),
    MetraObservationField(catalogId: 'FLD-FAULT_EQUIPMENT-014', id: 'includeContact', label: 'اتصال', kind: MetraFieldKind.boolean),
    MetraObservationField(catalogId: 'FLD-FAULT_EQUIPMENT-015', id: 'includeStatus', label: 'حالة', kind: MetraFieldKind.boolean),
  ];

  static const List<MetraObservationField> faulttelecom = [
    MetraObservationField(catalogId: 'FLD-FAULT_TELECOM-001', id: 'phoneType', label: 'هاتف', kind: MetraFieldKind.choice, required: true, choices: ['ثابت', 'محمول', 'لاسلكي', 'أخرى']),
    MetraObservationField(catalogId: 'FLD-FAULT_TELECOM-002', id: 'phoneBrand', label: 'علامة', kind: MetraFieldKind.text, required: true),
    MetraObservationField(catalogId: 'FLD-FAULT_TELECOM-003', id: 'problemType', label: 'نوع عطل', kind: MetraFieldKind.choice, required: true, choices: ['انقطاع', 'ضعف إشارة', 'عطل جهاز', 'أخرى']),
    MetraObservationField(catalogId: 'FLD-FAULT_TELECOM-004', id: 'description', label: 'وصف', kind: MetraFieldKind.multiline, required: true),
    MetraObservationField(catalogId: 'FLD-FAULT_TELECOM-005', id: 'urgent', label: 'عاجل', kind: MetraFieldKind.boolean),
    MetraObservationField(catalogId: 'FLD-FAULT_TELECOM-006', id: 'towerType', label: 'برج', kind: MetraFieldKind.choice, required: true, choices: ['اتصالات', 'أخرى']),
    MetraObservationField(catalogId: 'FLD-FAULT_TELECOM-007', id: 'towerHeight', label: 'ارتفاع برج', kind: MetraFieldKind.decimal, required: true),
    MetraObservationField(catalogId: 'FLD-FAULT_TELECOM-008', id: 'satelliteType', label: 'قمر', kind: MetraFieldKind.choice, required: true, choices: ['VSAT', 'أخرى']),
    MetraObservationField(catalogId: 'FLD-FAULT_TELECOM-009', id: 'satelliteBrand', label: 'علامة', kind: MetraFieldKind.text, required: true),
    MetraObservationField(catalogId: 'FLD-FAULT_TELECOM-010', id: 'faxType', label: 'فاكس', kind: MetraFieldKind.choice, required: true, choices: ['عادي', 'أخرى']),
    MetraObservationField(catalogId: 'FLD-FAULT_TELECOM-011', id: 'faxBrand', label: 'علامة', kind: MetraFieldKind.text, required: true),
    MetraObservationField(catalogId: 'FLD-FAULT_TELECOM-012', id: 'computerType', label: 'حاسوب', kind: MetraFieldKind.choice, required: true, choices: ['مكتبي', 'خادم', 'أخرى']),
    MetraObservationField(catalogId: 'FLD-FAULT_TELECOM-013', id: 'computerBrand', label: 'علامة', kind: MetraFieldKind.text, required: true),
    MetraObservationField(catalogId: 'FLD-FAULT_TELECOM-014', id: 'laptopType', label: 'لابتوب', kind: MetraFieldKind.choice, required: true, choices: ['محمول', 'أخرى']),
    MetraObservationField(catalogId: 'FLD-FAULT_TELECOM-015', id: 'laptopBrand', label: 'علامة', kind: MetraFieldKind.text, required: true),
    MetraObservationField(catalogId: 'FLD-FAULT_TELECOM-016', id: 'printerType', label: 'طابعة', kind: MetraFieldKind.choice, required: true, choices: ['ليزر', 'نافثة', 'أخرى']),
    MetraObservationField(catalogId: 'FLD-FAULT_TELECOM-017', id: 'printerBrand', label: 'علامة', kind: MetraFieldKind.text, required: true),
    MetraObservationField(catalogId: 'FLD-FAULT_TELECOM-018', id: 'networkType', label: 'شبكة', kind: MetraFieldKind.choice, required: true, choices: ['سلكي', 'أخرى']),
    MetraObservationField(catalogId: 'FLD-FAULT_TELECOM-019', id: 'networkBrand', label: 'علامة', kind: MetraFieldKind.text, required: true),
    MetraObservationField(catalogId: 'FLD-FAULT_TELECOM-020', id: 'wifiType', label: 'واي فاي', kind: MetraFieldKind.choice, required: true, choices: ['نقطة وصول', 'أخرى']),
    MetraObservationField(catalogId: 'FLD-FAULT_TELECOM-021', id: 'wifiBrand', label: 'علامة', kind: MetraFieldKind.text, required: true),
  ];

  static const List<MetraObservationField> faultit = [
    MetraObservationField(catalogId: 'FLD-FAULT_IT-001', id: 'reporterName', label: 'مقدم البلاغ', kind: MetraFieldKind.text, required: true),
    MetraObservationField(catalogId: 'FLD-FAULT_IT-002', id: 'reporterPosition', label: 'صفة', kind: MetraFieldKind.text, required: true),
    MetraObservationField(catalogId: 'FLD-FAULT_IT-003', id: 'reporterPhone', label: 'هاتف', kind: MetraFieldKind.phone, required: true),
    MetraObservationField(catalogId: 'FLD-FAULT_IT-004', id: 'bulletinType', label: 'نشرة', kind: MetraFieldKind.choice, required: true, choices: ['ساعي', 'يومي', 'أخرى']),
    MetraObservationField(catalogId: 'FLD-FAULT_IT-005', id: 'problemField', label: 'حقل مشكلة', kind: MetraFieldKind.choice, required: true, choices: ['برمجيات', 'عتاد', 'شبكة', 'أخرى']),
    MetraObservationField(catalogId: 'FLD-FAULT_IT-006', id: 'problemType', label: 'نوع مشكلة', kind: MetraFieldKind.choice, required: true, choices: ['توقف', 'بطء', 'خطأ بيانات', 'أخرى']),
    MetraObservationField(catalogId: 'FLD-FAULT_IT-007', id: 'problemDescription', label: 'وصف', kind: MetraFieldKind.multiline, required: true),
    MetraObservationField(catalogId: 'FLD-FAULT_IT-008', id: 'problemUrgency', label: 'أهمية', kind: MetraFieldKind.choice, required: true, choices: ['عادي', 'عاجل', 'حرج']),
    MetraObservationField(catalogId: 'FLD-FAULT_IT-009', id: 'filterStatus', label: 'تصفية حالة', kind: MetraFieldKind.choice, choices: ['الكل', 'مفتوح', 'مغلق']),
    MetraObservationField(catalogId: 'FLD-FAULT_IT-010', id: 'filterUrgency', label: 'تصفية أهمية', kind: MetraFieldKind.choice, choices: ['الكل', 'عادي', 'عاجل', 'حرج']),
  ];
}
