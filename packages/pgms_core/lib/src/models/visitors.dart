import 'json.dart';

class Visitor {
  const Visitor({
    required this.id,
    required this.orgId,
    required this.propertyId,
    required this.fullName,
    required this.status,
    required this.createdAt,
    this.tenantId,
    this.phone = '',
    this.relation = '',
    this.purpose = '',
    this.idType = '',
    this.idNumber = '',
    this.photoUrl = '',
    this.vehicleNo = '',
    this.badgeNo = '',
    this.isBlacklisted = false,
    this.expectedAt,
    this.checkedInAt,
    this.checkedOutAt,
    this.notes = '',
    this.propertyName,
    this.tenantName,
    this.tenantRoom,
  });

  final String id;
  final String orgId;
  final String propertyId;
  final String? tenantId;
  final String fullName;
  final String phone;
  final String relation;
  final String purpose;
  final String idType;
  final String idNumber;
  final String photoUrl;
  final String vehicleNo;
  final String badgeNo;
  final bool isBlacklisted;
  final String status;
  final DateTime? expectedAt;
  final DateTime? checkedInAt;
  final DateTime? checkedOutAt;
  final String notes;
  final DateTime createdAt;
  final String? propertyName;
  final String? tenantName;
  final String? tenantRoom;

  bool get isExpected => status == 'expected';
  bool get isOnSite => status == 'checked_in';
  bool get isCheckedOut => status == 'checked_out';
  bool get isDenied => status == 'denied';
  bool get isCancelled => status == 'cancelled';
  bool get isOpen => isExpected || isOnSite;

  bool get hasVehicle => vehicleNo.trim().isNotEmpty;
  bool get hasIdProof => idType.trim().isNotEmpty || idNumber.trim().isNotEmpty;

  String get statusLabel => switch (status) {
        'expected' => 'Expected',
        'checked_in' => 'On site',
        'checked_out' => 'Checked out',
        'denied' => 'Denied',
        'cancelled' => 'Cancelled',
        _ => 'Unknown',
      };

  /// How long the visitor stayed, or has been on site so far.
  String durationLabel({DateTime? now}) {
    final start = checkedInAt;
    if (start == null) return '—';
    final end = checkedOutAt ?? now ?? DateTime.now();
    final span = end.difference(start);
    if (span.inMinutes < 1) return 'under a minute';
    if (span.inMinutes < 60) return '${span.inMinutes} min';
    final hours = span.inHours;
    final minutes = span.inMinutes % 60;
    if (hours < 24) {
      return minutes == 0 ? '${hours}h' : '${hours}h ${minutes}m';
    }
    final days = span.inDays;
    final remHours = hours % 24;
    return remHours == 0 ? '${days}d' : '${days}d ${remHours}h';
  }

  String get visitorTypeLabel {
    if (relation.trim().isEmpty) return 'Visitor';
    return relation[0].toUpperCase() + relation.substring(1);
  }

  factory Visitor.fromJson(Map<String, dynamic> json) => Visitor(
        id: asString(json['id']),
        orgId: asString(json['org_id']),
        propertyId: asString(json['property_id']),
        tenantId: asStringOrNull(json['tenant_id']),
        fullName: asString(json['full_name']),
        phone: asString(json['phone']),
        relation: asString(json['relation']),
        purpose: asString(json['purpose']),
        idType: asString(json['id_type']),
        idNumber: asString(json['id_number']),
        photoUrl: asString(json['photo_url']),
        vehicleNo: asString(json['vehicle_no']),
        badgeNo: asString(json['badge_no']),
        isBlacklisted: asBool(json['is_blacklisted']),
        status: asString(json['status'], fallback: 'expected'),
        expectedAt: asDateOrNull(json['expected_at']),
        checkedInAt: asDateOrNull(json['checked_in_at']),
        checkedOutAt: asDateOrNull(json['checked_out_at']),
        notes: asString(json['notes']),
        createdAt: asDate(json['created_at']),
        propertyName: asStringOrNull(json['property_name']),
        tenantName: asStringOrNull(json['tenant_name']),
        tenantRoom: asStringOrNull(json['tenant_room']),
      );
}

class VisitorLog {
  const VisitorLog({
    required this.id,
    required this.visitorId,
    required this.action,
    required this.createdAt,
    this.note = '',
    this.actorId,
    this.actorName,
  });

  final String id;
  final String visitorId;
  final String action;
  final String note;
  final String? actorId;
  final String? actorName;
  final DateTime createdAt;

  String get actionLabel => switch (action) {
        'registered' => 'Registered',
        'checked_in' => 'Checked in',
        'checked_out' => 'Checked out',
        'denied' => 'Denied entry',
        'cancelled' => 'Cancelled',
        'updated' => 'Details updated',
        _ => action.isEmpty ? 'Update' : action[0].toUpperCase() + action.substring(1),
      };

  factory VisitorLog.fromJson(Map<String, dynamic> json) => VisitorLog(
        id: asString(json['id']),
        visitorId: asString(json['visitor_id']),
        action: asString(json['action']),
        note: asString(json['note']),
        actorId: asStringOrNull(json['actor_id']),
        actorName: asStringOrNull(json['actor_name']),
        createdAt: asDate(json['created_at']),
      );
}

class VisitorStats {
  const VisitorStats({
    this.propertyId,
    this.onSite = 0,
    this.expectedToday = 0,
    this.checkedOutToday = 0,
    this.total = 0,
  });

  final String? propertyId;
  final int onSite;
  final int expectedToday;
  final int checkedOutToday;
  final int total;

  factory VisitorStats.fromJson(Map<String, dynamic> json) => VisitorStats(
        propertyId: asStringOrNull(json['property_id']),
        onSite: asInt(json['on_site']),
        expectedToday: asInt(json['expected_today']),
        checkedOutToday: asInt(json['checked_out_today']),
        total: asInt(json['total']),
      );
}
