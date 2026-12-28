import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../audio/speaker_button.dart';
import '../api/api_client.dart';
import '../l10n/l10n.dart';
import '../services.dart';
import '../staff/models.dart' show ugx, parseDate, parseDateTime, shortDate, formatDate;
import '../theme.dart';
import '../ui/common.dart';
import 'models.dart';
import 'speech.dart';

/// Simple business books: type what was sold, bought or spent in plain words;
/// the server reads it into lines the client checks before saving.
class BooksTab extends StatefulWidget {
  const BooksTab({super.key, this.speakRequests});

  /// Each change starts listening, as if Speak were tapped (home's "Speak to record").
  final Listenable? speakRequests;

  @override
  State<BooksTab> createState() => _BooksTabState();
}

class _BooksTabState extends State<BooksTab> {
  final _input = TextEditingController();
  String _period = 'today';
  BookSummary? _summary;
  final List<BookEntry> _entries = [];
  bool _hasMore = false;
  bool _loading = true;
  bool _reading = false;
  bool _listening = false;
  bool _canSpeak = false;
  // Starts as the app's language.
  BookLanguage _language = BookLanguage.all.firstWhere((l) => l.code == currentLanguage.name);
  String? _error;
  String? _inputError;

  @override
  void initState() {
    super.initState();
    widget.speakRequests?.addListener(_speakRequested);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _load();
      _checkSpeech();
    });
  }

  bool _speakPending = false;

  void _speakRequested() {
    if (_listening) return;
    if (_canSpeak) {
      _speak();
    } else {
      _speakPending = true; // started once the speech check has answered
    }
  }

  Future<void> _checkSpeech() async {
    final ok = await ServicesScope.of(context).speech.available();
    if (!mounted) return;
    setState(() => _canSpeak = ok);
    if (_speakPending) {
      _speakPending = false;
      if (ok) _speak();
    }
  }

  /// Opens the phone's speech screen and adds what was heard to the box,
  /// where the client can check it before it is read into lines.
  Future<void> _speak() async {
    // Otherwise the microphone hears the voice guide.
    await ServicesScope.of(context).voice.hush();
    if (!mounted) return;
    setState(() {
      _listening = true;
      _inputError = null;
    });
    try {
      final heard = await ServicesScope.of(
        context,
      ).speech.listen(locale: _language.speechLocale, prompt: t('Say what you sold, bought or spent'));
      if (!mounted) return;
      if (heard == null) {
        setState(
          () => _inputError = _language.code == 'en'
              ? t('Nothing was heard. Try again, or type it.')
              : t('Nothing was heard. {language} speech may not be available on this phone: try English, or type it.', {
                  'language': _language.label,
                }),
        );
        return;
      }
      final current = _input.text.trim();
      _input.text = current.isEmpty ? heard : '$current, $heard';
      _input.selection = TextSelection.collapsed(offset: _input.text.length);
    } on SpeechUnavailable {
      if (mounted) setState(() => _canSpeak = false);
    } catch (_) {
      if (mounted) setState(() => _inputError = t('Speech could not be started. Please type it.'));
    } finally {
      if (mounted) setState(() => _listening = false);
    }
  }

  @override
  void dispose() {
    widget.speakRequests?.removeListener(_speakRequested);
    _input.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final api = ServicesScope.of(context).client;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final summary = await api.bookSummary(_period);
      final page = await api.bookEntries();
      if (!mounted) return;
      setState(() {
        _summary = summary;
        _entries
          ..clear()
          ..addAll(page.entries);
        _hasMore = page.hasMore;
      });
    } catch (e) {
      if (mounted) setState(() => _error = describeError(context, e));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _more() async {
    try {
      final page = await ServicesScope.of(context).client.bookEntries(offset: _entries.length);
      if (!mounted) return;
      setState(() {
        _entries.addAll(page.entries);
        _hasMore = page.hasMore;
      });
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(describeError(context, e))));
    }
  }

  Future<void> _setPeriod(String p) async {
    setState(() => _period = p);
    try {
      final s = await ServicesScope.of(context).client.bookSummary(p);
      if (mounted && _period == p) setState(() => _summary = s);
    } catch (e) {
      if (mounted) setState(() => _error = describeError(context, e));
    }
  }

  Future<void> _read() async {
    final text = _input.text.trim();
    if (text.isEmpty) {
      setState(() => _inputError = t('Write what you sold, bought or spent.'));
      return;
    }
    setState(() {
      _reading = true;
      _inputError = null;
    });
    final api = ServicesScope.of(context).client;
    try {
      final parsed = await api.parseBookInput(text, language: _language.code);
      if (!mounted) return;
      if (parsed.drafts.isEmpty) {
        setState(() => _inputError = t('Nothing to record was found. Try e.g. "sold 3 bags of sugar for 15000".'));
        await api.rejectBookInput(parsed.bookInputId).catchError((_) {});
        return;
      }
      final saved = await Navigator.of(context).push<bool>(
        MaterialPageRoute(
          builder: (_) => BookReviewScreen(bookInputId: parsed.bookInputId, drafts: parsed.drafts, rawText: text),
        ),
      );
      if (saved == true) {
        _input.clear();
        await _load();
      }
    } catch (e) {
      if (mounted) setState(() => _inputError = describeError(context, e));
    } finally {
      if (mounted) setState(() => _reading = false);
    }
  }

  Future<void> _delete(BookEntry e) async {
    final sure = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(t('Delete this entry?')),
        content: Text('${BookType.label(e.type)}: ${e.itemName}, ${ugx(e.amount)}'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(t('Keep'))),
          FilledButton(key: const Key('entry-delete-confirm'), onPressed: () => Navigator.pop(ctx, true), child: Text(t('Delete'))),
        ],
      ),
    );
    if (sure != true || !mounted) return;
    try {
      await ServicesScope.of(context).client.deleteBookEntry(e.id!);
      await _load();
    } catch (err) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(describeError(context, err))));
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = _summary;
    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        key: const Key('books-list'),
        padding: const EdgeInsets.all(20),
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 4,
            children: [
              for (final l in BookLanguage.all)
                ChoiceChip(
                  key: Key('books-lang-${l.code}'),
                  label: Text(l.label),
                  selected: _language == l,
                  onSelected: _reading || _listening ? null : (_) => setState(() => _language = l),
                ),
            ],
          ),
          const SizedBox(height: 8),
          TextField(
            key: const Key('books-input'),
            controller: _input,
            enabled: !_reading && !_listening,
            minLines: 2,
            maxLines: 4,
            textCapitalization: TextCapitalization.sentences,
            decoration: InputDecoration(
              labelText: t('What did you sell, buy or spend?'),
              hintText: t('e.g. Sold 3 bags of sugar for 15000, paid rent 50000'),
              errorText: _inputError,
              errorMaxLines: 3,
              suffixIcon: _canSpeak
                  ? IconButton(
                      key: const Key('books-speak'),
                      tooltip: t('Speak'),
                      onPressed: _reading || _listening ? null : _speak,
                      icon: _listening
                          ? const SizedBox(height: 20, width: 20, child: CircularProgressIndicator(strokeWidth: 2))
                          : const Icon(Icons.mic, color: Brand.blue),
                    )
                  : null,
            ),
          ),
          const SizedBox(height: 8),
          FilledButton.icon(
            key: const Key('books-read'),
            onPressed: _reading ? null : _read,
            icon: _reading
                ? const SizedBox(height: 18, width: 18, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                : const Icon(Icons.edit_note),
            label: Text(_reading ? 'Reading…' : t('Add to my books')),
          ),
          const SizedBox(height: 16),
          SegmentedButton<String>(
            segments: [
              ButtonSegment(value: 'today', label: Text(t('Today'))),
              ButtonSegment(value: 'week', label: Text(t('This week'))),
              ButtonSegment(value: 'month', label: Text(t('This month'))),
            ],
            selected: {_period},
            onSelectionChanged: (v) => _setPeriod(v.first),
          ),
          const SizedBox(height: 12),
          if (_error != null)
            MessageBox(
              text: _error!,
              action: TextButton(onPressed: _load, child: Text(t('Retry'))),
            ),
          if (s != null)
            Card(
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Row(
                  children: [
                    _figure(t('Money in'), s.moneyIn, Brand.greenDark),
                    _figure(t('Money out'), s.moneyOut, Brand.error),
                    _figure(t('Profit'), s.net, s.net >= 0 ? Brand.blue : Brand.error, key: const Key('books-net')),
                  ],
                ),
              ),
            ),
          Align(
            alignment: Alignment.centerRight,
            child: TextButton.icon(
              key: const Key('books-report'),
              onPressed: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const BookReportScreen())),
              icon: const Icon(Icons.bar_chart),
              label: Text(t('Reports')),
            ),
          ),
          const SectionTitle('RECENT ENTRIES'),
          if (_loading && _entries.isEmpty) const Loading(),
          if (!_loading && _entries.isEmpty && _error == null) Text(t('Nothing recorded yet.')),
          for (final e in _entries)
            Card(
              margin: const EdgeInsets.only(bottom: 10),
              child: ListTile(
                leading: Icon(
                  BookType.moneyIn(e.type) ? Icons.arrow_downward : Icons.arrow_upward,
                  color: BookType.moneyIn(e.type) ? Brand.greenDark : Brand.error,
                ),
                title: Text(e.itemName),
                subtitle: Text(
                  [
                    BookType.label(e.type),
                    if (e.quantityLabel.isNotEmpty) e.quantityLabel,
                    if (parseDate(e.entryDate) != null) shortDate(parseDate(e.entryDate)!),
                  ].join(' · '),
                ),
                trailing: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(ugx(e.amount), style: const TextStyle(fontWeight: FontWeight.w700)),
                    if (e.id != null)
                      RowMenu(
                        key: Key('entry-menu-${e.id}'),
                        actions: [
                          RowAction(id: 'delete', label: t('Delete'), icon: Icons.delete_outline, danger: true, onTap: () => _delete(e)),
                        ],
                      ),
                  ],
                ),
              ),
            ),
          if (_hasMore) TextButton(onPressed: _more, child: Text(t('Show more'))),
        ],
      ),
    );
  }

  Widget _figure(String label, int value, Color color, {Key? key}) => Expanded(
    child: Column(
      children: [
        Text(label, style: const TextStyle(color: Brand.muted, fontSize: 13)),
        const SizedBox(height: 2),
        FittedBox(
          child: Text(
            ugx(value),
            key: key,
            style: TextStyle(fontWeight: FontWeight.w800, color: color),
          ),
        ),
      ],
    ),
  );
}

