import 'json.dart';

/// Facility / amenity list attached to a property.
const List<String> kAmenityOptions = [
  'wifi',
  'laundry',
  'meals',
  'housekeeping',
  'ac',
  'parking',
  'water_heater',
  'power_backup',
  'cctv',
  'gym',
];

class Property {
  const Property({
    required this.id,
    required this.name,
    this.propertyType = 'co_living',
    this.status = 'active',
    this.address = '',
    this.city = '',
    this.state = '',
    this.pincode = '',
    this.contactName = '',
    this.contactPhone = '',
    this.contactEmail = '',
    this.description = '',
    this.amenities = const [],
    this.rules = const {},
    this.fineGraceDays = 5,
    this.lateFeeFlat = 0,
    this.lateFeePercent = 0,
    this.rentDueDay = 5,
    this.noticePeriodDays = 30,
    this.moveOutPolicy = '',
    this.defaultOccupancyType = 'shared',
    this.defaultMaxOccupants = 2,
  });

  final String id;
  final String name;
  final String propertyType;
  final String status;
  final String address;
  final String city;
  final String state;
  final String pincode;
  final String contactName;
  final String contactPhone;
  final String contactEmail;
  final String description;
  final List<String> amenities;
  final Map<String, dynamic> rules;
  final int fineGraceDays;
  final double lateFeeFlat;
  final double lateFeePercent;
  final int rentDueDay;
  final int noticePeriodDays;
  final String moveOutPolicy;
  final String defaultOccupancyType;
  final int defaultMaxOccupants;

  bool get isActive => status == 'active';

  String get location => [address, city].where((p) => p.isNotEmpty).join(', ');

  String get typeLabel => switch (propertyType) {
        'boys' => 'Boys PG',
        'girls' => 'Girls PG',
        _ => 'Co-living',
      };

  String get fullAddress =>
      [address, city, state, pincode].where((p) => p.isNotEmpty).join(', ');

  factory Property.fromJson(Map<String, dynamic> json) => Property(
        id: asString(json['id']),
        name: asString(json['name']),
        propertyType: asString(json['property_type']).isEmpty
            ? 'co_living'
            : asString(json['property_type']),
        status: asString(json['status']).isEmpty ? 'active' : asString(json['status']),
        address: asString(json['address']),
        city: asString(json['city']),
        state: asString(json['state']),
        pincode: asString(json['pincode']),
        contactName: asString(json['contact_name']),
        contactPhone: asString(json['contact_phone']),
        contactEmail: asString(json['contact_email']),
        description: asString(json['description']),
        amenities: [
          for (final item in (json['amenities'] as List? ?? const [])) item.toString(),
        ],
        rules: asMap(json['rules']),
        fineGraceDays: asInt(json['fine_grace_days']),
        lateFeeFlat: asDouble(json['late_fee_flat']),
        lateFeePercent: asDouble(json['late_fee_percent']),
        rentDueDay: asInt(json['rent_due_day']) == 0 ? 5 : asInt(json['rent_due_day']),
        noticePeriodDays: asInt(json['notice_period_days']),
        moveOutPolicy: asString(json['move_out_policy']),
        defaultOccupancyType: asString(json['default_occupancy_type']).isEmpty
            ? 'shared'
            : asString(json['default_occupancy_type']),
        defaultMaxOccupants:
            asInt(json['default_max_occupants']) == 0 ? 2 : asInt(json['default_max_occupants']),
      );
}

class Building {
  const Building({
    required this.id,
    required this.propertyId,
    required this.name,
    required this.code,
    this.floors = 1,
    this.notes = '',
    this.isActive = true,
    this.roomCount = 0,
    this.beds = const BedAvailability.empty(),
  });

  final String id;
  final String propertyId;
  final String name;
  final String code;
  final int floors;
  final String notes;
  final bool isActive;
  final int roomCount;
  final BedAvailability beds;

  factory Building.fromJson(Map<String, dynamic> json) => Building(
        // `BuildingAvailabilityOut` uses `building_id`; `BuildingOut` uses `id`.
        id: asString(json['id']).isEmpty
            ? asString(json['building_id'])
            : asString(json['id']),
        propertyId: asString(json['property_id']),
        name: asString(json['name']),
        code: asString(json['code']),
        floors: asInt(json['floors']),
        notes: asString(json['notes']),
        isActive: json['is_active'] == null ? true : asBool(json['is_active']),
        roomCount: asInt(json['rooms']),
        beds: json['beds'] == null
            ? const BedAvailability.empty()
            : BedAvailability.fromJson(asMap(json['beds'])),
      );
}

class Bed {
  const Bed({
    required this.id,
    required this.roomId,
    required this.label,
    this.code = '',
    this.rentOverride,
    this.status = 'vacant',
    this.isActive = true,
  });

  final String id;
  final String roomId;
  final String label;
  final String code;
  final double? rentOverride;
  final String status;
  final bool isActive;

