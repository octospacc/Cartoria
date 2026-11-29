import 'package:flutter/material.dart';
import 'package:flutter_quill/flutter_quill.dart' as quill;

import '../../l10n/l10n.dart';

class RichTextEditor extends StatefulWidget {
  final quill.QuillController controller;
  final String? hintText;
  final bool expands;
  final bool showToolbar;
  final double minHeight;
  final double? maxHeight;
  final FocusNode? focusNode;

  const RichTextEditor({
    super.key,
    required this.controller,
    this.hintText,
    this.expands = false,
    this.showToolbar = true,
    this.minHeight = 120,
    this.maxHeight,
    this.focusNode,
  });

  @override
  State<RichTextEditor> createState() => _RichTextEditorState();
}

class _RichTextEditorState extends State<RichTextEditor> {
  late final FocusNode _focusNode = widget.focusNode ?? FocusNode();
  final ScrollController _scrollController = ScrollController();

  @override
  void dispose() {
    if (widget.focusNode == null) _focusNode.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final children = <Widget>[];
    if (widget.showToolbar) {
      children.add(_buildToolbar(context));
      children.add(const SizedBox(height: 6));
    }
    children.add(
      widget.expands
          ? Expanded(child: _buildEditor())
          : ConstrainedBox(
              constraints: BoxConstraints(
                minHeight: widget.minHeight,
                maxHeight: widget.maxHeight ?? double.infinity,
              ),
              child: _buildEditor(),
            ),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: widget.expands ? MainAxisSize.max : MainAxisSize.min,
      children: children,
    );
  }

  Widget _buildEditor() {
    return quill.QuillEditor.basic(
      controller: widget.controller,
      focusNode: _focusNode,
      scrollController: _scrollController,
      config: quill.QuillEditorConfig(
        placeholder: widget.hintText,
        expands: widget.expands,
        scrollable: true,
        padding: EdgeInsets.zero,
        autoFocus: false,
      ),
    );
  }

  Widget _buildToolbar(BuildContext context) {
    final theme = Theme.of(context);
    final l = context.l10n;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerHighest
            .withValues(alpha: 0.5),
        borderRadius: BorderRadius.circular(6),
      ),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            // --- Inline formatting ---
            _FormatButton(
              icon: Icons.format_bold,
              tooltip: l.richEditorBold,
              controller: widget.controller,
              attribute: quill.Attribute.bold,
            ),
            _FormatButton(
              icon: Icons.format_italic,
              tooltip: l.richEditorItalic,
              controller: widget.controller,
              attribute: quill.Attribute.italic,
            ),
            _FormatButton(
              icon: Icons.format_underline,
              tooltip: l.richEditorUnderline,
              controller: widget.controller,
              attribute: quill.Attribute.underline,
            ),
            _FormatButton(
              icon: Icons.format_strikethrough,
              tooltip: l.richEditorStrikethrough,
              controller: widget.controller,
              attribute: quill.Attribute.strikeThrough,
            ),
            _FormatButton(
              icon: Icons.code,
              tooltip: l.richEditorInlineCode,
              controller: widget.controller,
              attribute: quill.Attribute.inlineCode,
            ),
            const SizedBox(width: 4),
            const VerticalDivider(width: 1, indent: 6, endIndent: 6),

            // --- Block formatting ---
            _FormatButton(
              icon: Icons.title,
              tooltip: l.richEditorHeading,
              controller: widget.controller,
              attribute: quill.Attribute.h1,
            ),
            _FormatButton(
              icon: Icons.format_list_numbered,
              tooltip: l.richEditorNumberedList,
              controller: widget.controller,
              attribute: quill.Attribute.ol,
            ),
            _FormatButton(
              icon: Icons.format_list_bulleted,
              tooltip: l.richEditorBulletList,
              controller: widget.controller,
              attribute: quill.Attribute.ul,
            ),
            _FormatButton(
              icon: Icons.checklist,
              tooltip: l.richEditorChecklist,
              controller: widget.controller,
              attribute: quill.Attribute.unchecked,
            ),
            const SizedBox(width: 4),
            const VerticalDivider(width: 1, indent: 6, endIndent: 6),

