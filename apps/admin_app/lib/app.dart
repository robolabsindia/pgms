import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pgms_core/pgms_core.dart';

import 'blocs/access_bloc.dart';
import 'blocs/auth_bloc.dart';
import 'blocs/workspace_bloc.dart';
import 'screens/login_screen.dart';
import 'screens/shell/admin_shell.dart';
import 'services.dart';

/// Root of the admin console: wires repositories, blocs and the auth gate.
class PgmsAdminApp extends StatefulWidget {
  const PgmsAdminApp({super.key, this.services});

  /// Injectable for tests; defaults to a real [AppServices] instance.
  final AppServices? services;

  @override
  State<PgmsAdminApp> createState() => _PgmsAdminAppState();
}

class _PgmsAdminAppState extends State<PgmsAdminApp> {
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
          RepositoryProvider<FinanceRepository>.value(value: _services.finance),
          RepositoryProvider<OperationsRepository>.value(value: _services.operations),
          RepositoryProvider<MealsRepository>.value(value: _services.meals),
          RepositoryProvider<DashboardRepository>.value(value: _services.dashboard),
          RepositoryProvider<VisitorRepository>.value(value: _services.visitors),
          RepositoryProvider<NotificationRepository>.value(value: _services.notifications),
          RepositoryProvider<StaffRepository>.value(value: _services.staff),
          RepositoryProvider<AccessRepository>.value(value: _services.access),
        ],
        child: MultiBlocProvider(
          providers: [
            BlocProvider(create: (_) => AuthBloc(_services)..add(const AuthStarted())),
            BlocProvider(create: (_) => WorkspaceBloc(_services)),
            BlocProvider(create: (_) => AccessBloc(_services.access)),
          ],
          child: MaterialApp(
            title: 'PGMS Console',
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
      listenWhen: (previous, current) => previous.status != current.status,
      listener: (context, state) {
        if (state.isAuthenticated) {
          context.read<WorkspaceBloc>().add(const WorkspaceLoadRequested());
          context.read<AccessBloc>().add(const AccessLoadRequested());
        } else if (state.status == AuthStatus.unauthenticated) {
          context.read<WorkspaceBloc>().add(const WorkspaceReset());
          context.read<AccessBloc>().add(const AccessReset());
        }
      },
      builder: (context, state) {
        switch (state.status) {
          case AuthStatus.unknown:
            return const Scaffold(body: LoadingState(label: 'Restoring session…'));
          case AuthStatus.unauthenticated:
            return const LoginScreen();
          case AuthStatus.authenticated:
            return const AdminShell();
        }
      },
    );
  }
}