/// Check and fix the lines read from the client's words, then save them all
/// or discard them. Pops true when saved.
class BookReviewScreen extends StatefulWidget {
  const BookReviewScreen({super.key, required this.bookInputId, required this.drafts, required this.rawText});
  final int bookInputId;
  final List<BookEntry> drafts;
  final String rawText;

  @override
  State<BookReviewScreen> createState() => _BookReviewScreenState();
}

class _DraftFields {
  _DraftFields(this.entry)
    : item = TextEditingController(text: entry.itemName),
      amount = TextEditingController(text: entry.amount > 0 ? '${entry.amount}' : ''),
      quantity = TextEditingController(text: entry.quantity == null ? '' : _num(entry.quantity!)),
      unit = TextEditingController(text: entry.unit ?? '');

  static String _num(double q) => q == q.roundToDouble() ? q.toStringAsFixed(0) : q.toString();

  final BookEntry entry;
  final TextEditingController item;
  final TextEditingController amount;
  final TextEditingController quantity;
  final TextEditingController unit;
  Map<String, String> errors = {};

  void dispose() {
    item.dispose();
    amount.dispose();
    quantity.dispose();
    unit.dispose();
  }
}

class _BookReviewScreenState extends State<BookReviewScreen> {
  late final List<_DraftFields> _rows = [for (final d in widget.drafts) _DraftFields(d)];
  bool _saving = false;
  String? _error;

