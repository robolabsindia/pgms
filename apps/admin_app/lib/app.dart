import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pgms_core/pgms_core.dart';

import 'blocs/auth_bloc.dart';
import 'blocs/workspace_bloc.dart';
import 'screens/login_screen.dart';
import 'screens/shell/admin_shell.dart';
import 'services.dart';

/// Root of the admin console: wires services, blocs and the auth gate.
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
      child: MultiBlocProvider(
        providers: [
          BlocProvider(create: (_) => AuthBloc(_services)..add(const AuthStarted())),
          BlocProvider(create: (_) => WorkspaceBloc(_services)),
        ],
        child: MaterialApp(
          title: 'PGMS Console',
          debugShowCheckedModeBanner: false,
          theme: AppTheme.light(),
          darkTheme: AppTheme.dark(),
          home: const _AuthGate(),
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
          previous.status != current.status && current.isAuthenticated,
      listener: (context, state) {
        context.read<WorkspaceBloc>().add(const WorkspaceLoadRequested());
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
