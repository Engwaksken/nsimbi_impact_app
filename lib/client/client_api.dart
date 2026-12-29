import 'dart:convert';

import '../api/api_client.dart';
import '../staff/models.dart' show formatDateTime;
import 'models.dart';
import 'photo_source.dart';

/// The member actions of api.php and books_api.php. The server takes the
/// client from the token; no client id is ever sent.
class ClientApi {
  ClientApi(this.api);
  final ApiClient api;

  /// Photos travel as base64 in the JSON body, so allow longer on slow lines.
  static const uploadTimeout = Duration(seconds: 120);

  Future<Map<String, dynamic>> client() async => asMap((await api.call('get_client'))['data']);

  Future<List<Map<String, dynamic>>> loans() async => asMapList((await api.call('get_loans'))['loans']);

  /// Newest first; the server marks them read.
  Future<List<Map<String, dynamic>>> notifications() async =>
      asMapList(asMap((await api.call('get_notifications'))['data'])['notifications']);

  Future<LoanTerms> loanTerms() async => LoanTerms.fromJson(asMap((await api.call('get_loan_terms'))['data']));

  /// Returns the server's confirmation message.
  Future<String> requestLoan({
    required int productId,
    required int amount,
    required String loanReason,
    required String expectedImpact,
    required String? hasOtherLoans,
    String otherLoansDetails = '',
    Map<String, String> staffFields = const {},
  }) async {
    final res = await api.call('request_loan', {
      'product_id': productId,
      'amount': amount,
      'loan_reason': loanReason.trim(),
      'expected_impact': expectedImpact.trim(),
      ...otherLoansPayload(hasOtherLoans, otherLoansDetails),
      // Staff: the kind of loan, the business and where to send the money.
      ...staffFields,
    });
    return asString(res['message']);
  }

  Future<String> respondToOffer({required int loanId, required bool accept}) async {
    final res = await api.call('respond_loan_offer', {'loan_id': loanId, 'decision': accept ? 'accept' : 'reject'});
    return asString(res['message']);
  }

  /// Sends a repayment with its slip. The server records it as PENDING; the
  /// balance changes only when a loan officer approves the slip.
  Future<String> payLoan({
    required int loanId,
    required int amount,
    required String method,
    required String reference,
    required PickedPhoto slip,
  }) async {
    final res = await api.call(
      'pay_loan',
      {
        'loan_id': loanId,
        'amount': amount,
        'payment_method': method,
        'reference': reference.trim(),
        'slip_base64': base64Encode(slip.bytes),
        'slip_name': slip.name,
      },
      uploadTimeout,
    );
    return asString(res['message']);
  }

  /// Saves contact details only (update_client_contact). The server leaves
  /// the name, NIN, business figures, score and limit alone. Returns the
  /// saved values.
  Future<Map<String, dynamic>> updateContact(Map<String, String> fields) async =>
      asMap((await api.call('update_client_contact', fields))['data']);

  Future<CreditInfo> creditInfo() async => CreditInfo.fromJson(asMap((await api.call('get_credit_evidence'))['data']));

  Future<String> uploadCreditDoc({required String docType, required PickedPhoto photo}) async {
    final res = await api.call(
      'upload_credit_evidence',
      {'doc_type': docType, 'file_base64': base64Encode(photo.bytes), 'file_name': photo.name},
      uploadTimeout,
    );
    return asString(res['message']);
  }

  /* ---------------------------------------------------------- books ---- */

  static String _now() => '${formatDateTime(DateTime.now())}:00';

  /// Reads a typed sentence such as "sold 3 bags of sugar 15000" into draft
  /// lines, which the client checks before saving.
  /// [language]: en, lg or sw, the language the words are in.
  Future<({int bookInputId, List<BookEntry> drafts})> parseBookInput(String text, {String language = 'en'}) async {
    final d = asMap((await api.call('parse_book_input', {'raw_text': text.trim(), 'language': language, 'client_date': _now()}, uploadTimeout))['data']);
    return (
      bookInputId: asInt(d['book_input_id']),
      drafts: [for (final e in asMapList(d['entries'])) BookEntry.fromJson(e)],
    );
  }

  Future<List<BookEntry>> confirmBookEntries(int bookInputId, List<BookEntry> entries) async {
    final d = asMap((await api.call('confirm_book_entries', {
      'book_input_id': bookInputId,
      'entries': [for (final e in entries) e.toConfirmJson()],
    }))['data']);
    return [for (final e in asMapList(d['entries'])) BookEntry.fromJson(e)];
  }

  Future<void> rejectBookInput(int bookInputId) => api.call('reject_book_input', {'book_input_id': bookInputId});

  Future<({List<BookEntry> entries, bool hasMore})> bookEntries({int offset = 0, String query = ''}) async {
    final d = asMap((await api.call('get_book_entries', {'offset': offset, if (query.trim().isNotEmpty) 'q': query.trim()}))['data']);
    return (entries: [for (final e in asMapList(d['entries'])) BookEntry.fromJson(e)], hasMore: d['has_more'] == true);
  }

  /// [period]: today, week or month (to date).
  Future<BookSummary> bookSummary(String period) async =>
      BookSummary.fromJson(asMap((await api.call('get_book_summary', {'period': period, 'client_date': _now()}))['data']));

  /// [period]: week or month; [offset] 0 = this one, 1 = the one before.
  Future<BookReport> bookReport(String period, int offset) async =>
      BookReport(asMap((await api.call('get_book_report', {'period': period, 'offset': offset, 'client_date': _now()}))['data']));

  Future<void> deleteBookEntry(int id) => api.call('delete_book_entry', {'id': id});
}
