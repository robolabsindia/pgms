import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pgms_core/pgms_core.dart';

import '../../blocs/buildings_bloc.dart';
import '../../blocs/mutation_status.dart';
import '../../widgets/confirm.dart';

/// Buildings (blocks) inside one property, with live bed availability and
/// room counts per block driven by [BuildingsBloc].
class BuildingsScreen extends StatelessWidget {
  const BuildingsScreen({super.key, required this.property});

  final Property property;

  @override
  Widget build(BuildContext context) {
    return BlocProvider<BuildingsBloc>(
      create: (context) => BuildingsBloc(
        context.read<PropertyRepository>(),
        propertyId: property.id,
      )..add(const BuildingsLoadRequested()),
      child: _BuildingsView(property: property),
    );
  }
}

class _BuildingsView extends StatelessWidget {
  const _BuildingsView({required this.property});

  final Property property;

  Future<void> _openEditor(BuildContext context, [Building? building]) async {
    final bloc = context.read<BuildingsBloc>();
    await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (context) => BlocProvider<BuildingsBloc>.value(
        value: bloc,
        child: Padding(
          padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
          child: _BuildingSheet(building: building),
        ),
      ),
    );
  }

  Future<void> _toggleStatus(BuildContext context, Building building) async {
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
    if (!confirmed || !context.mounted) return;
    context.read<BuildingsBloc>().add(BuildingStatusToggled(building));
  }

  Future<void> _delete(BuildContext context, Building building) async {
    final confirmed = await confirmAction(
      context,
      title: 'Delete ${building.name}?',
      message: 'Only an empty block can be deleted. Rooms must be removed or '
          'moved first.',
      confirmLabel: 'Delete',
      destructive: true,
    );
    if (!confirmed || !context.mounted) return;
    context.read<BuildingsBloc>().add(BuildingDeleted(building));
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return BlocConsumer<BuildingsBloc, BuildingsState>(
      listenWhen: (previous, current) =>
          current.feedback != null &&
          current.submitStatus != MutationStatus.failure &&
          previous.feedback != current.feedback,
      listener: (context, state) {
        showSnack(context, state.feedback!, error: state.feedbackIsError);
        context.read<BuildingsBloc>().add(const BuildingsFeedbackCleared());
      },
      builder: (context, state) {
        final bloc = context.read<BuildingsBloc>();
        final totals = state.availability?.beds ?? const BedAvailability.empty();

        return Scaffold(
          appBar: AppBar(
            title: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('Buildings'),
                Text(
                  property.name,
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
            actions: [
              IconButton(
                tooltip: 'Refresh',
                onPressed: () => bloc.add(const BuildingsLoadRequested(refresh: true)),
                icon: const Icon(Icons.refresh),
              ),
            ],
          ),
          floatingActionButton: FloatingActionButton.extended(
            onPressed: () => _openEditor(context),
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
                    selected: state.showInactive,
                    onSelected: (value) =>
                        bloc.add(BuildingsLoadRequested(showInactive: value)),
                  ),
                ),
              ),
              Expanded(
                child: switch (state.status) {
                  BuildingsStatus.initial || BuildingsStatus.loading
                      when state.buildings.isEmpty =>
                    const LoadingState(),
                  BuildingsStatus.failure when state.buildings.isEmpty => ErrorState(
                      message: state.error ?? 'Could not load buildings',
                      onRetry: () => bloc.add(const BuildingsLoadRequested()),
                    ),
                  _ when state.buildings.isEmpty => EmptyState(
                      title: 'No buildings yet',
                      message: 'Blocks group rooms under one roof. Add your first '
                          'block to start assigning rooms to it.',
                      icon: Icons.home_work_outlined,
                      actionLabel: 'Add building',
                      onAction: () => _openEditor(context),
                    ),
                  _ => RefreshIndicator(
                      onRefresh: () async {
                        bloc.add(const BuildingsLoadRequested(refresh: true));
                        await waitForState(
                          bloc,
                          (next) =>
                              !next.refreshing &&
                              next.status != BuildingsStatus.loading,
                        );
                      },
                      child: ListView(
                        padding: const EdgeInsets.fromLTRB(16, 12, 16, 96),
                        children: [
                          _TotalsBanner(beds: totals),
                          const SizedBox(height: 12),
                          for (final building in state.buildings)
                            Padding(
                              padding: const EdgeInsets.only(bottom: 8),
                              child: _BuildingCard(
                                building: building,
                                onEdit: () => _openEditor(context, building),
                                onDelete: () => _delete(context, building),
                                onToggleStatus: () => _toggleStatus(context, building),
                              ),
                            ),
                        ],
                      ),
                    ),
                },
              ),
            ],
          ),
        );
      },
    );
  }
}

class _TotalsBanner extends StatelessWidget {
  const _TotalsBanner({required this.beds});

  final BedAvailability beds;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final semantic = AppSemanticColors.of(context);
    return SectionCard(
      title: 'Bed availability',
      subtitle: 'Across active blocks in this property',
      child: Row(
        children: [
          _Metric(label: 'Total', value: beds.total, color: scheme.primary),
          const SizedBox(width: 8),
          _Metric(label: 'Vacant', value: beds.vacant, color: semantic.success),
          const SizedBox(width: 8),
          _Metric(label: 'Occupied', value: beds.occupied, color: semantic.warning),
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
                          label:
                              '${building.floors} ${building.floors == 1 ? 'floor' : 'floors'}',
                          color: scheme.secondary,
                          dense: true,
                        ),
                        if (inactive)
                          StatusChip(label: 'Inactive', color: scheme.outline, dense: true),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Text(
                      '${building.roomCount} rooms · '
                      '${building.beds.vacant} of ${building.beds.total} beds vacant',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                    if (building.notes.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.only(top: 4),
                        child: Text(
                          building.notes,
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
  const _BuildingSheet({this.building});

  final Building? building;

  @override
  State<_BuildingSheet> createState() => _BuildingSheetState();
}

class _BuildingSheetState extends State<_BuildingSheet> {
  late final TextEditingController _name;
  late final TextEditingController _code;
  late final TextEditingController _floors;
  late final TextEditingController _notes;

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

  void _submit() {
    if (_name.text.trim().isEmpty) {
      showSnack(context, 'Enter a building name', error: true);
      return;
    }
    if (_code.text.trim().isEmpty) {
      showSnack(context, 'Enter a building code', error: true);
      return;
    }
    context.read<BuildingsBloc>().add(BuildingSaved(
          existing: widget.building,
          name: _name.text.trim(),
          code: _code.text.trim().toUpperCase(),
          floors: (int.tryParse(_floors.text.trim()) ?? 1).clamp(1, 100),
          notes: _notes.text.trim(),
        ));
  }

  @override
  Widget build(BuildContext context) {
    return BlocConsumer<BuildingsBloc, BuildingsState>(
      listenWhen: (previous, current) => previous.submitStatus != current.submitStatus,
      listener: (context, state) {
        if (state.submitStatus == MutationStatus.success) {
          context.read<BuildingsBloc>().add(const BuildingsFeedbackCleared());
          Navigator.of(context).pop(true);
        }
      },
      builder: (context, state) {
        final busy = state.submitStatus == MutationStatus.submitting;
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
                if (state.submitStatus == MutationStatus.failure &&
                    state.feedback != null) ...[
                  const SizedBox(height: 12),
                  Text(
                    state.feedback!,
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: Theme.of(context).colorScheme.error,
                        ),
                  ),
                ],
                const SizedBox(height: 20),
                FilledButton(
                  onPressed: busy ? null : _submit,
                  child: busy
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
      },
    );
  }
}
