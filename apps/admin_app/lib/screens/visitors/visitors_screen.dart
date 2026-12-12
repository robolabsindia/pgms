import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pgms_core/pgms_core.dart';

import '../../blocs/workspace_bloc.dart';
import '../../services.dart';
import '../../widgets/async_view.dart';
import '../../widgets/confirm.dart';
import 'visitor_detail_screen.dart';

/// Front-desk board: who is on site, who is expected, and what happened today.
class VisitorsScreen extends StatefulWidget {
  const VisitorsScreen({super.key});

  @override
  State<VisitorsScreen> createState() => _VisitorsScreenState();
}

class _VisitorsScreenState extends State<VisitorsScreen> {
  Future<(List<Visitor>, VisitorStats)>? _future;
  String? _scopeId;
  String? _status = 'checked_in';
  String _search = '';

  static const _filters = <String?, String>{
    'checked_in': 'On site',
    'expected': 'Expected',
    'checked_out': 'Checked out',
    null: 'All',
  };

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final scopeId = context.watch<WorkspaceBloc>().state.scopeId;
    if (_future == null || scopeId != _scopeId) {
      _scopeId = scopeId;
      _future = _load();
    }
  }

  Future<(List<Visitor>, VisitorStats)> _load() async {
    final repo = ServicesScope.of(context).visitors;
    final rows = await repo.visitors(
      propertyId: _scopeId,
      status: _status,
      search: _search.trim().isEmpty ? null : _search.trim(),
    );
    final stats = await repo.stats(propertyId: _scopeId);
    return (rows, stats);
  }

  void _reload() {
    setState(() {
      _future = _load();
    });
  }

  Future<void> _checkOut(Visitor visitor) async {
    final ok = await confirmAction(
      context,
      title: 'Check out ${visitor.fullName}?',
      message: 'The visit is closed and the pass cannot be reopened.',
      confirmLabel: 'Check out',
    );
    if (!ok || !mounted) return;
    try {
      await ServicesScope.of(context).visitors.checkOut(visitor.id);
      if (!mounted) return;
      showSnack(context, '${visitor.fullName} checked out');
      _reload();
    } on ApiException catch (error) {
      if (!mounted) return;
      showSnack(context, error.message, error: true);
    }
  }

  Future<void> _admit(Visitor visitor) async {
    try {
      await ServicesScope.of(context).visitors.admit(visitor.id);
      if (!mounted) return;
      showSnack(context, '${visitor.fullName} checked in');
      _reload();
    } on ApiException catch (error) {
      if (!mounted) return;
      showSnack(context, error.message, error: true);
    }
  }

  Future<void> _openSheet({String? tenantId}) async {
    final scopeId = _scopeId;
    if (scopeId == null) {
      showSnack(context, 'Pick a property in the header first', error: true);
      return;
    }
    final saved = await showVisitorSheet(
      context,
      propertyId: scopeId,
      initialTenantId: tenantId,
    );
    if (saved == true) _reload();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Visitors'),
        actions: [
          IconButton(
            tooltip: 'Refresh',
            onPressed: _reload,
            icon: const Icon(Icons.refresh),
          ),
        ],
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(104),
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                child: TextField(
                  decoration: const InputDecoration(
                    isDense: true,
                    hintText: 'Search name, phone or vehicle',
                    prefixIcon: Icon(Icons.search, size: 20),
                  ),
                  onSubmitted: (value) => setState(() {
                    _search = value;
                    _future = _load();
                  }),
                  onChanged: (value) => _search = value,
                ),
              ),
              SizedBox(
                height: 44,
                child: ListView(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  children: [
                    for (final entry in _filters.entries)
                      Padding(
                        padding: const EdgeInsets.only(right: 8, bottom: 8),
                        child: FilterChip(
                          label: Text(entry.value),
                          selected: _status == entry.key,
                          onSelected: (_) => setState(() {
                            _status = entry.key;
                            _future = _load();
                          }),
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _openSheet(),
        icon: const Icon(Icons.person_add_alt),
        label: const Text('Check in'),
      ),
      body: AsyncView<(List<Visitor>, VisitorStats)>(
        future: _future ?? _load(),
        onRetry: _reload,
        isEmpty: (data) => data.$1.isEmpty,
        emptyTitle: 'Nobody here',
        emptyMessage: 'Register a visitor with the button below.',
        emptyIcon: Icons.badge_outlined,
        builder: (context, data) {
          final (visitors, stats) = data;
          return RefreshIndicator(
            onRefresh: () async => _reload(),
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
              children: [
                Row(
                  children: [
                    Expanded(
                      child: _StatTile(
                        label: 'On site',
                        value: '${stats.onSite}',
                        icon: Icons.person_pin_circle_outlined,
                        color: scheme.primary,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: _StatTile(
                        label: 'Expected',
                        value: '${stats.expectedToday}',
                        icon: Icons.schedule_outlined,
                        color: scheme.tertiary,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: _StatTile(
                        label: 'Left today',
                        value: '${stats.checkedOutToday}',
                        icon: Icons.logout_outlined,
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                for (final visitor in visitors) ...[
                  _VisitorTile(
                    visitor: visitor,
                    onTap: () async {
                      await Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) => VisitorDetailScreen(visitorId: visitor.id),
                        ),
                      );
                      _reload();
                    },
                    onCheckOut: visitor.isOnSite ? () => _checkOut(visitor) : null,
                    onAdmit: visitor.isExpected ? () => _admit(visitor) : null,
                  ),
                  const SizedBox(height: 8),
                ],
              ],
            ),
          );
        },
      ),
    );
  }
}

class _StatTile extends StatelessWidget {
  const _StatTile({
    required this.label,
    required this.value,
    required this.icon,
    required this.color,
  });

  final String label;
  final String value;
  final IconData icon;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 10),
        child: Column(
          children: [
            Icon(icon, size: 20, color: color),
            const SizedBox(height: 6),
            Text(
              value,
              style: theme.textTheme.titleLarge?.copyWith(
                fontWeight: FontWeight.w700,
                color: color,
              ),
            ),
            Text(
              label,
              style: theme.textTheme.labelSmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _VisitorTile extends StatelessWidget {
  const _VisitorTile({
    required this.visitor,
    required this.onTap,
    this.onCheckOut,
    this.onAdmit,
  });

  final Visitor visitor;
  final VoidCallback onTap;
  final VoidCallback? onCheckOut;
  final VoidCallback? onAdmit;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final initials = visitor.fullName
        .trim()
        .split(RegExp(r'\s+'))
        .where((part) => part.isNotEmpty)
        .map((part) => part[0].toUpperCase())
        .take(2)
        .join();

    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  InitialsAvatar(initials: initials.isEmpty ? '?' : initials, radius: 20),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          visitor.fullName,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.titleSmall?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        Text(
                          [
                            if (visitor.tenantName != null) 'For ${visitor.tenantName}',
                            if (visitor.tenantRoom != null) 'Room ${visitor.tenantRoom}',
                          ].join(' · '),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: scheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  StatusChip(
                    label: visitor.statusLabel,
                    dense: true,
                    color: visitor.isOnSite ? scheme.primary : null,
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  if (visitor.isBlacklisted)
                    StatusChip(label: 'Blacklisted', dense: true, color: scheme.error),
                  if (visitor.phone.isNotEmpty)
                    Text(
                      visitor.phone,
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  if (visitor.hasVehicle)
                    Text(
                      visitor.vehicleNo,
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  Text(
                    visitor.isOnSite
                        ? 'On site ${visitor.durationLabel()}'
                        : relativeTime(visitor.createdAt),
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
              if (onCheckOut != null || onAdmit != null) ...[
                const SizedBox(height: 8),
                Row(
                  children: [
                    if (onAdmit != null)
                      TextButton.icon(
                        onPressed: onAdmit,
                        icon: const Icon(Icons.login, size: 16),
                        label: const Text('Check in'),
                      ),
                    if (onCheckOut != null)
                      TextButton.icon(
                        onPressed: onCheckOut,
                        icon: const Icon(Icons.logout, size: 16),
                        label: const Text('Check out'),
                      ),
                  ],
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// Bottom sheet used to register a pass or admit someone immediately.
Future<bool?> showVisitorSheet(
  BuildContext context, {
  required String propertyId,
  String? initialTenantId,
}) {
  return showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (context) => Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: _VisitorSheet(propertyId: propertyId, initialTenantId: initialTenantId),
    ),
  );
}

class _VisitorSheet extends StatefulWidget {
  const _VisitorSheet({required this.propertyId, this.initialTenantId});

  final String propertyId;
  final String? initialTenantId;

  @override
  State<_VisitorSheet> createState() => _VisitorSheetState();
}

class _VisitorSheetState extends State<_VisitorSheet> {
  final _name = TextEditingController();
  final _phone = TextEditingController();
  final _purpose = TextEditingController();
  final _idNumber = TextEditingController();
  final _vehicle = TextEditingController();
  final _notes = TextEditingController();

  List<Tenant> _tenants = const [];
  String? _tenantId;
  String _relation = 'friend';
  bool _expected = false;
  DateTime _expectedAt = DateTime.now().add(const Duration(hours: 2));
  bool _busy = false;
  bool _loading = true;
  String? _error;

  static const _relations = ['friend', 'family', 'parent', 'colleague', 'delivery', 'other'];
  bool _loaded = false;

  @override
  void initState() {
    super.initState();
    _tenantId = widget.initialTenantId;
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_loaded) {
      _loaded = true;
      _load();
    }
  }

  @override
  void dispose() {
    _name.dispose();
    _phone.dispose();
    _purpose.dispose();
    _idNumber.dispose();
    _vehicle.dispose();
    _notes.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final tenants = await ServicesScope.of(context).tenants.list(
            propertyId: widget.propertyId,
            status: 'active',
          );
      if (!mounted) return;
      setState(() {
        _tenants = tenants;
        _loading = false;
      });
    } on ApiException catch (error) {
      if (!mounted) return;
      setState(() {
        _error = error.message;
        _loading = false;
      });
    }
  }

  Future<void> _submit() async {
    if (_name.text.trim().isEmpty) {
      setState(() => _error = 'Visitor name is required');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final repo = ServicesScope.of(context).visitors;
      if (_expected) {
        await repo.register(
          propertyId: widget.propertyId,
          fullName: _name.text.trim(),
          tenantId: _tenantId,
          phone: _phone.text.trim(),
          relation: _relation,
          purpose: _purpose.text.trim(),
          idNumber: _idNumber.text.trim(),
          vehicleNo: _vehicle.text.trim(),
          notes: _notes.text.trim(),
          expectedAt: _expectedAt,
        );
      } else {
        await repo.checkIn(
          propertyId: widget.propertyId,
          fullName: _name.text.trim(),
          tenantId: _tenantId,
          phone: _phone.text.trim(),
          relation: _relation,
          purpose: _purpose.text.trim(),
          idNumber: _idNumber.text.trim(),
          vehicleNo: _vehicle.text.trim(),
          notes: _notes.text.trim(),
        );
      }
      if (!mounted) return;
      Navigator.of(context).pop(true);
    } on ApiException catch (error) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = error.message;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'Check in a visitor',
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 12),
              if (_loading)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 24),
                  child: Center(child: CircularProgressIndicator()),
                )
              else ...[
                TextField(
                  controller: _name,
                  decoration: const InputDecoration(labelText: 'Visitor name *'),
                  textCapitalization: TextCapitalization.words,
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: _phone,
                  decoration: const InputDecoration(labelText: 'Phone'),
                  keyboardType: TextInputType.phone,
                ),
                const SizedBox(height: 8),
                DropdownButtonFormField<String?>(
                  initialValue: _tenantId,
                  decoration: const InputDecoration(labelText: 'Visiting'),
                  items: [
                    const DropdownMenuItem<String?>(value: null, child: Text('Not specified')),
                    for (final tenant in _tenants)
                      DropdownMenuItem<String?>(value: tenant.id, child: Text(tenant.fullName)),
                  ],
                  onChanged: (value) => setState(() => _tenantId = value),
                ),
                const SizedBox(height: 8),
                DropdownButtonFormField<String>(
                  initialValue: _relation,
                  decoration: const InputDecoration(labelText: 'Relation'),
                  items: [
                    for (final relation in _relations)
                      DropdownMenuItem(value: relation, child: Text(titleCase(relation))),
                  ],
                  onChanged: (value) => setState(() => _relation = value ?? 'friend'),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: _purpose,
                  decoration: const InputDecoration(labelText: 'Purpose'),
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _idNumber,
                        decoration: const InputDecoration(labelText: 'ID number'),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: TextField(
                        controller: _vehicle,
                        decoration: const InputDecoration(labelText: 'Vehicle no.'),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: _notes,
                  decoration: const InputDecoration(labelText: 'Notes'),
                  maxLines: 2,
                ),
                const SizedBox(height: 4),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  value: _expected,
                  title: const Text('Expected later'),
                  subtitle: const Text('Register the pass now and admit on arrival'),
                  onChanged: (value) => setState(() => _expected = value),
                ),
                if (_expected)
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: const Icon(Icons.event_outlined),
                    title: const Text('Expected at'),
                    subtitle: Text('${shortDate(_expectedAt)} · ${_timeLabel(_expectedAt)}'),
                    trailing: const Icon(Icons.edit_outlined, size: 18),
                    onTap: _pickExpectedAt,
                  ),
                if (_error != null) ...[
                  const SizedBox(height: 8),
                  Text(
                    _error!,
                    style: TextStyle(color: theme.colorScheme.error),
                  ),
                ],
                const SizedBox(height: 14),
                FilledButton.icon(
                  onPressed: _busy ? null : _submit,
                  icon: _busy
                      ? const SizedBox(
                          height: 16,
                          width: 16,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : Icon(_expected ? Icons.event_available : Icons.login),
                  label: Text(_expected ? 'Register pass' : 'Check in now'),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  static String _timeLabel(DateTime value) {
    final hour = value.hour % 12 == 0 ? 12 : value.hour % 12;
    final minute = value.minute.toString().padLeft(2, '0');
    final suffix = value.hour < 12 ? 'am' : 'pm';
    return '$hour:$minute $suffix';
  }

  Future<void> _pickExpectedAt() async {
    final now = DateTime.now();
    final date = await showDatePicker(
      context: context,
      initialDate: _expectedAt,
      firstDate: DateTime(now.year, now.month, now.day),
      lastDate: now.add(const Duration(days: 90)),
    );
    if (date == null || !mounted) return;
    final time = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(_expectedAt),
    );
    if (time == null || !mounted) return;
    setState(() {
      _expectedAt = DateTime(date.year, date.month, date.day, time.hour, time.minute);
    });
  }
}
