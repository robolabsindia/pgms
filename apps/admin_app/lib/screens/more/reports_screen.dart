import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pgms_core/pgms_core.dart';

import '../../blocs/workspace_bloc.dart';
import '../../services.dart';
import '../../widgets/async_view.dart';
import '../../widgets/charts.dart';

/// Reporting deep-dive behind three tabs: occupancy, collections and residents.
class ReportsScreen extends StatefulWidget {
  const ReportsScreen({super.key});

  @override
  State<ReportsScreen> createState() => _ReportsScreenState();
}

class _ReportsScreenState extends State<ReportsScreen> {
  String? _scopeId;
  bool _loaded = false;
  String _period = periodKey(DateTime.now());

  late Future<OccupancyReport> _occupancy;
  late Future<PaymentsReport> _payments;
  late Future<TenantsReport> _tenants;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final scopeId = context.watch<WorkspaceBloc>().state.scopeId;
    if (!_loaded || scopeId != _scopeId) {
      _loaded = true;
      _scopeId = scopeId;
      _reload();
    }
  }

  FinanceRepository get _finance => ServicesScope.of(context).finance;

  void _reload() {
    _occupancy = _finance.occupancyReport(propertyId: _scopeId);
    _payments = _finance.paymentsReport(period: _period, propertyId: _scopeId);
    _tenants = _finance.tenantsReport(propertyId: _scopeId);
  }

  void _refresh() => setState(_reload);

  void _shiftPeriod(int months) {
    final parsed = DateTime.tryParse('$_period-01') ?? DateTime.now();
    final shifted = DateTime(parsed.year, parsed.month + months);
    setState(() {
      _period = periodKey(shifted);
      _payments = _finance.paymentsReport(period: _period, propertyId: _scopeId);
    });
  }

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 3,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Reports'),
          actions: [
            IconButton(
              tooltip: 'Refresh',
              onPressed: _refresh,
              icon: const Icon(Icons.refresh),
            ),
          ],
          bottom: const TabBar(
            tabs: [
              Tab(text: 'Occupancy'),
              Tab(text: 'Collections'),
              Tab(text: 'Residents'),
            ],
          ),
        ),
        body: TabBarView(
          children: [
            _OccupancyTab(future: _occupancy, onRetry: _refresh),
            _CollectionsTab(
              future: _payments,
              onRetry: _refresh,
              period: _period,
              onShift: _shiftPeriod,
            ),
            _ResidentsTab(future: _tenants, onRetry: _refresh),
          ],
        ),
      ),
    );
  }
}

class _OccupancyTab extends StatelessWidget {
  const _OccupancyTab({required this.future, required this.onRetry});

  final Future<OccupancyReport> future;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return AsyncView<OccupancyReport>(
      future: future,
      onRetry: onRetry,
      loadingLabel: 'Counting beds…',
      builder: (context, data) => ListView(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
        children: [
          _StatRow(
            stats: [
              ('Beds', '${data.summary.beds}', Icons.bed_outlined),
              ('Occupied', '${data.summary.occupied}', Icons.person_outline),
              ('Vacant', '${data.summary.vacant}', Icons.meeting_room_outlined),
              (
                'Rate',
                '${data.summary.occupancyRate.toStringAsFixed(1)}%',
                Icons.pie_chart_outline,
              ),
            ],
          ),
          const SizedBox(height: 12),
          SectionCard(
            title: 'Bed status',
            subtitle: '${data.summary.rooms} rooms across '
                '${data.summary.properties} properties',
            child: data.statusMix.isEmpty
                ? const _Empty(label: 'No beds configured yet.')
                : BreakdownBars(points: data.statusMix),
          ),
          const SizedBox(height: 12),
          _BucketCard(
            title: 'By property',
            subtitle: 'Occupancy per property',
            rows: data.byProperty,
          ),
          const SizedBox(height: 12),
          _BucketCard(
            title: 'By building',
            subtitle: 'Occupancy per building',
            rows: data.byBuilding,
          ),
          const SizedBox(height: 12),
          _BucketCard(
            title: 'By room',
            subtitle: 'Room-wise availability',
            rows: data.byRoom,
          ),
        ],
      ),
    );
  }
}

