import 'package:flutter/material.dart';

import '../ui/account_actions.dart';
import '../audio/speaker_button.dart';
import '../api/api_client.dart';
import '../l10n/l10n.dart';
import '../staff/models.dart' show ugx, parseDate, shortDate;
import '../theme.dart';
import '../ui/brand.dart';
import '../ui/common.dart';
import 'apply_screen.dart';
import 'client_home.dart' show ClientData;
import 'models.dart';
import 'pay_screen.dart';

/// One loan from get_loans, with what the screens show.
class LoanRow {
  LoanRow(this.j);
  final Map<String, dynamic> j;

  int get id => asInt(j['loan_id']);
  String get status => asString(j['loan_status']).toUpperCase();
  int get amount => asInt(j['loan_amount']);
  int get balance => asInt(j['loan_balance']);
  int get interest => asInt(j['interest']);
  double get interestRate => asDouble(j['interest_rate']);

  /// "Salary loan" or "Business loan" for staff; '' for clients.
  String get kind => LoanPurpose.of(j);
  int get surcharge => asInt(j['sur_charge']);

  /// Principal, interest and surcharge.
  int get totalRepayable => asInt(j['approved_amount']);
  int get installment => asInt(j['monthly_installment']);
  int get period => asInt(j['loan_period']);
  String get periodUnit => asString(j['loan_period_unit']).toLowerCase();
  DateTime? get startDate => parseDate(asString(j['loan_start_date']));
  DateTime? get dueDate => parseDate(
    asString(j['due_date_formatted']).isNotEmpty
        ? asString(j['due_date_formatted'])
        : asString(j['due_date']),
  );
  DateTime? get nextPayment => parseDate(asString(j['next_payment']));
  int get lateAmount => asInt(j['late_amount']);

  bool get owing => LoanStatus.canPay(status, balance);
  bool get cleared => status == LoanStatus.cleared;

  /// A pending application carries a provisional balance; it is not owed yet.
  bool get approvedYet => const {
    LoanStatus.outstanding,
    LoanStatus.overdue,
    LoanStatus.cleared,
  }.contains(status);
  int get paid => (totalRepayable - balance).clamp(0, totalRepayable);
  double get progress => totalRepayable > 0 ? paid / totalRepayable : 0;

  String get periodLabel {
    if (period <= 0) return '—';
    if (periodUnit.startsWith('week')) {
      return period == 1
          ? t('1 week')
          : t('{count} weeks', {'count': '$period'});
    }
    if (periodUnit.startsWith('day')) {
      return t('{count} days', {'count': '$period'});
    }
    return period == 1
        ? t('1 month')
        : t('{months} months', {'months': '$period'});
  }

  /// The badge text, as in the existing app's loan history.
  String get badge => switch (status) {
    LoanStatus.pending ||
    LoanStatus.infoRequested ||
    LoanStatus.infoProvided => t('Pending'),
    LoanStatus.offered => t('Offer ready'),
    LoanStatus.approved => t('Approved - being sent'),
    LoanStatus.cleared => t('Cleared'),
    _ => LoanStatus.label(status),
  };
}

/// Loan history (loan_history): totals, then a card per loan.
class LoansTab extends StatelessWidget {
  const LoansTab({super.key, required this.data});
  final ClientData data;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(leading: const BackButton(), title: Text(t('Loan History')), actions: const [SpeakerButton.tab(intro: 'loan_history'), LogoutAction()]),
      body: ListenableBuilder(
        listenable: data,
        builder: (context, _) {
          final loans = [for (final l in data.loans) LoanRow(l)];
          final c = data.client;
          Future<void> open(Widget screen) async {
            await Navigator.of(
              context,
            ).push(MaterialPageRoute<void>(builder: (_) => screen));
            if (context.mounted) await data.load(context);
          }

          return RefreshIndicator(
            onRefresh: () => data.load(context),
            child: ListView(
              key: const Key('loans-list'),
              padding: const EdgeInsets.all(16),
              children: [
                if (data.error != null) ...[
                  MessageBox(
                    text: data.error!,
                    action: TextButton(
                      onPressed: () => data.load(context),
                      child: Text(t('Retry')),
                    ),
                  ),
                  const SizedBox(height: 12),
                ],
                if (data.loading && c == null) const Loading(),
                if (c != null && loans.isEmpty)
                  _Empty(
                    onApply: canApplyNow(c)
                        ? () => open(
                            const ApplyScreen(),
                          )
                        : null,
                  ),
                if (loans.isNotEmpty) ...[
                  _Summary(loans),
                  const SizedBox(height: 12),
                  for (final l in loans) ...[
                    _LoanCard(
                      loan: l,
                      onOpen: () => open(
                        LoanDetailsScreen(
                          loan: l,
                          pendingTotal: l.id == asInt(c?['loan_id'])
                              ? asInt(c?['pending_payment_total'])
                              : 0,
                        ),
                      ),
                      onPay: () => open(
                        PayScreen(
                          loanId: l.id,
                          balance: l.balance,
                          installment: l.installment,
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                  ],
                ],
              ],
            ),
          );
        },
      ),
    );
  }
}

class _Summary extends StatelessWidget {
  const _Summary(this.loans);
  final List<LoanRow> loans;

