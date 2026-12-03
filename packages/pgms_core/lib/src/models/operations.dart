import 'access.dart';
import 'json.dart';

class TicketComment {
  const TicketComment({
    required this.id,
    required this.authorId,
    required this.body,
    required this.createdAt,
    this.authorName,
  });

  final String id;
  final String authorId;
  final String body;
  final DateTime createdAt;
  final String? authorName;

  factory TicketComment.fromJson(Map<String, dynamic> json) => TicketComment(
        id: asString(json['id']),
        authorId: asString(json['author_id']),
        body: asString(json['body']),
        createdAt: asDate(json['created_at']),
        authorName: asStringOrNull(json['author_name']),
      );
}

class Ticket {
  const Ticket({
    required this.id,
    required this.propertyId,
    required this.raisedBy,
    required this.title,
    required this.createdAt,
    this.roomId,
    this.assignedTo,
    this.description = '',
    this.category = 'general',
    this.priority = 'normal',
    this.status = 'open',
    this.photoUrl = '',
    this.cost = 0,
    this.resolutionNotes = '',
    this.slaDueAt,
    this.resolvedAt,
    this.comments = const [],
    this.raisedByName,
    this.assignedToName,
    this.roomNumber,
  });

  final String id;
  final String propertyId;
  final String? roomId;
  final String raisedBy;
  final String? assignedTo;
  final String title;
  final String description;
  final String category;
  final String priority;
  final String status;
  final String photoUrl;
  final double cost;
  final String resolutionNotes;
  final DateTime? slaDueAt;
  final DateTime createdAt;
  final DateTime? resolvedAt;
  final List<TicketComment> comments;
  final String? raisedByName;
  final String? assignedToName;
  final String? roomNumber;

  bool get isOpen => status == 'open';
  bool get isInProgress => status == 'in_progress';
  bool get isResolved => status == 'resolved' || status == 'closed';
  bool get isUrgent => priority == 'urgent' || priority == 'high';
  bool get hasCost => cost > 0;
  bool get isOverdue => slaDueAt != null && !isResolved && slaDueAt!.isBefore(DateTime.now());

  String get statusLabel => switch (status) {
        'open' => 'Open',
        'in_progress' => 'In progress',
        'resolved' => 'Resolved',
        'closed' => 'Closed',
        _ => status,
      };

  factory Ticket.fromJson(Map<String, dynamic> json) => Ticket(
        id: asString(json['id']),
        propertyId: asString(json['property_id']),
        roomId: asStringOrNull(json['room_id']),
        raisedBy: asString(json['raised_by']),
        assignedTo: asStringOrNull(json['assigned_to']),
        title: asString(json['title']),
        description: asString(json['description']),
        category: asString(json['category']),
        priority: asString(json['priority']),
        status: asString(json['status']),
        photoUrl: asString(json['photo_url']),
        cost: asDouble(json['cost']),
        resolutionNotes: asString(json['resolution_notes']),
        slaDueAt: asDateOrNull(json['sla_due_at']),
        createdAt: asDate(json['created_at']),
        resolvedAt: asDateOrNull(json['resolved_at']),
        comments: asList(json['comments'], TicketComment.fromJson),
        raisedByName: asStringOrNull(json['raised_by_name']),
        assignedToName: asStringOrNull(json['assigned_to_name']),
        roomNumber: asStringOrNull(json['room_number']),
      );
}

class MaintenanceActivity {
  const MaintenanceActivity({
    required this.id,
    required this.ticketId,
    required this.action,
    required this.occurredAt,
    this.staffId,
    this.notes = '',
    this.cost = 0,
    this.staffName,
  });

  final String id;
  final String ticketId;
  final String? staffId;
  final String action;
  final String notes;
  final double cost;
  final DateTime occurredAt;
  final String? staffName;

  String get actionLabel => switch (action) {
        'note' => 'Note',
        'visit' => 'Visit',
        'part' => 'Part replaced',
        'repair' => 'Repair',
        'inspection' => 'Inspection',
        _ => action.isEmpty
            ? 'Activity'
            : '${action[0].toUpperCase()}${action.substring(1)}',
      };

  factory MaintenanceActivity.fromJson(Map<String, dynamic> json) => MaintenanceActivity(
        id: asString(json['id']),
        ticketId: asString(json['ticket_id']),
        staffId: asStringOrNull(json['staff_id']),
        action: asString(json['action'], fallback: 'note'),
        notes: asString(json['notes']),
        cost: asDouble(json['cost']),
        occurredAt: asDate(json['occurred_at']),
        staffName: asStringOrNull(json['staff_name']),
      );
}