class _CollectionsTab extends StatelessWidget {
  const _CollectionsTab({
    required this.future,
    required this.onRetry,
    required this.period,
    required this.onShift,
  });

  final Future<PaymentsReport> future;
  final VoidCallback onRetry;
  final String period;
  final void Function(int months) onShift;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return AsyncView<PaymentsReport>(
      future: future,
      onRetry: onRetry,
      loadingLabel: 'Totting up collections…',
      builder: (context, data) => ListView(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
        children: [
          Row(
            children: [
              IconButton(
                tooltip: 'Previous month',
                onPressed: () => onShift(-1),
                icon: const Icon(Icons.chevron_left),
              ),
              Expanded(
                child: Text(
                  longMonth(period),
                  textAlign: TextAlign.center,
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              IconButton(
                tooltip: 'Next month',
                onPressed: () => onShift(1),
                icon: const Icon(Icons.chevron_right),
              ),
            ],
          ),
          const SizedBox(height: 4),
          _StatRow(
            stats: [
              ('Invoiced', inr(data.invoiced, compact: true), Icons.receipt_long_outlined),
              ('Collected', inr(data.collected, compact: true), Icons.payments_outlined),
              (
                'Outstanding',
                inr(data.outstanding, compact: true),
                Icons.account_balance_wallet_outlined,
              ),
              ('Rate', '${data.collectionRate.toStringAsFixed(1)}%', Icons.percent),
            ],
          ),
          const SizedBox(height: 12),
          SectionCard(
            title: 'Collection trend',
            subtitle: 'Invoiced vs collected, last 6 months',
            child: data.trend.isEmpty
                ? const _Empty(label: 'No invoices yet.')
                : Column(
                    children: [
                      for (final point in data.trend)
                        _TrendRow(point: point, scheme: theme.colorScheme),
                    ],
                  ),
          ),
          const SizedBox(height: 12),
          SectionCard(
            title: 'By payment method',
            subtitle: '${data.paymentCount} payments this month',
            child: data.byMethod.isEmpty
                ? const _Empty(label: 'No payments recorded.')
                : BreakdownBars(
                    points: data.byMethod,
                    valueFormatter: (value) => inr(value, compact: true),
                  ),
          ),
          const SizedBox(height: 12),
          SectionCard(
            title: 'Invoice status',
            subtitle: '${data.invoiceCount} invoices issued',
            child: data.byStatus.isEmpty
                ? const _Empty(label: 'No invoices this month.')
                : BreakdownBars(points: data.byStatus),
          ),
          const SizedBox(height: 12),
          SectionCard(
            title: 'Overdue invoices',
            subtitle: data.overdue.isEmpty
                ? 'Nothing past due'
                : '${data.overdue.length} past due',
            child: data.overdue.isEmpty
                ? const _Empty(label: 'Every invoice is settled or on time.')
                : Column(
                    children: [
                      for (final invoice in data.overdue) _OverdueRow(invoice: invoice),
                    ],
                  ),
          ),
        ],
      ),
    );
  }
}

class _ResidentsTab extends StatelessWidget {
  const _ResidentsTab({required this.future, required this.onRetry});

