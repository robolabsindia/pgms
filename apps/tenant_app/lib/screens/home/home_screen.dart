import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pgms_core/pgms_core.dart';

import '../../blocs/auth_bloc.dart';
import '../../blocs/mutation_status.dart';
import '../../blocs/resident_bloc.dart';
import '../../widgets/confirm.dart';
import '../billing/pay_rent_sheet.dart';
import '../meals/meals_screen.dart';
import '../support/ticket_form.dart';

/// Resident landing screen: dues, quick actions, tenancy summary, latest notice.
/// Loaded from [ResidentBloc] which aggregates every tenant endpoint.
class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key, required this.onNavigate});

  /// Index of the destination in the shell to switch to.
  final ValueChanged<int> onNavigate;

  @override
  Widget build(BuildContext context) {
    final user = context.select<AuthBloc, AppUser?>((bloc) => bloc.state.user);

    return Scaffold(
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Hello, ${user?.fullName.split(' ').first ?? 'there'}'),
            Text(
              'Your stay at a glance',
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
            ),
          ],
        ),
        actions: [
          IconButton(
            tooltip: 'Refresh',
            icon: const Icon(Icons.refresh_rounded),
            onPressed: () =>
                context.read<ResidentBloc>().add(const ResidentRefreshRequested()),
          ),
        ],
      ),
      body: BlocBuilder<ResidentBloc, ResidentState>(
        builder: (context, state) {
          if (state.status == ResidentStatus.loading && state.snapshot == null) {
            return const LoadingState(label: 'Loading your stay');
          }
          if (state.status == ResidentStatus.error) {
            return ErrorState(
              message: state.error ?? 'Could not load your details',
              onRetry: () =>
                  context.read<ResidentBloc>().add(const ResidentLoadRequested()),
            );
          }
          final snapshot = state.snapshot;
          if (snapshot == null) return const LoadingState();
          return RefreshIndicator(
            onRefresh: () async {
              final bloc = context.read<ResidentBloc>();
              bloc.add(const ResidentRefreshRequested());
              await waitForState(
                bloc,
                (next) => next.status != ResidentStatus.loading,
              );
            },
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
              children: [
                _DuesCard(snapshot: snapshot),
                if (snapshot.nextMeal != null) ...[
                  const SizedBox(height: 16),
                  _MealsCard(snapshot: snapshot),
                ],
                const SizedBox(height: 16),
                _QuickActions(
                  onPay: () => _openPay(context, snapshot),
                  onRaise: () => showTicketForm(context),
                  onLedger: () => onNavigate(1),
                  onNotices: () => onNavigate(3),
                ),
                const SizedBox(height: 16),
                _StayCard(tenancy: snapshot.tenancy),
                const SizedBox(height: 16),
                _RequestsCard(snapshot: snapshot, onOpen: () => onNavigate(2)),
                if (snapshot.latestNotice != null) ...[
                  const SizedBox(height: 16),
                  _NoticeCard(
                    notice: snapshot.latestNotice!,
                    onOpen: () => onNavigate(3),
                  ),
                ],
              ],
            ),
          );
        },
      ),
    );
  }

  Future<void> _openPay(BuildContext context, ResidentSnapshot snapshot) async {
    final invoice = snapshot.nextDue;
    if (invoice == null) {
      showSnack(context, 'You have no pending dues. Nice!');
      return;
    }
    await showPayRentSheet(context, invoice: invoice);
  }
}

class _DuesCard extends StatelessWidget {
  const _DuesCard({required this.snapshot});

