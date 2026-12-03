import 'json.dart';

/// Where a rent rule applies. One rule can target a whole property, a room,
/// or a single bed; the most specific rule wins when rent is resolved.
enum RentScope { property, room, bed }

RentScope rentScopeFrom(String value) => switch (value) {
      'room' => RentScope.room,
      'bed' => RentScope.bed,
      _ => RentScope.property,
    };

class RentRule {
  const RentRule({
    required this.id,
    required this.propertyId,
    required this.amount,
    required this.effectiveFrom,
    this.scope = RentScope.property,
    this.roomId,
    this.bedId,
    this.dueDay = 5,
    this.effectiveTo,
    this.notes = '',
    this.isActive = true,
    this.roomNumber,
    this.bedLabel,
  });

  final String id;
  final String propertyId;
  final RentScope scope;
  final String? roomId;
  final String? bedId;
  final double amount;
  final int dueDay;
  final DateTime effectiveFrom;
  final DateTime? effectiveTo;
  final String notes;
  final bool isActive;
  final String? roomNumber;
  final String? bedLabel;

  String get scopeLabel => switch (scope) {
        RentScope.property => 'Whole property',
        RentScope.room => roomNumber == null ? 'Room' : 'Room $roomNumber',
        RentScope.bed => bedLabel == null ? 'Bed' : 'Bed $bedLabel',
      };

  String get effectiveLabel {
    final start = effectiveFrom.toIso8601String().split('T').first;
    if (effectiveTo == null) return 'from $start';
    return '$start → ${effectiveTo!.toIso8601String().split('T').first}';
  }

  factory RentRule.fromJson(Map<String, dynamic> json) => RentRule(
        id: asString(json['id']),
        propertyId: asString(json['property_id']),
        scope: rentScopeFrom(asString(json['scope'], fallback: 'property')),
        roomId: asStringOrNull(json['room_id']),
        bedId: asStringOrNull(json['bed_id']),
        amount: asDouble(json['amount']),
        dueDay: asInt(json['due_day']),
        effectiveFrom: asDate(json['effective_from']),
        effectiveTo: asDateOrNull(json['effective_to']),
        notes: asString(json['notes']),
        isActive: asBool(json['is_active']),
        roomNumber: asStringOrNull(json['room_number']),
        bedLabel: asStringOrNull(json['bed_label']),
      );
}

class RentAgreement {
  const RentAgreement({
    required this.id,
    required this.tenancyId,
    required this.rentAmount,
    required this.effectiveFrom,
    this.dueDay = 5,
    this.escalationPercent = 0,
    this.effectiveTo,
    this.documentId,
    this.notes = '',
  });

  final String id;
  final String tenancyId;
  final double rentAmount;
  final int dueDay;
  final double escalationPercent;
  final DateTime effectiveFrom;
  final DateTime? effectiveTo;
  final String? documentId;
  final String notes;

  factory RentAgreement.fromJson(Map<String, dynamic> json) => RentAgreement(
        id: asString(json['id']),
        tenancyId: asString(json['tenancy_id']),
        rentAmount: asDouble(json['rent_amount']),
        dueDay: asInt(json['due_day']),
        escalationPercent: asDouble(json['escalation_percent']),
        effectiveFrom: asDate(json['effective_from']),
        effectiveTo: asDateOrNull(json['effective_to']),
        documentId: asStringOrNull(json['document_id']),
        notes: asString(json['notes']),
      );
}

class DepositEntry {
  const DepositEntry({
    required this.id,
    required this.tenancyId,
    required this.tenantId,
    required this.kind,
    required this.amount,
    required this.occurredOn,
    this.reason = '',
    this.paymentId,
  });

  final String id;
  final String tenancyId;
  final String tenantId;

  /// `collected`, `refunded` or `deducted`.
  final String kind;
  final double amount;
  final String reason;
  final DateTime occurredOn;
  final String? paymentId;

  factory DepositEntry.fromJson(Map<String, dynamic> json) => DepositEntry(
        id: asString(json['id']),
        tenancyId: asString(json['tenancy_id']),
        tenantId: asString(json['tenant_id']),
        kind: asString(json['kind']),
        amount: asDouble(json['amount']),
        reason: asString(json['reason']),
        occurredOn: asDate(json['occurred_on']),
        paymentId: asStringOrNull(json['payment_id']),
      );
}

class DepositSummary {
  const DepositSummary({
    required this.tenancyId,
    this.depositAmount = 0,
    this.collected = 0,
    this.refunded = 0,
    this.deducted = 0,
    this.balance = 0,
    this.entries = const [],
  });

