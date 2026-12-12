import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pgms_core/pgms_core.dart';

import 'blocs/auth_bloc.dart';
import 'blocs/inbox_bloc.dart';
import 'blocs/my_visitors_bloc.dart';
import 'blocs/resident_bloc.dart';
import 'screens/login_screen.dart';
import 'screens/shell/tenant_shell.dart';
import 'services.dart';

class PgmsTenantApp extends StatefulWidget {
  const PgmsTenantApp({super.key, this.services});

  /// Injectable for tests; production builds create their own.
  final AppServices? services;

  @override
  State<PgmsTenantApp> createState() => _PgmsTenantAppState();
}

class _PgmsTenantAppState extends State<PgmsTenantApp> {
  late final AppServices _services = widget.services ?? AppServices();

  @override
  Widget build(BuildContext context) {
    return ServicesScope(
      services: _services,
      child: MultiRepositoryProvider(
        providers: [
          RepositoryProvider<AppServices>.value(value: _services),
          RepositoryProvider<AuthRepository>.value(value: _services.auth),
          RepositoryProvider<PropertyRepository>.value(value: _services.properties),
          RepositoryProvider<TenantRepository>.value(value: _services.tenants),
          RepositoryProvider<BillingRepository>.value(value: _services.billing),
          RepositoryProvider<OperationsRepository>.value(value: _services.operations),
          RepositoryProvider<MealsRepository>.value(value: _services.meals),
          RepositoryProvider<VisitorRepository>.value(value: _services.visitors),
          RepositoryProvider<NotificationRepository>.value(value: _services.notifications),
        ],
        child: MultiBlocProvider(
          providers: [
            BlocProvider(create: (_) => AuthBloc(_services)..add(const AuthStarted())),
            BlocProvider(create: (_) => ResidentBloc(_services)),
            BlocProvider(create: (_) => InboxBloc(_services.notifications)),
            BlocProvider(create: (_) => MyVisitorsBloc(_services.visitors)),
          ],
          child: MaterialApp(
            title: 'PGMS Resident',
            debugShowCheckedModeBanner: false,
            theme: AppTheme.light(),
            darkTheme: AppTheme.dark(),
            home: const _AuthGate(),
          ),
        ),
      ),
    );
  }
}

class _AuthGate extends StatelessWidget {
  const _AuthGate();

  @override
  Widget build(BuildContext context) {
    return BlocConsumer<AuthBloc, AuthState>(
      listenWhen: (previous, current) =>
          previous.status != current.status || previous.user?.id != current.user?.id,
      listener: (context, state) {
        if (state.isAuthenticated) {
          context.read<ResidentBloc>().add(const ResidentLoadRequested());
          context.read<InboxBloc>().add(const InboxLoadRequested());
          context.read<MyVisitorsBloc>().add(const MyVisitorsLoadRequested());
        } else if (state.status == AuthStatus.unauthenticated) {
          context.read<ResidentBloc>().add(const ResidentReset());
          context.read<InboxBloc>().add(const InboxReset());
          context.read<MyVisitorsBloc>().add(const MyVisitorsReset());
        }
      },
      builder: (context, state) {
        return switch (state.status) {
          AuthStatus.unknown => const Scaffold(body: LoadingState()),
          AuthStatus.unauthenticated => const LoginScreen(),
          AuthStatus.authenticated => const TenantShell(),
        };
      },
    );
  }
}
