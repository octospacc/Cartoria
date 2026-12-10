import 'dart:convert';

import 'package:flutter/widgets.dart';
import 'package:flutter_quill/flutter_quill.dart';
import 'package:flutter_quill_delta_from_html/flutter_quill_delta_from_html.dart';
import 'package:vsc_quill_delta_to_html/vsc_quill_delta_to_html.dart';

import '../../util/html_utils.dart';

const _codeOpen = '\uE000';
const _codeClose = '\uE001';
const _preOpen = '\uE002';
const _preClose = '\uE003';

class _HtmlBlock {
  final String text;
  final int blankLinesBefore;
  const _HtmlBlock(this.text, {this.blankLinesBefore = 0});
}

List<dynamic> _convertHtmlBlocks(String html) {
  final blocks = _splitTopLevelBlocks(html);
  final result = <dynamic>[];
  for (var i = 0; i < blocks.length; i++) {
    final b = blocks[i];
    if (b.text.isEmpty) continue;

    for (var g = 0; g < b.blankLinesBefore; g++) {
      result.addAll(_blankLineOp());
    }

    final isPre = b.text.toLowerCase().startsWith('<pre');
    if (isPre) {
      result.addAll(_preToDelta(b.text));
    } else {
      try {
        final ops = HtmlToDelta().convert(b.text).toJson();
        _stripTrailingEmptyNewlines(ops);
        result.addAll(ops);
      } catch (_) {}
    }

    if (!_endsWithNewline(result)) {
      result.add({'insert': '\n'});
    }
  }
  return result;
}

/// One visible blank line between blocks.
///
/// Quill's block renderer absorbs a plain `{insert: '\n'}` when it sits
/// between two lines that share the same `code-block` attribute — the
/// empty paragraph is treated as part of the surrounding code block
/// rather than as its own paragraph, so the gap collapses visually. The
/// fix is to include a zero-width space so the paragraph has non-empty
/// content: the code-block attribute no longer applies, and the line
/// renders as a normal paragraph break.
///
/// ZWSP is invisible, safe inside HTML, and round-trips cleanly through
/// `quillToHtml` (which emits `<p>\u200B</p>`, then `_isEmptyParagraph`
/// treats that as blank on reload).
List<dynamic> _blankLineOp() {
  return const [
    {'insert': '\u200B'},
    {'insert': '\n'},
  ];
}

List<_HtmlBlock> _splitTopLevelBlocks(String html) {
  final re = RegExp(
    r'<(p|h[1-6]|blockquote|pre|ul|ol)\b[^>]*>[\s\S]*?</\1\s*>',
    caseSensitive: false,
  );
  final blocks = <_HtmlBlock>[];
  var cursor = 0;
  for (final m in re.allMatches(html)) {
    final gap = html.substring(cursor, m.start);
    blocks.add(_HtmlBlock(
      m.group(0)!,
      blankLinesBefore: _countBlankLines(gap),
    ));
    cursor = m.end;
  }
  // Trailing gap — anything after the last match that isn't whitespace
  // becomes its own block. Covers the "only `<ul>…</ul>`" case and any
  // trailing content after the last matched block.
  if (cursor < html.length) {
    final raw = html.substring(cursor);
    final trimmed = raw.trim();
    if (trimmed.isNotEmpty) {
      final lead = raw.substring(0, raw.indexOf(trimmed));
      blocks.add(_HtmlBlock(
        trimmed,
        blankLinesBefore: _countBlankLines(lead),
      ));
    }
  }
  return blocks;
}

/// `""` → 0, `"\n"` → 0 (line ending), `"\n\n"` → 1 (blank line),
/// `"\n\n\n"` → 2.
int _countBlankLines(String gap) {
  if (gap.isEmpty) return 0;
  final normalized = gap.replaceAll('\r\n', '\n');
  final n = '\n'.allMatches(normalized).length;
  return n <= 1 ? 0 : n - 1;
}

QuillController quillFromHtml(String html) {
  if (html.trim().isEmpty) {
    return QuillController(
      document: Document(),
      selection: const TextSelection.collapsed(offset: 0),
    );
  }
  try {
    final normalized = _normalizeCodeTags(html);
    final encoded = _encodeInlineCode(normalized);
    final rawOps = _convertHtmlBlocks(encoded);
    final decoded = _decodeInlineCode(rawOps);
    return QuillController(
      document: Document.fromJson(decoded),
      selection: const TextSelection.collapsed(offset: 0),
    );
  } catch (_) {
    return QuillController(
      document: Document(),
      selection: const TextSelection.collapsed(offset: 0),
    );
  }
}

bool _isEmptyParagraph(String block) {
  final lower = block.toLowerCase();
  if (!lower.startsWith('<p')) return false;
  final inner = lower
      .replaceFirst(RegExp(r'^<p\b[^>]*>'), '')
      .replaceFirst(RegExp(r'</p\s*>$'), '');
  final stripped = inner
      .replaceAll(RegExp(r'<br\s*/?>'), '')
      .replaceAll('&nbsp;', '')
      .replaceAll(' ', '')
      .trim();
  return stripped.isEmpty;
}

