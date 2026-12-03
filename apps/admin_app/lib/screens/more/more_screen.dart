import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pgms_core/pgms_core.dart';

import '../../blocs/auth_bloc.dart';
import '../../blocs/workspace_bloc.dart';
import '../../services.dart';
import '../../widgets/admin_app_bar.dart';
import '../finance/assets_screen.dart';
import '../finance/expense_summary_screen.dart';
import '../finance/expenses_screen.dart';
import '../finance/utilities_screen.dart';
import '../notifications/my_inbox_screen.dart';
import '../operations/meals_screen.dart';
import '../operations/notices_screen.dart';
import '../operations/staff_screen.dart';
import '../operations/tickets_screen.dart';
import '../properties/properties_screen.dart';
import '../shell/admin_shell.dart';
import '../visitors/visitors_screen.dart';
import 'activity_log_screen.dart';
import 'reports_screen.dart';
import 'settings_screen.dart';

/// Hub for everything that does not fit the five primary tabs.
class MoreScreen extends StatefulWidget {
  const MoreScreen({super.key});

  @override
  State<MoreScreen> createState() => _MoreScreenState();
}

class _MoreScreenState extends State<MoreScreen> {
  Future<MyAccess>? _access;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _access ??= ServicesScope.of(context).access.myAccess();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    return FutureBuilder<MyAccess>(
      future: _access,
      builder: (context, snapshot) {
        final me = snapshot.data;
        // Owners implicitly hold every permission; an in-flight load allows all
        // so the menu never flashes empty while `/permissions` is in transit.
        bool can(String permission) =>
            me == null || me.role == 'owner' || me.can(permission);

        final operations = <Widget>[
          if (can('maintenance.manage'))
            _Entry(
              icon: Icons.build_outlined,
              label: 'Maintenance tickets',
              subtitle: 'Track repairs and assign staff',
              builder: (_) => const TicketsScreen(),
            ),
          if (can('maintenance.manage'))
            _Entry(
              icon: Icons.restaurant_menu_outlined,
              label: 'Meal planner',
              subtitle: 'Daily menu and RSVP headcount',
              builder: (_) => const MealsScreen(),
            ),
          if (can('notices.manage'))
            _Entry(
              icon: Icons.campaign_outlined,
              label: 'Notice board',
              subtitle: 'Announcements for residents',
              builder: (_) => const NoticesScreen(),
            ),
          if (can('visitors.manage'))
            _Entry(
              icon: Icons.group_outlined,
              label: 'Visitors',
              subtitle: 'Front-desk passes and check-outs',
              builder: (_) => const VisitorsScreen(),
            ),
          if (can('staff.manage'))
            _Entry(
              icon: Icons.badge_outlined,
              label: 'Staff & attendance',
              subtitle: 'Cleaners, guards, cooks and payroll',
              builder: (_) => const StaffScreen(),
            ),
        ];

        final finance = <Widget>[
          if (can('expenses.manage')) ...[
            _Entry(
              icon: Icons.account_balance_wallet_outlined,
              label: 'Expenses',
              subtitle: 'Salaries, repairs, groceries',
              builder: (_) => const ExpensesScreen(),
            ),
            _Entry(
              icon: Icons.insights_outlined,
              label: 'Expense summary',
              subtitle: 'Income vs expenses by month',
              builder: (_) => const ExpenseSummaryScreen(),
            ),
            _Entry(
              icon: Icons.bolt_outlined,
              label: 'Utilities',
              subtitle: 'Electricity and water readings',
              builder: (_) => const UtilitiesScreen(),
            ),
            _Entry(
              icon: Icons.chair_outlined,
              label: 'Assets',
              subtitle: 'Furniture, appliances, bicycles',
              builder: (_) => const AssetsScreen(),
            ),
          ],
          if (can('reports.view'))
            _Entry(
              icon: Icons.insights_outlined,
              label: 'Reports',
              subtitle: 'Occupancy, dues aging, churn',
              builder: (_) => const ReportsScreen(),
            ),
          _Entry(
            icon: Icons.notifications_active_outlined,
            label: 'My inbox',
            subtitle: 'Rent alerts, ticket updates and pings',
            builder: (_) => const MyInboxScreen(),
          ),
        ];

        final settings = <Widget>[
          if (can('properties.manage'))
            _Entry(
              icon: Icons.apartment_outlined,
              label: 'Properties',
              subtitle: 'Buildings, fine rules and pricing',
              builder: (_) => const PropertiesScreen(),
            ),
          if (can('staff.manage'))
            _Entry(
              icon: Icons.history_outlined,
              label: 'Activity log',
              subtitle: 'Who changed what, and when',
              builder: (_) => const ActivityLogScreen(),
            ),
          if (can('settings.manage'))
            _Entry(
              icon: Icons.settings_outlined,
              label: 'App settings',
              subtitle: 'Server, account and session',
              builder: (_) => const SettingsScreen(),
            ),
        ];

        return Scaffold(
          appBar: const AdminAppBar(title: 'More'),
          body: ListView(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
            children: [
              const _AccountCard(),
              const SizedBox(height: 16),
              if (operations.isNotEmpty)
                _Group(title: 'Operations', children: operations),
              if (finance.isNotEmpty) ...[
                const SizedBox(height: 12),
                _Group(title: 'Finance', children: finance),
              ],
              if (settings.isNotEmpty) ...[
                const SizedBox(height: 12),
                _Group(title: 'Settings', children: settings),
              ],
              const SizedBox(height: 20),
              OutlinedButton.icon(
                onPressed: () => signOut(context),
                icon: const Icon(Icons.logout, size: 18),
                label: const Text('Sign out'),
                style: OutlinedButton.styleFrom(
                  foregroundColor: scheme.error,
                  side: BorderSide(color: scheme.error.withValues(alpha: 0.4)),
                ),
              ),
              const SizedBox(height: 12),
              Center(
                child: Text(
                  'PGMS Console · v1.0.0',
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _AccountCard extends StatelessWidget {
  const _AccountCard();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final auth = context.watch<AuthBloc>().state;
    final workspace = context.watch<WorkspaceBloc>().state;
    final user = auth.user;
    final name = user?.fullName ?? 'Signed in';
    final initials = name
        .trim()
        .split(RegExp(r'\s+'))
        .where((part) => part.isNotEmpty)
        .map((part) => part[0].toUpperCase())
        .take(2)
        .join();

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Row(
          children: [
            InitialsAvatar(initials: initials.isEmpty ? '?' : initials, radius: 26),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    name,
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
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 6,
                    runSpacing: 4,
                    children: [
                      if (user != null) StatusChip(label: titleCase(user.role), dense: true),
                      StatusChip(
                        label: '${workspace.properties.length} properties',
                        dense: true,
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Group extends StatelessWidget {
  const _Group({required this.title, required this.children});

  final String title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(4, 0, 4, 8),
          child: Text(
            title.toUpperCase(),
            style: theme.textTheme.labelSmall?.copyWith(
              letterSpacing: 0.8,
              fontWeight: FontWeight.w700,
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ),
        Card(
          clipBehavior: Clip.antiAlias,
          child: Column(
            children: [
              for (var index = 0; index < children.length; index++) ...[
                if (index > 0) const Divider(height: 1, indent: 56),
                children[index],
              ],
            ],
          ),
        ),
      ],
    );
  }
}

class _Entry extends StatelessWidget {
  const _Entry({
    required this.icon,
    required this.label,
    required this.subtitle,
    required this.builder,
  });

  final IconData icon;
  final String label;
  final String subtitle;
  final WidgetBuilder builder;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return ListTile(
      leading: Container(
        padding: const EdgeInsets.all(8),
        decoration: BoxDecoration(
          color: scheme.primary.withValues(alpha: 0.1),
          borderRadius: BorderRadius.circular(10),
        ),
        child: Icon(icon, size: 20, color: scheme.primary),
      ),
      title: Text(label),
      subtitle: Text(subtitle),
      trailing: const Icon(Icons.chevron_right),
      onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: builder)),
    );
  }
}
