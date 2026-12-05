import 'package:material_ui/material_ui.dart';
import 'package:pgms_core/pgms_core.dart';

import '../../services.dart';
import '../../widgets/confirm.dart';

/// Loads the tenant's live (or most recent) tenancy and renders the rent
/// agreement and deposit cards for it. Renders nothing when the tenant has
/// never been allocated a bed.
class TenancyFinanceCards extends StatefulWidget {
  const TenancyFinanceCards({
    super.key,
    required this.tenantId,
    this.reloadKey = 0,
  });

  final String tenantId;
  final int reloadKey;

  @override
  State<TenancyFinanceCards> createState() => _TenancyFinanceCardsState();
}

class _TenancyFinanceCardsState extends State<TenancyFinanceCards> {
  Future<Tenancy?>? _future;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _future ??= _load();
  }

  @override
  void didUpdateWidget(covariant TenancyFinanceCards oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.reloadKey != widget.reloadKey ||
        oldWidget.tenantId != widget.tenantId) {
      _future = _load();
    }
  }

  Future<Tenancy?> _load() async {
    final tenancies = await ServicesScope.of(context).tenants.tenantHistory(widget.tenantId);
    return tenancies.where((t) => !t.isClosed).firstOrNull ??
        tenancies.firstOrNull;
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<Tenancy?>(
      future: _future,
      builder: (context, snapshot) {
        final tenancy = snapshot.data;
        if (tenancy == null) return const SizedBox.shrink();
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            TenancyRentCard(
              tenancy: tenancy,
              reloadKey: widget.reloadKey,
            ),
            const SizedBox(height: 12),
            TenancyDepositCard(
              tenancy: tenancy,
              reloadKey: widget.reloadKey,
            ),
            const SizedBox(height: 12),
          ],
        );
      },
    );
  }
}

/// Rent agreement for the live tenancy, with an editor sheet and the resolved
/// rent source shown underneath.
class TenancyRentCard extends StatefulWidget {
  const TenancyRentCard({
    super.key,
    required this.tenancy,
    this.reloadKey = 0,
  });

  final Tenancy tenancy;
  final int reloadKey;

  @override
  State<TenancyRentCard> createState() => _TenancyRentCardState();
}

class _TenancyRentCardState extends State<TenancyRentCard> {
  Future<RentAgreement?>? _future;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _future ??= _load();
  }

  @override
  void didUpdateWidget(covariant TenancyRentCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.reloadKey != widget.reloadKey ||
        oldWidget.tenancy.id != widget.tenancy.id) {
      _future = _load();
    }
  }

  Future<RentAgreement?> _load() =>
      ServicesScope.of(context).billing.rentAgreement(widget.tenancy.id);

  Future<void> _edit(RentAgreement? agreement) async {
    final saved = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (context) => Padding(
        padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
        child: _RentAgreementSheet(
          tenancy: widget.tenancy,
          agreement: agreement,
        ),
      ),
    );
    if (saved == true) {
      setState(() {
        _future = _load();
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return FutureBuilder<RentAgreement?>(
      future: _future,
      builder: (context, snapshot) {
        final agreement = snapshot.data;
        final loading = snapshot.connectionState == ConnectionState.waiting;
        return SectionCard(
          title: 'Rent agreement',
          trailing: TextButton(
            onPressed: loading || widget.tenancy.isClosed
                ? null
                : () => _edit(agreement),
            child: Text(agreement == null ? 'Set up' : 'Edit'),
          ),
          child: loading
              ? const Padding(
                  padding: EdgeInsets.symmetric(vertical: 8),
                  child: Center(
                    child: SizedBox(
                      height: 18,
                      width: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    ),
                  ),
                )
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _Line(
                      label: 'Agreed rent',
                      value: agreement == null
                          ? '${inr(widget.tenancy.rentAmount)}/mo (tenancy default)'
                          : '${inr(agreement.rentAmount)}/mo',
                    ),
                    if (agreement != null) ...[
                      _Line(label: 'Due day', value: 'Day ${agreement.dueDay} of the month'),
                      _Line(
                        label: 'In force',
                        value: agreement.effectiveTo == null
                            ? 'From ${shortDate(agreement.effectiveFrom)}'
                            : '${shortDate(agreement.effectiveFrom)} — ${shortDate(agreement.effectiveTo!)}',
                      ),
                      if (agreement.escalationPercent > 0)
                        _Line(
                          label: 'Escalation',
                          value: '${agreement.escalationPercent.toStringAsFixed(1)}%',
                        ),
                      if (agreement.notes.isNotEmpty)
                        Padding(
                          padding: const EdgeInsets.only(top: 6),
                          child: Text(
                            agreement.notes,
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: scheme.onSurfaceVariant,
                            ),
                          ),
                        ),
                    ] else
                      Padding(
                        padding: const EdgeInsets.only(top: 6),
                        child: Text(
                          widget.tenancy.isClosed
                              ? 'This tenancy is closed.'
                              : 'Invoices use the rent rule for this bed, room or property until an agreement is added.',
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: scheme.onSurfaceVariant,
                          ),
                        ),
                      ),
                  ],
                ),
        );
      },
    );
  }
}

