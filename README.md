# Cartoria

**A personal archive for notes, bookmarks, and files.**

- **Webapp available: https://hub.octt.eu.org/Cartoria/**
- Latest built releases: https://gitlab.com/octospacc/Cartoria/-/releases/permalink/latest/

<table><tr>
<td><a href="https://gitlab.com/octospacc/Cartoria"><b>GitLab.com</b></a></td>
<td><a href="https://github.com/octospacc/Cartoria">GitHub</a></td>
</tr></table>

Cartoria is a local-first, git-backed personal archive. Everything you write lives as plain HTML and JSON files on your own device — no account, no server, no lock-in. Optional sync to GitHub or GitLab gives you backup, multi-device access, and a browsable history of every change you've ever made.

![](./screenshots/space_feed.jpg)

## What it does

- **Organize into spaces** — separate containers for different topics. Each space holds its own notes, bookmarks, replies, and file attachments.
- **Write notes and save links** — two content types in one feed. Notes are plain text with optional markdown-ish formatting. Bookmarks capture a URL, title, description, and thumbnail from Open Graph metadata.
- **Reply and quote** — thread conversations. Replies nest under their parent with a collapsible preview. Quotes render as inner cards with a reference back to the source post.
- **Attach any file** — images, videos, audio, PDFs, source code. Attachments preview inline; anything else shows as a file row.
- **Import what you already have** — Firefox/Chrome/Safari/Raindrop bookmark HTML exports, Bluesky ATProto CAR archive dumps, and Cartoria's own space zips. All three routes preserve what can be preserved.
- **Trigger webhooks on any post** — HTTP actions fired when a post is created or edited, with a small templating engine for building the request. Telegram reposts, Discord notifications, arbitrary API integrations.
- **Sync to your own git repo** — one or more remotes, per-space scope, offload unused media to save space, restore on demand.
- **Portable, transparent data** — HTML, JSON, and binary files in a directory. `cat` a post, diff a space, open the whole vault in your editor.
- **Write with formatting** — a rich-text composer with bold, italic, underline, strikethrough, inline code, headings, numbered and bullet lists, checkbox lists, text colour, and background colour. Plain-text mode remains available from Settings for quick posts.
- **Multi-language interface** — English and Italian, switchable in Settings. The chosen language also drives spell check in the composer.
- **Cross-space quoting** — quote a post from one space into another. The quote card carries its cross-space origin, and following it navigates back to the source.
- **Activity log** — a derived feed of everything that happened in the vault (posts created, edits, uploads, syncs), newest-first. Useful for debugging "what order did things happen in".
- **Copy to clipboard with fidelity** — copy selected posts as plain text, with dates, or as rich HTML including embedded image attachments. Images can also be copied directly from the file viewer.
- **Advanced field editor** — reopen any post's "Advanced fields…" to reparent a reply, retarget a quote, or adjust its creation timestamp, with validation against cycles and dangling references.

## Platform support

