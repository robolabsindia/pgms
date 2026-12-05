import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pgms_core/pgms_core.dart';

import '../../blocs/workspace_bloc.dart';
import '../../services.dart';
import '../../widgets/async_view.dart';
import '../../widgets/confirm.dart';

/// Wall-clock fallbacks matching the API when the planner leaves "Served at" blank.
const _defaultServingTimes = {
  'breakfast': '08:00',
  'lunch': '13:00',
  'dinner': '20:00',
};

/// True when the selected day or its serving time has already passed.
bool _isPastMealSlot(DateTime day, String mealType, String servesAt) {
  final now = DateTime.now();
  final today = DateTime(now.year, now.month, now.day);
  final servingDay = DateTime(day.year, day.month, day.day);
  if (servingDay.isBefore(today)) return true;

  final raw = servesAt.trim();
  final clock = raw.isEmpty ? _defaultServingTimes[mealType] ?? '23:59' : raw;
  final parts = clock.split(':');
  if (parts.length != 2) return false;
  final hour = int.tryParse(parts[0]);
  final minute = int.tryParse(parts[1]);
  if (hour == null || minute == null || hour > 23 || minute > 59) return false;
  return DateTime(day.year, day.month, day.day, hour, minute).isBefore(now);
}

/// Daily menu planner. Staff publish what the kitchen is cooking and watch the
/// joining / skipping headcount so nothing gets wasted.
class MealsScreen extends StatefulWidget {
  const MealsScreen({super.key});

  @override
  State<MealsScreen> createState() => _MealsScreenState();
}

class _MealsScreenState extends State<MealsScreen> {
  Future<List<MealPlan>>? _future;
  String? _scopeId;
  late DateTime _day;

  @override
  void initState() {
    super.initState();
    final now = DateTime.now();
    _day = DateTime(now.year, now.month, now.day);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final scopeId = context.watch<WorkspaceBloc>().state.scopeId;
    if (_future == null || scopeId != _scopeId) {
      _scopeId = scopeId;
      _future = _load();
    }
  }

  Future<List<MealPlan>> _load() => ServicesScope.of(context).meals.meals(
        propertyId: _scopeId,
        from: _day,
        to: _day,
      );

  void _reload() {
    setState(() {
      _future = _load();
    });
  }

  void _shiftDay(int days) {
    setState(() {
      _day = _day.add(Duration(days: days));
      _future = _load();
    });
  }

