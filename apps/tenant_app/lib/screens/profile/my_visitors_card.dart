import 'package:material_ui/material_ui.dart';
import 'package:pgms_core/pgms_core.dart';

import '../../services.dart';

/// Read-only list of the visitors registered against the resident.
class MyVisitorsCard extends StatefulWidget {
  const MyVisitorsCard({super.key});

  @override
  State<MyVisitorsCard> createState() => _MyVisitorsCardState();
}

class _MyVisitorsCardState extends State<MyVisitorsCard> {
  Future<List<Visitor>>? _future;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _future ??= _load();
  }

  Future<List<Visitor>> _load() => ServicesScope.of(context).visitors.myVisitors();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return FutureBuilder<List<Visitor>>(
      future: _future,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const SectionCard(
            title: 'Visitors',
            child: Padding(
              padding: EdgeInsets.symmetric(vertical: 12),
              child: Center(
                child: SizedBox(
                  height: 20,
                  width: 20,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
              ),
            ),
          );
        }
        if (snapshot.hasError) {
          return SectionCard(
            title: 'Visitors',
            child: Text(
              snapshot.error is ApiException
                  ? (snapshot.error as ApiException).message
                  : 'Could not load visitors',
              style: TextStyle(color: scheme.error),
            ),
          );
        }
        final visitors = snapshot.data ?? const <Visitor>[];
        if (visitors.isEmpty) {
          return const SectionCard(
            title: 'Visitors',
            child: Text('Nobody has been registered against your room yet.'),
          );
        }
        final onSite = visitors.where((v) => v.isOnSite).length;
        return SectionCard(
          title: 'Visitors',
          subtitle: onSite == 0 ? '${visitors.length} on record' : '$onSite on site now',
          child: Column(
            children: [
              for (final visitor in visitors)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 6),
                  child: Row(
                    children: [
                      Icon(
                        visitor.isOnSite
                            ? Icons.person_pin_circle_outlined
                            : Icons.history_outlined,
                        size: 18,
                        color: visitor.isOnSite ? scheme.primary : scheme.onSurfaceVariant,
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              visitor.fullName,
                              style: theme.textTheme.bodyMedium?.copyWith(
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            Text(
                              [
                                visitor.visitorTypeLabel,
                                if (visitor.isOnSite) 'on site ${visitor.durationLabel()}',
                                if (!visitor.isOnSite) relativeTime(visitor.createdAt),
                              ].join(' · '),
                              style: theme.textTheme.labelSmall?.copyWith(
                                color: scheme.onSurfaceVariant,
                              ),
                            ),
                          ],
                        ),
                      ),
                      StatusChip(
                        label: visitor.statusLabel,
                        dense: true,
                        color: visitor.isOnSite ? scheme.primary : null,
                      ),
                    ],
                  ),
                ),
            ],
          ),
        );
      },
    );
  }
}
