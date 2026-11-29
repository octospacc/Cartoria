#!/usr/bin/env python3
"""
mdnotes2vault.py — convert a folder of Markdown notes to a Cartoria space ZIP.

Each Markdown file must be named:
    YYYY-MM-DDThh:mm:ssZ-<alphanumeric ID>-<PUBLIC|PRIVATE|WORKSPACE>.md

The file contains Markdown text with no frontmatter. The script:
  - Parses the date, source ID, and visibility from the filename.
  - Converts Markdown to standard HTML (headings, bold, italic, lists,
    code, blockquotes, tables, images, links, hr).
  - Produces a Cartoria space ZIP, importable via "Import space (.zip)".

Notes:
  - Images are preserved as <img src="...">. Use absolute URLs in the
    markdown source; relative paths won't resolve inside the app.
  - Editing an imported post in the app currently loses inline HTML
    formatting (bold, italic, headings, links, lists) — text content
    survives. Native HTML editing support is a planned app feature.

Dependencies:
    pip install markdown

Usage:
    python mdnotes2vault.py notes/ -o vault.zip
    python mdnotes2vault.py notes/ -o vault.zip --space-name "Journal"
    python mdnotes2vault.py notes/ -o vault.zip --recursive
    python mdnotes2vault.py notes/ --dry-run
"""

import argparse
import json
import os
import re
import sys
import time
import zipfile
from datetime import datetime, timezone
from pathlib import Path

try:
    # import markdown
    from markdown_it import MarkdownIt
except ImportError:
    # sys.exit("Missing dependency. Run: pip install markdown")
    sys.exit("Missing dependency. Run: pip install markdown-it-py")


FILENAME_RE = re.compile(
    r'^(\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}Z)-([A-Za-z0-9]+)-'
    r'(PUBLIC|PRIVATE|WORKSPACE)\.md$'
)


def parse_filename(name: str):
    m = FILENAME_RE.match(name)
    if not m:
        return None
    try:
        dt = datetime.strptime(
            m.group(1), '%Y-%m-%dT%H:%M:%SZ'
        ).replace(tzinfo=timezone.utc)
    except ValueError:
        return None
    return dt, m.group(2), m.group(3)


def uuid7(unix_ms=None) -> str:
    if unix_ms is None:
        unix_ms = int(time.time() * 1000)
    unix_ms &= 0xFFFFFFFFFFFF
    rand_a = int.from_bytes(os.urandom(2), 'big') & 0x0FFF
    rand_b = int.from_bytes(os.urandom(8), 'big') & 0x3FFFFFFFFFFFFFFF
    t_high = (unix_ms >> 16) & 0xFFFFFFFF
    t_mid = unix_ms & 0xFFFF
    seg4 = (0b10 << 14) | ((rand_b >> 48) & 0x3FFF)
    seg5 = rand_b & 0xFFFFFFFFFFFF
    return f"{t_high:08x}-{t_mid:04x}-7{rand_a:03x}-{seg4:04x}-{seg5:012x}"


# def md_to_html(md_text: str) -> str:
#     """Convert Markdown to standard HTML. No transformation; the app
#     renders the full range of semantic elements."""
#     if not md_text.strip():
#         return ''
#     return markdown.markdown(
#         md_text,
#         extensions=['fenced_code', 'tables', 'sane_lists'],
#     )


# CommonMark parser, configured to match what the app renders:
#   - Lists, blockquotes, headings, fenced code, hr: on by default
#   - Tables and strikethrough: enabled explicitly
#   - HTML in the source is passed through (`html=True`)
_MD_PARSER = (
    MarkdownIt("commonmark", {"html": True, "linkify": False})
    .enable("table")
    .enable("strikethrough")
)


def _is_thematic_break(line: str) -> bool:
    """True for `---`, `***`, `- - -`, etc. These look like list markers
    but are horizontal rules — must not be treated as list items."""
    return bool(re.match(r'^\s*([\-*_])\s*(\1\s*){2,}$', line.rstrip()))


