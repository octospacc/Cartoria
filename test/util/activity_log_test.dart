import 'package:Cartoria/data/models.dart';
import 'package:Cartoria/data/sync/sync_log.dart';
import 'package:Cartoria/util/activity_log.dart';
import 'package:flutter_test/flutter_test.dart';

Space _space(String id, {String name = 'Space', String icon = '📓'}) =>
    Space(id: id, name: name, icon: icon, createdAt: DateTime.utc(2025));

Post _post(
  String id, {
  PostKind kind = PostKind.note,
  String body = '',
  String? title,
  String? url,
  DateTime? createdAt,
  DateTime? editedAt,
}) =>
    Post(
      id: id,
      kind: kind,
      body: body,
      title: title,
      url: url,
      createdAt: createdAt ?? DateTime.utc(2025, 1, 1),
      editedAt: editedAt,
    );

DriveFile _file(String id, {String name = 'file.bin', DateTime? createdAt}) =>
    DriveFile(
      id: id,
      name: name,
      sizeBytes: 0,
      createdAt: createdAt ?? DateTime.utc(2025, 1, 1),
    );

SyncLogEntry _logEntry({
  SyncAction action = SyncAction.push,
  DateTime? when,
  String configId = 'c1',
  String configName = 'cfg',
  String providerEmoji = '🐙',
  String? commitSha,
  String? commitUrl,
  int created = 0,
  int updated = 0,
  int deleted = 0,
  int offloaded = 0,
  bool success = true,
  String? error,
}) =>
    SyncLogEntry(
      action: action,
      when: when ?? DateTime.utc(2025),
      configId: configId,
      configName: configName,
      providerEmoji: providerEmoji,
      commitSha: commitSha,
      commitUrl: commitUrl,
      created: created,
      updated: updated,
      deleted: deleted,
      offloaded: offloaded,
      success: success,
      error: error,
    );

List<ActivityEntry> _compute({
  List<Space> spaces = const [],
  Map<String, List<Post>> postsBySpace = const {},
  Map<String, List<DriveFile>> filesBySpace = const {},
  List<SyncLogEntry> syncLog = const [],
  int maxEntries = 500,
}) =>
    computeActivityFromData(
      spaces: spaces,
      postsBySpace: postsBySpace,
      filesBySpace: filesBySpace,
      syncLog: syncLog,
      maxEntries: maxEntries,
    );

