import 'package:flutter/material.dart';

import '../api/api_client.dart';
import '../auth/user.dart';
import '../l10n/l10n.dart';
import '../services.dart';
import '../staff/models.dart' show ugx, parseDate, shortDate;
import '../theme.dart';
import '../audio/speaker_button.dart';
import '../ui/brand.dart';
import '../ui/common.dart';
import 'apply_screen.dart';
import 'books_screen.dart';
import 'credit_screen.dart';
import 'help_tab.dart';
import 'loans_screens.dart';
import 'models.dart';
import 'notifications_screen.dart';
import 'offer_screen.dart';
import 'pay_screen.dart';
import 'profile_tab.dart';
import '../ui/account_actions.dart';

/// The member's account and loans, loaded once and shared by the tabs.
/// Every request is answered for the signed-in client only.
class ClientData extends ChangeNotifier {
  ClientData(this.services);
  final Services services;

  Map<String, dynamic>? client;
  List<Map<String, dynamic>> loans = [];
  bool loading = false;
  String? error;
  bool noProfile = false;

  Future<void> load(BuildContext context) async {
    loading = true;
    error = null;
    notifyListeners();
    try {
      final c = await services.client.client();
      final l = await services.client.loans();
      client = c;
      loans = l;
      noProfile = false;
    } on ApiException catch (e) {
      if (e.statusCode == 404) {
        noProfile = true;
      } else if (context.mounted) {
        error = describeError(context, e);
      }
    } catch (e) {
      if (context.mounted) error = describeError(context, e);
    } finally {
      loading = false;
      notifyListeners();
    }
  }
}

/// Member experience, as in the existing app: Home, Loans, Books, Help and
/// Profile along the bottom (activity_shell_bottom_nav).
class ClientHome extends StatefulWidget {
  const ClientHome({super.key, required this.user});
  final AppUser user;

  @override
  State<ClientHome> createState() => _ClientHomeState();
}

class _ClientHomeState extends State<ClientHome> {
  late final ClientData _data = ClientData(ServicesScope.of(context));
  final _speak = ValueNotifier<int>(0);
  int _tab = 0;
  final Set<int> _visited = {0};

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _data.load(context));
  }

  @override
  void dispose() {
    _data.dispose();
    _speak.dispose();
    super.dispose();
  }

  /// What the voice guide says on each tab.
  static const _intros = ['services', 'loan_history', 'books', 'help', 'profile'];

  void _go(int tab, {bool speak = true}) {
    setState(() {
      _tab = tab;
      _visited.add(tab);
    });
    if (speak) ServicesScope.of(context).voice.prompt(_intros[tab]);
  }

  @override
  Widget build(BuildContext context) {
    return BackToExit(
      // Back on another tab goes to Home first.
      onBack: () {
        if (_tab == 0) return false;
        _go(0);
        return true;
      },
      child: Scaffold(
        body: IndexedStack(
          index: _tab,
          children: [
            HomeTab(
              user: widget.user,
              data: _data,
              onTab: _go,
              onSpeak: () {
                // The microphone opens next, so the guide stays quiet.
                _go(2, speak: false);
                // After Books is built, so it is listening for the request.
                WidgetsBinding.instance.addPostFrameCallback(
                  (_) => _speak.value++,
                );
              },
            ),
            if (_visited.contains(1))
              LoansTab(data: _data)
            else
              const SizedBox.shrink(),
            // Books is built when first opened (or asked to listen), so signing in costs two requests.
            if (_visited.contains(2))
              Scaffold(
                appBar: AppBar(
                  leading: const BackButton(),
                  title: Text(t('Books')),
                  actions: const [SpeakerButton.tab(intro: 'books'), LogoutAction()],
                ),
                body: BooksTab(speakRequests: _speak),
              )
            else
              const SizedBox.shrink(),
            if (_visited.contains(3))
              const HelpTab()
            else
              const SizedBox.shrink(),
            if (_visited.contains(4))
              ProfileTab(user: widget.user, data: _data)
            else
              const SizedBox.shrink(),
          ],
        ),
        bottomNavigationBar: NavigationBar(
          selectedIndex: _tab,
          onDestinationSelected: _go,
          destinations: [
            NavigationDestination(
              key: const Key('tab-home'),
              icon: const Icon(Icons.home_outlined),
              selectedIcon: const Icon(Icons.home),
              label: t('Home'),
            ),
            NavigationDestination(
              key: const Key('tab-loans'),
              icon: const Icon(Icons.account_balance_wallet_outlined),
              selectedIcon: const Icon(Icons.account_balance_wallet),
              label: t('Loans'),
            ),
            NavigationDestination(
              key: const Key('tab-books'),
              icon: const Icon(Icons.menu_book_outlined),
              selectedIcon: const Icon(Icons.menu_book),
              label: t('Books'),
            ),
            NavigationDestination(
              key: const Key('tab-help'),
              icon: const Icon(Icons.help_outline),
              selectedIcon: const Icon(Icons.help),
              label: t('Help'),
            ),
            NavigationDestination(
              key: const Key('tab-profile'),
              icon: const Icon(Icons.person_outline),
              selectedIcon: const Icon(Icons.person),
              label: t('Profile'),
            ),
          ],
        ),
      ),
    );
  }
}

