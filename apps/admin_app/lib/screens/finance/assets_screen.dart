import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pgms_core/pgms_core.dart';

import '../../blocs/workspace_bloc.dart';
import '../../services.dart';
import '../../widgets/async_view.dart';
import '../../widgets/confirm.dart';

/// Furniture, appliance and equipment register.
class AssetsScreen extends StatefulWidget {
  const AssetsScreen({super.key});

  @override
  State<AssetsScreen> createState() => _AssetsScreenState();
}

class _AssetsScreenState extends State<AssetsScreen> {
  Future<List<Asset>>? _future;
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

  Future<List<Asset>> _load() =>
      ServicesScope.of(context).finance.assets(propertyId: _scopeId);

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
        child: _AssetSheet(propertyId: propertyId),
      ),
    );
    if (added == true) _reload();
  }

  Future<void> _delete(Asset asset) async {
    final confirmed = await confirmAction(
      context,
      title: 'Remove asset?',
      message: '${asset.name} × ${asset.quantity}',
      confirmLabel: 'Remove',
      destructive: true,
    );
    if (!confirmed || !mounted) return;
    try {
      await ServicesScope.of(context).finance.deleteAsset(asset.id);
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
        title: const Text('Assets'),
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
        label: const Text('Add asset'),
      ),
      body: AsyncView<List<Asset>>(
        future: _future ?? _load(),
        onRetry: _reload,
        isEmpty: (assets) => assets.isEmpty,
        emptyTitle: 'No assets tracked',
        emptyMessage: 'Register furniture and appliances so nothing goes missing.',
        emptyIcon: Icons.chair_outlined,
        builder: (context, assets) {
          final value = assets.fold<double>(0, (sum, a) => sum + a.value * a.quantity);
          final units = assets.fold<int>(0, (sum, a) => sum + a.quantity);
          return RefreshIndicator(
            onRefresh: () async => _reload(),
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
              children: [
                Row(
                  children: [
                    Expanded(
                      child: KpiTile(
                        label: 'Items',
                        value: '$units',
                        icon: Icons.inventory_2_outlined,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: KpiTile(
                        label: 'Book value',
                        value: inr(value, compact: true),
                        icon: Icons.currency_rupee,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                for (final asset in assets)
                  Card(
                    margin: const EdgeInsets.only(bottom: 8),
                    child: ListTile(
                      leading: const Icon(Icons.chair_outlined),
                      title: Text('${asset.name} × ${asset.quantity}'),
                      subtitle: Text(
                        '${titleCase(asset.category)} · ${titleCase(asset.condition)}',
                      ),
                      trailing: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          MoneyText(asset.value * asset.quantity),
                          IconButton(
                            tooltip: 'Remove',
                            onPressed: () => _delete(asset),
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

class _AssetSheet extends StatefulWidget {
  const _AssetSheet({required this.propertyId});

  final String propertyId;

  @override
  State<_AssetSheet> createState() => _AssetSheetState();
}

class _AssetSheetState extends State<_AssetSheet> {
  final _name = TextEditingController();
  final _quantity = TextEditingController(text: '1');
  final _value = TextEditingController();
  String _category = 'furniture';
  String _condition = 'good';
  bool _busy = false;

  static const _categories = ['furniture', 'appliance', 'electronics', 'vehicle', 'other'];
  static const _conditions = ['good', 'fair', 'damaged'];

  @override
  void dispose() {
    _name.dispose();
    _quantity.dispose();
    _value.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_name.text.trim().isEmpty) {
      showSnack(context, 'Enter an asset name', error: true);
      return;
    }
    setState(() => _busy = true);
    try {
      await ServicesScope.of(context).finance.addAsset(
            propertyId: widget.propertyId,
            name: _name.text.trim(),
            category: _category,
            quantity: int.tryParse(_quantity.text.trim()) ?? 1,
            condition: _condition,
            value: double.tryParse(_value.text.trim()) ?? 0,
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
              'Add asset',
              style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
            ),
            const SizedBox(height: 16),
            TextField(
              controller: _name,
              decoration: const InputDecoration(labelText: 'Name'),
              textCapitalization: TextCapitalization.words,
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: DropdownButtonFormField<String>(
                    initialValue: _category,
                    decoration: const InputDecoration(labelText: 'Category'),
                    items: [
                      for (final category in _categories)
                        DropdownMenuItem(value: category, child: Text(titleCase(category))),
                    ],
                    onChanged: (value) => setState(() => _category = value ?? 'furniture'),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: DropdownButtonFormField<String>(
                    initialValue: _condition,
                    decoration: const InputDecoration(labelText: 'Condition'),
                    items: [
                      for (final condition in _conditions)
                        DropdownMenuItem(value: condition, child: Text(titleCase(condition))),
                    ],
                    onChanged: (value) => setState(() => _condition = value ?? 'good'),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _quantity,
                    decoration: const InputDecoration(labelText: 'Quantity'),
                    keyboardType: TextInputType.number,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: TextField(
                    controller: _value,
                    decoration: const InputDecoration(
                      labelText: 'Unit value',
                      prefixText: '₹ ',
                    ),
                    keyboardType: TextInputType.number,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            FilledButton(
              onPressed: _busy ? null : _submit,
              child: _busy
                  ? const SizedBox(
                      height: 18,
                      width: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Text('Save asset'),
            ),
          ],
        ),
      ),
    );
  }
}
