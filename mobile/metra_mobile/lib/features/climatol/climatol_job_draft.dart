/// Session-local draft for a future CLIMATOL job. Never claims server persistence.
class ClimatolJobDraft {
  const ClimatolJobDraft({
    required this.stationId,
    this.variableCodes = const {},
    this.frequency = ClimatolFrequency.daily,
    this.startYear,
    this.endYear,
    this.referenceStationIds = const [],
    this.notes = '',
  });

  final String stationId;
  final Set<String> variableCodes;
  final ClimatolFrequency frequency;
  final int? startYear;
  final int? endYear;
  final List<String> referenceStationIds;
  final String notes;

  /// Portable configuration snapshot only; this is not a CLIMATOL input file
  /// and must not be treated as an executed or server-persisted job.
  Map<String, Object?> toJson() => {
        'schemaVersion': 1,
        'kind': 'metra.climatol.job-draft',
        'stationId': stationId,
        'variableCodes': variableCodes.toList()..sort(),
        'frequency': frequency.name,
        'startYear': startYear,
        'endYear': endYear,
        'referenceStationIds': referenceStationIds,
        'notes': notes,
        'structurallyReady': isStructurallyReady,
        'executionStatus': 'not_submitted',
      };

  static final RegExp _uuidPattern = RegExp(
    r'^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[1-8][0-9a-fA-F]{3}-[89aAbB][0-9a-fA-F]{3}-[0-9a-fA-F]{12}

  bool get hasValidYears {
    final a = startYear;
    final b = endYear;
    if (a == null || b == null) return false;
    if (a < 1800 || b > 2200) return false;
    return a <= b;
  }

  /// Structural readiness for a job *request* — not evidence that analysis ran.
  bool get isStructurallyReady =>
      stationId.trim().isNotEmpty &&
      hasVariables &&
      hasValidYears &&
      hasValidReferenceStationIds;

  ClimatolJobDraft copyWith({
    Set<String>? variableCodes,
    ClimatolFrequency? frequency,
    int? startYear,
    int? endYear,
    bool clearStartYear = false,
    bool clearEndYear = false,
    List<String>? referenceStationIds,
    String? notes,
  }) {
    return ClimatolJobDraft(
      stationId: stationId,
      variableCodes: variableCodes ?? this.variableCodes,
      frequency: frequency ?? this.frequency,
      startYear: clearStartYear ? null : (startYear ?? this.startYear),
      endYear: clearEndYear ? null : (endYear ?? this.endYear),
      referenceStationIds: referenceStationIds ?? this.referenceStationIds,
      notes: notes ?? this.notes,
    );
  }
}

enum ClimatolFrequency {
  daily,
  monthly;

  String get labelAr => switch (this) {
        ClimatolFrequency.daily => 'يومي',
        ClimatolFrequency.monthly => 'شهري',
      };
}

/// QC checklist items the engine must evaluate when connected.
/// UI-only until a job API returns real metrics.
class ClimatolQcChecklistItem {
  const ClimatolQcChecklistItem({
    required this.id,
    required this.titleAr,
    required this.detailAr,
  });

