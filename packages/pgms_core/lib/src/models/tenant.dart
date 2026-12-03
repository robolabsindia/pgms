import 'json.dart';

class Tenant {
  const Tenant({
    required this.id,
    required this.fullName,
    required this.email,
    this.phone = '',
    this.isActive = true,
    this.idType = '',
    this.idNumber = '',
    this.idDocumentUrl = '',
    this.photoUrl = '',
    this.permanentAddress = '',
    this.occupation = '',
    this.emergencyName = '',
    this.emergencyPhone = '',
    this.emergencyRelation = '',
    this.kycVerified = false,
    this.status = 'active',
    this.movedOutAt,
    this.activeTenancyId,
    this.propertyName,
    this.roomNumber,
    this.bedLabel,
    this.rentAmount,
  });

  final String id;
  final String fullName;
  final String email;
  final String phone;
  final bool isActive;
  final String idType;
  final String idNumber;
  final String idDocumentUrl;
  final String photoUrl;
  final String permanentAddress;
  final String occupation;
  final String emergencyName;
  final String emergencyPhone;
  final String emergencyRelation;
  final bool kycVerified;
  final String status;
  final DateTime? movedOutAt;
  final String? activeTenancyId;
  final String? propertyName;
  final String? roomNumber;
  final String? bedLabel;
  final double? rentAmount;

  bool get hasActiveTenancy => activeTenancyId != null;
  bool get isMovedOut => status == 'moved_out';
  bool get isInactive => status == 'inactive';
  bool get hasEmergencyContact => emergencyName.isNotEmpty || emergencyPhone.isNotEmpty;

  String get locationLabel {
    if (roomNumber == null) return 'Unassigned';
    final bed = bedLabel == null ? '' : ' · $bedLabel';
    return 'Room $roomNumber$bed';
  }

  String get initials {
    final parts = fullName.trim().split(RegExp(r'\s+')).where((p) => p.isNotEmpty).toList();
    if (parts.isEmpty) return '?';
    if (parts.length == 1) return parts.first.substring(0, 1).toUpperCase();
    return (parts.first.substring(0, 1) + parts.last.substring(0, 1)).toUpperCase();
  }

  factory Tenant.fromJson(Map<String, dynamic> json) => Tenant(
        id: asString(json['id']),
        fullName: asString(json['full_name']),
        email: asString(json['email']),
        phone: asString(json['phone']),
        isActive: asBool(json['is_active']),
        idType: asString(json['id_type']),
        idNumber: asString(json['id_number']),
        idDocumentUrl: asString(json['id_document_url']),
        photoUrl: asString(json['photo_url']),
        permanentAddress: asString(json['permanent_address']),
        occupation: asString(json['occupation']),
        emergencyName: asString(json['emergency_name']),
        emergencyPhone: asString(json['emergency_phone']),
        emergencyRelation: asString(json['emergency_relation']),
        kycVerified: asBool(json['kyc_verified']),
        status: asString(json['status'], fallback: 'active'),
        movedOutAt: asDateOrNull(json['moved_out_at']),
        activeTenancyId: asStringOrNull(json['active_tenancy_id']),
        propertyName: asStringOrNull(json['property_name']),
        roomNumber: asStringOrNull(json['room_number']),
        bedLabel: asStringOrNull(json['bed_label']),
        rentAmount: json['rent_amount'] == null ? null : asDouble(json['rent_amount']),
      );
}

class Tenancy {
  const Tenancy({
    required this.id,
    required this.propertyId,
    required this.bedId,
    required this.tenantId,
    required this.rentAmount,
    required this.startDate,
    this.depositAmount = 0,
    this.endDate,
    this.status = 'active',
    this.moveOutReason = '',
    this.expectedMoveOutDate,
    this.noticeGivenOn,
    this.checkedInAt,
    this.checkedOutAt,
    this.exitReason = '',
    this.exitNotes = '',
    this.tenantName,
    this.roomNumber,
    this.bedLabel,
  });

  final String id;
  final String propertyId;
  final String bedId;
  final String tenantId;
  final double rentAmount;
  final double depositAmount;
  final DateTime startDate;
  final DateTime? endDate;
  final String status;
  final String moveOutReason;
  final DateTime? expectedMoveOutDate;
  final DateTime? noticeGivenOn;
  final DateTime? checkedInAt;
  final DateTime? checkedOutAt;
  final String exitReason;
  final String exitNotes;
  final String? tenantName;
  final String? roomNumber;
  final String? bedLabel;

  bool get isActive => status == 'active' || status == 'notice';
  bool get isOnNotice => status == 'notice';

  String get locationLabel {
    if (roomNumber == null) return 'Unassigned';
    final bed = bedLabel == null || bedLabel!.isEmpty ? '' : ' · Bed $bedLabel';
    return 'Room $roomNumber$bed';
  }

  bool get isClosed => status == 'ended' || status == 'cancelled';
  bool get hasCheckedIn => checkedInAt != null;

  factory Tenancy.fromJson(Map<String, dynamic> json) => Tenancy(
        id: asString(json['id']),
        propertyId: asString(json['property_id']),
        bedId: asString(json['bed_id']),
        tenantId: asString(json['tenant_id']),
        rentAmount: asDouble(json['rent_amount']),
        depositAmount: asDouble(json['deposit_amount']),
        startDate: asDate(json['start_date']),
        endDate: asDateOrNull(json['end_date']),
        status: asString(json['status']),
        moveOutReason: asString(json['move_out_reason']),
        expectedMoveOutDate: asDateOrNull(json['expected_move_out_date']),
        noticeGivenOn: asDateOrNull(json['notice_given_on']),
        checkedInAt: asDateOrNull(json['checked_in_at']),
        checkedOutAt: asDateOrNull(json['checked_out_at']),
        exitReason: asString(json['exit_reason']),
        exitNotes: asString(json['exit_notes']),
        tenantName: asStringOrNull(json['tenant_name']),
        roomNumber: asStringOrNull(json['room_number']),
        bedLabel: asStringOrNull(json['bed_label']),
      );
}


