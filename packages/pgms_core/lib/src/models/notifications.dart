import 'json.dart';

/// One row in a user's in-app inbox.
class AppNotification {
  const AppNotification({
    required this.id,
    required this.userId,
    required this.kind,
    required this.title,
    required this.sentAt,
    this.channel = 'in_app',
    this.propertyId,
    this.body = '',
    this.relatedType,
    this.relatedId,
    this.readAt,
    this.isRead = false,
  });

  final String id;
  final String userId;
  final String? propertyId;
  final String kind;
  final String channel;
  final String title;
  final String body;
  final String? relatedType;
  final String? relatedId;
  final DateTime sentAt;
  final DateTime? readAt;
  final bool isRead;

  factory AppNotification.fromJson(Map<String, dynamic> json) => AppNotification(
        id: asString(json['id']),
        userId: asString(json['user_id']),
        propertyId: asStringOrNull(json['property_id']),
        kind: asString(json['kind'], fallback: 'notice'),
        channel: asString(json['channel'], fallback: 'in_app'),
        title: asString(json['title']),
        body: asString(json['body']),
        relatedType: asStringOrNull(json['related_type']),
        relatedId: asStringOrNull(json['related_id']),
        sentAt: asDate(json['sent_at']),
        readAt: asDateOrNull(json['read_at']),
        isRead: asBool(json['is_read']),
      );

  AppNotification copyWith({DateTime? readAt, bool? isRead}) => AppNotification(
        id: id,
        userId: userId,
        propertyId: propertyId,
        kind: kind,
        channel: channel,
        title: title,
        body: body,
        relatedType: relatedType,
        relatedId: relatedId,
        sentAt: sentAt,
        readAt: readAt ?? this.readAt,
        isRead: isRead ?? this.isRead,
      );
}
