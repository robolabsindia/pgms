import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pgms_core/pgms_core.dart';

import '../../blocs/mutation_status.dart';
import '../../blocs/rooms_bloc.dart';

/// Create or edit a room via [RoomsBloc]. Returns `true` when saved.
Future<bool?> showRoomEditor(
  BuildContext context, {
  required String propertyId,
  Room? room,
}) {
  final roomsBloc = context.read<RoomsBloc>();
  return showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (context) => BlocProvider<RoomsBloc>.value(
      value: roomsBloc,
      child: Padding(
        padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
        child: _RoomEditorSheet(propertyId: propertyId, room: room),
      ),
    ),
  );
}

class _RoomEditorSheet extends StatefulWidget {
  const _RoomEditorSheet({required this.propertyId, this.room});

  final String propertyId;
  final Room? room;

  @override
  State<_RoomEditorSheet> createState() => _RoomEditorSheetState();
}

class _RoomEditorSheetState extends State<_RoomEditorSheet> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _number;
  late final TextEditingController _floor;
  late final TextEditingController _rent;
  late final TextEditingController _beds;
  late String _roomType;
  late bool _isAc;

  bool get _isEdit => widget.room != null;

  @override
  void initState() {
    super.initState();
    final room = widget.room;
    _number = TextEditingController(text: room?.number ?? '');
    _floor = TextEditingController(text: '${room?.floor ?? 0}');
    _rent = TextEditingController(
      text: room == null ? '' : room.baseRent.toStringAsFixed(0),
    );
    _beds = TextEditingController(text: '${room?.totalBeds ?? 2}');
    _roomType = room?.roomType ?? 'shared';
    _isAc = room?.isAc ?? false;
  }

  @override
  void dispose() {
    _number.dispose();
    _floor.dispose();
    _rent.dispose();
    _beds.dispose();
    super.dispose();
  }

  void _submit() {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    final floor = int.tryParse(_floor.text.trim()) ?? 0;
    final rent = double.tryParse(_rent.text.trim()) ?? 0;
    final bedCount = int.tryParse(_beds.text.trim()) ?? 0;

    context.read<RoomsBloc>().add(RoomSaved(
          propertyId: widget.propertyId,
          existing: widget.room,
          number: _number.text.trim(),
          floor: floor,
          roomType: _roomType,
          isAc: _isAc,
          baseRent: rent,
          bedCount: bedCount,
        ));
  }

  @override
  Widget build(BuildContext context) {
    return BlocConsumer<RoomsBloc, RoomsState>(
      listenWhen: (previous, current) => previous.submitStatus != current.submitStatus,
      listener: (context, state) {
        if (state.submitStatus == MutationStatus.success) {
          context.read<RoomsBloc>().add(const RoomsFeedbackCleared());
          Navigator.of(context).pop(true);
        }
      },
      builder: (context, state) {
        final busy = state.submitStatus == MutationStatus.submitting;
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
            child: Form(
              key: _formKey,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    _isEdit ? 'Edit room ${widget.room!.number}' : 'New room',
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                  ),
                  const SizedBox(height: 16),
                  Row(
                    children: [
                      Expanded(
                        child: TextFormField(
                          controller: _number,
                          decoration: const InputDecoration(labelText: 'Room number'),
                          textCapitalization: TextCapitalization.characters,
                          validator: (value) =>
                              (value == null || value.trim().isEmpty) ? 'Required' : null,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: TextFormField(
                          controller: _floor,
                          decoration: const InputDecoration(labelText: 'Floor'),
                          keyboardType: TextInputType.number,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: DropdownButtonFormField<String>(
                          initialValue: _roomType,
                          decoration: const InputDecoration(labelText: 'Type'),
                          items: const [
                            DropdownMenuItem(value: 'shared', child: Text('Shared')),
                            DropdownMenuItem(value: 'single', child: Text('Single')),
                          ],
                          onChanged: (value) =>
                              setState(() => _roomType = value ?? 'shared'),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: TextFormField(
                          controller: _rent,
                          decoration: const InputDecoration(
                            labelText: 'Base rent',
                            prefixText: '₹ ',
                          ),
                          keyboardType: TextInputType.number,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  if (!_isEdit)
                    TextFormField(
                      controller: _beds,
                      decoration: const InputDecoration(
                        labelText: 'Beds',
                        helperText: 'Beds are labelled A, B, C…',
                      ),
                      keyboardType: TextInputType.number,
                    ),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Air conditioned'),
                    value: _isAc,
                    onChanged: (value) => setState(() => _isAc = value),
                  ),
                  if (state.submitStatus == MutationStatus.failure &&
                      state.feedback != null) ...[
                    const SizedBox(height: 4),
                    Text(
                      state.feedback!,
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                            color: Theme.of(context).colorScheme.error,
                          ),
                    ),
                  ],
                  const SizedBox(height: 8),
                  FilledButton(
                    onPressed: busy ? null : _submit,
                    child: busy
                        ? const SizedBox(
                            height: 18,
                            width: 18,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : Text(_isEdit ? 'Save changes' : 'Create room'),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}