def normalize_lax_lists(text: str) -> str:
    """Insert blank lines around top-level list blocks.

    The source app allows lists to start *and* end without a blank line
    separating them from surrounding paragraphs, e.g.::

        Heading:
        + item one
        + item two
        Trailing paragraph

    CommonMark:
      - Handles "text → list" natively (a list may interrupt a paragraph).
      - Does *not* handle "list → text" — the trailing text becomes a
        lazy continuation of the last list item, absorbed into its <li>.

    This normalizer restores the intended block boundaries by inserting
    a blank line:
      - Before the first item of a top-level list when it directly
        follows non-list paragraph text.
      - Before any non-list, non-indented text that directly follows a
        top-level list block.

    Only top-level list items (no leading whitespace, no blockquote
    prefix) participate. Nested list items and indented continuation
    lines are part of the enclosing block and are left alone. Fenced
    code blocks (``` or ~~~) are passed through untouched — their
    contents are never inspected.
    """
    lines = text.split('\n')
    out: list[str] = []
    in_fence = False
    fence_char: str | None = None
    prev_in_list_block = False
    prev_blank = True

    for line in lines:
        # Fenced code block handling — toggle state, never transform.
        fence_match = re.match(r'^(\s*)(`{3,}|~{3,})', line)
        if fence_match:
            marker = fence_match.group(2)
            if not in_fence:
                in_fence = True
                fence_char = marker[0]
            elif marker[0] == fence_char:
                in_fence = False
                fence_char = None
            out.append(line)
            prev_in_list_block = False
            prev_blank = False
            continue
        if in_fence:
            out.append(line)
            continue

        stripped = line.strip()
        is_blank = not stripped
        is_indented = bool(line) and line[0] in (' ', '\t') and not is_blank
        is_thematic = _is_thematic_break(line)

        is_top_list = (
            not is_blank
            and not is_indented
            and not is_thematic
            and bool(re.match(r'^([+\-*]|\d+[.)])\s', line))
        )

        insert_blank = False
        if not is_blank and not is_thematic:
            if prev_in_list_block and not is_indented and not is_top_list:
                # Non-list, non-indented text ends the list.
                insert_blank = True
            elif is_top_list and not prev_in_list_block and not prev_blank:
                # Top-level list starts right after paragraph text.
                insert_blank = True

        if insert_blank and out and out[-1].strip() != '':
            out.append('')

        out.append(line)

        # Track list-block state for the next iteration.
        if is_blank:
            prev_in_list_block = False
        elif is_indented:
            pass  # continuation / nested item — state unchanged
        elif is_top_list:
            prev_in_list_block = True
        else:
            prev_in_list_block = False
        prev_blank = is_blank

    return '\n'.join(out)


def md_to_html(md_text: str) -> str:
    """Convert Markdown to HTML using CommonMark rules.

    CommonMark (unlike original Markdown) lets bullet lists interrupt
    paragraphs — so a note like::

        Heading-ish line:
        + item one
        + item two

    produces a paragraph followed by a real `<ul>`, not one flattened
    paragraph. This matches the lax style the source notes use.
    """
    if not md_text.strip():
        return ''
    normalized = normalize_lax_lists(md_text)
    return _MD_PARSER.render(normalized)


def make_document(meta: dict, body: str) -> str:
    return (
        '<!---\n'
        + json.dumps(meta, indent=2, ensure_ascii=False)
        + '\n--->\n\n'
        + body
    )