/// Who a notice is aimed at.
const noticeAudiences = ['all', 'property', 'room', 'tenant'];

/// What a notice is about; drives the icon and colour in the UI.
const noticeKinds = [
  'general',
  'rent',
  'maintenance',
  'rules',
  'event',
  'emergency',
];

class Notice {
  const Notice({
    required this.id,
    required this.propertyId,
    required this.title,
    required this.publishedAt,
    this.body = '',
    this.pinned = false,
    this.audience = 'all',
    this.audienceId,
    this.kind = 'general',
    this.publishAt,
    this.expiresAt,
    this.propertyName,
    this.audienceLabel,
    this.notified = 0,
  });

  final String id;
  final String propertyId;
  final String title;
  final String body;
  final bool pinned;
  final String audience;
  final String? audienceId;
  final String kind;
  final DateTime? publishAt;
  final DateTime? expiresAt;
  final DateTime publishedAt;
  final String? propertyName;
  final String? audienceLabel;

  /// How many inboxes this notice reached when it was created or published.
  final int notified;

  /// A draft still waiting for its [publishAt] has not gone out yet.
  bool get isScheduled =>
      publishAt != null && publishAt!.isAfter(DateTime.now());

  bool get isExpired =>
      expiresAt != null && expiresAt!.isBefore(DateTime.now());

  factory Notice.fromJson(Map<String, dynamic> json) => Notice(
        id: asString(json['id']),
        propertyId: asString(json['property_id']),
        title: asString(json['title']),
        body: asString(json['body']),
        pinned: asBool(json['pinned']),
        audience: asString(json['audience'], fallback: 'all'),
        audienceId: asStringOrNull(json['audience_id']),
        kind: asString(json['kind'], fallback: 'general'),
        publishAt: asDateOrNull(json['publish_at']),
        expiresAt: asDateOrNull(json['expires_at']),
        publishedAt: asDate(json['published_at']),
        propertyName: asStringOrNull(json['property_name']),
        audienceLabel: asStringOrNull(json['audience_label']),
        notified: asInt(json['notified'] ?? 0),
      );
}

/// Response of `POST /notices` and `POST /notices/{id}/publish`.
class NoticePublishResult {
  const NoticePublishResult({required this.notice, required this.notified});

  final Notice notice;
  final int notified;

  factory NoticePublishResult.fromJson(Map<String, dynamic> json) =>
      NoticePublishResult(
        notice: Notice.fromJson(asMap(json['notice'])),
        notified: asInt(json['notified']),
      );
}

class StaffMember {
  const StaffMember({
    required this.id,
    required this.propertyId,
    required this.userId,
    required this.joinedOn,
    this.designation = '',
    this.salary = 0,
    this.role = 'warden',
    this.responsibilities = '',
    this.permissions = const [],
    this.allProperties = false,
    this.isActive = true,
    this.fullName,
    this.email,
    this.phone,
    this.propertyName,
    this.accessPropertyIds = const [],
  });

  final String id;
  final String propertyId;
  final String userId;
  final String designation;
  final double salary;
  final DateTime joinedOn;
  final String role;
  final String responsibilities;
  final List<String> permissions;
  final bool allProperties;
  final bool isActive;
  final String? fullName;
  final String? email;
  final String? phone;
  final String? propertyName;
  final List<String> accessPropertyIds;

  /// Grants must be non-empty before they override the role default, so an
  /// empty list means "behave like the role".
  List<String> get effectivePermissions => permissions.isEmpty
      ? (PermissionCatalogue.roleDefaults[role] ?? const <String>[])
      : permissions;

  bool can(String permission) => effectivePermissions.contains(permission);

  String get displayRole => StaffRoles.label(role);

  factory StaffMember.fromJson(Map<String, dynamic> json) => StaffMember(
        id: asString(json['id']),
        propertyId: asString(json['property_id']),
        userId: asString(json['user_id']),
        designation: asString(json['designation']),
        salary: asDouble(json['salary']),
        joinedOn: asDate(json['joined_on']),
        role: asString(json['role'], fallback: 'warden'),
        responsibilities: asString(json['responsibilities']),
        permissions: _strings(json['permissions']),
        allProperties: asBool(json['all_properties']),
        isActive: asBool(json['is_active']),
        fullName: asStringOrNull(json['full_name']),
        email: asStringOrNull(json['email']),
        phone: asStringOrNull(json['phone']),
        propertyName: asStringOrNull(json['property_name']),
        accessPropertyIds: _strings(json['access_property_ids']),
      );
}

