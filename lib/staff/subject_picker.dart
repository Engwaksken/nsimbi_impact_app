import 'dart:async';

import '../l10n/l10n.dart';
import 'package:flutter/material.dart';

import '../services.dart';
import '../ui/common.dart';
import 'models.dart';

/// Lets the officer pick one of their own clients or startups. The server
/// only returns records in the officer's scope.
Future<Subject?> pickSubject(BuildContext context) =>
    showModalBottomSheet<Subject>(context: context, isScrollControlled: true, useSafeArea: true, builder: (_) => const _SubjectPicker());

class _SubjectPicker extends StatefulWidget {
  const _SubjectPicker();
  @override
  State<_SubjectPicker> createState() => _SubjectPickerState();
}

class _SubjectPickerState extends State<_SubjectPicker> {
  final _q = TextEditingController();
  Timer? _debounce;
  List<Subject> _results = [];
  bool _loading = true;
  String? _error;
  int _request = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _search());
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _q.dispose();
    super.dispose();
  }

  Future<void> _search() async {
    final id = ++_request;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final r = await ServicesScope.of(context).outreach.searchSubjects(_q.text.trim());
      if (!mounted || id != _request) return;
      setState(() => _results = r);
    } catch (e) {
      if (!mounted || id != _request) return;
      setState(() => _error = describeError(context, e));
    } finally {
      if (mounted && id == _request) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
      child: SizedBox(
        height: MediaQuery.of(context).size.height * .75,
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
              child: TextField(
                controller: _q,
                autofocus: true,
                decoration: InputDecoration(labelText: t('Search your clients and startups'), prefixIcon: Icon(Icons.search)),
                onChanged: (_) {
                  _debounce?.cancel();
                  _debounce = Timer(const Duration(milliseconds: 350), _search);
                },
              ),
            ),
            if (_error != null)
              Padding(
                padding: const EdgeInsets.all(16),
                child: MessageBox(text: _error!),
              ),
            if (_loading) const LinearProgressIndicator(),
            Expanded(
              child: _results.isEmpty && !_loading && _error == null
                  ? Center(child: Text(t('No matching clients or startups.')))
                  : ListView.builder(
                      itemCount: _results.length,
                      itemBuilder: (_, i) {
                        final s = _results[i];
                        return ListTile(
                          leading: Icon(s.type == 'startup' ? Icons.rocket_launch_outlined : Icons.person_outline),
                          title: Text(s.name),
                          subtitle: Text([s.typeLabel, s.detail, s.district].where((x) => x.isNotEmpty).join(' · ')),
                          onTap: () => Navigator.pop(context, s),
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }
}
