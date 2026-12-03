import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pgms_core/pgms_core.dart';

import '../../blocs/auth_bloc.dart';
import '../../blocs/workspace_bloc.dart';
import '../../config.dart';
import '../../services.dart';
import '../../widgets/confirm.dart';
import '../shell/admin_shell.dart';

/// Account details, live sessions, connection info and sign-out.
class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  Future<List<SessionInfo>>? _sessions;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _sessions ??= ServicesScope.of(context).access.sessions();
  }

  void _reload() => setState(() {
        _sessions = ServicesScope.of(context).access.sessions();
      });

  Future<void> _revoke(SessionInfo session) async {
    final confirmed = await confirmAction(
      context,
      title: 'Revoke this session?',
      message: '${session.deviceLabel} will be signed out and its refresh token killed.',
      confirmLabel: 'Revoke',
      destructive: true,
    );
    if (!confirmed || !mounted) return;
    try {
      await ServicesScope.of(context).access.revokeSession(session.id);
      if (!mounted) return;
      showSnack(context, 'Session revoked');
      _reload();
    } on ApiException catch (error) {
      if (!mounted) return;
      showSnack(context, error.message, error: true);
    }
  }

  Future<void> _revokeAll() async {
    final confirmed = await confirmAction(
      context,
      title: 'Sign out everywhere?',
      message: 'Every device, including this one, has to sign in again.',
      confirmLabel: 'Sign out all',
      destructive: true,
    );
    if (!confirmed || !mounted) return;
    try {
      await ServicesScope.of(context).access.revokeAllSessions();
      if (!mounted) return;
      await signOut(context);
    } on ApiException catch (error) {
      if (!mounted) return;
      showSnack(context, error.message, error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final auth = context.watch<AuthBloc>().state;
    final workspace = context.watch<WorkspaceBloc>().state;
    final user = auth.user;

    return Scaffold(
      appBar: AppBar(title: const Text('Settings')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
        children: [
          SectionCard(
            title: 'Signed in as',
            child: Row(
              children: [
                InitialsAvatar(initials: user?.initials ?? '?', radius: 24),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        user?.fullName ?? 'Unknown user',
                        style: theme.textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      Text(
                        user?.email ?? '',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                      const SizedBox(height: 4),
                      StatusChip(label: titleCase(user?.role ?? 'unknown')),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          SectionCard(
            title: 'Active sessions',
            subtitle: 'Rotating refresh tokens · revoke any device',
            trailing: IconButton(
              tooltip: 'Refresh',
              onPressed: _reload,
              icon: const Icon(Icons.refresh, size: 20),
            ),
            child: FutureBuilder<List<SessionInfo>>(
              future: _sessions,
              builder: (context, snapshot) {
                if (snapshot.connectionState == ConnectionState.waiting) {
                  return const Padding(
                    padding: EdgeInsets.symmetric(vertical: 20),
                    child: Center(child: CircularProgressIndicator()),
                  );
                }
                if (snapshot.hasError) {
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '${snapshot.error}',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.error,
                        ),
                      ),
                      const SizedBox(height: 8),
                      TextButton(onPressed: _reload, child: const Text('Try again')),
                    ],
                  );
                }
                final sessions = snapshot.data ?? const <SessionInfo>[];
                if (sessions.isEmpty) {
                  return Text(
                    'No live sessions recorded.',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  );
                }
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    for (final session in sessions)
                      ListTile(
                        contentPadding: EdgeInsets.zero,
                        leading: Icon(
                          session.isActive
                              ? Icons.phonelink_lock_outlined
                              : Icons.phonelink_erase_outlined,
                          color: session.isActive
                              ? theme.colorScheme.primary
                              : theme.colorScheme.outline,
                        ),
                        title: Text(session.deviceLabel),
                        subtitle: Text(
                          [
                            'seen ${relativeTime(session.lastSeenAt)}',
                            if (session.ip != null && session.ip!.isNotEmpty) session.ip!,
                            if (!session.isActive) 'revoked',
                          ].join(' · '),
                          style: theme.textTheme.bodySmall,
                        ),
                        trailing: session.isActive
                            ? IconButton(
                                tooltip: 'Revoke',
                                onPressed: () => _revoke(session),
                                icon: const Icon(Icons.logout, size: 18),
                              )
                            : null,
                      ),
                    const SizedBox(height: 4),
                    OutlinedButton.icon(
                      onPressed: _revokeAll,
                      icon: const Icon(Icons.phonelink_erase_outlined, size: 18),
                      label: const Text('Sign out all devices'),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: theme.colorScheme.error,
                      ),
                    ),
                  ],
                );
              },
            ),
          ),
          const SizedBox(height: 12),
          SectionCard(
            title: 'Workspace',
            child: Column(
              children: [
                _Row(
                  label: 'Properties',
                  value: '${workspace.properties.length}',
                ),
                _Row(label: 'Active scope', value: workspace.scopeLabel),
                _Row(label: 'API endpoint', value: AppConfig.apiBaseUrl),
              ],
            ),
          ),
          const SizedBox(height: 12),
          SectionCard(
            title: 'About',
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'PGMS Console',
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  'Paying-guest management for rooms, rent, maintenance and staff. '
                  'Built with Flutter and a FastAPI backend.',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  'Version 1.0.0 (MVP+)',
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 20),
          OutlinedButton.icon(
            onPressed: () => signOut(context),
            icon: const Icon(Icons.logout),
            label: const Text('Sign out'),
            style: OutlinedButton.styleFrom(
              foregroundColor: theme.colorScheme.error,
            ),
          ),
        ],
      ),
    );
  }
}

class _Row extends StatelessWidget {
  const _Row({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 110,
            child: Text(
              label,
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ),
          Expanded(
            child: Text(
              value,
              style: theme.textTheme.bodySmall?.copyWith(
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
