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
  test('JSON snapshot is versioned and never claims execution', () {
    final draft = ClimatolJobDraft(
      stationId: 'station-01',
      variableCodes: {'TN', 'TX'},
      startYear: 1990,
      endYear: 2020,
      referenceStationIds: ['station-03'],
      notes: 'Review metadata first',
    );

    final json = draft.toJson();

    expect(json['schemaVersion'], 1);
    expect(json['kind'], 'metra.climatol.job-draft');
    expect(json['stationId'], 'station-01');
    expect(json['variableCodes'], ['TN', 'TX']);
    expect(json['frequency'], 'daily');
    expect(json['structurallyReady'], isTrue);
    expect(json['executionStatus'], 'not_submitted');
  });

  test('JSON snapshot preserves incomplete draft without marking ready', () {
    final json = const ClimatolJobDraft(stationId: 'station-01').toJson();

    expect(json['structurallyReady'], isFalse);
    expect(json['executionStatus'], 'not_submitted');
    expect(json['startYear'], isNull);
    expect(json['endYear'], isNull);
  });

}
