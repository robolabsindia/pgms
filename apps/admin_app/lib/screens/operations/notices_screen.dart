import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pgms_core/pgms_core.dart';

import '../../blocs/workspace_bloc.dart';
import '../../services.dart';
import '../../widgets/async_view.dart';
import '../../widgets/confirm.dart';

/// Digital notice board: compose, schedule, publish and retire announcements.
class NoticesScreen extends StatefulWidget {
  const NoticesScreen({super.key});

  @override
  State<NoticesScreen> createState() => _NoticesScreenState();
}

class _NoticesScreenState extends State<NoticesScreen> {
  Future<List<Notice>>? _future;
  String? _scopeId;
  String _kindFilter = 'all';

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final scopeId = context.watch<WorkspaceBloc>().state.scopeId;
    if (_future == null || scopeId != _scopeId) {
      _scopeId = scopeId;
      _future = _load();
    }
  }

  Future<List<Notice>> _load() => ServicesScope.of(context).operations.notices(
        propertyId: _scopeId,
        kind: _kindFilter == 'all' ? null : _kindFilter,
        includeExpired: true,
      );

  void _reload() {
    setState(() {
      _future = _load();
    });
  }

  Future<void> _create({Notice? existing}) async {
    final propertyId = existing?.propertyId ?? _scopeId;
    if (propertyId == null) {
      showSnack(context, 'Pick a single property first', error: true);
      return;
    }
    final result = await showModalBottomSheet<NoticePublishResult>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (context) => Padding(
        padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
        child: _NoticeSheet(propertyId: propertyId, existing: existing),
      ),
    );
    if (result == null || !mounted) return;
    showSnack(
      context,
      result.notice.isScheduled
          ? 'Scheduled — goes out ${dayMonth(result.notice.publishAt!)}'
          : 'Delivered to ${result.notified} inbox${result.notified == 1 ? '' : 'es'}',
    );
    _reload();
  }

  Future<void> _publish(Notice notice) async {
    try {
      final result =
          await ServicesScope.of(context).operations.publishNotice(notice.id);
      if (!mounted) return;
      showSnack(context, 'Sent to ${result.notified} resident(s)');
      _reload();
    } on ApiException catch (error) {
      if (!mounted) return;
      showSnack(context, error.message, error: true);
    }
  }

  Future<void> _delete(Notice notice) async {
    final confirmed = await confirmAction(
      context,
      title: 'Delete notice?',
      message: notice.title,
      confirmLabel: 'Delete',
      destructive: true,
    );
    if (!confirmed || !mounted) return;
    try {
      await ServicesScope.of(context).operations.deleteNotice(notice.id);
      _reload();
    } on ApiException catch (error) {
      if (!mounted) return;
      showSnack(context, error.message, error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Notice board'),
        actions: [
          IconButton(
            tooltip: 'Refresh',
            onPressed: _reload,
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _create,
        icon: const Icon(Icons.campaign_outlined),
        label: const Text('New notice'),
      ),
      body: Column(
        children: [
          SizedBox(
            height: 48,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 12),
              children: [
                for (final kind in ['all', ...noticeKinds])
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 6),
                    child: ChoiceChip(
                      label: Text(kind == 'all' ? 'All' : titleCase(kind)),
                      selected: _kindFilter == kind,
                      onSelected: (_) {
                        setState(() => _kindFilter = kind);
                        _reload();
                      },
                    ),
                  ),
              ],
            ),
          ),
          Expanded(
            child: AsyncView<List<Notice>>(
              future: _future ?? _load(),
              onRetry: _reload,
              isEmpty: (notices) => notices.isEmpty,
              emptyTitle: 'No notices yet',
              emptyMessage: 'Post water cuts, maintenance windows or events.',
              emptyIcon: Icons.campaign_outlined,
              builder: (context, notices) {
                final sorted = [...notices]..sort((a, b) {
                    if (a.pinned != b.pinned) return a.pinned ? -1 : 1;
                    return b.publishedAt.compareTo(a.publishedAt);
                  });
                return RefreshIndicator(
                  onRefresh: () async => _reload(),
                  child: ListView.separated(
                    padding: const EdgeInsets.fromLTRB(16, 4, 16, 96),
                    itemCount: sorted.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 8),
                    itemBuilder: (context, index) {
                      final notice = sorted[index];
                      return _NoticeTile(
                        notice: notice,
                        onPublish: notice.isScheduled ? () => _publish(notice) : null,
                        onEdit: () => _create(existing: notice),
                        onDelete: () => _delete(notice),
                      );
                    },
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

class _NoticeTile extends StatelessWidget {
  const _NoticeTile({
    required this.notice,
    required this.onEdit,
    required this.onDelete,
    this.onPublish,
  });

  final Notice notice;
  final VoidCallback onEdit;
  final VoidCallback onDelete;
  final VoidCallback? onPublish;

  static IconData iconFor(String kind) => switch (kind) {
        'rent' => Icons.currency_rupee_rounded,
        'maintenance' => Icons.build_rounded,
        'rules' => Icons.gavel_rounded,
        'event' => Icons.celebration_rounded,
        'emergency' => Icons.warning_amber_rounded,
        _ => Icons.campaign_rounded,
      };

  static Color colorFor(String kind, ColorScheme scheme) => switch (kind) {
        'rent' => const Color(0xFF15803D),
        'maintenance' => const Color(0xFFB45309),
        'rules' => const Color(0xFF6D28D9),
        'event' => const Color(0xFF0E7490),
        'emergency' => const Color(0xFFB91C1C),
        _ => scheme.primary,
      };

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final tint = colorFor(notice.kind, scheme);

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(7),
                  decoration: BoxDecoration(
                    color: tint.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(9),
                  ),
                  child: Icon(iconFor(notice.kind), size: 18, color: tint),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          if (notice.pinned) ...[
                            Icon(Icons.push_pin, size: 14, color: scheme.primary),
                            const SizedBox(width: 4),
                          ],
                          Expanded(
                            child: Text(
                              notice.title,
                              style: theme.textTheme.titleSmall?.copyWith(
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 3),
                      Wrap(
                        spacing: 6,
                        runSpacing: 4,
                        children: [
                          StatusChip(
                            label: notice.audienceLabel ?? 'Everyone',
                            color: scheme.primary,
                            dense: true,
                          ),
                          if (notice.isScheduled)
                            const StatusChip(
                              label: 'scheduled',
                              color: Color(0xFFB45309),
                              dense: true,
                            ),
                          if (notice.isExpired)
                            StatusChip(
                              label: 'expired',
                              color: scheme.outline,
                              dense: true,
                            ),
                        ],
                      ),
                    ],
                  ),
                ),
                IconButton(
                  tooltip: 'Edit',
                  onPressed: onEdit,
                  icon: const Icon(Icons.edit_outlined, size: 20),
                ),
                IconButton(
                  tooltip: 'Delete',
                  onPressed: onDelete,
                  icon: const Icon(Icons.delete_outline, size: 20),
                ),
              ],
            ),
            if (notice.body.isNotEmpty) ...[
              const SizedBox(height: 8),
              Text(notice.body, style: theme.textTheme.bodyMedium),
            ],
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: Text(
                    notice.isScheduled
                        ? 'Goes live ${dayMonth(notice.publishAt!)}'
                        : relativeTime(notice.publishedAt),
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                ),
                if (onPublish != null)
                  TextButton.icon(
                    onPressed: onPublish,
                    icon: const Icon(Icons.send_rounded, size: 16),
                    label: const Text('Publish now'),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _NoticeSheet extends StatefulWidget {
  const _NoticeSheet({required this.propertyId, this.existing});

  final String propertyId;
  final Notice? existing;

  @override
  State<_NoticeSheet> createState() => _NoticeSheetState();
}

class _NoticeSheetState extends State<_NoticeSheet> {
  late final _title = TextEditingController(text: widget.existing?.title ?? '');
  late final _body = TextEditingController(text: widget.existing?.body ?? '');
  late bool _pinned = widget.existing?.pinned ?? false;
  late String _audience = widget.existing?.audience ?? 'all';
  late String _kind = widget.existing?.kind ?? 'general';
  late DateTime? _publishAt = widget.existing?.publishAt;
  late DateTime? _expiresAt = widget.existing?.expiresAt;
  bool _busy = false;

  bool get _isEdit => widget.existing != null;

  @override
  void dispose() {
    _title.dispose();
    _body.dispose();
    super.dispose();
  }

  Future<void> _pickDate({required bool publishing}) async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: (publishing ? _publishAt : _expiresAt) ?? now,
      firstDate: now.subtract(const Duration(days: 1)),
      lastDate: now.add(const Duration(days: 365)),
    );
    if (picked == null) return;
    setState(() {
      if (publishing) {
        _publishAt = picked;
      } else {
        _expiresAt = picked;
      }
    });
  }

  Future<void> _submit() async {
    if (_title.text.trim().length < 2) {
      showSnack(context, 'Enter a title', error: true);
      return;
    }
    setState(() => _busy = true);
    final repo = ServicesScope.of(context).operations;
    try {
      final result = _isEdit
          ? NoticePublishResult(
              notice: await repo.updateNotice(
                widget.existing!.id,
                title: _title.text.trim(),
                body: _body.text.trim(),
                pinned: _pinned,
                audience: _audience,
                kind: _kind,
                publishAt: _publishAt,
                expiresAt: _expiresAt,
              ),
              notified: 0,
            )
          : await repo.createNotice(
              propertyId: widget.propertyId,
              title: _title.text.trim(),
              body: _body.text.trim(),
              pinned: _pinned,
              audience: _audience,
              kind: _kind,
              publishAt: _publishAt,
              expiresAt: _expiresAt,
            );
      if (!mounted) return;
      Navigator.of(context).pop(result);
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
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              _isEdit ? 'Edit notice' : 'New notice',
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 16),
            TextField(
              controller: _title,
              decoration: const InputDecoration(labelText: 'Title'),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _body,
              decoration: const InputDecoration(labelText: 'Message'),
              minLines: 3,
              maxLines: 6,
            ),
            const SizedBox(height: 16),
            DropdownButtonFormField<String>(
              initialValue: _kind,
              decoration: const InputDecoration(labelText: 'Category'),
              items: [
                for (final kind in noticeKinds)
                  DropdownMenuItem(
                    value: kind,
                    child: Row(
                      children: [
                        Icon(_NoticeTile.iconFor(kind), size: 16),
                        const SizedBox(width: 8),
                        Text(titleCase(kind)),
                      ],
                    ),
                  ),
              ],
              onChanged: (value) {
                if (value != null) setState(() => _kind = value);
              },
            ),
            const SizedBox(height: 12),
            DropdownButtonFormField<String>(
              initialValue: _audience,
              decoration: const InputDecoration(labelText: 'Send to'),
              items: const [
                DropdownMenuItem(value: 'all', child: Text('Everyone in the PG')),
                DropdownMenuItem(
                  value: 'property',
                  child: Text('Whole property (residents only)'),
                ),
              ],
              onChanged: (value) {
                if (value != null) setState(() => _audience = value);
              },
            ),
            const SizedBox(height: 12),
            _DateRow(
              icon: Icons.schedule_rounded,
              label: _publishAt == null
                  ? 'Publish immediately'
                  : 'Publishes ${dayMonth(_publishAt!)}',
              onPick: () => _pickDate(publishing: true),
              onClear: _publishAt == null ? null : () => setState(() => _publishAt = null),
            ),
            _DateRow(
              icon: Icons.event_busy_rounded,
              label: _expiresAt == null
                  ? 'No expiry'
                  : 'Expires ${dayMonth(_expiresAt!)}',
              onPick: () => _pickDate(publishing: false),
              onClear: _expiresAt == null ? null : () => setState(() => _expiresAt = null),
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Pin to top'),
              value: _pinned,
              onChanged: (value) => setState(() => _pinned = value),
            ),
            const SizedBox(height: 8),
            FilledButton(
              onPressed: _busy ? null : _submit,
              child: _busy
                  ? const SizedBox(
                      height: 18,
                      width: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : Text(_isEdit ? 'Save changes' : 'Publish notice'),
            ),
          ],
        ),
      ),
    );
  }
}

class _DateRow extends StatelessWidget {
  const _DateRow({
    required this.icon,
    required this.label,
    required this.onPick,
    this.onClear,
  });

  final IconData icon;
  final String label;
  final VoidCallback onPick;
  final VoidCallback? onClear;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Row(
      children: [
        Icon(icon, size: 18, color: theme.colorScheme.onSurfaceVariant),
        const SizedBox(width: 10),
        Expanded(
          child: Text(label, style: theme.textTheme.bodyMedium),
        ),
        if (onClear != null)
          IconButton(
            tooltip: 'Clear',
            onPressed: onClear,
            icon: const Icon(Icons.close_rounded, size: 18),
          ),
        TextButton(onPressed: onPick, child: const Text('Pick')),
      ],
    );
  }
}
