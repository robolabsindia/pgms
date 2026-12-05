import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pgms_core/pgms_core.dart';

import '../../blocs/workspace_bloc.dart';
import '../../services.dart';
import '../../widgets/async_view.dart';
import 'ticket_detail_screen.dart';

/// Maintenance board grouped by status.
class TicketsScreen extends StatefulWidget {
  const TicketsScreen({super.key});

  @override
  State<TicketsScreen> createState() => _TicketsScreenState();
}

class _TicketsScreenState extends State<TicketsScreen> {
  Future<List<Ticket>>? _future;
  String? _scopeId;
  String? _status;

  static const _filters = <String?>[null, 'open', 'in_progress', 'resolved', 'closed'];

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final scopeId = context.watch<WorkspaceBloc>().state.scopeId;
    if (_future == null || scopeId != _scopeId) {
      _scopeId = scopeId;
      _future = _load();
    }
  }

  Future<List<Ticket>> _load() => ServicesScope.of(context).operations.tickets(
        propertyId: _scopeId,
        status: _status,
      );

  void _reload() {
    setState(() {
      _future = _load();
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Tickets'),
        actions: [
          IconButton(
            tooltip: 'Refresh',
            onPressed: _reload,
            icon: const Icon(Icons.refresh),
          ),
        ],
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(48),
          child: SizedBox(
            height: 48,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 16),
              children: [
                for (final status in _filters)
                  Padding(
                    padding: const EdgeInsets.only(right: 8, bottom: 8),
                    child: FilterChip(
                      label: Text(status == null ? 'All' : titleCase(status)),
                      selected: _status == status,
                      onSelected: (_) => setState(() {
                        _status = status;
                        _future = _load();
                      }),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
      body: AsyncView<List<Ticket>>(
        future: _future ?? _load(),
        onRetry: _reload,
        isEmpty: (tickets) => tickets.isEmpty,
        emptyTitle: 'No tickets',
        emptyMessage: 'Residents raise issues from the tenant app.',
        emptyIcon: Icons.build_outlined,
        builder: (context, tickets) {
          final sorted = [...tickets]..sort((a, b) {
              final priority = _priorityRank(b).compareTo(_priorityRank(a));
              if (priority != 0) return priority;
              return b.createdAt.compareTo(a.createdAt);
            });
          return RefreshIndicator(
            onRefresh: () async => _reload(),
            child: ListView.separated(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
              itemCount: sorted.length,
              separatorBuilder: (_, _) => const SizedBox(height: 8),
              itemBuilder: (context, index) {
                final ticket = sorted[index];
                return _TicketTile(
                  ticket: ticket,
                  onTap: () async {
                    await Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => TicketDetailScreen(ticketId: ticket.id),
                      ),
                    );
                    _reload();
                  },
                );
              },
            ),
          );
        },
      ),
    );
  }

  static int _priorityRank(Ticket ticket) => switch (ticket.priority) {
        'urgent' => 3,
        'high' => 2,
        'normal' => 1,
        _ => 0,
      };
}

class _TicketTile extends StatelessWidget {
  const _TicketTile({required this.ticket, required this.onTap});

  final Ticket ticket;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      ticket.title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  StatusChip(label: ticket.statusLabel, dense: true),
                ],
              ),
              if (ticket.description.isNotEmpty) ...[
                const SizedBox(height: 4),
                Text(
                  ticket.description,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              ],
              const SizedBox(height: 8),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  StatusChip(label: titleCase(ticket.category), dense: true),
                  if (ticket.isUrgent)
                    StatusChip(label: titleCase(ticket.priority), dense: true),
                  if (ticket.roomNumber != null)
                    Text(
                      'Room ${ticket.roomNumber}',
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  Text(
                    relativeTime(ticket.createdAt),
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                  if (ticket.assignedToName != null)
                    Text(
                      '→ ${ticket.assignedToName}',
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: scheme.primary,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
