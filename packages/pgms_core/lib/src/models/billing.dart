import '../utils/formatters.dart';
import 'json.dart';

class InvoiceLine {
  const InvoiceLine({
    required this.id,
    required this.kind,
    required this.description,
    required this.amount,
  });

  final String id;
  final String kind;
  final String description;
  final double amount;

  factory InvoiceLine.fromJson(Map<String, dynamic> json) => InvoiceLine(
        id: asString(json['id']),
        kind: asString(json['kind']),
        description: asString(json['description']),
        amount: asDouble(json['amount']),
      );
}

class Payment {
  const Payment({
    required this.id,
    required this.invoiceId,
    required this.tenantId,
    required this.amount,
    required this.paidAt,
    this.method = 'mock',
    this.reference = '',
    this.status = 'success',
    this.receiptNumber = '',
  });

  final String id;
  final String invoiceId;
  final String tenantId;
  final double amount;
  final String method;
  final String reference;
  final String status;
  final String receiptNumber;
  final DateTime paidAt;

  factory Payment.fromJson(Map<String, dynamic> json) => Payment(
        id: asString(json['id']),
        invoiceId: asString(json['invoice_id']),
        tenantId: asString(json['tenant_id']),
        amount: asDouble(json['amount']),
        method: asString(json['method']),
        reference: asString(json['reference']),
        status: asString(json['status']),
        receiptNumber: asString(json['receipt_number']),
        paidAt: asDate(json['paid_at']),
      );
}

class Invoice {
  const Invoice({
    required this.id,
    required this.propertyId,
    required this.tenancyId,
    required this.tenantId,
    required this.period,
    required this.issueDate,
    required this.dueDate,
    required this.total,
    this.subtotal = 0,
    this.fineTotal = 0,
    this.discountTotal = 0,
    this.amountPaid = 0,
    this.status = 'issued',
    this.notes = '',
    this.lines = const [],
    this.payments = const [],
    this.tenantName,
    this.roomNumber,
  });

  final String id;
  final String propertyId;
  final String tenancyId;
  final String tenantId;
  final String period;
  final DateTime issueDate;
  final DateTime dueDate;
  final double subtotal;
  final double fineTotal;
  final double discountTotal;
  final double total;
  final double amountPaid;
  final String status;
  final String notes;
  final List<InvoiceLine> lines;
  final List<Payment> payments;
  final String? tenantName;
  final String? roomNumber;

  double get balance => (total - amountPaid).clamp(0, double.infinity);
  bool get isPaid => status == 'paid';
  bool get isOverdue => status == 'overdue';
  bool get isVoid => status == 'void';
  bool get isPayable => !isPaid && !isVoid && balance > 0;

  String get periodLabel {
    final parts = period.split('-');
    if (parts.length != 2) return period;
    const months = [
      'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
      'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
    ];
    final month = int.tryParse(parts[1]);
    if (month == null || month < 1 || month > 12) return period;
    return '${months[month - 1]} ${parts[0]}';
  }

  factory Invoice.fromJson(Map<String, dynamic> json) => Invoice(
        id: asString(json['id']),
        propertyId: asString(json['property_id']),
        tenancyId: asString(json['tenancy_id']),
        tenantId: asString(json['tenant_id']),
        period: asString(json['period']),
        issueDate: asDate(json['issue_date']),
        dueDate: asDate(json['due_date']),
        subtotal: asDouble(json['subtotal']),
        fineTotal: asDouble(json['fine_total']),
        discountTotal: asDouble(json['discount_total']),
        total: asDouble(json['total']),
        amountPaid: asDouble(json['amount_paid']),
        status: asString(json['status']),
        notes: asString(json['notes']),
        lines: asList(json['lines'], InvoiceLine.fromJson),
        payments: asList(json['payments'], Payment.fromJson),
        tenantName: asStringOrNull(json['tenant_name']),
        roomNumber: asStringOrNull(json['room_number']),
      );
}

class GenerateInvoicesResult {
  const GenerateInvoicesResult({
    required this.created,
    required this.skipped,
    this.invoices = const [],
  });

  final int created;
  final int skipped;
  final List<Invoice> invoices;

