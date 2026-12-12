import 'package:material_ui/material_ui.dart';
import 'package:pgms_core/pgms_core.dart';

import '../../services.dart';
import '../../widgets/confirm.dart';

/// Three-step onboarding wizard: details → KYC → bed assignment.
/// Returns `true` when a tenant was created.
Future<bool?> showTenantForm(BuildContext context, {String? propertyId}) {
  return Navigator.of(context).push<bool>(
    MaterialPageRoute<bool>(
      fullscreenDialog: true,
      builder: (_) => _TenantOnboardingScreen(propertyId: propertyId),
    ),
  );
}

class _TenantOnboardingScreen extends StatefulWidget {
  const _TenantOnboardingScreen({this.propertyId});

  final String? propertyId;

  @override
  State<_TenantOnboardingScreen> createState() => _TenantOnboardingScreenState();
}

class _TenantOnboardingScreenState extends State<_TenantOnboardingScreen> {
  final _detailsKey = GlobalKey<FormState>();
  final _kycKey = GlobalKey<FormState>();

  final _name = TextEditingController();
  final _email = TextEditingController();
  final _phone = TextEditingController();
  final _password = TextEditingController(text: 'tenant123');
  final _occupation = TextEditingController();
  final _address = TextEditingController();
  final _idType = TextEditingController(text: 'Aadhaar');
  final _idNumber = TextEditingController();
  final _emergencyName = TextEditingController();
  final _emergencyPhone = TextEditingController();
  final _emergencyRelation = TextEditingController();
  final _rent = TextEditingController();
  final _deposit = TextEditingController();

