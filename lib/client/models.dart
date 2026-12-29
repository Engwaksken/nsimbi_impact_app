import '../api/api_client.dart';
import '../l10n/l10n.dart';
import '../staff/models.dart' show ugx;

/// Client-side data for the member experience. Field names follow api.php
/// (get_loan_terms, get_client, get_credit_evidence) and books_api.php.

Map<String, dynamic> asMap(dynamic v) => v is Map ? v.cast<String, dynamic>() : <String, dynamic>{};

List<Map<String, dynamic>> asMapList(dynamic v) => [
  for (final e in (v is List ? v : const []))
    if (e is Map) e.cast<String, dynamic>(),
];

/// Whole shillings from "150,000" or "150000"; null when not a number.
int? parseShillings(String text, {int maxDigits = 9}) {
  final digits = text.replaceAll(RegExp(r'[,\s]'), '');
  if (!RegExp('^\\d{1,$maxDigits}\$').hasMatch(digits)) return null;
  return int.parse(digits);
}

/* ------------------------------------------------------------ loans ---- */

/// Loan statuses as get_client/get_loans report them.
class LoanStatus {
  static const none = 'NONE';
  static const pending = 'PENDING';
  static const infoRequested = 'INFO_REQUESTED';
  static const infoProvided = 'INFO_PROVIDED';
  static const offered = 'OFFERED';
  static const approved = 'APPROVED';
  static const outstanding = 'OUTSTANDING';
  static const overdue = 'OVERDUE';
  static const cleared = 'CLEARED';
  static const rejected = 'REJECTED';
  static const declined = 'DECLINED';

  /// The client may apply: no application or loan is open (request_loan
  /// refuses otherwise, and says why).
  static bool canApply(String s) => const {'', none, cleared, rejected, declined, 'DELETED'}.contains(s.toUpperCase());

  static bool canPay(String s, int balance) => balance > 0 && const {outstanding, overdue}.contains(s.toUpperCase());

  static bool underReview(String s) => const {pending, infoRequested, infoProvided}.contains(s.toUpperCase());

  static String label(String s) => switch (s.toUpperCase()) {
    outstanding => t('Active loan'),
    overdue => t('Overdue'),
    cleared => t('Paid in full'),
    pending || infoProvided => t('Application being reviewed'),
    infoRequested => t('More information requested'),
    offered => t('Offer waiting for your answer'),
    approved => t('Accepted – money being sent to you'),
    rejected => t('Not approved'),
    declined => t('Offer declined'),
    '' || none => t('No current loan'),
    _ => s[0].toUpperCase() + s.substring(1).toLowerCase(),
  };
}

class LoanProduct {
  const LoanProduct({
    required this.id,
    required this.name,
    required this.description,
    required this.termLabel,
    required this.interestRate,
    required this.minimumAmount,
    required this.maximumAmount,
    required this.processingFee,
    required this.penaltyNote,
    required this.repaymentFrequency,
  });

  factory LoanProduct.fromJson(Map<String, dynamic> j) => LoanProduct(
    id: asInt(j['id']),
    name: asString(j['name']),
    description: asString(j['description']),
    termLabel: asString(j['term_label']),
    interestRate: asDouble(j['interest_rate']),
    minimumAmount: asInt(j['minimum_amount'], 10000),
    maximumAmount: asInt(j['maximum_amount']),
    processingFee: asInt(j['processing_fee']),
    penaltyNote: asString(j['penalty_note']),
    repaymentFrequency: asString(j['repayment_frequency']),
  );

  final int id;
  final String name;
  final String description;
  final String termLabel;

  /// Percent per month.
  final double interestRate;
  final int minimumAmount;

  /// 0 = no maximum.
  final int maximumAmount;
  final int processingFee;
  final String penaltyNote;
  final String repaymentFrequency;

  String get rateLabel => t('{rate}% per month', {'rate': _trim(interestRate)});

  String get rangeLabel => maximumAmount > 0 ? '${ugx(minimumAmount)} – ${ugx(maximumAmount)}' : 'From ${ugx(minimumAmount)}';
}

String _trim(double v) => v == v.roundToDouble() ? v.toStringAsFixed(0) : v.toStringAsFixed(2).replaceAll(RegExp(r'0+$'), '');