  @override
  void dispose() {
    for (final r in _rows) {
      r.dispose();
    }
    super.dispose();
  }

  Future<void> _pickDate(_DraftFields r) async {
    final current = parseDateTime(r.entry.entryDate) ?? DateTime.now();
    final now = DateTime.now();
    final d = await showDatePicker(
      context: context,
      initialDate: current.isAfter(now) ? now : current,
      firstDate: DateTime(now.year - 2),
      lastDate: now,
    );
    if (d == null) return;
    final time = r.entry.entryDate.length >= 19 ? r.entry.entryDate.substring(10) : ' 12:00:00';
    setState(() => r.entry.entryDate = '${formatDate(d)}$time');
  }

  Future<void> _save() async {
    var ok = true;
    for (final r in _rows) {
      r.errors = validateBookEntry(type: r.entry.type, itemName: r.item.text, amountText: r.amount.text, quantityText: r.quantity.text);
      ok = ok && r.errors.isEmpty;
    }
    setState(() => _error = ok ? null : t('Please check the highlighted lines.'));
    if (!ok) return;

    for (final r in _rows) {
      r.entry
        ..itemName = r.item.text.trim()
        ..amount = parseShillings(r.amount.text, maxDigits: 10)!
        ..quantity = r.quantity.text.trim().isEmpty ? null : double.parse(r.quantity.text.trim())
        ..unit = r.unit.text.trim().isEmpty ? null : r.unit.text.trim();
    }
    setState(() => _saving = true);
    try {
      await ServicesScope.of(context).client.confirmBookEntries(widget.bookInputId, [for (final r in _rows) r.entry]);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            _rows.length == 1 ? t('Entry saved to your books.') : t('{count} entries saved to your books.', {'count': _rows.length}),
          ),
        ),
      );
      Navigator.of(context).pop(true);
    } on NetworkException catch (e) {
      if (mounted) setState(() => _error = '${e.message} ${t('Your entries are not saved yet. Try again.')}');
    } catch (e) {
      if (mounted) setState(() => _error = describeError(context, e));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _discard() async {
    setState(() => _saving = true);
    try {
      await ServicesScope.of(context).client.rejectBookInput(widget.bookInputId);
    } catch (_) {
      // Unconfirmed drafts never count in the books, so leaving is safe.
    }
    if (mounted) Navigator.of(context).pop(false);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(t('Check before saving')), actions: const [SpeakerButton(intro: 'books_check')]),
      body: ListView(
        key: const Key('review-list'),
        padding: const EdgeInsets.all(16),
        children: [
          Text(
            '“${widget.rawText}”',
            style: const TextStyle(color: Brand.muted, fontStyle: FontStyle.italic),
          ),
          const SizedBox(height: 12),
          if (_error != null) ...[MessageBox(text: _error!), const SizedBox(height: 12)],
          for (var i = 0; i < _rows.length; i++) ...[_draftCard(i, _rows[i]), const SizedBox(height: 14)],
          FilledButton(
            key: const Key('review-save'),
            onPressed: _saving ? null : _save,
            child: _saving
                ? const SizedBox(height: 22, width: 22, child: CircularProgressIndicator(strokeWidth: 2.5, color: Colors.white))
                : Text(_rows.length == 1 ? t('Save') : t('Save all {count}', {'count': _rows.length})),
          ),
          const SizedBox(height: 8),
          OutlinedButton(key: const Key('review-discard'), onPressed: _saving ? null : _discard, child: Text(t('Discard'))),
        ],
      ),
    );
  }

  Widget _draftCard(int i, _DraftFields r) {
    final date = parseDate(r.entry.entryDate);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Wrap(
              spacing: 8,
              runSpacing: 4,
              children: [
                for (final t in BookType.all)
                  ChoiceChip(
                    key: Key('draft-$i-type-$t'),
                    label: Text(BookType.label(t)),
                    selected: r.entry.type == t,
                    onSelected: _saving ? null : (_) => setState(() => r.entry.type = t),
                  ),
              ],
            ),
            if (r.errors['type'] != null) Text(r.errors['type']!, style: const TextStyle(color: Brand.error, fontSize: 13)),
            const SizedBox(height: 12),
            TextField(
              key: Key('draft-$i-item'),
              controller: r.item,
              enabled: !_saving,
              decoration: InputDecoration(labelText: t('What'), errorText: r.errors['item_name']),
            ),
            const SizedBox(height: 12),
            TextField(
              key: Key('draft-$i-amount'),
              controller: r.amount,
              enabled: !_saving,
              keyboardType: TextInputType.number,
              inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9,]'))],
              decoration: InputDecoration(labelText: t('Amount'), prefixText: 'UGX ', errorText: r.errors['amount']),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    key: Key('draft-$i-quantity'),
                    controller: r.quantity,
                    enabled: !_saving,
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    decoration: InputDecoration(labelText: t('Quantity (optional)'), errorText: r.errors['quantity']),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: TextField(
                    controller: r.unit,
                    enabled: !_saving,
                    decoration: InputDecoration(labelText: t('Unit, e.g. bags')),
                  ),
                ),
              ],
            ),
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                onPressed: _saving ? null : () => _pickDate(r),
                icon: const Icon(Icons.event),
                label: Text(date == null ? t('Choose date') : shortDate(date)),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Totals for a week or month, with the biggest items.
