import 'package:flutter/material.dart';

import '../auth/user.dart';
import '../l10n/l10n.dart';
import '../services.dart';
import '../theme.dart';
import '../ui/account_actions.dart';
import '../ui/common.dart';
import 'backoffice_api.dart';
import 'edit_screens.dart';
import 'payout_date_screens.dart';
import 'payout_screens.dart';
import 'review_screens.dart';
import 'slip_screens.dart';
import 'topup_screens.dart';

/// Admins and accountants: what is waiting for them, and the screens to deal
/// with it. Everything else is on the website.
class BackOfficeHome extends StatefulWidget {
  const BackOfficeHome({super.key, required this.user});
  final AppUser user;

  @override
  State<BackOfficeHome> createState() => _BackOfficeHomeState();
}

class _BackOfficeHomeState extends State<BackOfficeHome> {
  BoSummary? _summary;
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
      final s = await ServicesScope.of(context).backOffice.summary();
      if (mounted) setState(() => _summary = s);
    } catch (e) {
      if (mounted) setState(() => _error = describeError(context, e));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = _summary;
    return BackToExit(
      child: Scaffold(
        appBar: homeAppBar(title: 'Nsimbi Impact', intro: 'back_office_home'),
        body: RefreshIndicator(
          onRefresh: _load,
          child: ListView(
            key: const Key('bo-home'),
            padding: const EdgeInsets.all(20),
            children: [
              Text(
                t('Hello, {name}', {'name': widget.user.fname.isNotEmpty ? widget.user.fname : widget.user.displayName}),
                style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 4),
              Text(widget.user.role == 1 ? t('Administrator') : t('Accountant'), style: const TextStyle(color: Brand.muted)),
              const SizedBox(height: 18),
              if (_error != null) ...[
                MessageBox(
                  text: _error!,
                  action: TextButton(onPressed: _load, child: Text(t('Try again'))),
                ),
                const SizedBox(height: 12),
              ],
              if (_loading && s == null) const Loading(),
              if (s != null) BackOfficeTiles(summary: s, onReturn: _load),
              const SizedBox(height: 18),
              Text(
                t('Reports, settings and everything else are on the Nsimbi website.'),
                style: const TextStyle(color: Brand.muted),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// One tile per job this account may do, with what is waiting.
class BackOfficeTiles extends StatelessWidget {
  const BackOfficeTiles({super.key, required this.summary, required this.onReturn});
  final BoSummary summary;

  /// Called when a screen opened from here is closed (to refresh the counts).
  final Future<void> Function() onReturn;

  Future<void> _open(BuildContext context, Widget screen) async {
    await Navigator.push(context, MaterialPageRoute<void>(builder: (_) => screen));
    await onReturn();
  }

  @override
  Widget build(BuildContext context) {
    final c = summary.caps;
    return Column(
      children: [
        if (c.reviewLoans)
          _JobTile(
            key: const Key('bo-reviews'),
            icon: Icons.fact_check_outlined,
            title: t('Loans to review'),
            count: summary.pendingLoans,
            onTap: () => _open(context, const PendingLoansScreen()),
          ),
        if (c.reviewTopups)
          _JobTile(
            key: const Key('bo-topups'),
            icon: Icons.playlist_add_check,
            title: t('Top-ups to review'),
            count: summary.pendingTopups,
            onTap: () => _open(context, const PendingTopupsScreen()),
          ),
        if (c.editLoans)
          _JobTile(
            key: const Key('bo-edits'),
            icon: Icons.edit_note,
            title: t('Edit loans'),
            count: summary.loansToEdit,
            waiting: false,
            onTap: () => _open(context, const EditableLoansScreen()),
          ),
        if (c.disburse)
          _JobTile(
            key: const Key('bo-disburse'),
            icon: Icons.send_to_mobile,
            title: t('Pay out loans'),
            count: summary.toDisburse,
            onTap: () => _open(context, const DisbursementsScreen()),
          ),
        if (c.paymentSlips)
          _JobTile(
            key: const Key('bo-slips'),
            icon: Icons.receipt_long,
            title: t('Payment slips'),
            count: summary.paymentSlips,
            onTap: () => _open(context, const PaymentSlipsScreen()),
          ),
        if (c.checkPayouts)
          _JobTile(
            key: const Key('bo-checks'),
            icon: Icons.rule,
            title: t('Payouts to check'),
            count: summary.payoutsToCheck,
            onTap: () => _open(context, const PayoutChecksScreen()),
          ),
        if (c.correctPayouts)
          _JobTile(
            key: const Key('bo-dates'),
            icon: Icons.edit_calendar,
            title: t('Correct payout dates'),
            count: 0,
            note: t('Loans and top-ups already paid out'),
            onTap: () => _open(context, const PaidOutScreen()),
          ),
      ],
    );
  }
}

class _JobTile extends StatelessWidget {
  const _JobTile({super.key, required this.icon, required this.title, required this.count, required this.onTap, this.waiting = true, this.note});
  final IconData icon;
  final String title;
  final int count;
  final VoidCallback onTap;

  /// False when [count] is what may be opened, not work waiting (no badge).
  final bool waiting;

  /// Shown instead of the count, for a job where nothing waits.
  final String? note;

  @override
  Widget build(BuildContext context) => Card(
    margin: const EdgeInsets.only(bottom: 10),
    child: ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      leading: CircleAvatar(
        backgroundColor: Brand.blueTint,
        child: Icon(icon, color: Brand.blue),
      ),
      title: Text(title, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 17)),
      subtitle: Text(
        note != null
            ? note!
            : !waiting
            ? (count == 1 ? t('1 loan not yet paid out') : t('{count} loans not yet paid out', {'count': count}))
            : count == 0
            ? t('Nothing waiting')
            : (count == 1 ? t('1 waiting') : t('{count} waiting', {'count': count})),
      ),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (waiting && count > 0)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
              decoration: BoxDecoration(color: Brand.warning, borderRadius: BorderRadius.circular(20)),
              child: Text('$count', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700)),
            ),
          const Icon(Icons.chevron_right),
        ],
      ),
      onTap: onTap,
    ),
  );
}