  final String id;
  final String titleAr;
  final String detailAr;
}

const kClimatolQcChecklist = <ClimatolQcChecklistItem>[
  ClimatolQcChecklistItem(
    id: 'missing',
    titleAr: 'القيم المفقودة',
    detailAr: 'نسبة الاكتمال ومواقع الفراغ دون حذف آلي للقيم الأصلية.',
  ),
  ClimatolQcChecklistItem(
    id: 'physical',
    titleAr: 'القيم المستحيلة فيزيائياً',
    detailAr: 'حدود وحدات معتمدة لكل متغير؛ تُعلَّم ولا تُستبدل دون مراجعة.',
  ),
  ClimatolQcChecklistItem(
    id: 'outliers',
    titleAr: 'القيم الشاذة إحصائياً',
    detailAr: 'تمييز أولي عن الشذوذ المناخي الحقيقي يبقى قراراً بشرياً.',
  ),
  ClimatolQcChecklistItem(
    id: 'gaps',
    titleAr: 'الفجوات الزمنية',
    detailAr: 'انقطاع التواريخ وتغير تواتر الرصد.',
  ),
  ClimatolQcChecklistItem(
    id: 'metadata',
    titleAr: 'تغير الموقع/الجهاز/طريقة الرصد',
    detailAr: 'يتطلب سجل محطة معتمد؛ غير متاح حتى ربط البيانات الوصفية.',
  ),
  ClimatolQcChecklistItem(
    id: 'breaks',
    titleAr: 'نقاط الانقطاع المحتملة',
    detailAr: 'مخرجات CLIMATOL بعد تشغيل المحرك المعتمد فقط.',
  ),
];
,
  );

  bool get hasVariables => variableCodes.isNotEmpty;

  List<String> get invalidReferenceStationIds => referenceStationIds
      .where((id) => !_uuidPattern.hasMatch(id))
      .toList(growable: false);

  bool get hasValidReferenceStationIds =>
      invalidReferenceStationIds.isEmpty;

  bool get hasValidYears {
    final a = startYear;
    final b = endYear;
    if (a == null || b == null) return false;
    if (a < 1800 || b > 2200) return false;
    return a <= b;
  }

  /// Structural readiness for a job *request* — not evidence that analysis ran.
  bool get isStructurallyReady =>
      stationId.trim().isNotEmpty && hasVariables && hasValidYears;

  ClimatolJobDraft copyWith({
    Set<String>? variableCodes,
    ClimatolFrequency? frequency,
    int? startYear,
    int? endYear,
    bool clearStartYear = false,
    bool clearEndYear = false,
    List<String>? referenceStationIds,
    String? notes,
  }) {
    return ClimatolJobDraft(
      stationId: stationId,
      variableCodes: variableCodes ?? this.variableCodes,
      frequency: frequency ?? this.frequency,
      startYear: clearStartYear ? null : (startYear ?? this.startYear),
      endYear: clearEndYear ? null : (endYear ?? this.endYear),
      referenceStationIds: referenceStationIds ?? this.referenceStationIds,
      notes: notes ?? this.notes,
    );
  }
}

enum ClimatolFrequency {
  daily,
  monthly;

  String get labelAr => switch (this) {
        ClimatolFrequency.daily => 'يومي',
        ClimatolFrequency.monthly => 'شهري',
      };
}

/// QC checklist items the engine must evaluate when connected.
/// UI-only until a job API returns real metrics.
class ClimatolQcChecklistItem {
  const ClimatolQcChecklistItem({
    required this.id,
    required this.titleAr,
    required this.detailAr,
  });

  final String id;
  final String titleAr;
  final String detailAr;
}

const kClimatolQcChecklist = <ClimatolQcChecklistItem>[
  ClimatolQcChecklistItem(
    id: 'missing',
    titleAr: 'القيم المفقودة',
    detailAr: 'نسبة الاكتمال ومواقع الفراغ دون حذف آلي للقيم الأصلية.',
  ),
  ClimatolQcChecklistItem(
    id: 'physical',
    titleAr: 'القيم المستحيلة فيزيائياً',
    detailAr: 'حدود وحدات معتمدة لكل متغير؛ تُعلَّم ولا تُستبدل دون مراجعة.',
  ),
  ClimatolQcChecklistItem(
    id: 'outliers',
    titleAr: 'القيم الشاذة إحصائياً',
    detailAr: 'تمييز أولي عن الشذوذ المناخي الحقيقي يبقى قراراً بشرياً.',
  ),
  ClimatolQcChecklistItem(
    id: 'gaps',
    titleAr: 'الفجوات الزمنية',
    detailAr: 'انقطاع التواريخ وتغير تواتر الرصد.',
  ),
  ClimatolQcChecklistItem(
    id: 'metadata',
    titleAr: 'تغير الموقع/الجهاز/طريقة الرصد',
    detailAr: 'يتطلب سجل محطة معتمد؛ غير متاح حتى ربط البيانات الوصفية.',
  ),
  ClimatolQcChecklistItem(
    id: 'breaks',
    titleAr: 'نقاط الانقطاع المحتملة',
    detailAr: 'مخرجات CLIMATOL بعد تشغيل المحرك المعتمد فقط.',
  ),
];
