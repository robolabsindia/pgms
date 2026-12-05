import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pgms_core/pgms_core.dart';

import '../../blocs/workspace_bloc.dart';
import '../../services.dart';
import '../../widgets/async_view.dart';
import '../../widgets/confirm.dart';

/// Staff roster with roles, permissions, property grants and attendance.
class StaffScreen extends StatefulWidget {
  const StaffScreen({super.key});

  @override
  State<StaffScreen> createState() => _StaffScreenState();
}

class _StaffScreenState extends State<StaffScreen> {
  Future<List<StaffMember>>? _future;
  Future<List<AttendanceRecord>>? _attendance;
  String? _scopeId;
  bool _showInactive = false;
  final DateTime _day = DateTime.now();

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final scopeId = context.watch<WorkspaceBloc>().state.scopeId;
    if (_future == null || scopeId != _scopeId) {
      _scopeId = scopeId;
      _future = _load();
      _attendance = _loadAttendance();
    }
  }

  Future<List<StaffMember>> _load() => ServicesScope.of(context).staff.list(
        propertyId: _scopeId,
        includeInactive: _showInactive,
      );

  Future<List<AttendanceRecord>> _loadAttendance() =>
      ServicesScope.of(context).staff.attendance(day: isoDate(_day));

  void _reload() => setState(() {
        _future = _load();
        _attendance = _loadAttendance();
      });

  Future<void> _add() async {
    final propertyId = _scopeId;
    if (propertyId == null) {
      showSnack(context, 'Pick a single property first', error: true);
      return;
    }
    final added = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (context) => Padding(
        padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
        child: _StaffSheet(propertyId: propertyId),
      ),
    );
    if (added == true) _reload();
  }

  Future<void> _edit(StaffMember member) async {
    final saved = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (context) => Padding(
        padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
        child: _StaffSheet(propertyId: member.propertyId, member: member),
      ),
    );
    if (saved == true) _reload();
  }

  Future<void> _mark(StaffMember member, String status) async {
    try {
      await ServicesScope.of(context).staff.markAttendance(
            staffId: member.id,
            day: _day,
            status: status,
          );
      if (!mounted) return;
      setState(() {
        _attendance = _loadAttendance();
      });
    } on ApiException catch (error) {
      if (!mounted) return;
      showSnack(context, error.message, error: true);
    }
  }

  Future<void> _toggleActive(StaffMember member) async {
    final confirmed = await confirmAction(
      context,
      title: member.isActive ? 'Deactivate staff?' : 'Restore staff?',
      message: member.isActive
          ? '${member.fullName ?? 'This staff member'} keeps their history but can no longer sign in.'
          : '${member.fullName ?? 'This staff member'} can sign in again with the old password.',
      confirmLabel: member.isActive ? 'Deactivate' : 'Restore',
      destructive: member.isActive,
    );
    if (!confirmed || !mounted) return;
    try {
      final repo = ServicesScope.of(context).staff;
      await (member.isActive ? repo.deactivate(member.id) : repo.restore(member.id));
      _reload();
    } on ApiException catch (error) {
      if (!mounted) return;
      showSnack(context, error.message, error: true);
    }
  }

  Future<void> _manageAccess(StaffMember member) async {
    final changed = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (context) => Padding(
        padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
        child: _AccessSheet(member: member),
      ),
    );
    if (changed == true) _reload();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Staff'),
        actions: [
          IconButton(
            tooltip: _showInactive ? 'Hide inactive' : 'Show inactive',
            onPressed: () => setState(() {
              _showInactive = !_showInactive;
              _future = _load();
            }),
            icon: Icon(
              _showInactive ? Icons.visibility_off_outlined : Icons.visibility_outlined,
            ),
          ),
          IconButton(
            tooltip: 'Refresh',
            onPressed: _reload,
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _add,
        icon: const Icon(Icons.person_add_alt),
        label: const Text('Add staff'),
      ),
      body: AsyncView<List<StaffMember>>(
        future: _future ?? _load(),
        onRetry: _reload,
        isEmpty: (staff) => staff.isEmpty,
        emptyTitle: 'No staff yet',
        emptyMessage: 'Add cleaners, guards and cooks to track attendance and payroll.',
        emptyIcon: Icons.badge_outlined,
        builder: (context, staff) {
          final payroll = staff.fold<double>(0, (sum, s) => sum + s.salary);
          final active = staff.where((s) => s.isActive).length;
          return RefreshIndicator(
            onRefresh: () async => _reload(),
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
              children: [
                Row(
                  children: [
                    Expanded(
                      child: KpiTile(
                        label: 'Active team',
                        value: '$active',
                        caption: '${staff.length} on record',
                        icon: Icons.groups_outlined,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: KpiTile(
                        label: 'Monthly payroll',
                        value: inr(payroll, compact: true),
                        icon: Icons.payments_outlined,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                FutureBuilder<List<AttendanceRecord>>(
                  future: _attendance,
                  builder: (context, snapshot) {
                    final records = snapshot.data ?? const <AttendanceRecord>[];
                    final byStaff = {for (final record in records) record.staffId: record};
                    return Column(
                      children: [
                        for (final member in staff)
                          _StaffCard(
                            member: member,
                            today: byStaff[member.id],
                            onEdit: () => _edit(member),
                            onAccess: () => _manageAccess(member),
                            onToggleActive: () => _toggleActive(member),
                            onMark: (status) => _mark(member, status),
                          ),
                      ],
                    );
                  },
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}

class _StaffCard extends StatelessWidget {
  const _StaffCard({
    required this.member,
    required this.today,
    required this.onEdit,
    required this.onAccess,
    required this.onToggleActive,
    required this.onMark,
  });

  final StaffMember member;
  final AttendanceRecord? today;
  final VoidCallback onEdit;
  final VoidCallback onAccess;
  final VoidCallback onToggleActive;
  final ValueChanged<String> onMark;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final muted = theme.textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant);

    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 12, 8, 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                InitialsAvatar(initials: _initials(member.fullName), radius: 18),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        member.fullName ?? 'Staff',
                        style: theme.textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        [
                          if (member.designation.isNotEmpty) titleCase(member.designation),
                          '${inr(member.salary)}/mo',
                        ].join(' · '),
                        style: muted,
                      ),
                    ],
                  ),
                ),
                PopupMenuButton<String>(
                  tooltip: 'Actions',
                  onSelected: (value) {
                    switch (value) {
                      case 'edit':
                        onEdit();
                      case 'access':
                        onAccess();
                      case 'toggle':
                        onToggleActive();
                    }
                  },
                  itemBuilder: (context) => [
                    const PopupMenuItem(value: 'edit', child: Text('Edit details')),
                    const PopupMenuItem(value: 'access', child: Text('Property access')),
                    PopupMenuItem(
                      value: 'toggle',
                      child: Text(member.isActive ? 'Deactivate' : 'Restore'),
                    ),
                  ],
                ),
              ],
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 6,
              runSpacing: 4,
              children: [
                StatusChip(label: member.displayRole, dense: true),
                StatusChip(
                  label: member.allProperties
                      ? 'All properties'
                      : member.accessPropertyIds.isEmpty
                          ? member.propertyName ?? 'Home property'
                          : '${member.accessPropertyIds.length + 1} properties',
                  dense: true,
                  color: scheme.primary,
                ),
                if (!member.isActive)
                  StatusChip(label: 'Inactive', dense: true, color: scheme.outline),
              ],
            ),
            const SizedBox(height: 8),
            ExpansionTile(
              tilePadding: EdgeInsets.zero,
              childrenPadding: const EdgeInsets.only(bottom: 4),
              shape: const Border(),
              collapsedShape: const Border(),
              title: Text('${member.effectivePermissions.length} permissions', style: muted),
              children: [
                Align(
                  alignment: Alignment.centerLeft,
                  child: Wrap(
                    spacing: 6,
                    runSpacing: 4,
                    children: [
                      for (final permission in member.effectivePermissions)
                        StatusChip(
                          label: PermissionCatalogue.label(permission),
                          dense: true,
                          color: scheme.primary,
                        ),
                      if (member.effectivePermissions.isEmpty)
                        Text('No capabilities granted', style: muted),
                    ],
                  ),
                ),
                if (member.responsibilities.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: Text(member.responsibilities, style: muted),
                    ),
                  ),
              ],
            ),
            Wrap(
              spacing: 8,
              children: [
                for (final status in const ['present', 'leave', 'absent'])
                  ChoiceChip(
                    label: Text(titleCase(status)),
                    selected: today?.status == status,
                    onSelected: member.isActive ? (_) => onMark(status) : null,
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  static String _initials(String? name) {
    if (name == null || name.trim().isEmpty) return '?';
    final parts = name.trim().split(RegExp(r'\s+'));
    if (parts.length == 1) return parts.first.substring(0, 1).toUpperCase();
    return (parts.first.substring(0, 1) + parts.last.substring(0, 1)).toUpperCase();
  }
}

class _StaffSheet extends StatefulWidget {
  const _StaffSheet({required this.propertyId, this.member});

  final String propertyId;
  final StaffMember? member;

  @override
  State<_StaffSheet> createState() => _StaffSheetState();
}

class _StaffSheetState extends State<_StaffSheet> {
  final _name = TextEditingController();
  final _email = TextEditingController();
  final _phone = TextEditingController();
  final _designation = TextEditingController();
  final _salary = TextEditingController();
  final _responsibilities = TextEditingController();
  late DateTime _joinedOn;
  late String _role;
  late Set<String> _permissions;
  bool _allProperties = false;
  bool _busy = false;

  bool get _editing => widget.member != null;

  @override
  void initState() {
    super.initState();
    final member = widget.member;
    _joinedOn = member?.joinedOn ?? DateTime.now();
    _role = member?.role ?? 'warden';
    _permissions = {...?member?.permissions};
    _allProperties = member?.allProperties ?? false;
    if (member != null) {
      _name.text = member.fullName ?? '';
      _email.text = member.email ?? '';
      _phone.text = member.phone ?? '';
      _designation.text = member.designation;
      _salary.text = member.salary == 0 ? '' : '${member.salary.round()}';
      _responsibilities.text = member.responsibilities;
    }
  }

  @override
  void dispose() {
    _name.dispose();
    _email.dispose();
    _phone.dispose();
    _designation.dispose();
    _salary.dispose();
    _responsibilities.dispose();
    super.dispose();
  }

  void _applyRoleDefaults(String role) {
    setState(() {
      _role = role;
      _permissions = {...?PermissionCatalogue.roleDefaults[role]};
    });
  }

  Future<void> _submit() async {
    if (_name.text.trim().isEmpty || _email.text.trim().isEmpty) {
      showSnack(context, 'Name and email are required', error: true);
      return;
    }
    setState(() => _busy = true);
    final repo = ServicesScope.of(context).staff;
    try {
      if (_editing) {
        await repo.update(
          widget.member!.id,
          fullName: _name.text.trim(),
          phone: _phone.text.trim(),
          designation: _designation.text.trim(),
          salary: double.tryParse(_salary.text.trim()) ?? 0,
          role: _role,
          responsibilities: _responsibilities.text.trim(),
          permissions: _permissions.toList(),
          allProperties: _allProperties,
        );
      } else {
        await repo.create(
          propertyId: widget.propertyId,
          fullName: _name.text.trim(),
          email: _email.text.trim(),
          password: 'staff123',
          joinedOn: _joinedOn,
          phone: _phone.text.trim(),
          designation: _designation.text.trim(),
          salary: double.tryParse(_salary.text.trim()) ?? 0,
          role: _role,
          responsibilities: _responsibilities.text.trim(),
          permissions: _permissions.toList(),
          allProperties: _allProperties,
        );
      }
      if (!mounted) return;
      Navigator.of(context).pop(true);
    } on ApiException catch (error) {
      if (!mounted) return;
      setState(() => _busy = false);
      showSnack(context, error.message, error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              _editing ? 'Edit staff member' : 'Add staff member',
              style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 16),
            TextField(
              controller: _name,
              decoration: const InputDecoration(labelText: 'Full name'),
              textCapitalization: TextCapitalization.words,
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _email,
              decoration: const InputDecoration(labelText: 'Email'),
              keyboardType: TextInputType.emailAddress,
              enabled: !_editing,
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _phone,
              decoration: const InputDecoration(labelText: 'Phone'),
              keyboardType: TextInputType.phone,
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _designation,
                    decoration: const InputDecoration(labelText: 'Designation'),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: TextField(
                    controller: _salary,
                    decoration: const InputDecoration(
                      labelText: 'Salary',
                      prefixText: '₹ ',
                    ),
                    keyboardType: TextInputType.number,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            DropdownButtonFormField<String>(
              initialValue: _role,
              decoration: const InputDecoration(labelText: 'Role'),
              items: [
                for (final role in StaffRoles.all)
                  DropdownMenuItem(value: role, child: Text(StaffRoles.label(role))),
              ],
              onChanged: (value) {
                if (value != null) _applyRoleDefaults(value);
              },
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _responsibilities,
              decoration: const InputDecoration(
                labelText: 'Responsibilities',
                hintText: 'Cleaning, breakfast, night shift',
              ),
              maxLines: 2,
            ),
            if (!_editing) ...[
              const SizedBox(height: 12),
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Joined on'),
                subtitle: Text(shortDate(_joinedOn)),
                trailing: const Icon(Icons.calendar_today_outlined),
                onTap: () async {
                  final picked = await showDatePicker(
                    context: context,
                    initialDate: _joinedOn,
                    firstDate: DateTime(2020),
                    lastDate: DateTime.now(),
                  );
                  if (picked != null) setState(() => _joinedOn = picked);
                },
              ),
            ],
            const SizedBox(height: 8),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              value: _allProperties,
              onChanged: (value) => setState(() => _allProperties = value),
              title: const Text('All properties'),
              subtitle: const Text('Without this, only the home property is reachable'),
            ),
            const SizedBox(height: 8),
            Text(
              'PERMISSIONS',
              style: theme.textTheme.labelSmall?.copyWith(
                letterSpacing: 0.8,
                fontWeight: FontWeight.w700,
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 4),
            for (final key in PermissionCatalogue.all)
              CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                dense: true,
                value: _permissions.contains(key),
                onChanged: (value) => setState(() {
                  if (value == true) {
                    _permissions.add(key);
                  } else {
                    _permissions.remove(key);
                  }
                }),
                title: Text(PermissionCatalogue.label(key)),
                subtitle: Text(
                  PermissionCatalogue.describe(key),
                  style: theme.textTheme.bodySmall,
                ),
              ),
            const SizedBox(height: 16),
            FilledButton(
              onPressed: _busy ? null : _submit,
              child: _busy
                  ? const SizedBox(
                      height: 18,
                      width: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : Text(_editing ? 'Save changes' : 'Add staff'),
            ),
          ],
        ),
      ),
    );
  }
}

/// Grants and revokes cross-property access for one staff member.
class _AccessSheet extends StatefulWidget {
  const _AccessSheet({required this.member});

  final StaffMember member;

  @override
  State<_AccessSheet> createState() => _AccessSheetState();
}

class _AccessSheetState extends State<_AccessSheet> {
  Future<List<StaffAccessGrant>>? _grants;
  Future<List<Property>>? _properties;
  String? _propertyId;
  bool _busy = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _grants ??= ServicesScope.of(context).staff.access(widget.member.id);
    _properties ??= ServicesScope.of(context).properties.list();
  }

  void _reload() => setState(() {
        _grants = ServicesScope.of(context).staff.access(widget.member.id);
      });

  Future<void> _grant() async {
    final propertyId = _propertyId;
    if (propertyId == null) return;
    setState(() => _busy = true);
    try {
      await ServicesScope.of(context).staff.grantAccess(
            widget.member.id,
            propertyId: propertyId,
          );
      if (!mounted) return;
      setState(() {
        _busy = false;
        _propertyId = null;
      });
      _reload();
    } on ApiException catch (error) {
      if (!mounted) return;
      setState(() => _busy = false);
      showSnack(context, error.message, error: true);
    }
  }

  Future<void> _revoke(StaffAccessGrant grant) async {
    try {
      await ServicesScope.of(context).staff.revokeAccess(widget.member.id, grant.id);
      if (!mounted) return;
      _reload();
      Navigator.of(context).pop(true);
    } on ApiException catch (error) {
      if (!mounted) return;
      showSnack(context, error.message, error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Property access',
              style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 4),
            Text(
              widget.member.fullName ?? 'Staff member',
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            if (widget.member.allProperties)
              Padding(
                padding: const EdgeInsets.only(top: 12),
                child: Text(
                  'This member can already reach every property. Turn "All properties" '
                  'off in Edit details to restrict them.',
                  style: theme.textTheme.bodySmall,
                ),
              ),
            const SizedBox(height: 16),
            FutureBuilder<List<StaffAccessGrant>>(
              future: _grants,
              builder: (context, snapshot) {
                if (snapshot.connectionState == ConnectionState.waiting) {
                  return const Padding(
                    padding: EdgeInsets.symmetric(vertical: 24),
                    child: Center(child: CircularProgressIndicator()),
                  );
                }
                final grants = snapshot.data ?? const <StaffAccessGrant>[];
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    FutureBuilder<List<Property>>(
                      future: _properties,
                      builder: (context, propertySnapshot) {
                        final properties = propertySnapshot.data ?? const <Property>[];
                        final taken = <String>{
                          widget.member.propertyId,
                          for (final grant in grants) grant.propertyId,
                        };
                        final choices = properties
                            .where((property) => !taken.contains(property.id))
                            .toList(growable: false);
                        return Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            DropdownButtonFormField<String>(
                              initialValue: _propertyId,
                              decoration: const InputDecoration(labelText: 'Add a property'),
                              items: [
                                for (final property in choices)
                                  DropdownMenuItem(
                                    value: property.id,
                                    child: Text(property.name),
                                  ),
                              ],
                              onChanged: (value) => setState(() => _propertyId = value),
                            ),
                            const SizedBox(height: 8),
                            FilledButton.tonal(
                              onPressed: _busy || _propertyId == null ? null : _grant,
                              child: const Text('Grant access'),
                            ),
                          ],
                        );
                      },
                    ),
                    const SizedBox(height: 20),
                    Text(
                      'GRANTED PROPERTIES',
                      style: theme.textTheme.labelSmall?.copyWith(
                        letterSpacing: 0.8,
                        fontWeight: FontWeight.w700,
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(height: 8),
                    if (grants.isEmpty)
                      Text(
                        'No extra properties yet.',
                        style: theme.textTheme.bodySmall,
                      )
                    else
                      for (final grant in grants)
                        ListTile(
                          contentPadding: EdgeInsets.zero,
                          leading: const Icon(Icons.apartment_outlined),
                          title: Text(grant.propertyName ?? 'Property'),
                          subtitle: Text(grant.canManage ? 'Manage access' : 'Read only'),
                          trailing: IconButton(
                            tooltip: 'Revoke',
                            onPressed: () => _revoke(grant),
                            icon: const Icon(Icons.close, size: 18),
                          ),
                        ),
                  ],
                );
              },
            ),
          ],
        ),
      ),
    );
  }
}
