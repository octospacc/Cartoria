import 'package:fs_shim/fs_shim.dart';
import 'package:path/path.dart' as p;

import '../../util/fs_walk.dart';
import '../models.dart';

class SpaceStats {
  final int totalPosts;
  final int notes;
  final int bookmarks;
  final int replies;

  /// Posts in this space whose `quotedPostId` is set.
  final int postsQuoting;

  /// Distinct posts in this space that at least one other post quotes —
  /// in this space or in any other. Requires the caller to pass the
  /// cross-space quoting posts.
  final int postsQuoted;

  final int files;
  final int storageBytes;

  const SpaceStats({
    required this.totalPosts,
    required this.notes,
    required this.bookmarks,
    required this.replies,
    required this.postsQuoting,
    required this.postsQuoted,
    required this.files,
    required this.storageBytes,
  });
}

/// Computes counts + on-disk size for a space.
///
/// Accepts posts/files from the caller (the [VaultStore] facade owns the
/// cache) and only walks the filesystem for the storage figure. Walk the
/// filesystem lazily — call this from a `FutureBuilder`, not on every
/// rebuild.
class SpaceStatsCalculator {
  final FileSystem fs;
  final String vaultPath;

  const SpaceStatsCalculator({required this.fs, required this.vaultPath});

  Future<SpaceStats> compute(
    String spaceId, {
    required List<Post> posts,
    required List<DriveFile> files,
    List<Post> externalQuotingPosts = const [],
  }) async {
    int notes = 0;
    int bookmarks = 0;
    int replies = 0;
    int postsQuoting = 0;
    for (final p in posts) {
      if (p.parentId != null) replies++;
      if (p.kind == PostKind.bookmark) {
        bookmarks++;
      } else {
        notes++;
      }
      if (p.quotedPostId != null) postsQuoting++;
    }

    // Targets quoted from anywhere, intersected with this space's posts.
    final quotedTargets = <String>{
      for (final p in posts)
        if (p.quotedPostId != null) p.quotedPostId!,
      for (final p in externalQuotingPosts)
        if (p.quotedPostId != null) p.quotedPostId!,
    };
    final idsHere = {for (final p in posts) p.id};
    final postsQuoted = quotedTargets.where(idsHere.contains).length;

    int storageBytes = 0;
    try {
      final allFiles =
          await walkFiles(fs.directory(p.join(vaultPath, spaceId)));
      for (final f in allFiles) {
        try {
          storageBytes += (await f.stat()).size;
        } catch (_) {
          // A single unreadable file shouldn't fail the whole stat.
        }
      }
    } catch (_) {
      // A missing space dir also shouldn't fail — the caller may be
      // rendering the dialog just as the space is being deleted.
    }

    return SpaceStats(
      totalPosts: posts.length,
      notes: notes,
      bookmarks: bookmarks,
      replies: replies,
      postsQuoting: postsQuoting,
      postsQuoted: postsQuoted,
      files: files.length,
      storageBytes: storageBytes,
    );
  }
}