import 'package:flutter_test/flutter_test.dart';
import 'package:metra_mobile/features/workspaces/workspace_period.dart';

void main() {
  final today = DateTime.now();
  final todayDay = DateTime(today.year, today.month, today.day);

  group('workspace period inclusive day limit', () {
    test('accepts exactly 1825 inclusive calendar days', () {
      final start = todayDay.subtract(const Duration(days: 1824));
      expect(workspacePeriodError(start, todayDay), isNull);
      expect(workspacePeriodDayCount(start, todayDay), 1825);
      expect(workspacePeriodIsReady(start, todayDay), isTrue);
    });

    test('rejects 1826 inclusive calendar days', () {
      final start = todayDay.subtract(const Duration(days: 1825));
      expect(workspacePeriodError(start, todayDay), isNotNull);
      expect(workspacePeriodDayCount(start, todayDay), isNull);
      expect(workspacePeriodIsReady(start, todayDay), isFalse);
    });

    test('counts a same-day range as one calendar day regardless of time', () {
      final start = DateTime(
        todayDay.year,
        todayDay.month,
        todayDay.day,
        8,
      );
      final end = DateTime(
        todayDay.year,
        todayDay.month,
        todayDay.day,
        18,
      );
      expect(workspacePeriodError(start, end), isNull);
      expect(workspacePeriodDayCount(start, end), 1);
      expect(workspacePeriodIsReady(start, end), isTrue);
    });

    test('rejects an inverted range', () {
      final yesterday = todayDay.subtract(const Duration(days: 1));
      expect(workspacePeriodError(todayDay, yesterday), isNotNull);
      expect(workspacePeriodDayCount(todayDay, yesterday), isNull);
      expect(workspacePeriodIsReady(todayDay, yesterday), isFalse);
    });

    test('rejects an end date after today', () {
      final tomorrow = todayDay.add(const Duration(days: 1));
      expect(workspacePeriodError(todayDay, tomorrow), isNotNull);
      expect(workspacePeriodDayCount(todayDay, tomorrow), isNull);
      expect(workspacePeriodIsReady(todayDay, tomorrow), isFalse);
    });

    test('calendar day count ignores wall-clock offset across range endpoints', () {
      // Unequal local clock times on consecutive calendar days still count as
      // two pure calendar days under UTC-normalized arithmetic.
      final pastStart = DateTime(2024, 3, 10, 22, 0);
      final pastEnd = DateTime(2024, 3, 11, 3, 0);
      expect(workspacePeriodError(pastStart, pastEnd), isNull);
      expect(workspacePeriodDayCount(pastStart, pastEnd), 2);
    });

    test('incomplete range is not ready but is not an error', () {
      expect(workspacePeriodError(todayDay, null), isNull);
      expect(workspacePeriodDayCount(todayDay, null), isNull);
      expect(workspacePeriodIsReady(todayDay, null), isFalse);
    });
  });
}
