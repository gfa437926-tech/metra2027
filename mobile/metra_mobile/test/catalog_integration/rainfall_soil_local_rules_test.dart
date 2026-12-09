import 'package:flutter_test/flutter_test.dart';
import 'package:metra_mobile/core/catalog_integration/rainfall_soil_local_rules.dart';

void main() {
  group('parseOptionalDecimal', () {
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

  group('observation dates', () {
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
      expect(RainfallSoilLocalRules.isFutureObservationDate('2024-02-29'), isFalse);
    });

    test('rainfall date is limited to today or the preceding day', () {
      final now = DateTime(2026, 12, 9, 14, 30);
      expect(
        RainfallSoilLocalRules.isRainfallObservationDateAllowed(
          '2026-12-09',
          localNow: now,
        ),
        isTrue,
      );
      expect(
        RainfallSoilLocalRules.isRainfallObservationDateAllowed(
          '2026-12-08',
          localNow: now,
        ),
        isTrue,
      );
      expect(
        RainfallSoilLocalRules.isRainfallObservationDateAllowed(
          '2026-12-07',
          localNow: now,
        ),
        isFalse,
      );
      expect(
        RainfallSoilLocalRules.isRainfallObservationDateAllowed(
          '2026-12-10',
          localNow: now,
        ),
        isFalse,
      );
    });
  });

  group('validateRainfall', () {
    String isoDate(DateTime date) =>
        '${date.year.toString().padLeft(4, '0')}-'
        '${date.month.toString().padLeft(2, '0')}-'
        '${date.day.toString().padLeft(2, '0')}';

    Map<String, Object?> validValues({
      String? date,
      String rain = '000.0',
      String snow = '000',
      String localTime = '09:00',
      bool agreement = true,
    }) => {
      'observationDate': date ?? isoDate(DateTime.now()),
      'localTime': localTime,
      'rainAmount': rain,
      'snowDepth': snow,
      'responsibilityAgreement': agreement,
    };

    test('accepts exact legacy formats and # no-data markers', () {
      expect(RainfallSoilLocalRules.validateRainfall(validValues()), isEmpty);
      expect(
        RainfallSoilLocalRules.validateRainfall(
          validValues(rain: '#', snow: '#'),
        ),
        isEmpty,
      );
    });

    test('requires observation date and responsibility agreement', () {
      final errors = RainfallSoilLocalRules.validateRainfall({});
      expect(errors.keys, containsAll([
        'observationDate',
        'localTime',
        'responsibilityAgreement',
        'rainAmount',
        'snowDepth',
      ]));
    });

    test('rejects malformed widths, invalid dates and missing agreement', () {
      final errors = RainfallSoilLocalRules.validateRainfall(validValues(
        date: '2026-02-30',
        rain: '0',
        snow: '1000',
        agreement: false,
      ));
      expect(errors.keys, containsAll([
        'observationDate',
        'rainAmount',
        'snowDepth',
        'responsibilityAgreement',
      ]));
    });

    test('rejects future observation date', () {
      final errors = RainfallSoilLocalRules.validateRainfall(
        validValues(date: '2099-01-01'),
      );
      expect(errors['observationDate'], contains('اليوم أو اليوم السابق'));
    });

    test('accepts the inclusive legacy local-time boundaries', () {
      expect(RainfallSoilLocalRules.isValidRainfallReportTime('08:30'), isTrue);
      expect(RainfallSoilLocalRules.isValidRainfallReportTime('09:30'), isTrue);
      expect(
        RainfallSoilLocalRules.validateRainfall(
          validValues(localTime: '08:30'),
        ),
        isEmpty,
      );
      expect(
        RainfallSoilLocalRules.validateRainfall(
          validValues(localTime: '09:30'),
        ),
        isEmpty,
      );
    });

    test('rejects missing malformed and out-of-window rainfall times', () {
      for (final value in ['07:59', '09:31', '08:90', '9:00', 'abc']) {
        expect(
          RainfallSoilLocalRules.validateRainfall(
            validValues(localTime: value),
          )['localTime'],
          isNotNull,
          reason: value,
        );
      }
      expect(
        RainfallSoilLocalRules.validateRainfall(
          validValues(),
        ).containsKey('localTime'),
        isFalse,
      );
      expect(
        RainfallSoilLocalRules.validateRainfall(
          validValues(localTime: ''),
        )['localTime'],
        isNotNull,
      );
    });
  });

  group('validateSoil', () {
    Map<String, Object?> validValues({
      String utc = '06',
      String temp5 = '18.5',
      bool confirmation = true,
    }) => {
      'utcTime': utc,
      'soilTemp5cm': temp5,
      'soilTemp10cm': '17.0',
      'soilTemp20cm': '#',
      'soilTemp50cm': '16.0',
      'observerNotes': 'اختبار',
      'responsibilityConfirmed': confirmation,
    };

    test('accepts four legacy depths, UTC and # marker', () {
      expect(RainfallSoilLocalRules.validateSoil(validValues()), isEmpty);
    });

    test('requires UTC, all four depths and responsibility confirmation', () {
      final errors = RainfallSoilLocalRules.validateSoil({});
      expect(errors.keys, containsAll([
        'utcTime',
        'soilTemp5cm',
        'soilTemp10cm',
        'soilTemp20cm',
        'soilTemp50cm',
        'responsibilityConfirmed',
      ]));
    });

    test('rejects invalid UTC and out-of-range temperatures', () {
      final errors = RainfallSoilLocalRules.validateSoil(
        validValues(utc: '09', temp5: '80', confirmation: false),
      );
      expect(errors.keys, containsAll([
        'utcTime',
        'soilTemp5cm',
        'responsibilityConfirmed',
      ]));
    });

    test('accepts legacy signed one-decimal values and no-data markers', () {
      for (final value in ['+15.5', '-20.0', '+50.0', '#']) {
        expect(
          RainfallSoilLocalRules.validateSoil(validValues(temp5: value)),
          isEmpty,
          reason: value,
        );
      }
    });

    test('rejects soil temperatures that do not match the legacy format', () {
      const ids = [
        'soilTemp5cm',
        'soilTemp10cm',
        'soilTemp20cm',
        'soilTemp50cm',
      ];
      for (final id in ids) {
        for (final value in ['18', '18.55', 'abc', '51.0', '-20.1']) {
          final values = validValues();
          values[id] = value;
          expect(
            RainfallSoilLocalRules.validateSoil(values)[id],
            isNotNull,
            reason: '$id=$value',
          );
        }
      }
    });
  });

  group('rainfall submission window', () {
    test('matches the legacy station-local window inclusively', () {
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
