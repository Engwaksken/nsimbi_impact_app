import 'package:flutter/material.dart';

import '../audio/speaker_button.dart';
import '../api/api_client.dart';
import '../l10n/l10n.dart';
import '../services.dart';
import '../theme.dart';
import '../ui/common.dart';
import 'models.dart';
import 'subject_picker.dart';

/// Checks one plan item with the server's rules. Returns field => message.
Map<String, String> validatePlanItem(PlanItem item, DateTime weekStart) {
  final errors = <String, String>{};
  final day = dateOnly(item.plannedDate);
  if (day.isBefore(weekStart) || day.isAfter(weekStart.add(const Duration(days: 6)))) {
    errors['planned_date'] = t('The day must be in this week.');
  }
  if (item.location.trim().isEmpty) errors['location'] = t('Enter where you will go.');
  if (item.activity.isEmpty) errors['activity'] = t('Choose an activity.');
  return errors;
}

/// Makes or changes the plan for one week. Saved all at once.
class PlanEditScreen extends StatefulWidget {
  const PlanEditScreen({super.key, required this.weekStart, required this.options, this.existing});

  final DateTime weekStart;
  final OutreachOptions options;
  final Plan? existing;

  @override
  State<PlanEditScreen> createState() => _PlanEditScreenState();
}

class _PlanEditScreenState extends State<PlanEditScreen> {
  late final TextEditingController _notes = TextEditingController(text: widget.existing?.notes ?? '');
  late List<PlanItem> _items = [for (final i in widget.existing?.items ?? const <PlanItem>[]) i.copy()];
  late int? _planId = widget.existing?.id;
  Map<String, String> _errors = {};
  String? _formError;
  bool _saving = false;

  @override
  void dispose() {
    _notes.dispose();
    super.dispose();
  }

  Future<void> _editItem([int? index]) async {
    final start = index == null ? PlanItem(plannedDate: _defaultDay(), location: '', activity: '') : _items[index].copy();
    final result = await showModalBottomSheet<PlanItem>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => _ItemSheet(item: start, weekStart: widget.weekStart, options: widget.options),
    );
    if (result == null) return;
    setState(() {
      if (index == null) {
        _items.add(result);
      } else {
        _items[index] = result;
      }
      _items.sort((a, b) => a.plannedDate.compareTo(b.plannedDate));
      _errors = {};
    });
  }

  DateTime _defaultDay() {
    final today = dateOnly(DateTime.now());
    final end = widget.weekStart.add(const Duration(days: 6));
    if (!today.isBefore(widget.weekStart) && !today.isAfter(end)) return today;
    return widget.weekStart;
  }

  Future<void> _removeItem(int index) async {
    final item = _items[index];
    if (item.tripCount > 0) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(t('This day has trips logged against it, so it cannot be removed. Change it instead.'))));
      return;
    }
    setState(() => _items.removeAt(index));
  }

  Future<void> _save() async {
    if (_saving) return;
    if (_items.isEmpty) {
      setState(() => _formError = t('Add at least one planned day.'));
      return;
    }
    final local = <String, String>{};
    for (var i = 0; i < _items.length; i++) {
      validatePlanItem(_items[i], widget.weekStart).forEach((k, v) => local['items.$i.$k'] = v);
    }
    if (local.isNotEmpty) {
      setState(() {
        _errors = local;
        _formError = t('Please fix the items marked in red.');
      });
      return;
    }
    setState(() {
      _saving = true;
      _formError = null;
      _errors = {};
    });
    final api = ServicesScope.of(context).outreach;
    try {
      final plan = await api.savePlan(planId: _planId, weekStart: widget.weekStart, notes: _notes.text.trim(), items: _items);
      if (mounted) Navigator.pop(context, plan);
    } on ApiException catch (e) {
      if (!mounted) return;
      if (e.isConflict && e.data?['plan_id'] != null) {
        // A plan for this week already exists (made on another phone, or a
        // double tap). Load it rather than making a second one.
        final week = await api.getPlan(widget.weekStart).catchError((_) => WeekPlan(weekStart: widget.weekStart, editable: true));
        if (!mounted) return;
        setState(() {
          _formError = '${e.message} ${t('Your changes were not saved; the saved plan is shown below.')}';
          if (week.plan != null) {
            _planId = week.plan!.id;
            _items = [for (final i in week.plan!.items) i.copy()];
            _notes.text = week.plan!.notes;
          }
        });
      } else {
        setState(() {
          _formError = describeError(context, e);
          _errors = Map.of(e.fieldErrors);
        });
      }
    } catch (e) {
      if (mounted) setState(() => _formError = describeError(context, e));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(_planId == null ? t('Make plan') : t('Change plan')), actions: const [SpeakerButton(intro: 'plan_edit')]),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
          children: [
            Text(
              t('Week of {week}', {'week': weekLabel(widget.weekStart)}),
              key: const Key('edit-week'),
              style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 12),
            if (_formError != null) ...[MessageBox(text: _formError!), const SizedBox(height: 12)],
            if (_errors['week_start'] != null) ...[MessageBox(text: _errors['week_start']!), const SizedBox(height: 12)],
            if (_errors['items'] != null) ...[MessageBox(text: _errors['items']!), const SizedBox(height: 12)],
            for (var i = 0; i < _items.length; i++) ...[
              _ItemCard(
                item: _items[i],
                options: widget.options,
                errors: {
                  for (final e in _errors.entries)
                    if (e.key.startsWith('items.$i.')) e.key.substring('items.$i.'.length): e.value,
                },
                onTap: () => _editItem(i),
                onRemove: () => _removeItem(i),
              ),
              const SizedBox(height: 8),
            ],
            OutlinedButton.icon(
              key: const Key('add-item'),
              onPressed: () => _editItem(),
              icon: const Icon(Icons.add),
              label: Text(t('Add a day or visit')),
            ),
            const SizedBox(height: 16),
            TextField(
              controller: _notes,
              minLines: 2,
              maxLines: 5,
              maxLength: 2000,
              decoration: InputDecoration(labelText: t('Notes for the week (optional)'), counterText: ''),
            ),
            const SizedBox(height: 20),
            FilledButton(
              key: const Key('plan-save'),
              onPressed: _saving ? null : _save,
              child: _saving
                  ? const SizedBox(height: 22, width: 22, child: CircularProgressIndicator(strokeWidth: 2.5, color: Colors.white))
                  : Text(t('Save plan')),
            ),
          ],
        ),
      ),
    );
  }
}

