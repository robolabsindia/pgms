import '../api/api_client.dart';
import '../models/models.dart';

class TenantRepository {
  TenantRepository(this._client);

  final ApiClient _client;

  Future<List<Tenant>> list({String? search, String? propertyId, String? status}) =>
      _client.get(
        '/tenants',
        query: {
          if (search != null && search.isNotEmpty) 'search': search,
          'property_id': ?propertyId,
          'status': ?status,
        },
        parse: (data) => asList(data, Tenant.fromJson),
      );

  Future<Tenant> get(String id) => _client.get(
        '/tenants/$id',
        parse: (data) => Tenant.fromJson(asMap(data)),
      );

  Future<Tenant> create({
    required String fullName,
    required String email,
    String phone = '',
    String password = 'tenant123',
    String idType = '',
    String idNumber = '',
    String permanentAddress = '',
    String occupation = '',
    String emergencyName = '',
    String emergencyPhone = '',
    String emergencyRelation = '',
  }) =>
      _client.post(
        '/tenants',
        body: {
          'full_name': fullName,
          'email': email,
          'phone': phone,
          'password': password,
          'id_type': idType,
          'id_number': idNumber,
          'permanent_address': permanentAddress,
          'occupation': occupation,
          'emergency_name': emergencyName,
          'emergency_phone': emergencyPhone,
          'emergency_relation': emergencyRelation,
        },
        parse: (data) => Tenant.fromJson(asMap(data)),
      );

  Future<Tenant> update(String id, Map<String, dynamic> changes) => _client.patch(
        '/tenants/$id',
        body: changes,
        parse: (data) => Tenant.fromJson(asMap(data)),
      );

  Future<Tenant> uploadDocument(String id, {required String filePath, required String kind}) =>
      _client.upload(
        '/tenants/$id/documents',
        filePath: filePath,
        field: 'file',
        query: {'kind': kind},
        parse: (data) => Tenant.fromJson(asMap(data)),
      );

  Future<List<Tenancy>> tenancies({String? propertyId, String? status}) => _client.get(
        '/tenancies',
        query: {
          'property_id': ?propertyId,
          'status': ?status,
        },
        parse: (data) => asList(data, Tenancy.fromJson),
      );

  Future<Tenancy> assign({
    required String tenantId,
    required String bedId,
    double? rentAmount,
    required DateTime startDate,
    double depositAmount = 0,
    DateTime? expectedMoveOutDate,
    String notes = '',
  }) =>
      _client.post(
        '/tenancies',
        body: {
          'tenant_id': tenantId,
          'bed_id': bedId,
          'rent_amount': ?rentAmount,
          'deposit_amount': depositAmount,
          'start_date': _date(startDate),
          'expected_move_out_date': ?_dateOrNull(expectedMoveOutDate),
          'notes': notes,
        },
        parse: (data) => Tenancy.fromJson(asMap(data)),
      );

  Future<Tenancy> endTenancy(String tenancyId, {required DateTime endDate, String reason = ''}) =>
      _client.post(
        '/tenancies/$tenancyId/end',
        body: {'end_date': _date(endDate), 'reason': reason},
        parse: (data) => Tenancy.fromJson(asMap(data)),
      );

  // ---------------------------------------------------------------- admissions

  Future<List<AvailableBed>> availableBeds(
    String propertyId, {
    bool withReserved = false,
  }) =>
      _client.get(
        '/properties/$propertyId/available-beds',
        query: {'with_reserved': withReserved},
        parse: (data) => asList(data, AvailableBed.fromJson),
      );

  Future<List<Admission>> admissions({String? propertyId, String? status}) => _client.get(
        '/admissions',
        query: {'property_id': ?propertyId, 'status': ?status},
        parse: (data) => asList(data, Admission.fromJson),
      );

  Future<Admission> admission(String id) => _client.get(
        '/admissions/$id',
        parse: (data) => Admission.fromJson(asMap(data)),
      );

