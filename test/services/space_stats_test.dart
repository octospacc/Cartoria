import 'dart:typed_data';

import 'package:Cartoria/data/models.dart';
import 'package:Cartoria/data/services/space_stats.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fs_shim/fs_memory.dart' as fs_mem;

Post _post({
  String id = 'p1',
  String? parentId,
  PostKind kind = PostKind.note,
  String? quotedPostId,
}) =>
    Post(
      id: id,
      kind: kind,
      body: '',
      parentId: parentId,
      quotedPostId: quotedPostId,
      createdAt: DateTime.utc(2025),
    );

DriveFile _file(String id) => DriveFile(
      id: id,
      name: 'f.bin',
      sizeBytes: 0,
      createdAt: DateTime.utc(2025),
    );

void main() {
  final fs = fs_mem.fileSystemMemory;
  const vaultPath = '/vault';
  final calc = SpaceStatsCalculator(fs: fs, vaultPath: vaultPath);

  setUp(() async {
    try {
      if (await fs.directory(vaultPath).exists()) {
        await fs.directory(vaultPath).delete(recursive: true);
      }
    } catch (_) {}
    await fs.directory(vaultPath).create(recursive: true);
  });

  group('counts', () {
    test('empty space', () async {
      final s = await calc.compute('s1', posts: const [], files: const []);
      expect(s.totalPosts, 0);
      expect(s.notes, 0);
      expect(s.bookmarks, 0);
      expect(s.replies, 0);
      expect(s.postsQuoting, 0);
      expect(s.postsQuoted, 0);
      expect(s.files, 0);
    });

    test('notes vs bookmarks', () async {
      final s = await calc.compute(
        's1',
        posts: [
          _post(id: 'a'),
          _post(id: 'b', kind: PostKind.bookmark),
          _post(id: 'c', kind: PostKind.bookmark),
        ],
        files: const [],
      );
      expect(s.totalPosts, 3);
      expect(s.notes, 1);
      expect(s.bookmarks, 2);
    });

    test('replies counted by parentId regardless of kind', () async {
      final s = await calc.compute(
        's1',
        posts: [
          _post(id: 'a'),
          _post(id: 'b', parentId: 'a'),
          _post(id: 'c', parentId: 'a', kind: PostKind.bookmark),
        ],
        files: const [],
      );
      expect(s.replies, 2);
    });

    test('files counted', () async {
      final s = await calc.compute(
        's1',
        posts: const [],
        files: [_file('f1'), _file('f2')],
      );
      expect(s.files, 2);
    });
  });

  group('quote metrics', () {
    test('postsQuoting counts posts with a quotedPostId', () async {
      final s = await calc.compute(
        's1',
        posts: [
          _post(id: 'a'),
          _post(id: 'b', quotedPostId: 'a'),
          _post(id: 'c', quotedPostId: 'x'), // cross-space target
        ],
        files: const [],
      );
      expect(s.postsQuoting, 2);
    });

    test('postsQuoted counts distinct in-space targets', () async {
      final s = await calc.compute(
        's1',
        posts: [
          _post(id: 'a'),
          _post(id: 'b'),
          _post(id: 'c', quotedPostId: 'a'),
          _post(id: 'd', quotedPostId: 'a'),
          _post(id: 'e', quotedPostId: 'b'),
        ],
        files: const [],
      );
      expect(s.postsQuoted, 2); // a and b
    });

    test('externalQuotingPosts contribute to postsQuoted', () async {
      final s = await calc.compute(
        's1',
        posts: [_post(id: 'a')],
        files: const [],
        externalQuotingPosts: [
          _post(id: 'x', quotedPostId: 'a'), // from another space
        ],
      );
      expect(s.postsQuoted, 1);
    });

    test('cross-space target not counted as quoted in this space', () async {
      final s = await calc.compute(
        's1',
        posts: [
          _post(id: 'a'),
          _post(id: 'b', quotedPostId: 'not-in-this-space'),
        ],
        files: const [],
      );
      expect(s.postsQuoting, 1);
      expect(s.postsQuoted, 0);
    });
  });

  group('storage bytes', () {
    test('sums file sizes in the space directory', () async {
      await fs.directory('$vaultPath/s1').create(recursive: true);
      await fs
          .file('$vaultPath/s1/x.bin')
          .writeAsBytes(Uint8List.fromList(List.filled(100, 0)));
      await fs
          .file('$vaultPath/s1/y.bin')
          .writeAsBytes(Uint8List.fromList(List.filled(50, 0)));

      final s = await calc.compute('s1', posts: const [], files: const []);
      expect(s.storageBytes, 150);
    });

    test('missing space directory → 0 bytes, no throw', () async {
      final s = await calc.compute('missing', posts: const [], files: const []);
      expect(s.storageBytes, 0);
    });
  });
}