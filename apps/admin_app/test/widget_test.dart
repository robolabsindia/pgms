import 'package:admin_app/app.dart';
import 'package:admin_app/blocs/auth_bloc.dart';
import 'package:admin_app/blocs/workspace_bloc.dart';
import 'package:admin_app/services.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pgms_core/pgms_core.dart';

import 'support/fake_api.dart';

void main() {
  group('AuthBloc', () {
    test('signs in and exposes the user', () async {
      final services = fakeServices({
        'POST /auth/login': {
          'user': userJson(),
          'tokens': {'access_token': 'a', 'refresh_token': 'r'},
        },
      });
      final bloc = AuthBloc(services);
      addTearDown(bloc.close);

      bloc.add(const AuthLoginRequested(email: 'owner@pgms.dev', password: 'owner123'));
      final state = await bloc.stream.firstWhere((s) => s.isAuthenticated);

      expect(state.user?.email, 'owner@pgms.dev');
      expect(state.user?.isAdmin, isTrue);
      expect(await services.tokenStore.readAccessToken(), 'a');
      expect(await services.tokenStore.readRefreshToken(), 'r');
    });

    test('surfaces the API error message on bad credentials', () async {
      final services = fakeServices({});
      final bloc = AuthBloc(services);
      addTearDown(bloc.close);

      bloc.add(const AuthLoginRequested(email: 'nope@pgms.dev', password: 'wrong'));
      final state = await bloc.stream.firstWhere((s) => s.error != null);

      expect(state.status, AuthStatus.unauthenticated);
      expect(state.error, contains('No fake route'));
    });

    test('starts unauthenticated when no token is stored', () async {
      final services = fakeServices({});
      await services.tokenStore.clear();
      final bloc = AuthBloc(services);
      addTearDown(bloc.close);

      bloc.add(const AuthStarted());
      final state = await bloc.stream.firstWhere((s) => s.status != AuthStatus.unknown);

      expect(state.status, AuthStatus.unauthenticated);
    });

    test('sends the bearer token on requests made after signing in', () async {
      final adapter = FakeAdapter({
        'POST /auth/login': {
          'user': userJson(),
          'tokens': {'access_token': 'fresh-access', 'refresh_token': 'fresh-refresh'},
        },
        'GET /properties': [propertyJson()],
      });
      final store = MemoryTokenStore();
      final client = ApiClient(
        baseUrl: 'http://localhost/api/v1',
        tokenStore: store,
        dio: Dio()..httpClientAdapter = adapter,
      );
      final services = AppServices(client: client, tokenStore: store);
      final bloc = AuthBloc(services);
      addTearDown(bloc.close);

      bloc.add(const AuthLoginRequested(email: 'owner@pgms.dev', password: 'owner123'));
      await bloc.stream.firstWhere((s) => s.isAuthenticated);

      await services.properties.list();

      final authed = adapter.requestHeaders.last['Authorization'];
      expect(authed, 'Bearer fresh-access');
    });
  });

  group('WorkspaceBloc', () {
    test('selects the first property after loading', () async {
      final services = fakeServices({
        'GET /properties': [propertyJson(), propertyJson(id: 'p2', name: 'Lakeview')],
      });
      final bloc = WorkspaceBloc(services);
      addTearDown(bloc.close);

      bloc.add(const WorkspaceLoadRequested());
      final state = await bloc.stream.firstWhere((s) => !s.loading);

      expect(state.properties, hasLength(2));
      expect(state.selectedId, 'p1');
      expect(state.scopeLabel, 'Sunrise Stays');
    });

    test('"all properties" scope has no selected property', () async {
      final services = fakeServices({
        'GET /properties': [propertyJson()],
      });
      final bloc = WorkspaceBloc(services);
      addTearDown(bloc.close);

      bloc.add(const WorkspaceLoadRequested());
      await bloc.stream.firstWhere((s) => !s.loading);
      bloc.add(const WorkspaceSelected(null));
      final state = await bloc.stream.firstWhere((s) => s.selectedId == null);

      expect(state.selected, isNull);
      expect(state.scopeId, isNull);
      expect(state.scopeLabel, 'All properties');
    });
  });

  testWidgets('shows the login screen when signed out', (tester) async {
    final services = fakeServices({});
    await services.tokenStore.clear();

    await tester.pumpWidget(PgmsAdminApp(services: services));
    await tester.pumpAndSettle();

    expect(find.text('Sign in'), findsOneWidget);
    expect(
      tester.widget<TextFormField>(find.byType(TextFormField).at(0)).controller!.text,
      isEmpty,
    );
    expect(
      tester.widget<TextFormField>(find.byType(TextFormField).at(1)).controller!.text,
      isEmpty,
    );
    expect(find.textContaining('owner@pgms.dev'), findsNothing);
  });

  testWidgets('signs in and lands on the dashboard', (tester) async {
    final services = fakeServices({
      'POST /auth/login': {
        'user': userJson(),
        'tokens': {'access_token': 'a', 'refresh_token': 'r'},
      },
      'GET /properties': [propertyJson()],
      'GET /dashboard': {
        'kpis': {
          'total_beds': 12,
          'occupied_beds': 8,
          'vacant_beds': 4,
          'occupancy_rate': 66.7,
          'active_tenants': 8,
          'monthly_revenue': 91920.0,
          'collected_this_month': 41060.0,
          'outstanding_dues': 50860.0,
          'open_tickets': 3,
          'monthly_expenses': 31200.0,
          'net_profit': 9860.0,
        },
        'occupancy_trend': [],
        'revenue_trend': [],
        'revenue_forecast': [],
        'dues_aging': [],
        'churn_reasons': [],
        'property_breakdown': [],
      },
    });
    await services.tokenStore.clear();

    await tester.pumpWidget(PgmsAdminApp(services: services));
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextFormField).first, 'owner@pgms.dev');
    await tester.enterText(find.byType(TextFormField).last, 'owner123');
    await tester.tap(find.text('Sign in'));
    await tester.pumpAndSettle();

    expect(find.text('Dashboard'), findsWidgets);
    expect(find.text('Occupancy'), findsWidgets);
  });

  testWidgets('renders the shell navigation for a signed-in user', (tester) async {
    final services = fakeServices({
      'GET /auth/me': userJson(),
      'GET /properties': [propertyJson()],
      'GET /dashboard': {
        'kpis': {'total_beds': 0, 'occupied_beds': 0, 'vacant_beds': 0},
        'occupancy_trend': [],
        'revenue_trend': [],
        'revenue_forecast': [],
        'dues_aging': [],
        'churn_reasons': [],
        'property_breakdown': [],
      },
    });

    await tester.pumpWidget(PgmsAdminApp(services: services));
    await tester.pumpAndSettle();

    expect(find.byType(NavigationBar), findsOneWidget);
    expect(find.text('Rooms'), findsWidgets);
    expect(find.text('Tenants'), findsWidgets);
    expect(find.text('Billing'), findsWidgets);
  });

  test('formatters render Indian currency', () {
    expect(inr(1500), contains('1,500'));
    expect(inr(150000, compact: true), contains('L'));
  });
}
