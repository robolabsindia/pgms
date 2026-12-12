import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pgms_core/pgms_core.dart';

import '../../blocs/inbox_bloc.dart';
import '../../blocs/mutation_status.dart';
import '../../blocs/resident_bloc.dart';
import '../../widgets/confirm.dart';

/// The resident's combined Notices + Inbox tab driven by [ResidentBloc] and
/// [InboxBloc].
class NotificationsScreen extends StatefulWidget {
  const NotificationsScreen({super.key});

  @override
  State<NotificationsScreen> createState() => _NotificationsScreenState();
}

class _NotificationsScreenState extends State<NotificationsScreen>
    with SingleTickerProviderStateMixin {
  late final TabController _tabs = TabController(length: 2, vsync: this);

  @override
  void dispose() {
    _tabs.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return BlocConsumer<InboxBloc, InboxState>(
      listenWhen: (previous, current) =>
          current.feedback != null && previous.feedback != current.feedback,
      listener: (context, state) {
        showSnack(context, state.feedback!, error: state.feedbackIsError);
        context.read<InboxBloc>().add(const InboxFeedbackCleared());
      },
      builder: (context, inboxState) {
        return Scaffold(
          appBar: AppBar(
            title: const Text('Notices'),
            bottom: TabBar(
              controller: _tabs,
              tabs: [
                const Tab(text: 'Notice board'),
                Tab(
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      const Text('Inbox'),
                      if (inboxState.unreadCount > 0) ...[
                        const SizedBox(width: 6),
                        _Badge(count: inboxState.unreadCount),
                      ],
                    ],
                  ),
                ),
              ],
            ),
            actions: [
              IconButton(
                tooltip: 'Refresh',
                icon: const Icon(Icons.refresh_rounded),
                onPressed: () {
                  context
                      .read<ResidentBloc>()
                      .add(const ResidentRefreshRequested());
                  context
                      .read<InboxBloc>()
                      .add(const InboxLoadRequested(refresh: true));
                },
              ),
            ],
          ),
          body: TabBarView(
            controller: _tabs,
            children: [
              _NoticeBoard(onOpenInbox: () => _tabs.animateTo(1)),
              _InboxTab(state: inboxState),
            ],
          ),
        );
      },
    );
  }
}

class _Badge extends StatelessWidget {
  const _Badge({required this.count});

