import '../api/api_client.dart';
import '../models/json.dart';
import '../models/notifications.dart';

/// In-app inbox for the signed-in user, plus the staff-side fan-out endpoint.
class NotificationRepository {
  const NotificationRepository(this._client);

  final ApiClient _client;

  Future<List<AppNotification>> inbox({
    bool? unread,
    String? kind,
    int limit = 100,
  }) =>
      _client.get(
        '/me/notifications',
        query: {
          'unread': ?unread,
          'kind': ?kind,
          'limit': limit,
        },
        parse: (data) => asList(data, AppNotification.fromJson),
      );

  Future<int> unreadCount() => _client.get(
        '/me/notifications/unread-count',
        parse: (data) => asInt(asMap(data)['unread']),
      );

  Future<AppNotification> markRead(String id) => _client.post(
        '/me/notifications/$id/read',
        parse: (data) => AppNotification.fromJson(asMap(data)),
      );

  Future<int> markAllRead() => _client.post(
        '/me/notifications/read-all',
        parse: (data) => asInt(asMap(data)['marked']),
      );

  Future<void> deleteMine(String id) => _client.delete('/me/notifications/$id');

  Future<List<AppNotification>> sent({String? propertyId, int limit = 100}) =>
      _client.get(
        '/notifications',
        query: {'property_id': ?propertyId, 'limit': limit},
        parse: (data) => asList(data, AppNotification.fromJson),
      );

  Future<List<AppNotification>> send({
    required List<String> userIds,
    required String title,
    String body = '',
    String kind = 'announcement',
    String? propertyId,
    String? relatedType,
    String? relatedId,
  }) =>
      _client.post(
        '/notifications',
        body: {
          'user_ids': userIds,
          'kind': kind,
          'title': title,
          'body': body,
          'property_id': ?propertyId,
          'related_type': ?relatedType,
          'related_id': ?relatedId,
        },
        parse: (data) => asList(data, AppNotification.fromJson),
      );

  Future<void> delete(String id) => _client.delete('/notifications/$id');
}
