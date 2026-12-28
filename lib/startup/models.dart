import '../api/api_client.dart';
import '../client/models.dart' show asMap, asMapList, LoanStatus, looksLikePhone, parseShillings;
import '../l10n/l10n.dart';
import '../staff/models.dart' show ugx;

/// Data for startups (startup_get) and ESOs (eso_get) in startup_eso_api.php.

class StartupLoan {
  StartupLoan(Map<String, dynamic> j)
    : id = asInt(j['id']),
      loanType = asString(j['loan_type']),
      typeLabel = asString(j['type_label']),
      amount = asInt(j['amount']),
      interestRate = asDouble(j['interest_rate']),
      months = asInt(j['months']),
      paid = asInt(j['paid']),
      pendingPayments = asInt(j['pending_payments']),
      balance = asInt(j['balance']),
      dueDate = asString(j['due_date']),
      nextPayment = asString(j['next_payment']),
      lateAmount = asInt(j['late_amount']),
      appliedOn = asString(j['applied_on']),
      status = asString(j['status']).toUpperCase(),
      canPay = j['can_pay'] == true,
      rejectionReason = asString(j['rejection_reason']);

  final int id;
  final String loanType;
  final String typeLabel;
  final int amount;
  final double interestRate;
  final int months;
  final int paid;
  final int pendingPayments;
  final int balance;
  final String dueDate;

  /// The next installment's date; '' from servers that don't send it.
  final String nextPayment;
  final int lateAmount;
  final String appliedOn;
  final String status;
  final bool canPay;
  final String rejectionReason;

  bool get owing => status == LoanStatus.outstanding || status == LoanStatus.overdue;

  /// Startups are contacted about offers by the team; there is nothing to answer in the app.
  String get statusLabel => switch (status) {
    LoanStatus.offered => t('Offer made – we will contact you'),
    LoanStatus.approved => t('Approved – money being sent to you'),
    _ => LoanStatus.label(status),
  };
}

class StartupPayment {
  StartupPayment(Map<String, dynamic> j)
    : id = asInt(j['id']),
      loanId = asInt(j['loan_id']),
      amount = asInt(j['amount']),
      date = asString(j['date']),
      status = asString(j['status']).toUpperCase(),
      reviewNote = asString(j['review_note']);
  final int id;
  final int loanId;
  final int amount;
  final String date;
  final String status;
  final String reviewNote;
}

class FinancingType {
  FinancingType(Map<String, dynamic> j)
    : code = asString(j['code']),
      english = asString(j['label']),
      document = asString(j['document']),
      hint = asString(j['hint']);
  final String code;

  /// The server's English label; translated when shown.
  final String english;

  /// What must be attached ('' when nothing is required).
  final String document;
  final String hint;
  String get label => serverPhrase(english);
  String get hintText => serverPhrase(hint);
  String get documentText => serverPhrase(document);
}

class LoanPeriod {
  const LoanPeriod(this.months, this.rate);
  final int months;

  /// Interest for the whole period, in percent (startup_loan_rate).
  final double rate;

  String get label {
    final r = rate == rate.roundToDouble() ? rate.toStringAsFixed(0) : rate.toStringAsFixed(1);
    return months == 1 ? t('1 month · {rate}% interest', {'rate': r}) : t('{months} months · {rate}% interest', {'months': '$months', 'rate': r});
  }

  /// Interest on [amount] for this period, rounded to the shilling.
  int interestOn(int amount) => (amount * rate / 100).round();
}

class StartupData {
  StartupData(Map<String, dynamic> d)
    : profile = asMap(d['startup']),
      loans = [for (final l in asMapList(d['loans'])) StartupLoan(l)],
      payments = [for (final p in asMapList(d['payments'])) StartupPayment(p)],
      financingTypes = [for (final f in asMapList(d['loan_types'])) FinancingType(f)],
      periods = [for (final p in asMapList(d['periods'])) LoanPeriod(asInt(p['months']), asDouble(p['rate']))],
      districts = [for (final x in (d['districts'] is List ? d['districts'] as List : const [])) asString(x)];

  final Map<String, dynamic> profile;
  final List<StartupLoan> loans;
  final List<StartupPayment> payments;
  final List<FinancingType> financingTypes;
  final List<LoanPeriod> periods;
  final List<String> districts;

  String get companyName => asString(profile['company_name']);

  /// Approved by the team (applications are only taken then).
  bool get approved => profile['approved'] == true;

  /// Approved and no application or loan is open.
  bool get canApply => profile['can_apply'] == true;

  /// The loan that is being repaid, if any.
  StartupLoan? get current {
    for (final l in loans) {
      if (l.owing) return l;
    }
    return null;
  }

