import 'package:flutter_test/flutter_test.dart';
import 'package:metra_mobile/core/catalog/observation_field_catalogs.dart';
import 'package:metra_mobile/core/widgets/metra_observation_form.dart';

void main() {
  const catalogs = <String, List<MetraObservationField>>{
    'hourly': ObservationFieldCatalogs.hourly,
    'daily': ObservationFieldCatalogs.daily,
    'agricultural': ObservationFieldCatalogs.agricultural,
    'hourlyclimate': ObservationFieldCatalogs.hourlyclimate,
    'rainfall': ObservationFieldCatalogs.rainfall,
    'soil': ObservationFieldCatalogs.soil,
    'faultequipment': ObservationFieldCatalogs.faultequipment,
    'faulttelecom': ObservationFieldCatalogs.faulttelecom,
    'faultit': ObservationFieldCatalogs.faultit,
  };

  for (final entry in catalogs.entries) {
    group('${entry.key} field catalogue integrity', () {
      final fields = entry.value;

      test('has unique, non-empty field IDs and labels', () {
        final ids = fields.map((field) => field.id).toList();
        expect(ids, isNotEmpty);
        expect(ids.toSet().length, ids.length,
            reason: 'Duplicate field IDs make form values ambiguous.');
        for (final field in fields) {
          expect(field.id.trim(), isNotEmpty);
          expect(field.label.trim(), isNotEmpty, reason: field.id);
        }
      });

      test('has valid length and numeric bounds', () {
        for (final field in fields) {
          expect(field.minLength, greaterThanOrEqualTo(0), reason: field.id);
          expect(field.maxLength, greaterThanOrEqualTo(field.minLength),
              reason: field.id);
          if (field.minimum != null && field.maximum != null) {
            expect(field.minimum!, lessThanOrEqualTo(field.maximum!),
                reason: field.id);
          }
        }
      });

      test('conditional fields reference an existing controller', () {
        final ids = fields.map((field) => field.id).toSet();
        for (final field in fields) {
          final dependency = field.visibleWhenField;
          if (dependency == null) continue;
          expect(ids, contains(dependency), reason: field.id);
          expect(field.visibleWhenValues, isNotEmpty, reason: field.id);
        }
      });

      test('dependent choice maps do not contain empty branches', () {
        for (final field in fields) {
          for (final branch in field.choicesByDependency.entries) {
            expect(branch.key.trim(), isNotEmpty, reason: field.id);
            expect(branch.value, isNotEmpty,
                reason: '${field.id} / ${branch.key}');
            expect(branch.value.toSet().length, branch.value.length,
                reason: '${field.id} / ${branch.key} has duplicate choices');
          }
        }
      });
    });
  }
}
