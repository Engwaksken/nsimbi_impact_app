import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../audio/speaker_button.dart';
import '../api/api_client.dart';
import '../auth/user.dart';
import '../l10n/l10n.dart';
import '../services.dart';
import '../theme.dart';
import '../ui/common.dart';
import 'models.dart';
import 'trip_form_screen.dart';

/// The officer's own clients and startups with their loan, overdue first.
/// Read-only: it changes nothing on the server.
class MyClientsScreen extends StatefulWidget {
  const MyClientsScreen({super.key, required this.user});
  final AppUser user;

  @override
  State<MyClientsScreen> createState() => _MyClientsScreenState();
}

class _MyClientsScreenState extends State<MyClientsScreen> {
  final _search = TextEditingController();
  Timer? _debounce;
  String _filter = 'all';
  List<MyClient> _clients = [];
  MyClientsPage? _counts;
  bool _hasMore = false;
  bool _loading = false;
  String? _error;

  /// Answers to older requests (an earlier search) are ignored.
  int _request = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _search.dispose();
    super.dispose();
  }

  Future<void> _load({bool more = false}) async {
    final request = ++_request;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final page = await ServicesScope.of(context).outreach.myClients(
        q: _search.text.trim(),
        filter: _filter,
        offset: more ? _clients.length : 0,
      );
      if (!mounted || request != _request) return;
      setState(() {
        _clients = more ? [..._clients, ...page.clients] : page.clients;
        _hasMore = page.hasMore;
        _counts = page;
      });
    } on NetworkException catch (e) {
      if (mounted && request == _request) setState(() => _error = e.message);
    } on ApiException catch (e) {
      if (mounted && request == _request) setState(() => _error = e.message);
    } finally {
      if (mounted && request == _request) setState(() => _loading = false);
    }
  }

  void _searchChanged(String _) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 400), _load);
  }

  void _setFilter(String f) {
    if (f == _filter) return;
    setState(() => _filter = f);
    _load();
  }

  @override
  Widget build(BuildContext context) {
    final c = _counts;
    final filters = {
      'all': c == null ? t('All') : t('All ({count})', {'count': c.all}),
      'owing': c == null ? t('Owing') : t('Owing ({count})', {'count': c.owing}),
      'overdue': c == null ? t('Overdue') : t('Overdue ({count})', {'count': c.overdue}),
    };
    return Scaffold(
      appBar: AppBar(title: Text(t('My clients')), actions: const [SpeakerButton(intro: 'my_clients')]),
      body: RefreshIndicator(
        onRefresh: _load,
        child: ListView(
          key: const Key('my-clients-list'),
          padding: const EdgeInsets.all(16),
          children: [
            TextField(
              key: const Key('my-clients-search'),
              controller: _search,
              onChanged: _searchChanged,
              textInputAction: TextInputAction.search,
              onSubmitted: (_) {
                _debounce?.cancel();
                _load();
              },
              decoration: InputDecoration(
                prefixIcon: const Icon(Icons.search),
                hintText: t('Name, business, place or phone'),
              ),
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              children: [
                for (final e in filters.entries)
                  ChoiceChip(
                    key: Key('my-clients-filter-${e.key}'),
                    label: Text(e.value),
                    selected: _filter == e.key,
                    onSelected: (_) => _setFilter(e.key),
                  ),
              ],
            ),
            const SizedBox(height: 8),
            Text(t('Clients and startups assigned to you.'), style: TextStyle(color: Brand.muted, fontSize: 12)),
            const SizedBox(height: 8),
            if (_error != null)
              MessageBox(
                text: _error!,
                action: TextButton(onPressed: _load, child: Text(t('Retry'))),
              ),
            if (!_loading && _error == null && _clients.isEmpty)
              Padding(
                padding: const EdgeInsets.all(24),
                child: Text(
                  _search.text.trim().isNotEmpty || _filter != 'all'
                      ? t('No clients match.')
                      : t('No clients are assigned to you yet.'),
                  textAlign: TextAlign.center,
                ),
              ),
            for (final client in _clients) ...[
              _ClientCard(
                client: client,
                onTap: () => _open(client),
                actions: [
                  RowAction(id: 'view', label: t('View'), icon: Icons.visibility_outlined, onTap: () => _open(client)),
                  if (client.phone.isNotEmpty) RowAction(id: 'call', label: t('Call'), icon: Icons.call, onTap: () => _call(client)),
                  RowAction(id: 'log-trip', label: t('Log a trip to them'), icon: Icons.two_wheeler, onTap: () => _logTrip(client)),
                ],
              ),
              const SizedBox(height: 8),
            ],
            if (_loading) const Loading(),
            if (_hasMore && !_loading) OutlinedButton(onPressed: () => _load(more: true), child: Text(t('Show more'))),
          ],
        ),
      ),
    );
  }

  /// Opens the phone's dialer, or copies the number where there is none (iOS
  /// for now), closing [sheet] first so the message shows.
  Future<void> _call(MyClient client, {BuildContext? sheet}) async {
    final messenger = ScaffoldMessenger.of(context);
    if (await ServicesScope.of(context).dialer.dial(client.phone)) return;
    await Clipboard.setData(ClipboardData(text: client.phone));
    if (sheet != null && sheet.mounted) Navigator.pop(sheet);
    messenger.showSnackBar(SnackBar(content: Text(t('Number copied: {phone}', {'phone': client.phone}))));
  }

  void _logTrip(MyClient client) => Navigator.push(
    context,
    MaterialPageRoute<void>(
      builder: (_) => TripFormScreen(user: widget.user, subject: client.subject, place: client.place),
    ),
  );

  Future<void> _open(MyClient client) async {
    await showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (sheet) => SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(client.name, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w700)),
              Text(
                [client.subject.typeLabel, if (client.business.isNotEmpty) client.business].join(' · '),
                style: TextStyle(color: Brand.muted),
              ),
              const SizedBox(height: 12),
              if (client.place.isNotEmpty) _Line(icon: Icons.place_outlined, text: client.place),
              if (client.phone.isNotEmpty) _Line(icon: Icons.phone_outlined, text: client.phone),
              _Line(
                icon: Icons.account_balance_wallet_outlined,
                text: client.loanLabel,
                color: client.overdue ? Brand.error : null,
              ),
              const SizedBox(height: 16),
              if (client.phone.isNotEmpty)
                OutlinedButton.icon(
                  key: const Key('client-call'),
                  icon: const Icon(Icons.call),
                  label: Text(t('Call')),
                  onPressed: () => _call(client, sheet: sheet),
                ),
              const SizedBox(height: 8),
              FilledButton.icon(
                key: const Key('client-log-trip'),
                icon: const Icon(Icons.two_wheeler),
                label: Text(t('Log a trip to them')),
                onPressed: () {
                  Navigator.pop(sheet);
                  _logTrip(client);
                },
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ClientCard extends StatelessWidget {
  const _ClientCard({required this.client, required this.onTap, required this.actions});
  final List<RowAction> actions;
  final MyClient client;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final sub = [if (client.business.isNotEmpty) client.business, if (client.place.isNotEmpty) client.place].join(' · ');
    return Card(
      child: ListTile(
        key: Key('my-client-${client.type}-${client.id}'),
        onTap: onTap,
        leading: CircleAvatar(
          backgroundColor: client.overdue ? Brand.error.withValues(alpha: .12) : Brand.blueTint,
          child: Icon(
            client.type == 'startup' ? Icons.rocket_launch_outlined : Icons.person_outline,
            color: client.overdue ? Brand.error : Brand.blue,
          ),
        ),
        title: Text(client.name, style: const TextStyle(fontWeight: FontWeight.w700)),
        subtitle: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (sub.isNotEmpty) Text(sub),
            Text(
              client.loanLabel,
              style: TextStyle(
                color: client.overdue ? Brand.error : (client.owing ? Brand.ink : Brand.muted),
                fontWeight: client.owing ? FontWeight.w600 : FontWeight.normal,
              ),
            ),
          ],
        ),
        trailing: RowMenu(key: Key('client-menu-${client.type}-${client.id}'), actions: actions),
      ),
    );
  }
}

class _Line extends StatelessWidget {
  const _Line({required this.icon, required this.text, this.color});
  final IconData icon;
  final String text;
  final Color? color;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 4),
    child: Row(
      children: [
        Icon(icon, size: 20, color: color ?? Brand.muted),
        const SizedBox(width: 10),
        Expanded(child: Text(text, style: TextStyle(color: color, fontSize: 16))),
      ],
    ),
  );
}
