import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pgms_core/pgms_core.dart';

import '../../blocs/workspace_bloc.dart';
import '../../services.dart';
import '../../widgets/admin_app_bar.dart';
import '../../widgets/async_view.dart';
import '../../widgets/confirm.dart';
import 'invoice_detail_screen.dart';
import 'invoice_sheets.dart';
import 'rent_rules_screen.dart';

/// Billing console: filter invoices by period/status, generate the month's
/// invoices, and apply late fines.
class InvoicesScreen extends StatefulWidget {
  const InvoicesScreen({super.key});

  @override
  State<InvoicesScreen> createState() => _InvoicesScreenState();
}

class _InvoicesScreenState extends State<InvoicesScreen> {
  Future<List<Invoice>>? _future;
  String? _scopeId;
  String _period = periodKey(DateTime.now());
  String? _status;
  bool _busy = false;

  static const _statuses = <String?>[null, 'issued', 'partial', 'overdue', 'paid', 'void'];

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final scopeId = context.watch<WorkspaceBloc>().state.scopeId;
    if (_future == null || scopeId != _scopeId) {
      _scopeId = scopeId;
      _future = _load();
    }
  }

  Future<List<Invoice>> _load() => ServicesScope.of(context).billing.invoices(
        propertyId: _scopeId,
        period: _period,
        status: _status,
      );

  void _reload() {
    setState(() {
      _future = _load();
    });
  }

  Future<void> _pickPeriod() async {
    final parts = _period.split('-');
    final initial = DateTime(
      int.tryParse(parts.first) ?? DateTime.now().year,
      int.tryParse(parts.length > 1 ? parts[1] : '1') ?? 1,
    );
    final picked = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: DateTime(2020),
      lastDate: DateTime.now().add(const Duration(days: 365)),
      helpText: 'Select billing month',
      initialDatePickerMode: DatePickerMode.year,
    );
    if (picked == null) return;
    setState(() {
      _period = periodKey(picked);
      _future = _load();
    });
  }

  Future<void> _generate() async {
    final propertyId = _scopeId;
    if (propertyId == null) {
      showSnack(context, 'Pick a single property to generate invoices', error: true);
      return;
    }
    setState(() => _busy = true);
    try {
      final result = await ServicesScope.of(context).billing.generate(
            propertyId: propertyId,
            period: _period,
          );
      if (!mounted) return;
      showSnack(
        context,
        '${result.created} invoice(s) created, ${result.skipped} already existed',
      );
      _reload();
    } on ApiException catch (error) {
      if (!mounted) return;
      showSnack(context, error.message, error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _applyFines() async {
    final propertyId = _scopeId;
    if (propertyId == null) {
      showSnack(context, 'Pick a single property to apply fines', error: true);
      return;
    }
    final confirmed = await confirmAction(
      context,
      title: 'Apply late fines?',
      message: 'Overdue invoices past the grace period will be charged a late fee.',
      confirmLabel: 'Apply fines',
    );
    if (!confirmed || !mounted) return;
    setState(() => _busy = true);
    try {
      final applied = await ServicesScope.of(context).billing.applyFines(propertyId);
      if (!mounted) return;
      showSnack(context, applied == 0 ? 'No invoices needed a fine' : '$applied fine(s) applied');
      _reload();
    } on ApiException catch (error) {
      if (!mounted) return;
      showSnack(context, error.message, error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _runReminders() async {
    setState(() => _busy = true);
    try {
      final result = await ServicesScope.of(context).billing.runReminders();
      if (!mounted) return;
      showSnack(
        context,
        result.sent == 0
            ? 'No reminders due right now'
            : '${result.sent} reminder(s) sent',
      );
      _reload();
    } on ApiException catch (error) {
      if (!mounted) return;
      showSnack(context, error.message, error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _openRentRules() async {
    final propertyId = _scopeId;
    if (propertyId == null) {
      showSnack(context, 'Pick a single property to manage rent rules', error: true);
      return;
    }
    await Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (_) => RentRulesScreen(propertyId: propertyId)),
    );
    _reload();
  }

  Future<void> _remind(Invoice invoice) async {
    try {
      await ServicesScope.of(context).billing.remind(invoice.id);
      if (!mounted) return;
      showSnack(context, 'Reminder sent to tenant');
    } on ApiException catch (error) {
      if (!mounted) return;
      // 409 usually means a reminder already went out today.
      showSnack(context, error.message, error: true);
    }
    _reload();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AdminAppBar(
        title: 'Billing',
        actions: [
          PopupMenuButton<String>(
            tooltip: 'Billing actions',
            enabled: !_busy,
            onSelected: (value) {
              if (value == 'generate') _generate();
              if (value == 'fines') _applyFines();
              if (value == 'reminders') _runReminders();
              if (value == 'rules') _openRentRules();
            },
            itemBuilder: (context) => const [
              PopupMenuItem(value: 'generate', child: Text('Generate invoices')),
              PopupMenuItem(value: 'fines', child: Text('Apply late fines')),
              PopupMenuItem(value: 'reminders', child: Text('Run reminders')),
              PopupMenuItem(value: 'rules', child: Text('Rent rules')),
            ],
          ),
        ],
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(96),
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                child: Row(
                  children: [
                    ActionChip(
                      avatar: const Icon(Icons.calendar_month_outlined, size: 16),
                      label: Text(longMonth(_period)),
                      onPressed: _pickPeriod,
                    ),
                    const Spacer(),
                    if (_busy)
                      const SizedBox(
                        height: 16,
                        width: 16,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      ),
                  ],
                ),
              ),
              SizedBox(
                height: 40,
                child: ListView(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  children: [
                    for (final status in _statuses)
                      Padding(
                        padding: const EdgeInsets.only(right: 8),
                        child: FilterChip(
                          label: Text(status == null ? 'All' : titleCase(status)),
                          selected: _status == status,
                          onSelected: (_) => setState(() {
                            _status = status;
                            _future = _load();
                          }),
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 8),
            ],
          ),
        ),
      ),
      body: AsyncView<List<Invoice>>(
        future: _future ?? _load(),
        onRetry: _reload,
        isEmpty: (invoices) => invoices.isEmpty,
        emptyTitle: 'No invoices for ${longMonth(_period)}',
        emptyMessage: _scopeId == null
            ? 'Pick a property from the switcher, then generate invoices.'
            : 'Generate this month\'s invoices to get started.',
        emptyIcon: Icons.receipt_long_outlined,
        emptyActionLabel: _scopeId == null ? null : 'Generate invoices',
        onEmptyAction: _scopeId == null ? null : _generate,
        builder: (context, invoices) {
          final totals = _Totals.from(invoices);
          return RefreshIndicator(
            onRefresh: () async => _reload(),
            child: ListView.separated(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
              itemCount: invoices.length + 1,
              separatorBuilder: (_, _) => const SizedBox(height: 8),
              itemBuilder: (context, index) {
                if (index == 0) return _SummaryBar(totals: totals);
                final invoice = invoices[index - 1];
                return _InvoiceTile(
                  invoice: invoice,
                  onRemind: () => _remind(invoice),
                  onUpi: invoice.isPayable ? () => showUpiQrSheet(context, invoice) : null,
                  onTap: () async {
                    await Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => InvoiceDetailScreen(invoiceId: invoice.id),
                      ),
                    );
                    _reload();
                  },
                );
              },
            ),
          );
        },
      ),
    );
  }
}

class _Totals {
  const _Totals({
    required this.billed,
    required this.collected,
    required this.outstanding,
    required this.count,
  });

  final double billed;
  final double collected;
  final double outstanding;
  final int count;

  factory _Totals.from(List<Invoice> invoices) {
    var billed = 0.0;
    var collected = 0.0;
    var outstanding = 0.0;
    for (final invoice in invoices) {
      if (invoice.isVoid) continue;
      billed += invoice.total;
      collected += invoice.amountPaid;
      outstanding += invoice.balance;
    }
    return _Totals(
      billed: billed,
      collected: collected,
      outstanding: outstanding,
      count: invoices.length,
    );
  }
}

class _SummaryBar extends StatelessWidget {
  const _SummaryBar({required this.totals});

  final _Totals totals;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        child: Row(
          children: [
            _Metric(label: 'Billed', value: inr(totals.billed, compact: true)),
            _Metric(label: 'Collected', value: inr(totals.collected, compact: true)),
            _Metric(
              label: 'Outstanding',
              value: inr(totals.outstanding, compact: true),
              color: theme.colorScheme.error,
            ),
            _Metric(label: 'Invoices', value: '${totals.count}'),
          ],
        ),
      ),
    );
  }
}