  final String tenancyId;
  final double depositAmount;
  final double collected;
  final double refunded;
  final double deducted;
  final double balance;
  final List<DepositEntry> entries;

  bool get hasBalance => balance > 0;

  factory DepositSummary.fromJson(Map<String, dynamic> json) => DepositSummary(
        tenancyId: asString(json['tenancy_id']),
        depositAmount: asDouble(json['deposit_amount']),
        collected: asDouble(json['collected']),
        refunded: asDouble(json['refunded']),
        deducted: asDouble(json['deducted']),
        balance: asDouble(json['balance']),
        entries: asList(json['entries'], DepositEntry.fromJson),
      );
}

class PaymentReminder {
  const PaymentReminder({
    required this.id,
    required this.invoiceId,
    required this.tenantId,
    required this.sentOn,
    required this.sentAt,
    this.channel = 'in_app',
    this.status = 'sent',
    this.message = '',
  });

  final String id;
  final String invoiceId;
  final String tenantId;
  final String channel;
  final String status;
  final String message;
  final DateTime sentOn;
  final DateTime sentAt;

  factory PaymentReminder.fromJson(Map<String, dynamic> json) => PaymentReminder(
        id: asString(json['id']),
        invoiceId: asString(json['invoice_id']),
        tenantId: asString(json['tenant_id']),
        channel: asString(json['channel']),
        status: asString(json['status']),
        message: asString(json['message']),
        sentOn: asDate(json['sent_on']),
        sentAt: asDate(json['sent_at']),
      );
}

class ReminderRunResult {
  const ReminderRunResult({
    required this.sent,
    required this.skipped,
    this.reminders = const [],
  });

  final int sent;
  final int skipped;
  final List<PaymentReminder> reminders;

  factory ReminderRunResult.fromJson(Map<String, dynamic> json) =>
      ReminderRunResult(
        sent: asInt(json['sent']),
        skipped: asInt(json['skipped']),
        reminders: asList(json['reminders'], PaymentReminder.fromJson),
      );
}

class UpiQr {
  const UpiQr({
    required this.invoiceId,
    required this.payeeVpa,
    required this.payeeName,
    required this.amount,
    required this.upiIntent,
    required this.qrSvg,
    this.qrPng = '',
    this.currency = 'INR',
    this.note = '',
  });

  final String invoiceId;
  final String payeeVpa;
  final String payeeName;
  final double amount;
  final String currency;
  final String note;
  final String upiIntent;
  final String qrSvg;

  /// Base64 PNG data URI; empty on older servers.
  final String qrPng;

  factory UpiQr.fromJson(Map<String, dynamic> json) => UpiQr(
        invoiceId: asString(json['invoice_id']),
        payeeVpa: asString(json['payee_vpa']),
        payeeName: asString(json['payee_name']),
        amount: asDouble(json['amount']),
        currency: asString(json['currency'], fallback: 'INR'),
        note: asString(json['note']),
        upiIntent: asString(json['upi_intent']),
        qrSvg: asString(json['qr_svg']),
        qrPng: asString(json['qr_png']),
      );
}

class Receipt {
  const Receipt({
    required this.paymentId,
    required this.receiptNumber,
    required this.amount,
    required this.paidAt,
    this.issuedTo = '',
    this.propertyName = '',
    this.invoicePeriod = '',
    this.method = 'mock',
    this.lines = const [],
  });

  final String paymentId;
  final String receiptNumber;
  final String issuedTo;
  final String propertyName;
  final String invoicePeriod;
  final double amount;
  final String method;
  final DateTime paidAt;
  final List<ReceiptLine> lines;

  factory Receipt.fromJson(Map<String, dynamic> json) => Receipt(
        paymentId: asString(json['payment_id']),
        receiptNumber: asString(json['receipt_number']),
        issuedTo: asString(json['issued_to']),
        propertyName: asString(json['property_name']),
        invoicePeriod: asString(json['invoice_period']),
        amount: asDouble(json['amount']),
        method: asString(json['method']),
        paidAt: asDate(json['paid_at']),
        lines: asList(json['lines'], ReceiptLine.fromJson),
      );
}

class ReceiptLine {
  const ReceiptLine({
    required this.kind,
    required this.description,
    required this.amount,
  });

  final String kind;
  final String description;
  final double amount;

  factory ReceiptLine.fromJson(Map<String, dynamic> json) => ReceiptLine(
        kind: asString(json['kind']),
        description: asString(json['description']),
        amount: asDouble(json['amount']),
      );
}
