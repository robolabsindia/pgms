import 'package:dio/dio.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pgms_core/pgms_core.dart';
import 'package:tenant_app/app.dart';
import 'package:tenant_app/blocs/auth_bloc.dart';
import 'package:tenant_app/blocs/inbox_bloc.dart';
import 'package:tenant_app/blocs/resident_bloc.dart';
import 'package:tenant_app/screens/billing/ledger_screen.dart';
import 'package:tenant_app/screens/notices/notifications_screen.dart';
import 'package:tenant_app/services.dart';

import 'support/fake_api.dart';

void main() {
  group('AuthBloc', () {
    test('signs in and exposes the resident', () async {
      final services = fakeServices({
        'POST /auth/login': {
          'user': userJson(),
          'tokens': {'access_token': 'a', 'refresh_token': 'r'},
        },
      });
      final bloc = AuthBloc(services);

      bloc.add(const AuthLoginRequested(
        email: 'aarav@example.com',
        password: 'tenant123',
      ));
      await expectLater(
        bloc.stream,
        emitsThrough(
          isA<AuthState>()
              .having((s) => s.status, 'status', AuthStatus.authenticated)
              .having((s) => s.user?.fullName, 'name', 'Aarav Sharma'),
        ),
      );
      expect(await services.tokenStore.readAccessToken(), 'a');
      expect(await services.tokenStore.readRefreshToken(), 'r');
      await bloc.close();
    });

    test('surfaces API errors on bad credentials', () async {
      final services = fakeServices(const {});
      final bloc = AuthBloc(services);

      bloc.add(const AuthLoginRequested(email: 'x@y.z', password: 'nope'));
      await expectLater(
        bloc.stream,
        emitsThrough(
          isA<AuthState>()
              .having((s) => s.status, 'status', AuthStatus.unauthenticated)
              .having((s) => s.error, 'error', isNotNull),
        ),
      );
      await bloc.close();
    });

    test('sends the bearer token on requests made after signing in', () async {
      final adapter = FakeAdapter({
        'POST /auth/login': {
          'user': userJson(),
          'tokens': {'access_token': 'fresh-access', 'refresh_token': 'fresh-refresh'},
        },
        'GET /me/tenancy': tenancyJson(),
      });
      final store = MemoryTokenStore();
      final client = ApiClient(
        baseUrl: 'http://localhost/api/v1',
        tokenStore: store,
        dio: Dio()..httpClientAdapter = adapter,
      );
      final services = AppServices(client: client, tokenStore: store);
      final bloc = AuthBloc(services);

      bloc.add(const AuthLoginRequested(
        email: 'aarav@example.com',
        password: 'tenant123',
      ));
      await bloc.stream.firstWhere((s) => s.isAuthenticated);

      await services.tenants.myTenancy();

      expect(adapter.requestHeaders.last['Authorization'], 'Bearer fresh-access');
      await bloc.close();
    });

    test('starts unauthenticated when no token is stored', () async {
      final services = fakeServices(const {});
      await services.tokenStore.clear();
      final bloc = AuthBloc(services);

      bloc.add(const AuthStarted());
      await expectLater(
        bloc.stream,
        emitsThrough(
          isA<AuthState>()
              .having((s) => s.status, 'status', AuthStatus.unauthenticated),
        ),
      );
      await bloc.close();
    });
  });

  group('ResidentBloc', () {
    test('aggregates tenancy, invoices, tickets, notices and payments', () async {
      final services = fakeServices(residentRoutes());
      final bloc = ResidentBloc(services);

      bloc.add(const ResidentLoadRequested());
      await expectLater(
        bloc.stream,
        emitsThrough(
          isA<ResidentState>()
              .having((s) => s.status, 'status', ResidentStatus.ready)
              .having((s) => s.snapshot?.tenancy?.roomNumber, 'room', '101')
              .having((s) => s.snapshot?.invoices.length, 'invoices', 1)
              .having((s) => s.snapshot?.tickets.length, 'tickets', 1)
              .having((s) => s.snapshot?.notices.length, 'notices', 1)
              .having((s) => s.snapshot?.payments.length, 'payments', 1),
        ),
      );
      await bloc.close();
    });

    test('computes outstanding dues from payable invoices', () async {
      final services = fakeServices(residentRoutes(
        invoices: [
          invoiceJson(id: 'i1', total: 14000),
          invoiceJson(id: 'i2', period: '2025-10', total: 14000, paid: 14000, status: 'paid'),
        ],
      ));
      final bloc = ResidentBloc(services);

      bloc.add(const ResidentLoadRequested());
      await expectLater(
        bloc.stream,
        emitsThrough(
          isA<ResidentState>()
              .having((s) => s.snapshot?.outstanding, 'outstanding', 14000.0)
              .having((s) => s.snapshot?.payable.length, 'payable', 1)
              .having((s) => s.snapshot?.nextDue?.id, 'nextDue', 'i1'),
        ),
      );
      await bloc.close();
    });

    test('reports an error when the API fails', () async {
      final services = fakeServices(const {});
      final bloc = ResidentBloc(services);

      bloc.add(const ResidentLoadRequested());
      await expectLater(
        bloc.stream,
        emitsThrough(
          isA<ResidentState>()
              .having((s) => s.status, 'status', ResidentStatus.error)
              .having((s) => s.error, 'error', isNotNull),
        ),
      );
      await bloc.close();
    });
  });

  group('Tenant app', () {
    testWidgets('shows the sign-in screen when signed out', (tester) async {
      final services = fakeServices(const {});
      await services.tokenStore.clear();

      await tester.pumpWidget(PgmsTenantApp(services: services));
      await tester.pumpAndSettle();

      expect(find.text('Sign in'), findsWidgets);
      expect(
        tester.widget<TextFormField>(find.byType(TextFormField).at(0)).controller!.text,
        isEmpty,
      );
      expect(
        tester.widget<TextFormField>(find.byType(TextFormField).at(1)).controller!.text,
        isEmpty,
      );
      expect(find.text('aarav@example.com'), findsNothing);
    });

    testWidgets('signs in and lands on the home tab', (tester) async {
      final services = fakeServices({
        'POST /auth/login': {
          'access_token': 'a',
          'refresh_token': 'r',
          'token_type': 'bearer',
          'user': userJson(),
        },
        ...residentRoutes(),
      });
      await services.tokenStore.clear();

      await tester.pumpWidget(PgmsTenantApp(services: services));
      await tester.pumpAndSettle();

      await tester.enterText(find.byType(TextFormField).first, 'aarav@example.com');
      await tester.enterText(find.byType(TextFormField).last, 'tenant123');
      await tester.tap(find.widgetWithText(FilledButton, 'Sign in'));
      await tester.pumpAndSettle();

      expect(find.textContaining('Hello, Aarav'), findsOneWidget);
      expect(find.text('Payments'), findsWidgets);
    });

    testWidgets('renders the ledger with an outstanding invoice', (tester) async {
      final services = fakeServices(residentRoutes());

      // Build and load the bloc on the real clock: the fake-async zone used by
      // testWidgets never drains the adapter's futures on its own.
      late final ResidentBloc resident;
      await tester.runAsync(() async {
        resident = ResidentBloc(services);
        resident.add(const ResidentLoadRequested());
        await resident.stream.firstWhere(
          (state) => state.status == ResidentStatus.ready,
        );
      });

      await tester.pumpWidget(
        ServicesScope(
          services: services,
          child: BlocProvider<ResidentBloc>.value(
            value: resident,
            child: const MaterialApp(home: LedgerScreen()),
          ),
        ),
      );
      await tester.pump();

      expect(find.text('Outstanding'), findsOneWidget);
      expect(find.text('Nov 2025'), findsOneWidget);
      expect(find.textContaining('Pay '), findsWidgets);

      await tester.runAsync(resident.close);
    });

    testWidgets('renders the inbox tab with unread rows and a badge', (tester) async {
      final services = fakeServices(residentRoutes(
        notifications: [
          notificationJson(),
          notificationJson(id: 'nt2', kind: 'maintenance', title: 'Geyser fixed'),
        ],
        unread: 2,
      ));

      await tester.pumpWidget(
        MultiRepositoryProvider(
          providers: [
            RepositoryProvider<NotificationRepository>.value(
              value: services.notifications,
            ),
          ],
          child: MultiBlocProvider(
            providers: [
              BlocProvider<ResidentBloc>.value(
                value: ResidentBloc(services)..add(const ResidentLoadRequested()),
              ),
              BlocProvider<InboxBloc>.value(
                value: InboxBloc(services.notifications)
                  ..add(const InboxLoadRequested()),
              ),
            ],
            child: const MaterialApp(home: NotificationsScreen()),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // The unread badge sits on the Inbox tab and mirrors the count endpoint.
      expect(find.text('2'), findsOneWidget);

      await tester.tap(find.text('Inbox'));
      await tester.pumpAndSettle();

      expect(find.text('Rent is due on the 5th'), findsOneWidget);
      expect(find.text('Geyser fixed'), findsOneWidget);
      final calls = (services.client.dio.httpClientAdapter as FakeAdapter).calls;
      expect(calls, contains('GET /me/notifications'));
      expect(calls, contains('GET /me/notifications/unread-count'));
    });
  });

  test('formats currency in Indian style', () {
    expect(inr(14000), contains('14,000'));
    expect(inr(14000, compact: true), contains('14'));
  });
}
