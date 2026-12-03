import 'package:pgms_core/pgms_core.dart';


// ---------------------------------------------------------------------------
// Occupancy
// ---------------------------------------------------------------------------

class OccupancySummary {
  const OccupancySummary({
    this.properties = 0,
    this.rooms = 0,
    this.beds = 0,
    this.occupied = 0,
    this.vacant = 0,
    this.reserved = 0,
    this.maintenance = 0,
    this.occupancyRate = 0,
  });

  final int properties;
  final int rooms;
  final int beds;
  final int occupied;
  final int vacant;
  final int reserved;
  final int maintenance;
  final double occupancyRate;

  factory OccupancySummary.fromJson(Map<String, dynamic> json) => OccupancySummary(
        properties: asInt(json['properties']),
        rooms: asInt(json['rooms']),
        beds: asInt(json['beds']),
        occupied: asInt(json['occupied']),
        vacant: asInt(json['vacant']),
        reserved: asInt(json['reserved']),
        maintenance: asInt(json['maintenance']),
        occupancyRate: asDouble(json['occupancy_rate']),
      );
}

/// One row of the occupancy report. The backend emits the same shape at
/// property, building and room granularity; the identity fields that do not
/// apply to a given level simply come back null.
class OccupancyBucket {
  const OccupancyBucket({
    this.propertyId,
    this.propertyName,
    this.buildingId,
    this.buildingName,
    this.roomId,
    this.room,
    this.floor,
    this.baseRent,
    this.rooms = 0,
    this.beds = 0,
    this.occupied = 0,
    this.vacant = 0,
    this.reserved = 0,
    this.maintenance = 0,
    this.occupancyRate = 0,
  });

  final String? propertyId;
  final String? propertyName;
  final String? buildingId;
  final String? buildingName;
  final String? roomId;
  final String? room;
  final int? floor;
  final double? baseRent;
  final int rooms;
  final int beds;
  final int occupied;
  final int vacant;
  final int reserved;
  final int maintenance;
  final double occupancyRate;

  /// Human label for the level this bucket sits at.
  String get label {
    if (room != null) return 'Room $room';
    if (buildingName != null && buildingName!.isNotEmpty) return buildingName!;
    if (propertyName != null && propertyName!.isNotEmpty) return propertyName!;
    return '—';
  }

  factory OccupancyBucket.fromJson(Map<String, dynamic> json) => OccupancyBucket(
        propertyId: asStringOrNull(json['property_id']),
        propertyName: asStringOrNull(json['property_name']),
        buildingId: asStringOrNull(json['building_id']),
        buildingName: asStringOrNull(json['building_name']),
        roomId: asStringOrNull(json['room_id']),
        room: asStringOrNull(json['room']),
        floor: json['floor'] == null ? null : asInt(json['floor']),
        baseRent: json['base_rent'] == null ? null : asDouble(json['base_rent']),
        rooms: asInt(json['rooms']),
        beds: asInt(json['beds']),
        occupied: asInt(json['occupied']),
        vacant: asInt(json['vacant']),
        reserved: asInt(json['reserved']),
        maintenance: asInt(json['maintenance']),
        occupancyRate: asDouble(json['occupancy_rate']),
      );
}

class OccupancyReport {
  const OccupancyReport({
    required this.summary,
    this.byProperty = const [],
    this.byBuilding = const [],
    this.byRoom = const [],
    this.statusMix = const [],
  });

  final OccupancySummary summary;
  final List<OccupancyBucket> byProperty;
  final List<OccupancyBucket> byBuilding;
  final List<OccupancyBucket> byRoom;
  final List<TrendPoint> statusMix;

  factory OccupancyReport.fromJson(Map<String, dynamic> json) => OccupancyReport(
        summary: OccupancySummary.fromJson(asMap(json['summary'])),
        byProperty: asList(json['by_property'], OccupancyBucket.fromJson),
        byBuilding: asList(json['by_building'], OccupancyBucket.fromJson),
        byRoom: asList(json['by_room'], OccupancyBucket.fromJson),
        statusMix: asList(json['status_mix'], TrendPoint.fromJson),
      );
}

