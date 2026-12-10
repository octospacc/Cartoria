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

List<dynamic> _convertHtmlBlocks(String html) {
  final blocks = _splitTopLevelBlocks(html);
  final result = <dynamic>[];
  for (var i = 0; i < blocks.length; i++) {
    final block = blocks[i].trim();
    if (block.isEmpty) continue;
    final isPre = block.toLowerCase().startsWith('<pre');
    final isEmptyPara = _isEmptyParagraph(block);

    if (isPre) {
      result.addAll(_preToDelta(block));
    } else if (isEmptyPara) {
      // A whole-block empty paragraph is a legitimate blank line
      // (`<p><br></p>` between code blocks). Preserve it as a plain
      // newline op so the editor still has a visible empty line.
      result.add({'insert': '\n'});
      continue;
    } else {
      try {
        final ops = HtmlToDelta().convert(block).toJson();
        _stripTrailingEmptyNewlines(ops);
        result.addAll(ops);
      } catch (_) {}
    }

    // Two adjacent `<pre>` blocks become one continuous code block
    // unless we break them with a plain newline. Numbering otherwise
    // continues across visually distinct blocks.
    final nextIsPre = i < blocks.length - 1 &&
        blocks[i + 1].trim().toLowerCase().startsWith('<pre');
    if (isPre && nextIsPre) {
      result.add({'insert': '\n'});
    } else if (i < blocks.length - 1 && !_endsWithNewline(result)) {
      result.add({'insert': '\n'});
    }
  }
  return result;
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

List<String> _splitTopLevelBlocks(String html) {
  final re = RegExp(
    r'<(p|h[1-6]|blockquote|pre)\b[^>]*>[\s\S]*?</\1\s*>',
    caseSensitive: false,
  );
  final blocks = <String>[];
  var cursor = 0;
  for (final m in re.allMatches(html)) {
    if (m.start > cursor) {
      final gap = html.substring(cursor, m.start).trim();
      if (gap.isNotEmpty) blocks.add(gap);
    }
    blocks.add(m.group(0)!);
    cursor = m.end;
  }
  if (cursor < html.length) {
    final trailing = html.substring(cursor).trim();
    if (trailing.isNotEmpty) blocks.add(trailing);
  }
  return blocks;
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