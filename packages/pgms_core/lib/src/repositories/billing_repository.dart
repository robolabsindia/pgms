import '../api/api_client.dart';
import '../models/models.dart';

String _date(DateTime value) =>
    '${value.year.toString().padLeft(4, '0')}-'
    '${value.month.toString().padLeft(2, '0')}-'
    '${value.day.toString().padLeft(2, '0')}';

class BillingRepository {
  BillingRepository(this._client);

  final ApiClient _client;

  Future<List<Invoice>> invoices({
    String? propertyId,
    String? status,
    String? period,
    String? tenantId,
  }) =>
      _client.get(
        '/invoices',
        query: {
          'property_id': ?propertyId,
          'status': ?status,
          'period': ?period,
          'tenant_id': ?tenantId,
        },
        parse: (data) => asList(data, Invoice.fromJson),
      );

  Future<Invoice> invoice(String id) => _client.get(
        '/invoices/$id',
        parse: (data) => Invoice.fromJson(asMap(data)),
      );

  Future<GenerateInvoicesResult> generate({
    required String propertyId,
    required String period,
    int dueDay = 10,
  }) =>
      _client.post(
        '/properties/$propertyId/invoices/generate',
        body: {'period': period, 'due_day': dueDay},
        parse: (data) => GenerateInvoicesResult.fromJson(asMap(data)),
      );

  Future<int> applyFines(String propertyId) => _client.post(
        '/properties/$propertyId/invoices/apply-fines',
        parse: (data) => asInt(asMap(data)['applied']),
      );

  Future<Invoice> voidInvoice(String invoiceId) => _client.post(
        '/invoices/$invoiceId/void',
        parse: (data) => Invoice.fromJson(asMap(data)),
      );

  Future<Payment> recordPayment({
    required String invoiceId,
    required double amount,
    String method = 'cash',
    String reference = '',
  }) =>
      _client.post(
        '/payments',
        body: {
          'invoice_id': invoiceId,
          'amount': amount,
          'method': method,
          'reference': reference,
        },
        parse: (data) => Payment.fromJson(asMap(data)),
      );

  Future<List<Payment>> payments({String? invoiceId}) => _client.get(
        '/payments',
        query: {'invoice_id': ?invoiceId},
        parse: (data) => asList(data, Payment.fromJson),
      );

  Future<CheckoutResult> checkout({
    required String invoiceId,
    required double amount,
    String method = 'upi',
  }) =>
      _client.post(
        '/payments/checkout',
        body: {'invoice_id': invoiceId, 'amount': amount, 'method': method},
        parse: (data) => CheckoutResult.fromJson(asMap(data)),
      );

  Future<List<Invoice>> myInvoices() => _client.get(
        '/me/invoices',
        parse: (data) => asList(data, Invoice.fromJson),
      );

  Future<List<Payment>> myPayments() => _client.get(
        '/me/payments',
        parse: (data) => asList(data, Payment.fromJson),
      );

  // ------------------------------------------------------------ rent rules

  Future<List<RentRule>> rentRules(String propertyId, {bool activeOnly = false}) =>
      _client.get(
        '/properties/$propertyId/rent-rules',
        query: {if (activeOnly) 'active_only': 'true'},
        parse: (data) => asList(data, RentRule.fromJson),
      );

  Future<RentRule> createRentRule({
    required String propertyId,
    required double amount,
    required DateTime effectiveFrom,
    RentScope scope = RentScope.property,
    String? roomId,
    String? bedId,
    int dueDay = 5,
    DateTime? effectiveTo,
    String notes = '',
  }) =>
      _client.post(
        '/properties/$propertyId/rent-rules',
        body: {
          'scope': scope.name,
          'room_id': roomId,
          'bed_id': bedId,
          'amount': amount,
          'due_day': dueDay,
          'effective_from': _date(effectiveFrom),
          'effective_to': effectiveTo == null ? null : _date(effectiveTo),
          'notes': notes,
        },
        parse: (data) => RentRule.fromJson(asMap(data)),
      );

  Future<RentRule> updateRentRule(
    String ruleId, {
    double? amount,
    int? dueDay,
    DateTime? effectiveFrom,
    DateTime? effectiveTo,
    String? notes,
    bool? isActive,
  }) =>
      _client.patch(
        '/rent-rules/$ruleId',
        body: {
          'amount': ?amount,
          'due_day': ?dueDay,
          'effective_from': ?_dateOrNull(effectiveFrom),
          'effective_to': ?_dateOrNull(effectiveTo),
          'notes': ?notes,
          'is_active': ?isActive,
        },
        parse: (data) => RentRule.fromJson(asMap(data)),
      );

