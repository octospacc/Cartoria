import '../data/models.dart';
import '../data/store.dart';
import '../data/sync/sync_config.dart';
import '../data/sync/sync_log.dart';

enum ActivityKind {
  postCreated,
  postEdited,
  fileUploaded,
  syncPush,
  syncPull,
}

class ActivityEntry {
  final ActivityKind kind;
  final DateTime when;
  final String? spaceId;
  final String? spaceName;
  final String? spaceIcon;
  final String? postKindLabel;
  final String? postPreview;
  final String? postId;
  final String? fileName;
  final String? configName;
  final String? syncProviderEmoji;
  final String? commitSha;
  final String? externalUrl;
  final int created;
  final int updated;
  final int deleted;
  final int offloaded;
  final bool syncSuccess;
  final String? syncError;

  const ActivityEntry({
    required this.kind,
    required this.when,
    this.spaceId,
    this.spaceName,
    this.spaceIcon,
    this.postKindLabel,
    this.postPreview,
    this.postId,
    this.fileName,
    this.configName,
    this.syncProviderEmoji,
    this.commitSha,
    this.externalUrl,
    this.created = 0,
    this.updated = 0,
    this.deleted = 0,
    this.offloaded = 0,
    this.syncSuccess = true,
    this.syncError,
  });
}

/// Pure version of [computeActivity]. Takes raw lists instead of a
/// [VaultStore] so it can be unit-tested without a store.
List<ActivityEntry> computeActivityFromData({
  required List<Space> spaces,
  required Map<String, List<Post>> postsBySpace,
  required Map<String, List<DriveFile>> filesBySpace,
  required List<SyncLogEntry> syncLog,
  int maxEntries = 500,
}) {
  final out = <ActivityEntry>[];

  for (final space in spaces) {
    for (final post in postsBySpace[space.id] ?? const <Post>[]) {
      out.add(ActivityEntry(
        kind: ActivityKind.postCreated,
        when: post.createdAt,
        spaceId: space.id,
        spaceName: space.name,
        spaceIcon: space.icon,
        postKindLabel: post.kind.name,
        postPreview: _previewOf(post),
        postId: post.id,
      ));
      if (post.editedAt != null) {
        out.add(ActivityEntry(
          kind: ActivityKind.postEdited,
          when: post.editedAt!,
          spaceId: space.id,
          spaceName: space.name,
          spaceIcon: space.icon,
          postKindLabel: post.kind.name,
          postPreview: _previewOf(post),
          postId: post.id,
        ));
      }
    }
    for (final file in filesBySpace[space.id] ?? const <DriveFile>[]) {
      out.add(ActivityEntry(
        kind: ActivityKind.fileUploaded,
        when: file.createdAt,
        spaceId: space.id,
        spaceName: space.name,
        spaceIcon: space.icon,
        fileName: file.name,
      ));
    }
  }

  for (final entry in syncLog) {
    out.add(ActivityEntry(
      kind: entry.action == SyncAction.push
          ? ActivityKind.syncPush
          : ActivityKind.syncPull,
      when: entry.when,
      configName: entry.configName,
      syncProviderEmoji: entry.providerEmoji,
      commitSha: entry.commitSha,
      externalUrl: entry.commitUrl,
      created: entry.created,
      updated: entry.updated,
      deleted: entry.deleted,
      offloaded: entry.offloaded,
      syncSuccess: entry.success,
      syncError: entry.error,
    ));
  }

  out.sort((a, b) => b.when.compareTo(a.when));
  if (out.length > maxEntries) {
    return out.sublist(0, maxEntries);
  }
  return out;
}

List<ActivityEntry> computeActivity(
  VaultStore store, {
  int maxEntries = 500,
}) {
  return computeActivityFromData(
    spaces: store.spaces,
    postsBySpace: {
      for (final s in store.spaces) s.id: store.postsForSpace(s.id),
    },
    filesBySpace: {
      for (final s in store.spaces) s.id: store.filesForSpace(s.id),
    },
    syncLog: store.syncLog,
    maxEntries: maxEntries,
  );
}

String _previewOf(Post p) {
  if (p.plaintext.isNotEmpty) {
    final t = p.plaintext;
    return t.length > 80 ? '${t.substring(0, 80)}…' : t;
  }
  if (p.title != null && p.title!.isNotEmpty) return p.title!;
  if (p.url != null && p.url!.isNotEmpty) return p.url!;
  return '';
}