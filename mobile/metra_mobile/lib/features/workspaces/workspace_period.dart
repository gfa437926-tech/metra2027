/// Local calendar-day helpers for workspace period filters.
/// Pure functions only; no network or persistence side effects.

/// Returns an Arabic error for an invalid date range; null means valid/incomplete.
String? workspacePeriodError(DateTime? start, DateTime? end) {
  if (start == null || end == null) return null;
  final startDay = DateTime.utc(start.year, start.month, start.day);
  final endDay = DateTime.utc(end.year, end.month, end.day);
  if (endDay.isBefore(startDay)) {
    return 'نهاية الفترة أسبق من بدايتها. صحّح التاريخين.';
  }
  final today = DateTime.now();
  final todayDay = DateTime.utc(today.year, today.month, today.day);
  if (endDay.isAfter(todayDay)) {
    return 'نهاية الفترة في المستقبل. اختر يوماً حتى اليوم الحالي فقط.';
  }
  if (endDay.difference(startDay).inDays + 1 > 1825) {
    return 'الفترة أطول من خمس سنوات. قلّص النطاق قبل أي تحليل محلي.';
  }
  return null;
}

/// Inclusive calendar-day count, or null when the range is incomplete/invalid.
int? workspacePeriodDayCount(DateTime? start, DateTime? end) {
  if (start == null || end == null || workspacePeriodError(start, end) != null) {
    return null;
  }
  final startDay = DateTime.utc(start.year, start.month, start.day);
  final endDay = DateTime.utc(end.year, end.month, end.day);
  return endDay.difference(startDay).inDays + 1;
}

bool workspacePeriodIsReady(DateTime? start, DateTime? end) =>
    start != null && end != null && workspacePeriodError(start, end) == null;
