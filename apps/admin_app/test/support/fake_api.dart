import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:pgms_core/pgms_core.dart';

import 'package:admin_app/services.dart';

/// Canned JSON responses keyed by `"METHOD /path"`.
class FakeAdapter implements HttpClientAdapter {
  FakeAdapter(this.routes);

  final Map<String, Object?> routes;
  final List<String> calls = [];
  final List<Map<String, dynamic>> requestHeaders = [];

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    final key = '${options.method} ${options.path}';
    calls.add(key);
    requestHeaders.add(Map<String, dynamic>.from(options.headers));
    final payload = routes[key];
    if (payload == null) {
      return ResponseBody.fromString(
        jsonEncode({'detail': 'No fake route for $key'}),
        404,
        headers: _jsonHeaders,
      );
    }
    return ResponseBody.fromString(
      jsonEncode(payload),
      200,
      headers: _jsonHeaders,
    );
  }

  @override
  void close({bool force = false}) {}

  static const _jsonHeaders = {
    Headers.contentTypeHeader: [Headers.jsonContentType],
  };
}

/// Builds an [AppServices] wired to a [FakeAdapter] and an in-memory token store.
///
/// Pass `signedIn: false` to start with an empty store, which is what a real
/// cold launch looks like before the user logs in.
AppServices fakeServices(Map<String, Object?> routes, {bool signedIn = true}) {
  final store = signedIn
      ? MemoryTokenStore(accessToken: 'test-token', refreshToken: 'test-refresh')
      : MemoryTokenStore();
  final client = ApiClient(
    baseUrl: 'http://localhost/api/v1',
    tokenStore: store,
    dio: Dio()..httpClientAdapter = FakeAdapter(routes),
  );
  return AppServices(client: client, tokenStore: store);
}

Map<String, Object?> userJson({
  String id = 'u1',
  String email = 'owner@pgms.dev',
  String fullName = 'Owner One',
  String role = 'owner',
}) =>
    {
      'id': id,
      'org_id': 'org1',
      'email': email,
      'phone': '',
      'full_name': fullName,
      'role': role,
      'is_active': true,
    };

Map<String, Object?> propertyJson({
  String id = 'p1',
  String name = 'Sunrise Stays',
  String city = 'Bengaluru',
}) =>
    {
      'id': id,
      'name': name,
      'address': '12 MG Road',
      'city': city,
      'fine_grace_days': 5,
      'late_fee_flat': 200.0,
      'late_fee_percent': 2.0,
    };

/// `GET /permissions` — the signed-in user's capabilities.
Map<String, Object?> myAccessJson({
  String role = 'owner',
  List<String>? permissions,
  bool allProperties = true,
  List<String> propertyIds = const <String>[],
}) =>
    {
      'role': role,
      'permissions': permissions ??
          const [
            'tenants.manage',
            'properties.manage',
            'rent.manage',
            'expenses.manage',
            'maintenance.manage',
            'visitors.manage',
            'notices.manage',
            'staff.manage',
            'reports.view',
            'settings.manage',
          ],
      'all_properties': allProperties,
      'property_ids': propertyIds,
    };

/// `GET /auth/sessions` row.
Map<String, Object?> sessionJson({String id = 's1', bool active = true}) => {
      'id': id,
      'ip': '10.0.0.4',
      'user_agent': 'Dart/3.14 (dart:io)',
      'created_at': '2026-02-01T09:00:00',
      'last_seen_at': '2026-02-01T10:00:00',
      'revoked_at': active ? null : '2026-02-01T11:00:00',
      'is_active': active,
    };

/// `GET /activity` row.
Map<String, Object?> activityJson({
  String id = 'a1',
  String action = 'patch',
  String entityType = 'staff',
  String? entityId = 'st1',
  String? actorName = 'Owner One',
}) =>
    {
      'id': id,
      'user_id': 'u1',
      'action': action,
      'entity_type': entityType,
      'entity_id': entityId,
      'before': <String, dynamic>{},
      'after': <String, dynamic>{},
      'ip': '10.0.0.4',
      'user_agent': 'Dart/3.14 (dart:io)',
      'created_at': '2026-02-01T10:00:00',
      'actor_name': actorName,
    };

