import 'package:Cartoria/data/models.dart';
import 'package:Cartoria/data/sync/sync_config.dart';
import 'package:Cartoria/util/activity_log.dart';
import 'package:flutter_test/flutter_test.dart';

Space _space(String id, {String name = 'Space', String icon = '📓'}) =>
    Space(
      id: id,
      name: name,
      icon: icon,
      createdAt: DateTime.utc(2025),
    );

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

SyncConfig _config(
  String id, {
  String name = 'cfg',
  SyncProviderKind provider = SyncProviderKind.github,
  DateTime? lastSyncedAt,
}) =>
    SyncConfig(
      id: id,
      name: name,
      provider: provider,
      owner: 'o',
      repo: 'r',
      lastSyncedAt: lastSyncedAt,
    );

List<ActivityEntry> _compute({
  List<Space> spaces = const [],
  Map<String, List<Post>> postsBySpace = const {},
  Map<String, List<DriveFile>> filesBySpace = const {},
  List<SyncConfig> configs = const [],
  int maxEntries = 500,
}) =>
    computeActivityFromData(
      spaces: spaces,
      postsBySpace: postsBySpace,
      filesBySpace: filesBySpace,
      configs: configs,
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
        postsBySpace: {'s1': [_post('p1')]},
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
      // Newest first: the edit lands above the creation.
      expect(out[0].kind, ActivityKind.postEdited);
      expect(out[1].kind, ActivityKind.postCreated);
    });

    test('un-edited post → only postCreated', () {
      final out = _compute(
        spaces: [_space('s1')],
        postsBySpace: {'s1': [_post('p1')]},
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

    test('synced config → syncCompleted entry', () {
      final out = _compute(
        configs: [
          _config('c1',
              name: 'Backup', lastSyncedAt: DateTime.utc(2025, 1, 10)),
        ],
      );
      expect(out, hasLength(1));
      expect(out.first.kind, ActivityKind.syncCompleted);
      expect(out.first.configName, 'Backup');
      expect(out.first.syncProviderEmoji, '🐙');
    });

    test('unsynced config → no entry', () {
      final out = _compute(
        configs: [_config('c1')],
      );
      expect(out, isEmpty);
    });

    test('sorted newest-first', () {
      final out = _compute(
        spaces: [_space('s1'), _space('s2')],
        postsBySpace: {
          's1': [_post('p1', createdAt: DateTime.utc(2025, 1, 1))],
          's2': [_post('p2', createdAt: DateTime.utc(2025, 2, 1))],
        },
      );
      expect(out[0].postId, 'p2'); // newer
      expect(out[1].postId, 'p1'); // older
    });

    test('edited entry sorts by editedAt, not createdAt', () {
      final out = _compute(
        spaces: [_space('s1')],
        postsBySpace: {
          's1': [
            _post('old',
                createdAt: DateTime.utc(2025, 1, 1),
                editedAt: DateTime.utc(2025, 12, 1)),
            _post('new', createdAt: DateTime.utc(2025, 6, 1)),
          ],
        },
      );
      // The edit (Dec) beats the fresh post (Jun).
      expect(out.first.kind, ActivityKind.postEdited);
      expect(out.first.postId, 'old');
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
      // Newest three: p9, p8, p7.
      expect(out.map((e) => e.postId), ['p9', 'p8', 'p7']);
    });

    test('space icon propagated to entry', () {
      final out = _compute(
        spaces: [_space('s1', icon: '🚀')],
        postsBySpace: {'s1': [_post('p1')]},
      );
      expect(out.first.spaceIcon, '🚀');
    });

    test('post preview falls back to title when body is empty', () {
      final out = _compute(
        spaces: [_space('s1')],
        postsBySpace: {
          's1': [
            _post('p1',
                kind: PostKind.bookmark, title: 'A Site'),
          ],
        },
      );
      expect(out.first.postPreview, 'A Site');
    });

    test('post preview falls back to url when title and body are empty', () {
      final out = _compute(
        spaces: [_space('s1')],
        postsBySpace: {
          's1': [
            _post('p1', kind: PostKind.bookmark, url: 'https://x.com'),
          ],
        },
      );
      expect(out.first.postPreview, 'https://x.com');
    });

    test('bookmark entries carry postKindLabel "bookmark"', () {
      final out = _compute(
        spaces: [_space('s1')],
        postsBySpace: {
          's1': [
            _post('p1', kind: PostKind.bookmark, title: 'T'),
          ],
        },
      );
      expect(out.first.postKindLabel, 'bookmark');
    });

    test('gitlab config emoji is 🦊', () {
      final out = _compute(
        configs: [
          _config('c1',
              provider: SyncProviderKind.gitlab,
              lastSyncedAt: DateTime.utc(2025)),
        ],
      );
      expect(out.first.syncProviderEmoji, '🦊');
    });
  });
}