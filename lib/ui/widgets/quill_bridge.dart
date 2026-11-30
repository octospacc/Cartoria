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
  if (blocks.length <= 1 && !html.toLowerCase().contains('<pre')) {
    final ops = HtmlToDelta().convert(html).toJson();
    _stripTrailingEmptyNewlines(ops);
    if (!_endsWithNewline(ops)) ops.add({'insert': '\n'});
    return ops;
  }
  final result = <dynamic>[];
  for (var i = 0; i < blocks.length; i++) {
    final block = blocks[i].trim();
    if (block.isEmpty) continue;
    if (block.toLowerCase().startsWith('<pre')) {
      result.addAll(_preToDelta(block));
    } else {
      try {
        final ops = HtmlToDelta().convert(block).toJson();
        _stripTrailingEmptyNewlines(ops);
        result.addAll(ops);
      } catch (_) {}
    }
    if (i < blocks.length - 1 && !_endsWithNewline(result)) {
      result.add({'insert': '\n'});
    }
  }
  return result;
}

/// `<pre>line1\nline2\nline3</pre>` becomes per-line ops, each ending
/// with a `code-block`-attributed newline. This is the canonical Quill
/// delta form and preserves internal newlines regardless of how the
/// library's markdown→delta layer might mangle them.
List<dynamic> _preToDelta(String preHtml) {
  final re = RegExp(r'<pre\b[^>]*>([\s\S]*?)</pre\s*>', caseSensitive: false);
  final m = re.firstMatch(preHtml);
  if (m == null) return const [];
  var content = m.group(1) ?? '';
  content = content.replaceAll(
      RegExp(r'</?code\b[^>]*>', caseSensitive: false), '');
  content = unescapeHtml(content);
  content = content.replaceAll('\r\n', '\n').replaceAll('\r', '\n');
  while (content.endsWith('\n')) {
    content = content.substring(0, content.length - 1);
  }
  if (content.isEmpty) return const [];
  final ops = <dynamic>[];
  for (final line in content.split('\n')) {
    ops.add({'insert': line});
    ops.add({
      'insert': '\n',
      'attributes': {'code-block': true},
    });
  }
  return ops;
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

String _normalizeCodeTags(String html) {
  var out = html.replaceAllMapped(
    RegExp(
      r'<span\s+style="[^"]*font-family:\s*monospace[^"]*">(.*?)</span>',
      dotAll: true,
      caseSensitive: false,
    ),
    (m) => '<code>${m[1]}</code>',
  );
  out = out.replaceAllMapped(
    RegExp(
      r'<code\b[^>]*>(.*?)</code\s*>',
      dotAll: true,
      caseSensitive: false,
    ),
    (m) => '<code>${m[1]}</code>',
  );
  return out;
}

String _encodeInlineCode(String html) {
  final preBlocks = <String>[];
  final protected = html.replaceAllMapped(
    RegExp(r'<pre\b[^>]*>.*?</pre\s*>',
        dotAll: true, caseSensitive: false),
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