  final ResidentSnapshot snapshot;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final outstanding = snapshot.outstanding;
    final clear = outstanding <= 0;

    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(20),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: clear
              ? const [AppColors.lightSuccess, Color(0xFF194B2B)]
              : const [AppColors.brandTeal, AppColors.brandTealDark],
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                clear ? Icons.verified_rounded : Icons.account_balance_wallet_rounded,
                color: Colors.white70,
                size: 18,
              ),
              const SizedBox(width: 8),
              Text(
                clear ? 'All settled' : 'Outstanding balance',
                style: theme.textTheme.bodyMedium?.copyWith(color: Colors.white70),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            inr(outstanding),
            style: theme.textTheme.displaySmall?.copyWith(
              color: Colors.white,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            clear
                ? 'No pending invoices right now.'
                : '${snapshot.payable.length} invoice'
                    '${snapshot.payable.length == 1 ? '' : 's'} awaiting payment',
            style: theme.textTheme.bodySmall?.copyWith(color: Colors.white70),
          ),
          if (!clear && snapshot.nextDue != null) ...[
            const SizedBox(height: 16),
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.18),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    'Due ${shortDate(snapshot.nextDue!.dueDate)}',
                    style: theme.textTheme.labelMedium?.copyWith(color: Colors.white),
                  ),
                ),
                const Spacer(),
                FilledButton.tonalIcon(
                  style: FilledButton.styleFrom(
                    backgroundColor: Colors.white,
                    foregroundColor: AppColors.brandTeal,
                    minimumSize: const Size(0, 40),
                  ),
                  onPressed: () => showPayRentSheet(context, invoice: snapshot.nextDue!),
                  icon: const Icon(Icons.bolt_rounded, size: 18),
                  label: const Text('Pay now'),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

class _MealsCard extends StatelessWidget {
  const _MealsCard({required this.snapshot});

  final ResidentSnapshot snapshot;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final meal = snapshot.nextMeal!;
    final pending = snapshot.mealsNeedingRsvp;
    final mine = meal.myResponse;

    return SectionCard(
      title: 'Meals',
      subtitle: pending == 0
          ? 'You are all set for the upcoming meals'
          : '$pending meal${pending == 1 ? '' : 's'} waiting for your answer',
      trailing: Badge(
        isLabelVisible: pending > 0,
        label: Text('$pending'),
        child: IconButton(
          tooltip: 'Open the menu',
          icon: const Icon(Icons.restaurant_menu_rounded),
          onPressed: () => _open(context),
        ),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: () => _open(context),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: scheme.primary.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Icon(
                      _iconFor(meal.mealType),
                      size: 18,
                      color: scheme.primary,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '${titleCase(meal.mealType)} · ${dayMonth(meal.servedOn)}',
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: scheme.onSurfaceVariant,
                            letterSpacing: 0.5,
                          ),
                        ),
                        Text(
                          meal.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.bodyMedium?.copyWith(
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (meal.servesAt.isNotEmpty)
                    StatusChip(
                      label: meal.servesAt,
                      icon: Icons.schedule_rounded,
                      dense: true,
                    ),
                ],
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  if (mine == null)
                    StatusChip(
                      label: meal.rsvpClosed ? 'RSVP closed' : 'Tell us if you are in',
                      color: meal.rsvpClosed ? scheme.outline : const Color(0xFFB45309),
                      dense: true,
                    )
                  else
                    StatusChip(
                      label: mine.isJoining ? 'You are joining' : 'You are skipping',
                      icon: mine.isJoining
                          ? Icons.check_circle_rounded
                          : Icons.do_not_disturb_on_rounded,
                      dense: true,
                    ),
                  const Spacer(),
                  Text(
                    '${meal.joiningCount} joining',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _open(BuildContext context) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (_) => const MealsScreen()),
    );
  }

  static IconData _iconFor(String mealType) => switch (mealType) {
        'breakfast' => Icons.free_breakfast_rounded,
        'dinner' => Icons.dinner_dining_rounded,
        _ => Icons.lunch_dining_rounded,
      };
}

class _QuickActions extends StatelessWidget {
  const _QuickActions({
    required this.onPay,
    required this.onRaise,
    required this.onLedger,
    required this.onNotices,
  });

  final VoidCallback onPay;
  final VoidCallback onRaise;
  final VoidCallback onLedger;
  final VoidCallback onNotices;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Row(
      children: [
        _Action(
          icon: Icons.payments_rounded,
          label: 'Pay rent',
          onTap: onPay,
          tint: scheme.primary,
        ),
        const SizedBox(width: 10),
        _Action(
          icon: Icons.handyman_rounded,
          label: 'Raise issue',
          onTap: onRaise,
          tint: const Color(0xFFB45309),
        ),
        const SizedBox(width: 10),
        _Action(
          icon: Icons.receipt_long_rounded,
          label: 'Ledger',
          onTap: onLedger,
          tint: const Color(0xFF15803D),
        ),
        const SizedBox(width: 10),
        _Action(
          icon: Icons.campaign_rounded,
          label: 'Notices',
          onTap: onNotices,
          tint: scheme.tertiary,
        ),
      ],
    );
  }
}

