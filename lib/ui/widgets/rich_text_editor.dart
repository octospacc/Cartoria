import 'package:flutter/material.dart';
import 'package:flutter_quill/flutter_quill.dart' as quill;

import '../../l10n/l10n.dart';
import '../../util/editor_colors.dart';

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
    children.add(
      ListenableBuilder(
        listenable: widget.controller,
        builder: (context, _) {
          final attrs = widget.controller.getSelectionStyle().attributes;
          final codeAttr = attrs['code-block'];
          if (codeAttr == null) return const SizedBox.shrink();
          final v = codeAttr.value;
          final lang = v is String && v.isNotEmpty ? v : 'plain';
          return Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Align(
              alignment: Alignment.centerRight,
              child: Container(
                padding: const EdgeInsets.symmetric(
                    horizontal: 8, vertical: 2),
                decoration: BoxDecoration(
                  color: Theme.of(context).colorScheme.surfaceContainerHighest,
                  borderRadius: BorderRadius.circular(4),
                ),
                child: Text(
                  'Code: $lang',
                  style: TextStyle(
                    fontFamily: 'monospace',
                    fontSize: 10,
                    color:
                        Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
                ),
              ),
            ),
          );
        },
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
    final ctrl = widget.controller;

    Widget group(List<Widget> children) => Row(
          mainAxisSize: MainAxisSize.min,
          children: children,
        );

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
            group([
              _FormatButton(
                icon: Icons.format_bold,
                tooltip: l.richEditorBold,
                controller: ctrl,
                attribute: quill.Attribute.bold,
              ),
              _FormatButton(
                icon: Icons.format_italic,
                tooltip: l.richEditorItalic,
                controller: ctrl,
                attribute: quill.Attribute.italic,
              ),
              _FormatButton(
                icon: Icons.format_underline,
                tooltip: l.richEditorUnderline,
                controller: ctrl,
                attribute: quill.Attribute.underline,
              ),
              _FormatButton(
                icon: Icons.format_strikethrough,
                tooltip: l.richEditorStrikethrough,
                controller: ctrl,
                attribute: quill.Attribute.strikeThrough,
              ),
              _FormatButton(
                icon: Icons.code,
                tooltip: l.richEditorInlineCode,
                controller: ctrl,
                attribute: quill.Attribute.inlineCode,
              ),
            ]),
            const VerticalDivider(width: 1, indent: 6, endIndent: 6),
            group([
              _FormatButton(
                label: 'H1',
                tooltip: l.richEditorHeading1,
                controller: ctrl,
                attribute: quill.Attribute.h1,
              ),
              _FormatButton(
                label: 'H2',
                tooltip: l.richEditorHeading2,
                controller: ctrl,
                attribute: quill.Attribute.h2,
              ),
              _FormatButton(
                label: 'H3',
                tooltip: l.richEditorHeading3,
                controller: ctrl,
                attribute: quill.Attribute.h3,
              ),
            ]),
            const VerticalDivider(width: 1, indent: 6, endIndent: 6),
            group([
              _FormatButton(
                icon: Icons.format_list_numbered,
                tooltip: l.richEditorNumberedList,
                controller: ctrl,
                attribute: quill.Attribute.ol,
              ),
              _FormatButton(
                icon: Icons.format_list_bulleted,
                tooltip: l.richEditorBulletList,
                controller: ctrl,
                attribute: quill.Attribute.ul,
              ),
              _FormatButton(
                icon: Icons.checklist,
                tooltip: l.richEditorChecklist,
                controller: ctrl,
                attribute: quill.Attribute.unchecked,
              ),
              _LangButton(
                icon: Icons.data_object,
                tooltip: l.richEditorCodeBlock,
                controller: ctrl,
              ),
            ]),
            const VerticalDivider(width: 1, indent: 6, endIndent: 6),
            group([
              _ColorButton(
                icon: Icons.format_color_text,
                tooltip: l.richEditorTextColor,
                controller: ctrl,
                isBackground: false,
              ),
              _ColorButton(
                icon: Icons.format_color_fill,
                tooltip: l.richEditorBackgroundColor,
                controller: ctrl,
                isBackground: true,
              ),
            ]),
            const VerticalDivider(width: 1, indent: 6, endIndent: 6),
            IconButton(
              icon: const Icon(Icons.format_clear, size: 18),
              tooltip: l.richEditorClearFormatting,
              visualDensity: VisualDensity.compact,
              padding: EdgeInsets.zero,
              constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
              onPressed: () => _clearFormatting(ctrl),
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
      quill.Attribute.checked,
      quill.Attribute.codeBlock,
      quill.Attribute.color,
      quill.Attribute.background,
    ]) {
      ctrl.formatSelection(quill.Attribute.clone(attr, null));
    }
  }
}

