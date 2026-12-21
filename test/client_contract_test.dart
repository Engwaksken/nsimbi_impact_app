// Runs the client features' real API code against a running backend with a
// throwaway database. Skipped unless BACKEND_URL and MYSQL are set, because it
// moves a test loan through its states with SQL (staff steps happen on the web).
//   flutter test test/client_contract_test.dart \
//     --dart-define=BACKEND_URL=http://127.0.0.1:8097/api.php \
//     --dart-define=MYSQL="C:/xampp/mysql/bin/mysql.exe -u root -P 3399 -h 127.0.0.1 nsimbi_test"
// Needs the fixtures of tests/outreach_api_test.php (clientd_test) and an
// active "Contract Test Loan" product for the business category.
// The slip and document it uploads land in the backend's
// storage/client_documents/21/; delete that folder afterwards.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:nsimbi_impact/api/api_client.dart';
import 'package:nsimbi_impact/auth/auth_controller.dart';
import 'package:nsimbi_impact/auth/session_store.dart';
import 'package:nsimbi_impact/client/client_api.dart';
import 'package:nsimbi_impact/client/models.dart';
import 'package:nsimbi_impact/client/photo_source.dart';

import 'fakes.dart';

const backendUrl = String.fromEnvironment('BACKEND_URL');
const mysql = String.fromEnvironment('MYSQL');

Future<String> sql(String q) async {
  final parts = mysql.split(' ');
  final r = await Process.run(parts.first, [...parts.skip(1), '-N', '-e', q]);
  if (r.exitCode != 0) throw StateError('SQL failed: ${r.stderr}');
  return (r.stdout as String).trim();
}

