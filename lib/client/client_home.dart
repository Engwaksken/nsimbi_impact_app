import 'package:flutter/material.dart';

import '../l10n/l10n.dart';
import '../ui/language_menu.dart';

import '../api/api_client.dart';
import '../auth/user.dart';
import '../services.dart';
import '../staff/models.dart' show ugx, parseDate, shortDate;
import '../theme.dart';
import '../ui/common.dart';
import 'apply_screen.dart';
import 'books_screen.dart';
import 'credit_screen.dart';
import 'models.dart';
import 'offer_screen.dart';
import 'pay_screen.dart';
import 'profile_screen.dart';
import '../ui/change_password_screen.dart';

/// Client (member) experience: loan summary and actions, books, and credit.
/// Every request is answered for the signed-in client only; the server takes
/// the client from the token.
class ClientHome extends StatefulWidget {
  const ClientHome({super.key, required this.user});
  final AppUser user;

  @override
  State<ClientHome> createState() => _ClientHomeState();
}

class _ClientHomeState extends State<ClientHome> {
  int _tab = 0;
  final Set<int> _visited = {0};

  List<String> get _titles => ['Nsimbi Impact', t('My books'), t('Credit score')];

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(_titles[_tab]),
        actions: [
          const LanguageMenu(),
          const ChangePasswordButton(),
          IconButton(tooltip: t('Sign out'), icon: const Icon(Icons.logout), onPressed: () => ServicesScope.of(context).auth.signOut()),
        ],
      ),
      body: IndexedStack(
        index: _tab,
        children: [
          LoansTab(user: widget.user),
          // Built when first opened, so signing in costs two requests, not five.
          if (_visited.contains(1)) const BooksTab() else const SizedBox.shrink(),
          if (_visited.contains(2)) const CreditTab() else const SizedBox.shrink(),
        ],
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _tab,
        onDestinationSelected: (i) => setState(() {
          _tab = i;
          _visited.add(i);
        }),
        destinations: [
          NavigationDestination(key: Key('tab-home'), icon: Icon(Icons.home_outlined), selectedIcon: Icon(Icons.home), label: t('Home')),
          NavigationDestination(
            key: Key('tab-books'),
            icon: Icon(Icons.menu_book_outlined),
            selectedIcon: Icon(Icons.menu_book),
            label: t('Books'),
          ),
          NavigationDestination(
            key: Key('tab-credit'),
            icon: Icon(Icons.speed_outlined),
            selectedIcon: Icon(Icons.speed),
            label: t('Credit'),
          ),
        ],
      ),
    );
  }
}

/// Current loan, what the client can do next, and loan history.
class LoansTab extends StatefulWidget {
  const LoansTab({super.key, required this.user});
  final AppUser user;

  @override
  State<LoansTab> createState() => _LoansTabState();
}

