import 'dart:convert';
import 'dart:typed_data';

import '../api/api_client.dart';
import '../client/models.dart' show asMap, asMapList;

/// What a back-office account may do. The server decides (bo_summary); the
/// app only hides what it may not do.
class BoCaps {
  const BoCaps({
    this.reviewLoans = false,
    this.editLoans = false,
    this.reviewTopups = false,
    this.disburse = false,
    this.paymentSlips = false,
    this.checkPayouts = false,
    this.correctPayouts = false,
  });

  factory BoCaps.fromJson(Map<String, dynamic> j) => BoCaps(
    reviewLoans: j['review_loans'] == true,
    editLoans: j['edit_loans'] == true,
    reviewTopups: j['review_topups'] == true,
    disburse: j['disburse'] == true,
    paymentSlips: j['payment_slips'] == true,
    checkPayouts: j['check_payouts'] == true,
    correctPayouts: j['correct_payouts'] == true,
  );

  final bool reviewLoans;
  final bool editLoans;
  final bool reviewTopups;
  final bool disburse;
  final bool paymentSlips;
  final bool checkPayouts;

  /// Correcting the date of a recorded payout. False on an older server.
  final bool correctPayouts;

  bool get any => reviewLoans || editLoans || reviewTopups || disburse || paymentSlips || checkPayouts || correctPayouts;
}

class BoSummary {
  const BoSummary({
    required this.caps,
    this.pendingLoans = 0,
    this.loansToEdit = 0,
    this.pendingTopups = 0,
    this.toDisburse = 0,
    this.paymentSlips = 0,
    this.payoutsToCheck = 0,
  });

  factory BoSummary.fromJson(Map<String, dynamic> j) {
    final c = asMap(j['counts']);
    return BoSummary(
      caps: BoCaps.fromJson(asMap(j['caps'])),
      pendingLoans: asInt(c['pending_loans']),
      loansToEdit: asInt(c['loans_to_edit']),
      pendingTopups: asInt(c['pending_topups']),
      toDisburse: asInt(c['to_disburse']),
      paymentSlips: asInt(c['payment_slips']),
      payoutsToCheck: asInt(c['payouts_to_check']),
    );
  }

  final BoCaps caps;
  final int pendingLoans;
  final int loansToEdit;
  final int pendingTopups;
  final int toDisburse;
  final int paymentSlips;
  final int payoutsToCheck;
}

/// A code and its label, e.g. a payout method.
class BoChoice {
  const BoChoice(this.code, this.label);
  final String code;
  final String label;

  static List<BoChoice> list(dynamic v) =>
      [for (final m in asMapList(v)) BoChoice(asString(m['code']), asString(m['label']))];
}

int _money(dynamic v) => asDouble(v).round();

/// How a client has repaid their loans before, in the server's words.
class RepaymentRecord {
  const RepaymentRecord({required this.level, required this.label, required this.text});

  static RepaymentRecord? fromJson(dynamic v) => v is Map && asString(v['level']).isNotEmpty
      ? RepaymentRecord(level: asString(v['level']), label: asString(v['label']), text: asString(v['text']))
      : null;

  /// 'late' (behind now or defaulted), 'was_late', 'good' or 'new' (nothing to judge yet).
  final String level;
  final String label;
  final String text;

  bool get isNew => level == 'new';
}

/// A loan request waiting for an admin's decision.
class PendingLoan {
  PendingLoan.fromJson(Map<String, dynamic> j)
    : id = asInt(j['id']),
      borrower = asString(j['borrower']),
      clientType = asString(j['client_type']),
      phone = asString(j['phone']),
      status = asString(j['status']),
      appliedOn = asString(j['applied_on']),
      requestedAmount = _money(j['requested_amount']),
      systemAmount = _money(j['system_amount']),
      loanLimit = _money(j['loan_limit']),
      loanPurpose = asString(j['loan_purpose']),
      business = [
        for (final f in (j['business'] is List ? j['business'] as List : const []))
          if (f is Map) (asString(f['label']), asString(f['value'])),
      ],
      otherOpenLoans = asString(j['other_open_loans']),
      term = asString(j['term']),
      product = asString(j['product']),
      minAmount = _money(j['min_amount']),
      maxAmount = _money(j['max_amount']),
      reason = asString(j['reason']),
      expectedImpact = asString(j['expected_impact']),
      hasOtherLoans = asString(j['has_existing_loans']),
      otherLoansDetails = asString(j['existing_loans_details']),
      infoStatus = asString(j['info_status']),
      infoRequest = asString(j['info_request']),
      infoResponse = asString(j['info_response']),
      makesOffer = j['makes_offer'] == true,
      nin = asString(j['nin']),
      ninVerified = j['nin_verified'] != false,
      repayment = RepaymentRecord.fromJson(j['repayment_record']);