/// Security deposit ledger with collect / deduct / refund actions.
class TenancyDepositCard extends StatefulWidget {
  const TenancyDepositCard({
    super.key,
    required this.tenancy,
    this.reloadKey = 0,
  });

  final Tenancy tenancy;
  final int reloadKey;

  @override
  State<TenancyDepositCard> createState() => _TenancyDepositCardState();
}

class _TenancyDepositCardState extends State<TenancyDepositCard> {
  Future<DepositSummary>? _future;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _future ??= _load();
  }

  @override
  void didUpdateWidget(covariant TenancyDepositCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.reloadKey != widget.reloadKey ||
        oldWidget.tenancy.id != widget.tenancy.id) {
      _future = _load();
    }
  }

  Future<DepositSummary> _load() =>
      ServicesScope.of(context).billing.deposit(widget.tenancy.id);

  Future<void> _collect(DepositSummary summary) async {
    final entry = await showModalBottomSheet<_DepositDraft>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (context) => Padding(
        padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
        child: const _DepositSheet(kind: 'collected'),
      ),
    );
    if (entry == null) return;
    await _submit(
      () => ServicesScope.of(context).billing.addDepositEntry(
            tenancyId: widget.tenancy.id,
            amount: entry.amount,
            kind: 'collected',
            reason: entry.reason,
          ),
      'Deposit recorded',
    );
  }

  Future<void> _deduct(DepositSummary summary) async {
    final entry = await showModalBottomSheet<_DepositDraft>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (context) => Padding(
        padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
        child: _DepositSheet(kind: 'deducted', max: summary.balance),
      ),
    );
    if (entry == null) return;
    await _submit(
      () => ServicesScope.of(context).billing.addDepositEntry(
            tenancyId: widget.tenancy.id,
            amount: entry.amount,
            kind: 'deducted',
            reason: entry.reason,
          ),
      'Deduction recorded',
    );
  }

  Future<void> _refund(DepositSummary summary) async {
    final confirmed = await confirmAction(
      context,
      title: 'Refund ${inr(summary.balance)}?',
      message: 'The full deposit balance will be marked as refunded.',
      confirmLabel: 'Refund deposit',
      destructive: true,
    );
    if (!confirmed) return;
    await _submit(
      () => ServicesScope.of(context).billing.refundDeposit(tenancyId: widget.tenancy.id),
      'Deposit refunded',
    );
  }

  Future<void> _submit(Future<DepositSummary> Function() action, String success) async {
    try {
      await action();
      if (!mounted) return;
      showSnack(context, success);
      setState(() {
        _future = _load();
      });
    } on ApiException catch (error) {
      if (!mounted) return;
      showSnack(context, error.message, error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return FutureBuilder<DepositSummary>(
      future: _future,
      builder: (context, snapshot) {
        final loading = snapshot.connectionState == ConnectionState.waiting;
        final summary = snapshot.data;
        return SectionCard(
          title: 'Security deposit',
          subtitle: summary == null
              ? null
              : 'Balance ${inr(summary.balance)} of ${inr(summary.depositAmount)}',
          child: loading
              ? const Padding(
                  padding: EdgeInsets.symmetric(vertical: 8),
                  child: Center(
                    child: SizedBox(
                      height: 18,
                      width: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    ),
                  ),
                )
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        _Amount(
                          label: 'Collected',
                          value: inr(summary?.collected ?? 0, compact: true),
                          color: scheme.primary,
                        ),
                        _Amount(
                          label: 'Deducted',
                          value: inr(summary?.deducted ?? 0, compact: true),
                          color: scheme.error,
                        ),
                        _Amount(
                          label: 'Refunded',
                          value: inr(summary?.refunded ?? 0, compact: true),
                          color: scheme.onSurfaceVariant,
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    if (summary != null && summary.entries.isNotEmpty) ...[
                      const Divider(height: 16),
                      for (final entry in summary.entries.take(6))
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 3),
                          child: Row(
                            children: [
                              Expanded(
                                child: Text(
                                  [
                                    titleCase(entry.kind),
                                    if (entry.reason.isNotEmpty) entry.reason,
                                  ].join(' · '),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: theme.textTheme.bodySmall,
                                ),
                              ),
                              Text(
                                shortDate(entry.occurredOn),
                                style: theme.textTheme.labelSmall?.copyWith(
                                  color: scheme.onSurfaceVariant,
                                ),
                              ),
                              const SizedBox(width: 8),
                              MoneyText(entry.amount, style: theme.textTheme.bodySmall),
                            ],
                          ),
                        ),
                      if (summary.entries.length > 6)
                        Text(
                          '+${summary.entries.length - 6} earlier entries',
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: scheme.onSurfaceVariant,
                          ),
                        ),
                    ] else
                      Text(
                        'No deposit entries yet.',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                    const SizedBox(height: 10),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        OutlinedButton.icon(
                          onPressed: summary == null ? null : () => _collect(summary),
                          icon: const Icon(Icons.savings_outlined, size: 18),
                          label: const Text('Collect'),
                        ),
                        OutlinedButton.icon(
                          onPressed: summary == null || summary.balance <= 0
                              ? null
                              : () => _deduct(summary),
                          icon: const Icon(Icons.remove_circle_outline, size: 18),
                          label: const Text('Deduct'),
                        ),
                        OutlinedButton.icon(
                          onPressed: summary == null || summary.balance <= 0
                              ? null
                              : () => _refund(summary),
                          icon: const Icon(Icons.undo, size: 18),
                          label: const Text('Refund'),
                        ),
                      ],
                    ),
                  ],
                ),
        );
      },
    );
  }
}

