import '../api/api_client.dart';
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
        outstanding => 'Active loan',
        overdue => 'Overdue',
        cleared => 'Paid in full',
        pending || infoProvided => 'Application being reviewed',
        infoRequested => 'More information requested',
        offered => 'Offer waiting for your answer',
        approved => 'Accepted – money being sent to you',
        rejected => 'Not approved',
        declined => 'Offer declined',
        '' || none => 'No current loan',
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

  String get rateLabel => '${_trim(interestRate)}% per month';

  String get rangeLabel => maximumAmount > 0 ? '${ugx(minimumAmount)} – ${ugx(maximumAmount)}' : 'From ${ugx(minimumAmount)}';
}

String _trim(double v) => v == v.roundToDouble() ? v.toStringAsFixed(0) : v.toStringAsFixed(2).replaceAll(RegExp(r'0+$'), '');

class LoanTerms {
  const LoanTerms({required this.products, required this.feeNote});
  final List<LoanProduct> products;
  final String feeNote;

  factory LoanTerms.fromJson(Map<String, dynamic> d) => LoanTerms(
        products: [for (final p in asMapList(d['products'])) LoanProduct.fromJson(p)],
        feeNote: asString(d['fee_note']),
      );
}

/// Checks a loan application before it is sent; the server checks again.
String? validateLoanAmount(String text, LoanProduct? product) {
  if (product == null) return 'Choose a loan.';
  final amount = parseShillings(text);
  if (amount == null || amount == 0) return 'Enter the amount you want to borrow, in whole shillings.';
  if (amount < product.minimumAmount) return '${product.name} starts at ${ugx(product.minimumAmount)}.';
  if (product.maximumAmount > 0 && amount > product.maximumAmount) {
    return '${product.name} allows at most ${ugx(product.maximumAmount)}.';
  }
  return null;
}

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

  String get rateLabel => '${_trim(interestRate)}% per month';

  String get scheduleLabel {
    if (installments <= 1) return '${ugx(totalRepayment)} at the end of ${termLabel.isEmpty ? 'the loan' : termLabel}';
    final unit = switch (installmentUnit) {
      'weekly' || 'week' => 'week',
      'daily' || 'day' => 'day',
      _ => 'month',
    };
    return '$installments payments of ${ugx(installmentAmount)}, one each $unit';
  }
}

/* --------------------------------------------------------- payments ---- */

class PaymentMethod {
  const PaymentMethod(this.value, this.label);
  final String value;
  final String label;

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
    errors['amount'] = 'Enter the amount you paid, in whole shillings.';
  } else if (balance > 0 && amount > balance) {
    errors['amount'] = 'That is more than your balance of ${ugx(balance)}.';
  }
  if (!hasSlip) {
    errors['slip'] = 'Add a photo of your payment slip or the payment message.';
  } else if (slipBytes > paymentSlipMaxBytes) {
    errors['slip'] = 'The photo is too large (max 5 MB). Take it again.';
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
  const CreditInfo({required this.score, required this.loanLimit, required this.limitNote, required this.types, required this.documents});

  factory CreditInfo.fromJson(Map<String, dynamic> d) => CreditInfo(
        score: asDouble(d['credit_score']),
        loanLimit: asInt(d['loan_limit']),
        limitNote: asString(d['limit_note']),
        types: [
          for (final t in asMapList(d['document_types'])) CreditDocType(asString(t['doc_type']), asString(t['label']), asString(t['hint'])),
        ],
        documents: [for (final x in asMapList(d['documents'])) CreditDoc(x)],
      );

  /// 0–10.
  final double score;
  final int loanLimit;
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

  static String label(String t) => switch (t) {
        sale => 'Sale',
        purchase => 'Stock bought',
        expense => 'Expense',
        _ => t,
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
Map<String, String> validateBookEntry({required String type, required String itemName, required String amountText, required String quantityText}) {
  final errors = <String, String>{};
  if (!BookType.all.contains(type)) errors['type'] = 'Choose sale, stock bought or expense.';
  if (itemName.trim().isEmpty) errors['item_name'] = 'Enter what it was.';
  final amount = parseShillings(amountText, maxDigits: 10);
  if (amount == null || amount == 0) errors['amount'] = 'Enter the amount in shillings.';
  final q = quantityText.trim();
  if (q.isNotEmpty && (double.tryParse(q) == null || double.parse(q) < 0)) errors['quantity'] = 'Numbers only.';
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
    errors['phone'] = 'Enter your phone number.';
  } else if (!looksLikePhone(phone)) {
    errors['phone'] = 'Enter a valid phone number, e.g. 0772 123456.';
  }
  final email = v['email']?.trim() ?? '';
  if (email.isNotEmpty && !RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(email)) {
    errors['email'] = 'Enter a valid email address, or leave it empty.';
  }
  final nokTel = v['nok_tel']?.trim() ?? '';
  if (nokTel.isNotEmpty && !looksLikePhone(nokTel)) errors['nok_tel'] = 'Enter a valid phone number, or leave it empty.';
  return errors;
}