  final int id;
  final String borrower;
  final String clientType;
  final String phone;
  final String status;
  final String appliedOn;
  final int requestedAmount;
  final int systemAmount;
  final int loanLimit;

  /// Staff loans: 'salary' or 'business'; '' for everyone else.
  final String loanPurpose;

  /// The business behind a staff business loan (label, value).
  final List<(String, String)> business;

  /// Other open loans of the same person, also on another account; '' when none.
  final String otherOpenLoans;
  final String term;
  final String product;
  final int minAmount;
  final int maxAmount;
  final String reason;
  final String expectedImpact;

  /// 'yes', 'no' or '' (applied before the question was asked).
  final String hasOtherLoans;
  final String otherLoansDetails;
  final String infoStatus;
  final String infoRequest;
  final String infoResponse;

  /// Customer loans become an offer the client accepts or rejects.
  final bool makesOffer;
  final String nin;
  final bool ninVerified;

  /// Null when the server does not send it or could not work it out.
  final RepaymentRecord? repayment;

  bool get infoRequested => infoStatus == 'requested';
}

class Officer {
  const Officer(this.id, this.name);
  final int id;
  final String name;
}

class PendingLoans {
  const PendingLoans(this.loans, this.officers);
  final List<PendingLoan> loans;
  final List<Officer> officers;
}

/// A loan product an unpaid loan may be moved to.
class ProductChoice {
  ProductChoice.fromJson(Map<String, dynamic> j)
    : id = asInt(j['id']),
      name = asString(j['name']),
      minAmount = _money(j['min_amount']),
      maxAmount = _money(j['max_amount']),
      term = asString(j['term']);

  final int id;
  final String name;
  final int minAmount;
  final int maxAmount;
  final String term;
}

/// A loan not yet paid out, which an admin may change.
class EditableLoan {
  EditableLoan.fromJson(Map<String, dynamic> j)
    : id = asInt(j['id']),
      borrower = asString(j['borrower']),
      clientType = asString(j['client_type']),
      phone = asString(j['phone']),
      status = asString(j['status']),
      loanPurpose = asString(j['loan_purpose']),
      amount = _money(j['amount']),
      requestedAmount = _money(j['requested_amount']),
      term = asString(j['term']),
      productId = asInt(j['product_id']),
      product = asString(j['product']),
      reason = asString(j['reason']),
      appliedOn = asString(j['applied_on']),
      makesOffer = j['makes_offer'] == true,
      products = [for (final m in asMapList(j['products'])) ProductChoice.fromJson(m)];

  final int id;
  final String borrower;
  final String clientType;
  final String loanPurpose;
  final String phone;
  final String status;
  final int amount;
  final int requestedAmount;
  final String term;
  final int productId;
  final String product;
  final String reason;
  final String appliedOn;

  /// A change sends the client a new offer to accept or reject.
  final bool makesOffer;

  /// Empty when the product cannot be changed (startups, organisations).
  final List<ProductChoice> products;
}

/// A request to add to a loan being repaid, waiting for an admin.
class TopupRequest {
  TopupRequest.fromJson(Map<String, dynamic> j)
    : id = asInt(j['id']),
      loanId = asInt(j['loan_id']),
      borrower = asString(j['borrower']),
      clientType = asString(j['client_type']),
      phone = asString(j['phone']),
      status = asString(j['status']),
      amount = _money(j['amount']),
      months = asInt(j['months']),
      currentAmount = _money(j['current_amount']),
      currentBalance = _money(j['current_balance']),
      dueDate = asString(j['due_date']),
      requestedOn = asString(j['requested_on']),
      notes = asString(j['notes']),
      infoRequest = asString(j['info_request']),
      officerResponse = asString(j['officer_response']);

