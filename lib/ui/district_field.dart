import 'package:flutter/material.dart';

import '../l10n/l10n.dart';

/// Uganda's districts (the server's list). Tapping the field lists them all,
/// A to Z; typing narrows the list; the list button opens a full-screen list
/// with a search box. The server refuses a district that is not on the list.
class DistrictField extends StatefulWidget {
  const DistrictField({
    super.key,
    required this.controller,
    required this.districts,
    this.fieldKey,
    this.errorText,
    this.enabled = true,
    this.onChanged,
    this.label,
  });

  final TextEditingController controller;
  final List<String> districts;
  final Key? fieldKey;
  final String? errorText;
  final bool enabled;
  final VoidCallback? onChanged;
  final String? label;

  @override
  State<DistrictField> createState() => _DistrictFieldState();
}

/// [districts] that match [query]: those starting with it first, then those
/// containing it, each A to Z; all of them when the query is empty.
List<String> matchDistricts(List<String> districts, String query) {
  final sorted = [...districts]..sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase()));
  final q = query.trim().toLowerCase();
  if (q.isEmpty) return sorted;
  return [
    ...sorted.where((d) => d.toLowerCase().startsWith(q)),
    ...sorted.where((d) => !d.toLowerCase().startsWith(q) && d.toLowerCase().contains(q)),
  ];
}

class _DistrictFieldState extends State<DistrictField> {
  final _focus = FocusNode();

  @override
  void dispose() {
    _focus.dispose();
    super.dispose();
  }

  Future<void> _openList() async {
    _focus.unfocus();
    final picked = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      builder: (_) => _DistrictSheet(districts: widget.districts, selected: widget.controller.text.trim()),
    );
    if (picked == null || !mounted) return;
    widget.controller.value = TextEditingValue(text: picked, selection: TextSelection.collapsed(offset: picked.length));
    widget.onChanged?.call();
  }

  @override
  Widget build(BuildContext context) {
    return RawAutocomplete<String>(
      textEditingController: widget.controller,
      focusNode: _focus,
      optionsBuilder: (value) {
        final matches = matchDistricts(widget.districts, value.text);
        // A district already chosen in full needs no list under it.
        if (matches.length == 1 && matches.first.toLowerCase() == value.text.trim().toLowerCase()) return const [];
        return matches;
      },
      onSelected: (_) => widget.onChanged?.call(),
      fieldViewBuilder: (context, controller, focus, onSubmit) => TextField(
        key: widget.fieldKey,
        controller: controller,
        focusNode: focus,
        enabled: widget.enabled,
        textCapitalization: TextCapitalization.words,
        decoration: InputDecoration(
          labelText: widget.label ?? t('District'),
          hintText: t('Type or choose your district'),
          hintMaxLines: 2,
          errorText: widget.errorText,
          prefixIcon: const Icon(Icons.location_city_outlined),
          suffixIcon: IconButton(
            key: const Key('district-list'),
            tooltip: t('All districts'),
            icon: const Icon(Icons.list_alt),
            onPressed: widget.enabled ? _openList : null,
          ),
        ),
        onChanged: (_) => widget.onChanged?.call(),
        onSubmitted: (_) => onSubmit(),
      ),
      optionsViewBuilder: (context, onSelected, options) => Align(
        alignment: Alignment.topLeft,
        child: Material(
          elevation: 4,
          borderRadius: BorderRadius.circular(8),
          clipBehavior: Clip.antiAlias,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxHeight: 280),
            child: ListView.builder(
              padding: EdgeInsets.zero,
              shrinkWrap: true,
              itemCount: options.length,
              itemBuilder: (context, i) {
                final d = options.elementAt(i);
                return ListTile(key: Key('district-option-$d'), dense: true, title: Text(d), onTap: () => onSelected(d));
              },
            ),
          ),
        ),
      ),
    );
  }
}

/// Full-screen list of every district, with a search box.
class _DistrictSheet extends StatefulWidget {
  const _DistrictSheet({required this.districts, required this.selected});
  final List<String> districts;
  final String selected;

  @override
  State<_DistrictSheet> createState() => _DistrictSheetState();
}

class _DistrictSheetState extends State<_DistrictSheet> {
  String _query = '';

  @override
  Widget build(BuildContext context) {
    final shown = matchDistricts(widget.districts, _query);
    return SizedBox(
      height: MediaQuery.sizeOf(context).height * 0.85,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 4),
            child: Text(t('Choose your district'), style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 8),
            child: TextField(
              key: const Key('district-search'),
              textCapitalization: TextCapitalization.words,
              decoration: InputDecoration(hintText: t('Search districts'), prefixIcon: const Icon(Icons.search)),
              onChanged: (v) => setState(() => _query = v),
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: Text(
              t('{count} districts', {'count': '${shown.length}'}),
              style: TextStyle(color: Theme.of(context).hintColor, fontSize: 12),
            ),
          ),
          Expanded(
            child: shown.isEmpty
                ? Center(child: Text(t('No district matches.')))
                : ListView.builder(
                    key: const Key('district-sheet-list'),
                    itemCount: shown.length,
                    itemBuilder: (context, i) {
                      final d = shown[i];
                      final selected = d.toLowerCase() == widget.selected.toLowerCase();
                      return ListTile(
                        key: Key('district-pick-$d'),
                        title: Text(d, style: TextStyle(fontWeight: selected ? FontWeight.w700 : null)),
                        trailing: selected ? const Icon(Icons.check) : null,
                        onTap: () => Navigator.of(context).pop(d),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}
