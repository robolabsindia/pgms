import 'package:material_ui/material_ui.dart';
import 'package:pgms_core/pgms_core.dart';

import '../../services.dart';

/// Timeline + past tenancies for one tenant. Reloads whenever [reloadKey] changes.
class TenancyHistoryCard extends StatefulWidget {
  const TenancyHistoryCard({
    super.key,
    required this.tenantId,
    this.reloadKey = 0,
  });

  final String tenantId;
  final int reloadKey;

  @override
  State<TenancyHistoryCard> createState() => _TenancyHistoryCardState();
}

class _TenancyHistoryCardState extends State<TenancyHistoryCard> {
  Future<(List<Tenancy>, List<TenancyEvent>)>? _future;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _future ??= _load();
  }

  @override
  void didUpdateWidget(covariant TenancyHistoryCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.reloadKey != widget.reloadKey) _future = _load();
  }

  Future<(List<Tenancy>, List<TenancyEvent>)> _load() async {
    final repo = ServicesScope.of(context).tenants;
    final tenancies = await repo.tenantHistory(widget.tenantId);
    final live = tenancies.where((t) => !t.isClosed).firstOrNull;
    final events = live == null
        ? const <TenancyEvent>[]
        : await repo.tenancyEvents(live.id);
    return (tenancies, events);
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<(List<Tenancy>, List<TenancyEvent>)>(
      future: _future,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const SectionCard(
            title: 'History',
            child: Padding(
              padding: EdgeInsets.symmetric(vertical: 12),
              child: Center(
                child: SizedBox(
                  height: 20,
                  width: 20,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
              ),
            ),
          );
        }
        if (snapshot.hasError) {
          return SectionCard(
            title: 'History',
            child: Text(
              snapshot.error is ApiException
                  ? (snapshot.error as ApiException).message
                  : 'Could not load history',
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
          );
        }
        final (tenancies, events) = snapshot.data ?? (const <Tenancy>[], const <TenancyEvent>[]);
        return SectionCard(
          title: 'History',
          subtitle: tenancies.isEmpty
              ? null
              : '${tenancies.length} tenanc${tenancies.length == 1 ? 'y' : 'ies'} on record',
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (events.isNotEmpty) ...[
                Text(
                  'Current timeline',
                  style: Theme.of(context).textTheme.labelLarge,
                ),
                const SizedBox(height: 6),
                for (final event in events) _EventRow(event: event),
                const SizedBox(height: 12),
              ],
              if (tenancies.isEmpty)
                Text(
                  'No tenancy records yet.',
                  style: Theme.of(context).textTheme.bodySmall,
                )
              else
                for (final tenancy in tenancies) _TenancyRow(tenancy: tenancy),
            ],
          ),
        );
      },
    );
  }
}

class _EventRow extends StatelessWidget {
  const _EventRow({required this.event});

  final TenancyEvent event;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(_iconFor(event.kind), size: 16, color: scheme.primary),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(_labelFor(event.kind), style: theme.textTheme.bodyMedium),
                Text(
                  relativeTime(event.occurredAt),
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  static String _labelFor(String kind) => switch (kind) {
        'admitted' => 'Admitted',
        'checked_in' => 'Checked in',
        'transferred' => 'Transferred to another bed',
        'notice_given' => 'Move-out notice given',
        'checked_out' => 'Checked out',
        'rent_changed' => 'Rent revised',
        _ => titleCase(kind.replaceAll('_', ' ')),
      };

  static IconData _iconFor(String kind) => switch (kind) {
        'admitted' => Icons.person_add_alt_1_outlined,
        'checked_in' => Icons.login,
        'transferred' => Icons.swap_horiz,
        'notice_given' => Icons.event_busy_outlined,
        'checked_out' => Icons.logout,
        'rent_changed' => Icons.currency_rupee,
        _ => Icons.circle_outlined,
      };
}

class _TenancyRow extends StatelessWidget {
  const _TenancyRow({required this.tenancy});

  final Tenancy tenancy;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final span = tenancy.endDate == null
        ? '${shortDate(tenancy.startDate)} — present'
        : '${shortDate(tenancy.startDate)} — ${shortDate(tenancy.endDate!)}';
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  tenancy.locationLabel,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
                Text(
                  span,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                ),
                if (tenancy.exitReason.isNotEmpty)
                  Text(
                    tenancy.exitReason,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: scheme.onSurfaceVariant,
                      fontStyle: FontStyle.italic,
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text('${inr(tenancy.rentAmount)}/mo', style: theme.textTheme.bodySmall),
              const SizedBox(height: 2),
              StatusChip(label: titleCase(tenancy.status), dense: true),
            ],
          ),
        ],
      ),
    );
  }
}