  int _step = 0;
  bool _busy = false;
  bool _roomsLoaded = false;
  Tenant? _created;
  List<Room> _rooms = const [];
  String? _bedId;
  DateTime _startDate = DateTime.now();

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_roomsLoaded) {
      _roomsLoaded = true;
      _loadRooms();
    }
  }

  @override
  void dispose() {
    for (final controller in [
      _name, _email, _phone, _password, _occupation, _address,
      _idType, _idNumber, _emergencyName, _emergencyPhone,
      _emergencyRelation, _rent, _deposit,
    ]) {
      controller.dispose();
    }
    super.dispose();
  }

  Future<void> _loadRooms() async {
    final propertyId = widget.propertyId;
    if (propertyId == null) return;
    try {
      final rooms = await ServicesScope.of(context).properties.rooms(propertyId);
      if (!mounted) return;
      setState(() => _rooms = rooms);
    } on ApiException {
      // Bed assignment is optional; ignore load failures here.
    }
  }

  Future<void> _createTenant() async {
    if (!(_detailsKey.currentState?.validate() ?? false)) return;
    setState(() => _busy = true);
    try {
      final tenant = await ServicesScope.of(context).tenants.create(
            fullName: _name.text.trim(),
            email: _email.text.trim(),
            phone: _phone.text.trim(),
            password: _password.text,
            idType: _idType.text.trim(),
            idNumber: _idNumber.text.trim(),
            permanentAddress: _address.text.trim(),
            occupation: _occupation.text.trim(),
            emergencyName: _emergencyName.text.trim(),
            emergencyPhone: _emergencyPhone.text.trim(),
            emergencyRelation: _emergencyRelation.text.trim(),
          );
      if (!mounted) return;
      setState(() {
        _created = tenant;
        _busy = false;
        _step = 2;
      });
    } on ApiException catch (error) {
      if (!mounted) return;
      setState(() => _busy = false);
      showSnack(context, error.message, error: true);
    }
  }

  Future<void> _assignBed() async {
    final tenant = _created;
    final bedId = _bedId;
    if (tenant == null || bedId == null) {
      Navigator.of(context).pop(true);
      return;
    }
    final rent = double.tryParse(_rent.text.trim()) ?? 0;
    if (rent <= 0) {
      showSnack(context, 'Enter a monthly rent amount', error: true);
      return;
    }
    setState(() => _busy = true);
    try {
      await ServicesScope.of(context).tenants.assign(
            tenantId: tenant.id,
            bedId: bedId,
            rentAmount: rent,
            depositAmount: double.tryParse(_deposit.text.trim()) ?? 0,
            startDate: _startDate,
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
    return Scaffold(
      appBar: AppBar(
        title: Text(switch (_step) {
          0 => 'Tenant details',
          1 => 'KYC & emergency',
          _ => 'Assign a bed',
        }),
        leading: IconButton(
          icon: const Icon(Icons.close),
          onPressed: () => Navigator.of(context).pop(_created != null),
        ),
      ),
      body: Stepper(
        currentStep: _step,
        onStepTapped: (value) {
          if (value <= _step || _created != null) setState(() => _step = value);
        },
        onStepContinue: () {
          if (_step == 0) {
            if (_detailsKey.currentState?.validate() ?? false) {
              setState(() => _step = 1);
            }
          } else if (_step == 1) {
            if (_kycKey.currentState?.validate() ?? false) _createTenant();
          } else {
            _assignBed();
          }
        },
        onStepCancel: () {
          if (_step == 0) {
            Navigator.of(context).pop(_created != null);
          } else {
            setState(() => _step -= 1);
          }
        },
        controlsBuilder: (context, details) {
          final isLast = details.stepIndex == 2;
          return Padding(
            padding: const EdgeInsets.only(top: 16),
            child: Row(
              children: [
                FilledButton(
                  onPressed: _busy ? null : details.onStepContinue,
                  child: _busy
                      ? const SizedBox(
                          height: 16,
                          width: 16,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : Text(isLast ? 'Finish' : 'Continue'),
                ),
                const SizedBox(width: 8),
                TextButton(
                  onPressed: _busy ? null : details.onStepCancel,
                  child: Text(details.stepIndex == 0 ? 'Cancel' : 'Back'),
                ),
              ],
            ),
          );
        },
        steps: [
          Step(
            title: const Text('Details'),
            isActive: _step >= 0,
            state: _step > 0 ? StepState.complete : StepState.indexed,
            content: Form(
              key: _detailsKey,
              child: Column(
                children: [
                  TextFormField(
                    controller: _name,
                    decoration: const InputDecoration(labelText: 'Full name'),
                    textCapitalization: TextCapitalization.words,
                    validator: (value) => (value == null || value.trim().length < 2)
                        ? 'Enter the tenant name'
                        : null,
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: _email,
                    decoration: const InputDecoration(labelText: 'Email'),
                    keyboardType: TextInputType.emailAddress,
                    validator: (value) {
                      final text = value?.trim() ?? '';
                      if (!text.contains('@') || !text.contains('.')) {
                        return 'Enter a valid email';
                      }
                      return null;
                    },
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: _phone,
                    decoration: const InputDecoration(labelText: 'Phone'),
                    keyboardType: TextInputType.phone,
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: _occupation,
                    decoration: const InputDecoration(
                      labelText: 'Occupation',
                      hintText: 'Student, Engineer…',
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: _password,
                    decoration: const InputDecoration(
                      labelText: 'App password',
                      helperText: 'Tenant uses this to sign in to the app',
                    ),
                    validator: (value) => (value == null || value.length < 6)
                        ? 'At least 6 characters'
                        : null,
                  ),
                ],
              ),
            ),
          ),
          Step(
            title: const Text('KYC'),
            isActive: _step >= 1,
            state: _step > 1 ? StepState.complete : StepState.indexed,
            content: Form(
              key: _kycKey,
              child: Column(
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: TextFormField(
                          controller: _idType,
                          decoration: const InputDecoration(labelText: 'ID type'),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: TextFormField(
                          controller: _idNumber,
                          decoration: const InputDecoration(labelText: 'ID number'),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: _address,
                    decoration: const InputDecoration(labelText: 'Permanent address'),
                    maxLines: 2,
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: _emergencyName,
                    decoration: const InputDecoration(labelText: 'Emergency contact'),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: TextFormField(
                          controller: _emergencyPhone,
                          decoration: const InputDecoration(labelText: 'Contact phone'),
                          keyboardType: TextInputType.phone,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: TextFormField(
                          controller: _emergencyRelation,
                          decoration: const InputDecoration(labelText: 'Relation'),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'You can upload the ID scan from the tenant profile after onboarding.',
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ],
              ),
            ),
          ),
          Step(
            title: const Text('Bed'),
            isActive: _step >= 2,
            content: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (widget.propertyId == null)
                  const Text('Select a property first to assign a bed.')
                else if (_rooms.isEmpty)
                  const Text('No rooms in this property yet.')
                else ...[
                  DropdownButtonFormField<String>(
                    initialValue: _bedId,
                    isExpanded: true,
                    decoration: const InputDecoration(labelText: 'Bed'),
                    items: [
                      for (final room in _rooms)
                        for (final bed in room.beds.where((b) => b.isVacant))
                          DropdownMenuItem(
                            value: bed.id,
                            child: Text('Room ${room.number} · Bed ${bed.label}'),
                          ),
                    ],
                    onChanged: (value) {
                      setState(() => _bedId = value);
                      final room = _rooms.firstWhere(
                        (r) => r.beds.any((b) => b.id == value),
                        orElse: () => _rooms.first,
                      );
                      final bed = room.beds.firstWhere(
                        (b) => b.id == value,
                        orElse: () => room.beds.first,
                      );
                      _rent.text = (bed.rentOverride ?? room.baseRent)
                          .toStringAsFixed(0);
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
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Move-in date'),
                    subtitle: Text(shortDate(_startDate)),
                    trailing: const Icon(Icons.calendar_today_outlined),
                    onTap: () async {
                      final picked = await showDatePicker(
                        context: context,
                        initialDate: _startDate,
                        firstDate: DateTime(2020),
                        lastDate: DateTime.now().add(const Duration(days: 365)),
                      );
                      if (picked != null) setState(() => _startDate = picked);
                    },
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Edit an existing tenant's profile fields. Returns `true` when saved.
Future<bool?> showTenantEditSheet(BuildContext context, {required Tenant tenant}) {
  return showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (context) => Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: _TenantEditSheet(tenant: tenant),
    ),
  );
}

class _TenantEditSheet extends StatefulWidget {
  const _TenantEditSheet({required this.tenant});

  final Tenant tenant;

  @override
  State<_TenantEditSheet> createState() => _TenantEditSheetState();
}

class _TenantEditSheetState extends State<_TenantEditSheet> {
  late final TextEditingController _name;
  late final TextEditingController _phone;
  late final TextEditingController _occupation;
  late final TextEditingController _address;
  late final TextEditingController _idType;
  late final TextEditingController _idNumber;
  late final TextEditingController _emergencyName;
  late final TextEditingController _emergencyPhone;
  late final TextEditingController _emergencyRelation;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    final tenant = widget.tenant;
    _name = TextEditingController(text: tenant.fullName);
    _phone = TextEditingController(text: tenant.phone);
    _occupation = TextEditingController(text: tenant.occupation);
    _address = TextEditingController(text: tenant.permanentAddress);
    _idType = TextEditingController(text: tenant.idType);
    _idNumber = TextEditingController(text: tenant.idNumber);
    _emergencyName = TextEditingController(text: tenant.emergencyName);
    _emergencyPhone = TextEditingController(text: tenant.emergencyPhone);
    _emergencyRelation = TextEditingController(text: tenant.emergencyRelation);
  }

  @override
  void dispose() {
    for (final controller in [
      _name, _phone, _occupation, _address, _idType, _idNumber,
      _emergencyName, _emergencyPhone, _emergencyRelation,
    ]) {
      controller.dispose();
    }
    super.dispose();
  }

  Future<void> _save() async {
    setState(() => _busy = true);
    try {
      await ServicesScope.of(context).tenants.update(widget.tenant.id, {
        'full_name': _name.text.trim(),
        'phone': _phone.text.trim(),
        'occupation': _occupation.text.trim(),
        'permanent_address': _address.text.trim(),
        'id_type': _idType.text.trim(),
        'id_number': _idNumber.text.trim(),
        'emergency_name': _emergencyName.text.trim(),
        'emergency_phone': _emergencyPhone.text.trim(),
        'emergency_relation': _emergencyRelation.text.trim(),
      });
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
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Edit ${widget.tenant.fullName}',
              style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
            ),
            const SizedBox(height: 16),
            TextField(
              controller: _name,
              decoration: const InputDecoration(labelText: 'Full name'),
              textCapitalization: TextCapitalization.words,
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _phone,
              decoration: const InputDecoration(labelText: 'Phone'),
              keyboardType: TextInputType.phone,
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _occupation,
              decoration: const InputDecoration(labelText: 'Occupation'),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _address,
              decoration: const InputDecoration(labelText: 'Permanent address'),
              maxLines: 2,
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _idType,
                    decoration: const InputDecoration(labelText: 'ID type'),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: TextField(
                    controller: _idNumber,
                    decoration: const InputDecoration(labelText: 'ID number'),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _emergencyName,
              decoration: const InputDecoration(labelText: 'Emergency contact'),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _emergencyPhone,
                    decoration: const InputDecoration(labelText: 'Contact phone'),
                    keyboardType: TextInputType.phone,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: TextField(
                    controller: _emergencyRelation,
                    decoration: const InputDecoration(labelText: 'Relation'),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            FilledButton(
              onPressed: _busy ? null : _save,
              child: _busy
                  ? const SizedBox(
                      height: 18,
                      width: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Text('Save changes'),
            ),
          ],
        ),
      ),
    );
  }
}