class _Line extends StatelessWidget {
  const _Line({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 110,
            child: Text(
              label,
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ),
          Expanded(child: Text(value, style: theme.textTheme.bodySmall)),
        ],
      ),
    );
  }
}

class _Amount extends StatelessWidget {
  const _Amount({required this.label, required this.value, required this.color});

  final String label;
  final String value;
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

class _DepositDraft {
  const _DepositDraft(this.amount, this.reason);

  final double amount;
  final String reason;
}

class _DepositSheet extends StatefulWidget {
  const _DepositSheet({required this.kind, this.max});

  final String kind;
  final double? max;

  @override
  State<_DepositSheet> createState() => _DepositSheetState();
}

class _DepositSheetState extends State<_DepositSheet> {
  final _amount = TextEditingController();
  final _reason = TextEditingController();
  String? _error;

  @override
  void dispose() {
    _amount.dispose();
    _reason.dispose();
    super.dispose();
  }

  void _submit() {
    final amount = double.tryParse(_amount.text.trim());
    if (amount == null || amount <= 0) {
      setState(() => _error = 'Enter an amount greater than zero');
      return;
    }
    final max = widget.max;
    if (max != null && amount > max) {
      setState(() => _error = 'Amount cannot exceed ${inr(max)}');
      return;
    }
    Navigator.of(context).pop(_DepositDraft(amount, _reason.text.trim()));
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                widget.kind == 'collected' ? 'Record deposit' : 'Deduct from deposit',
                style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 16),
              TextField(
                controller: _amount,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                decoration: const InputDecoration(
                  labelText: 'Amount',
                  prefixText: '₹ ',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _reason,
                textCapitalization: TextCapitalization.sentences,
                decoration: InputDecoration(
                  labelText: 'Reason',
                  hintText: widget.kind == 'collected' ? 'Deposit on move-in' : 'Damage, cleaning…',
                  border: const OutlineInputBorder(),
                ),
              ),
              if (_error != null) ...[
                const SizedBox(height: 10),
                Text(
                  _error!,
                  style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.error),
                ),
              ],
              const SizedBox(height: 16),
              FilledButton(onPressed: _submit, child: const Text('Save')),
            ],
          ),
        ),
      ),
    );
  }
}

