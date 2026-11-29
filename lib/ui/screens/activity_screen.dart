import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../data/models.dart';
import '../../data/store.dart';
import '../../l10n/l10n.dart';
import '../../util/activity_log.dart';
import '../widgets/escape_back.dart';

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
                        _ActivityTile(entry: entries[i]),
                  ),
          );
        },
      ),
    );
  }
}

class _ActivityTile extends StatelessWidget {
  final ActivityEntry entry;
  const _ActivityTile({required this.entry});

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
    final String? subtitle;
    switch (entry.kind) {
      case ActivityKind.postCreated:
        final kindLabel = entry.postKindLabel == 'bookmark'
            ? l.activityKindBookmark
            : l.activityKindNote;
        icon = Icons.add_circle_outline;
        title = l.activityPostCreated(
            kindLabel, entry.spaceName ?? '');
        subtitle = entry.postPreview;
      case ActivityKind.postEdited:
        final kindLabel = entry.postKindLabel == 'bookmark'
            ? l.activityKindBookmark
            : l.activityKindNote;
        icon = Icons.edit_outlined;
        title = l.activityPostEdited(
            kindLabel, entry.spaceName ?? '');
        subtitle = entry.postPreview;
      case ActivityKind.fileUploaded:
        icon = Icons.file_upload_outlined;
        title = l.activityFileUploaded(
            entry.fileName ?? '', entry.spaceName ?? '');
        subtitle = null;
      case ActivityKind.syncCompleted:
        icon = Icons.sync;
        title = l.activitySyncCompleted(entry.configName ?? '');
        subtitle = null;
    }

    return ListTile(
      dense: true,
      leading: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 20),
          if (entry.spaceIcon != null) ...[
            const SizedBox(height: 2),
            Text(entry.spaceIcon!, style: const TextStyle(fontSize: 14)),
          ] else if (entry.syncProviderEmoji != null) ...[
            const SizedBox(height: 2),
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