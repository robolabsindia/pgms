import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:pgms_core/pgms_core.dart';
import 'package:tenant_app/services.dart';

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
AppServices fakeServices(Map<String, Object?> routes) {
  final store = MemoryTokenStore(
    accessToken: 'test-token',
    refreshToken: 'test-refresh',
  );
  final client = ApiClient(
    baseUrl: 'http://localhost/api/v1',
    tokenStore: store,
    dio: Dio()..httpClientAdapter = FakeAdapter(routes),
  );
  return AppServices(client: client, tokenStore: store);
}

Map<String, Object?> userJson({
  String id = 'u1',
  String email = 'aarav@example.com',
  String fullName = 'Aarav Sharma',
  String role = 'tenant',
}) =>
    {
      'id': id,
      'org_id': 'org1',
      'email': email,
      'phone': '9876543210',
      'full_name': fullName,
      'role': role,
      'is_active': true,
    };

Map<String, Object?> tenancyJson({
  String id = 't1',
  String propertyId = 'p1',
  double rent = 14000,
}) =>
    {
      'id': id,
      'property_id': propertyId,
      'bed_id': 'b1',
      'tenant_id': 'u1',
      'rent_amount': rent,
      'deposit_amount': 28000,
      'start_date': '2025-01-05T00:00:00',
      'end_date': null,
      'status': 'active',
      'move_out_reason': '',
      'tenant_name': 'Aarav Sharma',
      'room_number': '101',
      'bed_label': '101-A',
    };

Map<String, Object?> invoiceJson({
  String id = 'i1',
  String period = '2025-11',
  double total = 14000,
  double paid = 0,
  String status = 'issued',
  String dueDate = '2025-11-05T00:00:00',
}) =>
    {
      'id': id,
      'property_id': 'p1',
      'tenancy_id': 't1',
      'tenant_id': 'u1',
      'period': period,
      'issue_date': '2025-11-01T00:00:00',
      'due_date': dueDate,
      'subtotal': total,
      'fine_total': 0,
      'discount_total': 0,
      'total': total,
      'amount_paid': paid,
      'status': status,
      'notes': '',
      'lines': [
        {
          'id': 'l1',
          'kind': 'rent',
          'description': 'Monthly rent',
          'amount': total,
        },
      ],
      'payments': const [],
      'tenant_name': 'Aarav Sharma',
      'room_number': '101',
    };

Map<String, Object?> ticketJson({
  String id = 'k1',
  String title = 'Leaking tap',
  String status = 'open',
}) =>
    {
      'id': id,
      'property_id': 'p1',
      'room_id': 'r1',
      'raised_by': 'u1',
      'assigned_to': null,
      'title': title,
      'description': 'The bathroom tap keeps dripping.',
      'category': 'plumbing',
      'priority': 'normal',
      'status': status,
      'photo_url': '',
      'created_at': '2025-11-20T09:00:00',
      'resolved_at': null,
      'comments': const [],
      'raised_by_name': 'Aarav Sharma',
      'assigned_to_name': null,
      'room_number': '101',
    };

Map<String, Object?> noticeJson({
  String id = 'n1',
  String title = 'Water cut on Sunday',
  bool pinned = true,
}) =>
    {
      'id': id,
      'property_id': 'p1',
      'title': title,
      'body': 'Municipal supply will be off from 9am to 1pm.',
      'pinned': pinned,
      'published_at': '2025-11-25T08:00:00',
    };

Map<String, Object?> paymentJson({
  String id = 'pay1',
  double amount = 14000,
}) =>
    {
      'id': id,
      'invoice_id': 'i1',
      'tenant_id': 'u1',
      'amount': amount,
      'method': 'upi',
      'reference': 'MOCKPAY-ABC123',
      'status': 'success',
      'paid_at': '2025-11-06T10:30:00',
    };

Map<String, Object?> mealJson({
  String id = 'm1',
  String mealType = 'lunch',
  String title = 'Veg thali',
  String servedOn = '2025-11-25',
  int joiningCount = 3,
  int skippingCount = 1,
  int totalTenants = 8,
  Map<String, Object?>? myResponse,
}) =>
    {
      'id': id,
      'property_id': 'p1',
      'served_on': servedOn,
      'meal_type': mealType,
      'title': title,
      'menu': 'Rice, dal, roti, sabzi, curd',
      'notes': 'Extra rotis on request',
      'serves_at': '13:00',
      'rsvp_deadline': null,
      'is_published': true,
      'created_at': '2025-11-24T18:00:00',
      'joining_count': joiningCount,
      'skipping_count': skippingCount,
      'total_tenants': totalTenants,
      'my_response': myResponse,
    };

Map<String, Object?> notificationJson({
  String id = 'nt1',
  String kind = 'rent_due',
  String title = 'Rent is due on the 5th',
  bool isRead = false,
}) =>
    {
      'id': id,
      'user_id': 'u1',
      'property_id': 'p1',
      'kind': kind,
      'channel': 'in_app',
      'title': title,
      'body': 'Pay from the Payments tab to avoid a late fee.',
      'related_type': 'invoice',
      'related_id': 'i1',
      'sent_at': '2025-11-04T08:00:00',
      'read_at': isRead ? '2025-11-04T09:00:00' : null,
      'is_read': isRead,
    };

/// Every route the resident app touches, with sensible defaults.
Map<String, Object?> residentRoutes({
  List<Map<String, Object?>>? invoices,
  List<Map<String, Object?>>? tickets,
  List<Map<String, Object?>>? notices,
  List<Map<String, Object?>>? payments,
  List<Map<String, Object?>>? meals,
  List<Map<String, Object?>>? notifications,
  int unread = 0,
  Map<String, Object?>? tenancy,
}) =>
    {
      'GET /auth/me': userJson(),
      'GET /me/tenancy': tenancy ?? tenancyJson(),
      'GET /me/invoices': invoices ?? [invoiceJson()],
      'GET /me/tickets': tickets ?? [ticketJson()],
      'GET /notices': notices ?? [noticeJson()],
      'GET /me/payments': payments ?? [paymentJson()],
      'GET /meals': meals ?? const <Map<String, Object?>>[],
      'GET /me/notifications': notifications ?? const <Map<String, Object?>>[],
      'GET /me/notifications/unread-count': {'unread': unread},
    };
