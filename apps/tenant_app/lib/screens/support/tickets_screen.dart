import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pgms_core/pgms_core.dart';

import '../../blocs/mutation_status.dart';
import '../../blocs/resident_bloc.dart';
import '../../config.dart';
import 'ticket_form.dart';

/// List of maintenance requests raised by the resident.
class TicketsScreen extends StatelessWidget {
  const TicketsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Requests'),
        actions: [
          IconButton(
            tooltip: 'Refresh',
            icon: const Icon(Icons.refresh_rounded),
            onPressed: () =>
                context.read<ResidentBloc>().add(const ResidentRefreshRequested()),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => showTicketForm(context),
        icon: const Icon(Icons.add_rounded),
        label: const Text('New request'),
      ),
      body: BlocBuilder<ResidentBloc, ResidentState>(
        builder: (context, state) {
          if (state.status == ResidentStatus.loading && state.snapshot == null) {
            return const LoadingState(label: 'Loading your requests');
          }
          if (state.status == ResidentStatus.error) {
            return ErrorState(
              message: state.error ?? 'Could not load your requests',
              onRetry: () =>
                  context.read<ResidentBloc>().add(const ResidentLoadRequested()),
            );
          }
          final tickets = state.snapshot?.tickets ?? const <Ticket>[];
          if (tickets.isEmpty) {
            return EmptyState(
              title: 'No requests yet',
              message: 'Something broken? Raise a request and the team will '
                  'pick it up.',
              icon: Icons.build_outlined,
              actionLabel: 'Raise a request',
              onAction: () => showTicketForm(context),
            );
          }

          final sorted = [...tickets]
            ..sort((a, b) => b.createdAt.compareTo(a.createdAt));

          return RefreshIndicator(
            onRefresh: () async {
              final bloc = context.read<ResidentBloc>();
              bloc.add(const ResidentRefreshRequested());
              await waitForState(
                bloc,
                (next) => next.status != ResidentStatus.loading,
              );
            },
            child: ListView.separated(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 96),
              itemCount: sorted.length,
              separatorBuilder: (_, _) => const SizedBox(height: 10),
              itemBuilder: (context, index) => _TicketCard(ticket: sorted[index]),
            ),
          );
        },
      ),
    );
  }
}

class _TicketCard extends StatelessWidget {
  const _TicketCard({required this.ticket});

  final Ticket ticket;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => _showDetail(context),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Text(
                      ticket.title,
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  StatusChip(
                    label: ticket.statusLabel,
                    color: StatusChip.colorFor(ticket.status, scheme),
                    dense: true,
                  ),
                ],
              ),
              if (ticket.description.isNotEmpty) ...[
                const SizedBox(height: 6),
                Text(
                  ticket.description,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              ],
              const SizedBox(height: 10),
              Wrap(
                spacing: 8,
                runSpacing: 6,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  _Meta(
                    icon: Icons.category_outlined,
                    label: titleCase(ticket.category),
                  ),
                  _Meta(
                    icon: Icons.schedule_rounded,
                    label: relativeTime(ticket.createdAt),
                  ),
                  if (ticket.isUrgent)
                    _Meta(
                      icon: Icons.priority_high_rounded,
                      label: titleCase(ticket.priority),
                      color: scheme.error,
                    ),
                  if (ticket.assignedToName != null)
                    _Meta(
                      icon: Icons.engineering_outlined,
                      label: ticket.assignedToName!,
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _showDetail(BuildContext context) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => _TicketDetailSheet(ticket: ticket),
    );
  }
}

class _Meta extends StatelessWidget {
  const _Meta({required this.icon, required this.label, this.color});

  final IconData icon;
  final String label;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final tint = color ?? scheme.onSurfaceVariant;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 13, color: tint),
        const SizedBox(width: 4),
        Text(
          label,
          style: Theme.of(context).textTheme.labelSmall?.copyWith(color: tint),
        ),
      ],
    );
  }
}

class _TicketDetailSheet extends StatelessWidget {
  const _TicketDetailSheet({required this.ticket});

  final Ticket ticket;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Text(
                      ticket.title,
                      style: theme.textTheme.titleLarge?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  StatusChip(
                    label: ticket.statusLabel,
                    color: StatusChip.colorFor(ticket.status, scheme),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Text(
                'Raised ${relativeTime(ticket.createdAt)} · '
                '${titleCase(ticket.category)} · ${titleCase(ticket.priority)} priority',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: scheme.onSurfaceVariant,
                ),
              ),
              if (ticket.description.isNotEmpty) ...[
                const SizedBox(height: 16),
                Text(ticket.description, style: theme.textTheme.bodyMedium),
              ],
              if (ticket.photoUrl.isNotEmpty) ...[
                const SizedBox(height: 16),
                ClipRRect(
                  borderRadius: BorderRadius.circular(12),
                  child: Image.network(
                    AppConfig.absoluteUrl(ticket.photoUrl) ?? '',
                    height: 180,
                    width: double.infinity,
                    fit: BoxFit.cover,
                    errorBuilder: (_, _, _) => Container(
                      height: 120,
                      alignment: Alignment.center,
                      color: scheme.surfaceContainerHighest,
                      child: const Icon(Icons.broken_image_outlined),
                    ),
                  ),
                ),
              ],
              const SizedBox(height: 20),
              Text(
                'Updates',
                style: theme.textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 8),
              if (ticket.comments.isEmpty)
                Text(
                  'No updates yet. The team will comment here as they work on it.',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                )
              else
                for (final comment in ticket.comments)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        InitialsAvatar(
                          initials: _initials(comment.authorName),
                          radius: 14,
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Expanded(
                                    child: Text(
                                      comment.authorName ?? 'Team',
                                      style: theme.textTheme.labelMedium?.copyWith(
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                  ),
                                  Text(
                                    relativeTime(comment.createdAt),
                                    style: theme.textTheme.labelSmall?.copyWith(
                                      color: scheme.onSurfaceVariant,
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 2),
                              Text(
                                comment.body,
                                style: theme.textTheme.bodySmall,
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
              if (ticket.resolvedAt != null) ...[
                const SizedBox(height: 8),
                Row(
                  children: [
                    const Icon(
                      Icons.check_circle_rounded,
                      size: 16,
                      color: Color(0xFF15803D),
                    ),
                    const SizedBox(width: 6),
                    Text(
                      'Resolved ${shortDate(ticket.resolvedAt!)}',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: const Color(0xFF15803D),
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  static String _initials(String? name) {
    if (name == null || name.trim().isEmpty) return '?';
    final parts = name.trim().split(RegExp(r'\s+'));
    if (parts.length == 1) return parts.first.substring(0, 1).toUpperCase();
    return (parts.first.substring(0, 1) + parts.last.substring(0, 1)).toUpperCase();
  }
}
