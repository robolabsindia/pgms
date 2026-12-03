import 'json.dart';

class TrendPoint {
  const TrendPoint({required this.label, required this.value});

  final String label;
  final double value;

  factory TrendPoint.fromJson(Map<String, dynamic> json) => TrendPoint(
        label: asString(json['label']),
        value: asDouble(json['value']),
      );
}

class DashboardKpis {
  const DashboardKpis({
    this.totalBeds = 0,
    this.occupiedBeds = 0,
    this.vacantBeds = 0,
    this.occupancyRate = 0,
    this.activeTenants = 0,
    this.monthlyRevenue = 0,
    this.collectedThisMonth = 0,
    this.outstandingDues = 0,
    this.openTickets = 0,
    this.monthlyExpenses = 0,
    this.netProfit = 0,
  });

  final int totalBeds;
  final int occupiedBeds;
  final int vacantBeds;
  final double occupancyRate;
  final int activeTenants;
  final double monthlyRevenue;
  final double collectedThisMonth;
  final double outstandingDues;
  final int openTickets;
  final double monthlyExpenses;
  final double netProfit;

  factory DashboardKpis.fromJson(Map<String, dynamic> json) => DashboardKpis(
        totalBeds: asInt(json['total_beds']),
        occupiedBeds: asInt(json['occupied_beds']),
        vacantBeds: asInt(json['vacant_beds']),
        occupancyRate: asDouble(json['occupancy_rate']),
        activeTenants: asInt(json['active_tenants']),
        monthlyRevenue: asDouble(json['monthly_revenue']),
        collectedThisMonth: asDouble(json['collected_this_month']),
        outstandingDues: asDouble(json['outstanding_dues']),
        openTickets: asInt(json['open_tickets']),
        monthlyExpenses: asDouble(json['monthly_expenses']),
        netProfit: asDouble(json['net_profit']),
      );
}

class PropertyBreakdown {
  const PropertyBreakdown({
    required this.propertyId,
    required this.name,
    this.beds = 0,
    this.occupied = 0,
    this.occupancyRate = 0,
    this.monthlyRevenue = 0,
  });

  final String propertyId;
  final String name;
  final int beds;
  final int occupied;
  final double occupancyRate;
  final double monthlyRevenue;

  int get vacant => beds - occupied;

  factory PropertyBreakdown.fromJson(Map<String, dynamic> json) => PropertyBreakdown(
        propertyId: asString(json['property_id']),
        name: asString(json['name']),
        beds: asInt(json['beds']),
        occupied: asInt(json['occupied']),
        occupancyRate: asDouble(json['occupancy_rate']),
        monthlyRevenue: asDouble(json['monthly_revenue']),
      );
}

class DashboardExtras {
  const DashboardExtras({
    this.totalProperties = 0,
    this.totalRooms = 0,
    this.totalBeds = 0,
    this.reservedBeds = 0,
    this.maintenanceBeds = 0,
    this.pendingRent = 0,
    this.overdueRent = 0,
    this.securityDeposits = 0,
    this.upcomingMoveIns = 0,
    this.upcomingMoveOuts = 0,
    this.openComplaints = 0,
    this.complaintsThisMonth = 0,
    this.maintenanceCostThisMonth = 0,
  });

  final int totalProperties;
  final int totalRooms;
  final int totalBeds;
  final int reservedBeds;
  final int maintenanceBeds;
  final double pendingRent;
  final double overdueRent;
  final double securityDeposits;
  final int upcomingMoveIns;
  final int upcomingMoveOuts;
  final int openComplaints;
  final int complaintsThisMonth;
  final double maintenanceCostThisMonth;

  factory DashboardExtras.fromJson(Map<String, dynamic> json) => DashboardExtras(
        totalProperties: asInt(json['total_properties']),
        totalRooms: asInt(json['total_rooms']),
        totalBeds: asInt(json['total_beds']),
        reservedBeds: asInt(json['reserved_beds']),
        maintenanceBeds: asInt(json['maintenance_beds']),
        pendingRent: asDouble(json['pending_rent']),
        overdueRent: asDouble(json['overdue_rent']),
        securityDeposits: asDouble(json['security_deposits']),
        upcomingMoveIns: asInt(json['upcoming_move_ins']),
        upcomingMoveOuts: asInt(json['upcoming_move_outs']),
        openComplaints: asInt(json['open_complaints']),
        complaintsThisMonth: asInt(json['complaints_this_month']),
        maintenanceCostThisMonth: asDouble(json['maintenance_cost_this_month']),
      );
}

class Dashboard {
  const Dashboard({
    required this.kpis,
    this.extras = const DashboardExtras(),
    this.occupancyTrend = const [],
    this.revenueTrend = const [],
    this.revenueForecast = const [],
    this.duesAging = const [],
    this.churnReasons = const [],
    this.propertyBreakdown = const [],
  });

  final DashboardKpis kpis;
  final DashboardExtras extras;
  final List<TrendPoint> occupancyTrend;
  final List<TrendPoint> revenueTrend;
  final List<TrendPoint> revenueForecast;
  final List<TrendPoint> duesAging;
  final List<TrendPoint> churnReasons;
  final List<PropertyBreakdown> propertyBreakdown;

  factory Dashboard.fromJson(Map<String, dynamic> json) => Dashboard(
        kpis: DashboardKpis.fromJson(asMap(json['kpis'])),
        extras: DashboardExtras.fromJson(asMap(json['extras'])),
        occupancyTrend: asList(json['occupancy_trend'], TrendPoint.fromJson),
        revenueTrend: asList(json['revenue_trend'], TrendPoint.fromJson),
        revenueForecast: asList(json['revenue_forecast'], TrendPoint.fromJson),
        duesAging: asList(json['dues_aging'], TrendPoint.fromJson),
        churnReasons: asList(json['churn_reasons'], TrendPoint.fromJson),
        propertyBreakdown: asList(json['property_breakdown'], PropertyBreakdown.fromJson),
      );
}