def main() -> int:
    ap = argparse.ArgumentParser(
        description='Convert a folder of Markdown notes to a Cartoria space ZIP.'
    )
    ap.add_argument('folder', help='folder containing .md files')
    ap.add_argument('-o', '--out', help='output zip path')
    ap.add_argument('--space-name', default=None,
                    help='space name (default: folder basename)')
    ap.add_argument('--icon', default='📚',
                    help='space emoji (default: 📚)')
    ap.add_argument('--recursive', action='store_true',
                    help='also process .md files in subdirectories')
    ap.add_argument('--no-external-id-tag', action='store_true',
                    help="don't add ext:<ID> tags from the filename")
    ap.add_argument('--dry-run', action='store_true',
                    help='parse and report, write nothing')
    ap.add_argument('-v', '--verbose', action='store_true')
    args = ap.parse_args()

    folder = Path(args.folder)
    if not folder.is_dir():
        sys.exit(f'not a directory: {folder}')

    glob = folder.rglob('*.md') if args.recursive else folder.glob('*.md')
    md_files = sorted(glob)
    if not md_files:
        sys.exit(f'no .md files found in {folder}')

    print(f'Found {len(md_files)} markdown file(s)')

    posts = []
    skipped = []
    for path in md_files:
        parsed = parse_filename(path.name)
        if parsed is None:
            skipped.append(path.name)
            if args.verbose:
                print(f'  skip (bad name): {path.name}')
            continue
        dt, source_id, visibility = parsed
        try:
            md_text = path.read_text(encoding='utf-8')
        except UnicodeDecodeError:
            skipped.append(path.name)
            if args.verbose:
                print(f'  skip (not UTF-8): {path.name}')
            continue
        if md_text.startswith('\ufeff'):
            md_text = md_text[1:]
        posts.append({
            'path': path,
            'dt': dt,
            'source_id': source_id,
            'visibility': visibility,
            'md': md_text,
        })

    if skipped:
        print(f'  skipped {len(skipped)} file(s) '
              f'(bad names or encodings)')

    if not posts:
        sys.exit('nothing to import')

    posts.sort(key=lambda p: (p['dt'], p['source_id']))
    print(f'  {len(posts)} valid note(s) '
          f'({posts[0]["dt"].date()} → {posts[-1]["dt"].date()})')

    space_id = uuid7()
    space_name = args.space_name or folder.name or 'Notes'
    now = datetime.now(timezone.utc).strftime('%Y-%m-%dT%H:%M:%S.000Z')

    n_private = sum(1 for p in posts if p['visibility'] == 'PRIVATE')
    n_public = sum(1 for p in posts if p['visibility'] == 'PUBLIC')
    n_workspace = sum(1 for p in posts if p['visibility'] == 'WORKSPACE')

    if args.dry_run:
        print()
        print(f'[dry-run] space "{space_name}" {args.icon} id={space_id}')
        print(f'  {n_public} public, {n_private} private, '
              f'{n_workspace} workspace')
        print()
        for p in posts[:10]:
            preview = p['md'].strip().splitlines()
            first_line = (preview[0][:60] if preview else '(empty)')
            print(
                f'  {p["dt"].isoformat()}  '
                f'{p["visibility"]:9}  '
                f'{p["source_id"]:22}  '
                f'{first_line}'
            )
        if len(posts) > 10:
            print(f'  … and {len(posts) - 10} more')
        return 0

    zip_path = args.out or (
        f'mdnotes-{datetime.now().strftime("%Y%m%d-%H%M%S")}.zip'
    )
    os.makedirs(
        os.path.dirname(os.path.abspath(zip_path)) or '.', exist_ok=True
    )

    space_meta = {
        'id': space_id,
        'name': space_name,
        'icon': args.icon,
        'created': now,
    }

    def write(zf: zipfile.ZipFile, arcname: str, data: bytes) -> None:
        info = zipfile.ZipInfo(arcname, date_time=(1980, 1, 1, 0, 0, 0))
        info.compress_type = zipfile.ZIP_DEFLATED
        info.external_attr = 0o644 << 16
        zf.writestr(info, data)

    print(f'Writing {zip_path} …')

    with zipfile.ZipFile(zip_path, 'w', zipfile.ZIP_DEFLATED) as zf:
        base = space_id
        write(
            zf,
            f'{base}/space.json',
            (json.dumps(space_meta, indent=2, ensure_ascii=False) + '\n')
                .encode(),
        )

        for p in posts:
            post_id = uuid7(int(p['dt'].timestamp() * 1000))
            html_body = md_to_html(p['md'])

            tags = [p['visibility'].lower()]
            if p['source_id'] and not args.no_external_id_tag:
                tags.append(f'ext:{p["source_id"]}')

            meta = {
                'id': post_id,
                'kind': 'note',
                'created': p['dt'].strftime('%Y-%m-%dT%H:%M:%S.000Z'),
                'tags': tags,
            }

            write(
                zf,
                f'{base}/entries/{post_id}.html',
                make_document(meta, html_body).encode(),
            )

            if args.verbose:
                print(f'  → {p["path"].name} → {post_id[:8]}…')

        write(zf, f'{base}/drive_meta.json', b'{}\n')

    size = os.path.getsize(zip_path)
    print(f'done: {zip_path}  ({size / 1024:.1f} KB)')
    print(f'  {len(posts)} note(s) imported')
    if skipped:
        print(f'  {len(skipped)} file(s) skipped')
    print('import it in the app: Spaces → ⇩ → Import space (.zip)…')
    return 0


if __name__ == '__main__':
    raise SystemExit(main())