  bool get isVacant => status == 'vacant';
  bool get isOccupied => status == 'occupied';
  bool get isReserved => status == 'reserved';
  bool get isUnderMaintenance => status == 'maintenance';
  bool get isAvailable => isActive && isVacant;

  factory Bed.fromJson(Map<String, dynamic> json) => Bed(
        id: asString(json['id']),
        roomId: asString(json['room_id']),
        label: asString(json['label']),
        code: asString(json['code']),
        rentOverride: json['rent_override'] == null ? null : asDouble(json['rent_override']),
        status: asString(json['status']),
        isActive: json['is_active'] == null ? true : asBool(json['is_active']),
      );
}

class Room {
  const Room({
    required this.id,
    required this.propertyId,
    required this.number,
    this.buildingId,
    this.code = '',
    this.floor = 0,
    this.roomType = 'shared',
    this.occupancyType = 'shared',
    this.maxOccupants = 2,
    this.status = 'active',
    this.isAc = false,
    this.baseRent = 0,
    this.isActive = true,
    this.beds = const [],
  });

  final String id;
  final String propertyId;
  final String? buildingId;
  final String code;
  final String number;
  final int floor;
  final String roomType;
  final String occupancyType;
  final int maxOccupants;
  final String status;
  final bool isAc;
  final double baseRent;
  final bool isActive;
  final List<Bed> beds;

  int get totalBeds => beds.length;
  int get occupiedBeds => beds.where((b) => b.isOccupied).length;
  int get vacantBeds => beds.where((b) => b.isAvailable).length;
  int get reservedBeds => beds.where((b) => b.isReserved).length;
  bool get isFull => totalBeds > 0 && occupiedBeds == totalBeds;
  bool get hasVacancy => vacantBeds > 0;
  bool get isSingle => occupancyType == 'single' || roomType == 'single';

  String get occupancyLabel => switch (occupancyType) {
        'single' => 'Single',
        'double' => 'Double',
        'triple' => 'Triple',
        'dormitory' => 'Dormitory',
        _ => 'Shared',
      };

  String get typeLabel {
    final sharing = roomType == 'single' ? 'Single' : 'Shared';
    return isAc ? '$sharing · AC' : '$sharing · Non-AC';
  }

  factory Room.fromJson(Map<String, dynamic> json) => Room(
        id: asString(json['id']),
        propertyId: asString(json['property_id']),
        buildingId: asStringOrNull(json['building_id']),
        code: asString(json['code']),
        number: asString(json['number']),
        floor: asInt(json['floor']),
        roomType: asString(json['room_type']),
        occupancyType: asString(json['occupancy_type']),
        maxOccupants: asInt(json['max_occupants']),
        status: asString(json['status']),
        isAc: asBool(json['is_ac']),
        baseRent: asDouble(json['base_rent']),
        isActive: json['is_active'] == null ? true : asBool(json['is_active']),
        beds: asList(json['beds'], Bed.fromJson),
      );
}

class BedAvailability {
  const BedAvailability({
    this.total = 0,
    this.vacant = 0,
    this.occupied = 0,
    this.reserved = 0,
    this.maintenance = 0,
  });

  const BedAvailability.empty()
      : total = 0,
        vacant = 0,
        occupied = 0,
        reserved = 0,
        maintenance = 0;

  final int total;
  final int vacant;
  final int occupied;
  final int reserved;
  final int maintenance;

  int get unavailable => occupied + reserved + maintenance;

  double get occupancyRate => total == 0 ? 0 : occupied / total;

  factory BedAvailability.fromJson(Map<String, dynamic> json) => BedAvailability(
        total: asInt(json['total']),
        vacant: asInt(json['vacant']),
        occupied: asInt(json['occupied']),
        reserved: asInt(json['reserved']),
        maintenance: asInt(json['maintenance']),
      );
}

class RoomAvailability {
  const RoomAvailability({
    required this.roomId,
    required this.number,
    this.code = '',
    this.buildingId,
    this.beds = const BedAvailability.empty(),
  });

  final String roomId;
  final String number;
  final String code;
  final String? buildingId;
  final BedAvailability beds;

  factory RoomAvailability.fromJson(Map<String, dynamic> json) => RoomAvailability(
        roomId: asString(json['room_id']),
        number: asString(json['number']),
        code: asString(json['code']),
        buildingId: asStringOrNull(json['building_id']),
        beds: BedAvailability.fromJson(asMap(json['beds'])),
      );
}

class PropertyAvailability {
  const PropertyAvailability({
    required this.propertyId,
    this.beds = const BedAvailability.empty(),
    this.rooms = const [],
    this.buildings = const [],
  });

  final String propertyId;
  final BedAvailability beds;
  final List<RoomAvailability> rooms;
  final List<Building> buildings;

  factory PropertyAvailability.fromJson(Map<String, dynamic> json) => PropertyAvailability(
        propertyId: asString(json['property_id']),
        beds: BedAvailability.fromJson(asMap(json['beds'])),
        rooms: asList(json['rooms'], RoomAvailability.fromJson),
        buildings: asList(json['buildings'], Building.fromJson),
      );
}
