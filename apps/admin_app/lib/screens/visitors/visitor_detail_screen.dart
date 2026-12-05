import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pgms_core/pgms_core.dart';

import '../../services.dart';
import '../../widgets/async_view.dart';
import '../../widgets/confirm.dart';

/// Full pass detail with an audit trail of every action taken on it.
class VisitorDetailScreen extends StatefulWidget {
  const VisitorDetailScreen({super.key, required this.visitorId});

  final String visitorId;

  @override
  State<VisitorDetailScreen> createState() => _VisitorDetailScreenState();
}

class _VisitorDetailScreenState extends State<VisitorDetailScreen> {
  Future<(Visitor, List<VisitorLog>)>? _future;
  bool _busy = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _future ??= _load();
  }

  Future<(Visitor, List<VisitorLog>)> _load() async {
    final repo = ServicesScope.of(context).visitors;
    final visitor = await repo.visitor(widget.visitorId);
    final logs = await repo.logs(widget.visitorId);
    return (visitor, logs);
  }

  void _reload() {
    setState(() {
      _future = _load();
    });
  }

  Future<void> _run(
    Future<void> Function(VisitorRepository repo) action,
    String success,
  ) async {
    setState(() => _busy = true);
    try {
      await action(ServicesScope.of(context).visitors);
      if (!mounted) return;
      showSnack(context, success);
      _reload();
    } on ApiException catch (error) {
      if (!mounted) return;
      showSnack(context, error.message, error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _checkOut(Visitor visitor) async {
    final ok = await confirmAction(
      context,
      title: 'Check out ${visitor.fullName}?',
      message: 'This closes the pass for good.',
      confirmLabel: 'Check out',
    );
    if (!ok || !mounted) return;
    await _run((repo) => repo.checkOut(visitor.id), 'Visitor checked out');
  }

  Future<void> _deny(Visitor visitor) async {
    final ok = await confirmAction(
      context,
      title: 'Deny entry to ${visitor.fullName}?',
      message: 'Denied passes cannot be admitted later.',
      confirmLabel: 'Deny entry',
      destructive: true,
    );
    if (!ok || !mounted) return;
    await _run((repo) => repo.deny(visitor.id), 'Entry denied');
  }

  Future<void> _cancel(Visitor visitor) async {
    final ok = await confirmAction(
      context,
      title: 'Cancel the pass for ${visitor.fullName}?',
      message: 'Use this when the visit is no longer happening.',
      confirmLabel: 'Cancel pass',
    );
    if (!ok || !mounted) return;
    await _run((repo) => repo.cancel(visitor.id), 'Pass cancelled');
  }

  Future<void> _toggleBlacklist(Visitor visitor) async {
    final blocking = visitor.isBlacklisted;
    final ok = await confirmAction(
      context,
      title: blocking ? 'Remove from blacklist?' : 'Blacklist ${visitor.fullName}?',
      message: blocking
          ? 'The visitor will be allowed in again.'
          : 'Front desk will not be able to admit this visitor.',
      confirmLabel: blocking ? 'Remove' : 'Blacklist',
      destructive: !blocking,
    );
    if (!ok || !mounted) return;
    await _run(
      (repo) => repo.update(visitor.id, {'is_blacklisted': !blocking}),
      blocking ? 'Removed from blacklist' : 'Visitor blacklisted',
    );
  }

  Future<void> _addPhoto(Visitor visitor) async {
    final picked = await ImagePicker().pickImage(source: ImageSource.gallery);
    if (picked == null || !mounted) return;
    await _run((repo) => repo.uploadPhoto(visitor.id, picked.path), 'Photo saved');
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Visitor'),
        actions: [
          IconButton(
            tooltip: 'Refresh',
            onPressed: _reload,
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: AsyncView<(Visitor, List<VisitorLog>)>(
        future: _future ?? _load(),
        onRetry: _reload,
        builder: (context, data) {
          final (visitor, logs) = data;
          return ListView(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
            children: [
              _HeaderCard(
                visitor: visitor,
                busy: _busy,
                onAdmit: visitor.isExpected
                    ? () => _run((repo) => repo.admit(visitor.id), 'Visitor checked in')
                    : null,
                onCheckOut: visitor.isOnSite ? () => _checkOut(visitor) : null,
                onDeny: visitor.isOpen ? () => _deny(visitor) : null,
                onCancel: visitor.isExpected ? () => _cancel(visitor) : null,
              ),
              const SizedBox(height: 12),
              SectionCard(
                title: 'Details',
                child: Column(
                  children: [
                    _Field(label: 'Phone', value: visitor.phone),
                    _Field(label: 'Relation', value: visitor.visitorTypeLabel),
                    _Field(label: 'Purpose', value: visitor.purpose),
                    _Field(
                      label: 'ID proof',
                      value: [
                        if (visitor.idType.isNotEmpty) titleCase(visitor.idType),
                        if (visitor.idNumber.isNotEmpty) visitor.idNumber,
                      ].join(' · '),
                    ),
                    _Field(label: 'Vehicle', value: visitor.vehicleNo),
                    _Field(label: 'Badge', value: visitor.badgeNo),
                    _Field(
                      label: 'Expected',
                      value: visitor.expectedAt == null
                          ? ''
                          : '${shortDate(visitor.expectedAt!)} · ${relativeTime(visitor.expectedAt!)}',
                    ),
                    _Field(label: 'Notes', value: visitor.notes),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        OutlinedButton.icon(
                          onPressed: _busy ? null : () => _addPhoto(visitor),
                          icon: const Icon(Icons.photo_camera_outlined, size: 18),
                          label: Text(visitor.photoUrl.isEmpty ? 'Add photo' : 'Replace photo'),
                        ),
                        const SizedBox(width: 8),
                        OutlinedButton.icon(
                          onPressed: _busy ? null : () => _toggleBlacklist(visitor),
                          icon: Icon(
                            visitor.isBlacklisted
                                ? Icons.person_add_alt_1_outlined
                                : Icons.block_outlined,
                            size: 18,
                          ),
                          label: Text(visitor.isBlacklisted ? 'Unblock' : 'Blacklist'),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              SectionCard(
                title: 'Activity',
                subtitle: logs.isEmpty ? null : '${logs.length} entries',
                child: logs.isEmpty
                    ? Text('No activity recorded.', style: Theme.of(context).textTheme.bodySmall)
                    : Column(
                        children: [
                          for (final log in logs)
                            Padding(
                              padding: const EdgeInsets.symmetric(vertical: 6),
                              child: Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  const Padding(
                                    padding: EdgeInsets.only(top: 2),
                                    child: Icon(Icons.circle, size: 8),
                                  ),
                                  const SizedBox(width: 10),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          log.actionLabel,
                                          style: Theme.of(context)
                                              .textTheme
                                              .bodyMedium
                                              ?.copyWith(fontWeight: FontWeight.w600),
                                        ),
                                        if (log.note.isNotEmpty)
                                          Text(
                                            log.note,
                                            style: Theme.of(context).textTheme.bodySmall,
                                          ),
                                        Text(
                                          [
                                            relativeTime(log.createdAt),
                                            if (log.actorName != null) 'by ${log.actorName}',
                                          ].join(' · '),
                                          style: Theme.of(context)
                                              .textTheme
                                              .labelSmall
                                              ?.copyWith(
                                                color: Theme.of(context)
                                                    .colorScheme
                                                    .onSurfaceVariant,
                                              ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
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

class _HeaderCard extends StatelessWidget {
  const _HeaderCard({
    required this.visitor,
    required this.busy,
    this.onAdmit,
    this.onCheckOut,
    this.onDeny,
    this.onCancel,
  });

  final Visitor visitor;
  final bool busy;
  final VoidCallback? onAdmit;
  final VoidCallback? onCheckOut;
  final VoidCallback? onDeny;
  final VoidCallback? onCancel;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final initials = visitor.fullName
        .trim()
        .split(RegExp(r'\s+'))
        .where((part) => part.isNotEmpty)
        .map((part) => part[0].toUpperCase())
        .take(2)
        .join();

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                InitialsAvatar(initials: initials.isEmpty ? '?' : initials, radius: 26),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        visitor.fullName,
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        [
                          if (visitor.propertyName != null) visitor.propertyName!,
                          if (visitor.tenantName != null) 'visiting ${visitor.tenantName}',
                          if (visitor.tenantRoom != null) 'Room ${visitor.tenantRoom}',
                        ].join(' · '),
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                StatusChip(label: visitor.statusLabel, color: scheme.primary),
                if (visitor.isBlacklisted)
                  StatusChip(label: 'Blacklisted', color: scheme.error),
                if (visitor.hasVehicle) StatusChip(label: visitor.vehicleNo, dense: true),
                if (visitor.hasIdProof) const StatusChip(label: 'ID verified', dense: true),
                if (visitor.checkedInAt != null)
                  StatusChip(
                    label: visitor.isOnSite
                        ? 'On site ${visitor.durationLabel()}'
                        : 'Stayed ${visitor.durationLabel()}',
                    dense: true,
                  ),
              ],
            ),
            if (onAdmit != null || onCheckOut != null || onDeny != null || onCancel != null) ...[
              const SizedBox(height: 14),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  if (onAdmit != null)
                    FilledButton.icon(
                      onPressed: busy ? null : onAdmit,
                      icon: const Icon(Icons.login, size: 18),
                      label: const Text('Check in'),
                    ),
                  if (onCheckOut != null)
                    FilledButton.icon(
                      onPressed: busy ? null : onCheckOut,
                      icon: const Icon(Icons.logout, size: 18),
                      label: const Text('Check out'),
                    ),
                  if (onCancel != null)
                    OutlinedButton.icon(
                      onPressed: busy ? null : onCancel,
                      icon: const Icon(Icons.event_busy_outlined, size: 18),
                      label: const Text('Cancel pass'),
                    ),
                  if (onDeny != null)
                    OutlinedButton.icon(
                      onPressed: busy ? null : onDeny,
                      style: OutlinedButton.styleFrom(foregroundColor: scheme.error),
                      icon: const Icon(Icons.block_outlined, size: 18),
                      label: const Text('Deny entry'),
                    ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _Field extends StatelessWidget {
  const _Field({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    if (value.trim().isEmpty) return const SizedBox.shrink();
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 96,
            child: Text(
              label,
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ),
          Expanded(
            child: Text(value, style: theme.textTheme.bodyMedium),
          ),
        ],
      ),
    );
  }
}
