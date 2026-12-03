import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pgms_core/pgms_core.dart';

import '../../services.dart';
import '../../widgets/async_view.dart';
import '../../widgets/confirm.dart';

/// Shows a scannable UPI QR for the outstanding balance, plus the raw intent
/// string so the tenant can be sent a link instead of a screenshot.
Future<void> showUpiQrSheet(BuildContext context, Invoice invoice) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (context) => _UpiQrSheet(invoice: invoice),
  );
}

class _UpiQrSheet extends StatefulWidget {
  const _UpiQrSheet({required this.invoice});

  final Invoice invoice;

  @override
  State<_UpiQrSheet> createState() => _UpiQrSheetState();
}

class _UpiQrSheetState extends State<_UpiQrSheet> {
  Future<UpiQr>? _future;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _future ??= ServicesScope.of(context).billing.upiQr(widget.invoice.id);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
        child: AsyncView<UpiQr>(
          future: _future ?? ServicesScope.of(context).billing.upiQr(widget.invoice.id),
          onRetry: () => setState(
            () => _future = ServicesScope.of(context).billing.upiQr(widget.invoice.id),
          ),
          builder: (context, qr) => Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text('Scan to pay', style: theme.textTheme.titleLarge),
              const SizedBox(height: 4),
              Text(
                '${widget.invoice.tenantName ?? 'Tenant'} · ${longMonth(widget.invoice.period)}',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: scheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 20),
              Center(
                child: Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: scheme.outlineVariant),
                  ),
                  child: SizedBox(
                    height: 220,
                    width: 220,
                    child: Image.memory(
                      base64Decode(qr.qrPng.split(',').last),
                      fit: BoxFit.contain,
                      gaplessPlayback: true,
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 20),
              Center(
                child: Column(
                  children: [
                    Text(
                      inr(qr.amount),
                      style: theme.textTheme.headlineSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    Text(
                      'to ${qr.payeeName} · ${qr.payeeVpa}',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 20),
              OutlinedButton.icon(
                onPressed: () async {
                  await Clipboard.setData(ClipboardData(text: qr.upiIntent));
                  if (!context.mounted) return;
                  showSnack(context, 'UPI link copied');
                },
                icon: const Icon(Icons.copy_all_outlined, size: 18),
                label: const Text('Copy UPI link'),
              ),
              const SizedBox(height: 2),
              Text(
                qr.upiIntent,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.center,
                style: theme.textTheme.labelSmall?.copyWith(
                  color: scheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 12),
              Text(
                'Payments still need to be recorded once received — scanning '
                'the code does not settle the invoice.',
                textAlign: TextAlign.center,
                style: theme.textTheme.labelSmall?.copyWith(
                  color: scheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Printable receipt for a recorded payment.
Future<void> showReceiptSheet(BuildContext context, String paymentId) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (context) => _ReceiptSheet(paymentId: paymentId),
  );
}

class _ReceiptSheet extends StatefulWidget {
  const _ReceiptSheet({required this.paymentId});

  final String paymentId;

  @override
  State<_ReceiptSheet> createState() => _ReceiptSheetState();
}

class _ReceiptSheetState extends State<_ReceiptSheet> {
  Future<Receipt>? _future;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _future ??= ServicesScope.of(context).billing.receipt(widget.paymentId);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
        child: AsyncView<Receipt>(
          future: _future ??
              ServicesScope.of(context).billing.receipt(widget.paymentId),
          onRetry: () => setState(
            () => _future =
                ServicesScope.of(context).billing.receipt(widget.paymentId),
          ),
          builder: (context, receipt) => Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text('Payment receipt', style: theme.textTheme.titleLarge),
              const SizedBox(height: 2),
              Text(
                receipt.receiptNumber,
                style: theme.textTheme.labelMedium?.copyWith(
                  color: scheme.onSurfaceVariant,
                  fontFamily: 'monospace',
                ),
              ),
              const SizedBox(height: 20),
              _Row(label: 'Received from', value: receipt.issuedTo),
              _Row(label: 'Property', value: receipt.propertyName),
              _Row(label: 'Period', value: longMonth(receipt.invoicePeriod)),
              _Row(label: 'Method', value: titleCase(receipt.method)),
              _Row(label: 'Paid on', value: shortDate(receipt.paidAt)),
              const Divider(height: 24),
              for (final line in receipt.lines)
                _Row(label: line.description, value: inr(line.amount)),
              const Divider(height: 24),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      'Total received',
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  Text(
                    inr(receipt.amount),
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                      color: const Color(0xFF15803D),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 20),
              OutlinedButton.icon(
                onPressed: () async {
                  await Clipboard.setData(
                    ClipboardData(text: _asText(receipt)),
                  );
                  if (!context.mounted) return;
                  showSnack(context, 'Receipt copied');
                },
                icon: const Icon(Icons.copy_all_outlined, size: 18),
                label: const Text('Copy receipt text'),
              ),
            ],
          ),
        ),
      ),
    );
  }

  static String _asText(Receipt receipt) => [
        'Receipt ${receipt.receiptNumber}',
        'Received from: ${receipt.issuedTo}',
        'Property: ${receipt.propertyName}',
        'Period: ${longMonth(receipt.invoicePeriod)}',
        'Method: ${titleCase(receipt.method)}',
        'Paid on: ${shortDate(receipt.paidAt)}',
        for (final line in receipt.lines)
          '${line.description}: ${inr(line.amount)}',
        'Total received: ${inr(receipt.amount)}',
      ].join('\n');
}

class _Row extends StatelessWidget {
  const _Row({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Text(
              label,
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ),
          const SizedBox(width: 12),
          Text(value, style: theme.textTheme.bodyMedium),
        ],
      ),
    );
  }
}
