import 'package:flutter/material.dart';

import '../auth/user.dart';
import '../client/models.dart' show LoanStatus;
import '../client/pay_screen.dart';
import '../l10n/l10n.dart';
import '../services.dart';
import '../staff/models.dart' show ugx, parseDate, shortDate;
import '../theme.dart';
import '../ui/common.dart';
import 'models.dart';
import 'startup_apply_screen.dart';
import 'startup_contact_screen.dart';
import '../ui/account_actions.dart';

/// Startup experience: its loans and repayments, paying with a slip, applying,
/// and contact details. Everything is the signed-in startup's own; the server
/// takes the startup from the token.
class StartupHome extends StatefulWidget {
  const StartupHome({super.key, required this.user});
  final AppUser user;

  @override
  State<StartupHome> createState() => _StartupHomeState();
}

class _StartupHomeState extends State<StartupHome> {
  StartupData? _data;
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final d = await ServicesScope.of(context).startup.load();
      if (mounted) setState(() => _data = d);
    } catch (e) {
      if (mounted) setState(() => _error = describeError(context, e));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  /// Opens a screen, then refreshes: whatever it did changes the loans.
  Future<void> _open(Widget screen) async {
    await Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => screen));
    if (mounted) await _load();
  }

  @override
  Widget build(BuildContext context) {
    final d = _data;
    return BackToExit(
      child: Scaffold(
        appBar: homeAppBar(title: 'Nsimbi Impact', intro: 'startup_home'),
        body: RefreshIndicator(
          onRefresh: _load,
          child: ListView(
            key: const Key('startup-home-list'),
            padding: const EdgeInsets.all(20),
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      d != null && d.companyName.isNotEmpty ? d.companyName : t('Hello, {name}', {'name': widget.user.displayName}),
                      key: const Key('startup-greeting'),
                      style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w700),
                    ),
                  ),
                  if (d != null)
                    TextButton.icon(
                      key: const Key('action-startup-contact'),
                      onPressed: () => _open(StartupContactScreen(data: d)),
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
              if (_loading && d == null) const Loading(),
              if (d != null) ..._body(d),
            ],
          ),
        ),
      ),
    );
  }

  List<Widget> _body(StartupData d) {
    final current = d.current;
    final review = d.inReview;
    Widget gap(Widget w) => Padding(padding: const EdgeInsets.only(bottom: 8), child: w);
    return [
      if (!d.approved)
        gap(
          MessageBox(
            kind: MessageKind.info,
            text: t('Your startup is waiting for approval by our team. You can apply for a loan once it is approved.'),
          ),
        ),
      _summary(current, review),
      const SizedBox(height: 12),
      if (current != null && current.canPay)
        gap(
          FilledButton.icon(
            key: const Key('action-startup-pay'),
            onPressed: () => _open(
              PayScreen(
                loanId: current.id,
                balance: current.balance,
                pendingTotal: current.pendingPayments,
                submit: ({required int amount, required String method, required String reference, required slip}) =>
                    ServicesScope.of(context).startup.payLoan(loanId: current.id, amount: amount, method: method, reference: reference, slip: slip),
              ),
            ),
            icon: const Icon(Icons.payments_outlined),
            label: Text(t('Pay loan')),
          ),
        ),
      if (d.canApply)
        gap(
          FilledButton.icon(
            key: const Key('action-startup-apply'),
            onPressed: () => _open(StartupApplyScreen(data: d)),
            icon: const Icon(Icons.request_quote_outlined),
            label: Text(t('Apply for a loan')),
          ),
        ),
      const SectionTitle('LOANS'),
      if (d.loans.isEmpty) Text(t('No loans yet.')),
      for (final l in d.loans) ...[_loanCard(l), const SizedBox(height: 8)],
      if (d.payments.isNotEmpty) ...[
        const SectionTitle('PAYMENTS'),
        for (final p in d.payments)
          Card(
            key: Key('startup-payment-${p.id}'),
            child: ListTile(
              title: Text(ugx(p.amount)),
              subtitle: Text(
                [
                  if (parseDate(p.date) != null) shortDate(parseDate(p.date)!),
                  t('Loan #{id}', {'id': '${p.loanId}'}),
                  if (p.reviewNote.isNotEmpty) p.reviewNote,
                ].join(' · '),
              ),
              trailing: switch (p.status) {
                'PENDING' => _Chip(t('Waiting for review'), Brand.warning, Brand.warningTint),
                'REJECTED' => _Chip(t('Not accepted'), Brand.error, const Color(0xFFFDECEA)),
                _ => _Chip(t('Confirmed'), Brand.greenDark, Brand.greenTint),
              },
            ),
          ),
      ],
    ];
  }

  Widget _summary(StartupLoan? current, StartupLoan? review) {
    final due = current == null ? null : parseDate(current.dueDate);
    final next = current == null ? null : parseDate(current.nextPayment);
    return Card(
      color: Brand.blueTint,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(t('Current loan'), style: const TextStyle(color: Brand.muted)),
            const SizedBox(height: 4),
            Text(
              current?.statusLabel ?? review?.statusLabel ?? LoanStatus.label(LoanStatus.none),
              key: const Key('startup-loan-status'),
              style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
            ),
            if (current != null) ...[
              const SizedBox(height: 8),
              Text(
                t('Balance {amount}', {'amount': ugx(current.balance)}),
                key: const Key('startup-balance'),
                style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800, color: Brand.blue),
              ),
              if (next != null) Text('${t('Next Payment')}: ${shortDate(next)}', key: const Key('startup-next-payment')),
              if (current.lateAmount > 0)
                Text(
                  '${t('Overdue')}: ${ugx(current.lateAmount)}',
                  style: const TextStyle(color: Brand.red, fontWeight: FontWeight.w700),
                ),
              if (due != null)
                Text(next == null ? t('Due by {date}', {'date': shortDate(due)}) : '${t('Final Due Date')}: ${shortDate(due)}'),
              Text(t('Paid so far {amount}', {'amount': ugx(current.paid)})),
              if (current.pendingPayments > 0)
                Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Text(
                    t('{amount} sent and waiting for our team to check', {'amount': ugx(current.pendingPayments)}),
                    key: const Key('startup-pending'),
                    style: const TextStyle(color: Brand.warning, fontWeight: FontWeight.w600),
                  ),
                ),
            ] else if (review != null) ...[
              const SizedBox(height: 6),
              Text(t('{type} of {amount}, applied {date}', {
                'type': serverPhrase(review.typeLabel),
                'amount': ugx(review.amount),
                'date': parseDate(review.appliedOn) != null ? shortDate(parseDate(review.appliedOn)!) : '–',
              })),
            ],
          ],
        ),
      ),
    );
  }

  Widget _loanCard(StartupLoan l) {
    final applied = parseDate(l.appliedOn);
    return Card(
      key: Key('startup-loan-${l.id}'),
      child: ListTile(
        title: Text('${ugx(l.amount)} · ${serverPhrase(l.typeLabel)}'),
        subtitle: Text(
          [
            l.statusLabel,
            if (applied != null) t('Applied {date}', {'date': shortDate(applied)}),
            if (l.months > 0) l.months == 1 ? t('1 month') : t('{months} months', {'months': '${l.months}'}),
            if (l.rejectionReason.isNotEmpty) l.rejectionReason,
          ].join(' · '),
        ),
        trailing: l.owing && l.balance > 0 ? Text('${t('Balance')}\n${ugx(l.balance)}', textAlign: TextAlign.end) : null,
      ),
    );
  }
}

class _Chip extends StatelessWidget {
  const _Chip(this.text, this.color, this.background);
  final String text;
  final Color color;
  final Color background;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
    decoration: BoxDecoration(color: background, borderRadius: BorderRadius.circular(20)),
    child: Text(text, style: TextStyle(color: color, fontWeight: FontWeight.w600, fontSize: 12)),
  );
}
