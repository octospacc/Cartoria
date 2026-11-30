import 'dart:convert';

import 'package:web/web.dart' as web;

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

/// Same shape as the IO implementation. Web has no persistent
/// app-private filesystem — `localStorage` is the correct destination
/// for a capped list of small JSON records, and it shares the same
/// persistence profile as tokens and offloaded records (survives
/// reload, wiped by "Clear site data").
class SyncLogStore {
  const SyncLogStore();
  static const int maxEntries = 200;
  static const _key = 'cartoria_sync_log';

  Future<List<SyncLogEntry>> load() async {
    try {
      final raw = web.window.localStorage.getItem(_key);
      if (raw == null || raw.isEmpty) return const [];
      final decoded = jsonDecode(raw);
      if (decoded is! List) return const [];
      return decoded
          .whereType<Map>()
          .map((m) => SyncLogEntry.fromJson(m.cast<String, dynamic>()))
          .toList()
        ..sort((a, b) => b.when.compareTo(a.when));
    } catch (_) {
      return const [];
    }
  }

  Future<void> append(SyncLogEntry entry) async {
    try {
      final current = await load();
      final next = [entry, ...current];
      if (next.length > maxEntries) next.removeRange(maxEntries, next.length);
      web.window.localStorage.setItem(
        _key,
        jsonEncode(next.map((e) => e.toJson()).toList()),
      );
    } catch (_) {}
  }
}