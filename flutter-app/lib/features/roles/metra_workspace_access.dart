/// Interprets the server-returned effective access context for UI visibility.
/// It never grants access; every API operation is independently authorized.
class MetraWorkspaceAccess {
  MetraWorkspaceAccess(Map<String, dynamic> context)
      : accountState = context['account_state']?.toString() ?? 'unknown',
        authorityScopes = _readScopes(context['authority_scopes']),
        stationScopes = _readScopes(context['station_scopes']);

  final String accountState;
  final List<Map<String, dynamic>> authorityScopes;
  final List<Map<String, dynamic>> stationScopes;

  static List<Map<String, dynamic>> _readScopes(dynamic value) {
    if (value is! List) return const [];
    return value
        .whereType<Map>()
        .map((item) => Map<String, dynamic>.from(item))
        .toList(growable: false);
  }

  static Set<String> _permissions(List<Map<String, dynamic>> scopes) => {
        for (final scope in scopes)
          if (scope['permissions'] is List)
            for (final permission in scope['permissions'] as List)
              if (permission is String && permission.isNotEmpty) permission,
      };

  Set<String> get stationPermissions => _permissions(stationScopes);
  Set<String> get authorityPermissions => _permissions(authorityScopes);
  Set<String> get allPermissions => {
        ...stationPermissions,
        ...authorityPermissions,
      };

  Set<String> get allowedStationIds => {
        for (final scope in stationScopes)
          if (scope['station_id'] is String) scope['station_id'] as String,
      };

  Set<String> get authorityIds => {
        for (final scope in authorityScopes)
          if (scope['authority_id'] is String) scope['authority_id'] as String,
        for (final scope in stationScopes)
          if (scope['authority_id'] is String) scope['authority_id'] as String,
      };

  String? get primaryAuthorityId =>
      authorityIds.isEmpty ? null : authorityIds.first;

  bool canUseStation(String stationId) => allowedStationIds.contains(stationId);

  bool get canCreateObservations =>
      stationPermissions.contains('observation.create');

  bool get canReviewObservations => stationPermissions.any((permission) =>
      permission == 'observation.review' ||
      permission == 'observation.approve' ||
      permission == 'observation.return_for_correction');

  bool get canReviewStationRegistrations =>
      stationPermissions.contains('registrations.station.approve');

  bool get canReviewSystemRegistrations =>
      allPermissions.contains('registrations.system.approve');

  bool get canManageStationUsers =>
      stationPermissions.contains('users.station.manage');

  bool get canViewStationAudit =>
      stationPermissions.contains('users.station.view');

  bool get canReviewAuthorityAccess =>
      authorityPermissions.contains('authority.access.review') ||
      authorityPermissions.contains('authority.access.revoke');

  bool get canReviewStationCatalogue =>
      authorityPermissions.contains('stations.catalogue.review');

  bool get canViewReports =>
      allPermissions.contains('reports.view') ||
      allPermissions.contains('analytics.view');

  bool get canUseForecasting =>
      allPermissions.contains('forecasting.view');

  bool get canUseMaintenance =>
      allPermissions.contains('maintenance.manage') ||
      allPermissions.contains('maintenance.report.create');

  bool get canUseClimatol =>
      allPermissions.contains('climatol.run');

  bool get canUseAi =>
      allPermissions.contains('ai.analyze');

  bool get canUseAftn =>
      allPermissions.contains('aftn.send') ||
      allPermissions.contains('aftn.receive');
}