  Future<Admission> admit({
    required String tenantId,
    required String bedId,
    required DateTime moveInDate,
    double? rentAmount,
    double depositAmount = 0,
    double depositPaid = 0,
    DateTime? expectedMoveOutDate,
    String notes = '',
  }) =>
      _client.post(
        '/admissions',
        body: {
          'tenant_id': tenantId,
          'bed_id': bedId,
          'move_in_date': _date(moveInDate),
          'rent_amount': ?rentAmount,
          'deposit_amount': depositAmount,
          'deposit_paid': depositPaid,
          'expected_move_out_date': ?_dateOrNull(expectedMoveOutDate),
          'notes': notes,
        },
        parse: (data) => Admission.fromJson(asMap(data)),
      );

  Future<Admission> cancelAdmission(String admissionId) => _client.post(
        '/admissions/$admissionId/cancel',
        body: const {},
        parse: (data) => Admission.fromJson(asMap(data)),
      );

  // ---------------------------------------------------------------- lifecycle

  Future<Tenancy> transfer(
    String tenancyId, {
    required String toBedId,
    required DateTime effectiveDate,
    String reason = '',
    double? rentAmount,
  }) =>
      _client.post(
        '/tenancies/$tenancyId/transfer',
        body: {
          'to_bed_id': toBedId,
          'effective_date': _date(effectiveDate),
          'reason': reason,
          'rent_amount': ?rentAmount,
        },
        parse: (data) => Tenancy.fromJson(asMap(data)),
      );

  Future<List<TenancyTransfer>> transfers(String tenancyId) => _client.get(
        '/tenancies/$tenancyId/transfers',
        parse: (data) => asList(data, TenancyTransfer.fromJson),
      );

  Future<Tenancy> checkIn(String tenancyId) => _client.post(
        '/tenancies/$tenancyId/check-in',
        body: const {},
        parse: (data) => Tenancy.fromJson(asMap(data)),
      );

  Future<Tenancy> giveNotice(
    String tenancyId, {
    required DateTime expectedMoveOutDate,
    DateTime? noticeGivenOn,
    String reason = '',
  }) =>
      _client.post(
        '/tenancies/$tenancyId/notice',
        body: {
          'expected_move_out_date': _date(expectedMoveOutDate),
          'notice_given_on': ?_dateOrNull(noticeGivenOn),
          'reason': reason,
        },
        parse: (data) => Tenancy.fromJson(asMap(data)),
      );

  Future<Tenancy> checkOut(
    String tenancyId, {
    DateTime? endDate,
    String exitReason = '',
    String exitNotes = '',
  }) =>
      _client.post(
        '/tenancies/$tenancyId/check-out',
        body: {
          'end_date': ?_dateOrNull(endDate),
          'exit_reason': exitReason,
          'exit_notes': exitNotes,
        },
        parse: (data) => Tenancy.fromJson(asMap(data)),
      );

  Future<List<TenancyEvent>> tenancyEvents(String tenancyId) => _client.get(
        '/tenancies/$tenancyId/events',
        parse: (data) => asList(data, TenancyEvent.fromJson),
      );

  Future<List<Tenancy>> tenantHistory(String tenantId) => _client.get(
        '/tenants/$tenantId/history',
        parse: (data) => asList(data, Tenancy.fromJson),
      );

  Future<Tenancy?> tenantAllocation(String tenantId) => _client.get(
        '/tenants/$tenantId/allocation',
        parse: (data) => data == null ? null : Tenancy.fromJson(asMap(data)),
      );

  Future<Tenancy?> myTenancy() => _client.get(
        '/me/tenancy',
        parse: (data) => data == null ? null : Tenancy.fromJson(asMap(data)),
      );

  static String? _dateOrNull(DateTime? value) => value == null ? null : _date(value);

  static String _date(DateTime value) =>
      '${value.year.toString().padLeft(4, '0')}-'
      '${value.month.toString().padLeft(2, '0')}-'
      '${value.day.toString().padLeft(2, '0')}';
}
