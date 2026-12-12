import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pgms_core/pgms_core.dart';

import '../../blocs/mutation_status.dart';
import '../../blocs/resident_bloc.dart';
import 'pay_rent_sheet.dart';

/// Rent ledger: outstanding summary, invoices and payment history.
class LedgerScreen extends StatelessWidget {
  const LedgerScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Payments'),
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
            return const LoadingState(label: 'Loading your ledger');
          }
          if (state.status == ResidentStatus.error) {
            return ErrorState(
              message: state.error ?? 'Could not load your ledger',
              onRetry: () =>
                  context.read<ResidentBloc>().add(const ResidentLoadRequested()),
            );
          }
          final snapshot = state.snapshot;
          if (snapshot == null) return const LoadingState();

          final invoices = snapshot.invoices;
          final payments = snapshot.payments;
          final paidToDate = payments.fold<double>(0, (sum, p) => sum + p.amount);

          return RefreshIndicator(
            onRefresh: () async {
              final bloc = context.read<ResidentBloc>();
              bloc.add(const ResidentRefreshRequested());
              await waitForState(
                bloc,
                (next) => next.status != ResidentStatus.loading,
              );
            },
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
              children: [
                _Summary(
                  outstanding: snapshot.outstanding,
                  paidToDate: paidToDate,
                  invoiceCount: invoices.length,
                ),
                const SizedBox(height: 20),
                const _SectionHeader('Invoices'),
                if (invoices.isEmpty)
                  const Padding(
                    padding: EdgeInsets.only(top: 8),
                    child: EmptyState(
                      title: 'No invoices yet',
                      message: 'Your rent invoices will appear here once issued.',
                      icon: Icons.receipt_long_outlined,
                    ),
                  )
                else
                  ...invoices.map(
                    (invoice) => Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: _InvoiceCard(
                        invoice: invoice,
                        onTap: () => _showInvoiceDetail(context, invoice),
                        onPay: () => showPayRentSheet(context, invoice: invoice),
                      ),
                    ),
                  ),
                const SizedBox(height: 20),
                const _SectionHeader('Payment history'),
                if (payments.isEmpty)
                  const Padding(
                    padding: EdgeInsets.only(top: 8),
                    child: EmptyState(
                      title: 'No payments recorded',
                      message: 'Every payment you make will show up here.',
                      icon: Icons.account_balance_wallet_outlined,
                    ),
                  )
                else
                  Card(
                    child: Column(
                      children: [
                        for (var i = 0; i < payments.length; i++) ...[
                          if (i > 0) const Divider(height: 1),
                          _PaymentTile(payment: payments[i]),
                        ],
                      ],
                    ),
                  ),
              ],
            ),
          );
        },
      ),
    );
  }

  Future<void> _showInvoiceDetail(BuildContext context, Invoice invoice) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => _InvoiceDetailSheet(invoice: invoice),
    );
  }
}

class _Summary extends StatelessWidget {
  const _Summary({
    required this.outstanding,
    required this.paidToDate,
    required this.invoiceCount,
  });

  final double outstanding;
  final double paidToDate;
  final int invoiceCount;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final clear = outstanding <= 0;

    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(20),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: clear
              ? const [AppColors.lightSuccess, Color(0xFF194B2B)]
              : const [AppColors.brandTeal, AppColors.brandTealDark],
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            clear ? 'All settled' : 'Outstanding',
            style: theme.textTheme.labelLarge?.copyWith(color: Colors.white70),
          ),
          const SizedBox(height: 6),
          Text(
            inr(outstanding),
            style: theme.textTheme.headlineMedium?.copyWith(
              color: Colors.white,
              fontWeight: FontWeight.w700,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(
                child: _SummaryMetric(
                  label: 'Paid to date',
                  value: inr(paidToDate, compact: true),
                ),
              ),
              Container(width: 1, height: 32, color: Colors.white24),
              Expanded(
                child: _SummaryMetric(
                  label: 'Invoices',
                  value: '$invoiceCount',
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _SummaryMetric extends StatelessWidget {
  const _SummaryMetric({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: theme.textTheme.labelSmall?.copyWith(color: Colors.white70),
        ),
        const SizedBox(height: 2),
        Text(
          value,
          style: theme.textTheme.titleMedium?.copyWith(
            color: Colors.white,
            fontWeight: FontWeight.w700,
          ),
        ),
      ],
    );
  }
}

class _SectionHeader extends StatelessWidget {
  const _SectionHeader(this.title);

  final String title;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Text(
        title,
        style: Theme.of(context).textTheme.titleSmall?.copyWith(
              fontWeight: FontWeight.w700,
            ),
      ),
    );
  }
}

class _InvoiceCard extends StatelessWidget {
  const _InvoiceCard({
    required this.invoice,
    required this.onTap,
    required this.onPay,
  });