// ---------------------------------------------------------------------------
// Payments
// ---------------------------------------------------------------------------

class OverdueInvoice {
  const OverdueInvoice({
    required this.invoiceId,
    required this.period,
    required this.dueDate,
    this.total = 0,
    this.amountPaid = 0,
    this.balance = 0,
    this.daysOverdue = 0,
    this.status = 'issued',
  });

  final String invoiceId;
  final String period;
  final DateTime dueDate;
  final double total;
  final double amountPaid;
  final double balance;
  final int daysOverdue;
  final String status;

  factory OverdueInvoice.fromJson(Map<String, dynamic> json) => OverdueInvoice(
        invoiceId: asString(json['invoice_id']),
        period: asString(json['period']),
        dueDate: asDate(json['due_date']),
        total: asDouble(json['total']),
        amountPaid: asDouble(json['amount_paid']),
        balance: asDouble(json['balance']),
        daysOverdue: asInt(json['days_overdue']),
        status: asString(json['status']),
      );
}

/// One month in the 6-month collection trend.
class CollectionPoint {
  const CollectionPoint({
    required this.label,
    this.invoiced = 0,
    this.collected = 0,
  });

  final String label;
  final double invoiced;
  final double collected;

  double get outstanding => invoiced - collected;

  double get rate => invoiced == 0 ? 0 : collected / invoiced * 100;

  factory CollectionPoint.fromJson(Map<String, dynamic> json) => CollectionPoint(
        label: asString(json['label']),
        invoiced: asDouble(json['invoiced']),
        collected: asDouble(json['collected']),
      );
}

class PaymentsReport {
  const PaymentsReport({
    required this.period,
    this.propertyId,
    this.invoiced = 0,
    this.collected = 0,
    this.outstanding = 0,
    this.collectionRate = 0,
    this.invoiceCount = 0,
    this.paymentCount = 0,
    this.byMethod = const [],
    this.byStatus = const [],
    this.overdue = const [],
    this.trend = const [],
  });

  final String period;
  final String? propertyId;
  final double invoiced;
  final double collected;
  final double outstanding;
  final double collectionRate;
  final int invoiceCount;
  final int paymentCount;
  final List<TrendPoint> byMethod;
  final List<TrendPoint> byStatus;
  final List<OverdueInvoice> overdue;
  final List<CollectionPoint> trend;

  factory PaymentsReport.fromJson(Map<String, dynamic> json) => PaymentsReport(
        period: asString(json['period']),
        propertyId: asStringOrNull(json['property_id']),
        invoiced: asDouble(json['invoiced']),
        collected: asDouble(json['collected']),
        outstanding: asDouble(json['outstanding']),
        collectionRate: asDouble(json['collection_rate']),
        invoiceCount: asInt(json['invoice_count']),
        paymentCount: asInt(json['payment_count']),
        byMethod: asList(json['by_method'], TrendPoint.fromJson),
        byStatus: asList(json['by_status'], TrendPoint.fromJson),
        overdue: asList(json['overdue'], OverdueInvoice.fromJson),
        trend: asList(json['trend'], CollectionPoint.fromJson),
      );
}

// ---------------------------------------------------------------------------
// Tenants
// ---------------------------------------------------------------------------

class TenantReportRow {
  const TenantReportRow({
    required this.tenancyId,
    required this.tenantId,
    required this.startDate,
    this.tenantName = '',
    this.email = '',
    this.phone = '',
    this.propertyName = '',
    this.rentAmount = 0,
    this.depositAmount = 0,
    this.endDate,
    this.expectedMoveOutDate,
    this.status = 'active',
    this.kycVerified = false,
    this.moveOutReason = '',
  });

