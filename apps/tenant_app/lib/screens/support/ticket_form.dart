import 'dart:io';

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pgms_core/pgms_core.dart';

import '../../blocs/resident_bloc.dart';
import '../../blocs/ticket_form_bloc.dart';
import '../../widgets/confirm.dart';

/// Opens the "raise a request" sheet backed by [TicketFormBloc].
Future<void> showTicketForm(BuildContext context) {
  final operationsRepo = context.read<OperationsRepository>();
  final residentBloc = context.read<ResidentBloc>();
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (_) => MultiBlocProvider(
      providers: [
        BlocProvider<ResidentBloc>.value(value: residentBloc),
        BlocProvider<TicketFormBloc>(
          create: (_) => TicketFormBloc(operationsRepo),
        ),
      ],
      child: const _TicketFormSheet(),
    ),
  );
}

class _TicketFormSheet extends StatefulWidget {
  const _TicketFormSheet();

  @override
  State<_TicketFormSheet> createState() => _TicketFormSheetState();
}

class _TicketFormSheetState extends State<_TicketFormSheet> {
  final _formKey = GlobalKey<FormState>();
  final _title = TextEditingController();
  final _description = TextEditingController();
  String _category = 'general';
  String _priority = 'normal';
  XFile? _photo;
  String? _validationError;

  static const _categories = {
    'general': 'General',
    'electrical': 'Electrical',
    'plumbing': 'Plumbing',
    'wifi': 'Wi-Fi / internet',
    'cleaning': 'Cleaning',
    'appliance': 'Appliance',
    'other': 'Other',
  };

  static const _priorities = {
    'low': 'Low',
    'normal': 'Normal',
    'high': 'High',
    'urgent': 'Urgent',
  };

  @override
  void dispose() {
    _title.dispose();
    _description.dispose();
    super.dispose();
  }

  Future<void> _pickPhoto() async {
    try {
      final picked = await ImagePicker().pickImage(
        source: ImageSource.gallery,
        maxWidth: 1600,
        imageQuality: 80,
      );
      if (picked != null) setState(() => _photo = picked);
    } catch (_) {
      if (mounted) showSnack(context, 'Could not open the gallery', error: true);
    }
  }

  void _submit() {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    final snapshot = context.read<ResidentBloc>().state.snapshot;
    if (snapshot?.tenancy == null) {
      setState(() => _validationError = 'You need an active stay to raise a request.');
      return;
    }
    setState(() => _validationError = null);
    context.read<TicketFormBloc>().add(TicketSubmitted(
          propertyId: snapshot!.tenancy!.propertyId,
          title: _title.text.trim(),
          description: _description.text.trim(),
          category: _category,
          priority: _priority,
          photoPath: _photo?.path,
        ));
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    return BlocConsumer<TicketFormBloc, TicketFormState>(
      listenWhen: (previous, current) =>
          previous.status != current.status &&
          current.status == TicketFormStatus.success,
      listener: (context, state) {
        context.read<ResidentBloc>().add(const ResidentRefreshRequested());
        Navigator.of(context).pop();
        showSnack(
          context,
          state.photoUploadFailed
              ? 'Request sent, but photo attachment failed.'
              : 'Request sent. The team will pick it up shortly.',
          error: state.photoUploadFailed,
        );
      },
      builder: (context, state) {
        final busy = state.status == TicketFormStatus.submitting;
        final error = _validationError ?? state.error;

        return SafeArea(
          child: Padding(
            padding: EdgeInsets.fromLTRB(
              20,
              0,
              20,
              20 + MediaQuery.viewInsetsOf(context).bottom,
            ),
            child: Form(
              key: _formKey,
              child: SingleChildScrollView(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      'Raise a request',
                      style: theme.textTheme.titleLarge?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Tell us what needs fixing and we will assign someone.',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(height: 20),
                    TextFormField(
                      key: const Key('ticketTitleField'),
                      controller: _title,
                      textCapitalization: TextCapitalization.sentences,
                      decoration: const InputDecoration(
                        labelText: 'What is the issue?',
                        hintText: 'Leaking tap in the bathroom',
                      ),
                      validator: (value) {
                        final text = value?.trim() ?? '';
                        if (text.length < 3) return 'Add a short title';
                        if (text.length > 160) return 'Keep it under 160 characters';
                        return null;
                      },
                    ),
                    const SizedBox(height: 14),
                    TextFormField(
                      key: const Key('ticketDetailsField'),
                      controller: _description,
                      minLines: 3,
                      maxLines: 5,
                      textCapitalization: TextCapitalization.sentences,
                      decoration: const InputDecoration(
                        labelText: 'Details (optional)',
                        alignLabelWithHint: true,
                      ),
                    ),
                    const SizedBox(height: 14),
                    DropdownButtonFormField<String>(
                      initialValue: _category,
                      decoration: const InputDecoration(labelText: 'Category'),
                      items: [
                        for (final entry in _categories.entries)
                          DropdownMenuItem(value: entry.key, child: Text(entry.value)),
                      ],
                      onChanged: (value) =>
                          setState(() => _category = value ?? 'general'),
                    ),
                    const SizedBox(height: 16),
                    Text(
                      'Priority',
                      style: theme.textTheme.labelLarge?.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      children: [
                        for (final entry in _priorities.entries)
                          ChoiceChip(
                            label: Text(entry.value),
                            selected: _priority == entry.key,
                            onSelected: (_) => setState(() => _priority = entry.key),
                          ),
                      ],
                    ),
                    const SizedBox(height: 16),
                    OutlinedButton.icon(
                      onPressed: busy ? null : _pickPhoto,
                      icon: Icon(
                        _photo == null
                            ? Icons.add_photo_alternate_outlined
                            : Icons.check_circle_outline_rounded,
                      ),
                      label: Text(
                        _photo == null ? 'Attach a photo' : 'Photo attached',
                      ),
                    ),
                    if (_photo != null) ...[
                      const SizedBox(height: 10),
                      ClipRRect(
                        borderRadius: BorderRadius.circular(12),
                        child: Image.file(
                          File(_photo!.path),
                          height: 140,
                          width: double.infinity,
                          fit: BoxFit.cover,
                        ),
                      ),
                    ],
                    if (error != null) ...[
                      const SizedBox(height: 14),
                      Text(
                        error,
                        style:
                            theme.textTheme.bodySmall?.copyWith(color: scheme.error),
                      ),
                    ],
                    const SizedBox(height: 20),
                    SizedBox(
                      width: double.infinity,
                      child: FilledButton(
                        onPressed: busy ? null : _submit,
                        child: busy
                            ? const SizedBox(
                                height: 18,
                                width: 18,
                                child: CircularProgressIndicator(strokeWidth: 2),
                              )
                            : const Text('Send request'),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}