class AttendanceRecord {
  const AttendanceRecord({
    required this.id,
    required this.staffId,
    required this.day,
    this.status = 'present',
    this.note = '',
  });

  final String id;
  final String staffId;
  final DateTime day;
  final String status;
  final String note;

  factory AttendanceRecord.fromJson(Map<String, dynamic> json) => AttendanceRecord(
        id: asString(json['id']),
        staffId: asString(json['staff_id']),
        day: asDate(json['day']),
        status: asString(json['status']),
        note: asString(json['note']),
      );
}

class MealResponse {
  const MealResponse({
    required this.id,
    required this.mealId,
    required this.tenantId,
    required this.updatedAt,
    this.status = 'joining',
    this.note = '',
    this.tenantName,
  });

  final String id;
  final String mealId;
  final String tenantId;
  final String status;
  final String note;
  final DateTime updatedAt;
  final String? tenantName;

  bool get isJoining => status == 'joining';

  factory MealResponse.fromJson(Map<String, dynamic> json) => MealResponse(
        id: asString(json['id']),
        mealId: asString(json['meal_id']),
        tenantId: asString(json['tenant_id']),
        status: asString(json['status']),
        note: asString(json['note']),
        updatedAt: asDate(json['updated_at']),
        tenantName: asStringOrNull(json['tenant_name']),
      );
}

class MealPlan {
  const MealPlan({
    required this.id,
    required this.propertyId,
    required this.servedOn,
    required this.title,
    required this.createdAt,
    this.mealType = 'lunch',
    this.menu = '',
    this.notes = '',
    this.servesAt = '',
    this.rsvpDeadline,
    this.isPublished = true,
    this.joiningCount = 0,
    this.skippingCount = 0,
    this.totalTenants = 0,
    this.myResponse,
  });

  final String id;
  final String propertyId;
  final DateTime servedOn;
  final String mealType;
  final String title;
  final String menu;
  final String notes;
  final String servesAt;
  final DateTime? rsvpDeadline;
  final bool isPublished;
  final DateTime createdAt;
  final int joiningCount;
  final int skippingCount;
  final int totalTenants;
  final MealResponse? myResponse;

  int get noResponseCount {
    final pending = totalTenants - joiningCount - skippingCount;
    return pending > 0 ? pending : 0;
  }

  bool get rsvpClosed {
    final deadline = rsvpDeadline;
    return deadline != null && DateTime.now().isAfter(deadline);
  }

  factory MealPlan.fromJson(Map<String, dynamic> json) => MealPlan(
        id: asString(json['id']),
        propertyId: asString(json['property_id']),
        servedOn: asDate(json['served_on']),
        mealType: asString(json['meal_type']),
        title: asString(json['title']),
        menu: asString(json['menu']),
        notes: asString(json['notes']),
        servesAt: asString(json['serves_at']),
        rsvpDeadline: asDateOrNull(json['rsvp_deadline']),
        isPublished: asBool(json['is_published']),
        createdAt: asDate(json['created_at']),
        joiningCount: asInt(json['joining_count']),
        skippingCount: asInt(json['skipping_count']),
        totalTenants: asInt(json['total_tenants']),
        myResponse: json['my_response'] == null
            ? null
            : MealResponse.fromJson(asMap(json['my_response'])),
      );
}

class MealHeadcount {
  const MealHeadcount({
    required this.mealId,
    required this.mealType,
    required this.title,
    this.servesAt = '',
    this.joining = 0,
    this.skipping = 0,
    this.noResponse = 0,
  });

  final String mealId;
  final String mealType;
  final String title;
  final String servesAt;
  final int joining;
  final int skipping;
  final int noResponse;

  factory MealHeadcount.fromJson(Map<String, dynamic> json) => MealHeadcount(
        mealId: asString(json['meal_id']),
        mealType: asString(json['meal_type']),
        title: asString(json['title']),
        servesAt: asString(json['serves_at']),
        joining: asInt(json['joining']),
        skipping: asInt(json['skipping']),
        noResponse: asInt(json['no_response']),
      );
}

List<String> _strings(Object? value) {
  if (value is! List) return const [];
  return value.whereType<String>().toList(growable: false);
}