class _LoansTabState extends State<LoansTab> {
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
    final api = ServicesScope.of(context).client;
    setState(() {
      _loading = true;
      _error = null;
      _noProfile = false;
    });
    try {
      final c = await api.client();
      final loans = await api.loans();
      if (!mounted) return;
      setState(() {
        _client = c;
        _loans = loans;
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

  /// Opens a screen, then refreshes: whatever it did changes the loan.
  Future<void> _open(Widget screen) async {
    await Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => screen));
    if (mounted) await _load();
  }

  @override
  Widget build(BuildContext context) {
    final c = _client;
    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        key: const Key('client-home-list'),
        padding: const EdgeInsets.all(20),
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  t('Hello, {name}', {'name': widget.user.fname.isNotEmpty ? widget.user.fname : widget.user.displayName}),
                  key: const Key('client-greeting'),
                  style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w700),
                ),
              ),
              if (c != null)
                TextButton.icon(
                  key: const Key('action-profile'),
                  onPressed: () => _open(ProfileScreen(client: c)),
                  icon: const Icon(Icons.person_outline),
                  label: Text(t('My details')),
                ),
            ],
          ),
          const SizedBox(height: 16),
          if (_error != null)
            MessageBox(
              text: _error!,
              action: TextButton(onPressed: _load, child: Text(t('Retry'))),
            ),
          if (_noProfile)
            MessageBox(
              kind: MessageKind.info,
              text: t('Your member details are not available in the app yet. Please contact the Nsimbi office.'),
            ),
          if (_loading && c == null) const Loading(),
          if (c != null) ...[
            _summary(c),
            const SizedBox(height: 12),
            ..._actions(c),
            const SectionTitle('LOAN HISTORY'),
            if (_loans.isEmpty) Text(t('No loans yet.')),
            for (final l in _loans) ...[
              Card(
                child: ListTile(
                  title: Text(ugx(asInt(l['loan_amount']))),
                  subtitle: Text(
                    [
                      LoanStatus.label(asString(l['loan_status'])),
                      if (parseDate(asString(l['loan_start_date'])) != null)
                        t('Started {date}', {'date': shortDate(parseDate(asString(l['loan_start_date']))!)}),
                    ].join(' · '),
                  ),
                  trailing: _owes(asString(l['loan_status'])) && asInt(l['loan_balance']) > 0
                      ? Text('${t('Balance')}\n${ugx(asInt(l['loan_balance']))}', textAlign: TextAlign.end)
                      : null,
                ),
              ),
              const SizedBox(height: 8),
            ],
          ],
        ],
      ),
    );
  }

  /// A pending application carries a provisional balance; it is not owed yet.
  static bool _owes(String status) => const {LoanStatus.outstanding, LoanStatus.overdue}.contains(status.toUpperCase());

  List<Widget> _actions(Map<String, dynamic> c) {
    final status = asString(c['loan_status']).toUpperCase();
    final balance = asInt(c['loan_balance']);
    final offer = c['offer'] is Map ? LoanOffer(asMap(c['offer'])) : null;
    Widget gap(Widget w) => Padding(padding: const EdgeInsets.only(bottom: 8), child: w);
    return [
      if (status == LoanStatus.offered && offer != null)
        gap(
          FilledButton.icon(
            key: const Key('action-offer'),
            onPressed: () => _open(OfferScreen(offer: offer)),
            icon: const Icon(Icons.mark_email_unread_outlined),
            label: Text(t('See your offer of {amount}', {'amount': ugx(offer.approvedAmount)})),
          ),
        ),
      if (LoanStatus.canPay(status, balance))
        gap(
          FilledButton.icon(
            key: const Key('action-pay'),
            onPressed: () => _open(
              PayScreen(
                loanId: asInt(c['loan_id']),
                balance: balance,
                pendingTotal: asInt(c['pending_payment_total']),
                installment: asInt(c['monthly_installment']),
              ),
            ),
            icon: const Icon(Icons.payments_outlined),
            label: Text(t('Pay loan')),
          ),
        ),
      if (LoanStatus.canApply(status))
        gap(
          FilledButton.icon(
            key: const Key('action-apply'),
            onPressed: () => _open(ApplyScreen(loanLimit: asInt(c['loan_limit']))),
            icon: const Icon(Icons.request_quote_outlined),
            label: Text(t('Apply for a loan')),
          ),
        ),
      if (LoanStatus.underReview(status))
        gap(MessageBox(kind: MessageKind.info, text: t('Your application is being reviewed. Your offer will appear here.'))),
      if (status == LoanStatus.approved)
        gap(MessageBox(kind: MessageKind.info, text: t('You accepted the offer. The money is being sent to you.'))),
    ];
  }

  Widget _summary(Map<String, dynamic> c) {
    final status = asString(c['loan_status']);
    final balance = asInt(c['loan_balance']);
    final owing = _owes(status) && balance > 0;
    final pending = asInt(c['pending_payment_total']);
    final due = parseDate(asString(c['next_payment']).isNotEmpty ? asString(c['next_payment']) : asString(c['due_date']));
    final score = c['credit_score_exact'] ?? c['credit_score'];
    return Card(
      color: Brand.blueTint,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(t('Current loan'), style: TextStyle(color: Brand.muted)),
            const SizedBox(height: 4),
            Text(
              LoanStatus.label(status),
              key: const Key('loan-status'),
              style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
            ),
            if (owing) ...[
              const SizedBox(height: 8),
              Text(
                t('Balance {amount}', {'amount': ugx(balance)}),
                style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800, color: Brand.blue),
              ),
              if (due != null) Text(t('Due by {date}', {'date': shortDate(due)})),
            ],
            if (pending > 0)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Text(
                  t('{amount} sent and waiting for a loan officer to check', {'amount': ugx(pending)}),
                  key: const Key('pending-payments'),
                  style: const TextStyle(color: Brand.warning, fontWeight: FontWeight.w600),
                ),
              ),
            const Divider(height: 24),
            Row(
              children: [
                Expanded(child: Text('${t('Loan limit')}\n${ugx(asInt(c['loan_limit']))}')),
                Expanded(
                  child: Text('${t('Credit score')}\n${asString(score).isEmpty ? '–' : '${asDouble(score).toStringAsFixed(1)} / 10'}'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
