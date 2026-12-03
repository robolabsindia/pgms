import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pgms_core/pgms_core.dart';

import '../../blocs/auth_bloc.dart';
import '../../blocs/workspace_bloc.dart';
import '../../services.dart';
import '../billing/invoices_screen.dart';
import '../dashboard/dashboard_screen.dart';
import '../more/more_screen.dart';
import '../properties/rooms_screen.dart';
import '../tenants/tenants_screen.dart';

/// Root scaffold for the admin console: bottom navigation on phones, a rail on
/// wide screens.
///
/// Every tab except Dashboard and More is gated by a permission so staff only
/// see the areas they are allowed to open.
class AdminShell extends StatefulWidget {
  const AdminShell({super.key});

  @override
  State<AdminShell> createState() => _AdminShellState();
}

class _AdminShellState extends State<AdminShell> {
  int _index = 0;
  Future<MyAccess>? _access;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _access ??= ServicesScope.of(context).access.myAccess();
  }

  @override
  Widget build(BuildContext context) {
    final wide = MediaQuery.sizeOf(context).width >= 900;

    return FutureBuilder<MyAccess>(
      future: _access,
      builder: (context, snapshot) {
        final me = snapshot.data;
        // Owners implicitly hold every permission. A pending or failed load
        // also allows everything so the shell never flashes a reduced menu or
        // locks someone out over a transient `/permissions` error.
        bool can(String permission) =>
            me == null || me.role == 'owner' || me.can(permission);

        final destinations = <_Destination>[
          _Destination(
            label: 'Dashboard',
            icon: Icons.dashboard_outlined,
            selectedIcon: Icons.dashboard_rounded,
            builder: (context) => const DashboardScreen(),
          ),
          if (can('tenants.manage'))
            _Destination(
              label: 'Rooms',
              icon: Icons.meeting_room_outlined,
              selectedIcon: Icons.meeting_room_rounded,
              builder: (context) => const RoomsScreen(),
            ),
          if (can('tenants.manage'))
            _Destination(
              label: 'Tenants',
              icon: Icons.people_outline,
              selectedIcon: Icons.people_rounded,
              builder: (context) => const TenantsScreen(),
            ),
          if (can('rent.manage'))
            _Destination(
              label: 'Billing',
              icon: Icons.receipt_long_outlined,
              selectedIcon: Icons.receipt_long_rounded,
              builder: (context) => const InvoicesScreen(),
            ),
          _Destination(
            label: 'More',
            icon: Icons.grid_view_outlined,
            selectedIcon: Icons.grid_view_rounded,
            builder: (context) => const MoreScreen(),
          ),
        ];

        // The list shrinks as permissions are stripped, so clamp the selection
        // instead of handing an out-of-range index to the nav widgets.
        final index = _index < destinations.length ? _index : 0;

        return BlocListener<WorkspaceBloc, WorkspaceState>(
          listenWhen: (previous, current) => previous.error != current.error,
          listener: (context, state) {
            if (state.error != null) {
              ScaffoldMessenger.of(context)
                ..hideCurrentSnackBar()
                ..showSnackBar(SnackBar(content: Text(state.error!)));
            }
          },
          child: Scaffold(
            body: SafeArea(
              child: wide
                  ? Row(
                      children: [
                        NavigationRail(
                          selectedIndex: index,
                          onDestinationSelected: (value) =>
                              setState(() => _index = value),
                          labelType: NavigationRailLabelType.all,
                          leading: const Padding(
                            padding: EdgeInsets.symmetric(vertical: 12),
                            child: _BrandMark(),
                          ),
                          destinations: [
                            for (final destination in destinations)
                              NavigationRailDestination(
                                icon: Icon(destination.icon),
                                selectedIcon: Icon(destination.selectedIcon),
                                label: Text(destination.label),
                              ),
                          ],
                        ),
                        const VerticalDivider(width: 1),
                        Expanded(child: destinations[index].builder(context)),
                      ],
                    )
                  : destinations[index].builder(context),
            ),
            bottomNavigationBar: wide
                ? null
                : NavigationBar(
                    selectedIndex: index,
                    onDestinationSelected: (value) =>
                        setState(() => _index = value),
                    destinations: [
                      for (final destination in destinations)
                        NavigationDestination(
                          icon: Icon(destination.icon),
                          selectedIcon: Icon(destination.selectedIcon),
                          label: destination.label,
                        ),
                    ],
                  ),
          ),
        );
      },
    );
  }
}

class _Destination {
  const _Destination({
    required this.label,
    required this.icon,
    required this.selectedIcon,
    required this.builder,
  });

  final String label;
  final IconData icon;
  final IconData selectedIcon;
  final WidgetBuilder builder;
}

class _BrandMark extends StatelessWidget {
  const _BrandMark();

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      height: 40,
      width: 40,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: scheme.primary,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Icon(Icons.apartment_rounded, color: scheme.onPrimary, size: 22),
    );
  }
}

/// Sign-out confirmation shared by the More screen and app settings.
Future<void> signOut(BuildContext context) async {
  final confirmed = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      title: const Text('Sign out?'),
      content: const Text(
        'You will need to sign in again to manage properties.',
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(false),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () => Navigator.of(context).pop(true),
          child: const Text('Sign out'),
        ),
      ],
    ),
  );
  if (confirmed == true && context.mounted) {
    context.read<AuthBloc>().add(const AuthLogoutRequested());
  }
}
