import 'package:material_ui/material_ui.dart';
import 'package:pgms_core/pgms_core.dart';

import '../../services.dart';
import '../../widgets/async_view.dart';
import '../../widgets/confirm.dart';

/// Buildings (blocks) inside one property, with live bed availability and
/// room counts per block.
class BuildingsScreen extends StatefulWidget {
  const BuildingsScreen({super.key, required this.property});

  final Property property;

  @override
  State<BuildingsScreen> createState() => _BuildingsScreenState();
}

class _BuildingsScreenState extends State<BuildingsScreen> {
  Future<(List<Building>, PropertyAvailability)>? _future;
  bool _showInactive = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _future ??= _load();
  }

  Future<(List<Building>, PropertyAvailability)> _load() async {
    final repo = ServicesScope.of(context).properties;
    final buildings = await repo.buildings(
      widget.property.id,
      includeInactive: _showInactive,
    );
    final availability = await repo.availability(widget.property.id);
    return (buildings, availability);
  }

  void _reload() {
    setState(() {
      _future = _load();
    });
  }

  Future<void> _openEditor([Building? building]) async {
    final saved = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (context) => Padding(
        padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
        child: _BuildingSheet(propertyId: widget.property.id, building: building),
      ),
    );
    if (saved == true && mounted) _reload();
  }

  Future<void> _toggleStatus(Building building) async {
    final deactivating = building.isActive;
    final confirmed = await confirmAction(
      context,
      title: deactivating
          ? 'Deactivate ${building.name}?'
          : 'Reactivate ${building.name}?',
      message: deactivating
          ? 'Rooms in this block keep their beds and tenants, but the block is '
              'hidden from available-building lists.'
          : 'The block becomes selectable again when creating rooms.',
      confirmLabel: deactivating ? 'Deactivate' : 'Reactivate',
      destructive: deactivating,
    );
    if (!confirmed || !mounted) return;
    final repo = ServicesScope.of(context).properties;
    try {
      if (deactivating) {
        await repo.deactivateBuilding(building.id);
      } else {
        await repo.reactivateBuilding(building.id);
      }
      if (!mounted) return;
      showSnack(context, '${building.name} ${deactivating ? 'deactivated' : 'reactivated'}');
      _reload();
    } on ApiException catch (error) {
      if (!mounted) return;
      showSnack(context, error.message, error: true);
    }
  }

  Future<void> _delete(Building building) async {
    final confirmed = await confirmAction(
      context,
      title: 'Delete ${building.name}?',
      message: 'Only an empty block can be deleted. Rooms must be removed or '
          'moved first.',
      confirmLabel: 'Delete',
      destructive: true,
    );
    if (!confirmed || !mounted) return;
    try {
      await ServicesScope.of(context).properties.deleteBuilding(building.id);
      if (!mounted) return;
      showSnack(context, '${building.name} deleted');
      _reload();
    } on ApiException catch (error) {
      if (!mounted) return;
      showSnack(context, error.message, error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('Buildings'),
            Text(
              widget.property.name,
              style: theme.textTheme.labelSmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
        actions: [
          IconButton(
            tooltip: 'Refresh',
            onPressed: _reload,
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _openEditor(),
        icon: const Icon(Icons.add_home_work_outlined),
        label: const Text('Add building'),
      ),
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
            child: Align(
              alignment: Alignment.centerLeft,
              child: FilterChip(
                label: const Text('Include inactive'),
                selected: _showInactive,
                onSelected: (value) => setState(() {
                  _showInactive = value;
                  _reload();
                }),
              ),
            ),
          ),
          Expanded(
            child: AsyncView<(List<Building>, PropertyAvailability)>(
              future: _future ?? _load(),
              onRetry: _reload,
              isEmpty: (data) => data.$1.isEmpty,
              emptyTitle: 'No buildings yet',
              emptyMessage: 'Blocks group rooms under one roof. Add your first '
                  'block to start assigning rooms to it.',
              emptyIcon: Icons.home_work_outlined,
              emptyActionLabel: 'Add building',
              onEmptyAction: () => _openEditor(),
              builder: (context, data) {
                final buildings = data.$1;
                final totals = data.$2.beds;
                return RefreshIndicator(
                  onRefresh: () async => _reload(),
                  child: ListView(
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 96),
                    children: [
                      _TotalsBanner(beds: totals),
                      const SizedBox(height: 12),
                      for (final building in buildings)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 8),
                          child: _BuildingCard(
                            building: building,
                            onEdit: () => _openEditor(building),
                            onDelete: () => _delete(building),
                            onToggleStatus: () => _toggleStatus(building),
                          ),
                        ),
                    ],
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

class _TotalsBanner extends StatelessWidget {
  const _TotalsBanner({required this.beds});

  final BedAvailability beds;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return SectionCard(
      title: 'Bed availability',
      subtitle: 'Across active blocks in this property',
      child: Row(
        children: [
          _Metric(label: 'Total', value: beds.total, color: scheme.primary),
          const SizedBox(width: 8),
          _Metric(label: 'Vacant', value: beds.vacant, color: const Color(0xFF15803D)),
          const SizedBox(width: 8),
          _Metric(label: 'Occupied', value: beds.occupied, color: const Color(0xFFB45309)),
          const SizedBox(width: 8),
          _Metric(label: 'Reserved', value: beds.reserved, color: scheme.outline),
        ],
      ),
    );
  }
}

class _Metric extends StatelessWidget {
  const _Metric({required this.label, required this.value, required this.color});

  final String label;
  final int value;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 8),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.10),
          borderRadius: BorderRadius.circular(10),
        ),
        child: Column(
          children: [
            Text(
              '$value',
              style: theme.textTheme.titleMedium?.copyWith(
                color: color,
                fontWeight: FontWeight.w700,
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

class _BuildingCard extends StatelessWidget {
  const _BuildingCard({
    required this.building,
    required this.onEdit,
    required this.onDelete,
    required this.onToggleStatus,
  });

  final Building building;
  final VoidCallback onEdit;
  final VoidCallback onDelete;
  final VoidCallback onToggleStatus;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final inactive = !building.isActive;
    return Opacity(
      opacity: inactive ? 0.65 : 1,
      child: Card(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 8, 14),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              CircleAvatar(
                backgroundColor:
                    inactive ? scheme.surfaceContainerHighest : scheme.primaryContainer,
                child: Icon(
                  Icons.home_work,
                  color: inactive ? scheme.onSurfaceVariant : scheme.onPrimaryContainer,
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      building.name,
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Wrap(
                      spacing: 6,
                      runSpacing: 4,
                      children: [
                        StatusChip(label: building.code, color: scheme.primary, dense: true),
                        StatusChip(
                          label: '${building.floors} floor${building.floors == 1 ? '' : 's'}',
                          color: scheme.outline,
                          dense: true,
                        ),
                        if (inactive)
                          StatusChip(label: 'Inactive', color: scheme.outline, dense: true),
                      ],
                    ),
                    if (building.notes.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.only(top: 6),
                        child: Text(
                          building.notes,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: scheme.onSurfaceVariant,
                          ),
                        ),
                      ),
                    Padding(
                      padding: const EdgeInsets.only(top: 6),
                      child: Text(
                        '${building.roomCount} rooms · '
                        '${building.beds.vacant}/${building.beds.total} beds vacant',
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              PopupMenuButton<String>(
                tooltip: 'Actions',
                onSelected: (value) => switch (value) {
                  'edit' => onEdit(),
                  'status' => onToggleStatus(),
                  'delete' => onDelete(),
                  _ => null,
                },
                itemBuilder: (context) => [
                  const PopupMenuItem(value: 'edit', child: Text('Edit building')),
                  PopupMenuItem(
                    value: 'status',
                    child: Text(building.isActive ? 'Deactivate' : 'Reactivate'),
                  ),
                  const PopupMenuItem(value: 'delete', child: Text('Delete')),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _BuildingSheet extends StatefulWidget {
  const _BuildingSheet({required this.propertyId, this.building});

  final String propertyId;
  final Building? building;

  @override
  State<_BuildingSheet> createState() => _BuildingSheetState();
}

class _BuildingSheetState extends State<_BuildingSheet> {
  late final TextEditingController _name;
  late final TextEditingController _code;
  late final TextEditingController _floors;
  late final TextEditingController _notes;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    final building = widget.building;
    _name = TextEditingController(text: building?.name ?? '');
    _code = TextEditingController(text: building?.code ?? '');
    _floors = TextEditingController(text: '${building?.floors ?? 1}');
    _notes = TextEditingController(text: building?.notes ?? '');
  }

  @override
  void dispose() {
    _name.dispose();
    _code.dispose();
    _floors.dispose();
    _notes.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_name.text.trim().isEmpty) {
      showSnack(context, 'Enter a building name', error: true);
      return;
    }
    if (_code.text.trim().isEmpty) {
      showSnack(context, 'Enter a building code', error: true);
      return;
    }
    setState(() => _busy = true);
    final repo = ServicesScope.of(context).properties;
    try {
      if (widget.building == null) {
        await repo.createBuilding(
          widget.propertyId,
          name: _name.text.trim(),
          code: _code.text.trim().toUpperCase(),
          floors: (int.tryParse(_floors.text.trim()) ?? 1).clamp(1, 100),
          notes: _notes.text.trim(),
        );
      } else {
        await repo.updateBuilding(widget.building!.id, {
          'name': _name.text.trim(),
          'code': _code.text.trim().toUpperCase(),
          'floors': (int.tryParse(_floors.text.trim()) ?? 1).clamp(1, 100),
          'notes': _notes.text.trim(),
        });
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
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              widget.building == null ? 'Add building' : 'Edit building',
              style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
            ),
            const SizedBox(height: 16),
            TextField(
              controller: _name,
              decoration: const InputDecoration(labelText: 'Building name'),
              textCapitalization: TextCapitalization.words,
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _code,
                    decoration: const InputDecoration(
                      labelText: 'Building code',
                      hintText: 'A, B, MAIN',
                    ),
                    textCapitalization: TextCapitalization.characters,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: TextField(
                    controller: _floors,
                    decoration: const InputDecoration(labelText: 'Floors'),
                    keyboardType: TextInputType.number,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _notes,
              decoration: const InputDecoration(labelText: 'Notes'),
              maxLines: 2,
            ),
            const SizedBox(height: 20),
            FilledButton(
              onPressed: _busy ? null : _submit,
              child: _busy
                  ? const SizedBox(
                      height: 18,
                      width: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : Text(widget.building == null ? 'Create' : 'Save changes'),
            ),
          ],
        ),
      ),
    );
  }
}
