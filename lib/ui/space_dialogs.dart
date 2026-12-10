import 'package:flutter/material.dart';

import '../../util/editor_colors.dart';
import '../data/space_icons.dart';
import '../l10n/l10n.dart';

const List<String> _kSpaceColorSwatches = [
  '#A0432B', // Cartoria default
  '#2E7D32', // green
  '#1565C0', // blue
  '#6A1B9A', // purple
  '#AD1457', // pink
  '#B26A00', // amber
  '#00695C', // teal
  '#5D4037', // brown
  '#455A64', // slate
  '#C2185B', // magenta
  '#D32F2F', // red
  '#283593', // indigo
];

/// Single dialog used for both creating a new space and editing an
/// existing one. The caller supplies [initialName], [initialIcon], the
/// title, and the confirm button label — everything else is shared.
///
/// The dialog is wide enough to show ~11 icon chips per row at normal
/// desktop widths and clamps to 90% of screen width on smaller devices.
Future<({String name, String icon, String? colorHex})?> showSpaceEditDialog(
  BuildContext context, {
  required String initialName,
  required String initialIcon,
  String? initialColorHex,
  String? title,
  String? confirmLabel,
}) {
  final l = context.l10n;
  final screenWidth = MediaQuery.sizeOf(context).width;
  final maxAllowed = screenWidth * 0.9;
  final dialogWidth = 560.0 < maxAllowed ? 560.0 : maxAllowed;

  return showDialog<({String name, String icon, String? colorHex})>(
    context: context,
    builder: (_) => _SpaceDialog(
      initialName: initialName,
      initialIcon: initialIcon,
      initialColorHex: initialColorHex,
      title: title ?? l.spaceDialogNewTitle,
      confirmLabel: confirmLabel ?? l.commonCreate,
      width: dialogWidth,
    ),
  );
}

class _SpaceDialog extends StatefulWidget {
  final String initialName;
  final String initialIcon;
  final String? initialColorHex;
  final String title;
  final String confirmLabel;
  final double width;

  const _SpaceDialog({
    required this.initialName,
    required this.initialIcon,
    this.initialColorHex,
    required this.title,
    required this.confirmLabel,
    required this.width,
  });

  @override
  State<_SpaceDialog> createState() => _SpaceDialogState();
}

class _SpaceDialogState extends State<_SpaceDialog> {
  late final TextEditingController _nameCtrl;
  late String _icon;
  late String? _colorHex;

  @override
  void initState() {
    super.initState();
    _nameCtrl = TextEditingController(text: widget.initialName);
    _icon = widget.initialIcon;
    _colorHex = widget.initialColorHex;
  }

  @override
  void dispose() {
    // Called by the framework when the dialog route is fully torn down
    // — after the exit animation, not after `Navigator.pop`. Fixes the
    // "TextEditingController used after being disposed" crash that
    // occurred when ESC dismissed the dialog (Cancel happened to
    // complete the animation early enough that the crash didn't fire).
    _nameCtrl.dispose();
    super.dispose();
  }

  void _submit() {
    final name = _nameCtrl.text.trim();
    if (name.isEmpty) return;
    Navigator.pop(context, (name: name, icon: _icon, colorHex: _colorHex));
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final l = context.l10n;
    return AlertDialog(
      scrollable: true,
      title: Text(widget.title),
      content: SizedBox(
        width: widget.width,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            TextField(
              controller: _nameCtrl,
              autofocus: true,
              decoration: InputDecoration(labelText: l.spaceDialogNameLabel),
              onSubmitted: (_) => _submit(),
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: kSpaceIcons.map((i) {
                final selected = _icon == i;
                return ChoiceChip(
                  label: Text(i, style: const TextStyle(fontSize: 20)),
                  selected: selected,
                  showCheckmark: false,
                  avatar: selected
                      ? Icon(
                          Icons.check,
                          size: 18,
                          color: theme.colorScheme.onSecondaryContainer,
                        )
                      : const SizedBox(width: 18, height: 18),
                  onSelected: (_) => setState(() => _icon = i),
                );
              }).toList(),
            ),
            const SizedBox(height: 12),
            Text('Accent colour', style: theme.textTheme.labelLarge),
            const SizedBox(height: 6),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                ChoiceChip(
                  label: Text(l.spaceColorDefault),
                  selected: _colorHex == null,
                  onSelected: (_) => setState(() => _colorHex = null),
                ),
                ..._kSpaceColorSwatches.map((c) {
                  final selected = _colorHex == c;
                  return InkWell(
                    onTap: () => setState(() => _colorHex = c),
                    borderRadius: BorderRadius.circular(20),
                    child: Container(
                      width: 28,
                      height: 28,
                      decoration: BoxDecoration(
                        color: parseColor(c),
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: selected
                              ? theme.colorScheme.onSurface
                              : theme.colorScheme.outlineVariant,
                          width: selected ? 2 : 1,
                        ),
                      ),
                    ),
                  );
                }),
              ],
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(l.commonCancel),
        ),
        FilledButton(
          onPressed: _submit,
          child: Text(widget.confirmLabel),
        ),
      ],
    );
  }
}