import 'package:material_ui/material_ui.dart';
import 'package:pgms_core/pgms_core.dart';

import '../../services.dart';
import '../../widgets/async_view.dart';
import '../../widgets/confirm.dart';

/// The signed-in staff member's own in-app inbox.
class MyInboxScreen extends StatefulWidget {
  const MyInboxScreen({super.key});

  @override
  State<MyInboxScreen> createState() => _MyInboxScreenState();
}

class _MyInboxScreenState extends State<MyInboxScreen> {
  Future<List<AppNotification>>? _future;
  bool _onlyUnread = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _future ??= _load();
  }

  Future<List<AppNotification>> _load() => ServicesScope.of(context)
      .notifications
      .inbox(unread: _onlyUnread ? true : null);

  void _reload() {
    setState(() {
      _future = _load();
    });
  }

  Future<void> _markAll() async {
    try {
      final marked = await ServicesScope.of(context).notifications.markAllRead();
      if (!mounted) return;
      showSnack(context, marked == 0 ? 'Nothing to clear' : 'Cleared $marked');
      _reload();
    } on ApiException catch (error) {
      if (!mounted) return;
      showSnack(context, error.message, error: true);
    }
  }

  Future<void> _markRead(AppNotification row) async {
    if (row.isRead) return;
    try {
      await ServicesScope.of(context).notifications.markRead(row.id);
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
        title: const Text('My inbox'),
        actions: [
          TextButton(onPressed: _markAll, child: const Text('Mark all read')),
          IconButton(
            tooltip: 'Refresh',
            onPressed: _reload,
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
            child: Align(
              alignment: Alignment.centerLeft,
              child: FilterChip(
                label: Text(_onlyUnread ? 'Unread only' : 'All messages'),
                selected: _onlyUnread,
                onSelected: (value) {
                  setState(() => _onlyUnread = value);
                  _reload();
                },
              ),
            ),
          ),
          Expanded(
            child: AsyncView<List<AppNotification>>(
              future: _future ?? _load(),
              onRetry: _reload,
              isEmpty: (rows) => rows.isEmpty,
              emptyTitle: _onlyUnread ? 'Inbox zero' : 'Nothing here yet',
              emptyMessage: 'Rent alerts, ticket updates and visitor pings land here.',
              emptyIcon: Icons.mark_email_read_outlined,
              builder: (context, rows) {
                final theme = Theme.of(context);
                final scheme = theme.colorScheme;
                return RefreshIndicator(
                  onRefresh: () async => _reload(),
                  child: ListView.separated(
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
                    itemCount: rows.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 8),
                    itemBuilder: (context, index) {
                      final row = rows[index];
                      final tint = _AdministrativeTint.of(row.kind, scheme);
                      return Card(
                        margin: EdgeInsets.zero,
                        color: row.isRead ? null : tint.withValues(alpha: 0.05),
                        child: ListTile(
                          onTap: () => _markRead(row),
                          leading: CircleAvatar(
                            radius: 18,
                            backgroundColor: tint.withValues(alpha: 0.14),
                            child: Icon(
                              AdministrativeIcons.forKind(row.kind),
                              size: 18,
                              color: tint,
                            ),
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
                                  color: scheme.onSurfaceVariant,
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

/// Shared icon/tint mapping for notification kinds, used by the staff inbox.
class AdministrativeIcons {
  const AdministrativeIcons._();

  static IconData forKind(String kind) => switch (kind) {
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
}

class _AdministrativeTint {
  const _AdministrativeTint._();

  static Color of(String kind, ColorScheme scheme) => switch (kind) {
        'rent_overdue' => const Color(0xFFB91C1C),
        'rent_due' => const Color(0xFFB45309),
        'payment_received' => const Color(0xFF15803D),
        'maintenance' => const Color(0xFFB45309),
        'visitor' => const Color(0xFF0E7490),
        _ => scheme.primary,
      };
}