  /// An application still with the team (newest first).
  StartupLoan? get inReview {
    for (final l in loans) {
      if (LoanStatus.underReview(l.status) || l.status == LoanStatus.offered || l.status == LoanStatus.approved) return l;
    }
    return null;
  }
}

/// Mirrors startup_request_loan's checks, so most mistakes show at once.
Map<String, String> validateStartupLoan({
  required String amountText,
  required LoanPeriod? period,
  required FinancingType? type,
  required int attachments,
  required String reason,
  required String impact,
}) {
  final errors = <String, String>{};
  final amount = parseShillings(amountText, maxDigits: 10);
  if (amount == null || amount == 0) {
    errors['amount'] = t('Enter the amount you need, in whole shillings.');
  } else if (amount < 1000) {
    errors['amount'] = t('The loan amount must be at least {amount}.', {'amount': ugx(1000)});
  } else if (amount > 1000000000) {
    errors['amount'] = t('Enter the amount in whole shillings.');
  }
  if (period == null) errors['months'] = t('Choose how long you need to repay.');
  if (type == null) {
    errors['loan_type'] = t('Choose the type of loan.');
  } else if (type.document.isNotEmpty && attachments == 0) {
    errors['attachments'] = t('Attach a photo of the {document}.', {'document': serverPhrase(type.document)});
  }
  if (attachments > startupAttachmentMax) {
    errors['attachments'] = t('Attach up to {count} files.', {'count': '$startupAttachmentMax'});
  }
  if (reason.trim().isEmpty) errors['notes'] = t('Tell us the reason for the loan.');
  if (impact.trim().isEmpty) errors['expected_impact'] = t('Tell us the growth or impact you expect from the loan.');
  return errors;
}

/// LOAN_ATTACHMENT_MAX_FILES.
const startupAttachmentMax = 5;

const startupContactFields = ['phone', 'email', 'company_location', 'district'];

Map<String, String> validateStartupContact(Map<String, String> v, List<String> districts) {
  final errors = <String, String>{};
  final phone = v['phone']?.trim() ?? '';
  if (phone.isEmpty) {
    errors['phone'] = t('Enter a phone number.');
  } else if (!looksLikePhone(phone)) {
    errors['phone'] = t('Enter a valid phone number, e.g. 0772 123456.');
  }
  final email = v['email']?.trim() ?? '';
  if (!looksLikeEmail(email)) errors['email'] = t('Enter a valid email address.');
  if ((v['company_location']?.trim() ?? '').isEmpty) errors['company_location'] = t('Enter where the business is located.');
  final district = v['district']?.trim() ?? '';
  if (district.isNotEmpty && districts.isNotEmpty && !districts.contains(district)) {
    errors['district'] = t('Choose a district from the list.');
  }
  return errors;
}

bool looksLikeEmail(String v) => RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(v.trim());

/* ------------------------------------------------------------------ ESOs -- */

class EsoStartup {
  EsoStartup(Map<String, dynamic> j)
    : id = asInt(j['id']),
      companyName = asString(j['company_name']),
      ceoName = asString(j['ceo_name']),
      phone = asString(j['phone']),
      location = asString(j['location']),
      district = asString(j['district']),
      sector = asString(j['sector']),
      status = asString(j['status']).toLowerCase(),
      reviewNote = asString(j['review_note']),
      registeredOn = asString(j['registered_on']);
  final int id;
  final String companyName;
  final String ceoName;
  final String phone;
  final String location;
  final String district;
  final String sector;
  final String status;
  final String reviewNote;
  final String registeredOn;

  String get statusLabel => switch (status) {
    'pending' => t('Waiting for approval'),
    'active' => t('Approved'),
    'rejected' => t('Not approved'),
    'blocked' => t('Blocked'),
    'inactive' => t('Inactive'),
    _ => status,
  };
}

class StartupDocType {
  StartupDocType(Map<String, dynamic> j)
    : code = asString(j['code']),
      english = asString(j['label']),
      required = j['required'] == true,
      hint = asString(j['hint']);
  final String code;
  final String english;
  final bool required;
  final String hint;
  String get label => serverPhrase(english);
  String get hintText => serverPhrase(hint);
}

class EsoData {
  EsoData(Map<String, dynamic> d)
    : name = asString(asMap(d['eso'])['name']),
      startups = [for (final s in asMapList(d['startups'])) EsoStartup(s)],
      documentTypes = [for (final x in asMapList(d['document_types'])) StartupDocType(x)],
      districts = [for (final x in (d['districts'] is List ? d['districts'] as List : const [])) asString(x)],
      passwordMinLength = asInt(d['password_min_length'], 8);
  final String name;
  final List<EsoStartup> startups;
  final List<StartupDocType> documentTypes;
  final List<String> districts;
  final int passwordMinLength;
}