/// `<pre>line1\nline2</pre>` → per-line ops, each terminated by a
/// `code-block`-attributed newline. When the inner `<code>` carries a
/// `class="language-X"`, the attribute value becomes `'X'`; otherwise
/// it stays `true` (plaintext). The value form `true` vs `'X'` is what
/// `QuillDeltaToHtmlConverter` uses to decide whether to emit a
/// `class="language-X"` on the `<code>` element.
List<dynamic> _preToDelta(String preHtml) {
  final preRe =
      RegExp(r'<pre\b[^>]*>([\s\S]*?)</pre\s*>', caseSensitive: false);
  final preMatch = preRe.firstMatch(preHtml);
  if (preMatch == null) return const [];
  var content = preMatch.group(1) ?? '';

  String? language;
  final codeRe = RegExp(
      r'<code\b([^>]*)>([\s\S]*?)</code\s*>',
      caseSensitive: false);
  final codeMatch = codeRe.firstMatch(content);

  if (codeMatch != null) {
    final attrs = codeMatch.group(1) ?? '';
    language = _extractLanguage(attrs);
    content = codeMatch.group(2) ?? content;
  } else {
    final preAttrs = RegExp(r'<pre\b([^>]*)>', caseSensitive: false)
        .firstMatch(preHtml);
    if (preAttrs != null) {
      language = _extractLanguage(preAttrs.group(1) ?? '');
    }
    content = content.replaceAll(
        RegExp(r'</?code\b[^>]*>', caseSensitive: false), '');
  }

  content = unescapeHtml(content);
  content = content.replaceAll('\r\n', '\n').replaceAll('\r', '\n');
  while (content.endsWith('\n')) {
    content = content.substring(0, content.length - 1);
  }
  if (content.isEmpty) return const [];

  final codeBlockValue = (language != null && language.isNotEmpty)
      ? language
      : true;
  final ops = <dynamic>[];
  for (final line in content.split('\n')) {
    ops.add({'insert': line});
    ops.add({
      'insert': '\n',
      'attributes': {'code-block': codeBlockValue},
    });
  }
  return ops;
}

/// Accepts either form emitted by HTML→delta pipelines:
///   - `class="language-dart"`    (classic Prism/Highlight.js form)
///   - `data-language="dart"`     (flutter_quill_delta_to_html)
String? _extractLanguage(String attrs) {
  if (attrs.isEmpty) return null;
  final classMatch = RegExp(
    r'''class\s*=\s*["']([^"']*)["']''',
    caseSensitive: false,
  ).firstMatch(attrs);
  if (classMatch != null) {
    final m = RegExp(r'language-([A-Za-z0-9_+#-]+)')
        .firstMatch(classMatch.group(1)!);
    if (m != null) return m.group(1)!.toLowerCase();
  }
  final dataMatch = RegExp(
    r'''data-language\s*=\s*["']([^"']+)["']''',
    caseSensitive: false,
  ).firstMatch(attrs);
  if (dataMatch != null) {
    final v = dataMatch.group(1)!.trim();
    if (v.isNotEmpty) return v.toLowerCase();
  }
  return null;
}

bool _endsWithNewline(List<dynamic> ops) {
  if (ops.isEmpty) return false;
  final last = ops.last;
  if (last is! Map) return false;
  final ins = last['insert'];
  return ins is String && ins.endsWith('\n');
}

void _stripTrailingEmptyNewlines(List<dynamic> ops) {
  while (ops.isNotEmpty) {
    final last = ops.last;
    if (last is Map) {
      final ins = last['insert'];
      final attrs = last['attributes'];
      if (ins == '\n' && (attrs == null || (attrs is Map && attrs.isEmpty))) {
        ops.removeLast();
        continue;
      }
    }
    break;
  }
}

/// Normalises legacy `<span style="font-family: monospace">` to
/// `<code>`, and strips attributes from inline `<code>` tags. **Does
/// not touch `<pre>` blocks** — their inner `<code class="language-X">`
/// is what carries the code-block language through to `_preToDelta`,
/// and stripping it here would lose that information.
String _normalizeCodeTags(String html) {
  final preBlocks = <String>[];
  final protected = html.replaceAllMapped(
    RegExp(r'<pre\b[^>]*>[\s\S]*?</pre\s*>', caseSensitive: false),
    (m) {
      preBlocks.add(m.group(0)!);
      return '__CARTORIA_PRE_${preBlocks.length - 1}__';
    },
  );

  var out = protected.replaceAllMapped(
    RegExp(
      r'<span\s+style="[^"]*font-family:\s*monospace[^"]*">([\s\S]*?)</span>',
      caseSensitive: false,
    ),
    (m) => '<code>${m[1]}</code>',
  );
  out = out.replaceAllMapped(
    RegExp(r'<code\b[^>]*>([\s\S]*?)</code\s*>', caseSensitive: false),
    (m) => '<code>${m[1]}</code>',
  );

  for (var i = 0; i < preBlocks.length; i++) {
    out = out.replaceAll('__CARTORIA_PRE_${i}__', preBlocks[i]);
  }
  return out;
}

