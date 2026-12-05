import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pgms_core/pgms_core.dart';

import '../../blocs/workspace_bloc.dart';
import '../../services.dart';
import '../../widgets/async_view.dart';
import '../../widgets/confirm.dart';

/// Electricity and water readings per property (optionally per room).
class UtilitiesScreen extends StatefulWidget {
  const UtilitiesScreen({super.key});

  @override
  State<UtilitiesScreen> createState() => _UtilitiesScreenState();
}

class _UtilitiesScreenState extends State<UtilitiesScreen> {
  Future<List<UtilityReading>>? _future;
  String? _scopeId;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final scopeId = context.watch<WorkspaceBloc>().state.scopeId;
    if (_future == null || scopeId != _scopeId) {
      _scopeId = scopeId;
      _future = _load();
    }
  }

  Future<List<UtilityReading>> _load() =>
      ServicesScope.of(context).finance.utilities(propertyId: _scopeId);

  void _reload() {
    setState(() {
      _future = _load();
    });
  }

  Future<void> _add() async {
    final propertyId = _scopeId;
    if (propertyId == null) {
      showSnack(context, 'Pick a single property first', error: true);
      return;
    }
    final added = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (context) => Padding(
        padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
        child: _UtilitySheet(propertyId: propertyId),
      ),
    );
    if (added == true) _reload();
  }

  Future<void> _delete(UtilityReading reading) async {
    final confirmed = await confirmAction(
      context,
      title: 'Delete reading?',
      message: '${titleCase(reading.kind)} · ${reading.units.toStringAsFixed(1)} units',
      confirmLabel: 'Delete',
      destructive: true,
    );
    if (!confirmed || !mounted) return;
    try {
      await ServicesScope.of(context).finance.deleteUtility(reading.id);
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
        title: const Text('Utilities'),
        actions: [
          IconButton(
            tooltip: 'Refresh',
            onPressed: _reload,
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _add,
        icon: const Icon(Icons.add),
        label: const Text('Add reading'),
      ),
      body: AsyncView<List<UtilityReading>>(
        future: _future ?? _load(),
        onRetry: _reload,
        isEmpty: (readings) => readings.isEmpty,
        emptyTitle: 'No meter readings',
        emptyMessage: 'Log electricity and water usage to bill tenants accurately.',
        emptyIcon: Icons.bolt_outlined,
        builder: (context, readings) {
          final sorted = [...readings]
            ..sort((a, b) => b.readingDate.compareTo(a.readingDate));
          final electricity = readings
              .where((r) => r.kind == 'electricity')
              .fold<double>(0, (sum, r) => sum + r.amount);
          final water =
              readings.where((r) => r.kind == 'water').fold<double>(0, (sum, r) => sum + r.amount);

          return RefreshIndicator(
            onRefresh: () async => _reload(),
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
              children: [
                Row(
                  children: [
                    Expanded(
                      child: KpiTile(
                        label: 'Electricity',
                        value: inr(electricity, compact: true),
                        icon: Icons.bolt_rounded,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: KpiTile(
                        label: 'Water',
                        value: inr(water, compact: true),
                        icon: Icons.water_drop_outlined,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                for (final reading in sorted)
                  Card(
                    margin: const EdgeInsets.only(bottom: 8),
                    child: ListTile(
                      leading: Icon(
                        reading.kind == 'water'
                            ? Icons.water_drop_outlined
                            : Icons.bolt_rounded,
                      ),
                      title: Text(
                        '${reading.units.toStringAsFixed(1)} units @ ${inr(reading.ratePerUnit)}',
                      ),
                      subtitle: Text(
                        '${titleCase(reading.kind)} · ${shortDate(reading.readingDate)}'
                        '${reading.billed ? ' · billed' : ''}',
                      ),
                      trailing: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          MoneyText(reading.amount),
                          IconButton(
                            tooltip: 'Delete',
                            onPressed: () => _delete(reading),
                            icon: const Icon(Icons.delete_outline, size: 20),
                          ),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
          );
        },
      ),
    );
  }
}

class _UtilitySheet extends StatefulWidget {
  const _UtilitySheet({required this.propertyId});

  final String propertyId;

  @override
  State<_UtilitySheet> createState() => _UtilitySheetState();
}

class _UtilitySheetState extends State<_UtilitySheet> {
  final _units = TextEditingController();
  final _rate = TextEditingController(text: '8');
  String _kind = 'electricity';
  DateTime _readingDate = DateTime.now();
  bool _busy = false;

  @override
  void dispose() {
    _units.dispose();
    _rate.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final units = double.tryParse(_units.text.trim()) ?? 0;
    final rate = double.tryParse(_rate.text.trim()) ?? 0;
    if (units <= 0 || rate <= 0) {
      showSnack(context, 'Enter units and rate', error: true);
      return;
    }
    setState(() => _busy = true);
    try {
      await ServicesScope.of(context).finance.addUtility(
            propertyId: widget.propertyId,
            units: units,
            ratePerUnit: rate,
            readingDate: _readingDate,
            kind: _kind,
          );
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
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Add meter reading',
              style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
            ),
            const SizedBox(height: 16),
            DropdownButtonFormField<String>(
              initialValue: _kind,
              decoration: const InputDecoration(labelText: 'Utility'),
              items: const [
                DropdownMenuItem(value: 'electricity', child: Text('Electricity')),
                DropdownMenuItem(value: 'water', child: Text('Water')),
              ],
              onChanged: (value) => setState(() => _kind = value ?? 'electricity'),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _units,
                    decoration: const InputDecoration(labelText: 'Units'),
                    keyboardType: TextInputType.number,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: TextField(
                    controller: _rate,
                    decoration: const InputDecoration(
                      labelText: 'Rate / unit',
                      prefixText: '₹ ',
                    ),
                    keyboardType: TextInputType.number,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            ListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Reading date'),
              subtitle: Text(shortDate(_readingDate)),
              trailing: const Icon(Icons.calendar_today_outlined),
              onTap: () async {
                final picked = await showDatePicker(
                  context: context,
                  initialDate: _readingDate,
                  firstDate: DateTime(2020),
                  lastDate: DateTime.now(),
                );
                if (picked != null) setState(() => _readingDate = picked);
              },
            ),
            const SizedBox(height: 12),
            FilledButton(
              onPressed: _busy ? null : _submit,
              child: _busy
                  ? const SizedBox(
                      height: 18,
                      width: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Text('Save reading'),
            ),
          ],
        ),
      ),
    );
  }
}