class _RentAgreementSheet extends StatefulWidget {
  const _RentAgreementSheet({required this.tenancy, this.agreement});

  final Tenancy tenancy;
  final RentAgreement? agreement;

  @override
  State<_RentAgreementSheet> createState() => _RentAgreementSheetState();
}

class _RentAgreementSheetState extends State<_RentAgreementSheet> {
  late final TextEditingController _rent;
  late final TextEditingController _escalation;
  late final TextEditingController _notes;
  late int _dueDay;
  late DateTime _effectiveFrom;
  DateTime? _effectiveTo;
  bool _busy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    final agreement = widget.agreement;
    _rent = TextEditingController(
      text: (agreement?.rentAmount ?? widget.tenancy.rentAmount).toStringAsFixed(0),
    );
    _escalation = TextEditingController(
      text: (agreement?.escalationPercent ?? 0).toStringAsFixed(0),
    );
    _notes = TextEditingController(text: agreement?.notes ?? '');
    _dueDay = agreement?.dueDay ?? 5;
    _effectiveFrom = agreement?.effectiveFrom ?? widget.tenancy.startDate;
    _effectiveTo = agreement?.effectiveTo;
  }

  @override
  void dispose() {
    _rent.dispose();
    _escalation.dispose();
    _notes.dispose();
    super.dispose();
  }

  Future<void> _pickDate({required bool from}) async {
    final initial = from ? _effectiveFrom : (_effectiveTo ?? _effectiveFrom);
    final picked = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: DateTime(2020),
      lastDate: DateTime.now().add(const Duration(days: 365 * 5)),
    );
    if (picked == null) return;
    setState(() {
      if (from) {
        _effectiveFrom = picked;
      } else {
        _effectiveTo = picked;
      }
    });
  }

  Future<void> _submit() async {
    final rent = double.tryParse(_rent.text.trim());
    if (rent == null || rent <= 0) {
      setState(() => _error = 'Enter a rent amount greater than zero');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await ServicesScope.of(context).billing.saveRentAgreement(
            tenancyId: widget.tenancy.id,
            rentAmount: rent,
            effectiveFrom: _effectiveFrom,
            effectiveTo: _effectiveTo,
            dueDay: _dueDay,
            escalationPercent: double.tryParse(_escalation.text.trim()) ?? 0,
            notes: _notes.text.trim(),
          );
      if (!mounted) return;
      Navigator.of(context).pop(true);
    } on ApiException catch (error) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = error.message;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'Rent agreement',
                style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 4),
              Text(
                widget.tenancy.locationLabel,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 16),
              TextField(
                controller: _rent,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                decoration: const InputDecoration(
                  labelText: 'Monthly rent',
                  prefixText: '₹ ',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<int>(
                initialValue: _dueDay,
                decoration: const InputDecoration(
                  labelText: 'Due day',
                  border: OutlineInputBorder(),
                ),
                items: [
                  for (var day = 1; day <= 28; day++)
                    DropdownMenuItem(value: day, child: Text('Day $day')),
                ],
                onChanged: (value) => setState(() => _dueDay = value ?? _dueDay),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _escalation,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                decoration: const InputDecoration(
                  labelText: 'Annual escalation (%)',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: () => _pickDate(from: true),
                      icon: const Icon(Icons.event_available, size: 18),
                      label: Text('From ${shortDate(_effectiveFrom)}'),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: () => _pickDate(from: false),
                      icon: const Icon(Icons.event_busy, size: 18),
                      label: Text(
                        _effectiveTo == null ? 'No end' : shortDate(_effectiveTo!),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _notes,
                maxLines: 2,
                textCapitalization: TextCapitalization.sentences,
                decoration: const InputDecoration(
                  labelText: 'Notes',
                  border: OutlineInputBorder(),
                ),
              ),
              if (_error != null) ...[
                const SizedBox(height: 10),
                Text(
                  _error!,
                  style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.error),
                ),
              ],
              const SizedBox(height: 16),
              FilledButton(
                onPressed: _busy ? null : _submit,
                child: _busy
                    ? const SizedBox(
                        height: 18,
                        width: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Text('Save agreement'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