class _Metric extends StatelessWidget {
  const _Metric({required this.label, required this.value, this.color});

  final String label;
  final String value;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: theme.textTheme.labelSmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 2),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              value,
              style: theme.textTheme.titleSmall?.copyWith(
                fontWeight: FontWeight.w700,
                color: color,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _InvoiceTile extends StatelessWidget {
  const _InvoiceTile({
    required this.invoice,
    required this.onTap,
    required this.onRemind,
    this.onUpi,
  });

  final Invoice invoice;
  final VoidCallback onTap;
  final VoidCallback onRemind;
  final VoidCallback? onUpi;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            invoice.tenantName ?? 'Tenant',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.titleSmall?.copyWith(
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                        StatusChip(label: titleCase(invoice.status), dense: true),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(
                      [
                        if (invoice.roomNumber != null) 'Room ${invoice.roomNumber}',
                        'Due ${shortDate(invoice.dueDate)}',
                      ].join(' · '),
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        MoneyText(invoice.total, style: theme.textTheme.titleSmall),
                        if (invoice.balance > 0 && !invoice.isVoid) ...[
                          const SizedBox(width: 8),
                          Text(
                            '${inr(invoice.balance, compact: true)} due',
                            style: theme.textTheme.labelSmall?.copyWith(
                              color: scheme.error,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ],
                ),
              ),
              if (invoice.isPayable)
                PopupMenuButton<String>(
                  tooltip: 'Actions',
                  icon: const Icon(Icons.more_vert),
                  onSelected: (value) {
                    if (value == 'remind') onRemind();
                    if (value == 'upi') onUpi?.call();
                    if (value == 'open') onTap();
                  },
                  itemBuilder: (_) => [
                    const PopupMenuItem(value: 'open', child: Text('Open invoice')),
                    const PopupMenuItem(value: 'remind', child: Text('Send reminder')),
                    if (onUpi != null)
                      const PopupMenuItem(value: 'upi', child: Text('UPI QR')),
                  ],
                )
              else
                const Icon(Icons.chevron_right),
            ],
          ),
        ),
      ),
    );
  }
}
