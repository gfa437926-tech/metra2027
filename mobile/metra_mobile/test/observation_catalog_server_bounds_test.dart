import 'package:flutter_test/flutter_test.dart';
import 'package:metra_mobile/core/catalog/observation_field_catalogs.dart';
import 'package:metra_mobile/core/widgets/metra_observation_form.dart';

/// Guards client catalogue bounds against the authoritative .NET validators
/// (DailyObservationValidator / HourlyObservationValidator). A looser client
/// bound would accept values the server rejects after network round-trip.
void main() {
  MetraObservationField field(List<MetraObservationField> catalog, String id) =>
      catalog.firstWhere((f) => f.id == id);

  test('daily minHumidity maximum matches server two-digit domain (0-99)', () {
    final f = field(ObservationFieldCatalogs.daily, 'minHumidity');
    expect(f.kind, MetraFieldKind.integer);
    expect(f.minimum, 0);
    expect(f.maximum, 99);
  });

  test('daily maxGustSpeed is integer 0-36 matching server codes', () {
    final f = field(ObservationFieldCatalogs.daily, 'maxGustSpeed');
    expect(f.kind, MetraFieldKind.integer);
    expect(f.minimum, 0);
    expect(f.maximum, 36);
  });

  test('daily humidity/gust time fields are decimal 0-23.9', () {
    for (final id in ['maxGustTime', 'maxHumidityTime', 'minHumidityTime']) {
      final f = field(ObservationFieldCatalogs.daily, id);
      expect(f.kind, MetraFieldKind.decimal, reason: id);
      expect(f.minimum, 0, reason: id);
      expect(f.maximum, 23.9, reason: id);
    }
  });

  test('hourly cover and pressureShape are constrained to 0-8 choices', () {
    for (final id in ['cover12', 'cover123', 'pressureShape']) {
      final f = field(ObservationFieldCatalogs.hourly, id);
      expect(f.kind, MetraFieldKind.choice, reason: id);
      expect(
        f.choices,
        ['0', '1', '2', '3', '4', '5', '6', '7', '8'],
        reason: id,
      );
    }
  });
}
