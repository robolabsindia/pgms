import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pgms_core/pgms_core.dart';

import '../../blocs/workspace_bloc.dart';
import '../../services.dart';
import '../../widgets/admin_app_bar.dart';
import '../../widgets/async_view.dart';
import '../../widgets/charts.dart';

class DashboardScreen extends StatefulWidget {
  const DashboardScreen({super.key});

  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen> {
  Future<Dashboard>? _future;
  String? _scopeId;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final scopeId = context.watch<WorkspaceBloc>().state.scopeId;
    if (_future == null || scopeId != _scopeId) {
      _scopeId = scopeId;
      _future = _load();
    }
  }

  Future<Dashboard> _load() =>
      ServicesScope.of(context).dashboard.load(propertyId: _scopeId);

  void _reload() {
    setState(() {
      _future = _load();
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AdminAppBar(
        title: 'Dashboard',
        actions: [
          IconButton(
            tooltip: 'Refresh',
            onPressed: _reload,
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: AsyncView<Dashboard>(
        future: _future ?? _load(),
        onRetry: _reload,
        loadingLabel: 'Crunching numbers…',
        builder: (context, data) => RefreshIndicator(
          onRefresh: () async => _reload(),
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
            children: [
              _KpiGrid(kpis: data.kpis),
              const SizedBox(height: 16),
              _OpsSection(extras: data.extras),
              const SizedBox(height: 16),
              _TrendCard(
                title: 'Occupancy trend',
                subtitle: 'Last 6 months',
                points: data.occupancyTrend,
                valueSuffix: '%',
              ),
              const SizedBox(height: 12),
              _TrendCard(
                title: 'Revenue trend',
                subtitle: 'Collected per month',
                points: data.revenueTrend,
                compactValues: true,
              ),
              const SizedBox(height: 12),
              SectionCard(
                title: 'Revenue forecast',
                subtitle: 'Next 3 months based on active tenancies',
                child: ForecastBars(points: data.revenueForecast),
              ),
              const SizedBox(height: 12),
              SectionCard(
                title: 'Outstanding dues',
                subtitle: 'Aging of unpaid invoices',
                child: BreakdownBars(
                  points: data.duesAging,
                  color: Theme.of(context).colorScheme.error,
                  valueFormatter: (value) => inr(value, compact: true),
                ),
              ),
              if (data.churnReasons.isNotEmpty) ...[
                const SizedBox(height: 12),
                SectionCard(
                  title: 'Churn reasons',
                  subtitle: 'Why residents moved out',
                  child: BreakdownBars(
                    points: data.churnReasons,
                    color: Theme.of(context).colorScheme.tertiary,
                  ),
                ),
              ],
              if (data.propertyBreakdown.isNotEmpty) ...[
                const SizedBox(height: 12),
                SectionCard(
                  title: 'Property breakdown',
                  subtitle: 'Occupancy and revenue per building',
                  child: Column(
                    children: [
                      for (final property in data.propertyBreakdown)
                        _PropertyRow(property: property),
                    ],
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _KpiGrid extends StatelessWidget {
  const _KpiGrid({required this.kpis});

  final DashboardKpis kpis;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final tiles = <Widget>[
      KpiTile(
        label: 'Occupancy',
        value: '${kpis.occupancyRate.toStringAsFixed(1)}%',
        icon: Icons.pie_chart_outline,
        caption: '${kpis.occupiedBeds}/${kpis.totalBeds} beds filled',
      ),
      KpiTile(
        label: 'Monthly revenue',
        value: inr(kpis.monthlyRevenue, compact: true),
        icon: Icons.trending_up,
        caption: '${inr(kpis.collectedThisMonth, compact: true)} collected',
      ),
      KpiTile(
        label: 'Outstanding dues',
        value: inr(kpis.outstandingDues, compact: true),
        icon: Icons.account_balance_wallet_outlined,
        tint: scheme.error,
        caption: 'Across all invoices',
      ),
      KpiTile(
        label: 'Net profit',
        value: inr(kpis.netProfit, compact: true),
        icon: Icons.savings_outlined,
        tint: const Color(0xFF15803D),
        caption: '${inr(kpis.monthlyExpenses, compact: true)} expenses',
      ),
      KpiTile(
        label: 'Active tenants',
        value: '${kpis.activeTenants}',
        icon: Icons.people_outline,
        caption: '${kpis.vacantBeds} beds vacant',
      ),
      KpiTile(
        label: 'Open tickets',
        value: '${kpis.openTickets}',
        icon: Icons.build_outlined,
        tint: const Color(0xFFB45309),
        caption: 'Awaiting resolution',
      ),
    ];

    return LayoutBuilder(
      builder: (context, constraints) {
        final columns = constraints.maxWidth >= 900
            ? 3
            : constraints.maxWidth >= 560
                ? 3
                : 2;
        return GridView.count(
          crossAxisCount: columns,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          mainAxisSpacing: 10,
          crossAxisSpacing: 10,
          childAspectRatio: columns == 2 ? 1.55 : 1.9,
          children: tiles,
        );
      },
    );
  }
}

/// The §12 KPIs that `DashboardKpis` does not carry: property/room/bed
/// inventory, deposit holdings and the operational counters.
class _OpsSection extends StatelessWidget {
  const _OpsSection({required this.extras});

  final DashboardExtras extras;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final tiles = <Widget>[
      KpiTile(
        label: 'Properties',
        value: '${extras.totalProperties}',
        icon: Icons.apartment_outlined,
        caption: '${extras.totalRooms} rooms · ${extras.totalBeds} beds',
      ),
      KpiTile(
        label: 'Reserved beds',
        value: '${extras.reservedBeds}',
        icon: Icons.event_available_outlined,
        caption: '${extras.maintenanceBeds} under maintenance',
      ),
      KpiTile(
        label: 'Pending rent',
        value: inr(extras.pendingRent, compact: true),
        icon: Icons.schedule_outlined,
        caption: '${inr(extras.overdueRent, compact: true)} overdue',
      ),
      KpiTile(
        label: 'Security deposits',
        value: inr(extras.securityDeposits, compact: true),
        icon: Icons.shield_outlined,
        tint: const Color(0xFF15803D),
        caption: 'Held across residents',
      ),
      KpiTile(
        label: 'Upcoming move-ins',
        value: '${extras.upcomingMoveIns}',
        icon: Icons.login_outlined,
        caption: 'Next 30 days',
      ),
      KpiTile(
        label: 'Upcoming move-outs',
        value: '${extras.upcomingMoveOuts}',
        icon: Icons.logout_outlined,
        tint: const Color(0xFFB45309),
        caption: 'Next 30 days',
      ),
      KpiTile(
        label: 'Open complaints',
        value: '${extras.openComplaints}',
        icon: Icons.build_circle_outlined,
        tint: scheme.error,
        caption: '${extras.complaintsThisMonth} raised this month',
      ),
      KpiTile(
        label: 'Maintenance cost',
        value: inr(extras.maintenanceCostThisMonth, compact: true),
        icon: Icons.handyman_outlined,
        caption: 'This month',
      ),
    ];

    return LayoutBuilder(
      builder: (context, constraints) {
        final columns = constraints.maxWidth >= 560 ? 3 : 2;
        return GridView.count(
          crossAxisCount: columns,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          mainAxisSpacing: 10,
          crossAxisSpacing: 10,
          mainAxisExtent: 132,
          children: tiles,
        );
      },
    );
  }
}

class _TrendCard extends StatelessWidget {
  const _TrendCard({
    required this.title,
    required this.subtitle,
    required this.points,
    this.valueSuffix = '',
    this.compactValues = false,
  });

  final String title;
  final String subtitle;
  final List<TrendPoint> points;
  final String valueSuffix;
  final bool compactValues;

  @override
  Widget build(BuildContext context) {
    return SectionCard(
      title: title,
      subtitle: subtitle,
      child: TrendLineChart(
        points: points,
        valueSuffix: valueSuffix,
        compactValues: compactValues,
      ),
    );
  }
}

class _PropertyRow extends StatelessWidget {
  const _PropertyRow({required this.property});

  final PropertyBreakdown property;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  property.name,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              Text(
                inr(property.monthlyRevenue, compact: true),
                style: theme.textTheme.labelLarge?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: LinearProgressIndicator(
              value: (property.occupancyRate / 100).clamp(0.0, 1.0),
              minHeight: 6,
              backgroundColor: scheme.surfaceContainerHighest,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            '${property.occupied}/${property.beds} beds · '
            '${property.occupancyRate.toStringAsFixed(0)}% occupied · '
            '${property.vacant} vacant',
            style: theme.textTheme.labelSmall?.copyWith(
              color: scheme.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }
}