class LoanTerms {
  const LoanTerms({required this.products, required this.feeNote, this.staff});
  final List<LoanProduct> products;
  final String feeNote;

  /// Only for staff members, who choose a salary loan or a business loan.
  final StaffLoanTerms? staff;

  factory LoanTerms.fromJson(Map<String, dynamic> d) => LoanTerms(
    products: [for (final p in asMapList(d['products'])) LoanProduct.fromJson(p)],
    feeNote: asString(d['fee_note']),
    staff: d['staff'] is Map ? StaffLoanTerms.fromJson(asMap(d['staff'])) : null,
  );
}

/// The two kinds of loan a staff member may have, one of each at a time.
class LoanPurpose {
  static const salary = 'salary';
  static const business = 'business';

  static String label(String purpose) => purpose == business ? t('Business loan') : t('Salary loan');

  /// The kind of a loan from get_client or get_loans; '' for clients, whose
  /// loans have no kind.
  static String of(Map<String, dynamic> loan) => asString(loan['loan_kind']).isEmpty ? '' : label(asString(loan['loan_purpose']));
}

/// Whether this person may apply now. Staff may already have one loan, so the
/// server says; for clients it follows from the loan they have.
bool canApplyNow(Map<String, dynamic> client) =>
    client['can_apply'] is bool ? client['can_apply'] == true : LoanStatus.canApply(asString(client['loan_status']));

bool isStaffBorrower(Map<String, dynamic>? client) => asString(client?['account_type']) == 'staff';

class StaffLoanKind {
  StaffLoanKind.fromJson(Map<String, dynamic> j)
    : purpose = asString(j['purpose']),
      open = j['open'] == true,
      limit = asDouble(j['limit']).round(),
      products = [for (final p in asMapList(j['products'])) LoanProduct.fromJson(p)];

  final String purpose;

  /// False when they already have a loan or application of this kind.
  final bool open;

  /// 0 = not known yet (a business limit needs the sales of the business).
  final int limit;
  final List<LoanProduct> products;
}

/// get_loan_terms data.staff.
class StaffLoanTerms {
  StaffLoanTerms.fromJson(Map<String, dynamic> j)
    : kinds = [for (final k in asMapList(j['kinds'])) StaffLoanKind.fromJson(k)],
      business = {for (final f in staffBusinessFields) f: asString(asMap(j['business'])[f])},
      businessTypes = _strings(j['business_types']),
      businessPeriods = _strings(j['business_periods']),
      businessSales = _strings(j['business_sales']),
      phone = asString(j['phone']),
      bankName = asString(j['bank_name']),
      bankAccount = asString(j['bank_account']);

  final List<StaffLoanKind> kinds;

  /// What they gave last time, keyed by [staffBusinessFields].
  final Map<String, String> business;
  final List<String> businessTypes;
  final List<String> businessPeriods;
  final List<String> businessSales;
  final String phone;
  final String bankName;
  final String bankAccount;
}

List<String> _strings(dynamic v) => [for (final e in (v is List ? v : const [])) asString(e)];

/// The server's names for the business details (STAFF_BUSINESS_FIELDS).
const staffBusinessFields = ['business_name', 'business_type', 'business_location', 'business_period', 'business_sales_last', 'business_sales_prev'];

/// How the money is sent; the values request_loan takes.
const payoutMobileMoney = 'Mobile Money';
const payoutBank = 'Bank Transfer';

/// The staff part of an application, keyed by the server's field names. The
/// limit for a business loan is worked out by the server from the sales.
Map<String, String> validateStaffLoan({required String purpose, required Map<String, String> fields, required String? method}) {
  String v(String f) => fields[f]?.trim() ?? '';
  return {
    if (purpose == LoanPurpose.business) ...{
      if (v('business_name').isEmpty) 'business_name': t('Enter the name of the business.'),
      if (v('business_type').isEmpty) 'business_type': t('Choose the type of business.'),
      if (v('business_location').isEmpty) 'business_location': t('Enter where the business is.'),
      for (final f in const ['business_period', 'business_sales_last', 'business_sales_prev'])
        if (v(f).isEmpty) f: t('Choose one from the list.'),
    },
    if (method == null) 'loan_method': t('Choose how you want to receive the money.'),
    if (method == payoutMobileMoney && !looksLikePhone(v('phone'))) 'phone': t('Enter a valid phone number, e.g. 0772 123456.'),
    if (method == payoutBank && v('bank_name').isEmpty) 'bank_name': t('Enter the name of your bank.'),
    if (method == payoutBank && v('bank_account').isEmpty) 'bank_account': t('Enter your account number.'),
  };
}

