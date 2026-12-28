import 'package:flutter/material.dart';

import '../audio/speaker_button.dart';
import '../auth/user.dart';
import '../l10n/l10n.dart';
import '../services.dart';
import '../theme.dart';
import '../ui/common.dart';
import 'models.dart';
import 'trip_form_screen.dart';
import 'trip_queue.dart';

/// The officer's own trips for a month, with totals from the server, and any
/// trips still waiting on this phone.
class TripsScreen extends StatefulWidget {
  const TripsScreen({super.key, required this.user});
  final AppUser user;

  @override
  State<TripsScreen> createState() => _TripsScreenState();
}

class _TripsScreenState extends State<TripsScreen> {
  late DateTime _month = DateTime(DateTime.now().year, DateTime.now().month);
  final List<TravelLog> _logs = [];
  int _total = 0;
  int _count = 0;
  bool _hasMore = false;
  bool _loading = true;
  String? _error;
  OutreachOptions _options = OutreachOptions.fallback;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _load();
      ServicesScope.of(context).outreach
          .options()
          .then((o) {
            if (mounted) setState(() => _options = o);
          })
          .catchError((_) {});
    });
  }

  DateTime get _monthEnd {
    final last = DateTime(_month.year, _month.month + 1, 0);
    final today = dateOnly(DateTime.now());
    return last.isAfter(today) ? today : last;
  }

  Future<void> _load({bool more = false}) async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final page = await ServicesScope.of(context).outreach.travelLogs(from: _month, to: _monthEnd, offset: more ? _logs.length : 0);
      if (!mounted) return;
      setState(() {
        if (!more) _logs.clear();
        _logs.addAll(page.logs);
        _hasMore = page.hasMore;
        _total = page.totalAmount;
        _count = page.tripCount;
      });
    } catch (e) {
      if (mounted) setState(() => _error = describeError(context, e));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  void _shiftMonth(int by) {
    setState(() => _month = DateTime(_month.year, _month.month + by));
    _load();
  }

  Future<void> _sendNow() async {
    final s = ServicesScope.of(context);
    final r = await s.trips.sync(s.outreach, widget.user.id);
    if (!mounted) return;
    if (r.stoppedBy?.authError != null) {
      s.auth.sessionRejected(r.stoppedBy!.authError!);
      return;
    }
    if (r.saved > 0) _load();
    if (r.stoppedBy != null) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(r.stoppedBy!.error ?? t('Could not send.'))));
    }
  }

  Future<void> _discard(PendingTrip trip) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text(t('Remove this trip?')),
        content: Text(
          t('{amount} to {place} will be removed from this phone. It was never saved on the server.', {
            'amount': ugx(trip.amount),
            'place': trip.destination,
          }),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: Text(t('Keep'))),
          TextButton(onPressed: () => Navigator.pop(c, true), child: Text(t('Remove'))),
        ],
      ),
    );
    if (ok == true && mounted) await ServicesScope.of(context).trips.remove(trip.clientKey);
  }

  @override
  Widget build(BuildContext context) {
    final s = ServicesScope.of(context);
    final now = DateTime.now();
    final isCurrentMonth = _month.year == now.year && _month.month == now.month;
    return Scaffold(
      appBar: AppBar(title: Text(t('My trips')), actions: const [SpeakerButton(intro: 'my_trips')]),
      body: RefreshIndicator(
        onRefresh: _load,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            ListenableBuilder(
              listenable: s.trips,
              builder: (context, _) {
                final pending = s.trips.forOwner(widget.user.id);
                if (pending.isEmpty) return const SizedBox.shrink();
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        const Expanded(child: SectionTitle('ON THIS PHONE, NOT YET SAVED')),
                        if (s.trips.syncing)
                          const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2))
                        else
                          TextButton(onPressed: _sendNow, child: Text(t('Send now'))),
                      ],
                    ),
                    for (final t in pending) ...[
                      _PendingCard(
                        trip: t,
                        options: _options,
                        onFix: t.state == PendingState.rejected
                            ? () => Navigator.push(
                                context,
                                MaterialPageRoute(
                                  builder: (_) => TripFormScreen(user: widget.user, retry: t),
                                ),
                              )
                            : null,
                        onRemove: () => _discard(t),
                      ),
                      const SizedBox(height: 8),
                    ],
                  ],
                );
              },
            ),
            Row(
              children: [
                IconButton(tooltip: t('Previous month'), onPressed: () => _shiftMonth(-1), icon: const Icon(Icons.chevron_left)),
                Expanded(
                  child: Text(
                    '${monthNames[_month.month - 1]} ${_month.year}',
                    textAlign: TextAlign.center,
                    style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
                  ),
                ),
                IconButton(
                  tooltip: t('Next month'),
                  onPressed: isCurrentMonth ? null : () => _shiftMonth(1),
                  icon: const Icon(Icons.chevron_right),
                ),
              ],
            ),
            Card(
              color: Brand.blueTint,
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(t('Spent on travel'), style: TextStyle(color: Brand.muted)),
                          Text(
                            ugx(_total),
                            key: const Key('trips-total'),
                            style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800, color: Brand.blue),
                          ),
                        ],
                      ),
                    ),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Text(t('Trips'), style: TextStyle(color: Brand.muted)),
                        Text('$_count', style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800)),
                      ],
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 4),
            Text(t('Saved on the server. Trips still on this phone are not counted.'), style: TextStyle(color: Brand.muted, fontSize: 12)),
            const SizedBox(height: 12),
            if (_error != null)
              MessageBox(
                text: _error!,
                action: TextButton(onPressed: _load, child: Text(t('Retry'))),
              ),
            if (!_loading && _error == null && _logs.isEmpty)
              Padding(
                padding: EdgeInsets.all(24),
                child: Text(t('No trips saved this month.'), textAlign: TextAlign.center),
              ),
            for (final log in _logs) ...[_LogCard(log: log, options: _options), const SizedBox(height: 8)],
            if (_loading) const Loading(),
            if (_hasMore && !_loading) OutlinedButton(onPressed: () => _load(more: true), child: Text(t('Show more'))),
          ],
        ),
      ),
    );
  }
}