  Future<RentRule> deactivateRentRule(String ruleId) => _client.patch(
        '/rent-rules/$ruleId',
        body: {'is_active': false},
        parse: (data) => RentRule.fromJson(asMap(data)),
      );

  // ------------------------------------------------------------- agreement

  Future<RentAgreement?> rentAgreement(String tenancyId) => _client.get(
        '/tenancies/$tenancyId/rent-agreement',
        parse: (data) => data == null ? null : RentAgreement.fromJson(asMap(data)),
      );

  Future<RentAgreement> saveRentAgreement({
    required String tenancyId,
    required double rentAmount,
    required DateTime effectiveFrom,
    int dueDay = 5,
    double escalationPercent = 0,
    DateTime? effectiveTo,
    String? documentId,
    String notes = '',
  }) =>
      _client.put(
        '/tenancies/$tenancyId/rent-agreement',
        body: {
          'rent_amount': rentAmount,
          'due_day': dueDay,
          'escalation_percent': escalationPercent,
          'effective_from': _date(effectiveFrom),
          'effective_to': effectiveTo == null ? null : _date(effectiveTo),
          'document_id': documentId,
          'notes': notes,
        },
        parse: (data) => RentAgreement.fromJson(asMap(data)),
      );

  // --------------------------------------------------------------- deposits

  Future<DepositSummary> deposit(String tenancyId) => _client.get(
        '/tenancies/$tenancyId/deposit',
        parse: (data) => DepositSummary.fromJson(asMap(data)),
      );

  Future<DepositSummary> addDepositEntry({
    required String tenancyId,
    required double amount,
    String kind = 'collected',
    String reason = '',
    DateTime? occurredOn,
  }) =>
      _client.post(
        '/tenancies/$tenancyId/deposit',
        body: {
          'kind': kind,
          'amount': amount,
          'reason': reason,
          'occurred_on': occurredOn == null ? null : _date(occurredOn),
        },
        parse: (data) => DepositSummary.fromJson(asMap(data)),
      );

  Future<DepositSummary> refundDeposit({
    required String tenancyId,
    double? amount,
    String reason = 'Deposit refunded on move-out',
  }) =>
      _client.post(
        '/tenancies/$tenancyId/deposit/refund',
        body: {'amount': amount, 'reason': reason},
        parse: (data) => DepositSummary.fromJson(asMap(data)),
      );

  Future<List<DepositEntry>> deposits({String? propertyId}) => _client.get(
        '/deposits',
        query: {'property_id': ?propertyId},
        parse: (data) => asList(data, DepositEntry.fromJson),
      );

  // ------------------------------------------------------- UPI QR + receipt

  Future<UpiQr> upiQr(String invoiceId) => _client.get(
        '/invoices/$invoiceId/upi-qr',
        parse: (data) => UpiQr.fromJson(asMap(data)),
      );

  Future<Receipt> receipt(String paymentId) => _client.get(
        '/payments/$paymentId/receipt',
        parse: (data) => Receipt.fromJson(asMap(data)),
      );

  // -------------------------------------------------------------- reminders

  Future<List<PaymentReminder>> reminders({String? invoiceId}) => _client.get(
        '/reminders',
        query: {'invoice_id': ?invoiceId},
        parse: (data) => asList(data, PaymentReminder.fromJson),
      );

  Future<PaymentReminder> remind(
    String invoiceId, {
    String channel = 'in_app',
    String message = '',
  }) =>
      _client.post(
        '/invoices/$invoiceId/remind',
        body: {'channel': channel, 'message': message},
        parse: (data) => PaymentReminder.fromJson(asMap(data)),
      );

  Future<ReminderRunResult> runReminders() => _client.post(
        '/reminders/run',
        parse: (data) => ReminderRunResult.fromJson(asMap(data)),
      );

  static String? _dateOrNull(DateTime? value) => value == null ? null : _date(value);
}

class FinanceRepository {
  FinanceRepository(this._client);

  final ApiClient _client;

  Future<List<Expense>> expenses({String? propertyId, String? category, bool? recurring}) =>
      _client.get(
        '/expenses',
        query: {'property_id': ?propertyId, 'category': ?category, 'recurring': ?recurring},
        parse: (data) => asList(data, Expense.fromJson),
      );

  Future<Expense> addExpense({
    required String propertyId,
    required double amount,
    required DateTime spentOn,
    String category = 'maintenance',
    String description = '',
    String vendor = '',
    String paymentMethod = 'cash',
    bool isRecurring = false,
    String? recurrence,
  }) =>
      _client.post(
        '/expenses',
        body: {
          'property_id': propertyId,
          'category': category,
          'description': description,
          'amount': amount,
          'spent_on': _date(spentOn),
          'vendor': vendor,
          'payment_method': paymentMethod,
          'is_recurring': isRecurring,
          'recurrence': ?recurrence,
        },
        parse: (data) => Expense.fromJson(asMap(data)),
      );

