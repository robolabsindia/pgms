import '../api/api_client.dart';
import '../models/models.dart';

class OperationsRepository {
  OperationsRepository(this._client);

  final ApiClient _client;

  Future<List<Ticket>> tickets({String? propertyId, String? status}) => _client.get(
        '/tickets',
        query: {
          'property_id': ?propertyId,
          'status': ?status,
        },
        parse: (data) => asList(data, Ticket.fromJson),
      );

  Future<Ticket> ticket(String id) => _client.get(
        '/tickets/$id',
        parse: (data) => Ticket.fromJson(asMap(data)),
      );

  Future<Ticket> createTicket({
    required String propertyId,
    required String title,
    String description = '',
    String category = 'general',
    String priority = 'normal',
    String? roomId,
  }) =>
      _client.post(
        '/tickets',
        body: {
          'property_id': propertyId,
          'room_id': roomId,
          'title': title,
          'description': description,
          'category': category,
          'priority': priority,
        },
        parse: (data) => Ticket.fromJson(asMap(data)),
      );

  Future<Ticket> updateTicket(String id, Map<String, dynamic> changes) => _client.patch(
        '/tickets/$id',
        body: changes,
        parse: (data) => Ticket.fromJson(asMap(data)),
      );

  Future<TicketComment> comment(String ticketId, String body) => _client.post(
        '/tickets/$ticketId/comments',
        body: {'body': body},
        parse: (data) => TicketComment.fromJson(asMap(data)),
      );

  Future<Ticket> uploadPhoto(String ticketId, String filePath) => _client.upload(
        '/tickets/$ticketId/photo',
        filePath: filePath,
        field: 'file',
        parse: (data) => Ticket.fromJson(asMap(data)),
      );

  Future<List<MaintenanceActivity>> activities(String ticketId) => _client.get(
        '/tickets/$ticketId/activities',
        parse: (data) => asList(data, MaintenanceActivity.fromJson),
      );

  Future<MaintenanceActivity> addActivity(
    String ticketId, {
    String action = 'note',
    String notes = '',
    double cost = 0,
    String? staffId,
    DateTime? occurredAt,
  }) =>
      _client.post(
        '/tickets/$ticketId/activities',
        body: {
          'action': action,
          'notes': notes,
          'cost': cost,
          'staff_id': ?staffId,
          'occurred_at': ?occurredAt?.toIso8601String(),
        },
        parse: (data) => MaintenanceActivity.fromJson(asMap(data)),
      );

  Future<void> deleteActivity(String ticketId, String activityId) =>
      _client.delete('/tickets/$ticketId/activities/$activityId');

  Future<List<Ticket>> myTickets() => _client.get(
        '/me/tickets',
        parse: (data) => asList(data, Ticket.fromJson),
      );

  Future<List<Notice>> notices({
    String? propertyId,
    String? kind,
    bool includeExpired = false,
  }) =>
      _client.get(
        '/notices',
        query: {
          'property_id': ?propertyId,
          'kind': ?kind,
          'include_expired': includeExpired,
        },
        parse: (data) => asList(data, Notice.fromJson),
      );

  Future<NoticePublishResult> createNotice({
    required String propertyId,
    required String title,
    String body = '',
    bool pinned = false,
    String audience = 'all',
    String? audienceId,
    String kind = 'general',
    DateTime? publishAt,
    DateTime? expiresAt,
    bool notify = true,
  }) =>
      _client.post(
        '/notices',
        body: {
          'property_id': propertyId,
          'title': title,
          'body': body,
          'pinned': pinned,
          'audience': audience,
          'audience_id': ?audienceId,
          'kind': kind,
          'publish_at': ?publishAt?.toUtc().toIso8601String(),
          'expires_at': ?expiresAt?.toUtc().toIso8601String(),
          'notify': notify,
        },
        parse: (data) => NoticePublishResult.fromJson(asMap(data)),
      );

