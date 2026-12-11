import 'package:flutter/material.dart';

import '../auth/user.dart';
import '../l10n/l10n.dart';
import '../services.dart';
import '../staff/models.dart' show parseDate, shortDate;
import '../startup/models.dart';
import '../theme.dart';
import '../ui/common.dart';
import '../ui/language_menu.dart';
import 'add_startup_screen.dart';
import '../ui/change_password_screen.dart';
import '../ui/account_actions.dart';

/// ESO experience: the startups linked to this ESO, and registering a new one.
/// The server lists only the ESO's own startups, with no loan information.
class EsoHome extends StatefulWidget {
  const EsoHome({super.key, required this.user});
  final AppUser user;

  @override
  State<EsoHome> createState() => _EsoHomeState();
}

class _EsoHomeState extends State<EsoHome> {
  EsoData? _data;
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
      final d = await ServicesScope.of(context).eso.load();
      if (mounted) setState(() => _data = d);
    } catch (e) {
      if (mounted) setState(() => _error = describeError(context, e));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _add(EsoData d) async {
    await Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => AddStartupScreen(data: d)));
    if (mounted) await _load();
  }

  @override
  Widget build(BuildContext context) {
    final d = _data;
    return BackToExit(
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Nsimbi Impact'),
          actions: [
            const LanguageMenu(),
            const ChangePasswordButton(),
            const LogoutAction(),
          ],
        ),
        floatingActionButton: d == null
            ? null
            : FloatingActionButton.extended(
                key: const Key('eso-add-startup'),
                onPressed: () => _add(d),
                icon: const Icon(Icons.add_business_outlined),
                label: Text(t('Register a startup')),
              ),
        body: RefreshIndicator(
          onRefresh: _load,
          child: ListView(
            key: const Key('eso-home-list'),
            padding: const EdgeInsets.fromLTRB(20, 20, 20, 96),
            children: [
              Text(
                d != null && d.name.isNotEmpty ? d.name : t('Hello, {name}', {'name': widget.user.displayName}),
                key: const Key('eso-name'),
                style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 16),
              if (_error != null)
                MessageBox(
                  text: _error!,
                  action: TextButton(onPressed: _load, child: Text(t('Retry'))),
                ),
              if (_loading && d == null) const Loading(),
              if (d != null) ...[
                const SectionTitle('YOUR STARTUPS'),
                if (d.startups.isEmpty)
                  Text(t('No startups yet. Register the businesses you support, and our team will review them.')),
                for (final s in d.startups) _card(s),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _card(EsoStartup s) {
    final (color, background) = switch (s.status) {
      'active' => (Brand.greenDark, Brand.greenTint),
      'pending' => (Brand.warning, Brand.warningTint),
      _ => (Brand.error, const Color(0xFFFDECEA)),
    };
    final registered = parseDate(s.registeredOn);
    return Card(
      key: Key('eso-startup-${s.id}'),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(s.companyName, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(color: background, borderRadius: BorderRadius.circular(20)),
                  child: Text(s.statusLabel, style: TextStyle(color: color, fontWeight: FontWeight.w600, fontSize: 12)),
                ),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              [
                if (s.ceoName.isNotEmpty) s.ceoName,
                if (s.phone.isNotEmpty) s.phone,
              ].join(' · '),
            ),
            Text(
              [
                if (s.sector.isNotEmpty) s.sector,
                if (s.location.isNotEmpty) s.location,
                if (s.district.isNotEmpty) s.district,
              ].join(' · '),
              style: const TextStyle(color: Brand.muted),
            ),
            if (registered != null)
              Text(t('Registered {date}', {'date': shortDate(registered)}), style: const TextStyle(color: Brand.muted)),
            if (s.reviewNote.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Text(s.reviewNote, style: const TextStyle(color: Brand.error)),
              ),
          ],
        ),
      ),
    );
  }
}
