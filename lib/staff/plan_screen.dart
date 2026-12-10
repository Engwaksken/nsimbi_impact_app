import 'package:flutter/material.dart';

import '../services.dart';
import '../theme.dart';
import '../ui/common.dart';
import 'models.dart';
import 'plan_edit_screen.dart';

/// One week of the officer's outreach plan. The week is always shown.
class PlanScreen extends StatefulWidget {
  const PlanScreen({super.key});

  @override
  State<PlanScreen> createState() => _PlanScreenState();
}

class _PlanScreenState extends State<PlanScreen> {
  DateTime _week = mondayOf(DateTime.now());
  WeekPlan? _data;
  OutreachOptions _options = OutreachOptions.fallback;
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _load();
      ServicesScope.of(context).outreach.options().then((o) {
        if (mounted) setState(() => _options = o);
      }).catchError((_) {});
    });
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final d = await ServicesScope.of(context).outreach.getPlan(_week);
      if (mounted) setState(() => _data = d);
    } catch (e) {
      if (mounted) setState(() => _error = describeError(context, e));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  void _shift(int weeks) {
    setState(() {
      _week = _week.add(Duration(days: 7 * weeks));
      _data = null;
    });
    _load();
  }

  Future<void> _edit() async {
    final d = _data;
    if (d == null) return;
    final saved = await Navigator.push<Plan>(
      context,
      MaterialPageRoute(builder: (_) => PlanEditScreen(weekStart: d.weekStart, existing: d.plan, options: _options)),
    );
    if (saved != null && mounted) {
      setState(() => _data = WeekPlan(weekStart: d.weekStart, editable: d.editable, plan: saved));
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Plan saved')));
    }
  }

  @override
  Widget build(BuildContext context) {
    final d = _data;
    final plan = d?.plan;
    final thisWeek = mondayOf(DateTime.now());
    return Scaffold(
      appBar: AppBar(title: const Text('Weekly plan')),
      floatingActionButton: d != null && d.editable
          ? FloatingActionButton.extended(
              key: const Key('plan-edit'),
              onPressed: _edit,
              icon: Icon(plan == null ? Icons.add : Icons.edit),
              label: Text(plan == null ? 'Make plan' : 'Change plan'),
            )
          : null,
      body: RefreshIndicator(
        onRefresh: _load,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
          children: [
            Row(
              children: [
                IconButton(tooltip: 'Previous week', onPressed: () => _shift(-1), icon: const Icon(Icons.chevron_left)),
                Expanded(
                  child: Column(
                    children: [
                      Text(_week == thisWeek ? 'This week' : (_week.isAfter(thisWeek) ? 'Coming week' : 'Past week'),
                          style: const TextStyle(color: Brand.muted)),
                      Text(weekLabel(_week), key: const Key('plan-week'), style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
                    ],
                  ),
                ),
                IconButton(tooltip: 'Next week', onPressed: () => _shift(1), icon: const Icon(Icons.chevron_right)),
              ],
            ),
            const SizedBox(height: 8),
            if (_error != null) MessageBox(text: _error!, action: TextButton(onPressed: _load, child: const Text('Retry'))),
            if (_loading) const Loading(),
            if (!_loading && d != null && plan == null)
              Padding(
                padding: const EdgeInsets.all(24),
                child: Text(
                  d.editable ? 'No plan for this week yet. Tap "Make plan" to add the places and people you will visit.' : 'No plan was made for this week.',
                  textAlign: TextAlign.center,
                  style: const TextStyle(fontSize: 16),
                ),
              ),
            if (!_loading && d != null && !d.editable && plan != null)
              const Padding(
                padding: EdgeInsets.only(bottom: 8),
                child: MessageBox(kind: MessageKind.info, text: 'This week can no longer be changed.'),
              ),
            if (plan != null) ...[
              if (plan.notes.isNotEmpty) ...[
                const SectionTitle('NOTES'),
                Text(plan.notes, style: const TextStyle(fontSize: 15)),
              ],
              for (final day in List.generate(7, (i) => d!.weekStart.add(Duration(days: i))))
                ..._dayItems(day, plan.items.where((i) => dateOnly(i.plannedDate) == day).toList()),
            ],
          ],
        ),
      ),
    );
  }

  List<Widget> _dayItems(DateTime day, List<PlanItem> items) {
    if (items.isEmpty) return const [];
    return [
      SectionTitle(shortDay(day).toUpperCase()),
      for (final i in items) ...[
        Card(
          child: ListTile(
            leading: const Icon(Icons.place_outlined, color: Brand.blue),
            title: Text('${_options.activityLabel(i.activity)} · ${i.location}'),
            subtitle: Text([
              if (i.subject != null) '${i.subject!.typeLabel}: ${i.subject!.name}',
              if (i.target.isNotEmpty) 'Target: ${i.target}',
              if (i.notes.isNotEmpty) i.notes,
            ].join('\n')),
            trailing: i.tripCount > 0 ? Chip(label: Text('${i.tripCount} trip${i.tripCount == 1 ? '' : 's'}')) : null,
          ),
        ),
        const SizedBox(height: 8),
      ],
    ];
  }
}