void main() {
  final skip = backendUrl.isEmpty || mysql.isEmpty ? 'Set BACKEND_URL and MYSQL to run against a backend' : null;
  const clientId = 21; // clientd_test

  late ClientApi client;

  setUpAll(() async {
    if (skip != null) return;
    await sql('DELETE FROM payments WHERE loan_id IN (SELECT id FROM loan WHERE client_id = $clientId)');
    await sql('DELETE FROM loan WHERE client_id = $clientId');
    await sql('DELETE FROM book_entries WHERE user_id = $clientId');
    final api = ApiClient(endpoint: Uri.parse(backendUrl), timeout: const Duration(seconds: 60));
    final auth = AuthController(api: api, store: MemorySessionStore());
    await auth.signIn('clientd_test', 'Test-pass-1');
    client = ClientApi(api);
  });

  test('apply, offer, accept, pay with slip', () async {
    final before = await client.client();
    expect(LoanStatus.canApply(asString(before['loan_status'])), isTrue);

    final terms = await client.loanTerms();
    final product = terms.products.firstWhere((p) => p.name == 'Contract Test Loan');
    expect(product.minimumAmount, 50000);
    expect(validateLoanAmount('20000', product), isNotNull);

    final msg = await client.requestLoan(productId: product.id, amount: 300000, loanReason: 'Buy stock', expectedImpact: 'More sales', hasOtherLoans: 'yes', otherLoansDetails: 'SACCO, 200,000 left');
    expect(msg, contains('Application sent'));
    final pending = await client.client();
    expect(pending['loan_status'], 'PENDING');
    final loanId = asInt(pending['loan_id']);

    // A second application is refused while one is open.
    await expectLater(client.requestLoan(productId: product.id, amount: 100000, loanReason: 'Buy stock', expectedImpact: 'More sales', hasOtherLoans: 'no'),
        throwsA(isA<ApiException>().having((e) => e.statusCode, 'status', 422)));

    // Staff offer 250,000 (done on the web).
    await sql("UPDATE loan SET status = 'OFFERED', offer_amount = 250000, offered_at = NOW() WHERE id = $loanId");
    final offered = await client.client();
    expect(offered['loan_status'], 'OFFERED');
    final offer = LoanOffer(asMap(offered['offer']));
    expect(offer.loanId, loanId);
    expect(offer.approvedAmount, 250000);
    expect(offer.requestedAmount, 300000);
    expect(offer.totalRepayment, greaterThan(250000));
    expect(offer.scheduleLabel, isNotEmpty);

    await client.respondToOffer(loanId: loanId, accept: true);
    expect((await client.client())['loan_status'], 'APPROVED');

    // Staff disburse it (done on the web): now owed.
    await sql("UPDATE loan SET status = 'ACTIVE', amount = 250000, loan_balance = 287500 WHERE id = $loanId");
    final active = await client.client();
    expect(active['loan_status'], 'OUTSTANDING');
    expect(LoanStatus.canPay('OUTSTANDING', asInt(active['loan_balance'])), isTrue);

    final slip = PickedPhoto(FakePhotoSource.onePixelPng, 'slip.png');
    final paid = await client.payLoan(loanId: loanId, amount: 50000, method: 'mobile_money', reference: 'CT-${DateTime.now().millisecondsSinceEpoch}', slip: slip);
    expect(paid, contains('sent'));
    final after = await client.client();
    expect(asInt(after['pending_payment_total']), 50000);
    expect(asInt(after['loan_balance']), 287500, reason: 'balance waits for the slip review');
    expect(await sql("SELECT CONCAT(status, ' ', submitted_via, ' ', slip_mime) FROM payments WHERE loan_id = $loanId"), 'PENDING app image/png');

    final loans = await client.loans();
    expect(loans.map((l) => asInt(l['loan_id'])), contains(loanId));
  }, skip: skip);

  test('books: confirm drafts, summary, report, delete', () async {
    // parse_book_input needs the AI service; make the drafts it would make.
    await sql("INSERT INTO book_inputs (user_id, raw_text, language, created_at) VALUES ($clientId, 'sold sugar', 'en', NOW())");
    final inputId = int.parse(await sql('SELECT MAX(id) FROM book_inputs WHERE user_id = $clientId'));
    await sql("INSERT INTO book_entries (user_id, book_input_id, type, item_name, amount, entry_date, status, created_at) "
        "VALUES ($clientId, $inputId, 'sale', 'Sugar', 0, NOW(), 'draft', NOW()), ($clientId, $inputId, 'expense', 'Rent', 0, NOW(), 'draft', NOW())");
    final draftIds = (await sql("SELECT id FROM book_entries WHERE book_input_id = $inputId ORDER BY id")).split(RegExp(r'\s+')).map(int.parse).toList();

    final now = DateTime.now();
    String stamp(DateTime d) => '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')} 10:00:00';
    final saved = await client.confirmBookEntries(inputId, [
      BookEntry(id: draftIds[0], type: 'sale', itemName: 'Sugar', quantity: 3, unit: 'bags', amount: 15000, entryDate: stamp(now)),
      BookEntry(id: draftIds[1], type: 'expense', itemName: 'Rent', amount: 5000, entryDate: stamp(now)),
    ]);
    expect(saved.map((e) => e.status), everyElement('confirmed'));
    expect(saved.first.quantity, 3);

    final today = await client.bookSummary('today');
    expect(today.moneyIn, 15000);
    expect(today.moneyOut, 5000);

    final page = await client.bookEntries();
    expect(page.entries.map((e) => e.itemName), containsAll(['Sugar', 'Rent']));
    final found = await client.bookEntries(query: 'sug');
    expect(found.entries.map((e) => e.itemName), ['Sugar']);

    final report = await client.bookReport('month', 0);
    expect(report.sales, 15000);
    expect(report.expenses, 5000);
    expect(report.topItems, isNotEmpty);
    final earlier = await client.bookReport('week', 1);
    expect(earlier.sales, 0);

    await client.deleteBookEntry(saved.last.id!);
    expect((await client.bookSummary('today')).moneyOut, 0);

    // Without the AI key the server says so plainly instead of leaking details.
    await expectLater(client.parseBookInput('sold 2 bags of rice 20000'),
        throwsA(isA<ApiException>().having((e) => e.message, 'message', isNot(contains('Gemini')))));
  }, skip: skip);

  test('credit: score, document types and a photo upload', () async {
    final info = await client.creditInfo();
    expect(info.score, inInclusiveRange(0, 10));
    expect(info.types.map((t) => t.docType), containsAll(['mobile_money', 'utility_bill', 'business_records']));
    try {
      final msg = await client.uploadCreditDoc(docType: 'utility_bill', photo: PickedPhoto(FakePhotoSource.onePixelPng, 'bill.png'));
      expect(msg, isNotEmpty);
      final after = await client.creditInfo();
      expect(after.documents.map((d) => d.docType), contains('utility_bill'));
    } on ApiException catch (e) {
      // Without an AI provider configured the server may refuse; it must say so plainly.
      expect(e.message, isNot(contains('Exception')));
      markTestSkipped('Upload refused locally: ${e.message}');
    }
  }, skip: skip);
}
