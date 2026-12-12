import 'package:admin_app/blocs/access_bloc.dart';
import 'package:admin_app/blocs/auth_bloc.dart';
import 'package:admin_app/blocs/workspace_bloc.dart';
import 'package:admin_app/screens/more/activity_log_screen.dart';
import 'package:admin_app/screens/more/reports_screen.dart';
import 'package:admin_app/screens/more/more_screen.dart';
import 'package:admin_app/screens/properties/rooms_screen.dart';
import 'package:admin_app/services.dart';
import 'package:dio/dio.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pgms_core/pgms_core.dart';

import 'support/fake_api.dart';

/// Builds services over a recording adapter so tests can assert the query
/// string each screen sends, then pumps [child] with the blocs these screens
/// read.
Future<FakeAdapter> pumpScreen(
  WidgetTester tester, {
  required Map<String, Object?> routes,
  required Widget child,
}) async {
  // A tall surface keeps every long list on-screen so finders do not need to scroll.
  tester.view.physicalSize = const Size(1000, 3000);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);

  final adapter = FakeAdapter(routes);
  final store = MemoryTokenStore(accessToken: 'test-token', refreshToken: 'test-refresh');
  final client = ApiClient(
    baseUrl: 'http://localhost/api/v1',
    tokenStore: store,
    dio: Dio()..httpClientAdapter = adapter,
  );
  final services = AppServices(client: client, tokenStore: store);

  await tester.pumpWidget(
    ServicesScope(
      services: services,
      child: MultiRepositoryProvider(
        providers: [
          RepositoryProvider<AppServices>.value(value: services),
          RepositoryProvider<AuthRepository>.value(value: services.auth),
          RepositoryProvider<PropertyRepository>.value(value: services.properties),
          RepositoryProvider<DashboardRepository>.value(value: services.dashboard),
          RepositoryProvider<AccessRepository>.value(value: services.access),
        ],
        child: MultiBlocProvider(
          providers: [
            BlocProvider(create: (_) => AuthBloc(services)),
            BlocProvider(create: (_) => WorkspaceBloc(services)),
            BlocProvider(
              create: (_) =>
                  AccessBloc(services.access)..add(const AccessLoadRequested()),
            ),
          ],
          child: MaterialApp(home: child),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return adapter;
}

void main() {
  group('ActivityLogScreen', () {
    testWidgets('renders the trail with actor summaries', (tester) async {
      final adapter = await pumpScreen(
        tester,
        routes: {
          'GET /activity': [
            activityJson(id: 'a2', action: 'patch', entityType: 'staff'),
            activityJson(id: 'a1', action: 'post', entityType: 'tenant', entityId: 't1'),
          ],
        },
        child: const ActivityLogScreen(),
      );

      expect(find.text('Owner One updated staff'), findsOneWidget);
      expect(find.text('Owner One created tenant'), findsOneWidget);
      expect(find.text('PATCH'), findsOneWidget);
      expect(find.text('POST'), findsOneWidget);
      expect(adapter.calls, contains('GET /activity'));
    });

    testWidgets('shows the empty state when nothing has been logged', (tester) async {
      await pumpScreen(
        tester,
        routes: {'GET /activity': const <Object?>[]},
        child: const ActivityLogScreen(),
      );

      expect(find.text('No activity yet'), findsOneWidget);
    });

    testWidgets('refetches when a verb filter chip is tapped', (tester) async {
      final adapter = await pumpScreen(
        tester,
        routes: {'GET /activity': [activityJson()]},
        child: const ActivityLogScreen(),
      );
      expect(adapter.calls.where((call) => call == 'GET /activity'), hasLength(1));

      await tester.tap(find.text('Deleted'));
      await tester.pumpAndSettle();

      expect(adapter.calls.where((call) => call == 'GET /activity'), hasLength(2));
    });

    testWidgets('pinned mode hides the verb filters', (tester) async {
      await pumpScreen(
        tester,
        routes: {'GET /activity': [activityJson()]},
        child: const ActivityLogScreen(entityType: 'tenant', entityId: 't1'),
      );

      expect(find.text('Record history'), findsOneWidget);
      expect(find.text('Everything'), findsNothing);
    });
  });

  group('MoreScreen', () {
    testWidgets('hides permission-gated entries from a restricted role', (tester) async {
      await pumpScreen(
        tester,
        routes: {
          'GET /permissions': myAccessJson(
            role: 'warden',
            permissions: ['maintenance.manage', 'visitors.manage'],
          ),
        },
        child: const MoreScreen(),
      );

      expect(find.text('Maintenance tickets'), findsOneWidget);
      expect(find.text('Visitors'), findsOneWidget);
      expect(find.text('My inbox'), findsOneWidget);
      expect(find.text('Activity log'), findsNothing);
      expect(find.text('Staff & attendance'), findsNothing);
      expect(find.text('Reports'), findsNothing);
      expect(find.text('App settings'), findsNothing);
    });

    testWidgets('shows every entry to an owner', (tester) async {
      await pumpScreen(
        tester,
        routes: {'GET /permissions': myAccessJson()},
        child: const MoreScreen(),
      );

      expect(find.text('Staff & attendance'), findsOneWidget);
      expect(find.text('Reports'), findsOneWidget);
      expect(find.text('App settings'), findsOneWidget);
      expect(find.text('Activity log'), findsOneWidget);
    });
  });

  group('ReportsScreen', () {
    testWidgets('renders the occupancy tab and requests each report once', (tester) async {
      final adapter = await pumpScreen(
        tester,
        routes: {
          'GET /reports/occupancy': occupancyReportJson(),
          'GET /reports/payments': paymentsReportJson(),
          'GET /reports/tenants': tenantsReportJson(),
        },
        child: const ReportsScreen(),
      );

      expect(find.text('Occupancy'), findsWidgets);
      expect(find.text('Sunrise Stays'), findsOneWidget);
      expect(adapter.calls, contains('GET /reports/occupancy'));
    });

    testWidgets('renders collection figures on the collections tab', (tester) async {
      final adapter = await pumpScreen(
        tester,
        routes: {
          'GET /reports/occupancy': occupancyReportJson(),
          'GET /reports/payments': paymentsReportJson(),
          'GET /reports/tenants': tenantsReportJson(),
        },
        child: const ReportsScreen(),
      );

      await tester.tap(find.text('Collections'));
      await tester.pumpAndSettle();

      expect(find.text('Collection trend'), findsOneWidget);
      expect(find.text('By payment method'), findsOneWidget);
      expect(
        adapter.calls.any((call) => call.startsWith('GET /reports/payments')),
        isTrue,
      );
    });

    testWidgets('renders resident summaries on the residents tab', (tester) async {
      await pumpScreen(
        tester,
        routes: {
          'GET /reports/occupancy': occupancyReportJson(),
          'GET /reports/payments': paymentsReportJson(),
          'GET /reports/tenants': tenantsReportJson(tenantName: 'Meera Iyer'),
        },
        child: const ReportsScreen(),
      );

      await tester.tap(find.text('Residents'));
      await tester.pumpAndSettle();

      expect(find.text('Resident snapshot'), findsOneWidget);
      expect(find.text('Deposits held'), findsOneWidget);
      expect(find.text('Meera Iyer'), findsOneWidget);
    });
  });

  group('RoomsScreen', () {
    testWidgets('refreshes rooms synchronously without returning a Future from setState',
        (tester) async {
      final adapter = await pumpScreen(
        tester,
        routes: {
          'GET /properties': [propertyJson()],
          'GET /properties/p1/rooms': [
            {
              'id': 'r1',
              'property_id': 'p1',
              'number': '101',
              'floor': 1,
              'room_type': 'shared',
              'occupancy_type': 'double',
              'max_occupants': 2,
              'status': 'active',
              'is_ac': false,
              'base_rent': 8000.0,
              'is_active': true,
              'beds': [
                {
                  'id': 'b1',
                  'room_id': 'r1',
                  'label': '101-A',
                  'status': 'vacant',
                },
              ],
            },
          ],
        },
        child: const RoomsScreen(),
      );

      final context = tester.element(find.byType(RoomsScreen));
      context.read<WorkspaceBloc>().add(const WorkspaceLoadRequested());
      await tester.pumpAndSettle();

      expect(find.text('Room 101'), findsOneWidget);
      expect(
        adapter.calls.where((call) => call == 'GET /properties/p1/rooms'),
        hasLength(1),
      );

      await tester.tap(find.byTooltip('Refresh'));
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(
        adapter.calls.where((call) => call == 'GET /properties/p1/rooms'),
        hasLength(2),
      );
    });
  });
}
