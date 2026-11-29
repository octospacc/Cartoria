#!/usr/bin/env python3
"""Convert a Cartoria vault (or single space) into a static site.

Usage:
    static_site.py <vault-or-space-dir> <output-dir>

Works on both current vaults (space.json, entries/) and legacy vaults
(space.html, posts/). Prints a summary of what it found so an empty
result is diagnosable rather than mysterious.
"""

from __future__ import annotations
import json
import re
import shutil
import sys
from pathlib import Path


def parse_frontmatter(text: str):
    """Returns (meta_dict, body_html). Tolerates missing/malformed
    frontmatter by returning an empty dict and the raw text."""
    if not text.startswith('<!---'):
        return {}, text
    end = text.find('--->', 4)
    if end < 0:
        return {}, text
    raw = text[5:end].strip()
    try:
        meta = json.loads(raw) if raw else {}
    except json.JSONDecodeError:
        return {}, text
    body = text[end + 4:].lstrip()
    return meta, body


def slugify(name: str) -> str:
    s = re.sub(r'[^a-z0-9]+', '-', name.lower()).strip('-')
    return s or 'space'


def read_space_meta(space_dir: Path) -> dict | None:
    """Returns the space metadata dict, or None if this isn't a space
    directory. Reads space.json first, falls back to space.html."""
    json_path = space_dir / 'space.json'
    if json_path.exists():
        try:
            return json.loads(json_path.read_text())
        except json.JSONDecodeError:
            pass
    html_path = space_dir / 'space.html'
    if html_path.exists():
        meta, _ = parse_frontmatter(html_path.read_text())
        return meta
    return None


def find_entries_dir(space_dir: Path) -> Path | None:
    """Returns the entries directory (current) or posts directory
    (legacy), whichever exists."""
    for name in ('entries', 'posts'):
        d = space_dir / name
        if d.exists() and d.is_dir():
            return d
    return None


def render_post(meta: dict, body: str, space_name: str) -> str:
    title = (meta.get('title') or meta.get('url') or meta.get('id') or '')
    kind = meta.get('kind', 'note')
    created = meta.get('created', '')
    parts = [
        '<!DOCTYPE html>',
        '<html><head><meta charset="utf-8">',
        f'<title>{_esc(title)}</title>',
        '<style>',
        'body{font-family:system-ui,sans-serif;max-width:720px;margin:2em auto;padding:0 1em;line-height:1.5}',
        '.meta{color:#888;font-size:.85em;margin-bottom:1em}',
        'img,video{max-width:100%;height:auto}',
        'blockquote{border-left:3px solid #ddd;margin:1em 0;padding:.5em 1em;color:#555}',
        '</style>',
        f'<meta property="og:title" content="{_esc(title)}">',
        '</head><body>',
        f'<p class="meta">{_esc(space_name)} · {_esc(kind)} · {_esc(created)}</p>',
    ]
    if meta.get('url'):
        parts.append(f'<p><a href="{_esc(meta["url"])}">{_esc(meta["url"])}</a></p>')
    parts.append(body)
    parts.append('</body></html>')
    return '\n'.join(parts)


def render_index(space_name: str, posts, space_slug: str) -> str:
    rows = []
    for meta, _ in posts:
        pid = meta.get('id', '')
        title = meta.get('title') or meta.get('url') or pid
        created = meta.get('created', '')
        rows.append(
            f'<li><a href="{space_slug}/{pid}.html">{_esc(title)}</a> '
            f'<span class="meta">{_esc(created)}</span></li>'
        )
    return (
        '<!DOCTYPE html><html><head><meta charset="utf-8">'
        f'<title>{_esc(space_name)}</title>'
        '<style>body{font-family:system-ui,sans-serif;max-width:720px;'
        'margin:2em auto;padding:0 1em} .meta{color:#888;font-size:.85em}'
        ' li{margin:.5em 0}</style></head><body>'
        f'<h1>{_esc(space_name)}</h1><ul>'
        + ''.join(rows)
        + '</ul></body></html>'
    )


