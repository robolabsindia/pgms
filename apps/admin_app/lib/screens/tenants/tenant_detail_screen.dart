import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pgms_core/pgms_core.dart';

import '../../blocs/workspace_bloc.dart';
import '../../config.dart';
import '../../services.dart';
import '../../widgets/async_view.dart';
import '../../widgets/confirm.dart';
import 'tenant_form.dart';
import 'tenancy_finance_widgets.dart';
import 'tenant_lifecycle_widgets.dart';

class TenantDetailScreen extends StatefulWidget {
  const TenantDetailScreen({super.key, required this.tenantId});

  final String tenantId;

  @override
  State<TenantDetailScreen> createState() => _TenantDetailScreenState();
}

class _TenantDetailScreenState extends State<TenantDetailScreen> {
  Future<Tenant>? _future;
  bool _uploading = false;
  int _historyKey = 0;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _future ??= _load();
  }

  Future<Tenant> _load() => ServicesScope.of(context).tenants.get(widget.tenantId);

  void _reload() => setState(() {
        _future = _load();
        _historyKey++;
      });

  Future<void> _uploadDocument(String kind) async {
    final picker = ImagePicker();
    final file = await picker.pickImage(source: ImageSource.gallery, imageQuality: 85);
    if (file == null || !mounted) return;
    setState(() => _uploading = true);
    try {
      await ServicesScope.of(context)
          .tenants
          .uploadDocument(widget.tenantId, filePath: file.path, kind: kind);
      if (!mounted) return;
      showSnack(context, '${titleCase(kind)} uploaded');
      _reload();
    } on ApiException catch (error) {
      if (!mounted) return;
      showSnack(context, error.message, error: true);
    } finally {
      if (mounted) setState(() => _uploading = false);
    }
  }

  Future<void> _toggleKyc(Tenant tenant) async {
    try {
      await ServicesScope.of(context)
          .tenants
          .update(tenant.id, {'kyc_verified': !tenant.kycVerified});
      _reload();
    } on ApiException catch (error) {
      if (!mounted) return;
      showSnack(context, error.message, error: true);
    }
  }

  Future<void> _checkIn(Tenant tenant) async {
    final tenancyId = tenant.activeTenancyId;
    if (tenancyId == null) return;
    try {
      await ServicesScope.of(context).tenants.checkIn(tenancyId);
      if (!mounted) return;
      showSnack(context, 'Checked in');
      _reload();
    } on ApiException catch (error) {
      if (!mounted) return;
      showSnack(context, error.message, error: true);
    }
  }

  Future<void> _giveNotice(Tenant tenant) async {
    final tenancyId = tenant.activeTenancyId;
    if (tenancyId == null) return;
    final today = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: today.add(const Duration(days: 30)),
      firstDate: today,
      lastDate: today.add(const Duration(days: 365)),
    );
    if (picked == null || !mounted) return;
    try {
      await ServicesScope.of(context).tenants.giveNotice(
            tenancyId,
            expectedMoveOutDate: picked,
            reason: 'Notice given',
          );
      if (!mounted) return;
      showSnack(context, 'Notice recorded for ${shortDate(picked)}');
      _reload();
    } on ApiException catch (error) {
      if (!mounted) return;
      showSnack(context, error.message, error: true);
    }
  }

  Future<void> _transferBed(Tenant tenant) async {
    final tenancyId = tenant.activeTenancyId;
    final propertyId = context.read<WorkspaceBloc>().state.scopeId;
    if (tenancyId == null || propertyId == null) {
      if (propertyId == null) {
        showSnack(context, 'Pick a single property first', error: true);
      }
      return;
    }
    final moved = await showTransferSheet(
      context,
      tenant: tenant,
      tenancyId: tenancyId,
      propertyId: propertyId,
    );
    if (moved == true) _reload();
  }

  Future<void> _checkOut(Tenant tenant) async {
    final tenancyId = tenant.activeTenancyId;
    if (tenancyId == null) return;
    final confirmed = await confirmAction(
      context,
      title: 'Check out?',
      message: '${tenant.fullName} will be moved out and the bed freed up.',
      confirmLabel: 'Check out',
      destructive: true,
    );
    if (!confirmed || !mounted) return;
    try {
      await ServicesScope.of(context).tenants.checkOut(
            tenancyId,
            endDate: DateTime.now(),
            exitReason: 'Moved out',
          );
      if (!mounted) return;
      showSnack(context, 'Tenant checked out');
      _reload();
    } on ApiException catch (error) {
      if (!mounted) return;
      showSnack(context, error.message, error: true);
    }
  }

  Future<void> _assignBed(Tenant tenant) async {
    final propertyId = context.read<WorkspaceBloc>().state.scopeId;
    if (propertyId == null) {
      showSnack(context, 'Pick a single property first', error: true);
      return;
    }
    final admitted = await showAdmissionSheet(
      context,
      tenant: tenant,
      propertyId: propertyId,
    );
    if (admitted == true) _reload();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Tenant'),
        actions: [
          IconButton(
            tooltip: 'Refresh',
            onPressed: _reload,
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: AsyncView<Tenant>(
        future: _future ?? _load(),
        onRetry: _reload,
        builder: (context, tenant) => ListView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
          children: [
            _Header(tenant: tenant),
            const SizedBox(height: 12),
            SectionCard(
              title: 'Tenancy',
              trailing: tenant.hasActiveTenancy
                  ? TextButton(
                      onPressed: () => _checkOut(tenant),
                      child: const Text('Check out'),
                    )
                  : TextButton(
                      onPressed: () => _assignBed(tenant),
                      child: const Text('Admit'),
                    ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _InfoRow(label: 'Property', value: tenant.propertyName ?? '—'),
                  _InfoRow(label: 'Room', value: tenant.locationLabel),
                  _InfoRow(
                    label: 'Rent',
                    value: tenant.rentAmount == null ? '—' : '${inr(tenant.rentAmount!)}/mo',
                  ),
                  _InfoRow(
                    label: 'Status',
                    value: tenant.hasActiveTenancy ? 'Active' : 'No active tenancy',
                  ),
                  if (tenant.hasActiveTenancy) ...[
                    const SizedBox(height: 10),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        OutlinedButton.icon(
                          onPressed: () => _checkIn(tenant),
                          icon: const Icon(Icons.login, size: 18),
                          label: const Text('Check in'),
                        ),
                        OutlinedButton.icon(
                          onPressed: () => _transferBed(tenant),
                          icon: const Icon(Icons.swap_horiz, size: 18),
                          label: const Text('Transfer'),
                        ),
                        OutlinedButton.icon(
                          onPressed: () => _giveNotice(tenant),
                          icon: const Icon(Icons.event_busy_outlined, size: 18),
                          label: const Text('Notice'),
                        ),
                      ],
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 12),
            TenancyHistoryCard(tenantId: tenant.id, reloadKey: _historyKey),
            const SizedBox(height: 12),
            TenancyFinanceCards(tenantId: tenant.id, reloadKey: _historyKey),
            SectionCard(
              title: 'KYC',
              trailing: TextButton(
                onPressed: () => _toggleKyc(tenant),
                child: Text(tenant.kycVerified ? 'Unverify' : 'Verify'),
              ),
              child: Column(
                children: [
                  _InfoRow(label: 'ID type', value: tenant.idType.isEmpty ? '—' : tenant.idType),
                  _InfoRow(label: 'ID number', value: tenant.idNumber.isEmpty ? '—' : tenant.idNumber),
                  _InfoRow(
                    label: 'Verified',
                    value: tenant.kycVerified ? 'Yes' : 'No',
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: _uploading ? null : () => _uploadDocument('id'),
                          icon: const Icon(Icons.upload_file, size: 18),
                          label: Text(
                            tenant.idDocumentUrl.isEmpty ? 'Upload ID' : 'Replace ID',
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: _uploading ? null : () => _uploadDocument('photo'),
                          icon: const Icon(Icons.photo_camera_outlined, size: 18),
                          label: Text(tenant.photoUrl.isEmpty ? 'Add photo' : 'Replace photo'),
                        ),
                      ),
                    ],
                  ),
                  if (tenant.idDocumentUrl.isNotEmpty) ...[
                    const SizedBox(height: 10),
                    _DocumentPreview(url: tenant.idDocumentUrl, label: 'ID document'),
                  ],
                  if (tenant.photoUrl.isNotEmpty) ...[
                    const SizedBox(height: 10),
                    _DocumentPreview(url: tenant.photoUrl, label: 'Photo'),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 12),
            SectionCard(
              title: 'Contact',
              child: Column(
                children: [
                  _InfoRow(label: 'Email', value: tenant.email),
                  _InfoRow(label: 'Phone', value: tenant.phone.isEmpty ? '—' : tenant.phone),
                  _InfoRow(
                    label: 'Occupation',
                    value: tenant.occupation.isEmpty ? '—' : tenant.occupation,
                  ),
                  _InfoRow(
                    label: 'Address',
                    value: tenant.permanentAddress.isEmpty ? '—' : tenant.permanentAddress,
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            SectionCard(
              title: 'Emergency contact',
              child: tenant.hasEmergencyContact
                  ? Column(
                      children: [
                        _InfoRow(label: 'Name', value: tenant.emergencyName),
                        _InfoRow(label: 'Phone', value: tenant.emergencyPhone),
                        _InfoRow(
                          label: 'Relation',
                          value: tenant.emergencyRelation.isEmpty
                              ? '—'
                              : tenant.emergencyRelation,
                        ),
                      ],
                    )
                  : Text(
                      'No emergency contact on file.',
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
            ),
            const SizedBox(height: 12),
            OutlinedButton.icon(
              onPressed: () async {
                final changed = await showTenantEditSheet(context, tenant: tenant);
                if (changed == true) _reload();
              },
              icon: const Icon(Icons.edit_outlined, size: 18),
              label: const Text('Edit details'),
            ),
          ],
        ),
      ),
    );
  }
}

class _Header extends StatelessWidget {
  const _Header({required this.tenant});

  final Tenant tenant;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Row(
          children: [
            InitialsAvatar(initials: tenant.initials, radius: 28),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    tenant.fullName,
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    tenant.email,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 6,
                    children: [
                      StatusChip(
                        label: switch (tenant.status) {
                          'moved_out' => 'Moved out',
                          'inactive' => 'Inactive',
                          _ => tenant.hasActiveTenancy ? 'Active' : 'Unassigned',
                        },
                        dense: true,
                      ),
                      if (tenant.kycVerified)
                        const StatusChip(label: 'KYC verified', dense: true),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _InfoRow extends StatelessWidget {
  const _InfoRow({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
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
          Expanded(
            child: Text(value, style: theme.textTheme.bodyMedium),
          ),
        ],
      ),
    );
  }
}

class _DocumentPreview extends StatelessWidget {
  const _DocumentPreview({required this.url, required this.label});

  final String url;
  final String label;

  @override
  Widget build(BuildContext context) {
    final absolute = AppConfig.absoluteUrl(url);
    if (absolute == null) return const SizedBox.shrink();
    return ClipRRect(
      borderRadius: BorderRadius.circular(10),
      child: Image.network(
        absolute,
        height: 140,
        width: double.infinity,
        fit: BoxFit.cover,
        errorBuilder: (context, error, stack) => Container(
          height: 60,
          alignment: Alignment.center,
          color: Theme.of(context).colorScheme.surfaceContainerHighest,
          child: Text('$label unavailable'),
        ),
      ),
    );
  }
}
