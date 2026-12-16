/// Climate variable codes eligible for homogenization **when** a server contract
/// and Climatol mapping are approved. This is a static catalogue for UI selection
/// only — it does not claim live series availability or units from the API.
class ClimatolVariableOption {
  const ClimatolVariableOption({
    required this.code,
    required this.labelAr,
    required this.unitHint,
    required this.climatolCompatible,
    this.notesAr,
  });

  final String code;
  final String labelAr;
  final String unitHint;

  /// Whether Climatol-style relative homogenization is typically applied.
  final bool climatolCompatible;
  final String? notesAr;
}

/// Static options shown in the job builder. Availability of data remains server-side.
const kClimatolVariableOptions = <ClimatolVariableOption>[
  ClimatolVariableOption(
    code: 'TX',
    labelAr: 'درجة الحرارة العظمى',
    unitHint: '°C',
    climatolCompatible: true,
  ),
  ClimatolVariableOption(
    code: 'TN',
    labelAr: 'درجة الحرارة الصغرى',
    unitHint: '°C',
    climatolCompatible: true,
  ),
  ClimatolVariableOption(
    code: 'TM',
    labelAr: 'درجة الحرارة المتوسطة',
    unitHint: '°C',
    climatolCompatible: true,
  ),
  ClimatolVariableOption(
    code: 'RR',
    labelAr: 'الهطول',
    unitHint: 'mm',
    climatolCompatible: true,
    notesAr: 'يتطلب رموز قيم مفقودة/متراكمة معتمدة في عقد التصدير.',
  ),
  ClimatolVariableOption(
    code: 'RH',
    labelAr: 'الرطوبة النسبية',
    unitHint: '%',
    climatolCompatible: true,
  ),
  ClimatolVariableOption(
    code: 'SLP',
    labelAr: 'الضغط',
    unitHint: 'hPa',
    climatolCompatible: true,
  ),
  ClimatolVariableOption(
    code: 'FF',
    labelAr: 'سرعة الرياح',
    unitHint: 'm/s',
    climatolCompatible: true,
  ),
  ClimatolVariableOption(
    code: 'SS',
    labelAr: 'ساعات السطوع الشمسي',
    unitHint: 'h',
    climatolCompatible: true,
  ),
];