class _ItemCard extends StatelessWidget {
  const _ItemCard({required this.item, required this.options, required this.errors, required this.onTap, required this.onRemove});
  final PlanItem item;
  final OutreachOptions options;
  final Map<String, String> errors;
  final VoidCallback onTap;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    return Card(
      shape: errors.isEmpty
          ? null
          : RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(14),
              side: const BorderSide(color: Brand.error, width: 1.5),
            ),
      child: ListTile(
        onTap: onTap,
        title: Text('${shortDay(item.plannedDate)} · ${item.location.isEmpty ? t('No place') : item.location}'),
        subtitle: Text(
          [
            item.activity.isEmpty ? t('No activity chosen') : options.activityLabel(item.activity),
            if (item.subject != null) '${item.subject!.typeLabel}: ${item.subject!.name}',
            if (item.target.isNotEmpty) t('Target: {target}', {'target': item.target}),
            ...errors.values,
          ].join('\n'),
        ),
        trailing: IconButton(tooltip: t('Remove'), icon: const Icon(Icons.delete_outline), onPressed: onRemove),
      ),
    );
  }
}

class _ItemSheet extends StatefulWidget {
  const _ItemSheet({required this.item, required this.weekStart, required this.options});
  final PlanItem item;
  final DateTime weekStart;
  final OutreachOptions options;

  @override
  State<_ItemSheet> createState() => _ItemSheetState();
}

class _ItemSheetState extends State<_ItemSheet> {
  late final PlanItem _item = widget.item;
  late final _location = TextEditingController(text: _item.location);
  late final _target = TextEditingController(text: _item.target);
  late final _notes = TextEditingController(text: _item.notes);
  Map<String, String> _errors = {};

  @override
  void dispose() {
    _location.dispose();
    _target.dispose();
    _notes.dispose();
    super.dispose();
  }

  void _done() {
    _item
      ..location = _location.text.trim()
      ..target = _target.text.trim()
      ..notes = _notes.text.trim();
    final errors = validatePlanItem(_item, widget.weekStart);
    if (errors.isNotEmpty) {
      setState(() => _errors = errors);
      return;
    }
    Navigator.pop(context, _item);
  }

  @override
  Widget build(BuildContext context) {
    final days = List.generate(7, (i) => widget.weekStart.add(Duration(days: i)));
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(t('Planned visit'), style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700)),
            const SectionTitle('DAY'),
            Wrap(
              spacing: 6,
              runSpacing: 4,
              children: [
                for (final d in days)
                  ChoiceChip(
                    label: Text(shortDay(d).split(' ').take(2).join(' ')),
                    selected: dateOnly(_item.plannedDate) == d,
                    onSelected: (_) => setState(() => _item.plannedDate = d),
                  ),
              ],
            ),
            if (_errors['planned_date'] != null) Text(_errors['planned_date']!, style: const TextStyle(color: Brand.error)),
            const SizedBox(height: 14),
            TextField(
              key: const Key('item-location'),
              controller: _location,
              textCapitalization: TextCapitalization.words,
              maxLength: 150,
              decoration: InputDecoration(
                labelText: t('Place'),
                hintText: t('e.g. Nakawa market'),
                errorText: _errors['location'],
                counterText: '',
              ),
            ),
            const SizedBox(height: 10),
            DropdownButtonFormField<String>(
              key: const Key('item-activity'),
              initialValue: _item.activity.isEmpty ? null : _item.activity,
              decoration: InputDecoration(labelText: t('Activity'), errorText: _errors['activity']),
              items: [for (final a in widget.options.activities) DropdownMenuItem(value: a.code, child: Text(a.label))],
              onChanged: (v) => setState(() => _item.activity = v ?? ''),
            ),
            const SizedBox(height: 14),
            OutlinedButton.icon(
              icon: const Icon(Icons.person_search),
              label: Text(
                _item.subject == null ? t('Client or startup (optional)') : '${_item.subject!.typeLabel}: ${_item.subject!.name}',
              ),
              onPressed: () async {
                final s = await pickSubject(context);
                if (s != null) setState(() => _item.subject = s);
              },
            ),
            if (_item.subject != null)
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton(onPressed: () => setState(() => _item.subject = null), child: Text(t('Remove client or startup'))),
              ),
            const SizedBox(height: 10),
            TextField(
              controller: _target,
              maxLength: 255,
              decoration: InputDecoration(labelText: t('Target (optional)'), hintText: t('e.g. 3 new applications'), counterText: ''),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _notes,
              minLines: 1,
              maxLines: 3,
              maxLength: 1000,
              decoration: InputDecoration(labelText: t('Notes (optional)'), counterText: ''),
            ),
            const SizedBox(height: 18),
            FilledButton(key: const Key('item-done'), onPressed: _done, child: Text(t('Done'))),
          ],
        ),
      ),
    );
  }
}
