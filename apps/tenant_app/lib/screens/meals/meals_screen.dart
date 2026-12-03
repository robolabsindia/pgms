import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pgms_core/pgms_core.dart';

import '../../blocs/resident_bloc.dart';
import '../../services.dart';
import '../../widgets/confirm.dart';

/// Today's and upcoming meals for the resident's PG, with a joining/skipping
/// RSVP so the kitchen knows how many plates to cook.
class MealsScreen extends StatelessWidget {
  const MealsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Meals'),
        actions: [
          IconButton(
            tooltip: 'Refresh',
            icon: const Icon(Icons.refresh_rounded),
            onPressed: () =>
                context.read<ResidentBloc>().add(const ResidentRefreshRequested()),
          ),
        ],
      ),
      body: BlocBuilder<ResidentBloc, ResidentState>(
        builder: (context, state) {
          if (state.status == ResidentStatus.loading && state.snapshot == null) {
            return const LoadingState(label: 'Loading the menu');
          }
          if (state.status == ResidentStatus.error) {
            return ErrorState(
              message: state.error ?? 'Could not load the menu',
              onRetry: () =>
                  context.read<ResidentBloc>().add(const ResidentLoadRequested()),
            );
          }
          final meals = state.snapshot?.meals ?? const <MealPlan>[];
          if (meals.isEmpty) {
            return const EmptyState(
              title: 'No meals planned yet',
              message: 'Your PG has not published a menu. Check back soon.',
              icon: Icons.restaurant_outlined,
            );
          }

          final days = <DateTime, List<MealPlan>>{};
          for (final meal in meals) {
            final key = DateTime(meal.servedOn.year, meal.servedOn.month, meal.servedOn.day);
            days.putIfAbsent(key, () => []).add(meal);
          }
          final ordered = days.keys.toList()..sort();

          return RefreshIndicator(
            onRefresh: () async {
              context.read<ResidentBloc>().add(const ResidentRefreshRequested());
              await Future<void>.delayed(const Duration(milliseconds: 400));
            },
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
              children: [
                for (final day in ordered) ...[
                  _DayHeading(day: day),
                  const SizedBox(height: 8),
                  for (final meal in days[day]!) ...[
                    _MealCard(meal: meal),
                    const SizedBox(height: 10),
                  ],
                  const SizedBox(height: 6),
                ],
              ],
            ),
          );
        },
      ),
    );
  }
}

class _DayHeading extends StatelessWidget {
  const _DayHeading({required this.day});

  final DateTime day;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final today = DateTime.now();
    final isToday = day.year == today.year && day.month == today.month && day.day == today.day;
    final tomorrow = today.add(const Duration(days: 1));
    final isTomorrow =
        day.year == tomorrow.year && day.month == tomorrow.month && day.day == tomorrow.day;
    final label = isToday
        ? 'Today'
        : isTomorrow
            ? 'Tomorrow'
            : shortDate(day);

    return Row(
      children: [
        Text(
          label,
          style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700),
        ),
        const SizedBox(width: 8),
        if (!isToday)
          Text(
            dayMonth(day),
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
      ],
    );
  }
}

class _MealCard extends StatefulWidget {
  const _MealCard({required this.meal});

  final MealPlan meal;

  @override
  State<_MealCard> createState() => _MealCardState();
}

class _MealCardState extends State<_MealCard> {
  bool _busy = false;

