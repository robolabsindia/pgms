import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pgms_core/pgms_core.dart';

import '../../blocs/mutation_status.dart';
import '../../blocs/rooms_bloc.dart';
import '../../blocs/workspace_bloc.dart';
import '../../widgets/admin_app_bar.dart';
import '../../widgets/confirm.dart';
import 'room_editor.dart';

/// Bed map for the selected property: rooms grouped by floor with live bed
/// status and CRUD driven by [RoomsBloc].
class RoomsScreen extends StatelessWidget {
  const RoomsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final initialScope = context.read<WorkspaceBloc>().state.scopeId;
    return BlocProvider<RoomsBloc>(
      create: (context) => RoomsBloc(context.read<PropertyRepository>())
        ..add(RoomsScopeChanged(initialScope)),
      child: const _RoomsView(),
    );
  }
}

class _RoomsView extends StatelessWidget {
  const _RoomsView();

  Future<void> _deleteRoom(BuildContext context, Room room) async {
    final confirmed = await confirmAction(
      context,
      title: 'Delete room ${room.number}?',
      message: 'All beds in this room will be removed. Occupied rooms cannot be deleted.',
      confirmLabel: 'Delete',
      destructive: true,
    );
    if (!confirmed || !context.mounted) return;
    context.read<RoomsBloc>().add(RoomDeleted(room));
  }

  @override
  Widget build(BuildContext context) {
    final workspace = context.watch<WorkspaceBloc>().state;
    final scopeId = workspace.scopeId;

    return BlocListener<WorkspaceBloc, WorkspaceState>(
      listenWhen: (previous, current) => previous.scopeId != current.scopeId,
      listener: (context, state) {
        context.read<RoomsBloc>().add(RoomsScopeChanged(state.scopeId));
      },
      child: BlocConsumer<RoomsBloc, RoomsState>(
        listenWhen: (previous, current) =>
            current.feedback != null &&
            current.submitStatus != MutationStatus.failure &&
            previous.feedback != current.feedback,
        listener: (context, state) {
          showSnack(context, state.feedback!, error: state.feedbackIsError);
          context.read<RoomsBloc>().add(const RoomsFeedbackCleared());
        },
        builder: (context, state) {
          final bloc = context.read<RoomsBloc>();

          return Scaffold(
            appBar: AdminAppBar(
              title: 'Rooms & beds',
              actions: [
                if (scopeId != null)
                  IconButton(
                    tooltip: 'Add room',
                    onPressed: () => showRoomEditor(context, propertyId: scopeId),
                    icon: const Icon(Icons.add_home_work_outlined),
                  ),
                IconButton(
                  tooltip: 'Refresh',
                  onPressed: () {
                    if (scopeId == null) return;
                    bloc.add(RoomsScopeChanged(scopeId, refresh: true));
                  },
                  icon: const Icon(Icons.refresh),
                ),
              ],
            ),
            body: scopeId == null
                ? _PropertyPicker(properties: workspace.properties)
                : switch (state.status) {
                    RoomsStatus.initial || RoomsStatus.loading
                        when state.rooms.isEmpty =>
                      const LoadingState(),
                    RoomsStatus.failure when state.rooms.isEmpty => ErrorState(
                        message: state.error ?? 'Could not load rooms',
                        onRetry: () => bloc.add(RoomsScopeChanged(scopeId)),
                      ),
                    _ when state.rooms.isEmpty => EmptyState(
                        title: 'No rooms yet',
                        message: 'Add your first room to start assigning beds.',
                        icon: Icons.meeting_room_outlined,
                        actionLabel: 'Add room',
                        onAction: () => showRoomEditor(context, propertyId: scopeId),
                      ),
                    _ => RefreshIndicator(
                        onRefresh: () async {
                          bloc.add(RoomsScopeChanged(scopeId, refresh: true));
                          await waitForState(
                            bloc,
                            (next) =>
                                !next.refreshing && next.status != RoomsStatus.loading,
                          );
                        },
                        child: ListView(
                          padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
                          children: [
                            _SummaryBar(rooms: state.rooms),
                            const SizedBox(height: 12),
                            for (final floor in _floors(state.rooms)) ...[
                              Padding(
                                padding: const EdgeInsets.only(bottom: 8, top: 4),
                                child: Text(
                                  floor == 0 ? 'Ground floor' : 'Floor $floor',
                                  style: Theme.of(context)
                                      .textTheme
                                      .titleSmall
                                      ?.copyWith(fontWeight: FontWeight.w700),
                                ),
                              ),
                              for (final room
                                  in state.rooms.where((r) => r.floor == floor))
                                _RoomCard(
                                  room: room,
                                  onEdit: () => showRoomEditor(
                                    context,
                                    propertyId: scopeId,
                                    room: room,
                                  ),
                                  onDelete: () => _deleteRoom(context, room),
                                ),
                              const SizedBox(height: 8),
                            ],
                          ],
                        ),
                      ),
                  },
            floatingActionButton: scopeId == null
                ? null
                : FloatingActionButton.extended(
                    onPressed: () => showRoomEditor(context, propertyId: scopeId),
                    icon: const Icon(Icons.add),
                    label: const Text('Room'),
                  ),
          );
        },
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
              subtitle:
                  Text(property.location.isEmpty ? 'No address' : property.location),
              trailing: const Icon(Icons.chevron_right),
              onTap: () =>
                  context.read<WorkspaceBloc>().add(WorkspaceSelected(property.id)),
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
    final semantic = AppSemanticColors.of(context);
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
            tint: semantic.success,
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: KpiTile(
            label: 'Vacant',
            value: '$vacant',
            icon: Icons.event_available_outlined,
            tint: semantic.warning,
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
  });

  final Room room;
  final VoidCallback onEdit;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final semantic = AppSemanticColors.of(context);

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
                  color: room.isFull ? semantic.success : semantic.warning,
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
                for (final bed in room.beds) _BedChip(room: room, bed: bed),
                _AddBedButton(room: room),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _BedChip extends StatelessWidget {
  const _BedChip({required this.room, required this.bed});

  final Room room;
  final Bed bed;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final semantic = AppSemanticColors.of(context);
    final color = switch (bed.status) {
      'occupied' => semantic.success,
      'maintenance' => semantic.warning,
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
    final roomsBloc = context.read<RoomsBloc>();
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
                  status == 'vacant'
                      ? Icons.check_circle_outline
                      : Icons.build_outlined,
                ),
                title: Text('Mark ${titleCase(status)}'),
                enabled: bed.status != status,
                onTap: () {
                  Navigator.of(sheetContext).pop();
                  roomsBloc.add(BedStatusUpdated(bedId: bed.id, status: status));
                },
              ),
            ListTile(
              leading: Icon(
                Icons.delete_outline,
                color: Theme.of(context).colorScheme.error,
              ),
              title: Text(
                'Delete bed',
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
              onTap: () {
                Navigator.of(sheetContext).pop();
                roomsBloc.add(BedDeleted(bed.id));
              },
            ),
          ],
        ),
      ),
    );
  }
}

class _AddBedButton extends StatelessWidget {
  const _AddBedButton({required this.room});

  final Room room;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return InkWell(
      borderRadius: BorderRadius.circular(10),
      onTap: () async {
        final label = await _promptLabel(context, room);
        if (label == null || label.isEmpty || !context.mounted) return;
        context.read<RoomsBloc>().add(BedAdded(roomId: room.id, label: label));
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
