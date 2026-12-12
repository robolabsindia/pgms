import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pgms_core/pgms_core.dart';

import '../../blocs/pay_rent_bloc.dart';
import '../../blocs/resident_bloc.dart';

/// Opens the mock payment sheet for [invoice] backed by [PayRentBloc].
Future<void> showPayRentSheet(
  BuildContext context, {
  required Invoice invoice,
}) {
  final billingRepo = context.read<BillingRepository>();
  final residentBloc = context.read<ResidentBloc>();
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (_) => MultiBlocProvider(
      providers: [
        BlocProvider<ResidentBloc>.value(value: residentBloc),
        BlocProvider<PayRentBloc>(create: (_) => PayRentBloc(billingRepo)),
      ],
      child: _PayRentSheet(invoice: invoice),
    ),
  );
}

class _PayRentSheet extends StatefulWidget {
  const _PayRentSheet({required this.invoice});

  final Invoice invoice;

  @override
  State<_PayRentSheet> createState() => _PayRentSheetState();
}

class _PayRentSheetState extends State<_PayRentSheet> {
  late final TextEditingController _amount =
      TextEditingController(text: widget.invoice.balance.toStringAsFixed(0));
  String _method = 'upi';
  String? _validationError;

  static const _methods = {
    'upi': 'UPI',
    'card': 'Card',
    'netbanking': 'Net banking',
  };

  @override
  void dispose() {
    _amount.dispose();
    super.dispose();
  }

  void _pay() {
    final amount = double.tryParse(_amount.text.trim());
    if (amount == null || amount <= 0) {
      setState(() => _validationError = 'Enter a valid amount');
      return;
    }
    if (amount > widget.invoice.balance + 0.01) {
      setState(
        () => _validationError =
            'Amount exceeds the balance of ${inr(widget.invoice.balance)}',
      );
      return;
    }
    setState(() => _validationError = null);
    context.read<PayRentBloc>().add(PayRentSubmitted(
          invoiceId: widget.invoice.id,
          amount: amount,
          method: _method,
        ));
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    return BlocConsumer<PayRentBloc, PayRentState>(
      listenWhen: (previous, current) =>
          previous.status != current.status &&
          current.status == PayRentStatus.success,
      listener: (context, _) {
        context.read<ResidentBloc>().add(const ResidentRefreshRequested());
      },
      builder: (context, state) {
        final busy = state.status == PayRentStatus.submitting;
        final result = state.result;
        final error = _validationError ?? state.error;

        return Padding(
          padding: EdgeInsets.fromLTRB(
            20,
            0,
            20,
            20 + MediaQuery.viewInsetsOf(context).bottom,
          ),
          child: result != null
              ? _Success(result: result)
              : Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Pay rent', style: theme.textTheme.titleLarge),
                    const SizedBox(height: 4),
                    Text(
                      '${widget.invoice.periodLabel} · due ${shortDate(widget.invoice.dueDate)}',
                      style: theme.textTheme.bodySmall
                          ?.copyWith(color: scheme.onSurfaceVariant),
                    ),
                    const SizedBox(height: 20),
                    Row(
                      children: [
                        Expanded(
                          child: _Metric(
                            label: 'Invoice total',
                            value: inr(widget.invoice.total),
                          ),
                        ),
                        Expanded(
                          child: _Metric(
                            label: 'Balance',
                            value: inr(widget.invoice.balance),
                            highlight: true,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 20),
                    TextField(
                      controller: _amount,
                      keyboardType:
                          const TextInputType.numberWithOptions(decimal: true),
                      decoration: const InputDecoration(
                        labelText: 'Amount to pay',
                        prefixText: '₹ ',
                      ),
                    ),
                    const SizedBox(height: 16),
                    Text('Payment method', style: theme.textTheme.labelLarge),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      children: [
                        for (final entry in _methods.entries)
                          ChoiceChip(
                            label: Text(entry.value),
                            selected: _method == entry.key,
                            onSelected: busy
                                ? null
                                : (_) => setState(() => _method = entry.key),
                          ),
                      ],
                    ),
                    if (error != null) ...[
                      const SizedBox(height: 12),
                      Text(
                        error,
                        style:
                            theme.textTheme.bodySmall?.copyWith(color: scheme.error),
                      ),
                    ],
                    const SizedBox(height: 20),
                    FilledButton(
                      onPressed: busy ? null : _pay,
                      style: FilledButton.styleFrom(
                        minimumSize: const Size.fromHeight(48),
                      ),
                      child: busy
                          ? const SizedBox(
                              height: 18,
                              width: 18,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : Text('Pay ${inr(double.tryParse(_amount.text) ?? 0)}'),
                    ),
                    const SizedBox(height: 8),
                    Center(
                      child: Text(
                        'Mock gateway — no real money moves.',
                        style: theme.textTheme.labelSmall
                            ?.copyWith(color: scheme.onSurfaceVariant),
                      ),
                    ),
                  ],
                ),
        );
      },
    );
  }
}

class _Success extends StatelessWidget {
  const _Success({required this.result});

  final CheckoutResult result;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final semantic = AppSemanticColors.of(context);
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        const SizedBox(height: 8),
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: semantic.success.withValues(alpha: 0.12),
            shape: BoxShape.circle,
          ),
          child: Icon(Icons.check_rounded, size: 32, color: semantic.success),
        ),
        const SizedBox(height: 16),
        Text('Payment successful', style: theme.textTheme.titleLarge),
        const SizedBox(height: 6),
        Text(
          '${inr(result.payment.amount)} paid for ${result.invoice.periodLabel}',
          style:
              theme.textTheme.bodyMedium?.copyWith(color: scheme.onSurfaceVariant),
        ),
        const SizedBox(height: 16),
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: scheme.surfaceContainerHighest.withValues(alpha: 0.5),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Column(
            children: [
              _ReceiptRow(label: 'Receipt', value: result.receiptNumber),
              const SizedBox(height: 8),
              _ReceiptRow(label: 'Method', value: titleCase(result.payment.method)),
              const SizedBox(height: 8),
              _ReceiptRow(
                label: 'Invoice status',
                value: titleCase(result.invoice.status),
              ),
            ],
          ),
        ),
        const SizedBox(height: 20),
        FilledButton(
          onPressed: () => Navigator.of(context).pop(),
          style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(48)),
          child: const Text('Done'),
        ),
      ],
    );
  }
}

class _ReceiptRow extends StatelessWidget {
  const _ReceiptRow({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Row(
      children: [
        Text(
          label,
          style: theme.textTheme.bodySmall
              ?.copyWith(color: theme.colorScheme.onSurfaceVariant),
        ),
        const Spacer(),
        Text(
          value,
          style: theme.textTheme.bodySmall?.copyWith(fontWeight: FontWeight.w600),
        ),
      ],
    );
  }
}

class _Metric extends StatelessWidget {
  const _Metric({
    required this.label,
    required this.value,
    this.highlight = false,
  });

  final String label;
  final String value;
  final bool highlight;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: theme.textTheme.labelSmall
              ?.copyWith(color: theme.colorScheme.onSurfaceVariant),
        ),
        const SizedBox(height: 2),
        Text(
          value,
          style: theme.textTheme.titleMedium?.copyWith(
            fontWeight: FontWeight.w700,
            color: highlight ? theme.colorScheme.primary : null,
          ),
        ),
      ],
    );
  }
}