  final Invoice invoice;
  final VoidCallback onTap;
  final VoidCallback onPay;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      invoice.periodLabel,
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  StatusChip(
                    label: titleCase(invoice.status),
                    color: StatusChip.colorFor(invoice.status, scheme),
                    dense: true,
                  ),
                ],
              ),
              const SizedBox(height: 4),
              Text(
                'Due ${shortDate(invoice.dueDate)}',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: scheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: _Amount(
                      label: 'Total',
                      value: invoice.total,
                      muted: true,
                    ),
                  ),
                  Expanded(
                    child: _Amount(
                      label: 'Paid',
                      value: invoice.amountPaid,
                      muted: true,
                    ),
                  ),
                  Expanded(
                    child: _Amount(
                      label: 'Balance',
                      value: invoice.balance,
                      highlight: invoice.isPayable,
                    ),
                  ),
                ],
              ),
              if (invoice.isPayable) ...[
                const SizedBox(height: 12),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton.icon(
                    onPressed: onPay,
                    icon: const Icon(Icons.lock_outline_rounded, size: 18),
                    label: Text('Pay ${inr(invoice.balance)}'),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _Amount extends StatelessWidget {
  const _Amount({
    required this.label,
    required this.value,
    this.muted = false,
    this.highlight = false,
  });

  final String label;
  final double value;
  final bool muted;
  final bool highlight;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: theme.textTheme.labelSmall?.copyWith(
            color: scheme.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: 2),
        Text(
          inr(value),
          style: theme.textTheme.bodyMedium?.copyWith(
            fontWeight: FontWeight.w700,
            color: highlight
                ? scheme.error
                : (muted ? scheme.onSurfaceVariant : scheme.onSurface),
            fontFeatures: const [FontFeature.tabularFigures()],
          ),
        ),
      ],
    );
  }
}

class _PaymentTile extends StatelessWidget {
  const _PaymentTile({required this.payment});

  final Payment payment;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return ListTile(
      leading: CircleAvatar(
        backgroundColor: const Color(0xFF15803D).withValues(alpha: 0.12),
        child: const Icon(
          Icons.check_rounded,
          size: 18,
          color: Color(0xFF15803D),
        ),
      ),
      title: Text(
        inr(payment.amount),
        style: theme.textTheme.bodyLarge?.copyWith(fontWeight: FontWeight.w700),
      ),
      subtitle: Text(
        '${titleCase(payment.method)} · ${shortDate(payment.paidAt)}',
        style: theme.textTheme.bodySmall?.copyWith(
          color: scheme.onSurfaceVariant,
        ),
      ),
      trailing: payment.reference.isEmpty
          ? null
          : Text(
              payment.reference,
              style: theme.textTheme.labelSmall?.copyWith(
                color: scheme.onSurfaceVariant,
              ),
            ),
    );
  }
}

class _InvoiceDetailSheet extends StatelessWidget {
  const _InvoiceDetailSheet({required this.invoice});

  final Invoice invoice;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    return SafeArea(
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          20,
          0,
          20,
          20 + MediaQuery.viewInsetsOf(context).bottom,
        ),
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      '${invoice.periodLabel} invoice',
                      style: theme.textTheme.titleLarge?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  StatusChip(
                    label: titleCase(invoice.status),
                    color: StatusChip.colorFor(invoice.status, scheme),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              Text(
                'Issued ${shortDate(invoice.issueDate)} · due ${shortDate(invoice.dueDate)}',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: scheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 20),
              if (invoice.lines.isNotEmpty) ...[
                Text(
                  'Charges',
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 8),
                for (final line in invoice.lines)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            line.description.isEmpty
                                ? titleCase(line.kind)
                                : line.description,
                            style: theme.textTheme.bodyMedium,
                          ),
                        ),
                        Text(
                          inr(line.amount),
                          style: theme.textTheme.bodyMedium?.copyWith(
                            fontFeatures: const [FontFeature.tabularFigures()],
                          ),
                        ),
                      ],
                    ),
                  ),
                const Divider(height: 24),
              ],
              _TotalRow(label: 'Subtotal', value: invoice.subtotal),
              if (invoice.fineTotal > 0)
                _TotalRow(
                  label: 'Fines',
                  value: invoice.fineTotal,
                  color: scheme.error,
                ),
              if (invoice.discountTotal > 0)
                _TotalRow(
                  label: 'Discounts',
                  value: -invoice.discountTotal,
                  color: const Color(0xFF15803D),
                ),
              _TotalRow(label: 'Total', value: invoice.total, bold: true),
              _TotalRow(label: 'Paid', value: invoice.amountPaid),
              _TotalRow(
                label: 'Balance',
                value: invoice.balance,
                bold: true,
                color: invoice.isPayable ? scheme.error : null,
              ),
              if (invoice.notes.isNotEmpty) ...[
                const SizedBox(height: 16),
                Text(
                  'Notes',
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  invoice.notes,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              ],
              if (invoice.isPayable) ...[
                const SizedBox(height: 20),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton.icon(
                    onPressed: () {
                      Navigator.of(context).pop();
                      showPayRentSheet(context, invoice: invoice);
                    },
                    icon: const Icon(Icons.lock_outline_rounded, size: 18),
                    label: Text('Pay ${inr(invoice.balance)}'),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _TotalRow extends StatelessWidget {
  const _TotalRow({
    required this.label,
    required this.value,
    this.bold = false,
    this.color,
  });

  final String label;
  final double value;
  final bool bold;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final style = (bold ? theme.textTheme.titleSmall : theme.textTheme.bodyMedium)
        ?.copyWith(
      fontWeight: bold ? FontWeight.w700 : FontWeight.w500,
      color: color,
      fontFeatures: const [FontFeature.tabularFigures()],
    );
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        children: [
          Expanded(child: Text(label, style: style)),
          Text(inr(value), style: style),
        ],
      ),
    );
  }
}
