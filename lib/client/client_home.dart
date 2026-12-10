import 'package:flutter/material.dart';

import '../api/api_client.dart';
import '../auth/user.dart';
import '../services.dart';
import '../staff/models.dart' show ugx, parseDate, shortDate;
import '../theme.dart';
import '../ui/common.dart';

/// Client (member) home: the client's own profile summary, current loan and
/// loan history, read from the same endpoints as the existing Android app
/// (get_client, get_loans). The server returns only the signed-in client's
/// records. Applying, paying and bookkeeping stay in the existing Android app
/// until they are rebuilt here.
class ClientHome extends StatefulWidget {
  const ClientHome({super.key, required this.user});
  final AppUser user;

  @override
  State<ClientHome> createState() => _ClientHomeState();
}

class _ClientHomeState extends State<ClientHome> {
  Map<String, dynamic>? _client;
  List<Map<String, dynamic>> _loans = [];
  bool _loading = true;
  String? _error;
  bool _noProfile = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  Future<void> _load() async {
    final api = ServicesScope.of(context).api;
    setState(() {
      _loading = true;
      _error = null;
      _noProfile = false;
    });
    try {
      final c = await api.call('get_client');
      final loans = await api.call('get_loans');
      if (!mounted) return;
      setState(() {
        _client = (c['data'] is Map) ? (c['data'] as Map).cast<String, dynamic>() : {};
        _loans = [
          for (final l in (loans['loans'] as List? ?? const []))
            if (l is Map) l.cast<String, dynamic>(),
        ];
      });
    } on ApiException catch (e) {
      if (!mounted) return;
      if (e.statusCode == 404) {
        setState(() => _noProfile = true);
      } else {
        setState(() => _error = describeError(context, e));
      }
    } catch (e) {
      if (mounted) setState(() => _error = describeError(context, e));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = _client;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Nsimbi Impact'),
        actions: [
          IconButton(tooltip: 'Sign out', icon: const Icon(Icons.logout), onPressed: () => ServicesScope.of(context).auth.signOut()),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: _load,
        child: ListView(
          padding: const EdgeInsets.all(20),
          children: [
            Text('Hello, ${widget.user.fname.isNotEmpty ? widget.user.fname : widget.user.displayName}',
                key: const Key('client-greeting'), style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w700)),
            const SizedBox(height: 16),
            if (_error != null) MessageBox(text: _error!, action: TextButton(onPressed: _load, child: const Text('Retry'))),
            if (_noProfile)
              const MessageBox(
                kind: MessageKind.info,
                text: 'Your member details are not available in the app yet. Please contact the Nsimbi office.',
              ),
            if (_loading) const Loading(),
            if (!_loading && c != null) ...[
              _summary(c),
              const SectionTitle('LOAN HISTORY'),
              if (_loans.isEmpty) const Text('No loans yet.'),
              for (final l in _loans) ...[
                Card(
                  child: ListTile(
                    title: Text(ugx(asInt(l['loan_amount']))),
                    subtitle: Text([
                      _statusLabel(asString(l['loan_status'])),
                      if (parseDate(asString(l['loan_start_date'])) != null) 'Started ${shortDate(parseDate(asString(l['loan_start_date']))!)}',
                    ].join(' · ')),
                    trailing: asInt(l['loan_balance']) > 0 ? Text('Balance\n${ugx(asInt(l['loan_balance']))}', textAlign: TextAlign.end) : null,
                  ),
                ),
                const SizedBox(height: 8),
              ],
              const SizedBox(height: 16),
              const MessageBox(
                kind: MessageKind.info,
                text: 'To apply for a loan, pay or keep your books, use the Nsimbi Impact app you have now. Those features are coming to this app.',
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _summary(Map<String, dynamic> c) {
    final status = asString(c['loan_status']);
    final balance = asInt(c['loan_balance']);
    final due = parseDate(asString(c['next_payment']).isNotEmpty ? asString(c['next_payment']) : asString(c['due_date']));
    return Card(
      color: Brand.blueTint,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('Current loan', style: TextStyle(color: Brand.muted)),
            const SizedBox(height: 4),
            Text(_statusLabel(status), style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
            if (balance > 0) ...[
              const SizedBox(height: 8),
              Text('Balance ${ugx(balance)}', style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800, color: Brand.blue)),
            ],
            if (due != null && balance > 0) Text('Next payment by ${shortDate(due)}'),
            const Divider(height: 24),
            Row(
              children: [
                Expanded(child: Text('Loan limit\n${ugx(asInt(c['loan_limit']))}')),
                Expanded(child: Text('Credit score\n${asString(c['credit_score']).isEmpty ? '–' : asString(c['credit_score'])}')),
              ],
            ),
          ],
        ),
      ),
    );
  }

  static String _statusLabel(String s) {
    switch (s.toUpperCase()) {
      case 'OUTSTANDING':
        return 'Active loan';
      case 'OVERDUE':
        return 'Overdue';
      case 'CLEARED':
        return 'Paid in full';
      case 'PENDING':
        return 'Application being reviewed';
      case 'OFFERED':
        return 'Offer waiting for your answer';
      case 'REJECTED':
        return 'Not approved';
      case '':
      case 'NONE':
        return 'No current loan';
    }
    return s[0].toUpperCase() + s.substring(1).toLowerCase();
  }
}
