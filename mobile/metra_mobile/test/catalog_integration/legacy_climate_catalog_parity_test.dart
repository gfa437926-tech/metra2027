import 'package:flutter_test/flutter_test.dart';
import 'package:metra_mobile/core/catalog/observation_field_catalogs.dart';

void main() {
  group('legacy observation catalogue field parity', () {
    test('hourly observation catalogue preserves all 36 field identifiers', () {
      final ids = ObservationFieldCatalogs.hourly
          .map((field) => field.id)
          .toList(growable: false);
      expect(ids, orderedEquals([
        'currentDate', 'currentTime', 'utcTime', 'dryTemp', 'wetTemp',
        'stationPressure', 'seaLevelPressure', 'pressureSlope', 'pressureShape',
        'relativeHumidity', 'vaporPressure', 'dewPoint', 'vaporPressureDiff',
        'windDirection', 'windSpeed', 'avgWindDirection', 'avgWindSpeed',
        'visibility', 'currentWeather', 'pastWeather', 'precipitationAmount',
        'totalCloudCover', 'cloud1Amount', 'cloud1Type', 'cloud1Height',
        'cloud2Amount', 'cloud2Type', 'cloud2Height', 'cloud3Amount',
        'cloud3Type', 'cloud3Height', 'cloud4Amount', 'cover12', 'cover123',
        'observerNotes', 'responsibilityAgreement',
      ]));
    });

    test('daily observation catalogue preserves all 32 field identifiers', () {
      final ids = ObservationFieldCatalogs.daily
          .map((field) => field.id)
          .toList(growable: false);
      expect(ids, orderedEquals([
        'currentDate', 'report24h', 'report06UTC', 'report18UTC', 'minTemp',
        'maxTemp', 'precipitation', 'snowThickness', 'precipitationTrace',
        'thunderstorm', 'hail', 'snow', 'rain', 'frost', 'fog', 'mist',
        'dustStorm', 'blowingDust', 'haze', 'stormyWind', 'evaporation',
        'sunshineDuration', 'sunshinePercentage', 'maxGustSpeed',
        'maxGustDirection', 'maxGustTime', 'maxHumidity', 'maxHumidityTime',
        'minHumidity', 'minHumidityTime', 'observerNotes',
        'responsibilityAgreement',
      ]));
    });

    test('agricultural catalogue preserves all 31 field identifiers', () {
      final ids = ObservationFieldCatalogs.agricultural
          .map((field) => field.id)
          .toList(growable: false);
      expect(ids, orderedEquals([
        'reportDate', 'avgAirTemp', 'maxAirTemp', 'minAirTemp', 'minTemp2m',
        'maxSoilSurfaceTemp', 'minSoilSurfaceTemp', 'avgHumidity',
        'minHumidity', 'avgEsE', 'minEsE', 'sunshineHours', 'totalCloudCover',
        'lowCloudCover', 'precipitation', 'maxWindSpeed', 'classAEvaporation',
        'avgWindSpeed2m', 'avgSoilTemp5cm', 'avgSoilTemp10cm',
        'avgSoilTemp20cm', 'avgSoilTemp50cm', 'fieldSoilTemp5cm',
        'fieldSoilTemp10cm', 'logEvaporation', 'dew', 'fog', 'hail',
        'sandstorm', 'observerNotes', 'responsibilityAgreement',
      ]));
    });

    test('hourly climate catalogue preserves all 13 field identifiers', () {
      final ids = ObservationFieldCatalogs.hourlyclimate
          .map((field) => field.id)
          .toList(growable: false);
      expect(ids, orderedEquals([
        'utcTime', 'dryTemp', 'wetTemp', 'relativeHumidity', 'vaporPressure',
        'dewPoint', 'windDirection', 'windSpeed', 'avgWindDirection',
        'avgWindSpeed', 'totalCloudCover', 'observerNotes',
        'responsibilityAgreement',
      ]));
    });
  });
}
