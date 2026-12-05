import '../widgets/metra_observation_form.dart';

/// Flutter definitions mapped to the approved 174-row catalogue in PR #53.
/// Empty numeric bounds and unprovided select options intentionally stay unset.
class ObservationFieldCatalogs {
  const ObservationFieldCatalogs._();

  static const List<MetraObservationField> hourly = [
    MetraObservationField(
      catalogId: 'FLD-HOURLY-001',
      id: 'currentDate',
      label: 'التاريخ (ميلادي)',
    ),
  ];
}