  final int id;
  final int loanId;
  final String borrower;
  final String clientType;
  final String phone;
  final String status;
  final int amount;
  final int months;
  final int currentAmount;
  final int currentBalance;
  final String dueDate;
  final String requestedOn;
  final String notes;
  final String infoRequest;
  final String officerResponse;
}

class PendingTopups {
  const PendingTopups(this.topups, this.officers);
  final List<TopupRequest> topups;
  final List<Officer> officers;
}

/// An approved loan waiting for its money to be sent.
class LoanPayout {
  LoanPayout.fromJson(Map<String, dynamic> j)
    : id = asInt(j['id']),
      borrower = asString(j['borrower']),
      clientType = asString(j['client_type']),
      phone = asString(j['phone']),
      amount = _money(j['amount']),
      processingFee = _money(j['processing_fee']),
      netPayout = _money(j['net_payout']),
      term = asString(j['term']),
      appliedOn = asString(j['applied_on']),
      payTo = asString(j['pay_to']);

  final int id;
  final String borrower;
  final String clientType;
  final String phone;
  final int amount;
  final int processingFee;
  final int netPayout;
  final String term;
  final String appliedOn;
  final String payTo;
}

/// An approved top-up waiting for its money to be sent.
class TopupPayout {
  TopupPayout.fromJson(Map<String, dynamic> j)
    : id = asInt(j['id']),
      loanId = asInt(j['loan_id']),
      borrower = asString(j['borrower']),
      clientType = asString(j['client_type']),
      phone = asString(j['phone']),
      amount = _money(j['amount']),
      months = asInt(j['months']),
      requestedOn = asString(j['requested_on']),
      currentBalance = _money(j['current_balance']);

  final int id;
  final int loanId;
  final String borrower;
  final String clientType;
  final String phone;
  final int amount;
  final int months;
  final String requestedOn;
  final int currentBalance;
}

class Disbursements {
  const Disbursements(this.loans, this.topups, this.methods, {this.takesDate = false});
  final List<LoanPayout> loans;
  final List<TopupPayout> topups;
  final List<BoChoice> methods;

  /// The server saves the date paid out. An older one would ignore it and
  /// record today, so the date is not asked for then.
  final bool takesDate;
}

/// A repayment a client sent with a slip, waiting for review.
class PaymentSlip {
  PaymentSlip.fromJson(Map<String, dynamic> j)
    : id = asInt(j['id']),
      loanId = asInt(j['loan_id']),
      borrower = asString(j['borrower']),
      clientType = asString(j['client_type']),
      phone = asString(j['phone']),
      amount = _money(j['amount']),
      loanBalance = _money(j['loan_balance']),
      sentOn = asString(j['sent_on']),
      method = asString(j['method']),
      reference = asString(j['reference']),
      hasSlip = j['has_slip'] == true;

  final int id;
  final int loanId;
  final String borrower;
  final String clientType;
  final String phone;
  final int amount;
  final int loanBalance;
  final String sentOn;
  final String method;
  final String reference;
  final bool hasSlip;
}

class SlipFile {
  const SlipFile(this.mime, this.bytes);
  final String mime;
  final Uint8List bytes;
  bool get isImage => mime.startsWith('image/');
}

/// A loan being repaid with no record of its money being sent.
class UnrecordedPayout {
  UnrecordedPayout.fromJson(Map<String, dynamic> j)
    : id = asInt(j['id']),
      borrower = asString(j['borrower']),
      clientType = asString(j['client_type']),
      phone = asString(j['phone']),
      amount = _money(j['amount']),
      balance = _money(j['balance']),
      status = asString(j['status']),
      approvedOn = asString(j['approved_on']),
      appliedOn = asString(j['applied_on']),
      hasPayment = j['has_payment'] == true;

  final int id;
  final String borrower;
  final String clientType;
  final String phone;
  final int amount;
  final int balance;
  final String status;
  final String approvedOn;
  final String appliedOn;

  /// Loans with repayments cannot be moved back.
  final bool hasPayment;
}

