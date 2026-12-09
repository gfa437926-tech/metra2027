import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:metra_mobile/core/api/metra_api_client.dart';
import 'package:metra_mobile/features/observations/observation_review_screen.dart';

void main() {
  const stationId = '11111111-1111-4111-8111-111111111111';

  testWidgets('renders queue returned by the API', (tester) async {
    final api = MetraApiClient(
      baseUrl: 'https://api.example.test',
      accessTokenProvider: () async => 'access-token',
      client: MockClient((_) async => http.Response(jsonEncode([
        {
          'id': '22222222-2222-4222-8222-222222222222',
          'station_id': stationId,
          'observation_type': 'daily',
          'observed_at': '2026-11-03T12:00:00Z',
          'status': 'submitted',
          'payload': {'temperature_c': 18}
        }
      ]), 200)),
    );

    await tester.pumpWidget(MaterialApp(
      home: ObservationReviewScreen(api: api, stationId: stationId),
    ));
    await tester.pumpAndSettle();
    expect(find.text('مراجعة النشرات'), findsOneWidget);
    expect(find.text('نشرة يومية'), findsOneWidget);
    expect(find.text('تفاصيل الرصد'), findsOneWidget);
    await tester.tap(find.text('تفاصيل الرصد'));
    await tester.pumpAndSettle();
    expect(find.text('temperature_c'), findsOneWidget);
    expect(find.text('18'), findsOneWidget);
    api.close();
  });

  testWidgets('shows an empty state for an empty server queue', (tester) async {
    final api = MetraApiClient(
      baseUrl: 'https://api.example.test',
      accessTokenProvider: () async => 'access-token',
      client: MockClient((_) async => http.Response('[]', 200)),
    );

    await tester.pumpWidget(MaterialApp(
      home: ObservationReviewScreen(api: api, stationId: stationId),
    ));
    await tester.pumpAndSettle();
    expect(find.text('لا توجد نشرات بانتظار المراجعة'), findsOneWidget);
    api.close();
  });
  testWidgets('disables duplicate review decisions while a request is pending', (tester) async {
    final decisionGate = Completer<http.Response>();
    var decisionCalls = 0;
    var queueCalls = 0;
    final api = MetraApiClient(
      baseUrl: 'https://api.example.test',
      accessTokenProvider: () async => 'access-token',
      client: MockClient((request) async {
        if (request.method == 'POST' && request.url.path.endsWith('/decision')) {
          decisionCalls++;
          return decisionGate.future;
        }
        if (request.method == 'GET' && request.url.path.endsWith('/observations')) {
          queueCalls++;
          return http.Response(jsonEncode(queueCalls == 1 ? [
            {
              'id': '22222222-2222-4222-8222-222222222222',
              'station_id': stationId,
              'observation_type': 'daily',
              'observed_at': '2026-11-03T12:00:00Z',
              'status': 'submitted',
              'payload': {}
            }
          ] : []), 200);
        }
        return http.Response('not found', 404);
      }),
    );

    await tester.pumpWidget(MaterialApp(
      home: ObservationReviewScreen(api: api, stationId: stationId),
    ));
    await tester.pumpAndSettle();

    await tester.tap(find.text('اعتماد').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('اعتماد').last);
    await tester.pump();

    expect(decisionCalls, 1);
    final reviewButton = find.widgetWithText(FilledButton, 'اعتماد');
    // The list contains one approval button per row; target the first row
    // explicitly rather than asking WidgetController.widget to resolve a
    // finder that can match multiple buttons.
    final firstReviewButton = reviewButton.first;
    expect(tester.widget<FilledButton>(firstReviewButton).onPressed, isNull);

    await tester.tap(firstReviewButton);
    await tester.pump();
    expect(decisionCalls, 1);

    decisionGate.complete(http.Response('', 200));
    await tester.pump();
    await tester.pumpAndSettle();
    expect(queueCalls, 2);
    expect(find.text('لا توجد نشرات بانتظار المراجعة'), findsOneWidget);
    api.close();
  });

  testWidgets('reloads review queue when the selected station changes', (tester) async {
    const nextStationId = '33333333-3333-4333-8333-333333333333';
    final requestedStations = <String>[];
    final api = MetraApiClient(
      baseUrl: 'https://api.example.test',
      accessTokenProvider: () async => 'access-token',
      client: MockClient((request) async {
        final match = RegExp(r'/stations/([^/]+)/observations').firstMatch(request.url.path);
        if (request.method != 'GET' || match == null) {
          return http.Response('not found', 404);
        }
        final requestedStation = match.group(1)!;
        requestedStations.add(requestedStation);
        final isNextStation = requestedStation == nextStationId;
        return http.Response(jsonEncode(isNextStation ? [
          {
            'id': '44444444-4444-4444-8444-444444444444',
            'station_id': nextStationId,
            'observation_type': 'hourly',
            'observed_at': '2026-11-03T13:00:00Z',
            'status': 'submitted',
            'payload': {}
          }
        ] : []), 200);
      }),
    );

    await tester.pumpWidget(MaterialApp(
      home: ObservationReviewScreen(api: api, stationId: stationId),
    ));
    await tester.pumpAndSettle();
    expect(find.text('لا توجد نشرات بانتظار المراجعة'), findsOneWidget);

    await tester.pumpWidget(MaterialApp(
      home: ObservationReviewScreen(api: api, stationId: nextStationId),
    ));
    await tester.pumpAndSettle();

    expect(requestedStations, [stationId, nextStationId]);
    expect(find.text('نشرة ساعية'), findsOneWidget);
    api.close();
  });

  testWidgets('ignores an old station decision response after station switch', (tester) async {
    const nextStationId = '33333333-3333-4333-8333-333333333333';
    final decisionGate = Completer<http.Response>();
    var nextStationQueueCalls = 0;
    final api = MetraApiClient(
      baseUrl: 'https://api.example.test',
      accessTokenProvider: () async => 'access-token',
      client: MockClient((request) async {
        final match = RegExp(r'/stations/([^/]+)/observations').firstMatch(request.url.path);
        if (request.method == 'POST' && request.url.path.endsWith('/decision')) {
          return decisionGate.future;
        }
        if (request.method == 'GET' && match != null) {
          if (match.group(1) == nextStationId) {
            nextStationQueueCalls++;
            return http.Response(jsonEncode([
              {
                'id': '55555555-5555-4555-8555-555555555555',
                'station_id': nextStationId,
                'observation_type': 'hourly',
                'observed_at': '2026-11-03T13:00:00Z',
                'status': 'submitted',
                'payload': {}
              }
            ]), 200);
          }
          return http.Response(jsonEncode([
            {
              'id': '22222222-2222-4222-8222-222222222222',
              'station_id': stationId,
              'observation_type': 'daily',
              'observed_at': '2026-11-03T12:00:00Z',
              'status': 'submitted',
              'payload': {}
            }
          ]), 200);
        }
        return http.Response('not found', 404);
      }),
    );

    await tester.pumpWidget(MaterialApp(
      home: ObservationReviewScreen(api: api, stationId: stationId),
    ));
    await tester.pumpAndSettle();
    await tester.tap(find.text('اعتماد').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('اعتماد').last);
    await tester.pump();

    await tester.pumpWidget(MaterialApp(
      home: ObservationReviewScreen(api: api, stationId: nextStationId),
    ));
    await tester.pumpAndSettle();
    expect(find.text('نشرة ساعية'), findsOneWidget);

    decisionGate.complete(http.Response('', 200));
    await tester.pump();
    await tester.pumpAndSettle();

    expect(nextStationQueueCalls, 1);
    expect(find.text('نشرة ساعية'), findsOneWidget);
    expect(find.text('تم إرسال قرار المراجعة'), findsNothing);
    api.close();
  });

  testWidgets('does not submit an old station row after station changes during confirmation', (tester) async {
    const nextStationId = '33333333-3333-4333-8333-333333333333';
    var decisionCalls = 0;
    final api = MetraApiClient(
      baseUrl: 'https://api.example.test',
      accessTokenProvider: () async => 'access-token',
      client: MockClient((request) async {
        if (request.method == 'POST' && request.url.path.endsWith('/decision')) {
          decisionCalls++;
          return http.Response('', 200);
        }
        if (request.method == 'GET' && request.url.path.endsWith('/observations')) {
          return http.Response(jsonEncode(request.url.path.contains(nextStationId) ? [] : [
            {
              'id': '22222222-2222-4222-8222-222222222222',
              'station_id': stationId,
              'observation_type': 'daily',
              'observed_at': '2026-11-03T12:00:00Z',
              'status': 'submitted',
              'payload': {}
            }
          ]), 200);
        }
        return http.Response('not found', 404);
      }),
    );

    await tester.pumpWidget(MaterialApp(
      home: ObservationReviewScreen(api: api, stationId: stationId),
    ));
    await tester.pumpAndSettle();
    await tester.tap(find.text('اعتماد').first);
    await tester.pumpAndSettle();
    expect(find.text('هل تريد اعتماد هذه النشرة؟'), findsOneWidget);

    // The confirmation belongs to the old row, even though the host changes
    // the selected station before the operator confirms it.
    await tester.pumpWidget(MaterialApp(
      home: ObservationReviewScreen(api: api, stationId: nextStationId),
    ));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'اعتماد').last);
    await tester.pumpAndSettle();

    expect(decisionCalls, 0);
    expect(find.text('لا توجد نشرات بانتظار المراجعة'), findsOneWidget);
    api.close();
  });


}