            // --- Colors ---
            _FormatButton(
              icon: Icons.format_color_text,
              tooltip: l.richEditorTextColor,
              controller: widget.controller,
              attribute: quill.Attribute.color,
              customOnPressed: () =>
                  _pickColor(context, widget.controller, isBackground: false),
            ),
            _FormatButton(
              icon: Icons.format_color_fill,
              tooltip: l.richEditorBackgroundColor,
              controller: widget.controller,
              attribute: quill.Attribute.background,
              customOnPressed: () =>
                  _pickColor(context, widget.controller, isBackground: true),
            ),
            const SizedBox(width: 4),
            const VerticalDivider(width: 1, indent: 6, endIndent: 6),
            IconButton(
              icon: const Icon(Icons.format_clear, size: 18),
              tooltip: l.richEditorClearFormatting,
              visualDensity: VisualDensity.compact,
              padding: EdgeInsets.zero,
              constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
              onPressed: () => _clearFormatting(widget.controller),
            ),
          ],
        ),
      ),
    );
  }

  static void _clearFormatting(quill.QuillController ctrl) {
    final sel = ctrl.selection;
    if (!sel.isValid) return;
    for (final attr in [
      quill.Attribute.bold,
      quill.Attribute.italic,
      quill.Attribute.underline,
      quill.Attribute.strikeThrough,
      quill.Attribute.inlineCode,
      quill.Attribute.h1,
      quill.Attribute.h2,
      quill.Attribute.h3,
      quill.Attribute.ol,
      quill.Attribute.ul,
      quill.Attribute.unchecked,
      quill.Attribute.color,
      quill.Attribute.background,
    ]) {
      ctrl.formatSelection(quill.Attribute.clone(attr, null));
    }
  }

  /// Opens a fixed-palette color picker and applies the chosen colour as
  /// text or background. The Quill format is `'#RRGGBB'` (no alpha).
  static Future<void> _pickColor(
    BuildContext context,
    quill.QuillController ctrl, {
    required bool isBackground,
  }) async {
    final picked = await showDialog<String>(
      context: context,
      builder: (_) => const _ColorPickerDialog(),
    );
    if (picked == null) return;
    final attr = isBackground
        ? quill.BackgroundAttribute(picked)
        : quill.ColorAttribute(picked);
    ctrl.formatSelection(attr);
  }
}

class _FormatButton extends StatelessWidget {
  final IconData icon;
  final String tooltip;
  final quill.QuillController controller;
  final quill.Attribute attribute;

  /// When provided, overrides the default toggle behaviour — used by the
  /// colour buttons which need to open a picker first.
  final VoidCallback? customOnPressed;

  const _FormatButton({
    required this.icon,
    required this.tooltip,
    required this.controller,
    required this.attribute,
    this.customOnPressed,
  });

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        final style = controller.getSelectionStyle();
        final active = style.attributes.containsKey(attribute.key);
        return IconButton(
          icon: Icon(icon, size: 18),
          tooltip: tooltip,
          visualDensity: VisualDensity.compact,
          padding: EdgeInsets.zero,
          constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
          color: active ? Theme.of(context).colorScheme.primary : null,
          onPressed: () {
            if (customOnPressed != null) {
              customOnPressed!();
              return;
            }
            if (active) {
              controller.formatSelection(
                quill.Attribute.clone(attribute, null),
              );
            } else {
              controller.formatSelection(attribute);
            }
          },
        );
      },
    );
  }
}

/// Fixed twelve-colour palette. Enough to cover the common editor cases
/// without dragging in a full HSV picker dependency.
class _ColorPickerDialog extends StatelessWidget {
  const _ColorPickerDialog();

  static const _palette = <({String hex, String label})>[
    (hex: '#000000', label: 'Black'),
    (hex: '#7F7F7F', label: 'Grey'),
    (hex: '#FF0000', label: 'Red'),
    (hex: '#FF7F00', label: 'Orange'),
    (hex: '#FFD700', label: 'Yellow'),
    (hex: '#00A650', label: 'Green'),
    (hex: '#008080', label: 'Teal'),
    (hex: '#0070C0', label: 'Blue'),
    (hex: '#5B2C6F', label: 'Purple'),
    (hex: '#FF69B4', label: 'Pink'),
    (hex: '#FFFFFF', label: 'White'),
    (hex: '#A0432B', label: 'Accent'),
  ];

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return AlertDialog(
      title: const Text('Pick a color'),
      content: SizedBox(
        width: 320,
        child: Wrap(
          spacing: 8,
          runSpacing: 8,
          children: _palette.map((c) {
            final color = _hexToColor(c.hex);
            return InkWell(
              onTap: () => Navigator.pop(context, c.hex),
              borderRadius: BorderRadius.circular(6),
              child: Tooltip(
                message: c.label,
                child: Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    color: color,
                    borderRadius: BorderRadius.circular(6),
                    border: Border.all(color: theme.colorScheme.outlineVariant),
                  ),
                ),
              ),
            );
          }).toList(),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
      ],
    );
  }

  static Color _hexToColor(String hex) {
    final cleaned = hex.replaceFirst('#', '');
    return Color(int.parse('FF$cleaned', radix: 16));
  }
}