  final Future<TenantsReport> future;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return AsyncView<TenantsReport>(
      future: future,
      onRetry: onRetry,
      loadingLabel: 'Gathering resident data…',
      builder: (context, data) {
        final summary = data.summary;
        return ListView(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
          children: [
            _StatRow(
              stats: [
                ('Active', '${summary.activeTenants}', Icons.people_outline),
                ('Move-ins', '${summary.moveInsThisMonth}', Icons.login_outlined),
                ('Move-outs', '${summary.moveOutsThisMonth}', Icons.logout_outlined),
                ('KYC pending', '${summary.kycPending}', Icons.badge_outlined),
              ],
            ),
            const SizedBox(height: 12),
            SectionCard(
              title: 'Resident snapshot',
              subtitle: '${summary.totalTenancies} tenancies all-time',
              child: Column(
                children: [
                  _DetailRow(label: 'Average rent', value: inr(summary.averageRent)),
                  _DetailRow(
                    label: 'Average stay',
                    value: '${summary.averageStayDays.toStringAsFixed(0)} days',
                  ),
                  _DetailRow(label: 'Deposits held', value: inr(summary.depositsHeld)),
                  _DetailRow(
                    label: 'Ended tenancies',
                    value: '${summary.endedTenancies}',
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            SectionCard(
              title: 'Active residents',
              subtitle: '${data.activeTenancies.length} in residence',
              child: data.activeTenancies.isEmpty
                  ? const _Empty(label: 'No active tenancies.')
                  : Column(
                      children: [
                        for (final row in data.activeTenancies)
                          _TenantRow(row: row, trailing: 'active'),
                      ],
                    ),
            ),
            const SizedBox(height: 12),
            SectionCard(
              title: 'Status mix',
              subtitle: 'Resident profiles',
              child: data.statusMix.isEmpty
                  ? const _Empty(label: 'No resident profiles yet.')
                  : BreakdownBars(points: data.statusMix),
            ),
            const SizedBox(height: 12),
            SectionCard(
              title: 'Churn reasons',
              subtitle: 'Why residents moved out',
              child: data.churnReasons.isEmpty
                  ? const _Empty(label: 'No move-outs recorded yet.')
                  : BreakdownBars(points: data.churnReasons),
            ),
            const SizedBox(height: 12),
            SectionCard(
              title: 'Upcoming move-outs',
              subtitle: 'Next 30 days',
              child: data.upcomingMoveOuts.isEmpty
                  ? const _Empty(label: 'No move-outs scheduled.')
                  : Column(
                      children: [
                        for (final row in data.upcomingMoveOuts)
                          _TenantRow(row: row, trailing: 'leaves'),
                      ],
                    ),
            ),
            const SizedBox(height: 12),
            SectionCard(
              title: 'Recent move-outs',
              subtitle: 'Last 20 exits',
              child: data.recentMoveOuts.isEmpty
                  ? const _Empty(label: 'No exits recorded yet.')
                  : Column(
                      children: [
                        for (final row in data.recentMoveOuts)
                          _TenantRow(
                            row: row,
                            trailing: row.moveOutReason.isEmpty
                                ? 'moved out'
                                : row.moveOutReason,
                          ),
                      ],
                    ),
            ),
          ],
        );
      },
    );
  }
}

class _StatRow extends StatelessWidget {
  const _StatRow({required this.stats});

  final List<(String, String, IconData)> stats;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final columns = constraints.maxWidth >= 560 ? 4 : 2;
        return GridView.count(
          crossAxisCount: columns,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          mainAxisSpacing: 10,
          crossAxisSpacing: 10,
          childAspectRatio: columns == 2 ? 1.7 : 1.15,
          children: [
            for (final (label, value, icon) in stats)
              KpiTile(label: label, value: value, icon: icon),
          ],
        );
      },
    );
  }
}

class _BucketCard extends StatelessWidget {
  const _BucketCard({
    required this.title,
    required this.subtitle,
    required this.rows,
  });

  final String title;
  final String subtitle;
  final List<OccupancyBucket> rows;

  @override
  Widget build(BuildContext context) {
    return SectionCard(
      title: title,
      subtitle: subtitle,
      child: rows.isEmpty
          ? const _Empty(label: 'Nothing to show yet.')
          : Column(
              children: [for (final row in rows.take(30)) _BucketRow(bucket: row)],
            ),
    );
  }
}

class _BucketRow extends StatelessWidget {
  const _BucketRow({required this.bucket});

