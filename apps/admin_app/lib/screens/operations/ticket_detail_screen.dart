import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pgms_core/pgms_core.dart';

import '../../config.dart';
import '../../services.dart';
import '../../widgets/async_view.dart';
import '../../widgets/confirm.dart';

/// Ticket detail with status transitions, assignment, work log and comments.
class TicketDetailScreen extends StatefulWidget {
  const TicketDetailScreen({super.key, required this.ticketId});

  final String ticketId;

  @override
  State<TicketDetailScreen> createState() => _TicketDetailScreenState();
}

class _TicketDetailScreenState extends State<TicketDetailScreen> {
  Future<Ticket>? _future;
  Future<List<MaintenanceActivity>>? _activities;
  final _comment = TextEditingController();
  bool _busy = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _future ??= _load();
    _activities ??= _loadActivities();
  }

  @override
  void dispose() {
    _comment.dispose();
    super.dispose();
  }

  Future<Ticket> _load() => ServicesScope.of(context).operations.ticket(widget.ticketId);

  Future<List<MaintenanceActivity>> _loadActivities() =>
      ServicesScope.of(context).operations.activities(widget.ticketId);

  void _reload() => setState(() {
        _future = _load();
        _activities = _loadActivities();
      });

  Future<void> _update(Map<String, dynamic> changes) async {
    setState(() => _busy = true);
    try {
      await ServicesScope.of(context).operations.updateTicket(widget.ticketId, changes);
      if (!mounted) return;
      _reload();
    } on ApiException catch (error) {
      if (!mounted) return;
      showSnack(context, error.message, error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _addComment() async {
    final body = _comment.text.trim();
    if (body.isEmpty) return;
    setState(() => _busy = true);
    try {
      await ServicesScope.of(context).operations.comment(widget.ticketId, body);
      _comment.clear();
      if (!mounted) return;
      _reload();
    } on ApiException catch (error) {
      if (!mounted) return;
      showSnack(context, error.message, error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _uploadPhoto() async {
    final file = await ImagePicker().pickImage(source: ImageSource.gallery, imageQuality: 80);
    if (file == null || !mounted) return;
    setState(() => _busy = true);
    try {
      await ServicesScope.of(context).operations.uploadPhoto(widget.ticketId, file.path);
      if (!mounted) return;
      _reload();
    } on ApiException catch (error) {
      if (!mounted) return;
      showSnack(context, error.message, error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _addActivity() async {
    final added = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (context) => Padding(
        padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
        child: _ActivitySheet(ticketId: widget.ticketId),
      ),
    );
    if (added == true && mounted) _reload();
  }

  Future<void> _deleteActivity(MaintenanceActivity activity) async {
    final confirmed = await confirmAction(
      context,
      title: 'Remove activity?',
      message: '${activity.actionLabel} · ${inr(activity.cost)}',
      confirmLabel: 'Remove',
      destructive: true,
    );
    if (!confirmed || !mounted) return;
    try {
      await ServicesScope.of(context)
          .operations
          .deleteActivity(widget.ticketId, activity.id);
      _reload();
    } on ApiException catch (error) {
      if (!mounted) return;
      showSnack(context, error.message, error: true);
    }
  }

  Future<void> _editResolution(Ticket ticket) async {
    final notes = TextEditingController(text: ticket.resolutionNotes);
    final cost = TextEditingController(text: ticket.cost.toStringAsFixed(0));
    final saved = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Cost & resolution'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: cost,
              decoration: const InputDecoration(labelText: 'Cost', prefixText: '₹ '),
              keyboardType: TextInputType.number,
            ),
            const SizedBox(height: 12),
            TextField(
              controller: notes,
              decoration: const InputDecoration(labelText: 'What was done?'),
              minLines: 2,
              maxLines: 4,
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Save'),
          ),
        ],
      ),
    );
    if (saved == true) {
      await _update({
        'cost': double.tryParse(cost.text.trim()) ?? 0,
        'resolution_notes': notes.text.trim(),
      });
    }
    notes.dispose();
    cost.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Ticket'),
        actions: [
          IconButton(
            tooltip: 'Refresh',
            onPressed: _reload,
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: AsyncView<Ticket>(
        future: _future ?? _load(),
        onRetry: _reload,
        builder: (context, ticket) {
          final theme = Theme.of(context);
          final scheme = theme.colorScheme;
          final photo = AppConfig.absoluteUrl(ticket.photoUrl);
          return ListView(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
            children: [
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              ticket.title,
                              style: theme.textTheme.titleMedium?.copyWith(
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                          StatusChip(label: ticket.statusLabel),
                        ],
                      ),
                      if (ticket.description.isNotEmpty) ...[
                        const SizedBox(height: 8),
                        Text(ticket.description, style: theme.textTheme.bodyMedium),
                      ],
                      const SizedBox(height: 12),
                      Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children: [
                          StatusChip(label: titleCase(ticket.category), dense: true),
                          StatusChip(label: titleCase(ticket.priority), dense: true),
                          if (ticket.roomNumber != null)
                            StatusChip(label: 'Room ${ticket.roomNumber}', dense: true),
                          if (ticket.hasCost)
                            StatusChip(label: inr(ticket.cost), dense: true),
                          if (ticket.slaDueAt != null)
                            StatusChip(
                              label: ticket.isOverdue
                                  ? 'SLA overdue'
                                  : 'SLA ${shortDate(ticket.slaDueAt!)}',
                              icon: ticket.isOverdue ? Icons.warning_amber : null,
                              dense: true,
                            ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      Text(
                        'Raised by ${ticket.raisedByName ?? 'tenant'} · ${relativeTime(ticket.createdAt)}',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                      if (ticket.assignedToName != null)
                        Text(
                          'Assigned to ${ticket.assignedToName}',
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: scheme.onSurfaceVariant,
                          ),
                        ),
                      if (ticket.resolvedAt != null)
                        Text(
                          'Resolved ${shortDate(ticket.resolvedAt!)}',
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: scheme.onSurfaceVariant,
                          ),
                        ),
                      if (ticket.resolutionNotes.isNotEmpty) ...[
                        const SizedBox(height: 6),
                        Text(ticket.resolutionNotes, style: theme.textTheme.bodyMedium),
                      ],
                    ],
                  ),
                ),
              ),
              if (photo != null) ...[
                const SizedBox(height: 12),
                ClipRRect(
                  borderRadius: BorderRadius.circular(12),
                  child: Image.network(
                    photo,
                    height: 200,
                    width: double.infinity,
                    fit: BoxFit.cover,
                    errorBuilder: (context, error, stack) => const SizedBox.shrink(),
                  ),
                ),
              ],
              const SizedBox(height: 12),
              SectionCard(
                title: 'Update status',
                child: Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final status in const ['open', 'in_progress', 'resolved', 'closed'])
                      ChoiceChip(
                        label: Text(titleCase(status)),
                        selected: ticket.status == status,
                        onSelected: _busy || ticket.status == status
                            ? null
                            : (_) => _update({'status': status}),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              SectionCard(
                title: 'Priority',
                child: Wrap(
                  spacing: 8,
                  children: [
                    for (final priority in const ['low', 'normal', 'high', 'urgent'])
                      ChoiceChip(
                        label: Text(titleCase(priority)),
                        selected: ticket.priority == priority,
                        onSelected: _busy || ticket.priority == priority
                            ? null
                            : (_) => _update({'priority': priority}),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              SectionCard(
                title: 'Cost & resolution',
                trailing: IconButton(
                  tooltip: 'Edit',
                  onPressed: _busy ? null : () => _editResolution(ticket),
                  icon: const Icon(Icons.edit_outlined, size: 20),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        Expanded(child: Text('Repair cost', style: theme.textTheme.bodyMedium)),
                        MoneyText(ticket.cost),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Text(
                      ticket.resolutionNotes.isEmpty
                          ? 'No resolution notes yet.'
                          : ticket.resolutionNotes,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              SectionCard(
                title: 'Work log',
                trailing: IconButton(
                  tooltip: 'Add activity',
                  onPressed: _addActivity,
                  icon: const Icon(Icons.add_task_outlined, size: 20),
                ),
                child: FutureBuilder<List<MaintenanceActivity>>(
                  future: _activities ?? _loadActivities(),
                  builder: (context, snapshot) {
                    final items = snapshot.data ?? const <MaintenanceActivity>[];
                    if (items.isEmpty) {
                      return Text(
                        'Nothing logged yet. Record visits, parts and repairs.',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: scheme.onSurfaceVariant,
                        ),
                      );
                    }
                    final total = items.fold<double>(0, (sum, a) => sum + a.cost);
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        for (final activity in items)
                          Padding(
                            padding: const EdgeInsets.only(bottom: 10),
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Row(
                                        children: [
                                          StatusChip(label: activity.actionLabel, dense: true),
                                          const SizedBox(width: 6),
                                          Text(
                                            relativeTime(activity.occurredAt),
                                            style: theme.textTheme.labelSmall?.copyWith(
                                              color: scheme.onSurfaceVariant,
                                            ),
                                          ),
                                        ],
                                      ),
                                      if (activity.notes.isNotEmpty) ...[
                                        const SizedBox(height: 2),
                                        Text(activity.notes, style: theme.textTheme.bodyMedium),
                                      ],
                                      if (activity.staffName != null)
                                        Text(
                                          'by ${activity.staffName}',
                                          style: theme.textTheme.labelSmall?.copyWith(
                                            color: scheme.onSurfaceVariant,
                                          ),
                                        ),
                                    ],
                                  ),
                                ),
                                if (activity.cost > 0)
                                  Padding(
                                    padding: const EdgeInsets.only(right: 4),
                                    child: MoneyText(activity.cost),
                                  ),
                                IconButton(
                                  tooltip: 'Remove',
                                  onPressed: _busy ? null : () => _deleteActivity(activity),
                                  icon: const Icon(Icons.close, size: 18),
                                ),
                              ],
                            ),
                          ),
                        if (total > 0)
                          Padding(
                            padding: const EdgeInsets.only(top: 4),
                            child: Row(
                              children: [
                                Expanded(
                                  child: Text('Logged cost', style: theme.textTheme.labelMedium),
                                ),
                                MoneyText(total),
                              ],
                            ),
                          ),
                      ],
                    );
                  },
                ),
              ),
              const SizedBox(height: 12),
              SectionCard(
                title: 'Comments',
                trailing: IconButton(
                  tooltip: 'Attach photo',
                  onPressed: _busy ? null : _uploadPhoto,
                  icon: const Icon(Icons.add_a_photo_outlined, size: 20),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (ticket.comments.isEmpty)
                      Text(
                        'No comments yet.',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                    for (final comment in ticket.comments)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 10),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Text(
                                  comment.authorName ?? 'Staff',
                                  style: theme.textTheme.labelMedium?.copyWith(
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                                const SizedBox(width: 6),
                                Text(
                                  relativeTime(comment.createdAt),
                                  style: theme.textTheme.labelSmall?.copyWith(
                                    color: scheme.onSurfaceVariant,
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 2),
                            Text(comment.body, style: theme.textTheme.bodyMedium),
                          ],
                        ),
                      ),
                    const SizedBox(height: 8),
                    TextField(
                      controller: _comment,
                      decoration: const InputDecoration(
                        hintText: 'Add a comment…',
                        isDense: true,
                      ),
                      minLines: 1,
                      maxLines: 3,
                    ),
                    const SizedBox(height: 8),
                    Align(
                      alignment: Alignment.centerRight,
                      child: FilledButton.tonal(
                        onPressed: _busy ? null : _addComment,
                        child: const Text('Post'),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _ActivitySheet extends StatefulWidget {
  const _ActivitySheet({required this.ticketId});

  final String ticketId;

  @override
  State<_ActivitySheet> createState() => _ActivitySheetState();
}

class _ActivitySheetState extends State<_ActivitySheet> {
  final _cost = TextEditingController();
  final _notes = TextEditingController();
  String _action = 'visit';
  DateTime _occurredAt = DateTime.now();
  bool _busy = false;

  static const _actions = ['visit', 'repair', 'part', 'inspection', 'note'];

  @override
  void dispose() {
    _cost.dispose();
    _notes.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    setState(() => _busy = true);
    try {
      await ServicesScope.of(context).operations.addActivity(
            widget.ticketId,
            action: _action,
            notes: _notes.text.trim(),
            cost: double.tryParse(_cost.text.trim()) ?? 0,
            occurredAt: _occurredAt,
          );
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
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Log activity',
              style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
            ),
            const SizedBox(height: 16),
            Wrap(
              spacing: 8,
              children: [
                for (final action in _actions)
                  ChoiceChip(
                    label: Text(titleCase(action)),
                    selected: _action == action,
                    onSelected: (_) => setState(() => _action = action),
                  ),
              ],
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _notes,
              decoration: const InputDecoration(labelText: 'Notes'),
              minLines: 1,
              maxLines: 3,
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _cost,
              decoration: const InputDecoration(labelText: 'Cost', prefixText: '₹ '),
              keyboardType: TextInputType.number,
            ),
            ListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('When'),
              subtitle: Text(shortDate(_occurredAt)),
              trailing: const Icon(Icons.calendar_today_outlined),
              onTap: () async {
                final picked = await showDatePicker(
                  context: context,
                  initialDate: _occurredAt,
                  firstDate: DateTime(2020),
                  lastDate: DateTime.now(),
                );
                if (picked != null) setState(() => _occurredAt = picked);
              },
            ),
            const SizedBox(height: 12),
            FilledButton(
              onPressed: _busy ? null : _submit,
              child: _busy
                  ? const SizedBox(
                      height: 18,
                      width: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Text('Save activity'),
            ),
          ],
        ),
      ),
    );
  }
}