/// Move a tenant to another vacant bed in the same property.
Future<bool?> showTransferSheet(
  BuildContext context, {
  required Tenant tenant,
  required String tenancyId,
  required String propertyId,
}) {
  return showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (context) => Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: _TransferSheet(
        tenant: tenant,
        tenancyId: tenancyId,
        propertyId: propertyId,
      ),
    ),
  );
}

class _TransferSheet extends StatefulWidget {
  const _TransferSheet({
    required this.tenant,
    required this.tenancyId,
    required this.propertyId,
  });

  final Tenant tenant;
  final String tenancyId;
  final String propertyId;

  @override
  State<_TransferSheet> createState() => _TransferSheetState();
}

class _TransferSheetState extends State<_TransferSheet> {
  final _rent = TextEditingController();
  final _reason = TextEditingController();
  List<AvailableBed> _beds = const [];
  String? _bedId;
  DateTime _effectiveDate = DateTime.now();
  bool _busy = false;
  bool _loading = true;
  String? _error;

  bool _loaded = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_loaded) {
      _loaded = true;
      _load();
    }
  }

  @override
  void dispose() {
    _rent.dispose();
    _reason.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final beds = await ServicesScope.of(context)
          .tenants
          .availableBeds(widget.propertyId);
      if (!mounted) return;
      setState(() {
        _beds = beds;
        _loading = false;
      });
    } on ApiException catch (error) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = error.message;
      });
    }
  }

  Future<void> _submit() async {
    final bedId = _bedId;
    if (bedId == null) {
      setState(() => _error = 'Pick a target bed');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await ServicesScope.of(context).tenants.transfer(
            widget.tenancyId,
            toBedId: bedId,
            effectiveDate: _effectiveDate,
            reason: _reason.text.trim(),
            rentAmount: double.tryParse(_rent.text.trim()),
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
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Transfer ${widget.tenant.fullName}',
              style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
            ),
            const SizedBox(height: 16),
            if (_loading)
              const Center(
                child: Padding(
                  padding: EdgeInsets.all(16),
                  child: SizedBox(
                    height: 20,
                    width: 20,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  ),
                ),
              )
            else if (_beds.isEmpty)
              const Text('No vacant beds available in this property.')
            else ...[
              DropdownButtonFormField<String>(
                initialValue: _bedId,
                isExpanded: true,
                decoration: const InputDecoration(labelText: 'Target bed'),
                items: [
                  for (final bed in _beds)
                    DropdownMenuItem(
                      value: bed.bedId,
                      child: Text('${bed.locationLabel} · ${inr(bed.rent)}'),
                    ),
                ],
                onChanged: (value) {
                  setState(() => _bedId = value);
                  final bed = _beds.firstWhere((b) => b.bedId == value);
                  _rent.text = bed.rent.toStringAsFixed(0);
                },
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _rent,
                decoration: const InputDecoration(
                  labelText: 'New monthly rent',
                  prefixText: '₹ ',
                  helperText: 'Leave as-is to keep the agreed rent',
                ),
                keyboardType: TextInputType.number,
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _reason,
                decoration: const InputDecoration(labelText: 'Reason (optional)'),
              ),
              const SizedBox(height: 4),
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Effective from'),
                subtitle: Text(shortDate(_effectiveDate)),
                trailing: const Icon(Icons.calendar_today_outlined),
                onTap: () async {
                  final picked = await showDatePicker(
                    context: context,
                    initialDate: _effectiveDate,
                    firstDate: DateTime(2020),
                    lastDate: DateTime.now().add(const Duration(days: 365)),
                  );
                  if (picked != null) setState(() => _effectiveDate = picked);
                },
              ),
            ],
            if (_error != null) ...[
              const SizedBox(height: 8),
              Text(
                _error!,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            ],
            const SizedBox(height: 12),
            FilledButton(
              onPressed: _busy || _beds.isEmpty ? null : _submit,
              child: _busy
                  ? const SizedBox(
                      height: 18,
                      width: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Text('Transfer'),
            ),
          ],
        ),
      ),
    );
  }
}

/// Admit a tenant onto a vacant bed, creating an admission record.
Future<bool?> showAdmissionSheet(
  BuildContext context, {
  required Tenant tenant,
  required String propertyId,
}) {
  return showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (context) => Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: _AdmissionSheet(tenant: tenant, propertyId: propertyId),
    ),
  );
}

