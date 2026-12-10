import 'package:flutter/material.dart';

import '../l10n/l10n.dart';

/// A text field that suggests Uganda's districts (the server's list) as you
/// type. The server refuses a district that is not on the list.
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

class _DistrictFieldState extends State<DistrictField> {
  final _focus = FocusNode();

  @override
  void dispose() {
    _focus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return RawAutocomplete<String>(
      textEditingController: widget.controller,
      focusNode: _focus,
      optionsBuilder: (value) {
        final q = value.text.trim().toLowerCase();
        if (q.isEmpty) return const [];
        final starts = widget.districts.where((d) => d.toLowerCase().startsWith(q));
        final contains = widget.districts.where((d) => !d.toLowerCase().startsWith(q) && d.toLowerCase().contains(q));
        return [...starts, ...contains].take(8);
      },
      onSelected: (_) => widget.onChanged?.call(),
      fieldViewBuilder: (context, controller, focus, onSubmit) => TextField(
        key: widget.fieldKey,
        controller: controller,
        focusNode: focus,
        enabled: widget.enabled,
        textCapitalization: TextCapitalization.words,
        decoration: InputDecoration(labelText: widget.label ?? t('District'), errorText: widget.errorText),
        onChanged: (_) => widget.onChanged?.call(),
        onSubmitted: (_) => onSubmit(),
      ),
      optionsViewBuilder: (context, onSelected, options) => Align(
        alignment: Alignment.topLeft,
        child: Material(
          elevation: 4,
          borderRadius: BorderRadius.circular(8),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxHeight: 280, maxWidth: 320),
            child: ListView(
              padding: EdgeInsets.zero,
              shrinkWrap: true,
              children: [
                for (final d in options)
                  ListTile(key: Key('district-option-$d'), dense: true, title: Text(d), onTap: () => onSelected(d)),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
