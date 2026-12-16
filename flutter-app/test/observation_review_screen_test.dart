import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:metra_mobile/core/api/metra_api_client.dart';
import 'package:metra_mobile/features/observations/observation_review_screen.dart';

void main() {
  const stationId = '11111111-1111-4111-8111-111111111111';

  StationCapabilities capabilities({
    bool review = true,
    bool approve = true,
    bool returnForCorrection = true,
    bool submit = true,
  }) => StationCapabilities(
    stationId: stationId,
    values: {
      'observation.review': review,
      'observation.approve': approve,
      'observation.return_for_correction': returnForCorrection,
      'observation.submit': submit,
    },
  );

  MetraApiClient buildApi({
    required List<Map<String, dynamic>> review,
    required List<Map<String, dynamic>> returned,
  }) {
    return MetraApiClient(
      baseUrl: 'https://api.example.test',
      accessTokenProvider: () async => 'access-token',
      client: MockClient((request) async {
        final path = request.url.path;
        if (path.contains('/observations/returned')) {
          return http.Response(
            jsonEncode(returned),
            200,
            headers: {'content-type': 'application/json; charset=utf-8'},
          );
        }
        if (path.contains('/observations')) {
          return http.Response(
            jsonEncode(review),
            200,
            headers: {'content-type': 'application/json; charset=utf-8'},
          );
        }
        return http.Response('not found', 404);
      }),
    );
  }

  testWidgets('renders queue returned by the API', (tester) async {
    final api = buildApi(
      review: [
        {
          'id': '22222222-2222-4222-8222-222222222222',
          'station_id': stationId,
          'observation_type': 'daily',
          'observed_at': '2026-11-03T12:00:00Z',
          'status': 'submitted',
          'payload': <String, dynamic>{},
        }
      ],
      returned: <Map<String, dynamic>>[],
    );

    await tester.pumpWidget(MaterialApp(
      home: ObservationReviewScreen(api: api, stationId: stationId, capabilities: capabilities()),
    ));
    await tester.pumpAndSettle();
    expect(find.text('مراجعة النشرات'), findsOneWidget);
    expect(find.text('نشرة يومية'), findsOneWidget);
    expect(find.text('طابور المراجعة'), findsOneWidget);
    api.close();
  });

  testWidgets('shows an empty state for an empty server queue', (tester) async {
    final api = buildApi(
      review: <Map<String, dynamic>>[],
      returned: <Map<String, dynamic>>[],
    );

    await tester.pumpWidget(MaterialApp(
      home: ObservationReviewScreen(api: api, stationId: stationId, capabilities: capabilities()),
    ));
    await tester.pumpAndSettle();
    expect(find.text('لا توجد نشرات بانتظار المراجعة'), findsOneWidget);
    api.close();
  });

  testWidgets('shows returned observations for resubmit', (tester) async {
    final api = buildApi(
      review: <Map<String, dynamic>>[],
      returned: [
        {
          'id': '33333333-3333-4333-8333-333333333333',
          'station_id': stationId,
          'observation_type': 'hourly',
          'observed_at': '2026-11-03T13:00:00Z',
          'status': 'returned',
          'review_note': 'راجع درجة الحرارة',
          'payload': <String, dynamic>{'dry_temp': '20.0'},
        }
      ],
    );

    await tester.pumpWidget(MaterialApp(
      home: ObservationReviewScreen(api: api, stationId: stationId, capabilities: capabilities())
    ));
    await tester.pumpAndSettle();
    await tester.tap(find.text('مُرجَعة لي'));
    await tester.pumpAndSettle();
    expect(find.text('نشرة ساعية'), findsOneWidget);
    expect(find.text('تصحيح وإعادة التقديم'), findsOneWidget);
    api.close();
  });

  testWidgets('review-only permission shows the queue without approve or return actions', (tester) async {
    final api = buildApi(
      review: [
        {
          'id': '44444444-4444-4444-8444-444444444444',
          'station_id': stationId,
          'observation_type': 'hourly',
          'observed_at': '2026-11-03T14:00:00Z',
          'status': 'submitted',
          'payload': <String, dynamic>{},
        }
      ],
      returned: <Map<String, dynamic>>[],
    );

    await tester.pumpWidget(MaterialApp(
      home: ObservationReviewScreen(
        api: api,
        stationId: stationId,
        capabilities: capabilities(
          review: true,
          approve: false,
          returnForCorrection: false,
          submit: false,
        ),
      ),
    ));
    await tester.pumpAndSettle();

    expect(find.text('طابور المراجعة'), findsOneWidget);
    expect(find.text('اعتماد'), findsNothing);
    expect(find.text('إرجاع للتصحيح'), findsNothing);
    expect(find.text('مُرجَعة لي'), findsNothing);
    api.close();
  });

  testWidgets('approve-only reviewer sees approve but not return action', (tester) async {
    final api = buildApi(
      review: [
        {
          'id': '55555555-5555-4555-8555-555555555555',
          'station_id': stationId,
          'observation_type': 'daily',
          'observed_at': '2026-11-03T15:00:00Z',
          'status': 'submitted',
          'payload': <String, dynamic>{},
        }
      ],
      returned: <Map<String, dynamic>>[],
    );

    await tester.pumpWidget(MaterialApp(
      home: ObservationReviewScreen(
        api: api,
        stationId: stationId,
        capabilities: capabilities(
          review: false,
          approve: true,
          returnForCorrection: false,
          submit: false,
        ),
      ),
    ));
    await tester.pumpAndSettle();

    expect(find.text('اعتماد'), findsOneWidget);
    expect(find.text('إرجاع للتصحيح'), findsNothing);
    api.close();
  });

  testWidgets('submit-only observer sees only their returned observations', (tester) async {
    final api = buildApi(
      review: <Map<String, dynamic>>[],
      returned: [
        {
          'id': '66666666-6666-4666-8666-666666666666',
          'station_id': stationId,
          'observation_type': 'hourly',
          'observed_at': '2026-11-03T16:00:00Z',
          'status': 'returned',
          'review_note': 'أكمل البيانات',
          'payload': <String, dynamic>{},
        }
      ],
    );

    await tester.pumpWidget(MaterialApp(
      home: ObservationReviewScreen(
        api: api,
        stationId: stationId,
        capabilities: capabilities(
          review: false,
          approve: false,
          returnForCorrection: false,
          submit: true,
        ),
      ),
    ));
    await tester.pumpAndSettle();

    expect(find.text('مُرجَعة لي'), findsOneWidget);
    expect(find.text('طابور المراجعة'), findsNothing);
    expect(find.text('تصحيح وإعادة التقديم'), findsOneWidget);
    api.close();
  });
}