class _FormatButton extends StatelessWidget {
  final IconData? icon;
  final String? label;
  final String tooltip;
  final quill.QuillController controller;
  final quill.Attribute attribute;

  const _FormatButton({
    this.icon,
    this.label,
    required this.tooltip,
    required this.controller,
    required this.attribute,
  }) : assert(icon != null || label != null);

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        final style = controller.getSelectionStyle();
        final active = style.attributes.containsKey(attribute.key);
        final child = icon != null
            ? Icon(icon, size: 18)
            : Text(label!,
                style: const TextStyle(
                    fontSize: 12, fontWeight: FontWeight.w700));
        return IconButton(
          icon: child,
          tooltip: tooltip,
          visualDensity: VisualDensity.compact,
          padding: EdgeInsets.zero,
          constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
          color: active ? Theme.of(context).colorScheme.primary : null,
          onPressed: () {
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

class _ColorButton extends StatelessWidget {
  final IconData icon;
  final String tooltip;
  final quill.QuillController controller;
  final bool isBackground;

  const _ColorButton({
    required this.icon,
    required this.tooltip,
    required this.controller,
    required this.isBackground,
  });

  @override
  Widget build(BuildContext context) {
    return IconButton(
      icon: Icon(icon, size: 18),
      tooltip: tooltip,
      visualDensity: VisualDensity.compact,
      padding: EdgeInsets.zero,
      constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
      onPressed: () async {
        final hex = await showColorPickerDialog(
          context,
          isBackground: isBackground,
        );
        if (hex == null) return;
        controller.formatSelection(
          isBackground
              ? quill.BackgroundAttribute(hex)
              : quill.ColorAttribute(hex),
        );
      },
    );
  }
}

class _LangButton extends StatelessWidget {
  final IconData icon;
  final String tooltip;
  final quill.QuillController controller;

  const _LangButton({
    required this.icon,
    required this.tooltip,
    required this.controller,
  });

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        final attrs = controller.getSelectionStyle().attributes;
        final codeAttr = attrs['code-block'];
        final active = codeAttr != null;
        // `code-block` value is `true` (plaintext, no language) or a
        // string (language). The previous `.value as String?` cast
        // crashed on the boolean form.
        String? current;
        if (codeAttr != null) {
          final v = codeAttr.value;
          if (v is String && v.isNotEmpty) current = v;
        }
        return IconButton(
          icon: Icon(icon, size: 18),
          tooltip: current == null
              ? tooltip
              : '$tooltip ($current)',
          visualDensity: VisualDensity.compact,
          padding: EdgeInsets.zero,
          constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
          color: active ? Theme.of(context).colorScheme.primary : null,
          onPressed: () async {
            if (active) {
              controller.formatSelection(
                quill.Attribute.clone(quill.Attribute.codeBlock, null),
              );
              return;
            }
            final lang = await showDialog<String>(
              context: context,
              builder: (_) => _CodeLanguageDialog(initial: current),
            );
            if (lang == null) return;
            if (lang.isEmpty) {
              controller.formatSelection(quill.Attribute.codeBlock);
            } else {
              controller.formatSelection(
                quill.Attribute('code-block',
                    quill.AttributeScope.block, lang),
              );
            }
          },
        );
      },
    );
  }
}

/// Common language identifiers. Free-text entry is allowed — this list
/// is just a shortcut.
const _kCommonLanguages = <String>[
  'plaintext', 'bash', 'c', 'cpp', 'csharp', 'css', 'dart', 'diff',
  'go', 'graphql', 'html', 'java', 'javascript', 'json', 'kotlin',
  'markdown', 'php', 'python', 'ruby', 'rust', 'scss', 'sql', 'swift',
  'toml', 'typescript', 'xml', 'yaml',
];

class _CodeLanguageDialog extends StatefulWidget {
  final String? initial;
  const _CodeLanguageDialog({this.initial});

  @override
  State<_CodeLanguageDialog> createState() => _CodeLanguageDialogState();
}

class _CodeLanguageDialogState extends State<_CodeLanguageDialog> {
  late final TextEditingController _ctrl;

  @override
  void initState() {
    super.initState();
    _ctrl = TextEditingController(text: widget.initial ?? '');
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return AlertDialog(
      title: const Text('Code block language'),
      content: SizedBox(
        width: 360,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            TextField(
              controller: _ctrl,
              autofocus: true,
              decoration: const InputDecoration(
                labelText: 'Language (leave empty for plain text)',
                border: OutlineInputBorder(),
              ),
              onSubmitted: (_) => Navigator.pop(context, _ctrl.text.trim()),
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: _kCommonLanguages
                  .map((lang) => ActionChip(
                        label: Text(lang, style: theme.textTheme.labelSmall),
                        onPressed: () => Navigator.pop(context, lang),
                      ))
                  .toList(),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(context, _ctrl.text.trim()),
          child: const Text('Apply'),
        ),
      ],
    );
  }
}

