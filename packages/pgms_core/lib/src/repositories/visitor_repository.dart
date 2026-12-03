import '../api/api_client.dart';
import '../models/models.dart';

class VisitorRepository {
  VisitorRepository(this._client);

  final ApiClient _client;

  Future<List<Visitor>> visitors({
    String? propertyId,
    String? status,
    String? search,
    String? on,
  }) =>
      _client.get(
        '/visitors',
        query: {
          'property_id': ?propertyId,
          'status': ?status,
          'search': ?search,
          'on': ?on,
        },
        parse: (data) => asList(data, Visitor.fromJson),
      );

  Future<Visitor> visitor(String id) => _client.get(
        '/visitors/$id',
        parse: (data) => Visitor.fromJson(asMap(data)),
      );

  Future<VisitorStats> stats({String? propertyId}) => _client.get(
        '/visitors/stats',
        query: {'property_id': ?propertyId},
        parse: (data) => VisitorStats.fromJson(asMap(data)),
      );

  /// Registers a pass that is not yet admitted (`status = expected`).
  Future<Visitor> register({
    required String propertyId,
    required String fullName,
    String? tenantId,
    String phone = '',
    String relation = '',
    String purpose = '',
    String idType = '',
    String idNumber = '',
    String vehicleNo = '',
    String notes = '',
    DateTime? expectedAt,
  }) =>
      _client.post(
        '/visitors',
        body: _payload(
          propertyId: propertyId,
          fullName: fullName,
          tenantId: tenantId,
          phone: phone,
          relation: relation,
          purpose: purpose,
          idType: idType,
          idNumber: idNumber,
          vehicleNo: vehicleNo,
          notes: notes,
          expectedAt: expectedAt,
        ),
        parse: (data) => Visitor.fromJson(asMap(data)),
      );

  /// Registers and immediately admits the visitor in one call.
  Future<Visitor> checkIn({
    required String propertyId,
    required String fullName,
    String? tenantId,
    String phone = '',
    String relation = '',
    String purpose = '',
    String idType = '',
    String idNumber = '',
    String vehicleNo = '',
    String notes = '',
  }) =>
      _client.post(
        '/visitors/check-in',
        body: _payload(
          propertyId: propertyId,
          fullName: fullName,
          tenantId: tenantId,
          phone: phone,
          relation: relation,
          purpose: purpose,
          idType: idType,
          idNumber: idNumber,
          vehicleNo: vehicleNo,
          notes: notes,
        ),
        parse: (data) => Visitor.fromJson(asMap(data)),
      );

  /// Admits a pass that was previously registered as `expected`.
  Future<Visitor> admit(String id) => _client.post(
        '/visitors/$id/check-in',
        parse: (data) => Visitor.fromJson(asMap(data)),
      );

  Future<Visitor> checkOut(String id, {String note = ''}) => _client.post(
        '/visitors/$id/check-out',
        body: {'note': note},
        parse: (data) => Visitor.fromJson(asMap(data)),
      );

  Future<Visitor> deny(String id, {String note = ''}) => _client.post(
        '/visitors/$id/deny',
        body: {'note': note},
        parse: (data) => Visitor.fromJson(asMap(data)),
      );

  Future<Visitor> cancel(String id) => _client.post(
        '/visitors/$id/cancel',
        parse: (data) => Visitor.fromJson(asMap(data)),
      );

  Future<Visitor> update(String id, Map<String, dynamic> changes) => _client.patch(
        '/visitors/$id',
        body: changes,
        parse: (data) => Visitor.fromJson(asMap(data)),
      );

  Future<Visitor> uploadPhoto(String id, String filePath) => _client.upload(
        '/visitors/$id/photo',
        filePath: filePath,
        field: 'file',
        parse: (data) => Visitor.fromJson(asMap(data)),
      );

  Future<List<VisitorLog>> logs(String id) => _client.get(
        '/visitors/$id/logs',
        parse: (data) => asList(data, VisitorLog.fromJson),
      );

  Future<void> delete(String id) => _client.delete('/visitors/$id');

  /// Resident-facing list — only the caller's own visitors.
  Future<List<Visitor>> myVisitors() => _client.get(
        '/me/visitors',
        parse: (data) => asList(data, Visitor.fromJson),
      );

  Map<String, dynamic> _payload({
    required String propertyId,
    required String fullName,
    String? tenantId,
    String phone = '',
    String relation = '',
    String purpose = '',
    String idType = '',
    String idNumber = '',
    String vehicleNo = '',
    String notes = '',
    DateTime? expectedAt,
  }) =>
      {
        'property_id': propertyId,
        'tenant_id': tenantId,
        'full_name': fullName,
        'phone': phone,
        'relation': relation,
        'purpose': purpose,
        'id_type': idType,
        'id_number': idNumber,
        'vehicle_no': vehicleNo,
        'notes': notes,
        'expected_at': expectedAt?.toIso8601String(),
      };
}
