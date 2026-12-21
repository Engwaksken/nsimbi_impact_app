import 'dart:convert';

import '../api/api_client.dart';
import '../client/client_api.dart' show ClientApi;
import '../client/models.dart' show asMap, otherLoansPayload;
import '../client/photo_source.dart';
import 'models.dart';

Map<String, String> _file(PickedPhoto p) => {'file_base64': base64Encode(p.bytes), 'file_name': p.name};

/// Startup actions of startup_eso_api.php. The server takes the startup from
/// the token; no startup or loan-owner id is ever sent.
class StartupApi {
  StartupApi(this.api);
  final ApiClient api;

  Future<StartupData> load() async => StartupData(asMap((await api.call('startup_get'))['data']));

  /// A new application, sent as PENDING. Returns the server's message.
  Future<String> requestLoan({
    required int amount,
    required int months,
    required String loanType,
    required String financingParty,
    required String notes,
    required String expectedImpact,
    required String? hasOtherLoans,
    String otherLoansDetails = '',
    required List<PickedPhoto> attachments,
  }) async {
    final res = await api.call(
      'startup_request_loan',
      {
        'amount': amount,
        'months': months,
        'loan_type': loanType,
        'financing_party': financingParty.trim(),
        'notes': notes.trim(),
        'expected_impact': expectedImpact.trim(),
        ...otherLoansPayload(hasOtherLoans, otherLoansDetails),
        'attachments': [for (final a in attachments) _file(a)],
      },
      ClientApi.uploadTimeout,
    );
    return asString(res['message']);
  }

  /// A repayment with its slip; staff confirm it before the balance changes.
  Future<String> payLoan({
    required int loanId,
    required int amount,
    required String method,
    required String reference,
    required PickedPhoto slip,
  }) async {
    final res = await api.call(
      'startup_pay_loan',
      {
        'loan_id': loanId,
        'amount': amount,
        'payment_method': method,
        'reference': reference.trim(),
        'slip_base64': base64Encode(slip.bytes),
        'slip_name': slip.name,
      },
      ClientApi.uploadTimeout,
    );
    return asString(res['message']);
  }

  Future<void> updateContact(Map<String, String> values) async {
    await api.call('startup_update_contact', {for (final f in startupContactFields) f: values[f] ?? ''});
  }
}

/// ESO actions: the ESO's own startups, and registering a new one.
class EsoApi {
  EsoApi(this.api);
  final ApiClient api;

  Future<EsoData> load() async => EsoData(asMap((await api.call('eso_get'))['data']));

  /// Registers a startup waiting for approval. [documents] maps a document
  /// type code to its photo. Returns the server's message.
  Future<String> addStartup(Map<String, String> fields, Map<String, PickedPhoto> documents) async {
    final res = await api.call(
      'eso_add_startup',
      {
        for (final f in esoStartupFields) f: fields[f] ?? '',
        'documents': {for (final e in documents.entries) e.key: _file(e.value)},
      },
      ClientApi.uploadTimeout,
    );
    return asString(res['message']);
  }
}