  final int count;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
      constraints: const BoxConstraints(minWidth: 18),
      decoration: BoxDecoration(
        color: scheme.error,
        borderRadius: BorderRadius.circular(9),
      ),
      child: Text(
        count > 99 ? '99+' : '$count',
        textAlign: TextAlign.center,
        style: TextStyle(
          color: scheme.onError,
          fontSize: 10,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}

class _NoticeBoard extends StatelessWidget {
  const _NoticeBoard({required this.onOpenInbox});

  final VoidCallback onOpenInbox;

  @override
  Widget build(BuildContext context) {
    final residentBloc = context.read<ResidentBloc>();
    return BlocBuilder<ResidentBloc, ResidentState>(
      builder: (context, state) {
        if (state.status == ResidentStatus.loading && state.snapshot == null) {
          return const LoadingState(label: 'Loading notices');
        }
        if (state.status == ResidentStatus.error) {
          return ErrorState(
            message: state.error ?? 'Could not load notices',
            onRetry: () => residentBloc.add(const ResidentLoadRequested()),
          );
        }
        final all = state.snapshot?.notices ?? const <Notice>[];
        final notices = all.where((n) => !n.isExpired).toList();
        if (notices.isEmpty) {
          return EmptyState(
            title: 'No notices yet',
            message: 'Announcements from your PG will show up here.',
            icon: Icons.campaign_outlined,
            actionLabel: 'Open my inbox',
            onAction: onOpenInbox,
          );
        }

        final sorted = [...notices]..sort((a, b) {
            if (a.pinned != b.pinned) return a.pinned ? -1 : 1;
            return b.publishedAt.compareTo(a.publishedAt);
          });

        return RefreshIndicator(
          onRefresh: () async {
            residentBloc.add(const ResidentRefreshRequested());
            await waitForState(
              residentBloc,
              (next) => next.status != ResidentStatus.loading,
            );
          },
          child: ListView.separated(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
            itemCount: sorted.length,
            separatorBuilder: (_, _) => const SizedBox(height: 10),
            itemBuilder: (context, index) => _NoticeCard(notice: sorted[index]),
          ),
        );
      },
    );
  }
}

class _NoticeCard extends StatelessWidget {
  const _NoticeCard({required this.notice});

  final Notice notice;

  static IconData iconFor(String kind) => switch (kind) {
        'rent' => Icons.currency_rupee_rounded,
        'maintenance' => Icons.build_rounded,
        'rules' => Icons.gavel_rounded,
        'event' => Icons.celebration_rounded,
        'emergency' => Icons.warning_amber_rounded,
        _ => Icons.campaign_rounded,
      };

  static Color colorFor(
    String kind,
    ColorScheme scheme,
    AppSemanticColors semantic,
  ) =>
      switch (kind) {
        'rent' => semantic.success,
        'maintenance' => semantic.warning,
        'rules' => scheme.tertiary,
        'event' => semantic.info,
        'emergency' => scheme.error,
        _ => scheme.primary,
      };

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final semantic = AppSemanticColors.of(context);
    final tint = colorFor(notice.kind, scheme, semantic);

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  padding: const EdgeInsets.all(7),
                  decoration: BoxDecoration(
                    color: tint.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(9),
                  ),
                  child: Icon(iconFor(notice.kind), size: 18, color: tint),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          if (notice.pinned) ...[
                            Icon(
                              Icons.push_pin_rounded,
                              size: 14,
                              color: scheme.primary,
                            ),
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
                      Text(
                        relativeTime(notice.publishedAt),
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            if (notice.body.isNotEmpty) ...[
              const SizedBox(height: 12),
              Text(
                notice.body,
                style: theme.textTheme.bodyMedium?.copyWith(height: 1.4),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _InboxTab extends StatelessWidget {
  const _InboxTab({required this.state});

  final InboxState state;

  static IconData iconFor(String kind) => switch (kind) {
        'rent_due' => Icons.event_available_rounded,
        'rent_overdue' => Icons.error_outline_rounded,
        'payment_received' => Icons.check_circle_outline_rounded,
        'move_in' => Icons.login_rounded,
        'move_out' => Icons.logout_rounded,
        'maintenance' => Icons.build_rounded,
        'visitor' => Icons.person_pin_circle_outlined,
        'admission' => Icons.how_to_reg_rounded,
        'announcement' => Icons.campaign_rounded,
        _ => Icons.notifications_none_rounded,
      };

  static Color colorFor(
    String kind,
    ColorScheme scheme,
    AppSemanticColors semantic,
  ) =>
      switch (kind) {
        'rent_overdue' => scheme.error,
        'rent_due' => semantic.warning,
        'payment_received' => semantic.success,
        'maintenance' => semantic.warning,
        'visitor' => semantic.info,
        'emergency' => scheme.error,
        _ => scheme.primary,
      };

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final semantic = AppSemanticColors.of(context);
    final bloc = context.read<InboxBloc>();

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 8, 0),
          child: Row(
            children: [
              FilterChip(
                label: Text(state.onlyUnread ? 'Unread only' : 'All messages'),
                selected: state.onlyUnread,
                onSelected: (value) =>
                    bloc.add(InboxLoadRequested(onlyUnread: value)),
              ),
              const Spacer(),
              if (state.unreadCount > 0)
                TextButton.icon(
                  onPressed: () => bloc.add(const InboxAllReadRequested()),
                  icon: const Icon(Icons.done_all_rounded, size: 16),
                  label: const Text('Mark all read'),
                ),
            ],
          ),
        ),
        Expanded(
          child: switch (state.status) {
            InboxStatus.initial || InboxStatus.loading when state.items.isEmpty =>
              const LoadingState(),
            InboxStatus.failure when state.items.isEmpty => ErrorState(
                message: state.error ?? 'Could not load inbox',
                onRetry: () => bloc.add(const InboxLoadRequested()),
              ),
            _ when state.items.isEmpty => EmptyState(
                title: state.onlyUnread ? 'Inbox zero' : 'Nothing here yet',
                message: state.onlyUnread
                    ? 'You have read everything sent to you.'
                    : 'Rent reminders, ticket updates and visitor alerts land here.',
                icon: Icons.mark_email_read_outlined,
              ),
            _ => RefreshIndicator(
                onRefresh: () async {
                  bloc.add(const InboxLoadRequested(refresh: true));
                  await waitForState(
                    bloc,
                    (next) =>
                        !next.refreshing && next.status != InboxStatus.loading,
                  );
                },
                child: ListView.separated(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
                  itemCount: state.items.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 8),
                  itemBuilder: (context, index) {
                    final row = state.items[index];
                    final tint = colorFor(row.kind, theme.colorScheme, semantic);
                    return Dismissible(
                      key: ValueKey(row.id),
                      direction: DismissDirection.endToStart,
                      background: Container(
                        alignment: Alignment.centerRight,
                        padding: const EdgeInsets.only(right: 20),
                        decoration: BoxDecoration(
                          color: theme.colorScheme.errorContainer,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Icon(
                          Icons.delete_outline,
                          color: theme.colorScheme.onErrorContainer,
                        ),
                      ),
                      onDismissed: (_) =>
                          bloc.add(InboxNotificationDeleted(row.id)),
                      child: Card(
                        margin: EdgeInsets.zero,
                        color: row.isRead ? null : tint.withValues(alpha: 0.05),
                        child: ListTile(
                          onTap: () => bloc.add(InboxNotificationRead(row)),
                          leading: CircleAvatar(
                            radius: 18,
                            backgroundColor: tint.withValues(alpha: 0.14),
                            child: Icon(iconFor(row.kind), size: 18, color: tint),
                          ),
                          title: Text(
                            row.title,
                            style: theme.textTheme.bodyMedium?.copyWith(
                              fontWeight:
                                  row.isRead ? FontWeight.w500 : FontWeight.w700,
                            ),
                          ),
                          subtitle: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              if (row.body.isNotEmpty)
                                Padding(
                                  padding: const EdgeInsets.only(top: 2),
                                  child: Text(
                                    row.body,
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                              const SizedBox(height: 2),
                              Text(
                                relativeTime(row.sentAt),
                                style: theme.textTheme.labelSmall?.copyWith(
                                  color: theme.colorScheme.onSurfaceVariant,
                                ),
                              ),
                            ],
                          ),
                          trailing: row.isRead
                              ? null
                              : Container(
                                  height: 8,
                                  width: 8,
                                  decoration: BoxDecoration(
                                    color: tint,
                                    shape: BoxShape.circle,
                                  ),
                                ),
                        ),
                      ),
                    );
                  },
                ),
              ),
          },
        ),
      ],
    );
  }
}