class _Action extends StatelessWidget {
  const _Action({
    required this.icon,
    required this.label,
    required this.onTap,
    required this.tint,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final Color tint;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Expanded(
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 6),
          decoration: BoxDecoration(
            color: theme.colorScheme.surface,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: theme.colorScheme.outlineVariant.withValues(alpha: 0.6),
            ),
          ),
          child: Column(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: tint.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(icon, size: 18, color: tint),
              ),
              const SizedBox(height: 8),
              Text(
                label,
                textAlign: TextAlign.center,
                maxLines: 2,
                style: theme.textTheme.labelSmall?.copyWith(fontWeight: FontWeight.w600),
              ),
            ],
          ),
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
    final active = tenancy;

    return SectionCard(
      title: 'Your stay',
      subtitle: active == null ? 'No active tenancy' : 'Active agreement',
      trailing: active == null ? null : StatusChip(label: titleCase(active.status)),
      child: active == null
          ? Text(
              'Your bed has not been assigned yet. Please contact the PG owner.',
              style: theme.textTheme.bodyMedium?.copyWith(color: scheme.onSurfaceVariant),
            )
          : Column(
              children: [
                _Row(
                  icon: Icons.meeting_room_rounded,
                  label: 'Room',
                  value: active.roomNumber == null
                      ? '—'
                      : 'Room ${active.roomNumber}'
                          '${active.bedLabel == null ? '' : ' · ${active.bedLabel}'}',
                ),
                _Row(
                  icon: Icons.currency_rupee_rounded,
                  label: 'Monthly rent',
                  value: inr(active.rentAmount),
                ),
                _Row(
                  icon: Icons.savings_rounded,
                  label: 'Deposit',
                  value: inr(active.depositAmount),
                ),
                _Row(
                  icon: Icons.event_available_rounded,
                  label: 'Moved in',
                  value: shortDate(active.startDate),
                  last: true,
                ),
              ],
            ),
    );
  }
}

class _Row extends StatelessWidget {
  const _Row({
    required this.icon,
    required this.label,
    required this.value,
    this.last = false,
  });

  final IconData icon;
  final String label;
  final String value;
  final bool last;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Padding(
      padding: EdgeInsets.only(bottom: last ? 0 : 12),
      child: Row(
        children: [
          Icon(icon, size: 18, color: scheme.onSurfaceVariant),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              label,
              style: theme.textTheme.bodyMedium?.copyWith(color: scheme.onSurfaceVariant),
            ),
          ),
          Text(
            value,
            style: theme.textTheme.bodyMedium?.copyWith(fontWeight: FontWeight.w600),
          ),
        ],
      ),
    );
  }
}

class _RequestsCard extends StatelessWidget {
  const _RequestsCard({required this.snapshot, required this.onOpen});

  final ResidentSnapshot snapshot;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final open = snapshot.openTickets;
    final active = snapshot.tickets.where((t) => !t.isResolved).take(2).toList();

    return SectionCard(
      title: 'Maintenance',
      subtitle: open == 0 ? 'Nothing pending' : '$open open request${open == 1 ? '' : 's'}',
      trailing: TextButton(onPressed: onOpen, child: const Text('View all')),
      child: Column(
        children: [
          for (final ticket in active)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Row(
                children: [
                  Icon(Icons.build_circle_outlined, size: 18, color: scheme.onSurfaceVariant),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          ticket.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.bodyMedium
                              ?.copyWith(fontWeight: FontWeight.w600),
                        ),
                        Text(
                          'Raised ${relativeTime(ticket.createdAt)}',
                          style: theme.textTheme.bodySmall
                              ?.copyWith(color: scheme.onSurfaceVariant),
                        ),
                      ],
                    ),
                  ),
                  StatusChip(label: ticket.statusLabel, dense: true),
                ],
              ),
            ),
          if (active.isEmpty)
            Align(
              alignment: Alignment.centerLeft,
              child: Text(
                'No open requests. Tap "Raise issue" if something needs fixing.',
                style: theme.textTheme.bodyMedium?.copyWith(color: scheme.onSurfaceVariant),
              ),
            ),
        ],
      ),
    );
  }
}

class _NoticeCard extends StatelessWidget {
  const _NoticeCard({required this.notice, required this.onOpen});

  final Notice notice;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return SectionCard(
      title: 'Latest notice',
      trailing: TextButton(onPressed: onOpen, child: const Text('All notices')),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              if (notice.pinned) ...[
                Icon(Icons.push_pin_rounded, size: 14, color: scheme.primary),
                const SizedBox(width: 6),
              ],
              Expanded(
                child: Text(
                  notice.title,
                  style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            notice.body,
            maxLines: 3,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.bodyMedium?.copyWith(color: scheme.onSurfaceVariant),
          ),
          const SizedBox(height: 8),
          Text(
            relativeTime(notice.publishedAt),
            style: theme.textTheme.labelSmall?.copyWith(color: scheme.onSurfaceVariant),
          ),
        ],
      ),
    );
  }
}