  Future<void> _create() async {
    final propertyId = _scopeId;
    if (propertyId == null) {
      showSnack(context, 'Pick a single property first', error: true);
      return;
    }
    final saved = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (context) => Padding(
        padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
        child: _MealSheet(propertyId: propertyId, day: _day),
      ),
    );
    if (saved == true) _reload();
  }

  Future<void> _edit(MealPlan meal) async {
    final saved = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (context) => Padding(
        padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
        child: _MealSheet(propertyId: meal.propertyId, day: _day, meal: meal),
      ),
    );
    if (saved == true) _reload();
  }

  Future<void> _delete(MealPlan meal) async {
    final confirmed = await confirmAction(
      context,
      title: 'Delete this meal?',
      message: '${titleCase(meal.mealType)} · ${meal.title}',
      confirmLabel: 'Delete',
      destructive: true,
    );
    if (!confirmed || !mounted) return;
    try {
      await ServicesScope.of(context).meals.deleteMeal(meal.id);
      _reload();
    } on ApiException catch (error) {
      if (!mounted) return;
      showSnack(context, error.message, error: true);
    }
  }

  Future<void> _showResponses(MealPlan meal) async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (context) => _ResponsesSheet(meal: meal),
    );
  }

  @override
  Widget build(BuildContext context) {
    final today = DateTime.now();
    final isToday = _day.year == today.year &&
        _day.month == today.month &&
        _day.day == today.day;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Meal planner'),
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
        icon: const Icon(Icons.restaurant_menu_outlined),
        label: const Text('Add meal'),
      ),
      body: Column(
        children: [
          _DayBar(
            day: _day,
            isToday: isToday,
            onPrevious: isToday ? null : () => _shiftDay(-1),
            onNext: () => _shiftDay(1),
            onToday: isToday
                ? null
                : () => setState(() {
                      _day = DateTime(today.year, today.month, today.day);
                      _future = _load();
                    }),
          ),
          const Divider(height: 1),
          Expanded(
            child: AsyncView<List<MealPlan>>(
              future: _future ?? _load(),
              onRetry: _reload,
              isEmpty: (meals) => meals.isEmpty,
              emptyTitle: 'Nothing planned',
              emptyMessage: 'Publish a menu so residents can tell you they are coming.',
              emptyIcon: Icons.restaurant_menu_outlined,
              builder: (context, meals) {
                final sorted = [...meals]..sort((a, b) {
                    const order = {'breakfast': 0, 'lunch': 1, 'dinner': 2};
                    return (order[a.mealType] ?? 3).compareTo(order[b.mealType] ?? 3);
                  });
                return RefreshIndicator(
                  onRefresh: () async => _reload(),
                  child: ListView.separated(
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 96),
                    itemCount: sorted.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 10),
                    itemBuilder: (context, index) {
                      final meal = sorted[index];
                      return _MealTile(
                        meal: meal,
                        onEdit: () => _edit(meal),
                        onDelete: () => _delete(meal),
                        onResponses: () => _showResponses(meal),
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

class _DayBar extends StatelessWidget {
  const _DayBar({
    required this.day,
    required this.isToday,
    required this.onPrevious,
    required this.onNext,
    required this.onToday,
  });

  final DateTime day;
  final bool isToday;
  final VoidCallback? onPrevious;
  final VoidCallback onNext;
  final VoidCallback? onToday;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(8, 8, 8, 8),
      child: Row(
        children: [
          IconButton(
            tooltip: 'Previous day',
            onPressed: onPrevious,
            icon: const Icon(Icons.chevron_left),
          ),
          Expanded(
            child: Column(
              children: [
                Text(
                  isToday ? 'Today' : shortDate(day),
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                Text(
                  dayMonth(day),
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
          IconButton(
            tooltip: 'Next day',
            onPressed: onNext,
            icon: const Icon(Icons.chevron_right),
          ),
          if (onToday != null)
            TextButton(onPressed: onToday, child: const Text('Today')),
        ],
      ),
    );
  }
}

class _MealTile extends StatelessWidget {
  const _MealTile({
    required this.meal,
    required this.onEdit,
    required this.onDelete,
    required this.onResponses,
  });

  final MealPlan meal;
  final VoidCallback onEdit;
  final VoidCallback onDelete;
  final VoidCallback onResponses;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    return Card(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 12, 6, 12),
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
                  child: Icon(
                    _iconFor(meal.mealType),
                    size: 18,
                    color: scheme.primary,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        meal.title,
                        style: theme.textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      Text(
                        [
                          titleCase(meal.mealType),
                          if (meal.servesAt.isNotEmpty) 'served at ${meal.servesAt}',
                        ].join(' · '),
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
                if (!meal.isPublished)
                  const Padding(
                    padding: EdgeInsets.only(right: 4),
                    child: StatusChip(label: 'Draft', color: Colors.orange, dense: true),
                  ),
                PopupMenuButton<String>(
                  tooltip: 'Meal actions',
                  onSelected: (value) {
                    switch (value) {
                      case 'edit':
                        onEdit();
                      case 'delete':
                        onDelete();
                    }
                  },
                  itemBuilder: (context) => const [
                    PopupMenuItem(value: 'edit', child: Text('Edit')),
                    PopupMenuItem(value: 'delete', child: Text('Delete')),
                  ],
                ),
              ],
            ),
            if (meal.menu.isNotEmpty) ...[
              const SizedBox(height: 8),
              Text(meal.menu, style: theme.textTheme.bodyMedium),
            ],
            if (meal.notes.isNotEmpty) ...[
              const SizedBox(height: 4),
              Text(
                meal.notes,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: scheme.onSurfaceVariant,
                  fontStyle: FontStyle.italic,
                ),
              ),
            ],
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 6,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                StatusChip(
                  label: '${meal.joiningCount} joining',
                  color: const Color(0xFF15803D),
                  icon: Icons.check_circle_outline,
                  dense: true,
                ),
                StatusChip(
                  label: '${meal.skippingCount} skipping',
                  color: const Color(0xFFB45309),
                  icon: Icons.remove_circle_outline,
                  dense: true,
                ),
                StatusChip(
                  label: '${meal.noResponseCount} no reply',
                  color: scheme.outline,
                  icon: Icons.help_outline,
                  dense: true,
                ),
                TextButton.icon(
                  onPressed: onResponses,
                  icon: const Icon(Icons.people_outline, size: 16),
                  label: const Text('Who is coming'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _MealSheet extends StatefulWidget {
  const _MealSheet({required this.propertyId, required this.day, this.meal});

  final String propertyId;
  final DateTime day;
  final MealPlan? meal;

  @override
  State<_MealSheet> createState() => _MealSheetState();
}

class _MealSheetState extends State<_MealSheet> {
  static const _types = ['breakfast', 'lunch', 'dinner'];

  late final TextEditingController _title;
  late final TextEditingController _menu;
  late final TextEditingController _notes;
  late final TextEditingController _servesAt;
  late String _mealType;
  late bool _published;
  bool _busy = false;

  bool get _isEdit => widget.meal != null;

  @override
  void initState() {
    super.initState();
    final meal = widget.meal;
    _title = TextEditingController(text: meal?.title ?? '');
    _menu = TextEditingController(text: meal?.menu ?? '');
    _notes = TextEditingController(text: meal?.notes ?? '');
    _servesAt = TextEditingController(text: meal?.servesAt ?? '');
    _mealType = meal?.mealType ?? 'lunch';
    _published = meal?.isPublished ?? true;
  }

  @override
  void dispose() {
    _title.dispose();
    _menu.dispose();
    _notes.dispose();
    _servesAt.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_title.text.trim().length < 2) {
      showSnack(context, 'Enter a meal title', error: true);
      return;
    }
    if (_isPastMealSlot(
      widget.meal?.servedOn ?? widget.day,
      _mealType,
      _servesAt.text,
    )) {
      showSnack(context, 'Cannot plan a meal for a past serving time', error: true);
      return;
    }
    setState(() => _busy = true);
    final services = ServicesScope.of(context);
    try {
      if (_isEdit) {
        await services.meals.updateMeal(widget.meal!.id, {
          'meal_type': _mealType,
          'title': _title.text.trim(),
          'menu': _menu.text.trim(),
          'notes': _notes.text.trim(),
          'serves_at': _servesAt.text.trim(),
          'is_published': _published,
        });
      } else {
        await services.meals.createMeal(
          propertyId: widget.propertyId,
          servedOn: widget.day,
          title: _title.text.trim(),
          mealType: _mealType,
          menu: _menu.text.trim(),
          notes: _notes.text.trim(),
          servesAt: _servesAt.text.trim(),
          isPublished: _published,
        );
      }
      if (!mounted) return;
      Navigator.of(context).pop(true);
    } on ApiException catch (error) {
      if (!mounted) return;
      setState(() => _busy = false);
      showSnack(context, error.message, error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              _isEdit ? 'Edit meal' : 'New meal',
              style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
            ),
            const SizedBox(height: 4),
            Text(
              shortDate(widget.day),
              style: Theme.of(context).textTheme.labelSmall?.copyWith(
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
            ),
            const SizedBox(height: 16),
            DropdownButtonFormField<String>(
              initialValue: _mealType,
              decoration: const InputDecoration(labelText: 'Meal'),
              items: [
                for (final type in _types)
                  DropdownMenuItem(value: type, child: Text(titleCase(type))),
              ],
              onChanged: (value) => setState(() => _mealType = value ?? 'lunch'),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _title,
              decoration: const InputDecoration(labelText: 'Title'),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _menu,
              decoration: const InputDecoration(
                labelText: 'Menu',
                hintText: 'Rice, dal, roti, sabzi, curd',
              ),
              minLines: 2,
              maxLines: 4,
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _servesAt,
              decoration: const InputDecoration(
                labelText: 'Served at',
                hintText: '13:00',
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _notes,
              decoration: const InputDecoration(
                labelText: 'Notes',
                hintText: 'Extra rotis on request',
              ),
              minLines: 1,
              maxLines: 3,
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Publish to residents'),
              subtitle: const Text('Drafts stay hidden from the tenant app'),
              value: _published,
              onChanged: (value) => setState(() => _published = value),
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
                  : Text(_isEdit ? 'Save changes' : 'Publish meal'),
            ),
          ],
        ),
      ),
    );
  }
}

class _ResponsesSheet extends StatefulWidget {
  const _ResponsesSheet({required this.meal});

  final MealPlan meal;

  @override
  State<_ResponsesSheet> createState() => _ResponsesSheetState();
}

class _ResponsesSheetState extends State<_ResponsesSheet> {
  Future<List<MealResponse>>? _future;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _future ??= ServicesScope.of(context).meals.mealResponses(widget.meal.id);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Who is coming',
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              '${widget.meal.title} · ${widget.meal.joiningCount} joining, '
              '${widget.meal.skippingCount} skipping',
              style: theme.textTheme.labelSmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 12),
            ConstrainedBox(
              constraints: const BoxConstraints(maxHeight: 360),
              child: AsyncView<List<MealResponse>>(
                future: _future!,
                isEmpty: (responses) => responses.isEmpty,
                emptyTitle: 'No replies yet',
                emptyMessage: 'Residents have not answered for this meal.',
                emptyIcon: Icons.people_outline,
                builder: (context, responses) {
                  final sorted = [...responses]
                    ..sort((a, b) {
                      if (a.isJoining != b.isJoining) return a.isJoining ? -1 : 1;
                      return (a.tenantName ?? '').compareTo(b.tenantName ?? '');
                    });
                  return ListView.separated(
                    shrinkWrap: true,
                    itemCount: sorted.length,
                    separatorBuilder: (_, _) => const Divider(height: 1),
                    itemBuilder: (context, index) {
                      final response = sorted[index];
                      return ListTile(
                        dense: true,
                        contentPadding: EdgeInsets.zero,
                        leading: Icon(
                          response.isJoining
                              ? Icons.check_circle_outline
                              : Icons.remove_circle_outline,
                          color: response.isJoining
                              ? const Color(0xFF15803D)
                              : const Color(0xFFB45309),
                        ),
                        title: Text(response.tenantName ?? response.tenantId),
                        subtitle: response.note.isEmpty ? null : Text(response.note),
                        trailing: Text(
                          response.isJoining ? 'Joining' : 'Skipping',
                          style: theme.textTheme.labelSmall,
                        ),
                      );
                    },
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}

IconData _iconFor(String mealType) => switch (mealType) {
      'breakfast' => Icons.free_breakfast_outlined,
      'dinner' => Icons.dinner_dining_outlined,
      _ => Icons.lunch_dining_outlined,
    };