/// The home screen of the existing app (menu_activity): the loan in a card
/// on the blue header, then Apply, Speak to record, the repayment due, and
/// quick links.
class HomeTab extends StatefulWidget {
  const HomeTab({
    super.key,
    required this.user,
    required this.data,
    required this.onTab,
    required this.onSpeak,
  });
  final AppUser user;
  final ClientData data;
  final ValueChanged<int> onTab;
  final VoidCallback onSpeak;

  @override
  State<HomeTab> createState() => _HomeTabState();
}

class _HomeTabState extends State<HomeTab> {
  /// The offer pop-up shows once per visit, as in the existing app.
  bool _offerShown = false;

  @override
  void initState() {
    super.initState();
    widget.data.addListener(_maybeShowOffer);
  }

  @override
  void dispose() {
    widget.data.removeListener(_maybeShowOffer);
    super.dispose();
  }

  Future<void> _load() => widget.data.load(context);

  /// Opens a screen, then refreshes: whatever it did changes the loan.
  Future<void> _open(Widget screen) async {
    await Navigator.of(
      context,
    ).push(MaterialPageRoute<void>(builder: (_) => screen));
    if (mounted) await _load();
  }

  LoanOffer? _offer(Map<String, dynamic> c) =>
      asString(c['loan_status']).toUpperCase() == LoanStatus.offered &&
          c['offer'] is Map
      ? LoanOffer(asMap(c['offer']))
      : null;