/// Checks a loan application before it is sent; the server checks again.
String? validateLoanAmount(String text, LoanProduct? product) {
  if (product == null) return t('Choose a loan.');
  final amount = parseShillings(text);
  if (amount == null || amount == 0) return t('Enter the amount you want to borrow, in whole shillings.');
  if (amount < product.minimumAmount) {
    return t('{product} starts at {amount}.', {'product': product.name, 'amount': ugx(product.minimumAmount)});
  }
  if (product.maximumAmount > 0 && amount > product.maximumAmount) {
    return t('{product} allows at most {amount}.', {'product': product.name, 'amount': ugx(product.maximumAmount)});
  }
  return null;
}

/// The reason for the loan and the growth or impact expected from it: both
/// are asked on every application. Returns errors keyed 'loan_reason' and
/// 'expected_impact'.
Map<String, String> validateLoanStory(String reason, String impact) => {
      if (reason.trim().isEmpty) 'loan_reason': t('Tell us the reason for the loan.'),
      if (impact.trim().isEmpty) 'expected_impact': t('Tell us the growth or impact you expect from the loan.'),
    };

/// "Do you have any other loans right now?", asked on every application
/// (client and startup). [has] is 'yes', 'no' or null when not answered.
/// Returns errors keyed 'has_existing_loans' and 'existing_loans_details',
/// the server's field names.
Map<String, String> validateOtherLoans(String? has, String details) => {
      if (has == null) 'has_existing_loans': t('Tell us if you have any other loans right now.'),
      if (has == 'yes' && details.trim().isEmpty)
        'existing_loans_details': t('Tell us who you owe, how much is left and what you pay each month.'),
    };

/// The answer as sent to request_loan and startup_request_loan.
Map<String, String> otherLoansPayload(String? has, String details) => {
      'has_existing_loans': has ?? '',
      'existing_loans_details': has == 'yes' ? details.trim() : '',
    };

/// The offer staff made, from get_client data.offer.
class LoanOffer {
  const LoanOffer(this.j);
  final Map<String, dynamic> j;

  int get loanId => asInt(j['loan_id']);
  int get requestedAmount => asInt(j['requested_amount']);
  int get approvedAmount => asInt(j['approved_amount']);
  int get processingFee => asInt(j['processing_fee']);
  int get netDisbursement => asInt(j['net_disbursement']);
  int get interest => asInt(j['interest']);
  int get totalRepayment => asInt(j['total_repayment']);
  int get installments => asInt(j['installments']);
  int get installmentAmount => asInt(j['installment_amount']);
  String get installmentUnit => asString(j['installment_unit']);
  String get termLabel => asString(j['term_label']);
  double get interestRate => asDouble(j['interest_rate']);
  double get penaltyRate => asDouble(j['penalty_rate']);

  /// Declining sends the amount the client asked for (up to what they
  /// qualify for) instead of closing the request.
  bool get declineTakesRequested => j['decline_takes_requested'] == true;

  String get rateLabel => t('{rate}% per month', {'rate': _trim(interestRate)});

  String get scheduleLabel {
    if (installments <= 1) {
      return termLabel.isEmpty
          ? t('{amount} at the end of the loan', {'amount': ugx(totalRepayment)})
          : t('{amount} at the end of {term}', {'amount': ugx(totalRepayment), 'term': termLabel});
    }
    final args = {'count': installments, 'amount': ugx(installmentAmount)};
    return switch (installmentUnit) {
      'weekly' || 'week' => t('{count} payments of {amount}, one each week', args),
      'daily' || 'day' => t('{count} payments of {amount}, one each day', args),
      _ => t('{count} payments of {amount}, one each month', args),
    };
  }
}

