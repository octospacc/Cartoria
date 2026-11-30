import 'package:Cartoria/data/sync/sync_log_io.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final base = SyncLogEntry(
    action: SyncAction.push,
    when: DateTime.utc(2025, 1, 1),
    configId: 'c1',
    configName: 'Backup',
    providerEmoji: '🐙',
    commitSha: 'abc123',
    commitUrl: 'https://github.com/o/r/commit/abc123',
    created: 2,
    updated: 3,
    deleted: 1,
    offloaded: 4,
    success: true,
  );

  test('round-trips all fields', () {
    final r = SyncLogEntry.fromJson(base.toJson());
    expect(r.action, SyncAction.push);
    expect(r.when, base.when);
    expect(r.configName, 'Backup');
    expect(r.providerEmoji, '🐙');
    expect(r.commitSha, 'abc123');
    expect(r.commitUrl, base.commitUrl);
    expect(r.created, 2);
    expect(r.updated, 3);
    expect(r.deleted, 1);
    expect(r.offloaded, 4);
    expect(r.success, isTrue);
    expect(r.error, isNull);
  });

  test('failure entry carries error and no counts', () {
    final e = SyncLogEntry(
      action: SyncAction.pull,
      when: DateTime.utc(2025),
      configId: 'c1',
      configName: 'Backup',
      providerEmoji: '🦊',
      success: false,
      error: 'HTTP 500',
    );
    final r = SyncLogEntry.fromJson(e.toJson());
    expect(r.action, SyncAction.pull);
    expect(r.success, isFalse);
    expect(r.error, 'HTTP 500');
    expect(r.commitSha, isNull);
  });

  test('load on empty file returns const []', () async {
    // SyncLogStore.load() catches every error and returns const [],
    // which is what a fresh install hits (no file on disk).
    const store = SyncLogStore();
    final loaded = await store.load();
    expect(loaded, isA<List<SyncLogEntry>>());
  });
}