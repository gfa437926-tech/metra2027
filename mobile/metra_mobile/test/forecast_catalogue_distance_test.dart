import 'package:flutter_test/flutter_test.dart';
import 'package:metra_mobile/features/forecast_centres/forecast_catalogue_distance.dart';

void main() {
  test('returns null when coordinates are incomplete or out of range', () {
    expect(
      forecastCatalogueDistanceKm(
        latitudeA: null,
        longitudeA: 44,
        latitudeB: 33,
        longitudeB: 44,
      ),
      isNull,
    );
    expect(
      forecastCatalogueDistanceKm(
        latitudeA: 91,
        longitudeA: 44,
        latitudeB: 33,
        longitudeB: 44,
      ),
      isNull,
    );
    expect(
      forecastCatalogueDistanceKm(
        latitudeA: 33,
        longitudeA: 44,
        latitudeB: 33,
        longitudeB: 181,
      ),
      isNull,
    );
  });

  test('zero distance for the same point', () {
    final d = forecastCatalogueDistanceKm(
      latitudeA: 33.5,
      longitudeA: 36.3,
      latitudeB: 33.5,
      longitudeB: 36.3,
    );
    expect(d, isNotNull);
    expect(d!, closeTo(0, 1e-6));
  });

  test('known short haversine distance is positive and bounded', () {
    // Roughly Damascus (33.51, 36.29) to nearby point ~0.1 deg lat.
    final d = forecastCatalogueDistanceKm(
      latitudeA: 33.51,
      longitudeA: 36.29,
      latitudeB: 33.61,
      longitudeB: 36.29,
    );
    expect(d, isNotNull);
    // ~11.1 km per 0.1 deg latitude
    expect(d!, greaterThan(10));
    expect(d, lessThan(13));
  });
}