/* --------------------------------------------------------- payments ---- */

class PaymentMethod {
  const PaymentMethod(this.value, this.english);
  final String value;
  final String english;
  String get label => t(english);

  /// includes/payment_slips.php PAYMENT_METHODS.
  static const all = [
    PaymentMethod('mobile_money', 'Mobile Money'),
    PaymentMethod('bank_transfer', 'Bank deposit'),
    PaymentMethod('cash', 'Cash at office'),
    PaymentMethod('other', 'Other'),
  ];
}

/// Largest slip the server takes (PAYMENT_SLIP_MAX_BYTES).
const paymentSlipMaxBytes = 5 * 1024 * 1024;

Map<String, String> validatePayment({required String amountText, required int balance, required bool hasSlip, required int slipBytes}) {
  final errors = <String, String>{};
  final amount = parseShillings(amountText);
  if (amount == null || amount == 0) {
    errors['amount'] = t('Enter the amount you paid, in whole shillings.');
  } else if (balance > 0 && amount > balance) {
    errors['amount'] = t('That is more than your balance of {amount}.', {'amount': ugx(balance)});
  }
  if (!hasSlip) {
    errors['slip'] = t('Add a photo of your payment slip or the payment message.');
  } else if (slipBytes > paymentSlipMaxBytes) {
    errors['slip'] = t('The photo is too large (max 5 MB). Take it again.');
  }
  return errors;
}

/* ----------------------------------------------------------- credit ---- */

class CreditDocType {
  const CreditDocType(this.docType, this.label, this.hint);
  final String docType;
  final String label;
  final String hint;
}

class CreditDoc {
  const CreditDoc(this.j);
  final Map<String, dynamic> j;
  int get id => asInt(j['id']);
  String get docType => asString(j['doc_type']);
  String get label => asString(j['doc_label']);
  String get status => asString(j['status']);
  String get statusText => asString(j['status_text']);
  String get reviewNote => asString(j['review_note']);
  String get uploadedAt => asString(j['uploaded_at']);
  bool get rejected => status == 'rejected';
}

class CreditInfo {
  const CreditInfo({required this.score, required this.limitNote, required this.types, required this.documents});

  factory CreditInfo.fromJson(Map<String, dynamic> d) => CreditInfo(
    score: asDouble(d['credit_score']),
    limitNote: asString(d['limit_note']),
    types: [
      for (final t in asMapList(d['document_types'])) CreditDocType(asString(t['doc_type']), asString(t['label']), asString(t['hint'])),
    ],
    documents: [for (final x in asMapList(d['documents'])) CreditDoc(x)],
  );

  /// 0–10.
  final double score;
  final String limitNote;
  final List<CreditDocType> types;
  final List<CreditDoc> documents;

  String get scoreLabel => score.toStringAsFixed(1);
}

/// Largest credit document the server takes (CREDIT_EVIDENCE_MAX_BYTES).
const creditDocMaxBytes = 10 * 1024 * 1024;

/* ------------------------------------------------------------ books ---- */

class BookType {
  static const sale = 'sale';
  static const purchase = 'purchase';
  static const expense = 'expense';
  static const all = [sale, purchase, expense];

  static String label(String type) => switch (type) {
    sale => t('Sale'),
    purchase => t('Stock bought'),
    expense => t('Expense'),
    _ => type,
  };

  /// Money in for sales, out for the rest.
  static bool moneyIn(String t) => t == sale;
}

/// One ledger line. Drafts come back from parse_book_input; the client fixes
/// them and sends them to confirm_book_entries.
class BookEntry {
  BookEntry({
    this.id,
    required this.type,
    required this.itemName,
    this.quantity,
    this.unit,
    required this.amount,
    required this.entryDate,
    this.status = 'confirmed',
  });

  factory BookEntry.fromJson(Map<String, dynamic> j) => BookEntry(
    id: asIntOrNull(j['id']),
    type: asString(j['type']),
    itemName: asString(j['item_name']),
    quantity: j['quantity'] == null ? null : asDouble(j['quantity']),
    unit: asString(j['unit']).isEmpty ? null : asString(j['unit']),
    amount: asDouble(j['amount']).round(),
    entryDate: asString(j['entry_date']),
    status: asString(j['status']).isEmpty ? 'confirmed' : asString(j['status']),
  );

