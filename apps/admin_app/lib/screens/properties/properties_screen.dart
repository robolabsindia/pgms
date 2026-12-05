import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pgms_core/pgms_core.dart';

import '../../blocs/workspace_bloc.dart';
import '../../services.dart';
import '../../widgets/async_view.dart';
import '../../widgets/confirm.dart';
import '../billing/rent_rules_screen.dart';
import 'buildings_screen.dart';
import 'rooms_screen.dart';

/// Property portfolio: filter, configure, deactivate and drill into each
/// property's buildings and rooms.
class PropertiesScreen extends StatefulWidget {
  const PropertiesScreen({super.key});

  @override
  State<PropertiesScreen> createState() => _PropertiesScreenState();
}

class _PropertiesScreenState extends State<PropertiesScreen> {
  Future<List<Property>>? _future;
  final TextEditingController _search = TextEditingController();
  String? _type;
  bool _showInactive = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _future ??= _load();
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Future<List<Property>> _load() => ServicesScope.of(context).properties.list(
        propertyType: _type,
        status: _showInactive ? null : 'active',
        search: _search.text.trim(),
      );

  void _reload() {
    setState(() {
      _future = _load();
    });
  }

  void _refreshWorkspace() =>
      context.read<WorkspaceBloc>().add(const WorkspaceLoadRequested());

