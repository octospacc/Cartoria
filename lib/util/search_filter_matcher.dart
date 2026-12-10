import 'package:flutter/material.dart';

import '../data/models.dart';
import 'search_filter.dart';

/// Pure filter — safe to import from tests without pulling the widget
/// tree. Callers supply file names keyed by fileId (the widget builds
/// this from `VaultStore.fileById`; tests may pass `const {}`).
///
/// Behaviour:
///  - No query, no filters → empty result.
///  - Filters without a query → every post satisfying the filters.
///  - Query → ALL terms must appear in the post's concatenated haystack
///    (plaintext, title, description, url, tags, filenames, quoted
///    externals).
Set<String> filterPostIds(
  List<Post> posts, {
  required String query,
  PostKind? kindFilter,
  Set<String> tagFilter = const {},
  DateTimeRange? dateRange,
  Map<String, String> fileNamesById = const {},
}) {
  final terms = query
      .toLowerCase()
      .trim()
      .split(RegExp(r'\s+'))
      .where((t) => t.isNotEmpty)
      .toList();
  final hasFilter =
      kindFilter != null || tagFilter.isNotEmpty || dateRange != null;
  if (terms.isEmpty && !hasFilter) return {};

  final matches = <String>{};
  for (final p in posts) {
    if (!postMatchesDateRange(p, dateRange)) continue;
    if (kindFilter != null && p.kind != kindFilter) continue;
    if (tagFilter.isNotEmpty && !p.tags.any(tagFilter.contains)) continue;
    if (terms.isEmpty) {
      matches.add(p.id);
      continue;
    }

    final buf = StringBuffer();
    buf.write(p.plaintext);
    buf.write(' ');
    if (p.title != null) {
      buf.write(p.title);
      buf.write(' ');
    }
    if (p.description != null) {
      buf.write(p.description);
      buf.write(' ');
    }
    if (p.url != null) {
      buf.write(p.url);
      buf.write(' ');
    }
    for (final t in p.tags) {
      buf.write(t);
      buf.write(' ');
    }
    for (final fid in p.fileIds) {
      final name = fileNamesById[fid];
      if (name != null) {
        buf.write(name);
        buf.write(' ');
      }
    }
    for (final q in p.quotedExternals) {
      buf.write(q.text);
      buf.write(' ');
      if (q.author != null) {
        buf.write(q.author);
        buf.write(' ');
      }
    }
    final hay = buf.toString().toLowerCase();
    if (terms.every(hay.contains)) {
      matches.add(p.id);
    }
  }
  return matches;
}