import 'package:material_ui/material_ui.dart';
import 'package:pgms_core/pgms_core.dart';

import '../../services.dart';
import '../../widgets/async_view.dart';

/// Organisation-wide audit trail with actor / entity / verb filters.
class ActivityLogScreen extends StatefulWidget {
  const ActivityLogScreen({super.key, this.entityType, this.entityId});

  /// Optionally pin the log to one record, e.g. a single tenant.
  final String? entityType;
  final String? entityId;

  @override
  State<ActivityLogScreen> createState() => _ActivityLogScreenState();
}

class _ActivityLogScreenState extends State<ActivityLogScreen> {
  Future<List<ActivityEntry>>? _future;
  String? _action;
  int _limit = 100;

  static const _actions = <String>['post', 'patch', 'delete'];

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _future ??= _load();
  }

  Future<List<ActivityEntry>> _load() => ServicesScope.of(context).access.activity(
        action: _action,
        entityType: widget.entityType,
        entityId: widget.entityId,
        limit: _limit,
      );

  void _reload() {
    setState(() {
      _future = _load();
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final pinned = widget.entityType != null;

    return Scaffold(
      appBar: AppBar(
        title: Text(pinned ? 'Record history' : 'Activity log'),
        actions: [
          IconButton(
            tooltip: 'Refresh',
            onPressed: _reload,
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: Column(
        children: [
          if (!pinned)
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
              child: Row(
                children: [
                  FilterChip(
                    label: const Text('Everything'),
                    selected: _action == null,
                    onSelected: (_) => setState(() {
                      _action = null;
                      _future = _load();
                    }),
                  ),
                  for (final action in _actions) ...[
                    const SizedBox(width: 8),
                    FilterChip(
                      label: Text(_label(action)),
                      selected: _action == action,
                      onSelected: (_) => setState(() {
                        _action = action;
                        _future = _load();
                      }),
                    ),
                  ],
                ],
              ),
            ),
          Expanded(
            child: AsyncView<List<ActivityEntry>>(
              future: _future ?? _load(),
              onRetry: _reload,
              isEmpty: (entries) => entries.isEmpty,
              emptyTitle: 'No activity yet',
              emptyMessage: pinned
                  ? 'Changes to this record will show up here.'
                  : 'Every create, edit and delete lands in this trail.',
              emptyIcon: Icons.history_outlined,
              builder: (context, entries) {
                return RefreshIndicator(
                  onRefresh: () async => _reload(),
                  child: ListView.separated(
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
                    itemCount: entries.length + 1,
                    separatorBuilder: (_, index) => const SizedBox(height: 8),
                    itemBuilder: (context, index) {
                      if (index == entries.length) {
                        return Padding(
                          padding: const EdgeInsets.only(top: 8),
                          child: Center(
                            child: entries.length < _limit
                                ? Text(
                                    '${entries.length} entries · start of trail',
                                    style: theme.textTheme.labelSmall?.copyWith(
                                      color: theme.colorScheme.onSurfaceVariant,
                                    ),
                                  )
                                : TextButton.icon(
                                    onPressed: () => setState(() {
                                      _limit += 100;
                                      _future = _load();
                                    }),
                                    icon: const Icon(Icons.expand_more),
                                    label: const Text('Load older entries'),
                                  ),
                          ),
                        );
                      }
                      return _ActivityTile(entry: entries[index]);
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

  static String _label(String action) => switch (action) {
        'post' => 'Created',
        'patch' => 'Updated',
        'delete' => 'Deleted',
        _ => titleCase(action),
      };
}

class _ActivityTile extends StatelessWidget {
  const _ActivityTile({required this.entry});

  final ActivityEntry entry;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final (icon, tint) = switch (entry.hint) {
      IconHint.created => (Icons.add_circle_outline, scheme.primary),
      IconHint.updated => (Icons.edit_outlined, scheme.tertiary),
      IconHint.deleted => (Icons.delete_outline, scheme.error),
      IconHint.other => (Icons.circle_outlined, scheme.outline),
    };

    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              padding: const EdgeInsets.all(7),
              decoration: BoxDecoration(
                color: tint.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(9),
              ),
              child: Icon(icon, size: 18, color: tint),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    entry.summary,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    [
                      relativeTime(entry.createdAt),
                      if (entry.ip != null && entry.ip!.isNotEmpty) entry.ip!,
                    ].join(' · '),
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
            StatusChip(label: entry.action.toUpperCase(), dense: true, color: tint),
          ],
        ),
      ),
    );
  }
}