/// Palette + custom picker. Returns a 6-digit hex string (`#RRGGBB`).
/// flutter_quill's colour attributes store exactly that format — 8-digit
/// hex is not recognised by every patch release[reference:1], so the
/// picker deliberately never emits alpha.
Future<String?> showColorPickerDialog(
  BuildContext context, {
  required bool isBackground,
}) {
  return showDialog<String>(
    context: context,
    builder: (_) => _ColorPickerDialog(isBackground: isBackground),
  );
}

class _ColorPickerDialog extends StatefulWidget {
  final bool isBackground;
  const _ColorPickerDialog({required this.isBackground});

  @override
  State<_ColorPickerDialog> createState() => _ColorPickerDialogState();
}

class _ColorPickerDialogState extends State<_ColorPickerDialog> {
  late HSVColor _hsv;
  late final TextEditingController _hexCtrl;
  String? _error;

  @override
  void initState() {
    super.initState();
    _hsv = HSVColor.fromColor(hexToColor(kEditorPalette.first.hex));
    _hexCtrl = TextEditingController(text: colorToHex(_hsv.toColor()));
  }

  @override
  void dispose() {
    _hexCtrl.dispose();
    super.dispose();
  }

  void _setHex(String raw) {
    final c = parseColor(raw);
    if (c == null) {
      setState(() => _error = 'Invalid colour');
      return;
    }
    setState(() {
      _error = null;
      _hsv = HSVColor.fromColor(c);
      _hexCtrl.text = colorToHex(c);
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final l = context.l10n;
    final preview = _hsv.toColor();

    return AlertDialog(
      title: Text(widget.isBackground
          ? l.richEditorBackgroundColor
          : l.richEditorTextColor),
      content: SizedBox(
        width: 360,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Palette
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: kEditorPalette.map((c) {
                  final color = hexToColor(c.hex);
                  return Tooltip(
                    message: c.name,
                    child: InkWell(
                      onTap: () => Navigator.pop(context, c.hex),
                      borderRadius: BorderRadius.circular(6),
                      child: Container(
                        width: 32,
                        height: 32,
                        decoration: BoxDecoration(
                          color: color,
                          borderRadius: BorderRadius.circular(6),
                          border: Border.all(
                              color: theme.colorScheme.outlineVariant),
                        ),
                      ),
                    ),
                  );
                }).toList(),
              ),
              const SizedBox(height: 16),
              Text(l.editorCustomColor,
                  style: theme.textTheme.labelLarge),
              const SizedBox(height: 8),
              // Saturation / value box
              Container(
                height: 120,
                decoration: BoxDecoration(
                  color: HSVColor.fromAHSV(
                          1, _hsv.hue, 1, 1)
                      .toColor(),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Stack(
                  children: [
                    Positioned.fill(
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          gradient: const LinearGradient(colors: [
                            Colors.white,
                            Colors.transparent,
                          ]),
                          borderRadius: BorderRadius.circular(6),
                        ),
                      ),
                    ),
                    Positioned.fill(
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          gradient: const LinearGradient(
                            begin: Alignment.topCenter,
                            end: Alignment.bottomCenter,
                            colors: [Colors.transparent, Colors.black],
                          ),
                          borderRadius: BorderRadius.circular(6),
                        ),
                      ),
                    ),
                    Positioned(
                      left: _hsv.saturation * 320 - 6,
                      top: (1 - _hsv.value) * 108,
                      child: Container(
                        width: 12,
                        height: 12,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: preview,
                          border: Border.all(color: Colors.white, width: 2),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              Slider(
                value: _hsv.hue,
                max: 360,
                onChanged: (v) => setState(() {
                  _hsv = _hsv.withHue(v);
                  _hexCtrl.text = colorToHex(_hsv.toColor());
                }),
              ),
              Row(
                children: [
                  Container(
                    width: 28,
                    height: 28,
                    decoration: BoxDecoration(
                      color: preview,
                      borderRadius: BorderRadius.circular(4),
                      border: Border.all(
                          color: theme.colorScheme.outlineVariant),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: TextField(
                      controller: _hexCtrl,
                      decoration: InputDecoration(
                        labelText: l.editorHexColor,
                        errorText: _error,
                        isDense: true,
                        border: const OutlineInputBorder(),
                      ),
                      onSubmitted: _setHex,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(l.commonCancel),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(context, colorToHex(_hsv.toColor())),
          child: Text(l.commonSave),
        ),
      ],
    );
  }
}