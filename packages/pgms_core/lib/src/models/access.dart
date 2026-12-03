import 'json.dart';

/// Capability tokens the backend understands, mirrored for UI gating.
List<String> _strings(Object? value) {
  if (value is! List) return const [];
  return value.whereType<String>().toList(growable: false);
}

class PermissionCatalogue {
  const PermissionCatalogue._();

  static const all = <String>[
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
  ];

  static String label(String key) => switch (key) {
        'tenants.manage' => 'Tenants & admissions',
        'properties.manage' => 'Buildings, rooms & beds',
        'rent.manage' => 'Rent, payments & deposits',
        'expenses.manage' => 'Expenses & bills',
        'maintenance.manage' => 'Maintenance & complaints',
        'visitors.manage' => 'Visitor desk',
        'notices.manage' => 'Notices & announcements',
        'staff.manage' => 'Staff management',
        'reports.view' => 'Dashboard & reports',
        'settings.manage' => 'PG rules & settings',
        _ => key,
      };

  static String describe(String key) => switch (key) {
        'tenants.manage' => 'Add and edit tenants, admissions and move-outs',
        'properties.manage' => 'Buildings, floors, rooms and beds',
        'rent.manage' => 'Rent rules, invoices, payments and deposits',
        'expenses.manage' => 'Expenses, bills and utilities',
        'maintenance.manage' => 'Complaints, activities and costs',
        'visitors.manage' => 'Visitor check-in and check-out',
        'notices.manage' => 'Notices and staff notifications',
        'staff.manage' => 'Add and edit staff members',
        'reports.view' => 'Dashboard and reports',
        'settings.manage' => 'Property and PG rules',
        _ => key,
      };

  /// Default bundle for a role, matching the backend's `DEFAULT_PERMISSIONS`.
  static const roleDefaults = <String, List<String>>{
    'manager': [
      'tenants.manage',
      'properties.manage',
      'rent.manage',
      'expenses.manage',
      'maintenance.manage',
      'visitors.manage',
      'notices.manage',
      'reports.view',
    ],
    'staff': ['maintenance.manage', 'visitors.manage'],
    'tenant': [],
  };
}

/// Staff roles a warden profile can hold.
class StaffRoles {
  const StaffRoles._();

  static const all = <String>['warden', 'cook', 'cleaner', 'guard', 'maintenance'];

  static String label(String key) => switch (key) {
        'warden' => 'Warden',
        'cook' => 'Cook',
        'cleaner' => 'Cleaner',
        'guard' => 'Security guard',
        'maintenance' => 'Maintenance',
        _ => key,
      };
}

class StaffAccessGrant {
  const StaffAccessGrant({
    required this.id,
    required this.staffId,
    required this.propertyId,
    required this.grantedOn,
    this.canManage = true,
    this.note = '',
    this.propertyName,
  });

  final String id;
  final String staffId;
  final String propertyId;
  final bool canManage;
  final DateTime grantedOn;
  final String note;
  final String? propertyName;

  factory StaffAccessGrant.fromJson(Map<String, dynamic> json) => StaffAccessGrant(
        id: asString(json['id']),
        staffId: asString(json['staff_id']),
        propertyId: asString(json['property_id']),
        canManage: asBool(json['can_manage']),
        grantedOn: asDate(json['granted_on']),
        note: asString(json['note']),
        propertyName: asStringOrNull(json['property_name']),
      );
}

/// The caller's own capabilities, fetched once per session for UI gating.
class MyAccess {
  const MyAccess({
    required this.role,
    this.permissions = const [],
    this.allProperties = false,
    this.propertyIds = const [],
  });

  final String role;
  final List<String> permissions;
  final bool allProperties;
  final List<String> propertyIds;

  bool can(String permission) => permissions.contains(permission);

  bool get canManageStaff => can('staff.manage');
  bool get canViewReports => can('reports.view');
  bool get canManageSettings => can('settings.manage');

  factory MyAccess.fromJson(Map<String, dynamic> json) => MyAccess(
        role: asString(json['role']),
        permissions: _strings(json['permissions']),
        allProperties: asBool(json['all_properties']),
        propertyIds: _strings(json['property_ids']),
      );
}

class SessionInfo {
  const SessionInfo({
    required this.id,
    required this.createdAt,
    required this.lastSeenAt,
    this.ip,
    this.userAgent,
    this.revokedAt,
    this.isActive = true,
  });

  final String id;
  final String? ip;
  final String? userAgent;
  final DateTime createdAt;
  final DateTime lastSeenAt;
  final DateTime? revokedAt;
  final bool isActive;

  String get deviceLabel {
    final agent = userAgent ?? '';
    if (agent.isEmpty) return 'Unknown device';
    if (agent.contains('iPhone') || agent.contains('iPad')) return 'iOS app';
    if (agent.contains('Android')) return 'Android app';
    if (agent.contains('Macintosh')) return 'macOS';
    if (agent.contains('Windows')) return 'Windows';
    if (agent.toLowerCase().contains('dart')) return 'Dart client';
    return agent.length > 32 ? '${agent.substring(0, 32)}…' : agent;
  }

  factory SessionInfo.fromJson(Map<String, dynamic> json) => SessionInfo(
        id: asString(json['id']),
        ip: asStringOrNull(json['ip']),
        userAgent: asStringOrNull(json['user_agent']),
        createdAt: asDate(json['created_at']),
        lastSeenAt: asDate(json['last_seen_at']),
        revokedAt: asDateOrNull(json['revoked_at']),
        isActive: asBool(json['is_active']),
      );
}

class ActivityEntry {
  const ActivityEntry({
    required this.id,
    required this.action,
    required this.entityType,
    required this.createdAt,
    this.userId,
    this.entityId,
    this.ip,
    this.userAgent,
    this.actorName,
    this.before,
    this.after,
  });

  final String id;
  final String? userId;
  final String action;
  final String entityType;
  final String? entityId;
  final Map<String, dynamic>? before;
  final Map<String, dynamic>? after;
  final String? ip;
  final String? userAgent;
  final DateTime createdAt;
  final String? actorName;

  /// "Owner One updated staff" — a one-line human summary for the timeline.
  String get summary {
    final actor = actorName ?? 'Someone';
    final verb = switch (action) {
      'post' => 'created',
      'patch' || 'put' => 'updated',
      'delete' => 'deleted',
      _ => action,
    };
    return '$actor $verb ${_entityLabel(entityType)}';
  }

  IconHint get hint => switch (action) {
        'post' => IconHint.created,
        'patch' || 'put' => IconHint.updated,
        'delete' => IconHint.deleted,
        _ => IconHint.other,
      };

  static String _entityLabel(String type) {
    final clean = type.replaceAll('_', ' ');
    if (clean.isEmpty || clean == 'unknown' || clean == 'v1') return 'a record';
    return clean;
  }

  factory ActivityEntry.fromJson(Map<String, dynamic> json) => ActivityEntry(
        id: asString(json['id']),
        userId: asStringOrNull(json['user_id']),
        action: asString(json['action']),
        entityType: asString(json['entity_type']),
        entityId: asStringOrNull(json['entity_id']),
        before: json['before'] is Map ? asMap(json['before']) : null,
        after: json['after'] is Map ? asMap(json['after']) : null,
        ip: asStringOrNull(json['ip']),
        userAgent: asStringOrNull(json['user_agent']),
        createdAt: asDate(json['created_at']),
        actorName: asStringOrNull(json['actor_name']),
      );
}

/// Coarse glyph grouping so screens do not repeat icon switch-cases.
enum IconHint { created, updated, deleted, other }
