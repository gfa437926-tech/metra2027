import 'climatol_variable_catalog.dart';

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

  /// Strict parser for portable and encrypted local snapshots.
  /// Unknown/malformed versions are rejected rather than partially restored.
  static ClimatolJobDraft? tryParse(Object? value) {
    if (value is! Map) return null;
    try {
      final map = Map<String, Object?>.from(value);
      final station = map['stationId'];
      final variables = map['variableCodes'];
      final refs = map['referenceStationIds'];
      final frequencyName = map['frequency'];
      final start = map['startYear'];
      final end = map['endYear'];
      final notes = map['notes'];
      if (map['schemaVersion'] != 1 ||
          map['kind'] != 'metra.climatol.job-draft' ||
          map['executionStatus'] != 'not_submitted' ||
          station is! String ||
          station.isEmpty ||
          station != station.trim() ||
          variables is! List ||
          variables.any((v) => v is! String || v.isEmpty || v != v.trim()) ||
          refs is! List ||
          refs.any((v) => v is! String || v.isEmpty || v != v.trim()) ||
          frequencyName is! String ||
          notes is! String ||
          (start != null && start is! int) ||
          (end != null && end is! int) ||
          (start is int && (start < 1800 || start > 2200)) ||
          (end is int && (end < 1800 || end > 2200)) ||
          (start is int && end is int && start > end)) {
        return null;
      }
      final frequency = ClimatolFrequency.values.where(
        (item) => item.name == frequencyName,
      );
      if (frequency.length != 1) return null;
      final variableSet = variables.cast<String>().toSet();
      final supportedCodes = kClimatolVariableOptions
          .where((option) => option.climatolCompatible)
          .map((option) => option.code)
          .toSet();
      if (variableSet.length != variables.length ||
          !supportedCodes.containsAll(variableSet)) {
        return null;
      }
      final referenceList = refs.cast<String>();
      if (referenceList.toSet().length != referenceList.length ||
          referenceList.contains(station)) {
        return null;
      }
      return ClimatolJobDraft(
        stationId: station,
        variableCodes: variableSet,
        frequency: frequency.single,
        startYear: start as int?,
        endYear: end as int?,
        referenceStationIds: List<String>.unmodifiable(referenceList),
        notes: notes,
      );
    } catch (_) {
      return null;
    }
  }

  bool get hasVariables =>
      variableCodes.isNotEmpty &&
      kClimatolVariableOptions
          .where((option) => option.climatolCompatible)
          .map((option) => option.code)
          .toSet()
          .containsAll(variableCodes);

  bool get hasValidYears {
    final a = startYear;
    final b = endYear;
    if (a == null || b == null) return false;
    if (a < 1800 || a > 2200 || b < 1800 || b > 2200) return false;
    return a <= b;
  }

  bool get hasValidReferences =>
      referenceStationIds.toSet().length == referenceStationIds.length &&
      !referenceStationIds.any(
        (id) => id.isEmpty || id != id.trim() || id == stationId,
      );

  /// Structural readiness for a job *request* — not evidence that analysis ran.
  bool get isStructurallyReady =>
      stationId.trim().isNotEmpty &&
      stationId == stationId.trim() &&
      hasVariables &&
      hasValidYears &&
      hasValidReferences;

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
