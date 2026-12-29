import 'package:flutter/material.dart';

import '../audio/speaker_button.dart';
import '../l10n/l10n.dart';
import '../theme.dart';
import '../ui/common.dart';
import 'backoffice_api.dart';

/// Loads a list from the server, with pull-to-refresh and the error in
/// words. [build] gets a reload to call after an action.
class BoLoadPage<T> extends StatefulWidget {
  const BoLoadPage({super.key, required this.title, required this.intro, required this.load, required this.build, this.empty});

  final String title;

  /// The voice guide's words for this screen (lib/audio/prompts.dart).
  final String intro;
  final Future<T> Function(BuildContext context) load;
  final List<Widget> Function(BuildContext context, T data, Future<void> Function() reload) build;

  /// Shown instead of [build]'s rows when it returns none.
  final String? empty;

  @override
  State<BoLoadPage<T>> createState() => _BoLoadPageState<T>();
}

class _BoLoadPageState<T> extends State<BoLoadPage<T>> {
  T? _data;
  String? _error;
  bool _loading = true;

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
      final d = await widget.load(context);
      if (mounted) setState(() => _data = d);
    } catch (e) {
      if (mounted) setState(() => _error = describeError(context, e));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final d = _data;
    final rows = d == null ? const <Widget>[] : widget.build(context, d, _load);
    return Scaffold(
      appBar: AppBar(title: Text(widget.title), actions: [SpeakerButton(intro: widget.intro)]),
      body: RefreshIndicator(
        onRefresh: _load,
        child: ListView(
          key: const Key('bo-list'),
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
          children: [
            if (_error != null) ...[
              MessageBox(
                text: _error!,
                action: TextButton(onPressed: _load, child: Text(t('Try again'))),
              ),
              const SizedBox(height: 12),
            ],
            if (_loading && d == null) const Loading(),
            if (d != null && rows.isEmpty && widget.empty != null)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 40),
                child: Column(
                  children: [
                    const Icon(Icons.task_alt, size: 48, color: Brand.green),
                    const SizedBox(height: 12),
                    Text(widget.empty!, key: const Key('bo-empty'), textAlign: TextAlign.center, style: const TextStyle(fontSize: 16)),
                  ],
                ),
              ),
            ...rows,
          ],
        ),
      ),
    );
  }
}

/// Opens an action page. When it closes with the server's message the
/// message is shown and the list loaded again.
Future<void> openBoAction(BuildContext context, Widget page, Future<void> Function() reload) async {
  final message = await Navigator.of(context).push<String>(MaterialPageRoute(builder: (_) => page));
  if (message == null || !context.mounted) return;
  ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
  await reload();
}

/// One row of a list: who, how much, and a line of detail.
class BoTile extends StatelessWidget {
  const BoTile({super.key, required this.title, required this.amount, required this.lines, required this.onTap, this.badge, this.repayment});

  final String title;
  final String amount;
  final List<String> lines;
  final VoidCallback onTap;
  final String? badge;
  final RepaymentRecord? repayment;

  @override
  Widget build(BuildContext context) => Card(
    margin: const EdgeInsets.only(bottom: 10),
    child: InkWell(
      borderRadius: BorderRadius.circular(12),
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16)),
                  const SizedBox(height: 4),
                  for (final l in lines.where((l) => l.isNotEmpty)) Text(l, style: const TextStyle(color: Brand.muted)),
                  if (badge != null || (repayment != null && !repayment!.isNew)) ...[
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: [
                        if (badge != null) _Pill(text: badge!, color: Brand.warning, tint: Brand.warningTint),
                        if (repayment != null && !repayment!.isNew) RepaymentBadge(repayment!),
                      ],
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(width: 10),
            Text(amount, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16)),
            const Icon(Icons.chevron_right),
          ],
        ),
      ),
    ),
  );
}

class _Pill extends StatelessWidget {
  const _Pill({required this.text, required this.color, required this.tint});
  final String text;
  final Color color;
  final Color tint;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
    decoration: BoxDecoration(color: tint, borderRadius: BorderRadius.circular(20)),
    child: Text(text, style: TextStyle(color: color, fontWeight: FontWeight.w600, fontSize: 12)),
  );
}