String _encodeInlineCode(String html) {
  final preBlocks = <String>[];
  final protected = html.replaceAllMapped(
    RegExp(r'<pre\b[^>]*>[\s\S]*?</pre\s*>',
        caseSensitive: false),
    (m) {
      preBlocks.add(m.group(0)!);
      return '$_preOpen${preBlocks.length - 1}$_preClose';
    },
  );
  final encoded = protected
      .replaceAll(RegExp(r'<code\b[^>]*>', caseSensitive: false), _codeOpen)
      .replaceAll(RegExp(r'</code\s*>', caseSensitive: false), _codeClose);
  var restored = encoded;
  for (var i = 0; i < preBlocks.length; i++) {
    restored = restored.replaceAll('$_preOpen$i$_preClose', preBlocks[i]);
  }
  return restored;
}

List<dynamic> _decodeInlineCode(List<dynamic> ops) {
  final result = <dynamic>[];
  var inCode = false;

  for (final op in ops) {
    if (op is! Map) {
      result.add(op);
      continue;
    }
    final insert = op['insert'];
    if (insert is! String) {
      result.add(op);
      continue;
    }
    final text = insert as String;
    var i = 0;
    while (i < text.length) {
      if (!inCode) {
        final start = text.indexOf(_codeOpen, i);
        if (start < 0) {
          if (i < text.length) {
            result.add(_withInsert(op, text.substring(i)));
          }
          break;
        }
        if (start > i) {
          result.add(_withInsert(op, text.substring(i, start)));
        }
        inCode = true;
        i = start + 1;
      } else {
        final end = text.indexOf(_codeClose, i);
        if (end < 0) {
          final codeText = text.substring(i);
          if (codeText.isNotEmpty) {
            final codeOp = _withInsert(op, codeText);
            _applyCodeAttr(codeOp);
            result.add(codeOp);
          }
          break;
        }
        final codeText = text.substring(i, end);
        if (codeText.isNotEmpty) {
          final codeOp = _withInsert(op, codeText);
          _applyCodeAttr(codeOp);
          result.add(codeOp);
        }
        inCode = false;
        i = end + 1;
      }
    }
  }
  return result;
}

Map<String, dynamic> _withInsert(Map op, String newInsert) {
  final copy = Map<String, dynamic>.from(op as Map);
  copy['insert'] = newInsert;
  return copy;
}

void _applyCodeAttr(Map<String, dynamic> op) {
  final attrs = op['attributes'];
  final next = attrs is Map
      ? Map<String, dynamic>.from(attrs as Map)
      : <String, dynamic>{};
  next['code'] = true;
  op['attributes'] = next;
}

QuillController quillFromDraft({required String body, String? bodyDelta}) {
  if (bodyDelta != null && bodyDelta.isNotEmpty) {
    try {
      final json = jsonDecode(bodyDelta);
      if (json is List) {
        return QuillController(
          document: Document.fromJson(json),
          selection: const TextSelection.collapsed(offset: 0),
        );
      }
    } catch (_) {}
  }
  final document = Document();
  if (body.isNotEmpty) document.insert(0, body);
  return QuillController(
    document: document,
    selection: TextSelection.collapsed(offset: body.length),
  );
}

String quillToHtml(QuillController ctrl) {
  final delta = ctrl.document.toDelta().toJson();
  if (_isEmptyDelta(delta)) return '';
  try {
    return QuillDeltaToHtmlConverter(delta, ConverterOptions()).convert().trim();
  } catch (_) {
    return '';
  }
}

bool _isEmptyDelta(List<dynamic> delta) {
  if (delta.isEmpty) return true;
  if (delta.length == 1) {
    final op = delta.first;
    if (op is Map && op['insert'] == '\n') {
      final attrs = op['attributes'];
      if (attrs == null || (attrs is Map && attrs.isEmpty)) {
        return true;
      }
    }
  }
  return false;
}

String quillToDeltaJson(QuillController ctrl) =>
    jsonEncode(ctrl.document.toDelta().toJson());

String quillToPlaintext(QuillController ctrl) =>
    ctrl.document.toPlainText().trim();

bool htmlHasInlineFormatting(String html) {
  if (html.isEmpty) return false;
  final lower = html.toLowerCase();
  return lower.contains('<strong') ||
      lower.contains('<b>') ||
      lower.contains('<em') ||
      lower.contains('<i>') ||
      lower.contains('<u>') ||
      lower.contains('<s>') ||
      lower.contains('<del') ||
      lower.contains('<code') ||
      lower.contains('font-family: monospace');
}

bool htmlHasFormatting(String html) {
  if (html.isEmpty) return false;
  if (htmlHasInlineFormatting(html)) return true;
  final lower = html.toLowerCase();
  return lower.contains('<h1') ||
      lower.contains('<h2') ||
      lower.contains('<h3') ||
      lower.contains('<h4') ||
      lower.contains('<h5') ||
      lower.contains('<h6') ||
      lower.contains('<ul') ||
      lower.contains('<ol') ||
      lower.contains('<li') ||
      lower.contains('<blockquote') ||
      lower.contains('<pre') ||
      lower.contains('<hr') ||
      lower.contains('<a ');
}