  int? id;
  String type;
  String itemName;
  double? quantity;
  String? unit;
  int amount;

  /// "Y-m-d" or "Y-m-d H:i:s".
  String entryDate;
  String status;

  Map<String, dynamic> toConfirmJson() => {
    'id': ?id,
    'type': type,
    'item_name': itemName.trim(),
    'quantity': quantity,
    'unit': unit,
    'amount': amount,
    'entry_date': entryDate,
  };

  String get quantityLabel {
    if (quantity == null) return '';
    final q = quantity == quantity!.roundToDouble() ? quantity!.toStringAsFixed(0) : quantity.toString();
    return unit == null || unit!.isEmpty ? q : '$q $unit';
  }
}

/// Problems with one draft line, field => message. Empty when it can be saved.
Map<String, String> validateBookEntry({
  required String type,
  required String itemName,
  required String amountText,
  required String quantityText,
}) {
  final errors = <String, String>{};
  if (!BookType.all.contains(type)) errors['type'] = t('Choose sale, stock bought or expense.');
  if (itemName.trim().isEmpty) errors['item_name'] = t('Enter what it was.');
  final amount = parseShillings(amountText, maxDigits: 10);
  if (amount == null || amount == 0) errors['amount'] = t('Enter the amount in shillings.');
  final q = quantityText.trim();
  if (q.isNotEmpty && (double.tryParse(q) == null || double.parse(q) < 0)) errors['quantity'] = t('Numbers only.');
  return errors;
}

class BookSummary {
  const BookSummary({required this.period, required this.moneyIn, required this.moneyOut});
  factory BookSummary.fromJson(Map<String, dynamic> d) =>
      BookSummary(period: asString(d['period']), moneyIn: asDouble(d['money_in']).round(), moneyOut: asDouble(d['money_out']).round());
  final String period;
  final int moneyIn;
  final int moneyOut;
  int get net => moneyIn - moneyOut;
}

class BookReport {
  const BookReport(this.j);
  final Map<String, dynamic> j;
  String get startDate => asString(j['start_date']);
  String get endDate => asString(j['end_date']);
  int get moneyIn => asDouble(j['money_in']).round();
  int get moneyOut => asDouble(j['money_out']).round();
  int get net => moneyIn - moneyOut;
  Map<String, dynamic> get _byType => asMap(j['by_type']);
  int get sales => asDouble(_byType['sales']).round();
  int get purchases => asDouble(_byType['purchases']).round();
  int get expenses => asDouble(_byType['expenses']).round();
  List<Map<String, dynamic>> get topItems => asMapList(j['top_items']);
}

/* ---------------------------------------------------------- profile ---- */

/// The contact fields a client may change in the app.
const contactFields = ['phone', 'email', 'district', 'location', 'nok_name', 'nok_tel', 'nok_rel'];

/// A phone number as sign-in accepts it: 9 to 15 digits, optional +.
bool looksLikePhone(String v) {
  final t = v.trim();
  if (!RegExp(r'^\+?[\d\s().-]+$').hasMatch(t)) return false;
  final digits = t.replaceAll(RegExp(r'\D'), '').length;
  return digits >= 9 && digits <= 15;
}

Map<String, String> validateContact(Map<String, String> v) {
  final errors = <String, String>{};
  final phone = v['phone']?.trim() ?? '';
  if (phone.isEmpty) {
    errors['phone'] = t('Enter your phone number.');
  } else if (!looksLikePhone(phone)) {
    errors['phone'] = t('Enter a valid phone number, e.g. 0772 123456.');
  }
  final email = v['email']?.trim() ?? '';
  if (email.isNotEmpty && !RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(email)) {
    errors['email'] = t('Enter a valid email address, or leave it empty.');
  }
  final nokTel = v['nok_tel']?.trim() ?? '';
  if (nokTel.isNotEmpty && !looksLikePhone(nokTel)) errors['nok_tel'] = t('Enter a valid phone number, or leave it empty.');
  return errors;
}
