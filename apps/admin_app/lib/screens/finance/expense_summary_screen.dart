import 'package:material_ui/material_ui.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:pgms_core/pgms_core.dart';

import '../../blocs/workspace_bloc.dart';
import '../../services.dart';
import '../../widgets/async_view.dart';

/// Monthly expense breakdown plus income-versus-expense for the same window.
class ExpenseSummaryScreen extends StatefulWidget {
  const ExpenseSummaryScreen({super.key});

  @override
  State<ExpenseSummaryScreen> createState() => _ExpenseSummaryScreenState();
}

class _ExpenseSummaryScreenState extends State<ExpenseSummaryScreen> {
  Future<_SummaryBundle>? _future;
  String? _scopeId;
  String _period = periodKey(DateTime.now());

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final scopeId = context.watch<WorkspaceBloc>().state.scopeId;
    if (_future == null || scopeId != _scopeId) {
      _scopeId = scopeId;
      _future = _load();
    }
  }

  Future<_SummaryBundle> _load() async {
    final finance = ServicesScope.of(context).finance;
    final month = _monthRange(_period);
    final results = await Future.wait([
      finance.expenseSummary(period: _period, propertyId: _scopeId),
      finance.incomeExpense(
        dateFrom: month.start,
        dateTo: month.end,
        propertyId: _scopeId,
      ),
    ]);
    return _SummaryBundle(
      expenses: results[0] as ExpenseSummary,
      income: results[1] as IncomeExpenseReport,
    );
  }

  void _reload() {
    setState(() {
      _future = _load();
    });
  }

  static ({DateTime start, DateTime end}) _monthRange(String period) {
    final parts = period.split('-');
    final year = int.tryParse(parts.first) ?? DateTime.now().year;
    final month = parts.length > 1 ? int.tryParse(parts[1]) ?? 1 : 1;
    final start = DateTime(year, month);
    final end = DateTime(year, month + 1).subtract(const Duration(days: 1));
    return (start: start, end: end);
  }

  Future<void> _pickPeriod() async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: _monthRange(_period).start,
      firstDate: DateTime(now.year - 3),
      lastDate: DateTime(now.year + 1, 12, 31),
      helpText: 'Pick any day in the month',
    );
    if (picked == null) return;
    setState(() {
      _period = periodKey(DateTime(picked.year, picked.month));
      _future = _load();
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(
        title: const Text('Expense summary'),
        actions: [
          IconButton(
            tooltip: 'Pick month',
            onPressed: _pickPeriod,
            icon: const Icon(Icons.calendar_month_outlined),
          ),
          IconButton(
            tooltip: 'Refresh',
            onPressed: _reload,
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: AsyncView<_SummaryBundle>(
        future: _future ?? _load(),
        onRetry: _reload,
        builder: (context, bundle) {
          final summary = bundle.expenses;
          final income = bundle.income;
          final scheme = theme.colorScheme;
          final net = income.net;

          return RefreshIndicator(
            onRefresh: () async => _reload(),
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
              children: [
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(longMonth(_period), style: theme.textTheme.titleMedium),
                        const SizedBox(height: 12),
                        Row(
                          children: [
                            Expanded(
                              child: _Figure(
                                label: 'Total',
                                value: summary.total,
                                color: scheme.onSurface,
                              ),
                            ),
                            Expanded(
                              child: _Figure(
                                label: 'Paid',
                                value: summary.paid,
                                color: scheme.primary,
                              ),
                            ),
                            Expanded(
                              child: _Figure(
                                label: 'Unpaid',
                                value: summary.unpaid,
                                color: scheme.error,
                              ),
                            ),
                          ],
                        ),
                        if (summary.count > 0) ...[
                          const SizedBox(height: 8),
                          Text(
                            '${summary.count} entries this month',
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: scheme.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                SectionCard(
                  title: 'Income vs expenses',
                  subtitle: net >= 0 ? 'Surplus this month' : 'Shortfall this month',
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      _LedgerRow(
                        label: 'Collected',
                        amount: income.income,
                        color: scheme.primary,
                      ),
                      const SizedBox(height: 6),
                      _LedgerRow(
                        label: 'Spent',
                        amount: income.expense,
                        color: scheme.error,
                      ),
                      const Divider(height: 20),
                      _LedgerRow(
                        label: net >= 0 ? 'Surplus' : 'Shortfall',
                        amount: net.abs(),
                        color: net >= 0 ? scheme.primary : scheme.error,
                        bold: true,
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                SectionCard(
                  title: 'By category',
                  child: summary.rows.isEmpty
                      ? Text(
                          'No expenses this month.',
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: scheme.onSurfaceVariant,
                          ),
                        )
                      : Column(
                          children: [
                            for (final row in summary.rows)
                              Padding(
                                padding: const EdgeInsets.only(bottom: 8),
                                child: Row(
                                  children: [
                                    Expanded(child: Text(titleCase(row.category))),
                                    if (row.count > 1)
                                      Padding(
                                        padding: const EdgeInsets.only(right: 8),
                                        child: Text(
                                          '×${row.count}',
                                          style: theme.textTheme.bodySmall?.copyWith(
                                            color: scheme.onSurfaceVariant,
                                          ),
                                        ),
                                      ),
                                    MoneyText(row.total),
                                  ],
                                ),
                              ),
                          ],
                        ),
                ),
                if (income.buckets.length > 1) ...[
                  const SizedBox(height: 12),
                  SectionCard(
                    title: 'By property',
                    child: Column(
                      children: [
                        for (final bucket in income.buckets)
                          Padding(
                            padding: const EdgeInsets.only(bottom: 8),
                            child: Row(
                              children: [
                                Expanded(child: Text(bucket.label)),
                                Text(
                                  '${inr(bucket.income, compact: true)} / ${inr(bucket.expense, compact: true)}',
                                  style: theme.textTheme.bodySmall?.copyWith(
                                    color: scheme.onSurfaceVariant,
                                  ),
                                ),
                              ],
                            ),
                          ),
                      ],
                    ),
                  ),
                ],
              ],
            ),
          );
        },
      ),
    );
  }
}

class _SummaryBundle {
  const _SummaryBundle({required this.expenses, required this.income});

  final ExpenseSummary expenses;
  final IncomeExpenseReport income;
}

class _Figure extends StatelessWidget {
  const _Figure({required this.label, required this.value, required this.color});

  final String label;
  final double value;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: theme.textTheme.labelSmall?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: 2),
        Text(
          inr(value, compact: true),
          style: theme.textTheme.titleMedium?.copyWith(
            fontWeight: FontWeight.w700,
            color: color,
          ),
        ),
      ],
    );
  }
}

class _LedgerRow extends StatelessWidget {
  const _LedgerRow({
    required this.label,
    required this.amount,
    required this.color,
    this.bold = false,
  });

  final String label;
  final double amount;
  final Color color;
  final bool bold;

  @override
  Widget build(BuildContext context) {
    final style = Theme.of(context).textTheme.bodyMedium;
    return Row(
      children: [
        Expanded(
          child: Text(
            label,
            style: bold ? style?.copyWith(fontWeight: FontWeight.w700) : style,
          ),
        ),
        Text(
          inr(amount),
          style: style?.copyWith(
            fontWeight: bold ? FontWeight.w700 : FontWeight.w500,
            color: color,
          ),
        ),
      ],
    );
  }
}