  factory GenerateInvoicesResult.fromJson(Map<String, dynamic> json) =>
      GenerateInvoicesResult(
        created: asInt(json['created']),
        skipped: asInt(json['skipped']),
        invoices: asList(json['invoices'], Invoice.fromJson),
      );
}

class CheckoutResult {
  const CheckoutResult({
    required this.payment,
    required this.invoice,
    required this.receiptNumber,
  });

  final Payment payment;
  final Invoice invoice;
  final String receiptNumber;

  factory CheckoutResult.fromJson(Map<String, dynamic> json) => CheckoutResult(
        payment: Payment.fromJson(asMap(json['payment'])),
        invoice: Invoice.fromJson(asMap(json['invoice'])),
        receiptNumber: asString(json['receipt_number']),
      );
}

class Expense {
  const Expense({
    required this.id,
    required this.propertyId,
    required this.amount,
    required this.spentOn,
    this.category = 'maintenance',
    this.description = '',
    this.vendor = '',
    this.paymentMethod = 'cash',
    this.isRecurring = false,
    this.recurrence,
    this.nextDueOn,
    this.paidAt,
    this.billId,
  });

  final String id;
  final String propertyId;
  final String category;
  final String description;
  final double amount;
  final DateTime spentOn;
  final String vendor;
  final String paymentMethod;
  final bool isRecurring;
  final String? recurrence;
  final DateTime? nextDueOn;
  final DateTime? paidAt;
  final String? billId;

  bool get isPaid => paidAt != null;
  bool get isUnpaid => paidAt == null;
  bool get hasBill => (billId ?? '').isNotEmpty;
  String get label => description.isEmpty ? titleCase(category) : description;

  String get recurrenceLabel => switch (recurrence) {
        'monthly' => 'Monthly',
        'weekly' => 'Weekly',
        'yearly' => 'Yearly',
        _ => 'One-off',
      };

  factory Expense.fromJson(Map<String, dynamic> json) => Expense(
        id: asString(json['id']),
        propertyId: asString(json['property_id']),
        category: asString(json['category']),
        description: asString(json['description']),
        amount: asDouble(json['amount']),
        spentOn: asDate(json['spent_on']),
        vendor: asString(json['vendor']),
        paymentMethod: asString(json['payment_method'], fallback: 'cash'),
        isRecurring: asBool(json['is_recurring']),
        recurrence: asStringOrNull(json['recurrence']),
        nextDueOn: asDateOrNull(json['next_due_on']),
        paidAt: asDateOrNull(json['paid_at']),
        billId: asStringOrNull(json['bill_id']),
      );
}

class ExpenseSummaryRow {
  const ExpenseSummaryRow({
    required this.category,
    required this.total,
    required this.count,
  });

  final String category;
  final double total;
  final int count;

  factory ExpenseSummaryRow.fromJson(Map<String, dynamic> json) => ExpenseSummaryRow(
        category: asString(json['category']),
        total: asDouble(json['total']),
        count: asInt(json['count']),
      );
}

class ExpenseSummary {
  const ExpenseSummary({
    required this.period,
    required this.total,
    required this.count,
    required this.paid,
    required this.unpaid,
    this.propertyId,
    this.rows = const [],
  });

  final String period;
  final String? propertyId;
  final double total;
  final int count;
  final double paid;
  final double unpaid;
  final List<ExpenseSummaryRow> rows;

  factory ExpenseSummary.fromJson(Map<String, dynamic> json) => ExpenseSummary(
        period: asString(json['period']),
        propertyId: asStringOrNull(json['property_id']),
        total: asDouble(json['total']),
        count: asInt(json['count']),
        paid: asDouble(json['paid']),
        unpaid: asDouble(json['unpaid']),
        rows: asList(json['rows'], ExpenseSummaryRow.fromJson),
      );
}

class IncomeExpenseBucket {
  const IncomeExpenseBucket({
    required this.label,
    required this.income,
    required this.expense,
    required this.net,
  });

  final String label;
  final double income;
  final double expense;
  final double net;

  factory IncomeExpenseBucket.fromJson(Map<String, dynamic> json) => IncomeExpenseBucket(
        label: asString(json['label']),
        income: asDouble(json['income']),
        expense: asDouble(json['expense']),
        net: asDouble(json['net']),
      );
}

