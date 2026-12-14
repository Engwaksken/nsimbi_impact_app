import 'dart:convert';
import 'dart:typed_data';

import '../api/api_client.dart';
import '../client/models.dart' show asMap, asMapList;

/// What a back-office account may do. The server decides (bo_summary); the
/// app only hides what it may not do.
class BoCaps {
  const BoCaps({this.reviewLoans = false, this.disburse = false, this.paymentSlips = false, this.checkPayouts = false});

  factory BoCaps.fromJson(Map<String, dynamic> j) => BoCaps(
    reviewLoans: j['review_loans'] == true,
    disburse: j['disburse'] == true,
    paymentSlips: j['payment_slips'] == true,
    checkPayouts: j['check_payouts'] == true,
  );

  final bool reviewLoans;
  final bool disburse;
  final bool paymentSlips;
  final bool checkPayouts;

  bool get any => reviewLoans || disburse || paymentSlips || checkPayouts;
}

class BoSummary {
  const BoSummary({required this.caps, this.pendingLoans = 0, this.toDisburse = 0, this.paymentSlips = 0, this.payoutsToCheck = 0});

  factory BoSummary.fromJson(Map<String, dynamic> j) {
    final c = asMap(j['counts']);
    return BoSummary(
      caps: BoCaps.fromJson(asMap(j['caps'])),
      pendingLoans: asInt(c['pending_loans']),
      toDisburse: asInt(c['to_disburse']),
      paymentSlips: asInt(c['payment_slips']),
      payoutsToCheck: asInt(c['payouts_to_check']),
    );
  }

  final BoCaps caps;
  final int pendingLoans;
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
      term = asString(j['term']),
      product = asString(j['product']),
      minAmount = _money(j['min_amount']),
      maxAmount = _money(j['max_amount']),
      reason = asString(j['reason']),
      expectedImpact = asString(j['expected_impact']),
      infoStatus = asString(j['info_status']),
      infoRequest = asString(j['info_request']),
      infoResponse = asString(j['info_response']),
      makesOffer = j['makes_offer'] == true,
      nin = asString(j['nin']),
      ninVerified = j['nin_verified'] != false;

  final int id;
  final String borrower;
  final String clientType;
  final String phone;
  final String status;
  final String appliedOn;
  final int requestedAmount;
  final int systemAmount;
  final int loanLimit;
  final String term;
  final String product;
  final int minAmount;
  final int maxAmount;
  final String reason;
  final String expectedImpact;
  final String infoStatus;
  final String infoRequest;
  final String infoResponse;

  /// Customer loans become an offer the client accepts or rejects.
  final bool makesOffer;
  final String nin;
  final bool ninVerified;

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
      payTo = asString(j['pay_to']);

  final int id;
  final String borrower;
  final String clientType;
  final String phone;
  final int amount;
  final int processingFee;
  final int netPayout;
  final String term;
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
      currentBalance = _money(j['current_balance']);

  final int id;
  final int loanId;
  final String borrower;
  final String clientType;
  final String phone;
  final int amount;
  final int months;
  final int currentBalance;
}

class Disbursements {
  const Disbursements(this.loans, this.topups, this.methods);
  final List<LoanPayout> loans;
  final List<TopupPayout> topups;
  final List<BoChoice> methods;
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
  const PayoutChecks(this.loans, this.methods);
  final List<UnrecordedPayout> loans;
  final List<BoChoice> methods;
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

  Future<Disbursements> disbursements() async {
    final d = await _data('bo_disbursements');
    return Disbursements(
      [for (final m in asMapList(d['loans'])) LoanPayout.fromJson(m)],
      [for (final m in asMapList(d['topups'])) TopupPayout.fromJson(m)],
      BoChoice.list(d['methods']),
    );
  }

  /// Records that the money was sent. [topup] for a top-up, else a loan.
  Future<String> disburse({required int id, required bool topup, required String method, String reference = '', String notes = ''}) =>
      _send('bo_disburse', {
        'kind': topup ? 'topup' : 'loan',
        'id': id,
        'method': method,
        'reference': reference.trim(),
        'notes': notes.trim(),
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
    return PayoutChecks([for (final m in asMapList(d['loans'])) UnrecordedPayout.fromJson(m)], BoChoice.list(d['methods']));
  }

  /// [date] is YYYY-MM-DD.
  Future<String> confirmPayout(int loanId, {required String date, required String method, String reference = '', String notes = ''}) =>
      _send('bo_answer_payout', {
        'loan_id': loanId,
        'decision': 'confirm',
        'date': date,
        'method': method,
        'reference': reference.trim(),
        'notes': notes.trim(),
      });

  Future<String> movePayoutBack(int loanId, String reason) =>
      _send('bo_answer_payout', {'loan_id': loanId, 'decision': 'move_back', 'reason': reason.trim()});
}
