import 'package:flutter_test/flutter_test.dart';
import 'package:metra_mobile/core/catalog/observation_field_catalogs.dart';

void main() {
  group('legacy climate catalogue field parity', () {
    test('agricultural catalogue preserves all legacy field identifiers', () {
      final ids = ObservationFieldCatalogs.agricultural
          .map((field) => field.id)
          .toList(growable: false);

      expect(ids, orderedEquals([
        'reportDate',
        'avgAirTemp',
        'maxAirTemp',
        'minAirTemp',
        'minTemp2m',
        'maxSoilSurfaceTemp',
        'minSoilSurfaceTemp',
        'avgHumidity',
        'minHumidity',
        'avgEsE',
        'minEsE',
        'sunshineHours',
        'totalCloudCover',
        'lowCloudCover',
        'precipitation',
        'maxWindSpeed',
        'classAEvaporation',
        'avgWindSpeed2m',
        'avgSoilTemp5cm',
        'avgSoilTemp10cm',
        'avgSoilTemp20cm',
        'avgSoilTemp50cm',
        'fieldSoilTemp5cm',
        'fieldSoilTemp10cm',
        'logEvaporation',
        'dew',
        'fog',
        'hail',
        'sandstorm',
        'observerNotes',
        'responsibilityAgreement',
      ]));
    });

    test('hourly climate catalogue preserves all legacy field identifiers', () {
      final ids = ObservationFieldCatalogs.hourlyclimate
          .map((field) => field.id)
          .toList(growable: false);

      expect(ids, orderedEquals([
        'utcTime',
        'dryTemp',
        'wetTemp',
        'relativeHumidity',
        'vaporPressure',
        'dewPoint',
        'windDirection',
        'windSpeed',
        'avgWindDirection',
        'avgWindSpeed',
        'totalCloudCover',
        'observerNotes',
        'responsibilityAgreement',
      ]));
    });
  });
}