  final String tenancyId;
  final String tenantId;
  final String tenantName;
  final String email;
  final String phone;
  final String propertyName;
  final double rentAmount;
  final double depositAmount;
  final DateTime startDate;
  final DateTime? endDate;
  final DateTime? expectedMoveOutDate;
  final String status;
  final bool kycVerified;
  final String moveOutReason;

  bool get isActive => status == 'active';

  /// Whole days the tenant has stayed (or stayed, if they have moved out).
  int get stayDays => ((endDate ?? DateTime.now()).difference(startDate).inHours / 24).round();

  factory TenantReportRow.fromJson(Map<String, dynamic> json) => TenantReportRow(
        tenancyId: asString(json['tenancy_id']),
        tenantId: asString(json['tenant_id']),
        tenantName: asString(json['tenant_name']),
        email: asString(json['email']),
        phone: asString(json['phone']),
        propertyName: asString(json['property_name']),
        rentAmount: asDouble(json['rent_amount']),
        depositAmount: asDouble(json['deposit_amount']),
        startDate: asDate(json['start_date']),
        endDate: asDateOrNull(json['end_date']),
        expectedMoveOutDate: asDateOrNull(json['expected_move_out_date']),
        status: asString(json['status']),
        kycVerified: asBool(json['kyc_verified']),
        moveOutReason: asString(json['move_out_reason']),
      );
}

class TenantReportSummary {
  const TenantReportSummary({
    this.activeTenants = 0,
    this.endedTenancies = 0,
    this.totalTenancies = 0,
    this.moveInsThisMonth = 0,
    this.moveOutsThisMonth = 0,
    this.upcomingMoveIns = 0,
    this.upcomingMoveOuts = 0,
    this.averageRent = 0,
    this.averageStayDays = 0,
    this.depositsHeld = 0,
    this.kycPending = 0,
  });

  final int activeTenants;
  final int endedTenancies;
  final int totalTenancies;
  final int moveInsThisMonth;
  final int moveOutsThisMonth;
  final int upcomingMoveIns;
  final int upcomingMoveOuts;
  final double averageRent;
  final double averageStayDays;
  final double depositsHeld;
  final int kycPending;

  factory TenantReportSummary.fromJson(Map<String, dynamic> json) => TenantReportSummary(
        activeTenants: asInt(json['active_tenants']),
        endedTenancies: asInt(json['ended_tenancies']),
        totalTenancies: asInt(json['total_tenancies']),
        moveInsThisMonth: asInt(json['move_ins_this_month']),
        moveOutsThisMonth: asInt(json['move_outs_this_month']),
        upcomingMoveIns: asInt(json['upcoming_move_ins']),
        upcomingMoveOuts: asInt(json['upcoming_move_outs']),
        averageRent: asDouble(json['average_rent']),
        averageStayDays: asDouble(json['average_stay_days']),
        depositsHeld: asDouble(json['deposits_held']),
        kycPending: asInt(json['kyc_pending']),
      );
}

class TenantsReport {
  const TenantsReport({
    required this.summary,
    this.statusMix = const [],
    this.churnReasons = const [],
    this.activeTenancies = const [],
    this.upcomingMoveOuts = const [],
    this.recentMoveOuts = const [],
  });

  final TenantReportSummary summary;
  final List<TrendPoint> statusMix;
  final List<TrendPoint> churnReasons;
  final List<TenantReportRow> activeTenancies;
  final List<TenantReportRow> upcomingMoveOuts;
  final List<TenantReportRow> recentMoveOuts;

  factory TenantsReport.fromJson(Map<String, dynamic> json) => TenantsReport(
        summary: TenantReportSummary.fromJson(asMap(json['summary'])),
        statusMix: asList(json['status_mix'], TrendPoint.fromJson),
        churnReasons: asList(json['churn_reasons'], TrendPoint.fromJson),
        activeTenancies: asList(json['active_tenancies'], TenantReportRow.fromJson),
        upcomingMoveOuts: asList(json['upcoming_move_outs'], TenantReportRow.fromJson),
        recentMoveOuts: asList(json['recent_move_outs'], TenantReportRow.fromJson),
      );
}
