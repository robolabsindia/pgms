import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pgms_core/pgms_core.dart';

import '../../blocs/auth_bloc.dart';
import '../../blocs/resident_bloc.dart';
import '../../widgets/confirm.dart';
import 'my_visitors_card.dart';

/// Resident profile: account, stay details, documents and emergency contact.
class ProfileScreen extends StatelessWidget {
  const ProfileScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final user = context.select<AuthBloc, AppUser?>((bloc) => bloc.state.user);

    return Scaffold(
      appBar: AppBar(title: const Text('Profile')),
      body: BlocBuilder<ResidentBloc, ResidentState>(
        builder: (context, state) {
          final snapshot = state.snapshot;
          return ListView(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
            children: [
              _AccountCard(user: user),
              const SizedBox(height: 16),
              _StayCard(tenancy: snapshot?.tenancy),
              const SizedBox(height: 16),
              _DocumentsCard(user: user, tenancy: snapshot?.tenancy),
              const SizedBox(height: 16),
              _EmergencyCard(tenancy: snapshot?.tenancy),
              const SizedBox(height: 16),
              const MyVisitorsCard(),
              const SizedBox(height: 16),
              _SupportCard(),
              const SizedBox(height: 24),
              OutlinedButton.icon(
                onPressed: () => _signOut(context),
                icon: const Icon(Icons.logout_rounded),
                label: const Text('Sign out'),
              ),
              const SizedBox(height: 12),
              Center(
                child: Text(
                  'PGMS Resident · v1.0.0',
                  style: Theme.of(context).textTheme.labelSmall?.copyWith(
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                      ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  Future<void> _signOut(BuildContext context) async {
    final confirmed = await confirmAction(
      context,
      title: 'Sign out?',
      message: 'You will need your email and password to sign back in.',
      confirmLabel: 'Sign out',
      destructive: true,
    );
    if (!confirmed || !context.mounted) return;
    context.read<AuthBloc>().add(const AuthLogoutRequested());
  }
}

class _AccountCard extends StatelessWidget {
  const _AccountCard({required this.user});

  final AppUser? user;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Row(
          children: [
            InitialsAvatar(initials: user?.initials ?? '?', radius: 28),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    user?.fullName ?? 'Resident',
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    user?.email ?? '',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                  if ((user?.phone ?? '').isNotEmpty) ...[
                    const SizedBox(height: 2),
                    Text(
                      user!.phone,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _StayCard extends StatelessWidget {
  const _StayCard({required this.tenancy});

  final Tenancy? tenancy;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final stay = tenancy;

    return SectionCard(
      title: 'Your stay',
      child: stay == null
          ? Text(
              'No active stay on record. Contact your PG manager if this looks wrong.',
              style: theme.textTheme.bodySmall?.copyWith(
                color: scheme.onSurfaceVariant,
              ),
            )
          : Column(
              children: [
                _Row(
                  label: 'Room',
                  value: stay.roomNumber == null
                      ? '—'
                      : 'Room ${stay.roomNumber}'
                          '${stay.bedLabel == null ? '' : ' · ${stay.bedLabel}'}',
                ),
                _Row(label: 'Monthly rent', value: inr(stay.rentAmount)),
                _Row(label: 'Deposit', value: inr(stay.depositAmount)),
                _Row(label: 'Moved in', value: shortDate(stay.startDate)),
                _Row(
                  label: 'Status',
                  value: titleCase(stay.status),
                  last: true,
                ),
              ],
            ),
    );
  }
}

class _DocumentsCard extends StatelessWidget {
  const _DocumentsCard({required this.user, required this.tenancy});

  final AppUser? user;
  final Tenancy? tenancy;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    return SectionCard(
      title: 'Documents',
      subtitle: 'Managed by your PG office',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _Row(label: 'Tenant ID', value: user?.id ?? '—'),
          _Row(
            label: 'Agreement',
            value: tenancy == null
                ? 'Not available'
                : 'Active since ${shortDate(tenancy!.startDate)}',
          ),
          _Row(label: 'KYC', value: 'Verified by the office', last: true),
          const SizedBox(height: 8),
          Text(
            'Need a copy of your agreement or ID? Ask the PG office and they '
            'will share it with you.',
            style: theme.textTheme.bodySmall?.copyWith(
              color: scheme.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }
}

class _EmergencyCard extends StatelessWidget {
  const _EmergencyCard({required this.tenancy});

  final Tenancy? tenancy;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    return SectionCard(
      title: 'Emergency',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.local_hospital_outlined, size: 18, color: scheme.error),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Call 112 for any medical or safety emergency.',
                  style: theme.textTheme.bodyMedium,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Text(
            'Your PG manager is reachable through the Requests tab for '
            'anything urgent inside the building.',
            style: theme.textTheme.bodySmall?.copyWith(
              color: scheme.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }
}

class _SupportCard extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    return SectionCard(
      title: 'About this app',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'PGMS Resident keeps your rent, requests and notices in one place.',
            style: theme.textTheme.bodySmall?.copyWith(
              color: scheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            'Payments in this build are simulated — no money is moved.',
            style: theme.textTheme.bodySmall?.copyWith(
              color: scheme.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }
}

class _Row extends StatelessWidget {
  const _Row({required this.label, required this.value, this.last = false});

  final String label;
  final String value;
  final bool last;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Padding(
      padding: EdgeInsets.only(bottom: last ? 0 : 10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 120,
            child: Text(
              label,
              style: theme.textTheme.bodySmall?.copyWith(
                color: scheme.onSurfaceVariant,
              ),
            ),
          ),
          Expanded(
            child: Text(
              value,
              style: theme.textTheme.bodyMedium?.copyWith(
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
