import 'package:flutter/material.dart';

import '../auth/user.dart';
import '../services.dart';
import '../theme.dart';
import '../ui/common.dart';
import 'plan_screen.dart';
import 'trip_form_screen.dart';
import 'trips_screen.dart';

/// Loan officer home: log a trip, the week's plan, and trips so far.
class StaffHome extends StatefulWidget {
  const StaffHome({super.key, required this.user});
  final AppUser user;

  @override
  State<StaffHome> createState() => _StaffHomeState();
}

class _StaffHomeState extends State<StaffHome> with WidgetsBindingObserver {
  String? _syncMessage;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) => _sync(quiet: true));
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
        _syncMessage = r.saved == 1 ? '1 pending trip was sent and saved.' : '${r.saved} pending trips were sent and saved.';
      } else if (!quiet && r.stoppedBy != null) {
        _syncMessage = r.stoppedBy!.error;
      } else {
        _syncMessage = null;
      }
    });
  }

  Future<void> _signOut() async {
    final s = ServicesScope.of(context);
    final waiting = s.trips.waitingCount(widget.user.id);
    if (waiting > 0) {
      final ok = await showDialog<bool>(
        context: context,
        builder: (c) => AlertDialog(
          title: const Text('Trips not sent yet'),
          content: Text(
            '$waiting ${waiting == 1 ? 'trip is' : 'trips are'} still on this phone and not saved on the server. '
            'They stay here and are sent when you sign in again.',
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Stay signed in')),
            TextButton(onPressed: () => Navigator.pop(c, true), child: const Text('Sign out')),
          ],
        ),
      );
      if (ok != true) return;
    }
    await s.auth.signOut();
  }

  @override
  Widget build(BuildContext context) {
    final s = ServicesScope.of(context);
    return Scaffold(
      appBar: AppBar(
        title: const Text('Nsimbi field work'),
        actions: [
          IconButton(tooltip: 'Sign out', icon: const Icon(Icons.logout), onPressed: _signOut),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: () => _sync(),
        child: ListView(
          padding: const EdgeInsets.all(20),
          children: [
            Text('Hello, ${widget.user.fname.isNotEmpty ? widget.user.fname : widget.user.displayName}',
                style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w700)),
            const SizedBox(height: 4),
            const Text('Loan officer', style: TextStyle(color: Brand.muted)),
            if (s.auth.startedOffline) ...[
              const SizedBox(height: 14),
              const MessageBox(
                kind: MessageKind.warning,
                text: 'You are offline. Trips you log are kept on this phone and sent when you are back online.',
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
                    text: '$waiting ${waiting == 1 ? 'trip is' : 'trips are'} pending sync. '
                        '${_syncMessage ?? 'They are on this phone, not yet on the server.'}',
                    action: s.trips.syncing
                        ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2))
                        : TextButton(onPressed: () => _sync(), child: const Text('Send now')),
                  ),
                );
              },
            ),
            const SizedBox(height: 22),
            FilledButton.icon(
              key: const Key('log-trip'),
              style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(72), textStyle: const TextStyle(fontSize: 20, fontWeight: FontWeight.w700)),
              icon: const Icon(Icons.two_wheeler, size: 28),
              label: const Text('Log a trip'),
              onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => TripFormScreen(user: widget.user))),
            ),
            const SizedBox(height: 14),
            _HomeTile(
              icon: Icons.event_note,
              title: "This week's plan",
              subtitle: 'Where you will go and who you will see',
              onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const PlanScreen())),
            ),
            const SizedBox(height: 10),
            _HomeTile(
              icon: Icons.receipt_long,
              title: 'My trips',
              subtitle: 'Trips logged and money spent this month',
              onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => TripsScreen(user: widget.user))),
            ),
          ],
        ),
      ),
    );
  }
}

class _HomeTile extends StatelessWidget {
  const _HomeTile({required this.icon, required this.title, required this.subtitle, required this.onTap});
  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Card(
        child: ListTile(
          contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          leading: CircleAvatar(backgroundColor: Brand.blueTint, child: Icon(icon, color: Brand.blue)),
          title: Text(title, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 17)),
          subtitle: Text(subtitle),
          trailing: const Icon(Icons.chevron_right),
          onTap: onTap,
        ),
      );
}
