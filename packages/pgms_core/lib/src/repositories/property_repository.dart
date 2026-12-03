import '../api/api_client.dart';
import '../models/models.dart';

class PropertyRepository {
  PropertyRepository(this._client);

  final ApiClient _client;

  // ------------------------------------------------------------ properties

  Future<List<Property>> list({
    String? status,
    String? propertyType,
    String? search,
  }) {
    final query = <String, dynamic>{
      if (status != null && status.isNotEmpty) 'status': status,
      if (propertyType != null && propertyType.isNotEmpty) 'property_type': propertyType,
      if (search != null && search.isNotEmpty) 'search': search,
    };
    return _client.get(
      '/properties',
      query: query.isEmpty ? null : query,
      parse: (data) => asList(data, Property.fromJson),
    );
  }

  Future<Property> create({
    required String name,
    String propertyType = 'co_living',
    String address = '',
    String city = '',
    String state = '',
    String pincode = '',
    String contactName = '',
    String contactPhone = '',
    String contactEmail = '',
    String description = '',
    List<String> amenities = const [],
    int fineGraceDays = 5,
    double lateFeeFlat = 0,
    double lateFeePercent = 0,
    int rentDueDay = 5,
    int noticePeriodDays = 30,
    String defaultOccupancyType = 'shared',
    int defaultMaxOccupants = 2,
  }) =>
      _client.post(
        '/properties',
        body: {
          'name': name,
          'property_type': propertyType,
          'address': address,
          'city': city,
          'state': state,
          'pincode': pincode,
          'contact_name': contactName,
          'contact_phone': contactPhone,
          'contact_email': contactEmail,
          'description': description,
          'amenities': amenities,
          'fine_grace_days': fineGraceDays,
          'late_fee_flat': lateFeeFlat,
          'late_fee_percent': lateFeePercent,
          'rent_due_day': rentDueDay,
          'notice_period_days': noticePeriodDays,
          'default_occupancy_type': defaultOccupancyType,
          'default_max_occupants': defaultMaxOccupants,
        },
        parse: (data) => Property.fromJson(asMap(data)),
      );

  Future<Property> fetch(String id) => _client.get(
        '/properties/$id',
        parse: (data) => Property.fromJson(asMap(data)),
      );

  Future<Property> update(String id, Map<String, dynamic> changes) => _client.patch(
        '/properties/$id',
        body: changes,
        parse: (data) => Property.fromJson(asMap(data)),
      );

  Future<Property> activate(String id) => _client.post(
        '/properties/$id/activate',
        parse: (data) => Property.fromJson(asMap(data)),
      );

  Future<Property> deactivate(String id) => _client.post(
        '/properties/$id/deactivate',
        parse: (data) => Property.fromJson(asMap(data)),
      );

  Future<Property> settings(String id) => _client.get(
        '/properties/$id/settings',
        parse: (data) => Property.fromJson(asMap(data)),
      );

  Future<Property> updateSettings(String id, Map<String, dynamic> changes) => _client.put(
        '/properties/$id/settings',
        body: changes,
        parse: (data) => Property.fromJson(asMap(data)),
      );

  // ------------------------------------------------------------- buildings

  Future<List<Building>> buildings(String propertyId, {bool includeInactive = false}) =>
      _client.get(
        '/properties/$propertyId/buildings',
        query: includeInactive ? {'include_inactive': true} : null,
        parse: (data) => asList(data, Building.fromJson),
      );

  Future<Building> createBuilding(
    String propertyId, {
    required String name,
    required String code,
    int floors = 1,
    String notes = '',
  }) =>
      _client.post(
        '/properties/$propertyId/buildings',
        body: {'name': name, 'code': code, 'floors': floors, 'notes': notes},
        parse: (data) => Building.fromJson(asMap(data)),
      );

  Future<Building> updateBuilding(String buildingId, Map<String, dynamic> changes) =>
      _client.patch(
        '/buildings/$buildingId',
        body: changes,
        parse: (data) => Building.fromJson(asMap(data)),
      );

  Future<Building> deactivateBuilding(String buildingId) => _client.post(
        '/buildings/$buildingId/deactivate',
        parse: (data) => Building.fromJson(asMap(data)),
      );

