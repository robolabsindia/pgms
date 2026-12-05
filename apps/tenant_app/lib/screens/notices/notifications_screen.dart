import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pgms_core/pgms_core.dart';

import '../../blocs/resident_bloc.dart';
import '../../services.dart';
import '../../widgets/async_view.dart';
import '../../widgets/confirm.dart';

/// The resident's combined Notices + inbox tab.
///
/// The top half is the notice board for the property; the bottom half is the
/// personal inbox that collects rent reminders, ticket updates and visitor
/// alerts.
class NotificationsScreen extends StatefulWidget {
  const NotificationsScreen({super.key});

  @override
  State<NotificationsScreen> createState() => _NotificationsScreenState();
}

class _NotificationsScreenState extends State<NotificationsScreen>
    with SingleTickerProviderStateMixin {
  late final TabController _tabs = TabController(length: 2, vsync: this);
  Future<List<AppNotification>>? _inbox;
  int _unread = 0;
  bool _onlyUnread = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _inbox ??= _loadInbox();
  }

  @override
  void dispose() {
    _tabs.dispose();
    super.dispose();
  }

  Future<List<AppNotification>> _loadInbox() async {
    final repo = ServicesScope.of(context).notifications;
    final rows = await repo.inbox(unread: _onlyUnread ? true : null);
    final count = await repo.unreadCount();
    if (mounted) setState(() => _unread = count);
    return rows;
  }

  void _reloadInbox() {
    setState(() {
      _inbox = _loadInbox();
    });
  }

  Future<void> _markRead(AppNotification row) async {
    if (row.isRead) return;
    try {
      await ServicesScope.of(context).notifications.markRead(row.id);
      _reloadInbox();
    } on ApiException catch (error) {
      if (!mounted) return;
      showSnack(context, error.message, error: true);
    }
  }

  Future<void> _markAll() async {
    try {
      final marked = await ServicesScope.of(context).notifications.markAllRead();
      if (!mounted) return;
      showSnack(context, marked == 0 ? 'Nothing to clear' : 'Cleared $marked');
      _reloadInbox();
    } on ApiException catch (error) {
      if (!mounted) return;
      showSnack(context, error.message, error: true);
    }
  }

  Future<void> _delete(AppNotification row) async {
    try {
      await ServicesScope.of(context).notifications.deleteMine(row.id);
      _reloadInbox();
    } on ApiException catch (error) {
      if (!mounted) return;
      showSnack(context, error.message, error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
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
                  if (_unread > 0) ...[
                    const SizedBox(width: 6),
                    _Badge(count: _unread),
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
              _reloadInbox();
            },
          ),
        ],
      ),
      body: TabBarView(
        controller: _tabs,
        children: [
          _NoticeBoard(onOpenInbox: () => _tabs.animateTo(1)),
          _InboxTab(
            future: _inbox ?? _loadInbox(),
            unread: _unread,
            onlyUnread: _onlyUnread,
            onToggleUnread: (value) {
              setState(() => _onlyUnread = value);
              _reloadInbox();
            },
            onRetry: _reloadInbox,
            onMarkRead: _markRead,
            onMarkAll: _markAll,
            onDelete: _delete,
          ),
        ],
      ),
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
    return BlocBuilder<ResidentBloc, ResidentState>(
      builder: (context, state) {
        if (state.status == ResidentStatus.loading && state.snapshot == null) {
          return const LoadingState(label: 'Loading notices');
        }
        if (state.status == ResidentStatus.error) {
          return ErrorState(
            message: state.error ?? 'Could not load notices',
            onRetry: () =>
                context.read<ResidentBloc>().add(const ResidentLoadRequested()),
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
            context.read<ResidentBloc>().add(const ResidentRefreshRequested());
            await Future<void>.delayed(const Duration(milliseconds: 400));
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
  const _InboxTab({
    required this.future,
    required this.unread,
    required this.onlyUnread,
    required this.onToggleUnread,
    required this.onRetry,
    required this.onMarkRead,
    required this.onMarkAll,
    required this.onDelete,
  });

  final Future<List<AppNotification>> future;
  final int unread;
  final bool onlyUnread;
  final ValueChanged<bool> onToggleUnread;
  final VoidCallback onRetry;
  final ValueChanged<AppNotification> onMarkRead;
  final VoidCallback onMarkAll;
  final ValueChanged<AppNotification> onDelete;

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

  static Color colorFor(String kind, ColorScheme scheme) => switch (kind) {
        'rent_overdue' => const Color(0xFFB91C1C),
        'rent_due' => const Color(0xFFB45309),
        'payment_received' => const Color(0xFF15803D),
        'maintenance' => const Color(0xFFB45309),
        'visitor' => const Color(0xFF0E7490),
        'emergency' => const Color(0xFFB91C1C),
        _ => scheme.primary,
      };

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 8, 0),
          child: Row(
            children: [
              FilterChip(
                label: Text(onlyUnread ? 'Unread only' : 'All messages'),
                selected: onlyUnread,
                onSelected: onToggleUnread,
              ),
              const Spacer(),
              if (unread > 0)
                TextButton.icon(
                  onPressed: onMarkAll,
                  icon: const Icon(Icons.done_all_rounded, size: 16),
                  label: Text('Mark all read'),
                ),
            ],
          ),
        ),
        Expanded(
          child: AsyncView<List<AppNotification>>(
            future: future,
            onRetry: onRetry,
            isEmpty: (rows) => rows.isEmpty,
            emptyTitle: onlyUnread ? 'Inbox zero' : 'Nothing here yet',
            emptyMessage: onlyUnread
                ? 'You have read everything sent to you.'
                : 'Rent reminders, ticket updates and visitor alerts land here.',
            emptyIcon: Icons.mark_email_read_outlined,
            builder: (context, rows) => RefreshIndicator(
              onRefresh: () async => onRetry(),
              child: ListView.separated(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
                itemCount: rows.length,
                separatorBuilder: (_, _) => const SizedBox(height: 8),
                itemBuilder: (context, index) {
                  final row = rows[index];
                  final tint = colorFor(row.kind, theme.colorScheme);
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
                    onDismissed: (_) => onDelete(row),
                    child: Card(
                      margin: EdgeInsets.zero,
                      color: row.isRead
                          ? null
                          : tint.withValues(alpha: 0.05),
                      child: ListTile(
                        onTap: () => onMarkRead(row),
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
          ),
        ),
      ],
    );
  }
}