class _LogCard extends StatelessWidget {
  const _LogCard({required this.log, required this.options});
  final TravelLog log;
  final OutreachOptions options;

  @override
  Widget build(BuildContext context) {
    final details = <String>[
      if (log.subjectName != null && log.subjectName!.isNotEmpty)
        '${log.subjectType == 'startup' ? t('Startup') : t('Client')}: ${log.subjectName}',
      if (log.planItemLabel.isNotEmpty) t('Planned: {item}', {'item': log.planItemLabel}),
      if (log.outcome != null) options.outcomeLabel(log.outcome),
    ];
    return Card(
      child: ListTile(
        title: Text('${options.transportLabel(log.transport)} to ${log.destination}'),
        subtitle: Text(
          ['${shortDay(log.tripAt)}, ${timeOfDay(log.tripAt)}', if (log.purpose.isNotEmpty) log.purpose, ...details].join('\n'),
        ),
        isThreeLine: details.isNotEmpty || log.purpose.isNotEmpty,
        trailing: Text(ugx(log.amount), style: const TextStyle(fontWeight: FontWeight.w700)),
      ),
    );
  }
}

class _PendingCard extends StatelessWidget {
  const _PendingCard({required this.trip, required this.options, required this.onRemove, this.onFix});
  final PendingTrip trip;
  final OutreachOptions options;
  final VoidCallback onRemove;
  final VoidCallback? onFix;

  @override
  Widget build(BuildContext context) {
    final rejected = trip.state == PendingState.rejected;
    return Card(
      color: rejected ? const Color(0xFFFFF7F7) : Brand.warningTint,
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    '${options.transportLabel(trip.transport)} to ${trip.destination}',
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                ),
                Text(ugx(trip.amount), style: const TextStyle(fontWeight: FontWeight.w700)),
                if (rejected)
                  RowMenu(
                    key: const Key('trip-menu'),
                    actions: [
                      if (onFix != null) RowAction(id: 'fix', label: t('Fix'), icon: Icons.edit_outlined, onTap: onFix!),
                      RowAction(id: 'remove', label: t('Remove'), icon: Icons.delete_outline, danger: true, onTap: onRemove),
                    ],
                  ),
              ],
            ),
            const SizedBox(height: 4),
            Text('${shortDay(trip.tripAt)}, ${timeOfDay(trip.tripAt)}', style: const TextStyle(color: Brand.muted)),
            const SizedBox(height: 6),
            PendingChip(rejected: rejected),
            if (trip.error != null) ...[
              const SizedBox(height: 6),
              Text([trip.error!, ...trip.fieldErrors.values].join(' '), style: TextStyle(color: rejected ? Brand.error : Brand.warning)),
            ],
            // Nothing is saved until it is fixed, so Fix is not only in the menu.
            if (rejected && onFix != null)
              Align(
                alignment: Alignment.centerRight,
                child: FilledButton(
                  style: FilledButton.styleFrom(minimumSize: const Size(96, 40)),
                  onPressed: onFix,
                  child: Text(t('Fix')),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
