import '../data/models.dart';
import '../data/store.dart';
import '../data/sync/sync_config.dart';

enum ActivityKind { postCreated, postEdited, fileUploaded, syncCompleted }

class ActivityEntry {
  final ActivityKind kind;
  final DateTime when;
  final String? spaceId;
  final String? spaceName;
  final String? spaceIcon;
  final String? postKindLabel; // "note"/"bookmark" — resolved by UI
  final String? postPreview;
  final String? postId;
  final String? fileName;
  final String? configName;
  final String? syncProviderEmoji;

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
  });
}

/// Computes a derived activity feed from existing store data.
///
/// Stateless: nothing is persisted. Every call recalculates from the
/// current in-memory cache. Sorted newest-first and truncated to a
/// fixed maximum so a large vault doesn't produce a multi-thousand-item
/// list. Intended for debugging ("what happened, in what order") rather
/// than as an audit trail.
/// Pure version of [computeActivity]. Takes raw lists instead of a
/// [VaultStore] so it can be unit-tested without a store.
List<ActivityEntry> computeActivityFromData({
  required List<Space> spaces,
  required Map<String, List<Post>> postsBySpace,
  required Map<String, List<DriveFile>> filesBySpace,
  required List<SyncConfig> configs,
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

  for (final config in configs) {
    if (config.lastSyncedAt != null) {
      out.add(ActivityEntry(
        kind: ActivityKind.syncCompleted,
        when: config.lastSyncedAt!,
        configName: config.name,
        syncProviderEmoji: config.provider.emoji,
      ));
    }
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
    configs: store.syncConfigs,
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