/// The fields of esos/add-startup.php, in form order.
const esoStartupFields = [
  'company_name', 'ceo_name', 'ceo_nin', 'phone', 'email', 'company_location', 'district', 'sector', 'registration_number',
  'tin', 'year_started', 'employees', 'description', 'bank_name', 'account_name', 'account_number', 'bank_branch',
  'username', 'password', 'password_confirm',
];

/// The checks startup_application_read makes, so most mistakes show before sending.
Map<String, String> validateEsoStartup(Map<String, String> v, {required int passwordMin, required List<String> districts}) {
  final errors = <String, String>{};
  String f(String k) => v[k]?.trim() ?? '';
  void need(String k, String message) {
    if (f(k).isEmpty) errors[k] = message;
  }

  need('company_name', t("Enter the startup's name."));
  need('ceo_name', t("Enter the founder or CEO's name."));
  need('company_location', t('Enter where the business is located.'));
  need('description', t('Say briefly what the business does.'));
  final nin = f('ceo_nin').toUpperCase().replaceAll(' ', '');
  if (nin.isEmpty) {
    errors['ceo_nin'] = t("Enter the founder's NIN.");
  } else if (!RegExp(r'^C[MF][A-Z0-9]{12}$').hasMatch(nin)) {
    errors['ceo_nin'] = t('A NIN has 14 characters and starts with CM or CF.');
  }
  final tin = f('tin');
  if (tin.isNotEmpty && !RegExp(r'^\d{10}$').hasMatch(tin)) errors['tin'] = t('A TIN has 10 digits. Leave it empty if there is none.');
  if (f('phone').isEmpty) {
    errors['phone'] = t('Enter a phone number.');
  } else if (!looksLikePhone(f('phone'))) {
    errors['phone'] = t('Enter a valid phone number, e.g. 0772 123456.');
  }
  if (!looksLikeEmail(f('email'))) errors['email'] = t('Enter a valid email address.');
  if (f('district').isNotEmpty && districts.isNotEmpty && !districts.contains(f('district'))) {
    errors['district'] = t('Choose a district from the list.');
  }
  final year = f('year_started');
  if (year.isNotEmpty) {
    final y = int.tryParse(year);
    if (y == null || y < 1950 || y > DateTime.now().year) errors['year_started'] = t('Enter the year the business started, e.g. 2021.');
  }
  final employees = f('employees');
  if (employees.isNotEmpty && int.tryParse(employees) == null) errors['employees'] = t('Numbers only.');
  final user = f('username');
  if (user.isEmpty) {
    errors['username'] = t('Choose a username for the founder.');
  } else if (!RegExp(r'^[A-Za-z0-9._-]{3,60}$').hasMatch(user)) {
    errors['username'] = t('Use 3 to 60 letters, numbers, dots, dashes or underscores.');
  }
  final pass = v['password'] ?? '';
  if (pass.length < passwordMin) {
    errors['password'] = t('The password needs at least {count} characters.', {'count': '$passwordMin'});
  } else if (pass != (v['password_confirm'] ?? '')) {
    errors['password_confirm'] = t('The two passwords are not the same.');
  }
  return errors;
}

/// The server's English labels for loan and document types, written out here
/// so they are translated (t() only finds phrases written in the app).
String serverPhrase(String english) => switch (english) {
  'Standard loan' => t('Standard loan'),
  'LPO financing' => t('LPO financing'),
  'Asset financing' => t('Asset financing'),
  'Local Purchase Order (LPO)' => t('Local Purchase Order (LPO)'),
  'Supplier invoice or pro-forma' => t('Supplier invoice or pro-forma'),
  'Working capital or another purpose. Attachments are optional.' => t('Working capital or another purpose. Attachments are optional.'),
  'Attach the LPO the business received from its buyer.' => t('Attach the LPO the business received from its buyer.'),
  'We buy the machine or equipment for the business. Attach the invoice or pro-forma from the supplier.' =>
    t('We buy the machine or equipment for the business. Attach the invoice or pro-forma from the supplier.'),
  'National ID of the founder / CEO' => t('National ID of the founder / CEO'),
  'Proof you may borrow for this business' => t('Proof you may borrow for this business'),
  'URA TIN certificate' => t('URA TIN certificate'),
  'URSB registration certificate' => t('URSB registration certificate'),
  'A clear photo or scan of the front and back (one file, image or PDF).' => t('A clear photo of the front and back.'),
  'For example a board resolution or letter of authority signed by the directors, or the company form / business registration showing you as director, partner or owner.' =>
    t('For example a board resolution or letter of authority signed by the directors, or the company form / business registration showing the founder as director, partner or owner.'),
  'Optional.' => t('Optional.'),
  'Optional: certificate of incorporation or business name registration.' => t('Optional: certificate of incorporation or business name registration.'),
  _ => english,
};
