import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pgms_core/pgms_core.dart';

import '../../blocs/workspace_bloc.dart';
import '../../services.dart';
import '../../widgets/admin_app_bar.dart';
import '../../widgets/async_view.dart';
import '../../widgets/confirm.dart';
import 'room_editor.dart';

/// Bed map for the selected property: rooms grouped by floor with live bed
/// status, plus room/bed CRUD.
class RoomsScreen extends StatefulWidget {
  const RoomsScreen({super.key});

  @override
  State<RoomsScreen> createState() => _RoomsScreenState();
}

class _RoomsScreenState extends State<RoomsScreen> {
  Future<List<Room>>? _future;
  String? _scopeId;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final scopeId = context.watch<WorkspaceBloc>().state.scopeId;
    if (scopeId != _scopeId) {
      _scopeId = scopeId;
      _future = _scopeId == null ? null : _load();
    }
  }

  Future<List<Room>> _load() =>
      ServicesScope.of(context).properties.rooms(_scopeId!);

  void _reload() {
    if (_scopeId == null) return;
    setState(() {
      _future = _load();
    });
  }

  Future<void> _addRoom() async {
    final created = await showRoomEditor(context, propertyId: _scopeId!);
    if (created == true) _reload();
  }

  Future<void> _editRoom(Room room) async {
    final changed = await showRoomEditor(context, propertyId: _scopeId!, room: room);
    if (changed == true) _reload();
  }

  Future<void> _deleteRoom(Room room) async {
    final confirmed = await confirmAction(
      context,
      title: 'Delete room ${room.number}?',
      message: 'All beds in this room will be removed. Occupied rooms cannot be deleted.',
      confirmLabel: 'Delete',
      destructive: true,
    );
    if (!confirmed || !mounted) return;
    try {
      await ServicesScope.of(context).properties.deleteRoom(room.id);
      if (!mounted) return;
      showSnack(context, 'Room ${room.number} deleted');
      _reload();
    } on ApiException catch (error) {
      if (!mounted) return;
      showSnack(context, error.message, error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final workspace = context.watch<WorkspaceBloc>().state;

    return Scaffold(
      appBar: AdminAppBar(
        title: 'Rooms & beds',
        actions: [
          if (_scopeId != null)
            IconButton(
              tooltip: 'Add room',
              onPressed: _addRoom,
              icon: const Icon(Icons.add_home_work_outlined),
            ),
          IconButton(
            tooltip: 'Refresh',
            onPressed: _reload,
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: _scopeId == null
          ? _PropertyPicker(properties: workspace.properties)
          : AsyncView<List<Room>>(
              future: _future ?? _load(),
              onRetry: _reload,
              isEmpty: (rooms) => rooms.isEmpty,
              emptyTitle: 'No rooms yet',
              emptyMessage: 'Add your first room to start assigning beds.',
              emptyIcon: Icons.meeting_room_outlined,
              emptyActionLabel: 'Add room',
              onEmptyAction: _addRoom,
              builder: (context, rooms) => RefreshIndicator(
                onRefresh: () async => _reload(),
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
                  children: [
                    _SummaryBar(rooms: rooms),
                    const SizedBox(height: 12),
                    for (final floor in _floors(rooms)) ...[
                      Padding(
                        padding: const EdgeInsets.only(bottom: 8, top: 4),
                        child: Text(
                          floor == 0 ? 'Ground floor' : 'Floor $floor',
                          style: Theme.of(context).textTheme.titleSmall?.copyWith(
                                fontWeight: FontWeight.w700,
                              ),
                        ),
                      ),
                      for (final room in rooms.where((r) => r.floor == floor))
                        _RoomCard(
                          room: room,
                          onEdit: () => _editRoom(room),
                          onDelete: () => _deleteRoom(room),
                          onChanged: _reload,
                        ),
                      const SizedBox(height: 8),
                    ],
                  ],
                ),
              ),
            ),
      floatingActionButton: _scopeId == null
          ? null
          : FloatingActionButton.extended(
              onPressed: _addRoom,
              icon: const Icon(Icons.add),
              label: const Text('Room'),
            ),
    );
  }

  static List<int> _floors(List<Room> rooms) {
    final floors = rooms.map((r) => r.floor).toSet().toList()..sort();
    return floors;
  }
}

class _PropertyPicker extends StatelessWidget {
  const _PropertyPicker({required this.properties});

  final List<Property> properties;

  @override
  Widget build(BuildContext context) {
    if (properties.isEmpty) {
      return const EmptyState(
        title: 'No properties yet',
        message: 'Create a property from the More tab to get started.',
        icon: Icons.apartment_outlined,
      );
    }
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Text(
          'Pick a property to manage its rooms',
          style: Theme.of(context).textTheme.titleSmall,
        ),
        const SizedBox(height: 12),
        for (final property in properties)
          Card(
            child: ListTile(
              leading: const Icon(Icons.apartment_rounded),
              title: Text(property.name),
              subtitle: Text(property.location.isEmpty ? 'No address' : property.location),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => context.read<WorkspaceBloc>().add(WorkspaceSelected(property.id)),
            ),
          ),
      ],
    );
  }
}

class _SummaryBar extends StatelessWidget {
  const _SummaryBar({required this.rooms});

  final List<Room> rooms;

  @override
  Widget build(BuildContext context) {
    final totalBeds = rooms.fold<int>(0, (sum, room) => sum + room.totalBeds);
    final occupied = rooms.fold<int>(0, (sum, room) => sum + room.occupiedBeds);
    final vacant = totalBeds - occupied;
    final rate = totalBeds == 0 ? 0.0 : occupied / totalBeds * 100;

    return Row(
      children: [
        Expanded(
          child: KpiTile(
            label: 'Rooms',
            value: '${rooms.length}',
            icon: Icons.meeting_room_outlined,
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: KpiTile(
            label: 'Occupied',
            value: '$occupied',
            icon: Icons.person_outline,
            tint: const Color(0xFF15803D),
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: KpiTile(
            label: 'Vacant',
            value: '$vacant',
            icon: Icons.event_available_outlined,
            tint: const Color(0xFFB45309),
            caption: '${rate.toStringAsFixed(0)}% full',
          ),
        ),
      ],
    );
  }
}

class _RoomCard extends StatelessWidget {
  const _RoomCard({
    required this.room,
    required this.onEdit,
    required this.onDelete,
    required this.onChanged,
  });

  final Room room;
  final VoidCallback onEdit;
  final VoidCallback onDelete;
  final VoidCallback onChanged;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 12, 8, 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Room ${room.number}',
                        style: theme.textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        '${room.typeLabel} · ${inr(room.baseRent)}/mo',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
                StatusChip(
                  label: room.isFull ? 'Full' : '${room.vacantBeds} free',
                  color: room.isFull ? const Color(0xFF15803D) : const Color(0xFFB45309),
                  dense: true,
                ),
                PopupMenuButton<String>(
                  tooltip: 'Room actions',
                  onSelected: (value) {
                    if (value == 'edit') onEdit();
                    if (value == 'delete') onDelete();
                  },
                  itemBuilder: (context) => const [
                    PopupMenuItem(value: 'edit', child: Text('Edit room')),
                    PopupMenuItem(value: 'delete', child: Text('Delete room')),
                  ],
                ),
              ],
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final bed in room.beds)
                  _BedChip(room: room, bed: bed, onChanged: onChanged),
                _AddBedButton(room: room, onChanged: onChanged),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _BedChip extends StatelessWidget {
  const _BedChip({required this.room, required this.bed, required this.onChanged});

  final Room room;
  final Bed bed;
  final VoidCallback onChanged;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final color = switch (bed.status) {
      'occupied' => const Color(0xFF15803D),
      'maintenance' => const Color(0xFFB45309),
      _ => scheme.outline,
    };

    return InkWell(
      borderRadius: BorderRadius.circular(10),
      onTap: () => _showBedSheet(context),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.10),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: color.withValues(alpha: 0.35)),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              switch (bed.status) {
                'occupied' => Icons.person,
                'maintenance' => Icons.build,
                _ => Icons.bed_outlined,
              },
              size: 14,
              color: color,
            ),
            const SizedBox(width: 6),
            Text(
              bed.label,
              style: TextStyle(
                color: color,
                fontSize: 12,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _showBedSheet(BuildContext context) async {
    final services = ServicesScope.of(context);
    await showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (sheetContext) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              title: Text('Bed ${bed.label}'),
              subtitle: Text('Room ${room.number} · ${titleCase(bed.status)}'),
            ),
            const Divider(height: 1),
            for (final status in const ['vacant', 'maintenance'])
              ListTile(
                leading: Icon(
                  status == 'vacant' ? Icons.check_circle_outline : Icons.build_outlined,
                ),
                title: Text('Mark ${titleCase(status)}'),
                enabled: bed.status != status,
                onTap: () async {
                  Navigator.of(sheetContext).pop();
                  try {
                    await services.properties.updateBed(bed.id, {'status': status});
                    onChanged();
                  } on ApiException catch (error) {
                    if (context.mounted) showSnack(context, error.message, error: true);
                  }
                },
              ),
            ListTile(
              leading: Icon(Icons.delete_outline, color: Theme.of(context).colorScheme.error),
              title: Text(
                'Delete bed',
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
              onTap: () async {
                Navigator.of(sheetContext).pop();
                try {
                  await services.properties.deleteBed(bed.id);
                  onChanged();
                } on ApiException catch (error) {
                  if (context.mounted) showSnack(context, error.message, error: true);
                }
              },
            ),
          ],
        ),
      ),
    );
  }
}