/// "Late now", "Paid late before", "Pays on time"...
class RepaymentBadge extends StatelessWidget {
  const RepaymentBadge(this.record, {super.key});
  final RepaymentRecord record;

  @override
  Widget build(BuildContext context) {
    final color = switch (record.level) {
      'late' => Brand.error,
      'was_late' => Brand.warning,
      'good' => Brand.greenDark,
      _ => Brand.muted,
    };
    return _Pill(text: record.label, color: color, tint: color.withValues(alpha: .12));
  }
}

/// The client's repayment record, for whoever decides on their loan.
class RepaymentCard extends StatelessWidget {
  const RepaymentCard(this.record, {super.key});
  final RepaymentRecord record;

  @override
  Widget build(BuildContext context) => Card(
    key: const Key('repayment-record'),
    child: Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(t('Repayment record'), style: const TextStyle(color: Brand.muted, fontSize: 13)),
          const SizedBox(height: 6),
          RepaymentBadge(record),
          const SizedBox(height: 6),
          Text(record.text, style: const TextStyle(fontSize: 16)),
        ],
      ),
    ),
  );
}

/// Label and value pairs in a card. Empty values are left out.
class BoFacts extends StatelessWidget {
  const BoFacts(this.facts, {super.key});
  final List<(String, String)> facts;

  @override
  Widget build(BuildContext context) => Card(
    child: Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (final (label, value) in facts.where((f) => f.$2.trim().isNotEmpty))
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(label, style: const TextStyle(color: Brand.muted, fontSize: 13)),
                  Text(value, style: const TextStyle(fontSize: 16)),
                ],
              ),
            ),
        ],
      ),
    ),
  );
}

/// Asks before something that cannot be undone from the app.
Future<bool> boConfirm(BuildContext context, {required String title, required String message, required String action}) async =>
    await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text(title),
        content: Text(message),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: Text(t('Cancel'))),
          FilledButton(key: const Key('bo-confirm'), onPressed: () => Navigator.pop(c, true), child: Text(action)),
        ],
      ),
    ) ??
    false;

/// Whole shillings typed with or without commas; null when nothing usable.
int? parseAmount(String s) {
  final digits = s.replaceAll(RegExp(r'[^0-9]'), '');
  return digits.isEmpty ? null : int.tryParse(digits);
}

/// [purpose]: 'salary' or 'business' for a staff loan, when the server says.
String clientTypeLabel(String type, [String purpose = '']) => switch (type) {
  'member' when purpose == 'business' => t('Staff member - business'),
  'member' when purpose == 'salary' => t('Staff member - salary'),
  'customer' => t('Client'),
  'member' => t('Staff member'),
  'startup' => t('Startup'),
  'organisation' => t('Organisation'),
  _ => '',
};

/// Methods to choose from, as chips.
class BoMethodChips extends StatelessWidget {
  const BoMethodChips({super.key, required this.methods, required this.selected, required this.onSelected});
  final List<(String, String)> methods;
  final String? selected;
  final ValueChanged<String>? onSelected;

  @override
  Widget build(BuildContext context) => Wrap(
    spacing: 8,
    runSpacing: 8,
    children: [
      for (final (code, label) in methods)
        ChoiceChip(
          key: Key('method-$code'),
          label: Text(t(label)),
          selected: selected == code,
          onSelected: onSelected == null ? null : (_) => onSelected!(code),
        ),
    ],
  );
}

/// The button that sends an action, busy while it is being sent.
class BoSendButton extends StatelessWidget {
  const BoSendButton({super.key, required this.label, required this.onPressed, required this.sending, this.danger = false, this.icon});
  final String label;
  final VoidCallback? onPressed;
  final bool sending;
  final bool danger;
  final IconData? icon;

  @override
  Widget build(BuildContext context) => FilledButton.icon(
    style: FilledButton.styleFrom(
      minimumSize: const Size.fromHeight(52),
      backgroundColor: danger ? Brand.error : null,
    ),
    onPressed: sending ? null : onPressed,
    icon: sending
        ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
        : Icon(icon ?? Icons.check),
    label: Text(label),
  );
}
