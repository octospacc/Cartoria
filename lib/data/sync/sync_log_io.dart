import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../sync/sync_config.dart';

enum SyncAction { push, pull }

class SyncLogEntry {
  final SyncAction action;
  final DateTime when;
  final String configId;
  final String configName;
  final String providerEmoji;
  final String? commitSha;
  final String? commitUrl;
  final int created;
  final int updated;
  final int deleted;
  final int offloaded;
  final bool success;
  final String? error;

  const SyncLogEntry({
    required this.action,
    required this.when,
    required this.configId,
    required this.configName,
    required this.providerEmoji,
    this.commitSha,
    this.commitUrl,
    this.created = 0,
    this.updated = 0,
    this.deleted = 0,
    this.offloaded = 0,
    required this.success,
    this.error,
  });

  Map<String, dynamic> toJson() => {
        'action': action.name,
        'when': when.toIso8601String(),
        'configId': configId,
        'configName': configName,
        'providerEmoji': providerEmoji,
        if (commitSha != null) 'commitSha': commitSha,
        if (commitUrl != null) 'commitUrl': commitUrl,
        'created': created,
        'updated': updated,
        'deleted': deleted,
        'offloaded': offloaded,
        'success': success,
        if (error != null) 'error': error,
      };

  factory SyncLogEntry.fromJson(Map<String, dynamic> j) => SyncLogEntry(
        action: SyncAction.values.byName(j['action'] as String),
        when: DateTime.parse(j['when'] as String),
        configId: j['configId'] as String,
        configName: j['configName'] as String,
        providerEmoji: (j['providerEmoji'] as String?) ?? '',
        commitSha: j['commitSha'] as String?,
        commitUrl: j['commitUrl'] as String?,
        created: (j['created'] as int?) ?? 0,
        updated: (j['updated'] as int?) ?? 0,
        deleted: (j['deleted'] as int?) ?? 0,
        offloaded: (j['offloaded'] as int?) ?? 0,
        success: (j['success'] as bool?) ?? false,
        error: j['error'] as String?,
      );
}

/// Append-only log of sync actions, capped at [maxEntries]. Stored
/// outside the vault (app-support) — like tokens and drafts, it's
/// per-device scratch state, not vault content.
class SyncLogStore {
  const SyncLogStore();
  static const int maxEntries = 200;

  Future<File> _file() async {
    final dir = await getApplicationSupportDirectory();
    final d = Directory(p.join(dir.path, 'cartoria'));
    await d.create(recursive: true);
    return File(p.join(d.path, 'sync_log.json'));
  }

  Future<List<SyncLogEntry>> load() async {
    try {
      final f = await _file();
      if (!await f.exists()) return const [];
      final raw = jsonDecode(await f.readAsString());
      if (raw is! List) return const [];
      return raw
          .whereType<Map>()
          .map((m) => SyncLogEntry.fromJson(m.cast<String, dynamic>()))
          .toList()
        ..sort((a, b) => b.when.compareTo(a.when));
    } catch (_) {
      return const [];
    }
  }

  Future<void> append(SyncLogEntry entry) async {
    final current = await load();
    final next = [entry, ...current];
    if (next.length > maxEntries) next.removeRange(maxEntries, next.length);
    try {
      final f = await _file();
      await f.writeAsString(
          jsonEncode(next.map((e) => e.toJson()).toList()));
    } catch (_) {}
  }
}