class PayoutChecks {
  const PayoutChecks(this.loans, this.methods, {this.takesEarlyDate = false});
  final List<UnrecordedPayout> loans;
  final List<BoChoice> methods;

  /// The server accepts a date before the loan was entered.
  final bool takesEarlyDate;
}

/// A loan or top-up whose payout is recorded, to correct its date.
class PaidOut {
  PaidOut.fromJson(Map<String, dynamic> j, {required this.topup})
    : id = asInt(j['id']),
      loanId = asInt(j['loan_id']),
      borrower = asString(j['borrower']),
      clientType = asString(j['client_type']),
      amount = _money(j['amount']),
      paidOn = asString(j['paid_on']),
      requestedOn = asString(j['requested_on']),
      dueOn = asString(j['due_on']),
      canMoveDue = j['can_move_due'] == true;

  final bool topup;
  final int id;
  final int loanId;
  final String borrower;
  final String clientType;
  final int amount;
  final String paidOn;
  final String requestedOn;
  final String dueOn;

  /// Admins may move a running loan's due date with it.
  final bool canMoveDue;
}

/// The back-office actions of api.php (backoffice_api.php on the server).
/// Every action returns the server's message on success.
class BackOfficeApi {
  BackOfficeApi(this.api);
  final ApiClient api;

  Future<Map<String, dynamic>> _data(String action, [Map<String, dynamic> body = const {}]) async =>
      asMap((await api.call(action, body))['data']);

  Future<String> _send(String action, Map<String, dynamic> body) async => asString((await api.call(action, body))['message']);

  Future<BoSummary> summary() async => BoSummary.fromJson(await _data('bo_summary'));

  Future<PendingLoans> pendingLoans() async {
    final d = await _data('bo_pending_loans');
    return PendingLoans(
      [for (final m in asMapList(d['loans'])) PendingLoan.fromJson(m)],
      [for (final m in asMapList(d['officers'])) Officer(asInt(m['id']), asString(m['name']))],
    );
  }

  /// [offerChoice] is requested, system or custom (customer loans only).
  Future<String> approveLoan(
    int loanId, {
    String offerChoice = 'requested',
    int? customAmount,
    bool ninVerified = false,
    String ninReference = '',
    String comments = '',
  }) => _send('bo_review_loan', {
    'loan_id': loanId,
    'decision': 'approve',
    'offer_choice': offerChoice,
    'custom_amount': ?customAmount,
    'nin_verified': ninVerified,
    'nin_reference': ninReference.trim(),
    'comments': comments.trim(),
  });

  Future<String> rejectLoan(int loanId, String reason) =>
      _send('bo_review_loan', {'loan_id': loanId, 'decision': 'reject', 'reason': reason.trim()});

  Future<String> requestInfo(int loanId, {required int officerId, required String details}) => _send('bo_review_loan', {
    'loan_id': loanId,
    'decision': 'request_info',
    'officer_id': officerId,
    'info_details': details.trim(),
  });

  Future<List<EditableLoan>> editableLoans() async =>
      [for (final m in asMapList((await _data('bo_editable_loans'))['loans'])) EditableLoan.fromJson(m)];

  /// [productId] 0 keeps the loan's product.
  Future<String> editLoan(int loanId, {required int amount, int productId = 0, String reason = '', String note = ''}) =>
      _send('bo_edit_loan', {'loan_id': loanId, 'amount': amount, 'product_id': productId, 'reason': reason.trim(), 'note': note.trim()});

  Future<PendingTopups> pendingTopups() async {
    final d = await _data('bo_pending_topups');
    return PendingTopups(
      [for (final m in asMapList(d['topups'])) TopupRequest.fromJson(m)],
      [for (final m in asMapList(d['officers'])) Officer(asInt(m['id']), asString(m['name']))],
    );
  }

  Future<String> approveTopup(int topupId, {String comments = ''}) =>
      _send('bo_review_topup', {'topup_id': topupId, 'decision': 'approve', 'comments': comments.trim()});

  Future<String> rejectTopup(int topupId, String reason) =>
      _send('bo_review_topup', {'topup_id': topupId, 'decision': 'reject', 'reason': reason.trim()});