/// `GET /staff` row.
Map<String, Object?> staffJson({
  String id = 'st1',
  String fullName = 'Warden One',
  String role = 'warden',
  List<String>? permissions,
}) =>
    {
      'id': id,
      'property_id': 'p1',
      'user_id': 'u2',
      'designation': 'Warden',
      'salary': 25000.0,
      'joined_on': '2026-01-05',
      'role': role,
      'responsibilities': 'Night rounds',
      'permissions': permissions ?? const <String>[],
      'all_properties': false,
      'is_active': true,
      'full_name': fullName,
      'email': 'warden@pgms.dev',
      'phone': '990',
      'property_name': 'Sunrise Stays',
      'access_property_ids': const <String>[],
    };

/// `GET /attendance` row.
Map<String, Object?> attendanceJson({
  String id = 'at1',
  String staffId = 'st1',
  String status = 'present',
}) =>
    {
      'id': id,
      'staff_id': staffId,
      'day': '2026-02-01',
      'status': status,
      'note': '',
    };

/// `GET /reports/occupancy` payload.
Map<String, Object?> occupancyReportJson({
  int beds = 4,
  int occupied = 3,
  int vacant = 1,
  double rate = 75,
}) =>
    {
      'summary': {
        'properties': 1,
        'rooms': 2,
        'beds': beds,
        'occupied': occupied,
        'vacant': vacant,
        'reserved': 0,
        'maintenance': 0,
        'occupancy_rate': rate,
      },
      'by_property': [
        {
          'property_id': 'p1',
          'property_name': 'Sunrise Stays',
          'rooms': 2,
          'beds': beds,
          'occupied': occupied,
          'vacant': vacant,
          'reserved': 0,
          'maintenance': 0,
          'occupancy_rate': rate,
        },
      ],
      'by_building': const <Object?>[],
      'by_room': [
        {
          'room_id': 'r1',
          'room': '101',
          'floor': 1,
          'base_rent': 8000.0,
          'beds': 2,
          'occupied': 2,
          'vacant': 0,
          'reserved': 0,
          'maintenance': 0,
          'occupancy_rate': 100.0,
        },
      ],
      'status_mix': const [
        {'label': 'occupied', 'value': 3.0},
        {'label': 'vacant', 'value': 1.0},
      ],
    };

/// `GET /reports/payments` payload.
Map<String, Object?> paymentsReportJson({
  String period = '2026-02',
  double invoiced = 20000,
  double collected = 15000,
  double rate = 75,
}) =>
    {
      'period': period,
      'property_id': null,
      'invoiced': invoiced,
      'collected': collected,
      'outstanding': invoiced - collected,
      'collection_rate': rate,
      'invoice_count': 2,
      'payment_count': 1,
      'by_method': const [
        {'label': 'upi', 'value': 15000.0},
      ],
      'by_status': const [
        {'label': 'issued', 'value': 1.0},
        {'label': 'paid', 'value': 1.0},
      ],
      'overdue': const <Object?>[],
      'trend': const [
        {'label': '2026-02', 'invoiced': 20000.0, 'collected': 15000.0},
      ],
    };

/// `GET /reports/tenants` payload.
Map<String, Object?> tenantsReportJson({String tenantName = 'Aarav Sharma'}) => {
      'summary': const {
        'active_tenants': 1,
        'ended_tenancies': 0,
        'total_tenancies': 1,
        'move_ins_this_month': 1,
        'move_outs_this_month': 0,
        'upcoming_move_ins': 0,
        'upcoming_move_outs': 0,
        'average_rent': 8000.0,
        'average_stay_days': 30.0,
        'deposits_held': 16000.0,
        'kyc_pending': 0,
      },
      'status_mix': const [
        {'label': 'active', 'value': 1.0},
      ],
      'churn_reasons': const <Object?>[],
      'active_tenancies': [
        {
          'tenancy_id': 't1',
          'tenant_id': 'u3',
          'tenant_name': tenantName,
          'email': 'aarav@example.com',
          'phone': '9900112233',
          'property_name': 'Sunrise Stays',
          'rent_amount': 8000.0,
          'deposit_amount': 16000.0,
          'start_date': '2026-01-01',
          'end_date': null,
          'expected_move_out_date': null,
          'status': 'active',
          'kyc_verified': true,
          'move_out_reason': '',
        },
      ],
      'upcoming_move_outs': const <Object?>[],
      'recent_move_outs': const <Object?>[],
    };