void main() {
  group('computeActivityFromData', () {
    test('empty everything → empty list', () {
      expect(_compute(), isEmpty);
    });

    test('one post → one postCreated entry', () {
      final out = _compute(
        spaces: [_space('s1', name: 'Notes')],
        postsBySpace: {
          's1': [_post('p1')],
        },
      );
      expect(out, hasLength(1));
      expect(out.first.kind, ActivityKind.postCreated);
      expect(out.first.spaceName, 'Notes');
      expect(out.first.postId, 'p1');
    });

    test('edited post → postCreated + postEdited', () {
      final out = _compute(
        spaces: [_space('s1')],
        postsBySpace: {
          's1': [
            _post('p1',
                createdAt: DateTime.utc(2025, 1, 1),
                editedAt: DateTime.utc(2025, 1, 5)),
          ],
        },
      );
      expect(out, hasLength(2));
      expect(out[0].kind, ActivityKind.postEdited);
      expect(out[1].kind, ActivityKind.postCreated);
    });

    test('un-edited post → only postCreated', () {
      final out = _compute(
        spaces: [_space('s1')],
        postsBySpace: {
          's1': [_post('p1')],
        },
      );
      expect(out.where((e) => e.kind == ActivityKind.postEdited), isEmpty);
    });

    test('file → fileUploaded entry', () {
      final out = _compute(
        spaces: [_space('s1', name: 'Files')],
        filesBySpace: {
          's1': [_file('f1', name: 'photo.jpg')],
        },
      );
      expect(out, hasLength(1));
      expect(out.first.kind, ActivityKind.fileUploaded);
      expect(out.first.fileName, 'photo.jpg');
      expect(out.first.spaceName, 'Files');
    });

    test('sync push → syncPush entry', () {
      final out = _compute(
        syncLog: [
          _logEntry(
            action: SyncAction.push,
            configName: 'Backup',
            commitSha: 'abc123',
            commitUrl: 'https://github.com/o/r/commit/abc123',
            created: 1,
            updated: 2,
            deleted: 3,
          ),
        ],
      );
      expect(out, hasLength(1));
      expect(out.first.kind, ActivityKind.syncPush);
      expect(out.first.configName, 'Backup');
      expect(out.first.syncProviderEmoji, '🐙');
      expect(out.first.commitSha, 'abc123');
      expect(out.first.externalUrl, 'https://github.com/o/r/commit/abc123');
      expect(out.first.created, 1);
      expect(out.first.updated, 2);
      expect(out.first.deleted, 3);
      expect(out.first.syncSuccess, isTrue);
    });

    test('sync pull → syncPull entry', () {
      final out = _compute(
        syncLog: [
          _logEntry(action: SyncAction.pull, configName: 'Backup'),
        ],
      );
      expect(out.first.kind, ActivityKind.syncPull);
    });

    test('failed sync carries error and no URL', () {
      final out = _compute(
        syncLog: [
          _logEntry(
            action: SyncAction.push,
            configName: 'Backup',
            success: false,
            error: 'HTTP 500',
          ),
        ],
      );
      expect(out.first.syncSuccess, isFalse);
      expect(out.first.syncError, 'HTTP 500');
      expect(out.first.externalUrl, isNull);
    });

    test('sorted newest-first across kinds', () {
      final out = _compute(
        spaces: [_space('s1'), _space('s2')],
        postsBySpace: {
          's1': [_post('p1', createdAt: DateTime.utc(2025, 1, 1))],
          's2': [_post('p2', createdAt: DateTime.utc(2025, 2, 1))],
        },
        syncLog: [
          _logEntry(
              action: SyncAction.push, when: DateTime.utc(2025, 3, 1)),
        ],
      );
      expect(out[0].kind, ActivityKind.syncPush);
      expect(out[1].postId, 'p2');
      expect(out[2].postId, 'p1');
    });

    test('truncated to maxEntries', () {
      final posts = List.generate(
        10,
        (i) => _post('p$i', createdAt: DateTime.utc(2025, 1, 1, i)),
      );
      final out = _compute(
        spaces: [_space('s1')],
        postsBySpace: {'s1': posts},
        maxEntries: 3,
      );
      expect(out, hasLength(3));
      expect(out.map((e) => e.postId), ['p9', 'p8', 'p7']);
    });

    test('space icon propagated', () {
      final out = _compute(
        spaces: [_space('s1', icon: '🚀')],
        postsBySpace: {
          's1': [_post('p1')],
        },
      );
      expect(out.first.spaceIcon, '🚀');
    });

    test('post preview falls back to title', () {
      final out = _compute(
        spaces: [_space('s1')],
        postsBySpace: {
          's1': [_post('p1', kind: PostKind.bookmark, title: 'T')],
        },
      );
      expect(out.first.postPreview, 'T');
    });

    test('post preview falls back to url', () {
      final out = _compute(
        spaces: [_space('s1')],
        postsBySpace: {
          's1': [_post('p1', kind: PostKind.bookmark, url: 'https://x.com')],
        },
      );
      expect(out.first.postPreview, 'https://x.com');
    });

    test('bookmark carries postKindLabel "bookmark"', () {
      final out = _compute(
        spaces: [_space('s1')],
        postsBySpace: {
          's1': [_post('p1', kind: PostKind.bookmark, title: 'T')],
        },
      );
      expect(out.first.postKindLabel, 'bookmark');
    });
  });
}