  @override
  Widget build(BuildContext context) {
    Widget col(String label, int n, Color color) => Expanded(
      child: Column(
        children: [
          Text(
            '$n',
            style: TextStyle(
              fontSize: 28,
              fontWeight: FontWeight.w800,
              color: color,
            ),
          ),
          Text(label, style: const TextStyle(fontSize: 12, color: Brand.muted)),
        ],
      ),
    );
    Widget divider() => Container(width: 1, height: 48, color: Brand.line);
    return Card(
      key: const Key('loans-summary'),
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              t('Loan Summary'),
              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                col(t('Total'), loans.length, Brand.ink),
                divider(),
                col(
                  t('Cleared'),
                  loans.where((l) => l.cleared).length,
                  Brand.greenDark,
                ),
                divider(),
                col(
                  t('Outstanding'),
                  loans.where((l) => l.owing).length,
                  Brand.orange,
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _Empty extends StatelessWidget {
  const _Empty({this.onApply});
  final VoidCallback? onApply;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 40),
    child: Column(
      children: [
        Icon(
          Icons.history,
          size: 120,
          color: Brand.muted.withValues(alpha: 0.4),
        ),
        const SizedBox(height: 12),
        Text(
          t('No Loan History Found'),
          style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 6),
        Text(
          t(
            "You haven't taken any loans yet. Apply for a loan to get started!",
          ),
          textAlign: TextAlign.center,
          style: const TextStyle(color: Brand.muted),
        ),
        if (onApply != null) ...[
          const SizedBox(height: 20),
          FilledButton(
            key: const Key('loans-apply'),
            onPressed: onApply,
            child: Text(t('Apply for a loan')),
          ),
        ],
      ],
    ),
  );
}

class _LoanCard extends StatelessWidget {
  const _LoanCard({
    required this.loan,
    required this.onOpen,
    required this.onPay,
  });
  final LoanRow loan;
  final VoidCallback onOpen;
  final VoidCallback onPay;

  @override
  Widget build(BuildContext context) {
    final l = loan;
    // While money is owed, the date that matters is the next installment.
    final due = l.owing ? l.nextPayment ?? l.dueDate : l.dueDate;
    final daysLeft = due?.difference(DateTime.now()).inDays;
    final dueColor = !l.owing || daysLeft == null
        ? Brand.muted
        : (daysLeft < 0 || l.lateAmount > 0
              ? Brand.red
              : (daysLeft <= 3 ? Brand.orange : Brand.muted));
    Widget cell(String label, String value, [Color? color]) => Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: const TextStyle(fontSize: 11, color: Brand.muted)),
          Text(
            value,
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w700,
              color: color,
            ),
          ),
        ],
      ),
    );
    return Card(
      key: Key('loan-${l.id}'),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onOpen,
        child: Padding(
          padding: const EdgeInsets.all(18),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        if (l.kind.isNotEmpty) Text(l.kind, style: const TextStyle(fontWeight: FontWeight.w700, color: Brand.blue)),
                        Text(
                          t('LOAN AMOUNT'),
                          style: const TextStyle(
                            fontSize: 10,
                            color: Brand.muted,
                            letterSpacing: 0.5,
                          ),
                        ),
                        Text(
                          ugx(l.amount),
                          style: const TextStyle(
                            fontSize: 24,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ],
                    ),
                  ),
                  StatusBadge.loan(l.status, l.badge),
                ],
              ),
              const SizedBox(height: 14),
              Row(
                children: [
                  cell(
                    t('Interest'),
                    l.interestRate > 0
                        ? '${ugx(l.interest)} (${_pct(l.interestRate)})'
                        : ugx(l.interest),
                  ),
                  cell(t('Period'), l.periodLabel),
                  cell(
                    t('Balance'),
                    !l.approvedYet ? t('Pending approval') : ugx(l.balance),
                    !l.approvedYet
                        ? Brand.muted
                        : (l.balance > 0 ? Brand.orange : Brand.greenDark),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  const Icon(
                    Icons.calendar_today,
                    size: 14,
                    color: Brand.muted,
                  ),
                  const SizedBox(width: 4),
                  Text(
                    l.startDate == null ? '—' : shortDate(l.startDate!),
                    style: const TextStyle(fontSize: 12, color: Brand.muted),
                  ),
                  const Spacer(),
                  if (due != null)
                    Text(
                      t('Due: {date}', {'date': shortDate(due)}),
                      style: TextStyle(
                        fontSize: 12,
                        color: dueColor,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                ],
              ),
              if (l.owing) ...[
                const SizedBox(height: 14),
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        t('Repayment Progress'),
                        style: const TextStyle(
                          fontSize: 12,
                          color: Brand.muted,
                        ),
                      ),
                    ),
                    Text(
                      '${(l.progress * 100).round()}%',
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                ClipRRect(
                  borderRadius: BorderRadius.circular(5),
                  child: LinearProgressIndicator(
                    value: l.progress,
                    minHeight: 10,
                    color: Brand.green,
                    backgroundColor: Brand.blueTint,
                  ),
                ),
                const SizedBox(height: 12),
                FilledButton(
                  key: Key('loan-pay-${l.id}'),
                  style: FilledButton.styleFrom(
                    minimumSize: const Size.fromHeight(46),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10),
                    ),
                  ),
                  onPressed: onPay,
                  child: Text(t('Pay Now')),
                ),
              ],
              if (l.cleared) ...[
                const SizedBox(height: 12),
                GreenChip(t('Fully Paid')),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

String _pct(double r) =>
    '${r == r.roundToDouble() ? r.toStringAsFixed(0) : r.toStringAsFixed(1)}%';

/// One loan in full (layout_loan_details).
class LoanDetailsScreen extends StatelessWidget {
  const LoanDetailsScreen({
    super.key,
    required this.loan,
    this.pendingTotal = 0,
  });
  final LoanRow loan;
  final int pendingTotal;

  @override
  Widget build(BuildContext context) {
    final l = loan;
    Widget row(
      String label,
      String value, {
      Color? color,
      bool strong = false,
    }) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        children: [
          Expanded(
            child: Text(
              label,
              style: TextStyle(
                color: Brand.muted,
                fontWeight: strong ? FontWeight.w700 : null,
              ),
            ),
          ),
          Text(
            value,
            style: TextStyle(
              fontWeight: FontWeight.w700,
              fontSize: strong ? 16 : 14,
              color: color,
            ),
          ),
        ],
      ),
    );
    Widget col(String label, String value, [Color? color]) => Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: const TextStyle(fontSize: 11, color: Brand.muted)),
          Text(
            value,
            style: TextStyle(fontWeight: FontWeight.w700, color: color),
          ),
        ],
      ),
    );
    return Scaffold(
      appBar: AppBar(title: Text(t('Loan Details')), actions: const [SpeakerButton(intro: 'loan_details')]),
      body: ListView(
        key: const Key('loan-details-list'),
        padding: const EdgeInsets.all(16),
        children: [
          Card(
            child: Padding(
              padding: const EdgeInsets.all(20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              t('Loan Amount'),
                              style: const TextStyle(
                                fontSize: 12,
                                color: Brand.muted,
                              ),
                            ),
                            Text(
                              ugx(l.amount),
                              style: const TextStyle(
                                fontSize: 28,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ],
                        ),
                      ),
                      StatusBadge.loan(l.status, l.badge),
                    ],
                  ),
                  Text(
                    [t('Loan #{id}', {'id': '${l.id}'}), l.kind].where((s) => s.isNotEmpty).join(' · '),
                    style: const TextStyle(fontSize: 13, color: Brand.muted),
                  ),
                  const SizedBox(height: 14),
                  Row(
                    children: [
                      col(
                        t('Date Taken'),
                        l.startDate == null ? '—' : shortDate(l.startDate!),
                      ),
                      col(t('Period'), l.periodLabel),
                      col(
                        t('Final Due Date'),
                        l.dueDate == null ? '—' : shortDate(l.dueDate!),
                        Brand.orange,
                      ),
                    ],
                  ),
                  if (l.owing && l.nextPayment != null) ...[
                    const SizedBox(height: 14),
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: Brand.greenTint,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Row(
                        children: [
                          Expanded(child: Text(t('Next Payment'))),
                          Text(
                            shortDate(l.nextPayment!),
                            style: const TextStyle(
                              color: Brand.blue,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (l.lateAmount > 0) ...[
                      const SizedBox(height: 8),
                      Text(
                        '${t('Overdue')}: ${ugx(l.lateAmount)}',
                        style: const TextStyle(
                          color: Brand.red,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                  ],
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    t('Repayment Details'),
                    style: const TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 8),
                  row(t('Principal Amount'), ugx(l.amount)),
                  row(
                    l.interestRate > 0
                        ? '${t('Interest')} (${_pct(l.interestRate)})'
                        : t('Interest'),
                    ugx(l.interest),
                  ),
                  if (l.surcharge > 0) row(t('Surcharge'), ugx(l.surcharge)),
                  row(
                    t('Total Repayable'),
                    ugx(l.totalRepayable),
                    strong: true,
                  ),
                  if (l.installment > 0)
                    row(t('Monthly Installment'), ugx(l.installment)),
                  if (l.approvedYet) ...[
                    row(t('Amount Paid'), ugx(l.paid), color: Brand.greenDark),
                    row(
                      t('Balance Remaining'),
                      ugx(l.balance),
                      color: Brand.orange,
                      strong: true,
                    ),
                    const SizedBox(height: 8),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(5),
                      child: LinearProgressIndicator(
                        value: l.progress,
                        minHeight: 10,
                        color: Brand.green,
                        backgroundColor: Brand.blueTint,
                      ),
                    ),
                  ],
                  if (pendingTotal > 0)
                    Padding(
                      padding: const EdgeInsets.only(top: 10),
                      child: Text(
                        t(
                          '{amount} sent and waiting for a loan officer to check',
                          {'amount': ugx(pendingTotal)},
                        ),
                        style: const TextStyle(
                          color: Brand.warning,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),
          if (l.owing)
            FilledButton.icon(
              key: const Key('details-pay'),
              onPressed: () => Navigator.of(context).pushReplacement(
                MaterialPageRoute<void>(
                  builder: (_) => PayScreen(
                    loanId: l.id,
                    balance: l.balance,
                    pendingTotal: pendingTotal,
                    installment: l.installment,
                  ),
                ),
              ),
              icon: const Icon(Icons.payments_outlined),
              label: Text(t('Pay Now')),
            ),
          if (l.cleared)
            Card(
              color: Brand.greenTint,
              child: Padding(
                padding: const EdgeInsets.all(18),
                child: Row(
                  children: [
                    const Icon(
                      Icons.check_circle,
                      color: Brand.greenDark,
                      size: 36,
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            t('Loan Fully Paid'),
                            style: const TextStyle(
                              fontWeight: FontWeight.w700,
                              fontSize: 16,
                            ),
                          ),
                          Text(t('Thank you for your timely repayment!')),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// "My loan": the current loan's state, repayment, the loan
/// limit and how to get a bigger loan.
class MyLoanScreen extends StatelessWidget {
  const MyLoanScreen({super.key, required this.client});
  final Map<String, dynamic> client;

  @override
  Widget build(BuildContext context) {
    final c = client;
    final status = asString(c['loan_status']).toUpperCase();
    final balance = asInt(c['loan_balance']);
    final statusText = switch (status) {
      LoanStatus.outstanding => t('Active loan'),
      LoanStatus.overdue => t('Overdue'),
      LoanStatus.offered => t('Offer ready'),
      LoanStatus.pending ||
      LoanStatus.infoRequested ||
      LoanStatus.infoProvided => t('Under review'),
      LoanStatus.approved => t('Being sent to you'),
      LoanStatus.cleared => t('Cleared'),
      _ => t('No active loan'),
    };
    final due = parseDate(asString(c['due_date']));
    final next = parseDate(asString(c['next_payment']));
    Widget detail(IconData icon, String label, String value, [Color? color]) =>
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: Row(
            children: [
              Icon(icon, size: 20, color: Brand.muted),
              const SizedBox(width: 10),
              Expanded(child: Text(label)),
              Text(
                value,
                style: TextStyle(fontWeight: FontWeight.w700, color: color),
              ),
            ],
          ),
        );
    Widget tip(int n, String text) => Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          CircleAvatar(
            radius: 18,
            backgroundColor: Brand.green,
            child: Text(
              '$n',
              style: const TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(text),
            ),
          ),
        ],
      ),
    );
    final owing = LoanStatus.canPay(status, balance);
    return Scaffold(
      appBar: AppBar(title: Text(t('My loan')), actions: const [SpeakerButton(intro: 'my_loan')]),
      body: ListView(
        key: const Key('my-loan-list'),
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
        children: [
          Container(
            padding: const EdgeInsets.all(28),
            decoration: BoxDecoration(
              gradient: brandGradient,
              borderRadius: BorderRadius.circular(16),
            ),
            child: Column(
              children: [
                Text(
                  t('Loan status:'),
                  style: const TextStyle(color: Colors.white),
                ),
                const SizedBox(height: 4),
                Text(
                  statusText,
                  key: const Key('my-loan-status'),
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 30,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 14),
                Row(
                  children: [
                    Expanded(
                      child: Column(
                        children: [
                          Text(
                            t('Outstanding'),
                            style: const TextStyle(
                              color: Brand.onBlueMuted,
                              fontSize: 12,
                            ),
                          ),
                          Text(
                            owing ? ugx(balance) : ugx(0),
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 15,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          if (owing) ...[
            const SizedBox(height: 16),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(18),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      t('Repayment Details'),
                      style: const TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    detail(
                      Icons.payments_outlined,
                      t('Monthly Installment'),
                      ugx(asInt(c['monthly_installment'])),
                      Brand.blue,
                    ),
                    detail(
                      Icons.calendar_today,
                      t('Final Due Date'),
                      due == null ? '—' : shortDate(due),
                    ),
                    detail(
                      Icons.next_plan_outlined,
                      t('Next Payment'),
                      next == null ? '—' : shortDate(next),
                      Brand.orange,
                    ),
                    if (asInt(c['late_amount']) > 0)
                      detail(
                        Icons.error_outline,
                        t('Overdue'),
                        ugx(asInt(c['late_amount'])),
                        Brand.red,
                      ),
                  ],
                ),
              ),
            ),
          ],
          // Staff limits come from the salary or the business, not from these tips.
          if (!isStaffBorrower(c)) ...[
          const SizedBox(height: 16),
          Card(
            color: Brand.greenTint,
            child: Padding(
              padding: const EdgeInsets.all(18),
              child: Row(
                children: [
                  const Icon(
                    Icons.lightbulb_outline,
                    size: 40,
                    color: Brand.greenDark,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          t('Get a Bigger Loan'),
                          style: const TextStyle(
                            color: Brand.blue,
                            fontSize: 15,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        Text(
                          t(
                            'Improve on your business income to stand a chance for a higher loan amount.',
                          ),
                          style: const TextStyle(fontSize: 13),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),
          Text(
            t('How to Get a Bigger Loan'),
            style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 10),
          tip(1, t('Repay your loans on time to build a good credit history')),
          tip(
            2,
            t('Increase your business income and keep good records in Books'),
          ),
          tip(3, t('Keep your profile information up to date')),
          ],
          if (canApplyNow(c)) ...[
            const SizedBox(height: 12),
            FilledButton(
              key: const Key('my-loan-apply'),
              onPressed: () => Navigator.of(context).pushReplacement(
                MaterialPageRoute<void>(
                  builder: (_) =>
                      const ApplyScreen(),
                ),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Flexible(child: Text(t('Apply for a loan'))),
                  const SizedBox(width: 8),
                  const Icon(Icons.arrow_forward),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}
