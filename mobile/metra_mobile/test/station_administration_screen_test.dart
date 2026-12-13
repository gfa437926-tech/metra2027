import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:flutter/material.dart';
import 'package:metra_mobile/core/api/metra_api_client.dart';
import 'package:metra_mobile/features/admin/station_administration_screen.dart';
import 'package:metra_mobile/features/stations/station_directory_screen.dart';

void main() {
  const stationId = '11111111-1111-4111-8111-111111111111';
  const requestId = '33333333-3333-4333-8333-333333333333';

  Map<String, dynamic> registrationRequest() => {
    'id': requestId,
    'full_name': 'مراقب تجريبي',
    'requested_role_code': 'observer',
    'status': 'pending',
    'email': 'observer@example.test',
  };

  MetraApiClient apiWith(MockClientHandler handler) => MetraApiClient(
    baseUrl: 'https://api.example.test',
    accessTokenProvider: () async => 'access-token',
    client: MockClient(handler),
  );

  /// http.Response(String) encodes latin1; Arabic JSON must use utf8 body bytes.
  http.Response jsonOk(Object body) => http.Response.bytes(
    utf8.encode(jsonEncode(body)),
    200,
    headers: const {'content-type': 'application/json; charset=utf-8'},
  );

  http.Response emptyList() => http.Response('[]', 200);

  testWidgets('renders station overview and four operational tabs in RTL shell', (tester) async {
    final api = apiWith((_) async => emptyList());
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: StationAdministrationScreen(api: api, stationId: stationId),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('ملخص المحطة'), findsOneWidget);
    expect(find.text('مستخدمو المحطة'), findsOneWidget);
    expect(find.text('طلبات التسجيل'), findsOneWidget);
    expect(find.text('أرصاد للمراجعة'), findsOneWidget);
    expect(find.text('سجل التدقيق'), findsOneWidget);
    api.close();
  });


  testWidgets('assignable roles can be retried after a transient failure', (
    tester,
  ) async {
    var roleRequests = 0;
    final api = apiWith((request) async {
      if (request.url.path.endsWith('/assignable-roles')) {
        roleRequests++;
        if (roleRequests == 1) return http.Response('temporarily unavailable', 503);
        return jsonOk([
          {'role_code': 'observer', 'name_ar': 'راصد'},
        ]);
      }
      return emptyList();
    });

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: StationAdministrationScreen(api: api, stationId: stationId),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('مستخدمو المحطة'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('تحميل الأدوار'));
    await tester.pumpAndSettle();
    expect(roleRequests, 1);
    expect(find.textContaining('503'), findsNothing);

    await tester.tap(find.text('تحميل الأدوار'));
    await tester.pumpAndSettle();
    expect(roleRequests, 2);
    expect(find.textContaining('observer'), findsWidgets);
    api.close();
  });

  testWidgets('role loading becomes available after switching stations mid-request', (
    tester,
  ) async {
    const nextStationId = '22222222-2222-4222-8222-222222222222';
    final firstResponse = Completer<http.Response>();
    var roleRequests = 0;
    final api = apiWith((request) async {
      if (request.url.path.endsWith('/assignable-roles')) {
        roleRequests++;
        if (roleRequests == 1) return firstResponse.future;
        return jsonOk([
          {'role_code': 'observer', 'name_ar': 'راصد'},
        ]);
      }
      return emptyList();
    });

    Widget buildScreen(String id) => MaterialApp(
      home: Scaffold(
        body: StationAdministrationScreen(api: api, stationId: id),
      ),
    );

    await tester.pumpWidget(buildScreen(stationId));
    await tester.pumpAndSettle();
    await tester.tap(find.text('مستخدمو المحطة'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('تحميل الأدوار'));
    await tester.pump();
    expect(roleRequests, 1);

    await tester.pumpWidget(buildScreen(nextStationId));
    await tester.pumpAndSettle();
    firstResponse.complete(emptyList());
    await tester.pumpAndSettle();

    await tester.tap(find.text('تحميل الأدوار'));
    await tester.pumpAndSettle();
    expect(roleRequests, 2);
    expect(find.textContaining('observer'), findsWidgets);
    api.close();
  });

  testWidgets('station overview counts only records returned for that station',
      (tester) async {
    final api = apiWith((request) async {
      if (request.url.path.contains('registration-requests')) {
        return jsonOk([registrationRequest()]);
      }
      if (request.url.path.contains('/users')) {
        return jsonOk([
          {'id': 'user-1', 'name': 'مستخدم 1'},
          {'id': 'user-2', 'name': 'مستخدم 2'},
        ]);
      }
      if (request.url.path.contains('/observations')) {
        return jsonOk([]);
      }
      if (request.url.path.contains('/audit')) {
        return jsonOk([{'id': 'audit-1'}]);
      }
      return emptyList();
    });
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: StationAdministrationScreen(api: api, stationId: stationId),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('ملخص المحطة المحددة'), findsOneWidget);
    expect(find.text('عدد مستخدمي المحطة'), findsOneWidget);
    expect(find.text('طلبات التسجيل المفتوحة'), findsOneWidget);
    expect(find.text('رصدات بانتظار المراجعة'), findsOneWidget);
    expect(find.text('سجلات التدقيق'), findsOneWidget);
    expect(find.textContaining('للمحطة المختارة فقط'), findsOneWidget);
    api.close();
  });

  testWidgets('registration queue shows approve and reject actions', (
    tester,
  ) async {
    final api = apiWith((request) async {
      if (request.url.path.contains('registration-requests')) {
        return jsonOk([registrationRequest()]);
      }
      return emptyList();
    });
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: StationAdministrationScreen(api: api, stationId: stationId),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('طلبات التسجيل'));
    await tester.pumpAndSettle();
    expect(find.text('مراقب تجريبي'), findsOneWidget);
    expect(find.text('اعتماد'), findsOneWidget);
    expect(find.text('رفض'), findsOneWidget);
    api.close();
  });

  testWidgets('registration list 403 shows operator permission message', (
    tester,
  ) async {
    final api = apiWith((request) async {
      if (request.url.path.contains('registration-requests')) {
        return http.Response('forbidden', 403);
      }
      return emptyList();
    });
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: StationAdministrationScreen(api: api, stationId: stationId),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('طلبات التسجيل'));
    await tester.pumpAndSettle();
    expect(find.textContaining('صلاحية'), findsOneWidget);
    api.close();
  });

  testWidgets('observations tab maps queue load 403 via presenter', (
    tester,
  ) async {
    final api = apiWith((request) async {
      if (request.url.path.contains('/observations')) {
        return http.Response('forbidden', 403);
      }
      return emptyList();
    });
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: StationAdministrationScreen(api: api, stationId: stationId),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('أرصاد للمراجعة'));
    await tester.pumpAndSettle();
    expect(find.textContaining('صلاحية'), findsOneWidget);
    api.close();
  });

  testWidgets(
    'approve registration posts decision and shows success snackbar',
    (tester) async {
      var decisionBodies = <String>[];
      final api = apiWith((request) async {
        if (request.method == 'POST' &&
            request.url.path.contains('/decision')) {
          decisionBodies.add(request.body);
          return http.Response('{}', 200);
        }
        if (request.url.path.contains('registration-requests')) {
          return jsonOk([registrationRequest()]);
        }
        return emptyList();
      });
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: StationAdministrationScreen(api: api, stationId: stationId),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('طلبات التسجيل'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('اعتماد'));
      await tester.pumpAndSettle();
      expect(find.text('اعتماد طلب التسجيل'), findsOneWidget);
      await tester.tap(find.widgetWithText(FilledButton, 'تأكيد'));
      await tester.pumpAndSettle();
      expect(decisionBodies, hasLength(1));
      expect(decisionBodies.single, contains('approve'));
      expect(find.textContaining('تم إرسال قرار المراجعة'), findsOneWidget);
      api.close();
    },
  );

  testWidgets('reject registration requires reason before posting', (
    tester,
  ) async {
    var decisionBodies = <String>[];
    final api = apiWith((request) async {
      if (request.method == 'POST' && request.url.path.contains('/decision')) {
        decisionBodies.add(request.body);
        return http.Response('{}', 200);
      }
      if (request.url.path.contains('registration-requests')) {
        return jsonOk([registrationRequest()]);
      }
      return emptyList();
    });
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: StationAdministrationScreen(api: api, stationId: stationId),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('طلبات التسجيل'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('رفض'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'تأكيد'));
    await tester.pumpAndSettle();
    expect(decisionBodies, isEmpty);
    expect(find.textContaining('سبب الرفض'), findsWidgets);

    await tester.enterText(find.descendant(of: find.byType(AlertDialog), matching: find.byType(TextField)), 'بيانات غير مكتملة');
    await tester.tap(find.widgetWithText(FilledButton, 'تأكيد'));
    await tester.pumpAndSettle();
    expect(decisionBodies, hasLength(1));
    expect(decisionBodies.single, contains('reject'));
    expect(decisionBodies.single, contains('بيانات غير مكتملة'));
    api.close();
  });

  testWidgets('registration decision 403 uses registrationDecisionMessage', (
    tester,
  ) async {
    final api = apiWith((request) async {
      if (request.method == 'POST') {
        return http.Response('forbidden', 403);
      }
      if (request.url.path.contains('registration-requests')) {
        return jsonOk([registrationRequest()]);
      }
      return emptyList();
    });
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: StationAdministrationScreen(api: api, stationId: stationId),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('طلبات التسجيل'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('اعتماد'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'تأكيد'));
    await tester.pumpAndSettle();
    expect(find.textContaining('صلاحية'), findsOneWidget);
    expect(find.text('مراقب تجريبي'), findsOneWidget);
    api.close();
  });

  testWidgets(
    'station switch while registration dialog is open drops stale action',
    (tester) async {
      const otherStationId = '44444444-4444-4444-8444-444444444444';
      var decisionCalls = 0;
      final getPaths = <String>[];
      final api = apiWith((request) async {
        if (request.method == 'POST' &&
            request.url.path.contains('/decision')) {
          decisionCalls++;
          return http.Response('{}', 200);
        }
        if (request.method == 'GET') {
          getPaths.add(request.url.path);
        }
        if (request.url.path.contains('registration-requests')) {
          return jsonOk([registrationRequest()]);
        }
        return emptyList();
      });

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: StationAdministrationScreen(api: api, stationId: stationId),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('طلبات التسجيل'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('اعتماد'));
      await tester.pumpAndSettle();
      expect(find.text('اعتماد طلب التسجيل'), findsOneWidget);

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: StationAdministrationScreen(
              api: api,
              stationId: otherStationId,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'تأكيد'));
      await tester.pumpAndSettle();

      expect(decisionCalls, 0);
      expect(getPaths.any((path) => path.contains(otherStationId)), isTrue);
      api.close();
    },
  );

  testWidgets(
    'API replacement while registration dialog is open drops stale action',
    (tester) async {
      var firstDecisionCalls = 0;
      var secondDecisionCalls = 0;
      final firstApi = apiWith((request) async {
        if (request.method == 'POST' && request.url.path.contains('/decision')) {
          firstDecisionCalls++;
          return http.Response('{}', 200);
        }
        if (request.url.path.contains('registration-requests')) {
          return jsonOk([registrationRequest()]);
        }
        return emptyList();
      });
      final secondApi = apiWith((request) async {
        if (request.method == 'POST' && request.url.path.contains('/decision')) {
          secondDecisionCalls++;
          return http.Response('{}', 200);
        }
        if (request.url.path.contains('registration-requests')) {
          return jsonOk([registrationRequest()]);
        }
        return emptyList();
      });

      Widget buildScreen(MetraApiClient api) => MaterialApp(
        home: Scaffold(
          body: StationAdministrationScreen(api: api, stationId: stationId),
        ),
      );

      await tester.pumpWidget(buildScreen(firstApi));
      await tester.pumpAndSettle();
      await tester.tap(find.text('طلبات التسجيل'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('اعتماد'));
      await tester.pumpAndSettle();
      expect(find.text('اعتماد طلب التسجيل'), findsOneWidget);

      await tester.pumpWidget(buildScreen(secondApi));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'تأكيد'));
      await tester.pumpAndSettle();

      expect(firstDecisionCalls, 0);
      expect(secondDecisionCalls, 0);
      firstApi.close();
      secondApi.close();
    },
  );

  testWidgets('concurrent registration approve only posts once', (
    tester,
  ) async {
    final gate = Completer<void>();
    var decideCalls = 0;
    final api = apiWith((request) async {
      if (request.method == 'POST' && request.url.path.contains('/decision')) {
        decideCalls++;
        await gate.future;
        return http.Response('{}', 200);
      }
      if (request.url.path.contains('registration-requests')) {
        return jsonOk([registrationRequest()]);
      }
      return emptyList();
    });
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: StationAdministrationScreen(api: api, stationId: stationId),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('طلبات التسجيل'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('اعتماد'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'تأكيد'));
    await tester.pump();

    expect(find.text('جارٍ...'), findsOneWidget);
    await tester.tap(find.text('رفض'), warnIfMissed: false);
    await tester.pump();
    expect(decideCalls, 1);

    gate.complete();
    await tester.pumpAndSettle();
    expect(decideCalls, 1);
    api.close();
  });

  testWidgets('station directory reloads when its API client is replaced', (
    tester,
  ) async {
    const firstId = '11111111-1111-4111-8111-111111111111';
    const secondId = '22222222-2222-4222-8222-222222222222';
    MetraApiClient directoryApi(String id, String name) => MetraApiClient(
      baseUrl: 'https://api.example.test',
      accessTokenProvider: () async => 'access-token',
      client: MockClient((request) async {
        if (request.url.path != '/api/v1/stations') {
          return http.Response('not found', 404);
        }
        return jsonOk([
          {
            'id': id,
            'name_ar': name,
            'name_en': 'Station',
            'local_station_code': 'ST-01',
            'station_type': 'automatic',
            'operational_status': 'active',
            'approval_status': 'approved',
            'is_demo': false,
          },
        ]);
      }),
    );

    final firstApi = directoryApi(firstId, 'محطة أولى');
    final secondApi = directoryApi(secondId, 'محطة ثانية');
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SizedBox(
            height: 700,
            child: StationDirectoryScreen(api: firstApi),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('القائمة'));
    await tester.pumpAndSettle();
    expect(find.text('محطة أولى'), findsOneWidget);
    final stationSubtitle = tester.widget<Text>(find.textContaining('ST-01'));
    expect(stationSubtitle.data, contains('\n'));

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SizedBox(
            height: 700,
            child: StationDirectoryScreen(api: secondApi),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('محطة ثانية'), findsOneWidget);
    expect(find.text('محطة أولى'), findsNothing);
    firstApi.close();
    secondApi.close();
  });
}
