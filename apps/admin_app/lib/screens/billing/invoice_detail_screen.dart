import 'package:material_ui/material_ui.dart';
import 'package:pgms_core/pgms_core.dart';

import '../../services.dart';
import '../../widgets/async_view.dart';
import '../../widgets/confirm.dart';
import 'invoice_sheets.dart';

/// Full invoice view: line items, payments, record-payment and void actions.
class InvoiceDetailScreen extends StatefulWidget {
  const InvoiceDetailScreen({super.key, required this.invoiceId});

  final String invoiceId;

  @override
  State<InvoiceDetailScreen> createState() => _InvoiceDetailScreenState();
}

class _InvoiceDetailScreenState extends State<InvoiceDetailScreen> {
  Future<Invoice>? _future;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _future ??= _load();
  }

  Future<Invoice> _load() => ServicesScope.of(context).billing.invoice(widget.invoiceId);

  void _reload() {
    setState(() {
      _future = _load();
    });
  }

  Future<void> _recordPayment(Invoice invoice) async {
    final recorded = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (context) => Padding(
        padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
        child: _PaymentSheet(invoice: invoice),
      ),
    );
    if (recorded == true) _reload();
  }

  Future<void> _void(Invoice invoice) async {
    final confirmed = await confirmAction(
      context,
      title: 'Void this invoice?',
      message: 'The invoice will be cancelled and can no longer be paid.',
      confirmLabel: 'Void invoice',
      destructive: true,
    );
    if (!confirmed || !mounted) return;
    try {
      await ServicesScope.of(context).billing.voidInvoice(invoice.id);
      if (!mounted) return;
      showSnack(context, 'Invoice voided');
      _reload();
    } on ApiException catch (error) {
      if (!mounted) return;
      showSnack(context, error.message, error: true);
    }
  }

  Future<void> _remind(Invoice invoice) async {
    try {
      await ServicesScope.of(context).billing.remind(invoice.id);
      if (!mounted) return;
      showSnack(context, 'Reminder sent');
    } on ApiException catch (error) {
      if (!mounted) return;
      showSnack(context, error.message, error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Invoice'),
        actions: [
          IconButton(
            tooltip: 'Refresh',
            onPressed: _reload,
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: AsyncView<Invoice>(
        future: _future ?? _load(),
        onRetry: _reload,
        builder: (context, invoice) {
          final theme = Theme.of(context);
          final scheme = theme.colorScheme;
          return ListView(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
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
                                Text(
                                  invoice.tenantName ?? 'Tenant',
                                  style: theme.textTheme.titleMedium?.copyWith(
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  [
                                    longMonth(invoice.period),
                                    if (invoice.roomNumber != null)
                                      'Room ${invoice.roomNumber}',
                                  ].join(' · '),
                                  style: theme.textTheme.bodySmall?.copyWith(
                                    color: scheme.onSurfaceVariant,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          StatusChip(label: titleCase(invoice.status)),
                        ],
                      ),
                      const SizedBox(height: 16),
                      Row(
                        children: [
                          _Amount(
                            label: 'Total',
                            value: invoice.total,
                            color: scheme.onSurface,
                          ),
                          _Amount(
                            label: 'Paid',
                            value: invoice.amountPaid,
                            color: const Color(0xFF15803D),
                          ),
                          _Amount(
                            label: 'Balance',
                            value: invoice.balance,
                            color: invoice.balance > 0 ? scheme.error : scheme.onSurface,
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      Text(
                        'Issued ${shortDate(invoice.issueDate)} · Due ${shortDate(invoice.dueDate)}',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 12),
              SectionCard(
                title: 'Line items',
                child: Column(
                  children: [
                    for (final line in invoice.lines)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 6),
                        child: Row(
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(line.description, style: theme.textTheme.bodyMedium),
                                  Text(
                                    titleCase(line.kind),
                                    style: theme.textTheme.labelSmall?.copyWith(
                                      color: scheme.onSurfaceVariant,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            MoneyText(line.amount, style: theme.textTheme.bodyMedium),
                          ],
                        ),
                      ),
                    if (invoice.lines.isEmpty)
                      Text('No line items', style: theme.textTheme.bodySmall),
                    const Divider(height: 20),
                    _TotalRow(label: 'Subtotal', amount: invoice.subtotal),
                    if (invoice.fineTotal > 0)
                      _TotalRow(label: 'Fines', amount: invoice.fineTotal),
                    if (invoice.discountTotal > 0)
                      _TotalRow(label: 'Discounts', amount: -invoice.discountTotal),
                    _TotalRow(label: 'Total', amount: invoice.total, bold: true),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              SectionCard(
                title: 'Payments',
                child: invoice.payments.isEmpty
                    ? Text('No payments recorded yet.', style: theme.textTheme.bodySmall)
                    : Column(
                        children: [
                          for (final payment in invoice.payments)
                            Padding(
                              padding: const EdgeInsets.symmetric(vertical: 6),
                              child: Row(
                                children: [
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          titleCase(payment.method),
                                          style: theme.textTheme.bodyMedium,
                                        ),
                                        Text(
                                          [
                                            shortDate(payment.paidAt),
                                            if (payment.reference.isNotEmpty)
                                              payment.reference,
                                          ].join(' · '),
                                          style: theme.textTheme.labelSmall?.copyWith(
                                            color: scheme.onSurfaceVariant,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  MoneyText(payment.amount, style: theme.textTheme.bodyMedium),
                                  IconButton(
                                    tooltip: 'Receipt',
                                    icon: const Icon(Icons.receipt_long_outlined, size: 18),
                                    onPressed: () => showReceiptSheet(context, payment.id),
                                  ),
                                ],
                              ),
                            ),
                        ],
                      ),
              ),
              if (invoice.notes.isNotEmpty) ...[
                const SizedBox(height: 12),
                SectionCard(
                  title: 'Notes',
                  child: Text(invoice.notes, style: theme.textTheme.bodyMedium),
                ),
              ],
              const SizedBox(height: 20),
              if (invoice.isPayable) ...[
                FilledButton.icon(
                  onPressed: () => _recordPayment(invoice),
                  icon: const Icon(Icons.payments_outlined, size: 18),
                  label: Text('Record payment · ${inr(invoice.balance)}'),
                ),
                const SizedBox(height: 8),
                OutlinedButton.icon(
                  onPressed: () => showUpiQrSheet(context, invoice),
                  icon: const Icon(Icons.qr_code_2, size: 18),
                  label: const Text('Scan to pay (UPI)'),
                ),
                const SizedBox(height: 8),
                OutlinedButton.icon(
                  onPressed: () => _remind(invoice),
                  icon: const Icon(Icons.notifications_active_outlined, size: 18),
                  label: const Text('Send payment reminder'),
                ),
              ],
              if (!invoice.isVoid && invoice.amountPaid == 0) ...[
                const SizedBox(height: 8),
                OutlinedButton.icon(
                  onPressed: () => _void(invoice),
                  icon: const Icon(Icons.block, size: 18),
                  label: const Text('Void invoice'),
                ),
              ],
            ],
          );
        },
      ),
    );
  }
}

class _Amount extends StatelessWidget {
  const _Amount({required this.label, required this.value, required this.color});

  final String label;
  final double value;
  final Color color;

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
              inr(value),
              style: theme.textTheme.titleMedium?.copyWith(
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

class _TotalRow extends StatelessWidget {
  const _TotalRow({required this.label, required this.amount, this.bold = false});

  final String label;
  final double amount;
  final bool bold;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final style = bold
        ? theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700)
        : theme.textTheme.bodyMedium;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        children: [
          Expanded(child: Text(label, style: style)),
          MoneyText(amount, style: style),
        ],
      ),
    );
  }
}

class _PaymentSheet extends StatefulWidget {
  const _PaymentSheet({required this.invoice});

  final Invoice invoice;

  @override
  State<_PaymentSheet> createState() => _PaymentSheetState();
}

class _PaymentSheetState extends State<_PaymentSheet> {
  late final TextEditingController _amount;
  final _reference = TextEditingController();
  String _method = 'cash';
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _amount = TextEditingController(text: widget.invoice.balance.toStringAsFixed(0));
  }

  @override
  void dispose() {
    _amount.dispose();
    _reference.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final amount = double.tryParse(_amount.text.trim()) ?? 0;
    if (amount <= 0) {
      showSnack(context, 'Enter an amount greater than zero', error: true);
      return;
    }
    setState(() => _busy = true);
    try {
      await ServicesScope.of(context).billing.recordPayment(
            invoiceId: widget.invoice.id,
            amount: amount,
            method: _method,
            reference: _reference.text.trim(),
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
              'Record payment',
              style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
            ),
            const SizedBox(height: 4),
            Text(
              'Balance ${inr(widget.invoice.balance)}',
              style: Theme.of(context).textTheme.bodySmall,
            ),
            const SizedBox(height: 16),
            TextField(
              controller: _amount,
              decoration: const InputDecoration(labelText: 'Amount', prefixText: '₹ '),
              keyboardType: TextInputType.number,
            ),
            const SizedBox(height: 12),
            DropdownButtonFormField<String>(
              initialValue: _method,
              decoration: const InputDecoration(labelText: 'Method'),
              items: const [
                DropdownMenuItem(value: 'cash', child: Text('Cash')),
                DropdownMenuItem(value: 'upi', child: Text('UPI')),
                DropdownMenuItem(value: 'bank_transfer', child: Text('Bank transfer')),
                DropdownMenuItem(value: 'card', child: Text('Card')),
              ],
              onChanged: (value) => setState(() => _method = value ?? 'cash'),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _reference,
              decoration: const InputDecoration(labelText: 'Reference (optional)'),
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
                  : const Text('Save payment'),
            ),
          ],
        ),
      ),
    );
  }
}