  Future<void> _respond(String status) async {
    final services = ServicesScope.of(context);
    final current = widget.meal.myResponse?.status;
    if (current == status) {
      final cleared = await confirmAction(
        context,
        title: 'Clear your answer?',
        message: 'You will be counted as "no response" for this meal.',
        confirmLabel: 'Clear',
      );
      if (!cleared) return;
      setState(() => _busy = true);
      try {
        await services.meals.clearRsvp(widget.meal.id);
        if (!mounted) return;
        context.read<ResidentBloc>().add(const ResidentRefreshRequested());
      } on ApiException catch (error) {
        if (!mounted) return;
        showSnack(context, error.message, error: true);
      } finally {
        if (mounted) setState(() => _busy = false);
      }
      return;
    }

    setState(() => _busy = true);
    try {
      await services.meals.rsvp(widget.meal.id, status: status);
      if (!mounted) return;
      showSnack(context, status == 'joining' ? 'See you at the table!' : 'Skipped this meal');
      context.read<ResidentBloc>().add(const ResidentRefreshRequested());
    } on ApiException catch (error) {
      if (!mounted) return;
      showSnack(context, error.message, error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final meal = widget.meal;
    final mine = meal.myResponse;
    final closed = meal.rsvpClosed;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: scheme.primary.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Icon(_iconFor(meal.mealType), size: 18, color: scheme.primary),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        titleCase(meal.mealType),
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: scheme.onSurfaceVariant,
                          letterSpacing: 0.6,
                        ),
                      ),
                      Text(
                        meal.title,
                        style: theme.textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                  ),
                ),
                if (meal.servesAt.isNotEmpty)
                  StatusChip(label: meal.servesAt, icon: Icons.schedule_rounded, dense: true),
              ],
            ),
            if (meal.menu.isNotEmpty) ...[
              const SizedBox(height: 12),
              Text(
                meal.menu,
                style: theme.textTheme.bodyMedium?.copyWith(height: 1.45),
              ),
            ],
            if (meal.notes.isNotEmpty) ...[
              const SizedBox(height: 8),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(Icons.info_outline_rounded, size: 14, color: scheme.onSurfaceVariant),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      meal.notes,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                ],
              ),
            ],
            const SizedBox(height: 12),
            Row(
              children: [
                Icon(Icons.groups_rounded, size: 15, color: scheme.onSurfaceVariant),
                const SizedBox(width: 6),
                Text(
                  '${meal.joiningCount} joining · ${meal.skippingCount} skipping'
                  '${meal.totalTenants > 0 ? ' of ${meal.totalTenants}' : ''}',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            if (closed)
              Row(
                children: [
                  Icon(Icons.lock_clock_rounded, size: 15, color: scheme.onSurfaceVariant),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      mine == null
                          ? 'RSVP closed — you were counted as no response'
                          : 'RSVP closed — you answered "${titleCase(mine.status)}"',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                ],
              )
            else
              Row(
                children: [
                  Expanded(
                    child: _AnswerButton(
                      label: 'Joining',
                      icon: Icons.check_circle_outline_rounded,
                      selected: mine?.status == 'joining',
                      busy: _busy,
                      onTap: () => _respond('joining'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: _AnswerButton(
                      label: 'Skipping',
                      icon: Icons.do_not_disturb_on_outlined,
                      selected: mine?.status == 'skipping',
                      busy: _busy,
                      onTap: () => _respond('skipping'),
                    ),
                  ),
                ],
              ),
          ],
        ),
      ),
    );
  }

  static IconData _iconFor(String mealType) => switch (mealType) {
        'breakfast' => Icons.free_breakfast_rounded,
        'dinner' => Icons.dinner_dining_rounded,
        _ => Icons.lunch_dining_rounded,
      };
}

class _AnswerButton extends StatelessWidget {
  const _AnswerButton({
    required this.label,
    required this.icon,
    required this.selected,
    required this.busy,
    required this.onTap,
  });

  final String label;
  final IconData icon;
  final bool selected;
  final bool busy;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final style = selected
        ? FilledButton.styleFrom(minimumSize: const Size(0, 42))
        : FilledButton.styleFrom(
            minimumSize: const Size(0, 42),
            backgroundColor: scheme.surfaceContainerHighest,
            foregroundColor: scheme.onSurfaceVariant,
          );
    return FilledButton.icon(
      style: style,
      onPressed: busy ? null : onTap,
      icon: Icon(icon, size: 18),
      label: Text(label),
    );
  }
}
