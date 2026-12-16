import 'package:flutter_test/flutter_test.dart';
import 'package:metra_mobile/features/climatol/climatol_job_draft.dart';

void main() {
  test('structural readiness requires station variables and years', () {
    expect(
      const ClimatolJobDraft(stationId: 's1').isStructurallyReady,
      isFalse,
    );
    final ready = ClimatolJobDraft(
      stationId: 's1',
      variableCodes: {'TX'},
      startYear: 1990,
      endYear: 2020,
    );
    expect(ready.isStructurallyReady, isTrue);
  });

  test('copyWith can clear a previously selected year bound', () {
    final selected = ClimatolJobDraft(
      stationId: 's1',
      variableCodes: {'TX'},
      startYear: 1990,
      endYear: 2020,
    );

    final cleared = selected.copyWith(clearStartYear: true);

    expect(cleared.startYear, isNull);
    expect(cleared.endYear, 2020);
    expect(cleared.hasValidYears, isFalse);
    expect(cleared.isStructurallyReady, isFalse);
  });

  test('copyWith can clear both year bounds', () {
    final selected = ClimatolJobDraft(
      stationId: 's1',
      variableCodes: {'TX'},
      startYear: 1990,
      endYear: 2020,
    );

    final cleared = selected.copyWith(
      clearStartYear: true,
      clearEndYear: true,
    );

    expect(cleared.startYear, isNull);
    expect(cleared.endYear, isNull);
  });

  test('invalid year order is not ready', () {
    final d = ClimatolJobDraft(
      stationId: 's1',
      variableCodes: {'TN'},
      startYear: 2020,
      endYear: 1990,
    );
    expect(d.hasValidYears, isFalse);
    expect(d.isStructurallyReady, isFalse);
  });
}
