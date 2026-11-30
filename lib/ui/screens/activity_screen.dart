import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../data/models.dart';
import '../../data/store.dart';
import '../../l10n/l10n.dart';
import '../../util/activity_log.dart';
import '../widgets/escape_back.dart';
import '../../../ui/screens/drive/file_viewer.dart';
import '../../../ui/screens/space_feed.dart';

class ActivityScreen extends StatelessWidget {
  final VaultStore store;
  const ActivityScreen({super.key, required this.store});

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    return EscapeBack(
      child: AnimatedBuilder(
        animation: store,
        builder: (context, _) {
          final entries = computeActivity(store);
          return Scaffold(
            appBar: AppBar(title: Text(l.activityTitle)),
            body: entries.isEmpty
                ? Center(
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Text(
                        l.activityEmpty,
                        textAlign: TextAlign.center,
                        style: Theme.of(context).textTheme.bodyMedium,
                      ),
                    ),
                  )
                : ListView.separated(
                    itemCount: entries.length,
                    separatorBuilder: (_, __) => const Divider(height: 1),
                    itemBuilder: (context, i) =>
                        _ActivityTile(entry: entries[i], store: store),
                  ),
          );
        },
      ),
    );
  }
}

class _ActivityTile extends StatelessWidget {
  final ActivityEntry entry;
  final VaultStore store;
  const _ActivityTile({required this.entry, required this.store});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final l = context.l10n;
    final locale = Localizations.localeOf(context).toLanguageTag();
    final dateFmt = DateFormat.MMMd(locale);
    final timeFmt = DateFormat.Hm(locale);
    final dateLabel = '${dateFmt.format(entry.when.toLocal())} '
        '${timeFmt.format(entry.when.toLocal())}';

    final IconData icon;
    final String title;
    String? subtitle;
    switch (entry.kind) {
      case ActivityKind.postCreated:
        final kindLabel = entry.postKindLabel == 'bookmark'
            ? l.activityKindBookmark
            : l.activityKindNote;
        icon = Icons.add_circle_outline;
        title = l.activityPostCreated(kindLabel, entry.spaceName ?? '');
        subtitle = entry.postPreview;
      case ActivityKind.postEdited:
        final kindLabel = entry.postKindLabel == 'bookmark'
            ? l.activityKindBookmark
            : l.activityKindNote;
        icon = Icons.edit_outlined;
        title = l.activityPostEdited(kindLabel, entry.spaceName ?? '');
        subtitle = entry.postPreview;
      case ActivityKind.fileUploaded:
        icon = Icons.file_upload_outlined;
        title = l.activityFileUploaded(
            entry.fileName ?? '', entry.spaceName ?? '');
        subtitle = null;
      case ActivityKind.syncPush:
      case ActivityKind.syncPull:
        final isPush = entry.kind == ActivityKind.syncPush;
        icon = isPush ? Icons.cloud_upload : Icons.cloud_download;
        if (entry.syncSuccess) {
          title = isPush
              ? l.activitySyncPushDone(entry.configName ?? '')
              : l.activitySyncPullDone(entry.configName ?? '');
          final bits = <String>[
            if (entry.created > 0) l.activityCreatedN(entry.created),
            if (entry.updated > 0) l.activityUpdatedN(entry.updated),
            if (entry.deleted > 0) l.activityDeletedN(entry.deleted),
            if (entry.offloaded > 0) l.activityOffloadedN(entry.offloaded),
            if (entry.commitSha != null && entry.commitSha!.isNotEmpty)
              '${entry.commitSha!.substring(0, 7)}…',
          ];
          subtitle = bits.join(' · ');
        } else {
          title = isPush
              ? l.activitySyncPushFailed(entry.configName ?? '')
              : l.activitySyncPullFailed(entry.configName ?? '');
          subtitle = entry.syncError;
        }
    }

    // ---- clickable targets -------------------------------------------------
    VoidCallback? onTap;
    if (entry.externalUrl != null) {
      onTap = () async {
        final uri = Uri.tryParse(entry.externalUrl!);
        if (uri == null) return;
        try {
          await launchUrl(uri, mode: LaunchMode.externalApplication);
        } catch (e) {
          debugPrint('Could not open $uri: $e');
        }
      };
    } else if (entry.postId != null) {
      onTap = () {
        // Navigate to the post's space and scroll to the post.
        final space = store.spaceById(entry.spaceId!);
        if (space != null) {
          Navigator.push(
            context,
            MaterialPageRoute(
              builder: (_) => SpaceFeedScreen(
                store: store,
                space: space,
                initialPostId: entry.postId,
              ),
            ),
          );
        }
      };
    } else if (entry.fileName != null) {
      onTap = () {
        // Open the drive of the space that contains the file.
        final space = store.spaceById(entry.spaceId!);
        if (space != null) {
          final file = store
              .filesForSpace(space.id)
              .firstWhere((f) => f.name == entry.fileName);
          Navigator.push(
            context,
            MaterialPageRoute(
              builder: (_) => FileViewerScreen(
                store: store,
                space: space,
                file: file,
              ),
            ),
          );
        }
      };
    }

    // -----------------------------------------------------------------------
    return ListTile(
      dense: true,
      onTap: onTap,
      leading: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 20),
          if (entry.spaceIcon != null) ...[
            const SizedBox(width: 2),
            Text(entry.spaceIcon!, style: const TextStyle(fontSize: 14)),
          ] else if (entry.syncProviderEmoji != null) ...[
            const SizedBox(width: 2),
            Text(entry.syncProviderEmoji!,
                style: const TextStyle(fontSize: 14)),
          ],
        ],
      ),
      title: Text(title, maxLines: 2, overflow: TextOverflow.ellipsis),
      subtitle: subtitle != null && subtitle.isNotEmpty
          ? Text(subtitle,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.bodySmall)
          : null,
      trailing: Text(
        dateLabel,
        style: theme.textTheme.bodySmall?.copyWith(
          color: theme.colorScheme.onSurfaceVariant,
        ),
      ),
    );
  }
}
