import 'package:material_ui/material_ui.dart';
import 'package:pgms_core/pgms_core.dart';

import '../../services.dart';
import '../../widgets/async_view.dart';
import '../../widgets/confirm.dart';

/// Manages the rent rules that decide what a tenancy is billed each month.
///
/// The backend resolves rent as agreement → bed rule → room rule → property
/// rule → bed override → room base rent, so this screen lets the owner set the
/// three rule scopes and shows which one currently wins.
class RentRulesScreen extends StatefulWidget {
  const RentRulesScreen({super.key, required this.propertyId, this.propertyName});

  final String propertyId;
  final String? propertyName;

  @override
  State<RentRulesScreen> createState() => _RentRulesScreenState();
}

class _RentRulesScreenState extends State<RentRulesScreen> {
  Future<List<RentRule>>? _future;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _future ??= _load();
  }

  Future<List<RentRule>> _load() =>
      ServicesScope.of(context).billing.rentRules(widget.propertyId);

  void _reload() {
    setState(() {
      _future = _load();
    });
  }

  Future<void> _addRule() async {
    final saved = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (context) => Padding(
        padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
        child: _RentRuleSheet(propertyId: widget.propertyId),
      ),
    );
    if (saved == true) _reload();
  }

  Future<void> _editRule(RentRule rule) async {
    final saved = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (context) => Padding(
        padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
        child: _RentRuleSheet(propertyId: widget.propertyId, rule: rule),
      ),
    );
    if (saved == true) _reload();
  }

  Future<void> _deactivate(RentRule rule) async {
    final confirmed = await confirmAction(
      context,
      title: 'Deactivate this rule?',
      message: 'Invoices generated after today will use the next matching rule.',
      confirmLabel: 'Deactivate',
      destructive: true,
    );
    if (!confirmed || !mounted) return;
    try {
      await ServicesScope.of(context).billing.deactivateRentRule(rule.id);
      if (!mounted) return;
      showSnack(context, 'Rule deactivated');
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
        title: const Text('Rent rules'),
        actions: [
          IconButton(
            tooltip: 'Refresh',
            onPressed: _reload,
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _addRule,
        icon: const Icon(Icons.add),
        label: const Text('New rule'),
      ),
      body: AsyncView<List<RentRule>>(
        future: _future ?? _load(),
        onRetry: _reload,
        isEmpty: (rules) => rules.isEmpty,
        emptyTitle: 'No rent rules yet',
        emptyMessage:
            'Add a property-wide rule first, then override individual rooms or '
            'beds where the rent differs.',
        emptyIcon: Icons.price_change_outlined,
        emptyActionLabel: 'Add a rule',
        onEmptyAction: _addRule,
        builder: (context, rules) {
          final theme = Theme.of(context);
          final active = rules.where((rule) => rule.isActive).toList();
          final inactive = rules.where((rule) => !rule.isActive).toList();
          final propertyRules = active
              .where((rule) => rule.scope == RentScope.property)
              .toList();
          final roomRules =
              active.where((rule) => rule.scope == RentScope.room).toList();
          final bedRules =
              active.where((rule) => rule.scope == RentScope.bed).toList();

          return ListView(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
            children: [
              if (propertyRules.isNotEmpty)
                SectionCard(
                  title: 'Property default',
                  subtitle: 'Applies to any bed without a more specific rule.',
                  child: Column(
                    children: [
                      for (final rule in propertyRules)
                        _RuleTile(
                          rule: rule,
                          onEdit: () => _editRule(rule),
                          onDeactivate: () => _deactivate(rule),
                        ),
                    ],
                  ),
                ),
              if (roomRules.isNotEmpty) ...[
                const SizedBox(height: 12),
                SectionCard(
                  title: 'Room overrides',
                  child: Column(
                    children: [
                      for (final rule in roomRules)
                        _RuleTile(
                          rule: rule,
                          onEdit: () => _editRule(rule),
                          onDeactivate: () => _deactivate(rule),
                        ),
                    ],
                  ),
                ),
              ],
              if (bedRules.isNotEmpty) ...[
                const SizedBox(height: 12),
                SectionCard(
                  title: 'Bed overrides',
                  child: Column(
                    children: [
                      for (final rule in bedRules)
                        _RuleTile(
                          rule: rule,
                          onEdit: () => _editRule(rule),
                          onDeactivate: () => _deactivate(rule),
                        ),
                    ],
                  ),
                ),
              ],
              if (inactive.isNotEmpty) ...[
                const SizedBox(height: 12),
                SectionCard(
                  title: 'Inactive',
                  child: Column(
                    children: [
                      for (final rule in inactive)
                        _RuleTile(
                          rule: rule,
                          onEdit: () => _editRule(rule),
                          onDeactivate: null,
                        ),
                    ],
                  ),
                ),
              ],
              const SizedBox(height: 12),
              Text(
                'Rent resolves in this order: a tenancy agreement, then a bed '
                'rule, a room rule, a property rule, the bed rent override, and '
                'finally the room base rent.',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _RuleTile extends StatelessWidget {
  const _RuleTile({required this.rule, this.onEdit, this.onDeactivate});

  final RentRule rule;
  final VoidCallback? onEdit;
  final VoidCallback? onDeactivate;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Text(
                      inr(rule.amount),
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(width: 6),
                    Text(
                      '/ month',
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                    if (!rule.isActive) ...[
                      const SizedBox(width: 8),
                      StatusChip(label: 'Inactive', dense: true),
                    ],
                  ],
                ),
                Text(
                  '${rule.scopeLabel} · due day ${rule.dueDay} · ${rule.effectiveLabel}',
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                ),
                if (rule.notes.isNotEmpty)
                  Text(
                    rule.notes,
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
              ],
            ),
          ),
          IconButton(
            tooltip: 'Edit',
            onPressed: onEdit,
            icon: const Icon(Icons.edit_outlined, size: 18),
          ),
          if (onDeactivate != null)
            IconButton(
              tooltip: 'Deactivate',
              onPressed: onDeactivate,
              icon: const Icon(Icons.block, size: 18),
            ),
        ],
      ),
    );
  }
}

class _RentRuleSheet extends StatefulWidget {
  const _RentRuleSheet({required this.propertyId, this.rule});

  final String propertyId;
  final RentRule? rule;

  @override
  State<_RentRuleSheet> createState() => _RentRuleSheetState();
}

class _RentRuleSheetState extends State<_RentRuleSheet> {
  final _form = GlobalKey<FormState>();
  late final TextEditingController _amount;
  late final TextEditingController _dueDay;
  late final TextEditingController _notes;
  late RentScope _scope;
  late DateTime _effectiveFrom;
  List<Room> _rooms = const [];
  Room? _room;
  Bed? _bed;
  bool _saving = false;

  bool get _isEdit => widget.rule != null;

  @override
  void initState() {
    super.initState();
    final rule = widget.rule;
    _amount = TextEditingController(
      text: rule == null ? '' : rule.amount.toStringAsFixed(0),
    );
    _dueDay = TextEditingController(text: '${rule?.dueDay ?? 5}');
    _notes = TextEditingController(text: rule?.notes ?? '');
    _scope = rule?.scope ?? RentScope.property;
    _effectiveFrom = rule?.effectiveFrom ?? DateTime.now();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_rooms.isEmpty && !_isEdit) _loadRooms();
  }

  Future<void> _loadRooms() async {
    try {
      final rooms =
          await ServicesScope.of(context).properties.rooms(widget.propertyId);
      if (!mounted) return;
      setState(() => _rooms = rooms);
    } on ApiException catch (error) {
      if (!mounted) return;
      showSnack(context, error.message, error: true);
    }
  }

  @override
  void dispose() {
    _amount.dispose();
    _dueDay.dispose();
    _notes.dispose();
    super.dispose();
  }

  Future<void> _pickDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _effectiveFrom,
      firstDate: DateTime(2020),
      lastDate: DateTime(2035),
    );
    if (picked != null) setState(() => _effectiveFrom = picked);
  }

  Future<void> _save() async {
    if (!(_form.currentState?.validate() ?? false)) return;
    if (_scope == RentScope.room && _room == null) {
      showSnack(context, 'Pick a room for a room rule', error: true);
      return;
    }
    if (_scope == RentScope.bed && _bed == null) {
      showSnack(context, 'Pick a bed for a bed rule', error: true);
      return;
    }
    setState(() => _saving = true);
    final billing = ServicesScope.of(context).billing;
    try {
      if (_isEdit) {
        await billing.updateRentRule(
          widget.rule!.id,
          amount: double.tryParse(_amount.text),
          dueDay: int.tryParse(_dueDay.text),
          notes: _notes.text.trim(),
        );
      } else {
        await billing.createRentRule(
          propertyId: widget.propertyId,
          amount: double.parse(_amount.text),
          effectiveFrom: _effectiveFrom,
          scope: _scope,
          roomId: _scope == RentScope.room ? _room?.id : null,
          bedId: _scope == RentScope.bed ? _bed?.id : null,
          dueDay: int.tryParse(_dueDay.text) ?? 5,
          notes: _notes.text.trim(),
        );
      }
      if (!mounted) return;
      Navigator.of(context).pop(true);
    } on ApiException catch (error) {
      if (!mounted) return;
      setState(() => _saving = false);
      showSnack(context, error.message, error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final beds = _room?.beds ?? const <Bed>[];
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
        child: Form(
          key: _form,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                _isEdit ? 'Edit rent rule' : 'New rent rule',
                style: theme.textTheme.titleLarge,
              ),
              const SizedBox(height: 16),
              if (!_isEdit) ...[
                SegmentedButton<RentScope>(
                  segments: const [
                    ButtonSegment(value: RentScope.property, label: Text('Property')),
                    ButtonSegment(value: RentScope.room, label: Text('Room')),
                    ButtonSegment(value: RentScope.bed, label: Text('Bed')),
                  ],
                  selected: {_scope},
                  onSelectionChanged: (value) => setState(() {
                    _scope = value.first;
                    if (_scope == RentScope.property) {
                      _room = null;
                      _bed = null;
                    }
                  }),
                ),
                const SizedBox(height: 12),
                if (_scope == RentScope.room || _scope == RentScope.bed) ...[
                  DropdownButtonFormField<Room>(
                    initialValue: _room,
                    decoration: const InputDecoration(
                      labelText: 'Room',
                      border: OutlineInputBorder(),
                    ),
                    items: [
                      for (final room in _rooms)
                        DropdownMenuItem(value: room, child: Text('Room ${room.number}')),
                    ],
                    onChanged: (value) => setState(() {
                      _room = value;
                      _bed = null;
                    }),
                  ),
                  const SizedBox(height: 12),
                ],
                if (_scope == RentScope.bed) ...[
                  DropdownButtonFormField<Bed>(
                    initialValue: _bed,
                    decoration: const InputDecoration(
                      labelText: 'Bed',
                      border: OutlineInputBorder(),
                    ),
                    items: [
                      for (final bed in beds)
                        DropdownMenuItem(value: bed, child: Text(bed.label)),
                    ],
                    onChanged: (value) => setState(() => _bed = value),
                  ),
                  const SizedBox(height: 12),
                ],
              ],
              TextFormField(
                controller: _amount,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(
                  labelText: 'Monthly rent',
                  prefixText: '₹ ',
                  border: OutlineInputBorder(),
                ),
                validator: (value) {
                  final amount = double.tryParse(value?.trim() ?? '');
                  if (amount == null || amount < 0) return 'Enter a valid amount';
                  return null;
                },
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _dueDay,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(
                  labelText: 'Due day of month',
                  border: OutlineInputBorder(),
                ),
                validator: (value) {
                  final day = int.tryParse(value?.trim() ?? '');
                  if (day == null || day < 1 || day > 28) {
                    return 'Use a day between 1 and 28';
                  }
                  return null;
                },
              ),
              if (!_isEdit) ...[
                const SizedBox(height: 12),
                OutlinedButton.icon(
                  onPressed: _pickDate,
                  icon: const Icon(Icons.event_outlined, size: 18),
                  label: Text('Effective from ${shortDate(_effectiveFrom)}'),
                ),
              ],
              const SizedBox(height: 12),
              TextFormField(
                controller: _notes,
                maxLines: 2,
                decoration: const InputDecoration(
                  labelText: 'Notes (optional)',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 20),
              FilledButton(
                onPressed: _saving ? null : _save,
                child: _saving
                    ? const SizedBox(
                        height: 18,
                        width: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : Text(_isEdit ? 'Save changes' : 'Create rule'),
              ),
              const SizedBox(height: 8),
              TextButton(
                onPressed: _saving ? null : () => Navigator.of(context).pop(false),
                child: const Text('Cancel'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