class _AdmissionSheet extends StatefulWidget {
  const _AdmissionSheet({required this.tenant, required this.propertyId});

  final Tenant tenant;
  final String propertyId;

  @override
  State<_AdmissionSheet> createState() => _AdmissionSheetState();
}

class _AdmissionSheetState extends State<_AdmissionSheet> {
  final _rent = TextEditingController();
  final _deposit = TextEditingController();
  final _depositPaid = TextEditingController();
  final _notes = TextEditingController();
  List<AvailableBed> _beds = const [];
  String? _bedId;
  DateTime _moveInDate = DateTime.now();
  bool _busy = false;
  bool _loading = true;
  String? _error;

  bool _loaded = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_loaded) {
      _loaded = true;
      _load();
    }
  }

  @override
  void dispose() {
    _rent.dispose();
    _deposit.dispose();
    _depositPaid.dispose();
    _notes.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final beds = await ServicesScope.of(context).tenants.availableBeds(widget.propertyId);
      if (!mounted) return;
      setState(() {
        _beds = beds;
        _loading = false;
      });
    } on ApiException catch (error) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = error.message;
      });
    }
  }

  Future<void> _submit() async {
    final bedId = _bedId;
    if (bedId == null) {
      setState(() => _error = 'Pick a bed');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await ServicesScope.of(context).tenants.admit(
            tenantId: widget.tenant.id,
            bedId: bedId,
            moveInDate: _moveInDate,
            rentAmount: double.tryParse(_rent.text.trim()),
            depositAmount: double.tryParse(_deposit.text.trim()) ?? 0,
            depositPaid: double.tryParse(_depositPaid.text.trim()) ?? 0,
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
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'Admit ${widget.tenant.fullName}',
                style: Theme.of(context).textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
              ),
              const SizedBox(height: 16),
              if (_loading)
                const Center(
                  child: Padding(
                    padding: EdgeInsets.all(16),
                    child: SizedBox(
                      height: 20,
                      width: 20,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    ),
                  ),
                )
              else if (_beds.isEmpty)
                const Text('No vacant beds in this property.')
              else ...[
                DropdownButtonFormField<String>(
                  initialValue: _bedId,
                  isExpanded: true,
                  decoration: const InputDecoration(labelText: 'Bed'),
                  items: [
                    for (final bed in _beds)
                      DropdownMenuItem(
                        value: bed.bedId,
                        child: Text('${bed.locationLabel} · ${inr(bed.rent)}'),
                      ),
                  ],
                  onChanged: (value) {
                    setState(() => _bedId = value);
                    final bed = _beds.firstWhere((b) => b.bedId == value);
                    _rent.text = bed.rent.toStringAsFixed(0);
                  },
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: TextFormField(
                        controller: _rent,
                        decoration: const InputDecoration(
                          labelText: 'Monthly rent',
                          prefixText: '₹ ',
                        ),
                        keyboardType: TextInputType.number,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: TextFormField(
                        controller: _deposit,
                        decoration: const InputDecoration(
                          labelText: 'Deposit',
                          prefixText: '₹ ',
                        ),
                        keyboardType: TextInputType.number,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _depositPaid,
                  decoration: const InputDecoration(
                    labelText: 'Deposit collected',
                    prefixText: '₹ ',
                    helperText: 'Amount actually received now',
                  ),
                  keyboardType: TextInputType.number,
                ),
                const SizedBox(height: 4),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Move-in date'),
                  subtitle: Text(shortDate(_moveInDate)),
                  trailing: const Icon(Icons.calendar_today_outlined),
                  onTap: () async {
                    final picked = await showDatePicker(
                      context: context,
                      initialDate: _moveInDate,
                      firstDate: DateTime(2020),
                      lastDate: DateTime.now().add(const Duration(days: 365)),
                    );
                    if (picked != null) setState(() => _moveInDate = picked);
                  },
                ),
                const SizedBox(height: 8),
                TextFormField(
                  controller: _notes,
                  decoration: const InputDecoration(labelText: 'Notes (optional)'),
                  maxLines: 2,
                ),
              ],
              if (_error != null) ...[
                const SizedBox(height: 8),
                Text(
                  _error!,
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
              ],
              const SizedBox(height: 12),
              FilledButton(
                onPressed: _busy || _beds.isEmpty ? null : _submit,
                child: _busy
                    ? const SizedBox(
                        height: 18,
                        width: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Text('Admit tenant'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