class IncomeExpenseReport {
  const IncomeExpenseReport({
    required this.dateFrom,
    required this.dateTo,
    required this.income,
    required this.expense,
    required this.net,
    this.propertyId,
    this.buckets = const [],
    this.expenseByCategory = const [],
  });

  final DateTime dateFrom;
  final DateTime dateTo;
  final String? propertyId;
  final double income;
  final double expense;
  final double net;
  final List<IncomeExpenseBucket> buckets;
  final List<ExpenseSummaryRow> expenseByCategory;

  factory IncomeExpenseReport.fromJson(Map<String, dynamic> json) => IncomeExpenseReport(
        dateFrom: asDate(json['date_from']),
        dateTo: asDate(json['date_to']),
        propertyId: asStringOrNull(json['property_id']),
        income: asDouble(json['income']),
        expense: asDouble(json['expense']),
        net: asDouble(json['net']),
        buckets: asList(json['buckets'], IncomeExpenseBucket.fromJson),
        expenseByCategory: asList(json['expense_by_category'], ExpenseSummaryRow.fromJson),
      );
}

class MaintenanceSummary {
  const MaintenanceSummary({
    required this.dateFrom,
    required this.dateTo,
    required this.openTickets,
    required this.resolvedTickets,
    required this.totalCost,
    this.propertyId,
    this.byCategory = const [],
    this.byStaff = const [],
  });

  final DateTime dateFrom;
  final DateTime dateTo;
  final String? propertyId;
  final int openTickets;
  final int resolvedTickets;
  final double totalCost;
  final List<ExpenseSummaryRow> byCategory;
  final List<Map<String, dynamic>> byStaff;

  factory MaintenanceSummary.fromJson(Map<String, dynamic> json) => MaintenanceSummary(
        dateFrom: asDate(json['date_from']),
        dateTo: asDate(json['date_to']),
        propertyId: asStringOrNull(json['property_id']),
        openTickets: asInt(json['open_tickets']),
        resolvedTickets: asInt(json['resolved_tickets']),
        totalCost: asDouble(json['total_cost']),
        byCategory: asList(json['by_category'], ExpenseSummaryRow.fromJson),
        byStaff: asList(
          json['by_staff'],
          (item) => asMap(item),
        ),
      );
}

class UtilityReading {
  const UtilityReading({
    required this.id,
    required this.propertyId,
    required this.kind,
    required this.units,
    required this.ratePerUnit,
    required this.readingDate,
    this.roomId,
    this.billed = false,
  });

  final String id;
  final String propertyId;
  final String? roomId;
  final String kind;
  final double units;
  final double ratePerUnit;
  final DateTime readingDate;
  final bool billed;

  double get amount => units * ratePerUnit;

  factory UtilityReading.fromJson(Map<String, dynamic> json) => UtilityReading(
        id: asString(json['id']),
        propertyId: asString(json['property_id']),
        roomId: asStringOrNull(json['room_id']),
        kind: asString(json['kind']),
        units: asDouble(json['units']),
        ratePerUnit: asDouble(json['rate_per_unit']),
        readingDate: asDate(json['reading_date']),
        billed: asBool(json['billed']),
      );
}

class Asset {
  const Asset({
    required this.id,
    required this.propertyId,
    required this.name,
    this.roomId,
    this.category = 'furniture',
    this.quantity = 1,
    this.condition = 'good',
    this.purchaseDate,
    this.value = 0,
  });

  final String id;
  final String propertyId;
  final String? roomId;
  final String name;
  final String category;
  final int quantity;
  final String condition;
  final DateTime? purchaseDate;
  final double value;

  factory Asset.fromJson(Map<String, dynamic> json) => Asset(
        id: asString(json['id']),
        propertyId: asString(json['property_id']),
        roomId: asStringOrNull(json['room_id']),
        name: asString(json['name']),
        category: asString(json['category']),
        quantity: asInt(json['quantity']),
        condition: asString(json['condition']),
        purchaseDate: asDateOrNull(json['purchase_date']),
        value: asDouble(json['value']),
      );
}