  Future<Building> reactivateBuilding(String buildingId) => _client.post(
        '/buildings/$buildingId/reactivate',
        parse: (data) => Building.fromJson(asMap(data)),
      );

  Future<void> deleteBuilding(String buildingId) => _client.delete('/buildings/$buildingId');

  // ----------------------------------------------------------------- rooms

  Future<List<Room>> rooms(
    String propertyId, {
    String? buildingId,
    String? status,
    bool? available,
    bool includeInactive = false,
    String? search,
  }) {
    final query = <String, dynamic>{
      if (buildingId != null && buildingId.isNotEmpty) 'building_id': buildingId,
      if (status != null && status.isNotEmpty) 'status': status,
      'available': ?available,
      if (includeInactive) 'include_inactive': true,
      if (search != null && search.isNotEmpty) 'search': search,
    };
    return _client.get(
      '/properties/$propertyId/rooms',
      query: query.isEmpty ? null : query,
      parse: (data) => asList(data, Room.fromJson),
    );
  }

  Future<Room> createRoom(
    String propertyId, {
    required String number,
    String? buildingId,
    String code = '',
    int floor = 0,
    String roomType = 'shared',
    String occupancyType = 'shared',
    int? maxOccupants,
    bool isAc = false,
    double baseRent = 0,
    List<String> bedLabels = const [],
  }) =>
      _client.post(
        '/properties/$propertyId/rooms',
        body: {
          'number': number,
          if (buildingId != null && buildingId.isNotEmpty) 'building_id': buildingId,
          'code': code,
          'floor': floor,
          'room_type': roomType,
          'occupancy_type': occupancyType,
          'max_occupants': ?maxOccupants,
          'is_ac': isAc,
          'base_rent': baseRent,
          'beds': [for (final label in bedLabels) {'label': label}],
        },
        parse: (data) => Room.fromJson(asMap(data)),
      );

  Future<Room> updateRoom(String roomId, Map<String, dynamic> changes) => _client.patch(
        '/rooms/$roomId',
        body: changes,
        parse: (data) => Room.fromJson(asMap(data)),
      );

  Future<Room> deactivateRoom(String roomId) => _client.post(
        '/rooms/$roomId/deactivate',
        parse: (data) => Room.fromJson(asMap(data)),
      );

  Future<Room> reactivateRoom(String roomId) => _client.post(
        '/rooms/$roomId/reactivate',
        parse: (data) => Room.fromJson(asMap(data)),
      );

  Future<void> deleteRoom(String roomId) => _client.delete('/rooms/$roomId');

  // ------------------------------------------------------------------ beds

  Future<Bed> addBed(
    String roomId, {
    required String label,
    String code = '',
    double? rentOverride,
  }) =>
      _client.post(
        '/rooms/$roomId/beds',
        body: {'label': label, 'code': code, 'rent_override': rentOverride},
        parse: (data) => Bed.fromJson(asMap(data)),
      );

  Future<Bed> updateBed(String bedId, Map<String, dynamic> changes) => _client.patch(
        '/beds/$bedId',
        body: changes,
        parse: (data) => Bed.fromJson(asMap(data)),
      );

  Future<Bed> reserveBed(String bedId) => _client.post(
        '/beds/$bedId/reserve',
        parse: (data) => Bed.fromJson(asMap(data)),
      );

  Future<Bed> releaseBed(String bedId) => _client.post(
        '/beds/$bedId/release',
        parse: (data) => Bed.fromJson(asMap(data)),
      );

  Future<Bed> deactivateBed(String bedId) => _client.post(
        '/beds/$bedId/deactivate',
        parse: (data) => Bed.fromJson(asMap(data)),
      );

  Future<Bed> reactivateBed(String bedId) => _client.post(
        '/beds/$bedId/reactivate',
        parse: (data) => Bed.fromJson(asMap(data)),
      );

  Future<void> deleteBed(String bedId) => _client.delete('/beds/$bedId');

  // ---------------------------------------------------------- availability

  Future<PropertyAvailability> availability(String propertyId) => _client.get(
        '/properties/$propertyId/availability',
        parse: (data) => PropertyAvailability.fromJson(asMap(data)),
      );
}
