import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pgms_core/pgms_core.dart';

import '../../blocs/workspace_bloc.dart';
import '../../services.dart';
import '../../widgets/admin_app_bar.dart';
import '../../widgets/async_view.dart';
import 'tenant_detail_screen.dart';
import 'tenant_form.dart';

class TenantsScreen extends StatefulWidget {
  const TenantsScreen({super.key});

  @override
  State<TenantsScreen> createState() => _TenantsScreenState();
}

class _TenantsScreenState extends State<TenantsScreen> {
  final _searchController = TextEditingController();
  Future<List<Tenant>>? _future;
  String? _scopeId;
  String _search = '';
  String? _status;

  static const _statuses = <(String?, String)>[
    (null, 'All'),
    ('active', 'Active'),
    ('moved_out', 'Moved out'),
    ('inactive', 'Inactive'),
  ];

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final scopeId = context.watch<WorkspaceBloc>().state.scopeId;
    if (scopeId != _scopeId) {
      _scopeId = scopeId;
      _future = _load();
    }
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<List<Tenant>> _load() => ServicesScope.of(context).tenants.list(
        propertyId: _scopeId,
        search: _search.isEmpty ? null : _search,
        status: _status,
      );

  void _reload() {
    setState(() {
      _future = _load();
    });
  }

  Future<void> _onboard() async {
    final created = await showTenantForm(context, propertyId: _scopeId);
    if (created == true) _reload();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AdminAppBar(
        title: 'Tenants',
        actions: [
          IconButton(
            tooltip: 'Refresh',
            onPressed: _reload,
            icon: const Icon(Icons.refresh),
          ),
        ],
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(108),
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                child: TextField(
                  controller: _searchController,
                  textInputAction: TextInputAction.search,
                  decoration: InputDecoration(
                    hintText: 'Search name, email or phone',
                    prefixIcon: const Icon(Icons.search),
                    isDense: true,
                    suffixIcon: _search.isEmpty
                        ? null
                        : IconButton(
                            icon: const Icon(Icons.clear),
                            onPressed: () {
                              _searchController.clear();
                              setState(() => _search = '');
                              _reload();
                            },
                          ),
                  ),
                  onSubmitted: (value) {
                    setState(() => _search = value.trim());
                    _reload();
                  },
                ),
              ),
              SizedBox(
                height: 40,
                child: ListView(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  children: [
                    for (final entry in _statuses)
                      Padding(
                        padding: const EdgeInsets.only(right: 8),
                        child: ChoiceChip(
                          label: Text(entry.$2),
                          selected: _status == entry.$1,
                          onSelected: (_) {
                            setState(() => _status = entry.$1);
                            _reload();
                          },
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
      body: AsyncView<List<Tenant>>(
        future: _future ?? _load(),
        onRetry: _reload,
        isEmpty: (tenants) => tenants.isEmpty,
        emptyTitle: _search.isEmpty ? 'No tenants yet' : 'No matches',
        emptyMessage: _search.isEmpty
            ? 'Onboard your first resident to start billing.'
            : 'Try a different name, email or phone number.',
        emptyIcon: Icons.people_outline,
        emptyActionLabel: _search.isEmpty ? 'Onboard tenant' : null,
        onEmptyAction: _search.isEmpty ? _onboard : null,
        builder: (context, tenants) => RefreshIndicator(
          onRefresh: () async => _reload(),
          child: ListView.separated(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
            itemCount: tenants.length,
            separatorBuilder: (_, _) => const SizedBox(height: 8),
            itemBuilder: (context, index) {
              final tenant = tenants[index];
              return _TenantTile(
                tenant: tenant,
                onTap: () async {
                  await Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => TenantDetailScreen(tenantId: tenant.id),
                    ),
                  );
                  _reload();
                },
              );
            },
          ),
        ),
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _onboard,
        icon: const Icon(Icons.person_add_alt),
        label: const Text('Onboard'),
      ),
    );
  }
}

class _TenantTile extends StatelessWidget {
  const _TenantTile({required this.tenant, required this.onTap});

  final Tenant tenant;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    return Card(
      margin: EdgeInsets.zero,
      child: ListTile(
        onTap: onTap,
        leading: InitialsAvatar(initials: tenant.initials),
        title: Row(
          children: [
            Flexible(
              child: Text(
                tenant.fullName,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.bodyLarge?.copyWith(
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            if (tenant.kycVerified) ...[
              const SizedBox(width: 6),
              Icon(Icons.verified, size: 15, color: scheme.primary),
            ],
          ],
        ),
        subtitle: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const SizedBox(height: 2),
            Text(
              tenant.hasActiveTenancy
                  ? '${tenant.locationLabel} · ${tenant.propertyName ?? ''}'
                  : tenant.isMovedOut
                      ? 'Moved out${tenant.movedOutAt == null ? '' : ' · ${shortDate(tenant.movedOutAt!)}'}'
                      : 'No active tenancy',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.bodySmall?.copyWith(
                color: scheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 4),
            Row(
              children: [
                StatusChip(
                  label: switch (tenant.status) {
                    'moved_out' => 'Moved out',
                    'inactive' => 'Inactive',
                    _ => tenant.hasActiveTenancy ? 'Active' : 'Unassigned',
                  },
                  dense: true,
                ),
                if (tenant.rentAmount != null) ...[
                  const SizedBox(width: 8),
                  Text(
                    '${inr(tenant.rentAmount!)}/mo',
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ],
            ),
          ],
        ),
        isThreeLine: true,
        trailing: const Icon(Icons.chevron_right),
      ),
    );
  }
}
