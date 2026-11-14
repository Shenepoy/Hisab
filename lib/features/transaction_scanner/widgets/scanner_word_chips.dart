import 'package:easy_localization/easy_localization.dart';
import 'package:material_ui/material_ui.dart';

/// Editable chip list for bank names or ignore words.
class ScannerWordChips extends StatefulWidget {
  final Set<String> selected;
  final List<String> suggestions;
  final ValueChanged<Set<String>> onChanged;
  final String addHint;
  final bool allowCustom;

  const ScannerWordChips({
    super.key,
    required this.selected,
    required this.suggestions,
    required this.onChanged,
    required this.addHint,
    this.allowCustom = true,
  });

  @override
  State<ScannerWordChips> createState() => _ScannerWordChipsState();
}

class _ScannerWordChipsState extends State<ScannerWordChips> {
  late final TextEditingController _controller;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _toggle(String word) {
    final next = {...widget.selected};
    if (!next.add(word)) next.remove(word);
    widget.onChanged(next);
  }

  void _addCustom() {
    final word = _controller.text.trim();
    if (word.isEmpty) return;
    widget.onChanged({...widget.selected, word});
    _controller.clear();
  }

  @override
  Widget build(BuildContext context) {
    final labels = <String>{...widget.suggestions, ...widget.selected};
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final word in labels)
              FilterChip(
                label: Text(word),
                selected: widget.selected.contains(word),
                onSelected: (_) => _toggle(word),
              ),
          ],
        ),
        if (widget.allowCustom) ...[
          const SizedBox(height: 12),
          TextField(
            controller: _controller,
            textInputAction: TextInputAction.done,
            onSubmitted: (_) => _addCustom(),
            decoration: InputDecoration(
              hintText: widget.addHint,
              border: const OutlineInputBorder(),
              isDense: true,
              suffixIcon: IconButton(
                tooltip: 'scanner_add'.tr(),
                onPressed: _addCustom,
                icon: const Icon(Icons.add),
              ),
            ),
          ),
        ],
      ],
    );
  }
}
