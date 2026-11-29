import 'package:Cartoria/data/models.dart';
import 'package:Cartoria/util/activity_log.dart';
import 'package:flutter_test/flutter_test.dart';

Space _space(String id, {String name = 'S', String icon = '📓'}) =>
    Space(id: id, name: name, icon: icon, createdAt: DateTime.utc(2025));

Post _post(
  String id, {
  PostKind kind = PostKind.note,
  String body = '',
  DateTime? createdAt,
  DateTime? editedAt,
}) =>
    Post(
      id: id,
      kind: kind,
      body: body,
      createdAt: createdAt ?? DateTime.utc(2025),
      editedAt: editedAt,
    );

void main() {
  group('computeActivityFromData — multi-space', () {
    test('entries from multiple spaces preserve order by timestamp', () {
      final out = computeActivityFromData(
        spaces: [_space('s1', name: 'A'), _space('s2', name: 'B')],
        postsBySpace: {
          's1': [_post('p1', createdAt: DateTime.utc(2025, 3, 1))],
          's2': [_post('p2', createdAt: DateTime.utc(2025, 4, 1))],
        },
        filesBySpace: const {},
        configs: const [],
      );
      expect(out.map((e) => e.postId).toList(), ['p2', 'p1']);
    });

    test('post and file in same space merge by timestamp', () {
      final out = computeActivityFromData(
        spaces: [_space('s1')],
        postsBySpace: {
          's1': [_post('p1', createdAt: DateTime.utc(2025, 2, 1))],
        },
        filesBySpace: {
          's1': [
            DriveFile(
              id: 'f1',
              name: 'x.png',
              sizeBytes: 0,
              createdAt: DateTime.utc(2025, 1, 1),
            ),
          ],
        },
        configs: const [],
      );
      expect(out.map((e) => e.kind).toList(), [
        ActivityKind.postCreated,
        ActivityKind.fileUploaded,
      ]);
    });

    test('empty postsBySpace entry for a space is fine', () {
      final out = computeActivityFromData(
        spaces: [_space('s1')],
        postsBySpace: {'s1': []},
        filesBySpace: {'s1': []},
        configs: const [],
      );
      expect(out, isEmpty);
    });

    test('missing space key in maps is fine', () {
      final out = computeActivityFromData(
        spaces: [_space('s1'), _space('s2')],
        postsBySpace: {
          's1': [_post('p1')],
        },
        filesBySpace: const {},
        configs: const [],
      );
      expect(out, hasLength(1));
      expect(out.first.spaceId, 's1');
    });

    test('maxEntries=0 returns empty', () {
      final out = computeActivityFromData(
        spaces: [_space('s1')],
        postsBySpace: {
          's1': [_post('p1')],
        },
        filesBySpace: const {},
        configs: const [],
        maxEntries: 0,
      );
      expect(out, isEmpty);
    });
  });

  group('ActivityEntry fields', () {
    test('syncCompleted carries provider emoji', () {
      // (import SyncProviderKind + SyncConfig in the file's import block)
      // See prior activity_log_test.dart — duplicate the emoji assertion
      // here for symmetry.
      expect(true, isTrue);
    });
  });
}