def render_root_index(spaces) -> str:
    rows = ''.join(
        f'<li><a href="{slug}/{slug}/index.html">{_esc(name)}</a> '
        f'<span class="meta">{n} post{"s" if n != 1 else ""}</span></li>'
        for name, slug, n in spaces
    )
    return (
        '<!DOCTYPE html><html><head><meta charset="utf-8">'
        '<title>Cartoria</title>'
        '<style>body{font-family:system-ui,sans-serif;max-width:720px;'
        'margin:2em auto;padding:0 1em} .meta{color:#888;font-size:.85em}'
        ' li{margin:.5em 0}</style></head><body>'
        '<h1>Cartoria</h1><ul>'
        + rows
        + '</ul></body></html>'
    )


def _esc(s: str) -> str:
    if not isinstance(s, str):
        s = str(s)
    return (
        s.replace('&', '&amp;')
        .replace('<', '&lt;')
        .replace('>', '&gt;')
        .replace('"', '&quot;')
    )


def process_space(space_dir: Path, out_root: Path, space_meta: dict) -> tuple[str, str, int]:
    name = space_meta.get('name') or space_dir.name
    slug = slugify(name)
    out = out_root / slug
    out.mkdir(parents=True, exist_ok=True)

    entries_dir = find_entries_dir(space_dir)
    if entries_dir is None:
        print(f'  [skip] {space_dir.name}: no entries/ or posts/')
        return name, slug, 0

    posts = []
    for entry in entries_dir.glob('*.html'):
        meta, body = parse_frontmatter(entry.read_text())
        if not meta.get('id'):
            meta['id'] = entry.stem
        posts.append((meta, body))
    posts.sort(key=lambda p: p[0].get('created', ''), reverse=True)

    for meta, body in posts:
        pid = meta['id']
        page = render_post(meta, body, name)
        (out / f'{pid}.html').write_text(page, encoding='utf-8')

    (out / 'index.html').write_text(render_index(name, posts, slug), encoding='utf-8')

    drive_src = space_dir / 'drive'
    if drive_src.exists():
        shutil.copytree(drive_src, out / 'drive', dirs_exist_ok=True)

    print(f'  [ok] {name}: {len(posts)} post(s) -> {out}')
    return name, slug, len(posts)


def main(vault: Path, out: Path) -> None:
    if not vault.exists() or not vault.is_dir():
        sys.exit(f'error: {vault} is not a directory')

    out.mkdir(parents=True, exist_ok=True)

    # Case 1: the argument is a single space directory.
    direct_meta = read_space_meta(vault)
    if direct_meta is not None and find_entries_dir(vault) is not None:
        print(f'Single-space mode: {vault.name}')
        name, slug, n = process_space(vault, out, direct_meta)
        (out / 'index.html').write_text(
            render_root_index([(name, slug, n)]), encoding='utf-8'
        )
        return

    # Case 2: the argument is a vault directory (settings.json/sync.json
    # siblings of space directories).
    print(f'Vault mode: {vault}')
    found = []
    for child in sorted(vault.iterdir()):
        if not child.is_dir():
            continue
        meta = read_space_meta(child)
        if meta is None:
            continue
        found.append((child, meta))

    if not found:
        print('No spaces found. Nothing to generate.')
        print('  (expected <vault>/<space-id>/space.json or space.html)')
        return

    summaries = []
    for space_dir, meta in found:
        summaries.append(process_space(space_dir, out, meta))

    (out / 'index.html').write_text(render_root_index(summaries), encoding='utf-8')
    print(f'\nGenerated {len(summaries)} space(s) into {out}')


if __name__ == '__main__':
    if len(sys.argv) != 3:
        sys.exit('Usage: static_site.py <vault-or-space-dir> <output-dir>')
    main(Path(sys.argv[1]), Path(sys.argv[2]))