  Future<void> _openEditor([Property? property]) async {
    final saved = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (context) => Padding(
        padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
        child: _PropertySheet(property: property),
      ),
    );
    if (saved == true && mounted) {
      _reload();
      _refreshWorkspace();
    }
  }

  Future<void> _toggleStatus(Property property) async {
    final deactivating = property.isActive;
    final confirmed = await confirmAction(
      context,
      title: deactivating ? 'Deactivate ${property.name}?' : 'Reactivate ${property.name}?',
      message: deactivating
          ? 'Rooms, beds and tenants stay intact, but the property is hidden from '
              'active lists and new admissions until you reactivate it.'
          : 'The property becomes selectable again for rooms and admissions.',
      confirmLabel: deactivating ? 'Deactivate' : 'Reactivate',
      destructive: deactivating,
    );
    if (!confirmed || !mounted) return;
    final repo = ServicesScope.of(context).properties;
    try {
      if (deactivating) {
        await repo.deactivate(property.id);
      } else {
        await repo.activate(property.id);
      }
      if (!mounted) return;
      showSnack(context, '${property.name} ${deactivating ? 'deactivated' : 'reactivated'}');
      _reload();
      _refreshWorkspace();
    } on ApiException catch (error) {
      if (!mounted) return;
      showSnack(context, error.message, error: true);
    }
  }

  void _openRooms(Property property) {
    context.read<WorkspaceBloc>().add(WorkspaceSelected(property.id));
    Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (_) => const RoomsScreen()),
    );
  }

  void _openBuildings(Property property) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (_) => BuildingsScreen(property: property)),
    );
  }

  void _openRentRules(Property property) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => RentRulesScreen(
          propertyId: property.id,
          propertyName: property.name,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Properties'),
        actions: [
          IconButton(
            tooltip: 'Refresh',
            onPressed: _reload,
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _openEditor(),
        icon: const Icon(Icons.add_business_outlined),
        label: const Text('Add property'),
      ),
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _FilterBar(
            search: _search,
            type: _type,
            showInactive: _showInactive,
            onSearchChanged: (_) => _reload(),
            onTypeChanged: (value) => setState(() {
              _type = value;
              _reload();
            }),
            onShowInactiveChanged: (value) => setState(() {
              _showInactive = value;
              _reload();
            }),
          ),
          Expanded(
            child: AsyncView<List<Property>>(
              future: _future ?? _load(),
              onRetry: _reload,
              isEmpty: (properties) => properties.isEmpty,
              emptyTitle: 'No properties found',
              emptyMessage: _type == null && !_showInactive
                  ? 'Add your first property to start tracking buildings, rooms and rent.'
                  : 'Nothing matches these filters. Try clearing the search or '
                      'enabling inactive properties.',
              emptyIcon: Icons.apartment_outlined,
              emptyActionLabel: 'Add property',
              onEmptyAction: () => _openEditor(),
              builder: (context, properties) => RefreshIndicator(
                onRefresh: () async => _reload(),
                child: ListView.separated(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
                  itemCount: properties.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 8),
                  itemBuilder: (context, index) => _PropertyCard(
                    property: properties[index],
                    onTap: () => _openRooms(properties[index]),
                    onEdit: () => _openEditor(properties[index]),
                    onBuildings: () => _openBuildings(properties[index]),
                    onRentRules: () => _openRentRules(properties[index]),
                    onToggleStatus: () => _toggleStatus(properties[index]),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _FilterBar extends StatelessWidget {
  const _FilterBar({
    required this.search,
    required this.type,
    required this.showInactive,
    required this.onSearchChanged,
    required this.onTypeChanged,
    required this.onShowInactiveChanged,
  });

  final TextEditingController search;
  final String? type;
  final bool showInactive;
  final ValueChanged<String> onSearchChanged;
  final ValueChanged<String?> onTypeChanged;
  final ValueChanged<bool> onShowInactiveChanged;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          TextField(
            controller: search,
            onChanged: onSearchChanged,
            textInputAction: TextInputAction.search,
            decoration: InputDecoration(
              hintText: 'Search by name, city or code',
              prefixIcon: const Icon(Icons.search, size: 20),
              isDense: true,
              suffixIcon: search.text.isEmpty
                  ? null
                  : IconButton(
                      tooltip: 'Clear search',
                      icon: const Icon(Icons.close, size: 18),
                      onPressed: () {
                        search.clear();
                        onSearchChanged('');
                      },
                    ),
            ),
          ),
          const SizedBox(height: 8),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                ChoiceChip(
                  label: const Text('All types'),
                  selected: type == null,
                  onSelected: (_) => onTypeChanged(null),
                ),
                for (final option in const {
                  'boys': 'Boys',
                  'girls': 'Girls',
                  'co_living': 'Co-living',
                }.entries)
                  Padding(
                    padding: const EdgeInsets.only(left: 8),
                    child: ChoiceChip(
                      label: Text(option.value),
                      selected: type == option.key,
                      onSelected: (_) => onTypeChanged(option.key),
                    ),
                  ),
                const SizedBox(width: 8),
                FilterChip(
                  label: const Text('Include inactive'),
                  selected: showInactive,
                  onSelected: onShowInactiveChanged,
                ),
              ],
            ),
          ),
          const SizedBox(height: 4),
          Text(
            'Tap a property to open its bed map.',
            style: theme.textTheme.labelSmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }
}

class _PropertyCard extends StatelessWidget {
  const _PropertyCard({
    required this.property,
    required this.onTap,
    required this.onEdit,
    required this.onBuildings,
    required this.onRentRules,
    required this.onToggleStatus,
  });

  final Property property;
  final VoidCallback onTap;
  final VoidCallback onEdit;
  final VoidCallback onBuildings;
  final VoidCallback onRentRules;
  final VoidCallback onToggleStatus;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final inactive = !property.isActive;
    return Opacity(
      opacity: inactive ? 0.65 : 1,
      child: Card(
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 8, 14),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                CircleAvatar(
                  backgroundColor: inactive ? scheme.surfaceContainerHighest : scheme.primaryContainer,
                  child: Icon(
                    Icons.apartment,
                    color: inactive ? scheme.onSurfaceVariant : scheme.onPrimaryContainer,
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        property.name,
                        style: theme.textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Wrap(
                        spacing: 6,
                        runSpacing: 4,
                        children: [
                          StatusChip(label: property.typeLabel, color: scheme.primary, dense: true),
                          if (inactive)
                            StatusChip(label: 'Inactive', color: scheme.outline, dense: true),
                        ],
                      ),
                      if (property.location.isNotEmpty)
                        Padding(
                          padding: const EdgeInsets.only(top: 6),
                          child: Text(
                            property.location,
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: scheme.onSurfaceVariant,
                            ),
                          ),
                        ),
                      Padding(
                        padding: const EdgeInsets.only(top: 6),
                        child: Text(
                          'Rent due day ${property.rentDueDay} · '
                          'Notice ${property.noticePeriodDays}d · '
                          'Grace ${property.fineGraceDays}d'
                          '${property.amenities.isEmpty ? '' : ' · ${property.amenities.length} amenities'}',
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: scheme.onSurfaceVariant,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                PopupMenuButton<String>(
                  tooltip: 'Actions',
                  onSelected: (value) => switch (value) {
                    'edit' => onEdit(),
                    'buildings' => onBuildings(),
                    'rules' => onRentRules(),
                    'status' => onToggleStatus(),
                    _ => null,
                  },
                  itemBuilder: (context) => [
                    const PopupMenuItem(value: 'edit', child: Text('Edit property')),
                    const PopupMenuItem(value: 'buildings', child: Text('Manage buildings')),
                    const PopupMenuItem(value: 'rules', child: Text('Rent rules')),
                    PopupMenuItem(
                      value: 'status',
                      child: Text(property.isActive ? 'Deactivate' : 'Reactivate'),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _PropertySheet extends StatefulWidget {
  const _PropertySheet({this.property});

  final Property? property;

  @override
  State<_PropertySheet> createState() => _PropertySheetState();
}

class _PropertySheetState extends State<_PropertySheet> {
  late final TextEditingController _name;
  late final TextEditingController _address;
  late final TextEditingController _city;
  late final TextEditingController _state;
  late final TextEditingController _pincode;
  late final TextEditingController _contactName;
  late final TextEditingController _contactPhone;
  late final TextEditingController _contactEmail;
  late final TextEditingController _description;
  late final TextEditingController _grace;
  late final TextEditingController _flat;
  late final TextEditingController _percent;
  late final TextEditingController _dueDay;
  late final TextEditingController _notice;
  late final TextEditingController _maxOccupants;
  late String _propertyType;
  late String _occupancyType;
  late Set<String> _amenities;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    final property = widget.property;
    _name = TextEditingController(text: property?.name ?? '');
    _address = TextEditingController(text: property?.address ?? '');
    _city = TextEditingController(text: property?.city ?? '');
    _state = TextEditingController(text: property?.state ?? '');
    _pincode = TextEditingController(text: property?.pincode ?? '');
    _contactName = TextEditingController(text: property?.contactName ?? '');
    _contactPhone = TextEditingController(text: property?.contactPhone ?? '');
    _contactEmail = TextEditingController(text: property?.contactEmail ?? '');
    _description = TextEditingController(text: property?.description ?? '');
    _grace = TextEditingController(text: '${property?.fineGraceDays ?? 5}');
    _flat = TextEditingController(
      text: property == null ? '' : property.lateFeeFlat.toStringAsFixed(0),
    );
    _percent = TextEditingController(
      text: property == null ? '' : property.lateFeePercent.toStringAsFixed(1),
    );
    _dueDay = TextEditingController(text: '${property?.rentDueDay ?? 5}');
    _notice = TextEditingController(text: '${property?.noticePeriodDays ?? 30}');
    _maxOccupants = TextEditingController(text: '${property?.defaultMaxOccupants ?? 2}');
    _propertyType = property?.propertyType ?? 'co_living';
    _occupancyType = property?.defaultOccupancyType ?? 'shared';
    _amenities = {...?property?.amenities};
  }

  @override
  void dispose() {
    for (final controller in [
      _name,
      _address,
      _city,
      _state,
      _pincode,
      _contactName,
      _contactPhone,
      _contactEmail,
      _description,
      _grace,
      _flat,
      _percent,
      _dueDay,
      _notice,
      _maxOccupants,
    ]) {
      controller.dispose();
    }
    super.dispose();
  }

  Future<void> _submit() async {
    if (_name.text.trim().isEmpty) {
      showSnack(context, 'Enter a property name', error: true);
      return;
    }
    setState(() => _busy = true);
    final repo = ServicesScope.of(context).properties;
    final body = <String, dynamic>{
      'name': _name.text.trim(),
      'property_type': _propertyType,
      'address': _address.text.trim(),
      'city': _city.text.trim(),
      'state': _state.text.trim(),
      'pincode': _pincode.text.trim(),
      'contact_name': _contactName.text.trim(),
      'contact_phone': _contactPhone.text.trim(),
      'contact_email': _contactEmail.text.trim(),
      'description': _description.text.trim(),
      'amenities': _amenities.toList()..sort(),
      'fine_grace_days': int.tryParse(_grace.text.trim()) ?? 5,
      'late_fee_flat': double.tryParse(_flat.text.trim()) ?? 0,
      'late_fee_percent': double.tryParse(_percent.text.trim()) ?? 0,
      'rent_due_day': (int.tryParse(_dueDay.text.trim()) ?? 5).clamp(1, 28),
      'notice_period_days': int.tryParse(_notice.text.trim()) ?? 30,
      'default_occupancy_type': _occupancyType,
      'default_max_occupants': (int.tryParse(_maxOccupants.text.trim()) ?? 2).clamp(1, 20),
    };
    try {
      if (widget.property == null) {
        await repo.create(
          name: body['name'] as String,
          propertyType: _propertyType,
          address: body['address'] as String,
          city: body['city'] as String,
          state: body['state'] as String,
          pincode: body['pincode'] as String,
          contactName: body['contact_name'] as String,
          contactPhone: body['contact_phone'] as String,
          contactEmail: body['contact_email'] as String,
          description: body['description'] as String,
          amenities: body['amenities'] as List<String>,
          fineGraceDays: body['fine_grace_days'] as int,
          lateFeeFlat: body['late_fee_flat'] as double,
          lateFeePercent: body['late_fee_percent'] as double,
          rentDueDay: body['rent_due_day'] as int,
          noticePeriodDays: body['notice_period_days'] as int,
          defaultOccupancyType: _occupancyType,
          defaultMaxOccupants: body['default_max_occupants'] as int,
        );
      } else {
        await repo.update(widget.property!.id, body);
      }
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
    final theme = Theme.of(context);
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              widget.property == null ? 'Add property' : 'Edit property',
              style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 16),
            TextField(
              controller: _name,
              decoration: const InputDecoration(labelText: 'Property name'),
              textCapitalization: TextCapitalization.words,
            ),
            const SizedBox(height: 12),
            DropdownButtonFormField<String>(
              initialValue: _propertyType,
              decoration: const InputDecoration(labelText: 'Property type'),
              items: const [
                DropdownMenuItem(value: 'boys', child: Text('Boys PG')),
                DropdownMenuItem(value: 'girls', child: Text('Girls PG')),
                DropdownMenuItem(value: 'co_living', child: Text('Co-living')),
              ],
              onChanged: (value) => setState(() => _propertyType = value ?? 'co_living'),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _address,
              decoration: const InputDecoration(labelText: 'Address'),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _city,
                    decoration: const InputDecoration(labelText: 'City'),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: TextField(
                    controller: _state,
                    decoration: const InputDecoration(labelText: 'State'),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _pincode,
              decoration: const InputDecoration(labelText: 'PIN code'),
              keyboardType: TextInputType.number,
            ),
            const SizedBox(height: 20),
            Text('Contact', style: theme.textTheme.labelLarge),
            const SizedBox(height: 8),
            TextField(
              controller: _contactName,
              decoration: const InputDecoration(labelText: 'Contact person'),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _contactPhone,
                    decoration: const InputDecoration(labelText: 'Phone'),
                    keyboardType: TextInputType.phone,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: TextField(
                    controller: _contactEmail,
                    decoration: const InputDecoration(labelText: 'Email'),
                    keyboardType: TextInputType.emailAddress,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 20),
            Text('Amenities', style: theme.textTheme.labelLarge),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final amenity in kAmenityOptions)
                  FilterChip(
                    label: Text(_amenityLabel(amenity)),
                    selected: _amenities.contains(amenity),
                    onSelected: (selected) => setState(() {
                      if (selected) {
                        _amenities.add(amenity);
                      } else {
                        _amenities.remove(amenity);
                      }
                    }),
                  ),
              ],
            ),
            const SizedBox(height: 20),
            Text('Rent and payment', style: theme.textTheme.labelLarge),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _dueDay,
                    decoration: const InputDecoration(labelText: 'Rent due day'),
                    keyboardType: TextInputType.number,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: TextField(
                    controller: _notice,
                    decoration: const InputDecoration(labelText: 'Notice days'),
                    keyboardType: TextInputType.number,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _grace,
                    decoration: const InputDecoration(labelText: 'Grace days'),
                    keyboardType: TextInputType.number,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: TextField(
                    controller: _flat,
                    decoration: const InputDecoration(labelText: 'Late flat', prefixText: '₹ '),
                    keyboardType: TextInputType.number,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: TextField(
                    controller: _percent,
                    decoration: const InputDecoration(labelText: 'Late %', suffixText: '%'),
                    keyboardType: TextInputType.number,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 20),
            Text('New room defaults', style: theme.textTheme.labelLarge),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: DropdownButtonFormField<String>(
                    initialValue: _occupancyType,
                    decoration: const InputDecoration(labelText: 'Occupancy'),
                    items: const [
                      DropdownMenuItem(value: 'single', child: Text('Single')),
                      DropdownMenuItem(value: 'double', child: Text('Double')),
                      DropdownMenuItem(value: 'triple', child: Text('Triple')),
                      DropdownMenuItem(value: 'shared', child: Text('Shared')),
                      DropdownMenuItem(value: 'dormitory', child: Text('Dormitory')),
                    ],
                    onChanged: (value) => setState(() => _occupancyType = value ?? 'shared'),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: TextField(
                    controller: _maxOccupants,
                    decoration: const InputDecoration(labelText: 'Max occupants'),
                    keyboardType: TextInputType.number,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 20),
            TextField(
              controller: _description,
              decoration: const InputDecoration(labelText: 'Description / notes'),
              maxLines: 3,
            ),
            const SizedBox(height: 20),
            FilledButton(
              onPressed: _busy ? null : _submit,
              child: _busy
                  ? const SizedBox(
                      height: 18,
                      width: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : Text(widget.property == null ? 'Create' : 'Save changes'),
            ),
          ],
        ),
      ),
    );
  }
}

String _amenityLabel(String value) => switch (value) {
      'wifi' => 'Wi-Fi',
      'laundry' => 'Laundry',
      'meals' => 'Meals',
      'housekeeping' => 'Housekeeping',
      'ac' => 'AC',
      'parking' => 'Parking',
      'water_heater' => 'Water heater',
      'power_backup' => 'Power backup',
      'cctv' => 'CCTV',
      'gym' => 'Gym',
      _ => value,
    };
