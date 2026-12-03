import '../api/api_client.dart';
import '../models/models.dart';
import '../utils/formatters.dart';

/// Staff roster, per-property access grants and attendance.
class StaffRepository {
  StaffRepository(this._client);

  final ApiClient _client;

  Future<List<StaffMember>> list({
    String? propertyId,
    bool includeInactive = false,
  }) =>
      _client.get(
        '/staff',
        query: {
          'property_id': ?propertyId,
          'include_inactive': ?(includeInactive ? 'true' : null),
        },
        parse: (data) => asList(data, StaffMember.fromJson),
      );

  Future<StaffMember> get(String id) => _client.get(
        '/staff/$id',
        parse: (data) => StaffMember.fromJson(asMap(data)),
      );

  Future<StaffMember> create({
    required String propertyId,
    required String fullName,
    required String email,
    required String password,
    required DateTime joinedOn,
    String phone = '',
    String designation = '',
    double salary = 0,
    String role = 'warden',
    String responsibilities = '',
    List<String> permissions = const [],
    bool allProperties = false,
  }) =>
      _client.post(
        '/staff',
        body: {
          'property_id': propertyId,
          'full_name': fullName,
          'email': email,
          'phone': phone,
          'password': password,
          'designation': designation,
          'salary': salary,
          'joined_on': isoDate(joinedOn),
          'role': role,
          'responsibilities': responsibilities,
          'permissions': permissions,
          'all_properties': allProperties,
        },
        parse: (data) => StaffMember.fromJson(asMap(data)),
      );

  Future<StaffMember> update(
    String id, {
    String? fullName,
    String? phone,
    String? designation,
    double? salary,
    String? role,
    String? responsibilities,
    List<String>? permissions,
    bool? allProperties,
    bool? isActive,
    String? password,
  }) =>
      _client.patch(
        '/staff/$id',
        body: {
          'full_name': ?fullName,
          'phone': ?phone,
          'designation': ?designation,
          'salary': ?salary,
          'role': ?role,
          'responsibilities': ?responsibilities,
          'permissions': ?permissions,
          'all_properties': ?allProperties,
          'is_active': ?isActive,
          'password': ?password,
        },
        parse: (data) => StaffMember.fromJson(asMap(data)),
      );

  /// Soft-deactivates so attendance and audit history keep their author.
  Future<void> deactivate(String id) => _client.delete('/staff/$id');

  Future<void> restore(String id) => _client.patch(
        '/staff/$id',
        body: {'is_active': true},
        parse: (data) => StaffMember.fromJson(asMap(data)),
      );

  Future<void> purge(String id) => _client.delete('/staff/$id/purge');

  Future<List<StaffAccessGrant>> access(String id) => _client.get(
        '/staff/$id/access',
        parse: (data) => asList(data, StaffAccessGrant.fromJson),
      );

  Future<StaffAccessGrant> grantAccess(
    String id, {
    required String propertyId,
    bool canManage = true,
    String note = '',
  }) =>
      _client.post(
        '/staff/$id/access',
        body: {'property_id': propertyId, 'can_manage': canManage, 'note': note},
        parse: (data) => StaffAccessGrant.fromJson(asMap(data)),
      );

  Future<void> revokeAccess(String id, String accessId) =>
      _client.delete('/staff/$id/access/$accessId');

  Future<List<AttendanceRecord>> attendance({String? staffId, String? day}) => _client.get(
        '/attendance',
        query: {'staff_id': ?staffId, 'day': ?day},
        parse: (data) => asList(data, AttendanceRecord.fromJson),
      );

  Future<AttendanceRecord> markAttendance({
    required String staffId,
    required DateTime day,
    String status = 'present',
    String note = '',
  }) =>
      _client.post(
        '/attendance',
        body: {'staff_id': staffId, 'day': isoDate(day), 'status': status, 'note': note},
        parse: (data) => AttendanceRecord.fromJson(asMap(data)),
      );
}

/// The caller's own capabilities, live sessions and the org audit trail.
class AccessRepository {
  AccessRepository(this._client);

  final ApiClient _client;

  Future<MyAccess> myAccess() => _client.get(
        '/permissions',
        parse: (data) => MyAccess.fromJson(asMap(data)),
      );

  Future<List<SessionInfo>> sessions() => _client.get(
        '/auth/sessions',
        parse: (data) => asList(data, SessionInfo.fromJson),
      );

  Future<void> revokeSession(String id) => _client.delete('/auth/sessions/$id');

  Future<void> revokeAllSessions() => _client.delete('/auth/sessions');

  Future<List<ActivityEntry>> activity({
    String? userId,
    String? entityType,
    String? entityId,
    String? action,
    DateTime? since,
    int limit = 100,
  }) =>
      _client.get(
        '/activity',
        query: {
          'user_id': ?userId,
          'entity_type': ?entityType,
          'entity_id': ?entityId,
          'action': ?action,
          'since': ?since?.toUtc().toIso8601String(),
          'limit': '$limit',
        },
        parse: (data) => asList(data, ActivityEntry.fromJson),
      );

  /// Persists a logout by revoking the refresh token server-side.
  Future<void> logout(String refreshToken) => _client.post(
        '/auth/logout',
        body: {'refresh_token': refreshToken},
        parse: (_) {},
      );
}