class Admission {
  const Admission({
    required this.id,
    required this.tenancyId,
    required this.tenantId,
    required this.propertyId,
    required this.bedId,
    required this.admissionNumber,
    required this.moveInDate,
    this.rentAmount = 0,
    this.depositAmount = 0,
    this.depositPaid = 0,
    this.notes = '',
    this.status = 'active',
    this.createdBy,
    this.createdAt,
    this.tenantName,
    this.roomNumber,
    this.bedLabel,
  });

  final String id;
  final String tenancyId;
  final String tenantId;
  final String propertyId;
  final String bedId;
  final String admissionNumber;
  final DateTime moveInDate;
  final double rentAmount;
  final double depositAmount;
  final double depositPaid;
  final String notes;
  final String status;
  final String? createdBy;
  final DateTime? createdAt;
  final String? tenantName;
  final String? roomNumber;
  final String? bedLabel;

  bool get isActive => status == 'active';
  double get depositBalance => (depositAmount - depositPaid).clamp(0, double.infinity);

  factory Admission.fromJson(Map<String, dynamic> json) => Admission(
        id: asString(json['id']),
        tenancyId: asString(json['tenancy_id']),
        tenantId: asString(json['tenant_id']),
        propertyId: asString(json['property_id']),
        bedId: asString(json['bed_id']),
        admissionNumber: asString(json['admission_number']),
        moveInDate: asDate(json['move_in_date']),
        rentAmount: asDouble(json['rent_amount']),
        depositAmount: asDouble(json['deposit_amount']),
        depositPaid: asDouble(json['deposit_paid']),
        notes: asString(json['notes']),
        status: asString(json['status'], fallback: 'active'),
        createdBy: asStringOrNull(json['created_by']),
        createdAt: asDateOrNull(json['created_at']),
        tenantName: asStringOrNull(json['tenant_name']),
        roomNumber: asStringOrNull(json['room_number']),
        bedLabel: asStringOrNull(json['bed_label']),
      );
}

class TenancyTransfer {
  const TenancyTransfer({
    required this.id,
    required this.tenancyId,
    required this.toBedId,
    required this.effectiveDate,
    this.fromBedId,
    this.reason = '',
    this.rentBefore = 0,
    this.rentAfter = 0,
    this.createdBy,
    this.createdAt,
    this.fromBedLabel,
    this.toBedLabel,
  });

  final String id;
  final String tenancyId;
  final String? fromBedId;
  final String toBedId;
  final DateTime effectiveDate;
  final String reason;
  final double rentBefore;
  final double rentAfter;
  final String? createdBy;
  final DateTime? createdAt;
  final String? fromBedLabel;
  final String? toBedLabel;

  factory TenancyTransfer.fromJson(Map<String, dynamic> json) => TenancyTransfer(
        id: asString(json['id']),
        tenancyId: asString(json['tenancy_id']),
        fromBedId: asStringOrNull(json['from_bed_id']),
        toBedId: asString(json['to_bed_id']),
        effectiveDate: asDate(json['effective_date']),
        reason: asString(json['reason']),
        rentBefore: asDouble(json['rent_before']),
        rentAfter: asDouble(json['rent_after']),
        createdBy: asStringOrNull(json['created_by']),
        createdAt: asDateOrNull(json['created_at']),
        fromBedLabel: asStringOrNull(json['from_bed_label']),
        toBedLabel: asStringOrNull(json['to_bed_label']),
      );
}

class TenancyEvent {
  const TenancyEvent({
    required this.id,
    required this.tenancyId,
    required this.kind,
    required this.occurredAt,
    this.payload = const {},
    this.actorId,
  });

  final String id;
  final String tenancyId;
  final String kind;
  final DateTime occurredAt;
  final Map<String, dynamic> payload;
  final String? actorId;

  factory TenancyEvent.fromJson(Map<String, dynamic> json) => TenancyEvent(
        id: asString(json['id']),
        tenancyId: asString(json['tenancy_id']),
        kind: asString(json['kind']),
        occurredAt: asDate(json['occurred_at']),
        payload: asMap(json['payload']),
        actorId: asStringOrNull(json['actor_id']),
      );
}

class AvailableBed {
  const AvailableBed({
    required this.bedId,
    required this.bedCode,
    required this.bedLabel,
    required this.status,
    required this.roomId,
    required this.roomNumber,
    required this.roomCode,
    required this.occupancyType,
    required this.rent,
    this.buildingId,
    this.buildingName,
  });

  final String bedId;
  final String bedCode;
  final String bedLabel;
  final String status;
  final String roomId;
  final String roomNumber;
  final String roomCode;
  final String occupancyType;
  final double rent;
  final String? buildingId;
  final String? buildingName;

  String get locationLabel {
    final building = buildingName == null || buildingName!.isEmpty ? '' : '$buildingName · ';
    return '$building Room $roomNumber · Bed $bedLabel';
  }

  factory AvailableBed.fromJson(Map<String, dynamic> json) => AvailableBed(
        bedId: asString(json['bed_id']),
        bedCode: asString(json['bed_code']),
        bedLabel: asString(json['bed_label']),
        status: asString(json['status']),
        roomId: asString(json['room_id']),
        roomNumber: asString(json['room_number']),
        roomCode: asString(json['room_code']),
        occupancyType: asString(json['occupancy_type']),
        rent: asDouble(json['rent']),
        buildingId: asStringOrNull(json['building_id']),
        buildingName: asStringOrNull(json['building_name']),
      );
}