| Platform | Status |
|---|---|
| macOS | Full support |
| Windows | Full support |
| Linux | Full support |
| iOS | Full support |
| Android | Full support |
| Web (Chrome, Firefox, Safari) | Supported with caveats — see [Web limitations](#web-limitations) |

## Concepts

| Term | Meaning |
|---|---|
| **Vault** | The entire archive on this device. One per install, backed by one or more sync remotes. |
| **Space** | A themed container for related posts and files. The unit of navigation and export. |
| **Entry** | One post — note, bookmark, or reply. Stored as `<uuid>.html` with a JSON frontmatter block. |
| **Drive** | A space's file collection. Blobs stored alongside metadata, referenced by post attachments. |
| **Hook** | A configured HTTP action triggered by post events. |
| **Sync config** | A single GitHub or GitLab remote with its own scope and settings. |
| **Offloading** | Removing drive blobs from local disk while keeping their metadata. Files fetch on demand from the sync remote. |

## How data is stored

The vault is a plain directory. Every file is human-readable (except drive blobs) and git-friendly.

```
<app-support>/vault/                 ← the vault (per-app-support-dir)
├── settings.json                    ← app preferences (retention, onboarding)
├── sync.json                        ← sync configs (never includes tokens)
└── <space-id>/                      ← one directory per space (UUIDv7)
    ├── space.json                   ← space metadata (name, icon, created)
    ├── entries/
    │   └── <entry-id>.html          ← post body + frontmatter
    ├── drive/
    │   └── <file-id>.<ext>          ← file blobs
    └── drive_meta.json              ← drive file names and timestamps
```

A single entry file looks like:

```html
<!---
{
  "id": "01ja1b2c0-86ca-7457-b9c4-baa15ae069ef",
  "kind": "bookmark",
  "created": "2026-11-08T15:30:00.000Z",
  "url": "https://example.com/article",
  "title": "How to do things",
  "tags": ["read", "tech"],
  "files": ["01ja1bb05-a278-77e9-a8e5-9c0b7f4ddbb9"]
}
--->

<p>Read this article on <a href="https://example.com/article">example.com/article</a>.</p>
```

Every field is meaningful on its own. The frontmatter is valid JSON. The body is plain HTML. Nothing is encoded.

## Getting started

### Prerequisites

- Flutter 3.22 or newer
- For desktop: platform-specific toolchains (Xcode for macOS/iOS, Visual Studio for Windows, GTK for Linux)
- For Android: Android SDK with `compileSdk 34+`
- For web: no additional setup

### Build

```bash
flutter pub get
flutter run -d macos          # or: windows, linux, chrome, ios, android
```

### Release builds

```bash
flutter build macos --release
flutter build windows --release
flutter build linux --release
flutter build apk --release
flutter build ios --release
flutter build web --release
```

For the web target, `--wasm` produces a significantly faster build (2–4× faster execution, smoother scrolling) with automatic fallback to the JavaScript build on browsers without WebAssembly GC support:

```bash
flutter build web --wasm
```

## Importing existing archives

Three import formats are supported. All of them can be reached from the spaces list (top-right icon) or from inside an existing space's overflow menu.

### HTML bookmarks

Netscape-format bookmark exports from Firefox, Chrome, Safari, Raindrop.io, Edge, or any other manager. Folder structure becomes tags. The `ADD_DATE` field is preserved as `createdAt` so backdated imports sort correctly. Duplicate URLs (matching existing bookmarks) are skipped.

### Bluesky CAR exports

Full `app.bsky.feed.post` records from an ATProto repository export, including:
- Reply threading (reconstructed from `reply.parent.uri` and `reply.root.uri`)
- Quote posts (external quotes preserved as semantic `<blockquote>`; own-repo quotes as `quotedPostId` references)
- Image and video attachments (downloaded to the space's drive)
- Link card metadata (URL, title, description, thumbnail)
- Rich-text facets (links expanded, mentions and hashtags preserved as plaintext)

A separate Python script in the repository handles the CAR-to-zip conversion; see `tool/bsky2vault.py` for details.

### Space zips

Cartoria's own export format. Can be imported as a new space (all data preserved) or merged into an existing space (ID-based dedupe, URL-based dedupe for bookmarks, reply chains preserved).

Export modes:
- **Full** — every file including offloaded media re-downloaded from the sync remote
- **On-disk only** — only files currently on this device; references preserved so re-import can fill in missing blobs later
- **Without media** — text only; smallest export, every file appears as missing until restored

## Sync

Sync uses the git forge APIs (GitHub, GitLab, or self-hosted instances) to keep a vault backed up and up to date across devices.

### Configuration

Open the sync screen from the spaces list. Each config specifies:

- **Provider** — GitHub or GitLab, optionally with a custom hostname
- **Owner / repo / branch** — where the data lives
- **Scope** — all spaces, or a specific set
- **Primary flag** — exactly one config is primary; it additionally backs up vault-level data (hooks)
- **Retention** — how many files to keep locally (offloads the rest)

Tokens are stored outside the vault in the OS app-support directory, never synced, never exported.

### What syncs and what doesn't

Synced: spaces, entries, drive blobs, drive metadata, hooks, space metadata.
Not synced: sync configuration itself, tokens, app settings, pre-pull backups.

### Offloading

When retention is set on a sync config, only the N most recent files per space remain on disk. Older files are recorded as "offloaded" and removed from local storage; their bytes fetch on demand from the sync remote when the user opens them. Thumbnails cache separately so the drive view stays fast.

### Pre-pull backups

Before every pull, a snapshot of the current vault is written to the app-support directory (desktop) or the in-browser virtual filesystem (web). Retention is configurable (default 10 desktop, 3 web, 0 disables). Backups can be exported individually for off-device storage; restoring requires manual unzipping over the vault (an in-app restore feature is planned).

### Remote space icons

The "Load remote spaces" list in the sync config editor shows each remote space's emoji alongside its name, fetched from the remote `space.json`. When the metadata isn't reachable (permissions, malformed file), the space ID is shown in a monospace fallback.

## Hooks

Hooks fire HTTP requests on post create or edit. They support:

- **Filters** — space, post kind (note/bookmark), and tag matching
- **Rules** — first matching rule fires; unmatched rules are skipped, allowing one hook to dispatch to different endpoints based on post content
- **Templates** — `{{post.title}}`, `{{vars.bot_token}}`, `{{previous.telegram.json.result.message_id}}`, and more
- **Variables** — named constants shared across rules within a hook
- **Multipart requests** — file uploads from the space's drive, with repeated parts for uploads that scale with post attachments
- **Conditions** — a small expression language on each rule (`post.files.length == 0 && vars.mode == "prod"`)
- **Retries** — a "Retry" button in the hook status dialog, plus automatic retry on transient network failures

### Example: Telegram repost

Two hooks handle the full lifecycle — one to send on create, one to edit the existing message on update:

**Hook A (`tg_send`)** — triggers on create
- Variables: `bot_token`, `chat_id`
- Rule 1: no files → `sendMessage` with `{{post.title || post.body || post.url}}`
- Rule 2: one image → `sendPhoto` with the file attached
- Rule 3: 2–10 images/videos → `sendMediaGroup` as an album
- Rule 4: other → `sendDocument`

**Hook B (`tg_edit`)** — triggers on edit
- Reuses the message ID stored by Hook A: `{{previous.tg_send.json.result.message_id}}`
- Calls `editMessageText` or `editMessageCaption` depending on whether the post has media

Templates, JSON, and manual retries all live in the hook editor. See the hooks section of the app for the full expression reference.

## Web limitations

The web build is fully functional but constrained by browser storage quotas:

- **iOS Safari** caps per-origin storage at ~50 MB and per-tab memory at 200–450 MB. A vault with hundreds of media files needs offloading configured to stay within this budget. The retention setting on sync configs exists primarily for this.
- **PWA splash screen** is fixed to the manifest colors — it cannot follow the system's dark mode setting. This is a Web App Manifest limitation, not a Cartoria one.
- **Browser cleaning tools** can wipe the entire vault (IndexedDB + localStorage). Sync is the only durable protection against this.

Desktop builds have no such limits; a desktop vault can hold gigabytes of attachments comfortably.

## Static site generation

`tool/static_site.py` converts a vault (or a single space directory) into a browsable static site — one HTML page per post, plus per-space and top-level indexes, with the space's drive folder copied alongside.

```bash
python3 tool/static_site.py /path/to/vault ./site
```

## Design notes

### Why plaintext files

A personal archive should outlive the app. If Cartoria disappears tomorrow, a user should still be able to read their notes, recover their bookmarks, and access their files. HTML, JSON, and binary blobs in a directory are the lowest-common-denominator format that any text editor and any future tool can read. Everything from the sync protocol to the export format to the backup system is designed around this invariant.

### Why git for sync

Git provides content-addressed storage, atomic commits, infinite free hosting (via forges), full history, and bidirectional sync — for free. It's also inspectable: a user can `git log` their vault, `git diff` two versions of a note, and `git clone` their data without ever opening the app.

### Why the folder is named `entries/` but the type is `Post`

"Post" is technically accurate — a note is a post, a bookmark is a post, a reply is a post. But the on-disk folder says `entries/` because the UI never says "post". The folder is visible on git; the type is not.

### Why UUIDv7 for IDs

Time-ordered, so directory listings and DB indexes naturally reflect chronological order. Also monotonic within a millisecond under most conditions, which means generated post IDs match the order they were created. Compatible with the same UUIDs generated by the importer.

### Rich text editor

The composer offers a WYSIWYG toolbar (bold, italic, underline, strikethrough, inline code, headings, numbered and bullet lists, checklist, text and background colour). Posts save as HTML; loading a post back into the editor round-trips all of these formats, including inline `<code>` tags.

Rich mode can be toggled off in Settings → Editor for users who prefer plain text; a warning appears before editing a formatted post in plain mode, since doing so drops the formatting.

Horizontal rules and tables are not implemented in the current editor — flutter_quill requires additional embed extensions for those, deferred for now.

### Spell check

The plain-text fields (title, description, URL) and the plain-text composer use the platform's spell checker through `universal_spell_check` — on macOS this is `NSSpellChecker`, on Windows `ISpellChecker`, on Linux Enchant-2, on mobile the platform default. Rich-text mode does not spell check (flutter_quill doesn't expose the API). The spell checker follows the interface language.

## Project layout

```
lib/
├── main.dart                       # App entry, theme, localization wiring
├── app_info.dart                   # Project URL constant (used by footer)
├── l10n/                           # Generated localizations + helpers
│   ├── app_en.arb                  # English source strings
│   ├── app_it.arb                  # Italian translations
│   ├── app_localizations*.dart     # Generated by flutter gen-l10n
│   └── l10n.dart                   # context.l10n extension
├── data/
│   ├── models.dart                 # Space, Post, DriveFile, QuotedExternal
│   ├── store.dart                  # VaultStore — the coordinator
│   ├── store/                      # VaultStore extension methods (parts)
│   │   ├── drive.dart              # DriveOps: files, thumbnails, offload
│   │   ├── sync.dart               # SyncOps: push, pull, token mgmt
│   │   ├── backups.dart            # BackupOps: pre-pull zips, retention
│   │   └── archive.dart            # ArchiveOps: zip import/export
│   ├── app_settings.dart           # Settings (onboarded, retention, locale, rich editor)
│   ├── bookmarks.dart              # Netscape bookmark parser
│   ├── composer_draft.dart         # ComposerDraft (plaintext + bodyDelta)
│   ├── composer_draft_store_*.dart # Draft persistence (io/web)
│   ├── hooks.dart                  # Hook, HookRule, HookMultipartPart
│   ├── html_image_cache_*.dart     # Cache for HTML body images
│   ├── space_archive.dart          # Export/import DTOs
│   ├── space_icons.dart            # Emoji choices for spaces
│   ├── thumbnail_cache_*.dart      # SHA-keyed thumbnail cache
│   ├── repos/                      # Filesystem persistence
│   │   ├── space_repo.dart
│   │   ├── post_repo.dart
│   │   ├── drive_repo.dart
│   │   ├── hooks_repo.dart
│   │   ├── archive_service.dart
│   │   └── bookmarks_importer.dart
│   ├── services/                   # Stateless domain logic
│   │   ├── hook_executor.dart
│   │   ├── template.dart
│   │   ├── condition.dart
│   │   ├── link_metadata.dart
│   │   └── space_stats.dart
│   └── sync/                       # Git forge sync
│       ├── sync_config.dart
│       ├── sync_service.dart
│       ├── sync_scope.dart
│       ├── sync_provider.dart
│       ├── github_provider.dart
│       ├── gitlab_provider.dart
│       ├── content_fetcher.dart
│       ├── git_blob.dart
│       └── offloaded_store*.dart
├── platform/                       # Platform-conditional implementations
│   ├── fs*.dart                    # Filesystem (io / web)
│   ├── file_save*.dart             # Save / share
│   ├── file_read*.dart
│   ├── media*.dart                 # Video/audio playback URIs
│   ├── clipboard_files*.dart       # Reading files from clipboard
│   └── clipboard_write*.dart       # Writing text/HTML/image to clipboard
├── ui/
│   ├── screens/
│   │   ├── space_list.dart
│   │   ├── space_feed.dart         # Feed screen + parts
│   │   ├── space_feed/             # Parts of space_feed.dart
│   │   │   ├── feed_actions.dart
│   │   │   ├── feed_app_bar.dart
│   │   │   ├── feed_compose.dart
│   │   │   ├── feed_import.dart
│   │   │   ├── feed_node.dart
│   │   │   ├── feed_paste.dart
│   │   │   ├── feed_scroll.dart
│   │   │   ├── feed_selection.dart
│   │   │   ├── feed_tree.dart
│   │   │   ├── feed_widgets.dart
│   │   │   ├── composer.dart       # Inline + sheet composers
│   │   │   ├── composer_sheet.dart # Sheet body (part of composer.dart)
│   │   │   ├── composer_datetime.dart
│   │   │   ├── composer_draft_controller.dart
│   │   │   ├── post_card.dart      # + post_header / post_actions / post_quote_cards
│   │   │   ├── post_header.dart
│   │   │   ├── post_actions.dart
│   │   │   ├── post_quote_cards.dart
│   │   │   ├── inline_media.dart
│   │   │   ├── link_preview_card.dart
│   │   │   ├── media_widgets.dart
│   │   │   └── attachment_picker.dart
│   │   ├── drive.dart              # + drive_grid_tile / drive_list_tile
│   │   ├── drive/
│   │   │   ├── drive_grid_tile.dart
│   │   │   ├── drive_list_tile.dart
│   │   │   └── file_viewer.dart
│   │   ├── activity_screen.dart    # Derived activity feed
│   │   ├── hooks_list.dart
│   │   ├── hook_edit.dart          # + hook_edit_rules / hook_edit_parts / hook_edit_vars
│   │   ├── hook_edit_rules.dart
│   │   ├── hook_edit_parts.dart
│   │   ├── hook_edit_vars.dart
│   │   ├── hook_json_editor.dart
│   │   ├── sync_screen.dart
│   │   ├── sync_edit_screen.dart
│   │   ├── sync_edit/
│   │   │   └── space_selector.dart
│   │   ├── settings_screen.dart
│   │   ├── onboarding.dart
│   │   ├── full_screen_text_editor.dart         # Rich full-screen editor
│   │   └── full_screen_plain_text_editor.dart   # Plain full-screen editor
│   ├── widgets/
│   │   ├── advanced_fields_dialog.dart
│   │   ├── app_footer.dart
│   │   ├── emoji_picker_sheet.dart
│   │   ├── escape_back.dart
│   │   ├── file_thumbnail.dart
│   │   ├── file_usage_sheet.dart
│   │   ├── hook_status_dialog.dart
│   │   ├── native_text_field*.dart
│   │   ├── post_body.dart
│   │   ├── post_source_dialog.dart
│   │   ├── quill_bridge.dart       # HTML ↔ Quill delta helpers
│   │   ├── recall_files_sheet.dart
│   │   ├── rich_text_editor.dart   # WYSIWYG toolbar + editor
│   │   ├── space_stats_dialog.dart
│   │   ├── spell_check.dart        # universal_spell_check wiring
│   │   └── video_aspect.dart
│   ├── bookmark_import_helpers.dart
│   ├── space_actions.dart
│   └── space_dialogs.dart
└── util/
    ├── activity_log.dart           # Derived activity entries (stateless)
    ├── advanced_fields_validation.dart # Pure validators for the dialog
    ├── file_category.dart
    ├── format.dart
    ├── fs_walk.dart
    ├── hook_outcome.dart
    ├── html_utils.dart
    ├── json_format.dart
    ├── mime.dart
    ├── platform.dart
    ├── post_serialization.dart     # Clipboard plaintext/HTML/dated forms
    └── search_filter.dart          # Date range matcher

tool/
├── release.sh                      # Multi-platform build script
├── test.sh                         # flutter analyze + flutter test wrapper
├── bsky2vault.py
├── mdnotes2vault.py
└── static_site.py                  # Vault → static site generator

.github/
└── workflows/
    └── static-site.yml             # Publishes the generated site to Pages
```

## Contributing

Issues and pull requests are welcome. A few things worth knowing before opening one:

- The data format is stable; if a change requires a format migration, it must be backward-compatible with existing vaults.
- Files stored in `<vault>/settings.json`, `<vault>/sync.json`, and each space's `<space-id>/space.json` are user-visible. Any change to their schema should be treated as an API change.
- The pull path is memory-sensitive on web. Avoid operations that load all file bytes simultaneously unless they're bounded.
- Prefer extending existing domain services over adding new top-level files. The repo layer owns filesystem access; the store coordinates; the services implement logic; the UI renders.

## Status

Pre-release. The core feature set is stable and dogfooded daily, but expect rough edges around:

- Horizontal rules and tables in the rich-text editor (require additional flutter_quill extensions)
- In-app backup restore (currently manual unzipping)
- Web on iOS Safari with media-heavy vaults
- Self-hosted GitLab with path-prefixed installs