  Future<Notice> updateNotice(
    String id, {
    String? title,
    String? body,
    bool? pinned,
    String? audience,
    String? audienceId,
    String? kind,
    DateTime? publishAt,
    DateTime? expiresAt,
  }) =>
      _client.patch(
        '/notices/$id',
        body: {
          'title': ?title,
          'body': ?body,
          'pinned': ?pinned,
          'audience': ?audience,
          'audience_id': ?audienceId,
          'kind': ?kind,
          'publish_at': ?publishAt?.toUtc().toIso8601String(),
          'expires_at': ?expiresAt?.toUtc().toIso8601String(),
        },
        parse: (data) => Notice.fromJson(asMap(data)),
      );

  /// Fan an already-saved draft out to its audience.
  Future<NoticePublishResult> publishNotice(String id) => _client.post(
        '/notices/$id/publish',
        parse: (data) => NoticePublishResult.fromJson(asMap(data)),
      );

  Future<void> deleteNotice(String id) => _client.delete('/notices/$id');

  static String _date(DateTime value) =>
      '${value.year.toString().padLeft(4, '0')}-'
      '${value.month.toString().padLeft(2, '0')}-'
      '${value.day.toString().padLeft(2, '0')}';
}

class MealsRepository {
  MealsRepository(this._client);

  final ApiClient _client;

  Future<List<MealPlan>> meals({String? propertyId, DateTime? from, DateTime? to}) =>
      _client.get(
        '/meals',
        query: {
          'property_id': ?propertyId,
          'from': ?(from == null ? null : OperationsRepository._date(from)),
          'to': ?(to == null ? null : OperationsRepository._date(to)),
        },
        parse: (data) => asList(data, MealPlan.fromJson),
      );

  Future<MealPlan> meal(String id) => _client.get(
        '/meals/$id',
        parse: (data) => MealPlan.fromJson(asMap(data)),
      );

  Future<MealPlan> createMeal({
    required String propertyId,
    required DateTime servedOn,
    required String title,
    String mealType = 'lunch',
    String menu = '',
    String notes = '',
    String servesAt = '',
    DateTime? rsvpDeadline,
    bool isPublished = true,
  }) =>
      _client.post(
        '/meals',
        body: {
          'property_id': propertyId,
          'served_on': OperationsRepository._date(servedOn),
          'meal_type': mealType,
          'title': title,
          'menu': menu,
          'notes': notes,
          'serves_at': servesAt,
          'rsvp_deadline': rsvpDeadline?.toIso8601String(),
          'is_published': isPublished,
        },
        parse: (data) => MealPlan.fromJson(asMap(data)),
      );

  Future<MealPlan> updateMeal(String id, Map<String, dynamic> changes) => _client.patch(
        '/meals/$id',
        body: changes,
        parse: (data) => MealPlan.fromJson(asMap(data)),
      );

  Future<void> deleteMeal(String id) => _client.delete('/meals/$id');

  Future<MealPlan> rsvp(String mealId, {String status = 'joining', String note = ''}) =>
      _client.put(
        '/meals/$mealId/rsvp',
        body: {'status': status, 'note': note},
        parse: (data) => MealPlan.fromJson(asMap(data)),
      );

  Future<void> clearRsvp(String mealId) => _client.delete('/meals/$mealId/rsvp');

  Future<List<MealResponse>> mealResponses(String mealId) => _client.get(
        '/meals/$mealId/responses',
        parse: (data) => asList(data, MealResponse.fromJson),
      );

  Future<List<MealHeadcount>> headcount({DateTime? day, String? propertyId}) => _client.get(
        '/meals/headcount',
        query: {
          'day': ?(day == null ? null : OperationsRepository._date(day)),
          'property_id': ?propertyId,
        },
        parse: (data) => asList(data, MealHeadcount.fromJson),
      );
}

class DashboardRepository {
  DashboardRepository(this._client);

  final ApiClient _client;

  Future<Dashboard> load({String? propertyId}) => _client.get(
        '/dashboard',
        query: {'property_id': ?propertyId},
        parse: (data) => Dashboard.fromJson(asMap(data)),
      );
}
