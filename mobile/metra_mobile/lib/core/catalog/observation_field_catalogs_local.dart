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

  static const List<MetraObservationField> hourlyclimate = [];
  static const List<MetraObservationField> rainfall = [];
  static const List<MetraObservationField> soil = [];
  static const List<MetraObservationField> faultequipment = [];
  static const List<MetraObservationField> faulttelecom = [];
  static const List<MetraObservationField> faultit = [];
}