  Future<String> requestTopupInfo(int topupId, {required int officerId, required String details}) => _send('bo_review_topup', {
    'topup_id': topupId,
    'decision': 'request_info',
    'officer_id': officerId,
    'info_details': details.trim(),
  });

  Future<Disbursements> disbursements() async {
    final d = await _data('bo_disbursements');
    return Disbursements(
      [for (final m in asMapList(d['loans'])) LoanPayout.fromJson(m)],
      [for (final m in asMapList(d['topups'])) TopupPayout.fromJson(m)],
      BoChoice.list(d['methods']),
      takesDate: d['paid_on'] == true,
    );
  }

  /// Records that the money was sent. [topup] for a top-up, else a loan.
  /// [paidOn] is YYYY-MM-DD, null for today; [enteredLate] allows a date
  /// before the request.
  Future<String> disburse({
    required int id,
    required bool topup,
    required String method,
    String reference = '',
    String notes = '',
    String? paidOn,
    bool enteredLate = false,
  }) =>
      _send('bo_disburse', {
        'kind': topup ? 'topup' : 'loan',
        'id': id,
        'method': method,
        'reference': reference.trim(),
        'notes': notes.trim(),
        'paid_on': ?paidOn,
        if (paidOn != null) 'entered_late': enteredLate,
      });

  Future<List<PaymentSlip>> paymentSlips() async =>
      [for (final m in asMapList((await _data('bo_payment_slips'))['slips'])) PaymentSlip.fromJson(m)];

  Future<SlipFile> slipFile(int paymentId) async {
    final d = await _data('bo_payment_slip_file', {'payment_id': paymentId});
    return SlipFile(asString(d['mime']), base64Decode(asString(d['base64'])));
  }

  /// [approvedAmount] when the slip shows a different amount from the one the client typed.
  Future<String> approveSlip(int paymentId, {int? approvedAmount}) =>
      _send('bo_review_slip', {'payment_id': paymentId, 'decision': 'approve', 'approved_amount': ?approvedAmount});

  Future<String> rejectSlip(int paymentId, String note) =>
      _send('bo_review_slip', {'payment_id': paymentId, 'decision': 'reject', 'note': note.trim()});

  Future<PayoutChecks> payoutChecks() async {
    final d = await _data('bo_payouts');
    return PayoutChecks(
      [for (final m in asMapList(d['loans'])) UnrecordedPayout.fromJson(m)],
      BoChoice.list(d['methods']),
      takesEarlyDate: d['entered_late'] == true,
    );
  }

  /// [date] is YYYY-MM-DD; [enteredLate] allows one before the request.
  Future<String> confirmPayout(
    int loanId, {
    required String date,
    required String method,
    String reference = '',
    String notes = '',
    bool enteredLate = false,
  }) =>
      _send('bo_answer_payout', {
        'loan_id': loanId,
        'decision': 'confirm',
        'date': date,
        'method': method,
        'reference': reference.trim(),
        'notes': notes.trim(),
        if (enteredLate) 'entered_late': true,
      });

  /// The latest paid-out loans, then top-ups. [q]: loan number, name, business, email or phone.
  Future<List<PaidOut>> paidOut(String q) async {
    final d = await _data('bo_paid_out', {'q': q.trim()});
    return [
      for (final m in asMapList(d['loans'])) PaidOut.fromJson(m, topup: false),
      for (final m in asMapList(d['topups'])) PaidOut.fromJson(m, topup: true),
    ];
  }

  /// [date] is YYYY-MM-DD.
  Future<String> correctPayoutDate(
    PaidOut p, {
    required String date,
    required String reason,
    required bool enteredLate,
    required bool moveDue,
  }) => _send('bo_correct_payout_date', {
    'kind': p.topup ? 'topup' : 'loan',
    'id': p.id,
    'date': date,
    'was': p.paidOn,
    'reason': reason.trim(),
    'entered_late': enteredLate,
    if (moveDue) 'move_due': true,
  });

  Future<String> movePayoutBack(int loanId, String reason) =>
      _send('bo_answer_payout', {'loan_id': loanId, 'decision': 'move_back', 'reason': reason.trim()});
}
