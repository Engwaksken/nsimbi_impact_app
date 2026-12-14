import 'package:flutter/material.dart';

import '../l10n/l10n.dart';

import '../auth/user.dart';
import '../backoffice/backoffice_api.dart';
import '../backoffice/backoffice_home.dart';
import '../services.dart';
import '../theme.dart';
import '../ui/common.dart';
import 'my_clients_screen.dart';
import 'plan_screen.dart';
import 'trip_form_screen.dart';
import 'trips_screen.dart';
import '../ui/account_actions.dart';

/// Loan officer home: log a trip, the week's plan, and trips so far.
class StaffHome extends StatefulWidget {
  const StaffHome({super.key, required this.user});
  final AppUser user;

  @override
  State<StaffHome> createState() => _StaffHomeState();
}

class _StaffHomeState extends State<StaffHome> with WidgetsBindingObserver {
  String? _syncMessage;

  /// Office work this officer may also do (payouts), when the server allows it.
  BoSummary? _office;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _sync(quiet: true);
      _loadOffice();
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _sync(quiet: true);
  }

  /// Most officers have no office work: the server refuses them, and nothing shows.
  Future<void> _loadOffice() async {
    try {
      final s = await ServicesScope.of(context).backOffice.summary();
      if (mounted) setState(() => _office = s.caps.any ? s : null);
    } catch (_) {
      if (mounted) setState(() => _office = null);
    }
  }

  Future<void> _sync({bool quiet = false}) async {
    final s = ServicesScope.of(context);
    if (s.trips.waitingCount(widget.user.id) == 0) return;
    final r = await s.trips.sync(s.outreach, widget.user.id);
    if (!mounted) return;
    if (r.stoppedBy?.authError != null) {
      s.auth.sessionRejected(r.stoppedBy!.authError!);
      return;
    }
    setState(() {
      if (r.saved > 0) {
        _syncMessage = r.saved == 1
            ? t('1 pending trip was sent and saved.')
            : t('{count} pending trips were sent and saved.', {'count': r.saved});
      } else if (!quiet && r.stoppedBy != null) {
        _syncMessage = r.stoppedBy!.error;
      } else {
        _syncMessage = null;
      }
    });
  }

  /// Log out. Trips still on this phone stay there and are sent at the next
  /// sign-in; the question says so when there are any.
  Future<void> _signOut() async {
    final waiting = ServicesScope.of(context).trips.waitingCount(widget.user.id);
    await confirmLogout(
      context,
      message: waiting == 0
          ? null
          : waiting == 1
          ? t('1 trip is still on this phone and not saved on the server. It stays here and is sent when you sign in again.')
          : t(
              '{count} trips are still on this phone and not saved on the server. They stay here and are sent when you sign in again.',
              {'count': waiting},
            ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final s = ServicesScope.of(context);
    return BackToExit(
      child: Scaffold(
        appBar: homeAppBar(title: t('Nsimbi field work'), intro: 'staff_home', onLogout: _signOut),
        body: RefreshIndicator(
          onRefresh: () async {
            await Future.wait([_sync(), _loadOffice()]);
          },
          child: ListView(
            padding: const EdgeInsets.all(20),
            children: [
              Text(
                t('Hello, {name}', {'name': widget.user.fname.isNotEmpty ? widget.user.fname : widget.user.displayName}),
                style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 4),
              Text(t('Loan officer'), style: TextStyle(color: Brand.muted)),
              if (s.auth.startedOffline) ...[
                const SizedBox(height: 14),
                MessageBox(
                  kind: MessageKind.warning,
                  text: t('You are offline. Trips you log are kept on this phone and sent when you are back online.'),
                ),
              ],
              ListenableBuilder(
                listenable: s.trips,
                builder: (context, _) {
                  final waiting = s.trips.waitingCount(widget.user.id);
                  if (waiting == 0) {
                    return _syncMessage == null
                        ? const SizedBox.shrink()
                        : Padding(
                            padding: const EdgeInsets.only(top: 14),
                            child: MessageBox(text: _syncMessage!, kind: MessageKind.success),
                          );
                  }
                  return Padding(
                    padding: const EdgeInsets.only(top: 14),
                    child: MessageBox(
                      kind: MessageKind.warning,
                      text:
                          '${waiting == 1 ? t('1 trip is pending sync.') : t('{count} trips are pending sync.', {'count': waiting})} '
                          '${_syncMessage ?? t('They are on this phone, not yet on the server.')}',
                      action: s.trips.syncing
                          ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2))
                          : TextButton(onPressed: () => _sync(), child: Text(t('Send now'))),
                    ),
                  );
                },
              ),
              const SizedBox(height: 22),
              FilledButton.icon(
                key: const Key('log-trip'),
                style: FilledButton.styleFrom(
                  minimumSize: const Size.fromHeight(72),
                  textStyle: const TextStyle(fontSize: 20, fontWeight: FontWeight.w700),
                ),
                icon: const Icon(Icons.two_wheeler, size: 28),
                label: Text(t('Log a trip')),
                onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => TripFormScreen(user: widget.user))),
              ),
              const SizedBox(height: 14),
              _HomeTile(
                icon: Icons.event_note,
                title: t("This week's plan"),
                subtitle: t('Where you will go and who you will see'),
                onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const PlanScreen())),
              ),
              const SizedBox(height: 10),
              _HomeTile(
                key: const Key('my-clients'),
                icon: Icons.people_alt_outlined,
                title: t('My clients'),
                subtitle: t('Who owes, who is overdue, and their numbers'),
                onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => MyClientsScreen(user: widget.user))),
              ),
              const SizedBox(height: 10),
              _HomeTile(
                icon: Icons.receipt_long,
                title: t('My trips'),
                subtitle: t('Trips logged and money spent this month'),
                onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => TripsScreen(user: widget.user))),
              ),
              if (_office != null) ...[
                const SectionTitle('Office work'),
                BackOfficeTiles(summary: _office!, onReturn: _loadOffice),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _HomeTile extends StatelessWidget {
  const _HomeTile({super.key, required this.icon, required this.title, required this.subtitle, required this.onTap});
  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Card(
    child: ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      leading: CircleAvatar(
        backgroundColor: Brand.blueTint,
        child: Icon(icon, color: Brand.blue),
      ),
      title: Text(title, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 17)),
      subtitle: Text(subtitle),
      trailing: const Icon(Icons.chevron_right),
      onTap: onTap,
    ),
  );
}
