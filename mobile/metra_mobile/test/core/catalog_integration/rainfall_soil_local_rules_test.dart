import 'package:flutter_test/flutter_test.dart';
import 'package:metra_mobile/core/catalog_integration/rainfall_soil_local_rules.dart';

void main() {
  group('RainfallSoilLocalRules decimal parsing', () {
    test('distinguishes absent, invalid, zero and positive values', () {
      expect(RainfallSoilLocalRules.parseOptionalDecimal(null).isAbsent, isTrue);
      expect(RainfallSoilLocalRules.parseOptionalDecimal(' ').isAbsent, isTrue);
      expect(RainfallSoilLocalRules.parseOptionalDecimal('abc').isInvalid, isTrue);
      final zero = RainfallSoilLocalRules.parseOptionalDecimal('0.0');
      expect(zero.isPresent, isTrue);
      expect(zero.isRecordedZero, isTrue);
      expect(zero.value, 0);
      expect(RainfallSoilLocalRules.parseOptionalDecimal('12.5').value, 12.5);
    });
  });

  group('RainfallSoilLocalRules dates', () {
    test('accepts real ISO calendar dates only', () {
      expect(RainfallSoilLocalRules.isValidObservationDate('2024-02-29'), isTrue);
      expect(RainfallSoilLocalRules.isValidObservationDate('2025-02-29'), isFalse);
      expect(RainfallSoilLocalRules.isValidObservationDate('2026-13-01'), isFalse);
      expect(RainfallSoilLocalRules.isValidObservationDate('01/02/2026'), isFalse);
    });

    test('rejects future observation days', () {
      final tomorrow = DateTime.now().add(const Duration(days: 1));
      final value = '${tomorrow.year.toString().padLeft(4, '0')}-'
          '${tomorrow.month.toString().padLeft(2, '0')}-'
          '${tomorrow.day.toString().padLeft(2, '0')}';
      expect(RainfallSoilLocalRules.isFutureObservationDate(value), isTrue);
      final today = DateTime.now();
      final todayValue = '${today.year.toString().padLeft(4, '0')}-'
          '${today.month.toString().padLeft(2, '0')}-'
          '${today.day.toString().padLeft(2, '0')}';
      expect(RainfallSoilLocalRules.isFutureObservationDate(todayValue), isFalse);
    });
  });

  group('RainfallSoilLocalRules rainfall validation', () {
    Map<String, Object?> values({
      String date = '2026-12-08',
      String rain = '000.0',
      String snow = '000',
      bool accepted = true,
    }) => {
      'observationDate': date,
      'rainAmount': rain,
      'snowDepth': snow,
      'responsibilityAgreement': accepted,
    };

    test('accepts fixed-width measurements and legacy no-data markers', () {
      expect(RainfallSoilLocalRules.validateRainfall(values()), isEmpty);
      expect(
        RainfallSoilLocalRules.validateRainfall(values(rain: '#', snow: '#')),
        isEmpty,
      );
    });

    test('rejects malformed values, invalid dates and missing responsibility', () {
      final errors = RainfallSoilLocalRules.validateRainfall(values(
        date: '2026-02-30',
        rain: '12.5',
        snow: '1000',
        accepted: false,
      ));
      expect(errors.keys, containsAll([
        'observationDate',
        'rainAmount',
        'snowDepth',
        'responsibilityAgreement',
      ]));
    });
  });

  group('RainfallSoilLocalRules soil validation', () {
    Map<String, Object?> values({
      String utc = '06',
      String temp5 = '12.5',
      bool accepted = true,
    }) => {
      'utcTime': utc,
      'soilTemp5cm': temp5,
      'soilTemp10cm': '13.0',
      'soilTemp20cm': '#',
      'soilTemp50cm': '14.0',
      'responsibilityConfirmed': accepted,
    };

    test('accepts valid UTC, finite temperatures and the # marker', () {
      expect(RainfallSoilLocalRules.validateSoil(values()), isEmpty);
    });

    test('rejects unknown UTC, out-of-range temperatures and missing confirmation', () {
      final errors = RainfallSoilLocalRules.validateSoil(values(
        utc: '09',
        temp5: '80',
        accepted: false,
      ));
      expect(errors.keys, containsAll([
        'utcTime',
        'soilTemp5cm',
        'responsibilityConfirmed',
      ]));
    });
  });

  group('RainfallSoilLocalRules rainfall submission window', () {
    test('matches the legacy 08:30–09:30 inclusive station-local window', () {
      expect(
        RainfallSoilLocalRules.isRainfallSubmissionWindowOpen(
          DateTime(2026, 12, 8, 8, 29),
        ),
        isFalse,
      );
      expect(
        RainfallSoilLocalRules.isRainfallSubmissionWindowOpen(
          DateTime(2026, 12, 8, 8, 30),
        ),
        isTrue,
      );
      expect(
        RainfallSoilLocalRules.isRainfallSubmissionWindowOpen(
          DateTime(2026, 12, 8, 9, 30),
        ),
        isTrue,
      );
      expect(
        RainfallSoilLocalRules.isRainfallSubmissionWindowOpen(
          DateTime(2026, 12, 8, 9, 31),
        ),
        isFalse,
      );
    });
  });
}