  void _maybeShowOffer() {
    final c = widget.data.client;
    if (_offerShown || c == null || !mounted) return;
    final offer = _offer(c);
    if (offer == null) return;
    _offerShown = true;
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted) return;
      final open = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text(t('Your loan offer is ready')),
          content: Text(
            t('We can offer you {amount}. Open it to accept or reject.', {
              'amount': ugx(offer.approvedAmount),
            }),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: Text(t('Later')),
            ),
            TextButton(
              key: const Key('offer-dialog-open'),
              onPressed: () => Navigator.pop(ctx, true),
              child: Text(t('View offer')),
            ),
          ],
        ),
      );
      if (open == true && mounted) await _open(OfferScreen(offer: offer));
    });
  }

  void _apply(Map<String, dynamic> c) {
    final status = asString(c['loan_status']).toUpperCase();
    final offer = _offer(c);
    if (offer != null) {
      _open(OfferScreen(offer: offer));
    } else if (canApplyNow(c)) {
      _open(const ApplyScreen());
    } else {
      final message = switch (status) {
        _ when isStaffBorrower(c) => t('You already have a salary loan and a business loan. Clear one before you apply again.'),
        LoanStatus.outstanding || LoanStatus.overdue => t(
          'Please clear your active loan before applying again.',
        ),
        LoanStatus.approved => t(
          'You accepted the offer. The money is being sent to you.',
        ),
        _ => t(
          'Your application is being reviewed. Your offer will appear here.',
        ),
      };
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(message)));
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.data,
      builder: (context, _) {
        final d = widget.data;
        final c = d.client;
        final name = widget.user.fname.isNotEmpty
            ? widget.user.fname
            : widget.user.displayName;
        return Scaffold(
          appBar: homeAppBar(
            title: 'NsimbiImpact',
            intro: 'services',
            // Older servers don't send the count and have no notifications to open.
            bell: c?['unread_notifications'] == null
                ? null
                : NotificationBell(
                    unread: asInt(c!['unread_notifications']),
                    onPressed: () => _open(const NotificationsScreen()),
                  ),
          ),
          body: RefreshIndicator(
          onRefresh: _load,
          child: ListView(
            key: const Key('client-home-list'),
            padding: EdgeInsets.zero,
            children: [
              BrandHeader(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      t('Welcome, {name}', {'name': name}),
                      key: const Key('client-greeting'),
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 24,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 16),
                    _summary(c),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.all(20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (d.error != null) ...[
                      MessageBox(
                        text: d.error!,
                        action: TextButton(
                          onPressed: _load,
                          child: Text(t('Retry')),
                        ),
                      ),
                      const SizedBox(height: 12),
                    ],
                    if (d.noProfile) ...[
                      MessageBox(
                        kind: MessageKind.info,
                        text: t(
                          'Your member details are not available in the app yet. Please contact the Nsimbi office.',
                        ),
                      ),
                      const SizedBox(height: 12),
                    ],
                    FilledButton(
                      key: const Key('action-apply'),
                      style: FilledButton.styleFrom(
                        minimumSize: const Size.fromHeight(60),
                        textStyle: const TextStyle(
                          fontSize: 17,
                          fontWeight: FontWeight.w700,
                        ),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(18),
                        ),
                        elevation: 2,
                      ),
                      onPressed: c == null ? null : () => _apply(c),
                      child: Row(
                        children: [
                          Expanded(child: Text(t('Apply for a loan'))),
                          const Icon(Icons.arrow_forward),
                        ],
                      ),
                    ),
                    const SizedBox(height: 12),
                    _speakButton(),
                    if (c != null) ..._repayment(c),
                    // Staff may have a salary loan and a business loan; the card above shows one.
                    if (asInt(c?['open_loans']) > 1) ...[
                      const SizedBox(height: 16),
                      MenuRow(
                        key: const Key('action-open-loans'),
                        icon: Icons.payments_outlined,
                        title: t('You have {count} loans', {'count': asInt(c?['open_loans'])}),
                        subtitle: t('See both and pay each one'),
                        onTap: () => widget.onTab(1),
                      ),
                    ],
                    const SizedBox(height: 16),
                    MenuRow(
                      key: const Key('action-history'),
                      icon: Icons.history,
                      title: t('Repayment History'),
                      subtitle: t('See all your past payments'),
                      onTap: () => widget.onTab(1),
                    ),
                    const SizedBox(height: 20),
                    Text(
                      t('Quick Actions'),
                      style: const TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        // The credit score is for clients.
                        if (!isStaffBorrower(c)) ...[
                          Expanded(child: _creditTile(c)),
                          const SizedBox(width: 12),
                        ],
                        Expanded(child: _loanTile(c)),
                      ],
                    ),
                    const SizedBox(height: 8),
                  ],
                ),
              ),
            ],
          ),
        ),
        );
      },
    );
  }

  /// The card on the header: what the member most needs to know now.
  Widget _summary(Map<String, dynamic>? c) {
    final status = asString(c?['loan_status']).toUpperCase();
    final balance = asInt(c?['loan_balance']);
    final pending = asInt(c?['pending_payment_total']);
    final offer = c == null ? null : _offer(c);
    final late = status == LoanStatus.overdue || asInt(c?['late_amount']) > 0;
    final (String label, String value, String hint) = c == null
        ? (t('Loading...'), '–', '')
        : switch (status) {
            LoanStatus.outstanding || LoanStatus.overdue when balance > 0 => (
              t('Loan balance'),
              ugx(balance),
              pending > 0
                  ? t('Waiting for confirmation: {amount}', {
                      'amount': ugx(pending),
                    })
                  : late
                  ? t('Overdue - please pay')
                  : t('Balance to repay'),
            ),
            LoanStatus.offered when offer != null => (
              t('Loan offer'),
              ugx(offer.approvedAmount),
              t('Tap Apply to accept or reject'),
            ),
            LoanStatus.pending ||
            LoanStatus.infoRequested ||
            LoanStatus.infoProvided => (
              t('Your application'),
              ugx(asInt(c['requested_amount'] ?? c['loan_amount'])),
              LoanStatus.label(status),
            ),
            LoanStatus.approved => (
              t('Being sent to you'),
              ugx(asInt(c['approved_amount'] ?? c['loan_amount'])),
              t('Offer accepted'),
            ),
            _ => (
              t('No active loan'),
              t('Apply for a loan'),
              t('Ask for the amount you need'),
            ),
          };
    final kind = c == null ? '' : LoanPurpose.of(c);
    return HeroCard(
      key: const Key('home-summary'),
      onTap: c == null ? null : () => _open(MyLoanScreen(client: c)),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  LoanStatus.canApply(status) || kind.isEmpty ? label : '$kind · $label',
                  key: const Key('loan-status'),
                  style: const TextStyle(color: Brand.muted, fontSize: 13),
                ),
                const SizedBox(height: 4),
                Text(
                  value,
                  style: const TextStyle(
                    color: Brand.blue,
                    fontSize: 28,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                if (hint.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  GreenChip(
                    hint,
                    key: pending > 0 ? const Key('pending-payments') : null,
                    color: late
                        ? Brand.red
                        : Brand.greenDark,
                    background: late
                        ? const Color(0xFFFDECEA)
                        : Brand.greenTint,
                  ),
                ],
              ],
            ),
          ),
          const IconCircle.green(Icons.arrow_forward),
        ],
      ),
    );
  }

  /// menu_primary_button: blue, with a mic on a green circle.
  Widget _speakButton() => Material(
    borderRadius: BorderRadius.circular(18),
    clipBehavior: Clip.antiAlias,
    child: Ink(
      decoration: const BoxDecoration(gradient: brandGradient),
      child: InkWell(
        key: const Key('action-speak'),
        onTap: widget.onSpeak,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 72),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            child: Row(
              children: [
                const IconCircle.green(Icons.mic, size: 48),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        t('Speak to record'),
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 17,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      Text(
                        t('Record sales & expenses by voice'),
                        style: const TextStyle(
                          color: Brand.onBlueMuted,
                          fontSize: 12,
                        ),
                      ),
                    ],
                  ),
                ),
                const Icon(Icons.arrow_forward, color: Colors.white),
              ],
            ),
          ),
        ),
      ),
    ),
  );

  List<Widget> _repayment(Map<String, dynamic> c) {
    final status = asString(c['loan_status']).toUpperCase();
    final balance = asInt(c['loan_balance']);
    if (status == LoanStatus.cleared) {
      return [
        const SizedBox(height: 16),
        Align(
          alignment: Alignment.centerLeft,
          child: GreenChip(t('Loan Fully Paid')),
        ),
      ];
    }
    if (!LoanStatus.canPay(status, balance)) return const [];
    final installment = asInt(c['monthly_installment']);
    final unit = asString(c['loan_period_unit']).toLowerCase();
    final total = asInt(c['approved_amount']) > 0
        ? asInt(c['approved_amount'])
        : balance;
    final progress = total > 0
        ? ((total - balance) / total).clamp(0.0, 1.0)
        : 0.0;
    final due = parseDate(
      asString(c['next_payment']).isNotEmpty
          ? asString(c['next_payment'])
          : asString(c['due_date']),
    );
    // Sent by newer servers. The amount is shown only when it isn't simply the
    // installment above (part paid, or something late added).
    final nextAmount = asInt(c['next_payment_amount']);
    final lateAmount = asInt(c['late_amount']);
    return [
      const SizedBox(height: 20),
      Text(
        t('Upcoming Repayments'),
        style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
      ),
      const SizedBox(height: 10),
      Card(
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(t('Repayment'), style: const TextStyle(color: Brand.muted)),
              const SizedBox(height: 4),
              Text(
                installment > 0
                    ? (unit.startsWith('week')
                          ? t('{amount} / week', {'amount': ugx(installment)})
                          : t('{amount} / month', {'amount': ugx(installment)}))
                    : ugx(balance),
                style: const TextStyle(
                  fontSize: 26,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 10),
              ClipRRect(
                borderRadius: BorderRadius.circular(4),
                child: LinearProgressIndicator(
                  value: progress,
                  minHeight: 8,
                  color: Brand.green,
                  backgroundColor: Brand.blueTint,
                ),
              ),
              const SizedBox(height: 14),
              Row(
                children: [
                  const IconCircle.blue(Icons.calendar_today, size: 36),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          t('Next Payment'),
                          style: const TextStyle(
                            fontSize: 11,
                            color: Brand.muted,
                          ),
                        ),
                        Text(
                          due == null ? '—' : shortDate(due),
                          key: const Key('next-payment-date'),
                          style: const TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        if (nextAmount > 0 &&
                            (nextAmount - installment).abs() > 1000)
                          Text(
                            ugx(nextAmount),
                            key: const Key('next-payment-amount'),
                            style: const TextStyle(fontSize: 13),
                          ),
                        if (lateAmount > 0)
                          Text(
                            '${t('Overdue')}: ${ugx(lateAmount)}',
                            key: const Key('late-amount'),
                            style: const TextStyle(
                              fontSize: 12,
                              color: Brand.red,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                      ],
                    ),
                  ),
                  FilledButton(
                    key: const Key('action-pay'),
                    style: FilledButton.styleFrom(
                      backgroundColor: Brand.blue,
                      minimumSize: const Size(0, 48),
                      padding: const EdgeInsets.symmetric(horizontal: 20),
                      textStyle: const TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                    ),
                    onPressed: () => _open(
                      PayScreen(
                        loanId: asInt(c['loan_id']),
                        balance: balance,
                        pendingTotal: asInt(c['pending_payment_total']),
                        installment: installment,
                      ),
                    ),
                    child: Text(t('Pay Now')),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    ];
  }

  Widget _tile({
    required Key key,
    required Widget circle,
    required String title,
    required Widget value,
    required String action,
    required Color actionColor,
    required VoidCallback? onTap,
  }) => Card(
    key: key,
    clipBehavior: Clip.antiAlias,
    child: InkWell(
      onTap: onTap,
      child: SizedBox(
        height: 168,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              circle,
              const Spacer(),
              Text(
                title,
                style: const TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                ),
              ),
              value,
              Text(
                action,
                style: TextStyle(
                  color: actionColor,
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );

  Widget _creditTile(Map<String, dynamic>? c) {
    final raw = c?['credit_score_exact'] ?? c?['credit_score'];
    final pct = asString(raw).isEmpty ? null : (asDouble(raw) * 10).round();
    return _tile(
      key: const Key('tab-credit'),
      circle: const IconCircle.green(Icons.speed),
      title: t('Credit Score'),
      value: Text(
        pct == null ? '—' : '$pct%',
        style: const TextStyle(fontSize: 30, fontWeight: FontWeight.w800),
      ),
      action: t('Tap to improve'),
      actionColor: Brand.greenDark,
      onTap: () => _open(const CreditScreen()),
    );
  }

  Widget _loanTile(Map<String, dynamic>? c) => _tile(
    key: const Key('action-my-loan'),
    circle: const IconCircle.blue(Icons.payments_outlined),
    title: t('My loan'),
    value: Text(
      // The loan limit is for staff only; show where the current loan stands.
      c == null ? '—' : LoanStatus.label(asString(c['loan_status'])),
      style: const TextStyle(
        fontSize: 15,
        fontWeight: FontWeight.w700,
        color: Brand.muted,
      ),
    ),
    action: t('Tap to check'),
    actionColor: Brand.blue,
    onTap: c == null ? null : () => _open(MyLoanScreen(client: c)),
  );
}

/// Credit score and documents on their own screen (the home "Credit Score" tile).
class CreditScreen extends StatelessWidget {
  const CreditScreen({super.key});

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(t('Credit score')), actions: const [SpeakerButton(intro: 'credit')]),
    body: const CreditTab(),
  );
}