  Future<Expense> updateExpense(String id, Map<String, dynamic> changes) => _client.patch(
        '/expenses/$id',
        body: changes,
        parse: (data) => Expense.fromJson(asMap(data)),
      );

  Future<Expense> uploadBill(String expenseId, String filePath) => _client.upload(
        '/expenses/$expenseId/bill',
        filePath: filePath,
        field: 'file',
        parse: (data) => Expense.fromJson(asMap(data)),
      );

  Future<Expense> markExpensePaid(String id) => _client.post(
        '/expenses/$id/mark-paid',
        parse: (data) => Expense.fromJson(asMap(data)),
      );

  Future<Expense> rollRecurringExpense(String id) => _client.post(
        '/expenses/$id/roll-recurring',
        parse: (data) => Expense.fromJson(asMap(data)),
      );

  Future<void> deleteExpense(String id) => _client.delete('/expenses/$id');

  Future<ExpenseSummary> expenseSummary({required String period, String? propertyId}) =>
      _client.get(
        '/expenses/summary',
        query: {'period': period, 'property_id': ?propertyId},
        parse: (data) => ExpenseSummary.fromJson(asMap(data)),
      );

  Future<IncomeExpenseReport> incomeExpense({
    DateTime? dateFrom,
    DateTime? dateTo,
    String? propertyId,
  }) =>
      _client.get(
        '/reports/income-expense',
        query: {
          'date_from': ?(dateFrom == null ? null : _date(dateFrom)),
          'date_to': ?(dateTo == null ? null : _date(dateTo)),
          'property_id': ?propertyId,
        },
        parse: (data) => IncomeExpenseReport.fromJson(asMap(data)),
      );

  Future<MaintenanceSummary> maintenanceSummary({
    DateTime? dateFrom,
    DateTime? dateTo,
    String? propertyId,
  }) =>
      _client.get(
        '/reports/maintenance',
        query: {
          'date_from': ?(dateFrom == null ? null : _date(dateFrom)),
          'date_to': ?(dateTo == null ? null : _date(dateTo)),
          'property_id': ?propertyId,
        },
        parse: (data) => MaintenanceSummary.fromJson(asMap(data)),
      );

  Future<OccupancyReport> occupancyReport({String? propertyId}) => _client.get(
        '/reports/occupancy',
        query: {'property_id': ?propertyId},
        parse: (data) => OccupancyReport.fromJson(asMap(data)),
      );

  Future<PaymentsReport> paymentsReport({String? period, String? propertyId}) => _client.get(
        '/reports/payments',
        query: {'period': ?period, 'property_id': ?propertyId},
        parse: (data) => PaymentsReport.fromJson(asMap(data)),
      );

  Future<TenantsReport> tenantsReport({String? propertyId}) => _client.get(
        '/reports/tenants',
        query: {'property_id': ?propertyId},
        parse: (data) => TenantsReport.fromJson(asMap(data)),
      );

  Future<List<UtilityReading>> utilities({String? propertyId}) => _client.get(
        '/utilities',
        query: {'property_id': ?propertyId},
        parse: (data) => asList(data, UtilityReading.fromJson),
      );

  Future<UtilityReading> addUtility({
    required String propertyId,
    required double units,
    required double ratePerUnit,
    required DateTime readingDate,
    String kind = 'electricity',
    String? roomId,
  }) =>
      _client.post(
        '/utilities',
        body: {
          'property_id': propertyId,
          'room_id': roomId,
          'kind': kind,
          'units': units,
          'rate_per_unit': ratePerUnit,
          'reading_date': _date(readingDate),
        },
        parse: (data) => UtilityReading.fromJson(asMap(data)),
      );

  Future<void> deleteUtility(String id) => _client.delete('/utilities/$id');

  Future<List<Asset>> assets({String? propertyId}) => _client.get(
        '/assets',
        query: {'property_id': ?propertyId},
        parse: (data) => asList(data, Asset.fromJson),
      );

  Future<Asset> addAsset({
    required String propertyId,
    required String name,
    String category = 'furniture',
    int quantity = 1,
    String condition = 'good',
    double value = 0,
    String? roomId,
  }) =>
      _client.post(
        '/assets',
        body: {
          'property_id': propertyId,
          'room_id': roomId,
          'name': name,
          'category': category,
          'quantity': quantity,
          'condition': condition,
          'value': value,
        },
        parse: (data) => Asset.fromJson(asMap(data)),
      );

  Future<void> deleteAsset(String id) => _client.delete('/assets/$id');

}