  final OccupancyBucket bucket;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  bucket.label,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              Text(
                '${bucket.occupied}/${bucket.beds}',
                style: theme.textTheme.labelMedium?.copyWith(
                  color: scheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(width: 8),
              Text(
                '${bucket.occupancyRate.toStringAsFixed(0)}%',
                style: theme.textTheme.labelLarge?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
          const SizedBox(height: 5),
          ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: LinearProgressIndicator(
              value: (bucket.occupancyRate / 100).clamp(0.0, 1.0),
              minHeight: 5,
              backgroundColor: scheme.surfaceContainerHighest,
            ),
          ),
        ],
      ),
    );
  }
}

class _TrendRow extends StatelessWidget {
  const _TrendRow({required this.point, required this.scheme});

  final CollectionPoint point;
  final ColorScheme scheme;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final ratio =
        point.invoiced == 0 ? 0.0 : (point.collected / point.invoiced).clamp(0.0, 1.0);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  longMonth(point.label),
                  style: theme.textTheme.bodySmall,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              Text(
                '${inr(point.collected, compact: true)} / '
                '${inr(point.invoiced, compact: true)}',
                style: theme.textTheme.labelSmall?.copyWith(
                  color: scheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(width: 8),
              Text(
                '${(ratio * 100).toStringAsFixed(0)}%',
                style: theme.textTheme.labelMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: LinearProgressIndicator(
              value: ratio,
              minHeight: 5,
              backgroundColor: scheme.surfaceContainerHighest,
            ),
          ),
        ],
      ),
    );
  }
}

class _OverdueRow extends StatelessWidget {
  const _OverdueRow({required this.invoice});

  final OverdueInvoice invoice;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${invoice.period} · due ${shortDate(invoice.dueDate)}',
                  style: theme.textTheme.bodySmall,
                ),
                const SizedBox(height: 2),
                Text(
                  '${invoice.daysOverdue} days overdue',
                  style: theme.textTheme.labelSmall?.copyWith(color: scheme.error),
                ),
              ],
            ),
          ),
          Text(
            inr(invoice.balance, compact: true),
            style: theme.textTheme.labelLarge?.copyWith(
              fontWeight: FontWeight.w700,
              color: scheme.error,
            ),
          ),
        ],
      ),
    );
  }
}

class _TenantRow extends StatelessWidget {
  const _TenantRow({required this.row, required this.trailing});

  final TenantReportRow row;
  final String trailing;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        children: [
          InitialsAvatar(initials: _initials(row.tenantName), radius: 17),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  row.tenantName.isEmpty ? 'Unnamed resident' : row.tenantName,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 2),
                Text(
                  '${row.propertyName} · ${inr(row.rentAmount, compact: true)}/mo',
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          StatusChip(label: titleCase(trailing), dense: true),
        ],
      ),
    );
  }
}

class _DetailRow extends StatelessWidget {
  const _DetailRow({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Row(
        children: [
          Expanded(child: Text(label, style: theme.textTheme.bodySmall)),
          Text(
            value,
            style: theme.textTheme.bodyMedium?.copyWith(fontWeight: FontWeight.w600),
          ),
        ],
      ),
    );
  }
}

class _Empty extends StatelessWidget {
  const _Empty({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Text(
      label,
      style: theme.textTheme.bodySmall?.copyWith(
        color: theme.colorScheme.onSurfaceVariant,
      ),
    );
  }
}

String _initials(String name) {
  final parts = name.trim().split(RegExp(r'\s+')).where((p) => p.isNotEmpty);
  if (parts.isEmpty) return '?';
  if (parts.length == 1) return parts.first.characters.first.toUpperCase();
  return (parts.first.characters.first + parts.last.characters.first).toUpperCase();
}
