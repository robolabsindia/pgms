import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pgms_core/pgms_core.dart';

import '../../blocs/workspace_bloc.dart';
import '../../services.dart';
import '../../widgets/async_view.dart';
import '../../widgets/confirm.dart';
import 'expense_summary_screen.dart';

/// Expense ledger with recurring bills, per-category totals and a quick add sheet.
class ExpensesScreen extends StatefulWidget {
  const ExpensesScreen({super.key});

  @override
  State<ExpensesScreen> createState() => _ExpensesScreenState();
}

class _ExpensesScreenState extends State<ExpensesScreen> {
  Future<List<Expense>>? _future;
  String? _scopeId;
  String? _category;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final scopeId = context.watch<WorkspaceBloc>().state.scopeId;
    if (_future == null || scopeId != _scopeId) {
      _scopeId = scopeId;
      _future = _load();
    }
  }

  Future<List<Expense>> _load() => ServicesScope.of(context).finance.expenses(
        propertyId: _scopeId,
        category: _category,
      );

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
        child: _ExpenseSheet(propertyId: propertyId),
      ),
    );
    if (added == true) _reload();
  }

  Future<void> _delete(Expense expense) async {
    final confirmed = await confirmAction(
      context,
      title: 'Delete expense?',
      message:
          '${expense.label} · ${inr(expense.amount)}',
      confirmLabel: 'Delete',
      destructive: true,
    );
    if (!confirmed || !mounted) return;
    try {
      await ServicesScope.of(context).finance.deleteExpense(expense.id);
      _reload();
    } on ApiException catch (error) {
      if (!mounted) return;
      showSnack(context, error.message, error: true);
    }
  }

  Future<void> _markPaid(Expense expense) async {
    try {
      await ServicesScope.of(context).finance.markExpensePaid(expense.id);
      _reload();
    } on ApiException catch (error) {
      if (!mounted) return;
      showSnack(context, error.message, error: true);
    }
  }

  Future<void> _rollRecurring(Expense expense) async {
    try {
      final clone = await ServicesScope.of(context).finance.rollRecurringExpense(expense.id);
      if (!mounted) return;
      showSnack(context, 'Logged next bill for ${shortDate(clone.spentOn)}');
      _reload();
    } on ApiException catch (error) {
      if (!mounted) return;
      showSnack(context, error.message, error: true);
    }
  }

  Future<void> _uploadBill(Expense expense) async {
    final file = await ImagePicker().pickImage(source: ImageSource.gallery, imageQuality: 80);
    if (file == null || !mounted) return;
    try {
      await ServicesScope.of(context).finance.uploadBill(expense.id, file.path);
      if (!mounted) return;
      showSnack(context, 'Bill attached');
      _reload();
    } on ApiException catch (error) {
      if (!mounted) return;
      showSnack(context, error.message, error: true);
    }
  }

  void _openSummary() {
    Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (_) => const ExpenseSummaryScreen()),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(
        title: const Text('Expenses'),
        actions: [
          IconButton(
            tooltip: 'Summary',
            onPressed: _openSummary,
            icon: const Icon(Icons.insights_outlined),
          ),
          PopupMenuButton<String>(
            tooltip: 'Filter',
            icon: const Icon(Icons.filter_alt_outlined),
            onSelected: (value) => setState(() {
              _category = value == 'all' ? null : value;
              _future = _load();
            }),
            itemBuilder: (context) => [
              const PopupMenuItem(value: 'all', child: Text('All categories')),
              for (final category in _ExpenseSheetState.categories)
                PopupMenuItem(value: category, child: Text(titleCase(category))),
            ],
          ),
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
        label: const Text('Add expense'),
      ),
      body: AsyncView<List<Expense>>(
        future: _future ?? _load(),
        onRetry: _reload,
        isEmpty: (expenses) => expenses.isEmpty,
        emptyTitle: 'No expenses logged',
        emptyMessage: 'Track salaries, repairs and groceries to see net profit.',
        emptyIcon: Icons.account_balance_wallet_outlined,
        builder: (context, expenses) {
          final total = expenses.fold<double>(0, (sum, e) => sum + e.amount);
          final unpaid = expenses
              .where((e) => e.isUnpaid)
              .fold<double>(0, (sum, e) => sum + e.amount);
          final byCategory = <String, double>{};
          for (final expense in expenses) {
            byCategory.update(
              expense.category,
              (value) => value + expense.amount,
              ifAbsent: () => expense.amount,
            );
          }
          final sorted = [...expenses]..sort((a, b) => b.spentOn.compareTo(a.spentOn));

          return RefreshIndicator(
            onRefresh: () async => _reload(),
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
              children: [
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text('Total logged', style: theme.textTheme.labelSmall),
                                  const SizedBox(height: 4),
                                  MoneyText(
                                    total,
                                    style: theme.textTheme.headlineSmall,
                                  ),
                                ],
                              ),
                            ),
                            if (unpaid > 0)
                              Column(
                                crossAxisAlignment: CrossAxisAlignment.end,
                                children: [
                                  Text('Unpaid', style: theme.textTheme.labelSmall),
                                  const SizedBox(height: 4),
                                  Text(
                                    inr(unpaid, compact: true),
                                    style: theme.textTheme.titleMedium?.copyWith(
                                      color: theme.colorScheme.error,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ],
                              ),
                          ],
                        ),
                        if (byCategory.isNotEmpty) ...[
                          const SizedBox(height: 12),
                          Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            children: [
                              for (final entry in byCategory.entries)
                                StatusChip(
                                  label:
                                      '${titleCase(entry.key)} ${inr(entry.value, compact: true)}',
                                  dense: true,
                                ),
                            ],
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
                if (_category != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Row(
                      children: [
                        StatusChip(label: titleCase(_category!), dense: true),
                        TextButton(
                          onPressed: () => setState(() {
                            _category = null;
                            _future = _load();
                          }),
                          child: const Text('Clear filter'),
                        ),
                      ],
                    ),
                  ),
                const SizedBox(height: 12),
                for (final expense in sorted)
                  Card(
                    margin: const EdgeInsets.only(bottom: 8),
                    child: ListTile(
                      contentPadding: const EdgeInsets.fromLTRB(16, 6, 6, 6),
                      title: Text(expense.label),
                      subtitle: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const SizedBox(height: 2),
                          Text(
                            [
                              titleCase(expense.category),
                              shortDate(expense.spentOn),
                              if (expense.vendor.isNotEmpty) expense.vendor,
                            ].join(' · '),
                          ),
                          const SizedBox(height: 6),
                          Wrap(
                            spacing: 6,
                            runSpacing: 4,
                            children: [
                              if (expense.isRecurring)
                                StatusChip(
                                  label: expense.recurrenceLabel,
                                  dense: true,
                                  icon: Icons.autorenew,
                                ),
                              if (expense.isPaid)
                                const StatusChip(
                                  label: 'Paid',
                                  dense: true,
                                  icon: Icons.check,
                                )
                              else
                                const StatusChip(
                                  label: 'Unpaid',
                                  dense: true,
                                  icon: Icons.schedule,
                                ),
                              if (expense.hasBill)
                                const StatusChip(
                                  label: 'Bill',
                                  dense: true,
                                  icon: Icons.receipt_long,
                                ),
                            ],
                          ),
                        ],
                      ),
                      trailing: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          MoneyText(expense.amount),
                          PopupMenuButton<String>(
                            tooltip: 'Actions',
                            onSelected: (value) => switch (value) {
                              'bill' => _uploadBill(expense),
                              'paid' => _markPaid(expense),
                              'roll' => _rollRecurring(expense),
                              _ => _delete(expense),
                            },
                            itemBuilder: (context) => [
                              if (!expense.hasBill)
                                const PopupMenuItem(
                                  value: 'bill',
                                  child: Text('Attach bill'),
                                ),
                              if (expense.isUnpaid)
                                const PopupMenuItem(
                                  value: 'paid',
                                  child: Text('Mark paid'),
                                ),
                              if (expense.isRecurring)
                                const PopupMenuItem(
                                  value: 'roll',
                                  child: Text('Log next bill'),
                                ),
                              const PopupMenuItem(
                                value: 'delete',
                                child: Text('Delete'),
                              ),
                            ],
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

class _ExpenseSheet extends StatefulWidget {
  const _ExpenseSheet({required this.propertyId});

  final String propertyId;

  @override
  State<_ExpenseSheet> createState() => _ExpenseSheetState();
}

class _ExpenseSheetState extends State<_ExpenseSheet> {
  final _amount = TextEditingController();
  final _description = TextEditingController();
  final _vendor = TextEditingController();
  String _category = 'maintenance';
  String _paymentMethod = 'cash';
  bool _isRecurring = false;
  String _recurrence = 'monthly';
  DateTime _spentOn = DateTime.now();
  bool _busy = false;

  static const categories = [
    'maintenance',
    'salary',
    'groceries',
    'utilities',
    'repairs',
    'supplies',
    'other',
  ];

  static const _methods = ['cash', 'upi', 'bank', 'card', 'other'];
  static const _recurrences = ['weekly', 'monthly', 'yearly'];

  @override
  void dispose() {
    _amount.dispose();
    _description.dispose();
    _vendor.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final amount = double.tryParse(_amount.text.trim()) ?? 0;
    if (amount <= 0) {
      showSnack(context, 'Enter an amount', error: true);
      return;
    }
    setState(() => _busy = true);
    try {
      await ServicesScope.of(context).finance.addExpense(
            propertyId: widget.propertyId,
            amount: amount,
            spentOn: _spentOn,
            category: _category,
            description: _description.text.trim(),
            vendor: _vendor.text.trim(),
            paymentMethod: _paymentMethod,
            isRecurring: _isRecurring,
            recurrence: _isRecurring ? _recurrence : null,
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
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'Add expense',
                style: Theme.of(context).textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
              ),
              const SizedBox(height: 16),
              TextField(
                controller: _amount,
                decoration: const InputDecoration(labelText: 'Amount', prefixText: '₹ '),
                keyboardType: TextInputType.number,
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<String>(
                initialValue: _category,
                decoration: const InputDecoration(labelText: 'Category'),
                items: [
                  for (final category in categories)
                    DropdownMenuItem(value: category, child: Text(titleCase(category))),
                ],
                onChanged: (value) => setState(() => _category = value ?? 'maintenance'),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _description,
                decoration: const InputDecoration(labelText: 'Description'),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _vendor,
                decoration: const InputDecoration(labelText: 'Vendor (optional)'),
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<String>(
                initialValue: _paymentMethod,
                decoration: const InputDecoration(labelText: 'Paid with'),
                items: [
                  for (final method in _methods)
                    DropdownMenuItem(value: method, child: Text(titleCase(method))),
                ],
                onChanged: (value) => setState(() => _paymentMethod = value ?? 'cash'),
              ),
              const SizedBox(height: 4),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Recurring expense'),
                subtitle: const Text('Auto-schedule the next due date'),
                value: _isRecurring,
                onChanged: (value) => setState(() => _isRecurring = value),
              ),
              if (_isRecurring)
                DropdownButtonFormField<String>(
                  initialValue: _recurrence,
                  decoration: const InputDecoration(labelText: 'Repeats'),
                  items: [
                    for (final recurrence in _recurrences)
                      DropdownMenuItem(
                        value: recurrence,
                        child: Text(titleCase(recurrence)),
                      ),
                  ],
                  onChanged: (value) => setState(() => _recurrence = value ?? 'monthly'),
                ),
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Spent on'),
                subtitle: Text(shortDate(_spentOn)),
                trailing: const Icon(Icons.calendar_today_outlined),
                onTap: () async {
                  final picked = await showDatePicker(
                    context: context,
                    initialDate: _spentOn,
                    firstDate: DateTime(2020),
                    lastDate: DateTime.now(),
                  );
                  if (picked != null) setState(() => _spentOn = picked);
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
                    : const Text('Save expense'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
