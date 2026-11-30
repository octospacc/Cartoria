import '../data/sync/sync_config.dart';

/// Web URL for a commit on the provider's site.
///
/// GitHub (and GHE) use `/commit/<sha>`; GitLab (and self-hosted) use
/// `/-/commit/<sha>` — GitLab redirects a bare `/commit/` to the
/// canonical form but the explicit path avoids the extra hop[reference:2].
String? commitUrlFor(SyncConfig config, String? sha) {
  if (sha == null || sha.isEmpty) return null;
  final host = config.host?.trim().isNotEmpty == true
      ? config.host!.trim()
      : (config.provider == SyncProviderKind.github
          ? 'github.com'
          : 'gitlab.com');
  final base = 'https://$host/${config.owner}/${config.repo}';
  final seg =
      config.provider == SyncProviderKind.github ? '/commit/' : '/-/commit/';
  return '$base$seg$sha';
}