class BookReportScreen extends StatefulWidget {
  const BookReportScreen({super.key});

  @override
  State<BookReportScreen> createState() => _BookReportScreenState();
}

class _BookReportScreenState extends State<BookReportScreen> {
  String _period = 'month';
  int _offset = 0;
  BookReport? _report;
  String? _error;
  bool _loading = true;

  static const _maxOffset = 24; // the server's limit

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
      final r = await ServicesScope.of(context).client.bookReport(_period, _offset);
      if (mounted) setState(() => _report = r);
    } catch (e) {
      if (mounted) setState(() => _error = describeError(context, e));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  String _rangeLabel(BookReport r) {
    final a = parseDate(r.startDate);
    final b = parseDate(r.endDate);
    if (a == null || b == null) return '';
    if (_period == 'month') return '${monthName(a.month)} ${a.year}';
    return '${shortDate(a)} – ${shortDate(b)}';
  }

  @override
  Widget build(BuildContext context) {
    final r = _report;
    return Scaffold(
      appBar: AppBar(title: Text(t('Reports')), actions: const [SpeakerButton(intro: 'reports')]),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          SegmentedButton<String>(
            segments: [
              ButtonSegment(value: 'week', label: Text(t('Week'))),
              ButtonSegment(value: 'month', label: Text(t('Month'))),
            ],
            selected: {_period},
            onSelectionChanged: (v) {
              setState(() {
                _period = v.first;
                _offset = 0;
              });
              _load();
            },
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              IconButton(
                tooltip: t('Earlier'),
                onPressed: _loading || _offset >= _maxOffset
                    ? null
                    : () {
                        setState(() => _offset++);
                        _load();
                      },
                icon: const Icon(Icons.chevron_left),
              ),
              Expanded(
                child: Text(
                  r == null ? '' : _rangeLabel(r),
                  key: const Key('report-range'),
                  textAlign: TextAlign.center,
                  style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16),
                ),
              ),
              IconButton(
                tooltip: t('Later'),
                onPressed: _loading || _offset == 0
                    ? null
                    : () {
                        setState(() => _offset--);
                        _load();
                      },
                icon: const Icon(Icons.chevron_right),
              ),
            ],
          ),
          if (_error != null)
            MessageBox(
              text: _error!,
              action: TextButton(onPressed: _load, child: Text(t('Retry'))),
            ),
          if (_loading && r == null) const Loading(),
          if (r != null) ...[
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  children: [
                    _line(t('Sales (money in)'), r.sales, Brand.greenDark),
                    _line(t('Stock bought'), r.purchases, Brand.error),
                    _line(t('Expenses'), r.expenses, Brand.error),
                    const Divider(),
                    _line(t('Profit'), r.net, r.net >= 0 ? Brand.blue : Brand.error, strong: true),
                  ],
                ),
              ),
            ),
            const SectionTitle('BIGGEST ITEMS'),
            if (r.topItems.isEmpty) Text(t('Nothing recorded in this period.')),
            for (final item in r.topItems)
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(asString(item['item_name'])),
                subtitle: Text(
                  asInt(item['entry_count']) == 1 ? t('1 entry') : t('{count} entries', {'count': asInt(item['entry_count'])}),
                ),
                trailing: Text(ugx(asDouble(item['total_amount']).round()), style: const TextStyle(fontWeight: FontWeight.w700)),
              ),
          ],
        ],
      ),
    );
  }

  Widget _line(String label, int value, Color color, {bool strong = false}) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 4),
    child: Row(
      children: [
        Expanded(
          child: Text(label, style: TextStyle(fontWeight: strong ? FontWeight.w700 : FontWeight.w400)),
        ),
        Text(
          ugx(value),
          style: TextStyle(color: color, fontWeight: strong ? FontWeight.w800 : FontWeight.w600, fontSize: strong ? 17 : 15),
        ),
      ],
    ),
  );
}

String monthName(int m) =>
    ['January', 'February', 'March', 'April', 'May', 'June', 'July', 'August', 'September', 'October', 'November', 'December'][m - 1];