class _AddBedButton extends StatelessWidget {
  const _AddBedButton({required this.room, required this.onChanged});

  final Room room;
  final VoidCallback onChanged;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return InkWell(
      borderRadius: BorderRadius.circular(10),
      onTap: () async {
        final label = await _promptLabel(context, room);
        if (label == null || !context.mounted) return;
        try {
          await ServicesScope.of(context).properties.addBed(room.id, label: label);
          onChanged();
        } on ApiException catch (error) {
          if (context.mounted) showSnack(context, error.message, error: true);
        }
      },
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: scheme.outlineVariant),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.add, size: 14, color: scheme.onSurfaceVariant),
            const SizedBox(width: 4),
            Text(
              'Bed',
              style: TextStyle(fontSize: 12, color: scheme.onSurfaceVariant),
            ),
          ],
        ),
      ),
    );
  }

  Future<String?> _promptLabel(BuildContext context, Room room) async {
    final controller = TextEditingController(
      text: '${room.number}-${String.fromCharCode(65 + room.beds.length)}',
    );
    return showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Add bed'),
        content: TextField(
          controller: controller,
          autofocus: true,
          decoration: const InputDecoration(labelText: 'Bed label'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(controller.text.trim()),
            child: const Text('Add'),
          ),
        ],
      ),
    );
  }
}
