#!/usr/bin/env python3
"""Convert a Cartoria vault (or single space) into a unified static site
source directory compatible with BOTH Hugo and Jekyll simultaneously,
using the Material 3 Cartoria theme in tool/static_site/.

Usage:
    static_site.py <vault-or-space-dir> <output-dir>
"""

from __future__ import annotations

import html
import json
import mimetypes
import re
import shutil
import sys
from datetime import datetime, timezone
from pathlib import Path
from typing import Any
from urllib.parse import quote as url_quote
from urllib.parse import unquote as url_unquote

TEMPLATE_DIR = Path(__file__).resolve().parent / "static_site"

IMAGE_EXTS = (".png", ".jpg", ".jpeg", ".gif", ".webp", ".svg", ".avif", ".ico")
VIDEO_EXTS = (".mp4", ".webm", ".mov", ".ogv", ".m4v")
AUDIO_EXTS = (".mp3", ".ogg", ".wav", ".flac", ".m4a", ".opus")

# Common Material Symbols / Material Icons names -> 24x24 SVG path data
MATERIAL_ICON_PATHS: dict[str, str] = {
    "folder": "M10 4H4c-1.1 0-1.99.9-1.99 2L2 18c0 1.1.9 2 2 2h16c1.1 0 2-.9 2-2V8c0-1.1-.9-2-2-2h-8l-2-2z",
    "book": "M18 2H6c-1.1 0-2 .9-2 2v16c0 1.1.9 2 2 2h12c1.1 0 2-.9 2-2V4c0-1.1-.9-2-2-2zM6 4h5v8l-2.5-1.5L6 12V4z",
    "auto_stories": "M21 5c-1.11-.35-2.33-.5-3.5-.5-1.95 0-4.05.4-5.5 1.5-1.45-1.1-3.55-1.5-5.5-1.5S2.45 4.9 1 6v14.65c0 .25.25.5.5.5.1 0 .15-.05.25-.05C3.1 20.45 5.05 20 6.5 20c1.95 0 4.05.4 5.5 1.5 1.35-.85 3.8-1.5 5.5-1.5 1.65 0 3.35.3 4.75 1.05.1.05.15.05.25.05.25 0 .5-.25.5-.5V6c-.6-.45-1.25-.75-2-1zm0 13.5c-1.1-.35-2.3-.5-3.5-.5-1.7 0-4.15.65-5.5 1.5V8c1.35-.85 3.8-1.5 5.5-1.5 1.2 0 2.4.15 3.5.5v11.5z",
    "bookmark": "M17 3H7c-1.1 0-1.99.9-1.99 2L5 21l7-3 7 3V5c0-1.1-.9-2-2-2z",
    "chat": "M20 2H4c-1.1 0-1.99.9-1.99 2L2 22l4-4h14c1.1 0 2-.9 2-2V4c0-1.1-.9-2-2-2zM6 9h12v2H6V9zm8 5H6v-2h8v2zm4-6H6V6h12v2z",
    "forum": "M21 6h-2v9H6v2c0 .55.45 1 1 1h11l4 4V7c0-.55-.45-1-1-1zm-4 6V3c0-.55-.45-1-1-1H3c-.55 0-1 .45-1 1v14l4-4h10c.55 0 1-.45 1-1z",
    "notes": "M3 18h12v-2H3v2zM3 6v2h18V6H3zm0 7h18v-2H3v2z",
    "description": "M14 2H6c-1.1 0-1.99.9-1.99 2L4 20c0 1.1.89 2 1.99 2H18c1.1 0 2-.9 2-2V8l-6-6zm2 16H8v-2h8v2zm0-4H8v-2h8v2zm-3-5V3.5L18.5 9H13z",
    "article": "M19 3H5c-1.1 0-2 .9-2 2v14c0 1.1.9 2 2 2h14c1.1 0 2-.9 2-2V5c0-1.1-.9-2-2-2zm-5 14H7v-2h7v2zm3-4H7v-2h10v2zm0-4H7V7h10v2z",
    "edit_note": "M3 10h11v2H3v-2zm0-4h11v2H3V6zm0 8h7v2H3v-2zm15.01-3.13.71-.71c.39-.39 1.02-.39 1.41 0l.71.71c.39.39.39 1.02 0 1.41l-.71.71-2.12-2.12zm-.71.71-5.3 5.3V19h2.12l5.3-5.3-2.12-2.12z",
    "lightbulb": "M9 21c0 .55.45 1 1 1h4c.55 0 1-.45 1-1v-1H9v1zm3-19C8.14 2 5 5.14 5 9c0 2.38 1.19 4.47 3 5.74V17c0 .55.45 1 1 1h6c.55 0 1-.45 1-1v-2.26c1.81-1.27 3-3.36 3-5.74 0-3.86-3.14-7-7-7z",
    "star": "M12 17.27 18.18 21l-1.64-7.03L22 9.24l-7.19-.61L12 2 9.19 8.63 2 9.24l5.46 4.73L5.82 21z",
    "favorite": "M12 21.35l-1.45-1.32C5.4 15.36 2 12.28 2 8.5 2 5.42 4.42 3 7.5 3c1.74 0 3.41.81 4.5 2.09C13.09 3.81 14.76 3 16.5 3 19.58 3 22 5.42 22 8.5c0 3.78-3.4 6.86-8.55 11.54L12 21.35z",
    "code": "M9.4 16.6 4.8 12l4.6-4.6L8 6l-6 6 6 6 1.4-1.4zm5.2 0 4.6-4.6-4.6-4.6L16 6l6 6-6 6-1.4-1.4z",
    "terminal": "M20 4H4c-1.1 0-2 .9-2 2v12c0 1.1.9 2 2 2h16c1.1 0 2-.9 2-2V6c0-1.1-.9-2-2-2zm0 14H4V8h16v10zm-2-1h-6v-2h6v2zM7.5 17l-1.41-1.41L8.67 13l-2.59-2.59L7.5 9l4 4-4 4z",
    "public": "M12 2C6.48 2 2 6.48 2 12s4.48 10 10 10 10-4.48 10-10S17.52 2 12 2zm-1 17.93c-3.95-.49-7-3.85-7-7.93 0-.62.08-1.21.21-1.79L9 15v1c0 1.1.9 2 2 2v1.93zm6.9-2.54c-.26-.81-1-1.39-1.9-1.39h-1v-3c0-.55-.45-1-1-1H8v-2h2c.55 0 1-.45 1-1V7h2c1.1 0 2-.9 2-2v-.41c2.93 1.19 5 4.06 5 7.41 0 2.08-.8 3.97-2.1 5.39z",
    "work": "M20 6h-4V4c0-1.11-.89-2-2-2h-4c-1.11 0-2 .89-2 2v2H4c-1.11 0-1.99.89-1.99 2L2 19c0 1.11.89 2 2 2h16c1.11 0 2-.89 2-2V8c0-1.11-.89-2-2-2zm-6 0h-4V4h4v2z",
    "home": "M10 20v-6h4v6h5v-8h3L12 3 2 12h3v8z",
    "school": "M5 13.18v4L12 21l7-3.82v-4L12 17l-7-3.82zM12 3 1 9l11 6 9-4.91V17h2V9L12 3z",
    "science": "M19.8 18.4 14 10.67V6.5l1.35-1.69c.26-.33.03-.81-.39-.81H9.04c-.42 0-.65.48-.39.81L10 6.5v4.17L4.2 18.4c-.49.66-.02 1.6.8 1.6h14c.82 0 1.29-.94.8-1.6z",
    "music_note": "M12 3v10.55c-.59-.34-1.27-.55-2-.55-2.21 0-4 1.79-4 4s1.79 4 4 4 4-1.79 4-4V7h4V3h-6z",
    "image": "M21 19V5c0-1.1-.9-2-2-2H5c-1.1 0-2 .9-2 2v14c0 1.1.9 2 2 2h14c1.1 0 2-.9 2-2zM8.5 13.5l2.5 3.01L14.5 12l4.5 6H5l3.5-4.5z",
    "photo": "M21 19V5c0-1.1-.9-2-2-2H5c-1.1 0-2 .9-2 2v14c0 1.1.9 2 2 2h14c1.1 0 2-.9 2-2zM8.5 13.5l2.5 3.01L14.5 12l4.5 6H5l3.5-4.5z",
    "movie": "M18 4l2 4h-3l-2-4h-2l2 4h-3l-2-4H8l2 4H7L5 4H4c-1.1 0-1.99.9-1.99 2L2 18c0 1.1.9 2 2 2h16c1.1 0 2-.9 2-2V4h-4z",
    "link": "M3.9 12c0-1.71 1.39-3.1 3.1-3.1h4V7H7c-2.76 0-5 2.24-5 5s2.24 5 5 5h4v-1.9H7c-1.71 0-3.1-1.39-3.1-3.1zM8 13h8v-2H8v2zm9-6h-4v1.9h4c1.71 0 3.1 1.39 3.1 3.1s-1.39 3.1-3.1 3.1h-4V17h4c2.76 0 5-2.24 5-5s-2.24-5-5-5z",
    "tag": "M20 10V8h-4V4h-2v4h-4V4H8v4H4v2h4v4H4v2h4v4h2v-4h4v4h2v-4h4v-2h-4v-4h4zm-6 4h-4v-4h4v4z",
    "label": "M17.63 5.84C17.27 5.33 16.67 5 16 5L5 5.01C3.9 5.01 3 5.9 3 7v10c0 1.1.9 1.99 2 1.99L16 19c.67 0 1.27-.33 1.63-.84L22 12l-4.37-6.16z",
    "archive": "M20.54 5.23l-1.39-1.68C18.88 3.21 18.47 3 18 3H6c-.47 0-.88.21-1.16.55L3.46 5.23C3.17 5.57 3 6.02 3 6.5V19c0 1.1.9 2 2 2h14c1.1 0 2-.9 2-2V6.5c0-.48-.17-.93-.46-1.27zM12 17.5L6.5 12H10v-2h4v2h3.5L12 17.5zM5.12 5l.81-1h12l.94 1H5.12z",
    "inbox": "M19 3H4.99c-1.11 0-1.98.89-1.98 2L3 19c0 1.1.88 2 1.99 2H19c1.1 0 2-.9 2-2V5c0-1.11-.9-2-2-2zm0 12h-4c0 1.66-1.35 3-3 3s-3-1.34-3-3H4.99V5H19v10z",
    "cloud": "M19.35 10.04C18.67 6.59 15.64 4 12 4 9.11 4 6.6 5.64 5.35 8.04 2.34 8.36 0 10.91 0 14c0 3.31 2.69 6 6 6h13c2.76 0 5-2.24 5-5 0-2.64-2.05-4.78-4.65-4.96z",
    "bolt": "M11 21h-1l1-7H7.5c-.58 0-.57-.32-.38-.66.19-.34.05-.08.07-.12C8.48 10.94 10.42 7.54 13 3h1l-1 7h3.5c.49 0 .56.33.47.51l-.07.15C12.96 17.55 11 21 11 21z",
    "eco": "M6.05 8.05c-2.73 2.73-2.73 7.15-.02 9.88 1.47-3.4 4.09-6.24 7.36-7.93-2.77 2.34-4.71 5.61-5.39 9.32 2.6 1.23 5.8.78 7.95-1.37C19.43 14.47 20 4 20 4S9.53 4.57 6.05 8.05z",
    "palette": "M12 3c-4.97 0-9 4.03-9 9s4.03 9 9 9c.83 0 1.5-.67 1.5-1.5 0-.39-.15-.74-.39-1.01-.23-.26-.38-.61-.38-.99 0-.83.67-1.5 1.5-1.5H16c2.76 0 5-2.24 5-5 0-4.42-4.03-8-9-8zm-5.5 9c-.83 0-1.5-.67-1.5-1.5S5.67 9 6.5 9 8 9.67 8 10.5 7.33 12 6.5 12zm3-4C8.67 8 8 7.33 8 6.5S8.67 5 9.5 5s1.5.67 1.5 1.5S10.33 8 9.5 8zm5 0c-.83 0-1.5-.67-1.5-1.5S13.67 5 14.5 5s1.5.67 1.5 1.5S15.33 8 14.5 8zm3 4c-.83 0-1.5-.67-1.5-1.5S16.67 9 17.5 9s1.5.67 1.5 1.5-.67 1.5-1.5 1.5z",
    "smart_toy": "M20 9V7c0-1.1-.9-2-2-2h-3c0-1.66-1.34-3-3-3S9 3.34 9 5H6c-1.1 0-2 .9-2 2v2c-1.66 0-3 1.34-3 3s1.34 3 3 3v4c0 1.1.9 2 2 2h12c1.1 0 2-.9 2-2v-4c1.66 0 3-1.34 3-3s-1.34-3-3-3zM7.5 11.5c0-.83.67-1.5 1.5-1.5s1.5.67 1.5 1.5S9.83 13 9 13s-1.5-.67-1.5-1.5zM16 17H8v-2h8v2zm-1-4c-.83 0-1.5-.67-1.5-1.5S14.17 10 15 10s1.5.67 1.5 1.5S15.83 13 15 13z",
}


def parse_frontmatter(text: str) -> tuple[dict[str, Any], str]:
    """Returns (meta_dict, body_html). Tolerates missing/malformed
    Cartoria <!--- {json} ---> frontmatter."""
    if not text.startswith("<!---"):
        return {}, text
    end = text.find("--->", 4)
    if end < 0:
        return {}, text
    raw = text[5:end].strip()
    try:
        meta = json.loads(raw) if raw else {}
    except json.JSONDecodeError:
        return {}, text
    body = text[end + 4 :].lstrip()
    return meta, body


def slugify(name: str) -> str:
    s = re.sub(r"[^a-z0-9]+", "-", name.lower()).strip("-")
    return s or "space"


def yaml_quote(value: Any) -> str:
    s = (
        str(value)
        .replace("\\", "\\\\")
        .replace('"', '\\"')
        .replace("\r", " ")
        .replace("\n", " ")
    )
    return f'"{s}"'


def _esc(s: Any) -> str:
    if not isinstance(s, str):
        s = str(s)
    return (
        s.replace("&", "&amp;")
        .replace("<", "&lt;")
        .replace(">", "&gt;")
        .replace('"', "&quot;")
    )


def encode_public_path(rel_posix: str) -> str:
    """URL-encodes individual path segments while keeping '/' intact."""
    parts = [url_quote(p) for p in rel_posix.split("/") if p]
    return "/".join(parts)


def strip_html(raw_html: str) -> str:
    text = re.sub(r"<[^>]+>", " ", raw_html)
    return html.unescape(re.sub(r"\s+", " ", text)).strip()


def parse_timestamp(raw: str) -> datetime:
    cleaned = (raw or "").strip()
    if cleaned.endswith("Z"):
        cleaned = cleaned[:-1] + "+00:00"
    try:
        dt = datetime.fromisoformat(cleaned)
        if dt.tzinfo is None:
            dt = dt.replace(tzinfo=timezone.utc)
        return dt.astimezone(timezone.utc)
    except ValueError:
        return datetime.fromtimestamp(0, tz=timezone.utc)


def format_display_date(raw: str) -> str:
    if not raw:
        return ""
    dt = parse_timestamp(raw)
    if dt.timestamp() == 0:
        return raw
    return dt.strftime("%Y-%m-%d %H:%M")


def read_space_meta(space_dir: Path) -> dict[str, Any] | None:
    """Returns the space metadata dict, or None if this isn't a space
    directory. Reads space.json first, falls back to space.html."""
    json_path = space_dir / "space.json"
    if json_path.exists():
        try:
            return json.loads(json_path.read_text(encoding="utf-8"))
        except json.JSONDecodeError:
            pass
    html_path = space_dir / "space.html"
    if html_path.exists():
        meta, _ = parse_frontmatter(html_path.read_text(encoding="utf-8"))
        return meta
    return None


def find_entries_dir(space_dir: Path) -> Path | None:
    """Returns the entries directory (current) or posts directory
    (legacy), whichever exists."""
    for name in ("entries", "posts"):
        d = space_dir / name
        if d.exists() and d.is_dir():
            return d
    return None


def derive_title(meta: dict[str, Any], body: str) -> tuple[str, bool]:
    """Returns (display_title, has_explicit_title)."""
    pid = str(meta.get("id") or "").strip()
    explicit = str(meta.get("title") or "").strip()
    if explicit and explicit != pid:
        return explicit, True

    url = str(meta.get("url") or "").strip()
    if url:
        return url, False

    plain = strip_html(body)
    if plain:
        short = (plain[:72] + "…") if len(plain) > 75 else plain
        return short, False

    return (pid or "Untitled"), False


def detect_media_kind(url: str, mime: str, disk_path: Path | None) -> str:
    """Returns 'image', 'video', 'audio', or 'file' using MIME type, file
    extension, and magic bytes on disk (for extensionless blobs)."""
    m = (mime or "").lower()
    if m.startswith("image/"):
        return "image"
    if m.startswith("video/"):
        return "video"
    if m.startswith("audio/"):
        return "audio"

    lower = url_unquote(url.split("?")[0].split("#")[0]).lower()
    if lower.endswith(IMAGE_EXTS):
        return "image"
    if lower.endswith(VIDEO_EXTS):
        return "video"
    if lower.endswith(AUDIO_EXTS):
        return "audio"

    guessed, _ = mimetypes.guess_type(lower)
    if guessed:
        if guessed.startswith("image/"):
            return "image"
        if guessed.startswith("video/"):
            return "video"
        if guessed.startswith("audio/"):
            return "audio"

    if disk_path and disk_path.is_file():
        try:
            head = disk_path.read_bytes()[:64]
            if (
                head.startswith(b"\x89PNG\r\n\x1a\n")
                or head.startswith(b"\xff\xd8\xff")
                or head.startswith((b"GIF87a", b"GIF89a"))
                or (head.startswith(b"RIFF") and head[8:12] == b"WEBP")
                or head.lstrip().startswith((b"<svg", b"<?xml"))
            ):
                return "image"
            if len(head) >= 12 and head[4:8] == b"ftyp":
                brand = head[8:12]
                return "image" if brand in (b"avif", b"avis", b"heic", b"heix") else "video"
            if head.startswith(b"\x1a\x45\xdf\xa3"):
                return "video"
            if head.startswith((b"OggS", b"ID3", b"fLaC", b"\xff\xfb", b"\xff\xf3")):
                return "audio"
        except OSError:
            pass

    return "file"


def build_drive_index(space_dir: Path) -> dict[str, Any]:
    """Indexes every file inside `<space_dir>/drive` (and `<space_dir>/files`
    or `<space_dir>/media` if present) by relative path, basename, and stem so
    any link or attachment reference resolves accurately."""
    by_rel: dict[str, tuple[str, Path]] = {}
    by_name: dict[str, tuple[str, Path]] = {}
    by_stem: dict[str, tuple[str, Path]] = {}
    source_dirs: list[tuple[str, Path]] = []

    for folder_name in ("drive", "files", "media", "attachments"):
        d = space_dir / folder_name
        if d.exists() and d.is_dir():
            source_dirs.append((folder_name, d))
            for f in sorted(d.rglob("*")):
                if not f.is_file():
                    continue
                rel = f.relative_to(d).as_posix()
                # Prefix with folder_name only if not the primary 'drive' folder
                target_rel = rel if folder_name == "drive" else f"{folder_name}/{rel}"
                by_rel[target_rel] = (target_rel, f)
                by_rel[target_rel.lower()] = (target_rel, f)
                by_name.setdefault(f.name, (target_rel, f))
                by_name.setdefault(f.name.lower(), (target_rel, f))
                by_stem.setdefault(f.stem, (target_rel, f))
                by_stem.setdefault(f.stem.lower(), (target_rel, f))

    return {
        "by_rel": by_rel,
        "by_name": by_name,
        "by_stem": by_stem,
        "source_dirs": source_dirs,
    }


def resolve_drive_file(
    raw_ref: str,
    space_slug: str,
    drive_index: dict[str, Any],
    allow_bare_name: bool = True,
) -> tuple[str, Path | None, str]:
    """Resolves a drive/file reference to `(public_url, disk_path, display_name)`.
    Returns `('', None, '')` if `raw_ref` is not a local drive/file reference."""
    cleaned = html.unescape(raw_ref or "").strip()
    if not cleaned:
        return "", None, ""
    if cleaned.startswith(("http://", "https://", "data:", "blob:", "mailto:", "tel:", "#")):
        return cleaned, None, Path(cleaned).name

    decoded = url_unquote(cleaned)
    has_drive_marker = bool(
        re.search(r"(?:^|/)(?:drive|files|media|attachments)/", decoded, re.IGNORECASE)
    )

    # Extract path after drive/ (handles ../drive/..., ./drive/..., /drive/..., cartoria://.../drive/...)
    if has_drive_marker:
        rel = re.split(
            r"(?:^|/)(?:drive|files|media|attachments)/",
            decoded,
            maxsplit=1,
            flags=re.IGNORECASE,
        )[-1]
    else:
        if not allow_bare_name:
            return "", None, ""
        rel = re.sub(r"^(?:\.\./|\./|/)+", "", decoded)

    # Strip <space_slug>/ prefix if present
    if rel.startswith(f"{space_slug}/"):
        rel = rel[len(space_slug) + 1 :]
    rel = rel.lstrip("/")
    if not rel:
        return "", None, ""

    by_rel = drive_index["by_rel"]
    by_name = drive_index["by_name"]
    by_stem = drive_index["by_stem"]

    hit = (
        by_rel.get(rel)
        or by_rel.get(rel.lower())
        or by_name.get(Path(rel).name)
        or by_name.get(Path(rel).name.lower())
        or by_stem.get(Path(rel).stem)
        or by_stem.get(Path(rel).stem.lower())
    )

    if hit is not None:
        real_rel, disk_path = hit
        public_url = f"/drive/{space_slug}/{encode_public_path(real_rel)}"
        return public_url, disk_path, disk_path.name

    if has_drive_marker:
        # Even if file is missing on disk, normalize URL cleanly
        public_url = f"/drive/{space_slug}/{encode_public_path(rel)}"
        return public_url, None, Path(rel).name

    return "", None, ""


def resolve_space_icon(
    space_meta: dict[str, Any],
    space_dir: Path,
    space_slug: str,
    drive_index: dict[str, Any],
) -> dict[str, str]:
    """Determines the space's icon representation:
    - {'type': 'image', 'value': '/drive/<slug>/...', 'copy_src': '...'}
    - {'type': 'emoji', 'value': '🚀'}
    - {'type': 'svg',   'value': '<svg path d>'}
    - {'type': 'letter','value': 'M'}
    """
    name = str(space_meta.get("name") or space_dir.name).strip()
    fallback_letter = (name[:1] or "S").upper()

    raw_icon = ""
    for key in ("icon", "avatar", "emoji", "logo", "image", "symbol", "picture", "thumbnail"):
        val = space_meta.get(key)
        if isinstance(val, str) and val.strip():
            raw_icon = val.strip()
            break
        if isinstance(val, dict):
            sub = str(val.get("url") or val.get("path") or val.get("src") or val.get("name") or "").strip()
            if sub:
                raw_icon = sub
                break

    # If no explicit icon in metadata, check for common icon files in space_dir
    if not raw_icon:
        for candidate in (
            "icon.png", "icon.jpg", "icon.jpeg", "icon.webp", "icon.svg",
            "avatar.png", "avatar.jpg", "avatar.webp", "logo.png", "logo.svg",
        ):
            if (space_dir / candidate).is_file():
                raw_icon = candidate
                break

    if not raw_icon:
        return {"type": "letter", "value": fallback_letter, "copy_src": "", "copy_dest": ""}

    # 1. External or data URI image
    if raw_icon.startswith(("http://", "https://", "data:")):
        return {"type": "image", "value": raw_icon, "copy_src": "", "copy_dest": ""}

    # 2. Image file in drive_index
    pub_url, disk_path, _ = resolve_drive_file(
        raw_icon, space_slug, drive_index, allow_bare_name=True
    )
    if pub_url and disk_path is not None:
        return {"type": "image", "value": pub_url, "copy_src": "", "copy_dest": ""}

    # 3. Image file directly inside space_dir (e.g. <space_dir>/icon.png)
    rel_clean = re.sub(r"^(?:\.\./|\./|/)+", "", url_unquote(raw_icon))
    direct_file = space_dir / rel_clean
    if direct_file.is_file():
        dest_rel = f"_space_icon_{direct_file.name}"
        return {
            "type": "image",
            "value": f"/drive/{space_slug}/{encode_public_path(dest_rel)}",
            "copy_src": str(direct_file),
            "copy_dest": dest_rel,
        }

    # 4. Known Material Icon identifier (e.g. "auto_stories", "folder", "rocket_launch")
    norm_icon_name = raw_icon.lower().replace("-", "_").strip()
    if norm_icon_name in MATERIAL_ICON_PATHS:
        return {
            "type": "svg",
            "value": MATERIAL_ICON_PATHS[norm_icon_name],
            "copy_src": "",
            "copy_dest": "",
        }

    # 5. Emoji or short symbol (contains non-ASCII characters or short symbol, not an ASCII word)
    if any(ord(ch) > 127 for ch in raw_icon) and len(raw_icon) <= 12:
        return {"type": "emoji", "value": raw_icon, "copy_src": "", "copy_dest": ""}

    return {"type": "letter", "value": fallback_letter, "copy_src": "", "copy_dest": ""}


def rewrite_body_links(
    html_body: str,
    space_slug: str,
    drive_index: dict[str, Any],
    entry_lookup: dict[str, dict[str, Any]],
) -> str:
    """Rewrites all file/drive links to /drive/<space-slug>/... and resolves
    internal links to other Cartoria entries to /<space>/<id>/."""

    def _rewrite_attr(match: re.Match[str]) -> str:
        attr, quote, target = match.group(1), match.group(2), match.group(3)
        stripped = html.unescape(target).strip()
        if stripped.startswith(("http://", "https://", "data:", "blob:", "mailto:", "tel:", "#")):
            return match.group(0)

        base, suffix = stripped, ""
        for sep in ("#", "?"):
            if sep in base:
                idx = base.index(sep)
                suffix = base[idx:] + suffix
                base = base[:idx]

        # 1. Try resolving as a local drive/attachment file (with or without drive/ prefix)
        pub_url, disk_path, _ = resolve_drive_file(
            base, space_slug, drive_index, allow_bare_name=True
        )
        if pub_url and (
            disk_path is not None
            or re.search(r"(?:^|/)(?:drive|files|media|attachments)/", base, re.IGNORECASE)
        ):
            return f"{attr}={quote}{pub_url}{suffix}{quote}"

        # 2. Try resolving href as another Cartoria entry (<id>.html or <space>/<id>)
        if attr.lower() == "href":
            clean_base = base.rstrip("/")
            stem = Path(clean_base).stem
            target_entry = entry_lookup.get(stem)
            if target_entry and (
                clean_base.endswith(".html")
                or clean_base == stem
                or "/entries/" in clean_base
                or "/posts/" in clean_base
            ):
                return f"{attr}={quote}{target_entry['permalink']}{suffix}{quote}"

        return match.group(0)

    return re.sub(
        r'\b(src|href|poster)=(["\'])([^"\']+)\2',
        _rewrite_attr,
        html_body,
        flags=re.IGNORECASE,
    )


def normalize_attachments(
    meta: dict[str, Any],
    space_slug: str,
    drive_index: dict[str, Any],
) -> list[dict[str, str]]:
    """Extracts attachments from Cartoria metadata across `attachments`,
    `files`, `media`, `attachment`, or `file` keys."""
    raw_items: list[Any] = []
    for key in ("attachments", "files", "media", "attachment", "file"):
        val = meta.get(key)
        if isinstance(val, list):
            raw_items.extend(val)
        elif isinstance(val, (str, dict)):
            raw_items.append(val)

    normalized: list[dict[str, str]] = []
    seen_urls: set[str] = set()

    for item in raw_items:
        if isinstance(item, str):
            candidates = [item.strip()]
            name = Path(url_unquote(item.strip())).name
            mime = ""
            alt = name
        elif isinstance(item, dict):
            candidates = [
                str(item.get(k) or "").strip()
                for k in ("path", "file", "src", "url", "href", "uri", "drivePath", "drive_path", "id", "filename", "name")
                if str(item.get(k) or "").strip()
            ]
            name = str(item.get("name") or item.get("filename") or item.get("title") or "").strip()
            mime = str(item.get("mime") or item.get("mimeType") or item.get("type") or item.get("mimetype") or "").lower()
            alt = str(item.get("alt") or item.get("caption") or name).strip()
        else:
            continue

        if not candidates:
            continue

        public_url = ""
        disk_path: Path | None = None
        resolved_name = ""

        # First pass: prefer candidates that match an actual file in drive_index
        for cand in candidates:
            u, dp, dn = resolve_drive_file(cand, space_slug, drive_index, allow_bare_name=True)
            if u and (dp is not None or u.startswith(("http://", "https://", "data:"))):
                public_url, disk_path, resolved_name = u, dp, dn
                break

        # Second pass: fallback to normalized path even if file isn't on disk
        if not public_url:
            for cand in candidates:
                u, dp, dn = resolve_drive_file(cand, space_slug, drive_index, allow_bare_name=True)
                if u:
                    public_url, disk_path, resolved_name = u, dp, dn
                    break

        if not public_url or public_url in seen_urls:
            continue
        seen_urls.add(public_url)

        final_name = name or resolved_name or Path(url_unquote(public_url)).name
        media_kind = detect_media_kind(public_url, mime, disk_path)

        normalized.append(
            {
                "url": public_url,
                "name": final_name,
                "mime": mime,
                "alt": alt or final_name,
                "media_kind": media_kind,
            }
        )

    return normalized


def collect_linked_drive_media(
    body_html: str,
    space_slug: str,
    drive_index: dict[str, Any],
    already_tracked: set[str],
) -> list[dict[str, str]]:
    """Finds image/video/audio files in /drive/ that were linked via <a href="...">
    in body HTML without an inline <img>/<video>/<audio>, so they render visibly."""
    extra: list[dict[str, str]] = []
    for match in re.finditer(
        r'<a\b[^>]*\bhref=(["\'])(/drive/[^"\']+)\1[^>]*>(.*?)</a>',
        body_html,
        flags=re.IGNORECASE | re.DOTALL,
    ):
        url = match.group(2)
        if url in already_tracked:
            continue
        if re.search(
            rf'<(?:img|video|audio|source)\b[^>]*\bsrc=(["\']){re.escape(url)}\1',
            body_html,
            re.IGNORECASE,
        ):
            continue

        _, disk_path, resolved_name = resolve_drive_file(
            url, space_slug, drive_index, allow_bare_name=True
        )
        media_kind = detect_media_kind(url, "", disk_path)
        if media_kind in ("image", "video", "audio"):
            label = strip_html(match.group(3)) or resolved_name or Path(url_unquote(url)).name
            already_tracked.add(url)
            extra.append(
                {
                    "url": url,
                    "name": resolved_name or Path(url_unquote(url)).name,
                    "mime": "",
                    "alt": label,
                    "media_kind": media_kind,
                }
            )
    return extra


def render_attachments_html(attachments: list[dict[str, str]], existing_body: str) -> str:
    """Renders visible Material-styled HTML media blocks for attachments not
    already embedded as <img>/<video>/<audio> in body."""
    blocks: list[str] = []
    for att in attachments:
        url = att["url"]
        name = att["name"] or Path(url_unquote(url)).name
        alt = att["alt"] or name
        kind = att["media_kind"]

        if re.search(
            rf'<(?:img|video|audio|source)\b[^>]*\bsrc=(["\']){re.escape(url)}\1',
            existing_body,
            re.IGNORECASE,
        ):
            continue

        if kind == "image":
            blocks.append(
                f'<figure class="md-attachment">'
                f'<a href="{_esc(url)}" target="_blank" rel="noopener">'
                f'<img src="{_esc(url)}" alt="{_esc(alt)}" loading="lazy">'
                f"</a>"
                f"</figure>"
            )
        elif kind == "video":
            blocks.append(
                f'<figure class="md-attachment">'
                f'<video controls preload="metadata" src="{_esc(url)}"></video>'
                f"</figure>"
            )
        elif kind == "audio":
            blocks.append(
                f'<figure class="md-attachment">'
                f'<audio controls preload="metadata" src="{_esc(url)}"></audio>'
                f"</figure>"
            )
        else:
            blocks.append(
                f'<a class="md-file-chip" href="{_esc(url)}">'
                f'<svg viewBox="0 0 24 24" aria-hidden="true"><path d="M16.5 6v11.5a4 4 0 0 1-8 0V5a2.5 2.5 0 0 1 5 0v10.5a1 1 0 0 1-2 0V6H10v9.5a2.5 2.5 0 0 0 5 0V5a4 4 0 0 0-8 0v12.5a5.5 5.5 0 0 0 11 0V6h-1.5z"/></svg>'
                f"<span>{_esc(name)}</span>"
                f"</a>"
            )
    return "\n".join(blocks)


def clean_entry_id(raw_val: str) -> str:
    """Extracts an entry ID from a raw ID, path, or cartoria:// URI."""
    val = raw_val.strip().rstrip("/")
    if not val:
        return ""
    for sep in ("#", "?"):
        if sep in val:
            val = val.split(sep, 1)[0]
    if "/" in val:
        val = val.rsplit("/", 1)[-1]
    if val.endswith(".html"):
        val = val[:-5]
    return val


def extract_ref_id_and_url(ref: Any) -> tuple[str, str, dict[str, Any]]:
    """Extracts `(entry_id, external_url, raw_dict)` from any reply or quote ref."""
    if not ref:
        return "", "", {}
    if isinstance(ref, str):
        val = ref.strip()
        if val.startswith(("http://", "https://")):
            return "", val, {}
        return clean_entry_id(val), "", {}
    if isinstance(ref, dict):
        raw_id = ""
        for key in ("id", "entry_id", "entryId", "entry", "post_id", "postId", "post", "target", "ref"):
            v = str(ref.get(key) or "").strip()
            if v and not v.startswith(("http://", "https://")):
                raw_id = clean_entry_id(v)
                break
        raw_url = str(ref.get("url") or ref.get("href") or ref.get("uri") or "").strip()
        if not raw_id and raw_url and not raw_url.startswith(("http://", "https://")):
            raw_id = clean_entry_id(raw_url)
            raw_url = ""
        return raw_id, raw_url, ref
    return "", "", {}


def collect_quote_refs(meta: dict[str, Any], raw_body: str) -> list[Any]:
    """Finds all quote references in frontmatter or HTML body (supporting
    snake_case, camelCase, lists, relation arrays, and HTML quote embeds)."""
    refs: list[Any] = []

    for key in (
        "quote_of", "quoteOf", "quote", "quoted",
        "quote_id", "quoteId", "quoted_id", "quotedId",
        "quoted_entry", "quotedEntry", "quoted_post", "quotedPost",
        "quotes",
    ):
        val = meta.get(key)
        if isinstance(val, list):
            refs.extend(val)
        elif val:
            refs.append(val)

    for rel_key in ("relations", "links", "refs", "references"):
        rel_list = meta.get(rel_key)
        if isinstance(rel_list, list):
            for item in rel_list:
                if isinstance(item, dict):
                    rtype = str(item.get("type") or item.get("rel") or item.get("kind") or "").lower()
                    if "quote" in rtype:
                        refs.append(item)

    # Check HTML attributes like data-quote="..." or data-quote-id="..."
    for m in re.finditer(
        r'\bdata-quote(?:d|-id|-of|-entry|-post)?=(["\'])([^"\']+)\1',
        raw_body,
        flags=re.IGNORECASE,
    ):
        refs.append(m.group(2))

    # If kind == "quote" and no explicit quote ref was found yet, inspect url or body entry links
    kind = str(meta.get("kind") or "").strip().lower()
    if kind == "quote" and not refs:
        if meta.get("url"):
            refs.append(meta["url"])
        else:
            for m in re.finditer(r'<a\b[^>]*\bhref=(["\'])([^"\']+)\1', raw_body, re.IGNORECASE):
                href = m.group(2).strip()
                if not re.search(r"(?:^|/)(?:drive|files|media|attachments)/", href, re.IGNORECASE):
                    refs.append(href)
                    break

    return refs


def resolve_entry_ref(
    ref: Any,
    entry_lookup: dict[str, dict[str, Any]],
) -> dict[str, Any] | None:
    """Resolves a reply or quote reference against the global vault index
    (supporting both same-space and cross-space entries, plus external URLs)."""
    ref_id, ref_url, ref_dict = extract_ref_id_and_url(ref)
    if not ref_id and not ref_url:
        return None

    space_hint = str(
        ref_dict.get("space")
        or ref_dict.get("space_id")
        or ref_dict.get("spaceId")
        or ref_dict.get("space_slug")
        or ""
    ).strip()

    target = None
    if space_hint and ref_id:
        target = (
            entry_lookup.get(f"{slugify(space_hint)}/{ref_id}")
            or entry_lookup.get(f"{space_hint}/{ref_id}")
        )
    if target is None and ref_id:
        target = entry_lookup.get(ref_id)

    if target is not None:
        return {
            "in_vault": True,
            "id": target["id"],
            "url": target["permalink"],
            "space_name": target["space_name"],
            "space_slug": target["space_slug"],
            "space_icon_type": target["space_icon"]["type"],
            "space_icon_value": target["space_icon"]["value"],
            "author": target["author"],
            "date_display": target["date_display"],
            "title": str(ref_dict.get("title") or "").strip() or target["title"],
            "has_explicit_title": target["has_explicit_title"],
            "excerpt": str(ref_dict.get("excerpt") or ref_dict.get("text") or "").strip()
            or target["excerpt"],
            "thumb_url": target.get("thumb_url", ""),
        }

    ext_space = str(ref_dict.get("space") or ref_dict.get("space_name") or "").strip()
    ext_title = str(ref_dict.get("title") or ref_url or ref_id).strip()
    ext_excerpt = str(ref_dict.get("excerpt") or ref_dict.get("text") or "").strip()
    return {
        "in_vault": False,
        "id": ref_id,
        "url": ref_url,
        "space_name": ext_space,
        "space_slug": slugify(ext_space or "external"),
        "space_icon_type": "letter",
        "space_icon_value": (ext_space[:1] or "Q").upper(),
        "author": str(ref_dict.get("author") or "").strip(),
        "date_display": format_display_date(
            str(ref_dict.get("created") or ref_dict.get("date") or "")
        ),
        "title": ext_title,
        "has_explicit_title": bool(ref_dict.get("title")),
        "excerpt": ext_excerpt,
        "thumb_url": "",
    }


def render_inline_space_icon(icon_type: str, icon_value: str) -> str:
    """Renders the inner content of a space avatar (image, emoji, Material SVG,
    or first-letter fallback)."""
    if icon_type == "image" and icon_value:
        return f'<img class="md-avatar-img" src="{_esc(icon_value)}" alt="" loading="lazy">'
    if icon_type == "emoji" and icon_value:
        return f'<span class="md-avatar-emoji" aria-hidden="true">{_esc(icon_value)}</span>'
    if icon_type == "svg" and icon_value:
        return f'<svg viewBox="0 0 24 24" aria-hidden="true"><path d="{_esc(icon_value)}"/></svg>'
    return _esc(icon_value or "S")


def render_quote_card_html(quote_info: dict[str, Any] | None, current_space_slug: str) -> str:
    """Renders a Bluesky-style embedded Quote Card (supporting cross-space quotes
    with space icon, space badge, excerpt, and image thumbnail)."""
    if not quote_info:
        return ""

    q_url = quote_info.get("url", "")
    q_space = quote_info.get("space_name", "")
    q_space_slug = quote_info.get("space_slug", "space")
    q_icon_type = quote_info.get("space_icon_type", "letter")
    q_icon_val = quote_info.get("space_icon_value", (q_space[:1] or "Q").upper())
    q_author = quote_info.get("author", "")
    q_date = quote_info.get("date_display", "")
    q_title = quote_info.get("title", "")
    q_excerpt = quote_info.get("excerpt", "")
    q_thumb = quote_info.get("thumb_url", "")
    is_cross_space = bool(q_space and q_space_slug != current_space_slug)

    tag_open = (
        f'<a class="md-quote-card" href="{_esc(q_url)}">'
        if q_url
        else '<div class="md-quote-card">'
    )
    tag_close = "</a>" if q_url else "</div>"

    parts = [tag_open]

    header_bits: list[str] = ['<div class="md-quote-header">']
    if q_space:
        icon_inner = render_inline_space_icon(q_icon_type, q_icon_val)
        header_bits.append(
            f'<span class="md-mini-avatar" data-seed="{_esc(q_space_slug)}">{icon_inner}</span>'
        )
        cross_cls = " md-quote-space--cross" if is_cross_space else ""
        header_bits.append(
            f'<span class="md-quote-space{cross_cls}">{_esc(q_space)}</span>'
        )
    if q_author:
        header_bits.append(f'<span class="md-quote-meta">@{_esc(q_author)}</span>')
    if q_date:
        header_bits.append(f'<span class="md-quote-meta">· {_esc(q_date)}</span>')
    header_bits.append("</div>")
    parts.append("".join(header_bits))

    if quote_info.get("has_explicit_title") and q_title:
        parts.append(f'<div class="md-quote-title">{_esc(q_title)}</div>')

    if q_excerpt and q_excerpt != q_title:
        parts.append(f'<p class="md-quote-text">{_esc(q_excerpt)}</p>')
    elif not quote_info.get("has_explicit_title") and q_title:
        parts.append(f'<p class="md-quote-text">{_esc(q_title)}</p>')

    if q_thumb:
        parts.append(
            f'<div class="md-quote-thumb"><img src="{_esc(q_thumb)}" alt="" loading="lazy"></div>'
        )

    parts.append(tag_close)
    return "\n".join(parts)


def get_parent_ref(meta: dict[str, Any]) -> Any:
    for key in ("reply_to", "replyTo", "in_reply_to", "inReplyTo", "parent", "parent_id", "parentId"):
        if meta.get(key):
            return meta[key]
    for rel_key in ("relations", "links", "refs", "references"):
        rel_list = meta.get(rel_key)
        if isinstance(rel_list, list):
            for item in rel_list:
                if isinstance(item, dict):
                    rtype = str(item.get("type") or item.get("rel") or item.get("kind") or "").lower()
                    if "reply" in rtype or "parent" in rtype:
                        return item
    return None


def build_thread_ancestors(
    entry: dict[str, Any],
    entry_lookup: dict[str, dict[str, Any]],
) -> list[dict[str, Any]]:
    """Walks upward through reply_to/parent links to reconstruct the thread
    ancestor chain in chronological order (oldest root first)."""
    ancestors: list[dict[str, Any]] = []
    visited: set[str] = {entry["id"]}
    curr = entry
    while True:
        parent_ref = get_parent_ref(curr["meta"])
        parent_info = resolve_entry_ref(parent_ref, entry_lookup)
        if not parent_info:
            break
        pid = parent_info["id"]
        if pid and pid in visited:
            break
        if pid:
            visited.add(pid)
        ancestors.append(parent_info)
        if parent_info["in_vault"] and pid in entry_lookup:
            curr = entry_lookup[pid]
        else:
            break
    ancestors.reverse()
    return ancestors


def build_thread_descendants(
    entry: dict[str, Any],
    children_map: dict[str, list[dict[str, Any]]],
) -> list[dict[str, Any]]:
    """Collects direct and nested replies below `entry` in chronological
    thread order, annotating each with its nesting depth."""
    result: list[dict[str, Any]] = []
    visited: set[str] = {entry["id"]}

    def _walk(parent_id: str, depth: int) -> None:
        kids = sorted(
            children_map.get(parent_id, []),
            key=lambda e: e["created"],
        )
        for child in kids:
            cid = child["id"]
            if cid in visited:
                continue
            visited.add(cid)
            result.append(
                {
                    "id": cid,
                    "url": child["permalink"],
                    "space_name": child["space_name"],
                    "space_slug": child["space_slug"],
                    "space_icon_type": child["space_icon"]["type"],
                    "space_icon_value": child["space_icon"]["value"],
                    "author": child["author"],
                    "date_display": child["date_display"],
                    "title": child["title"],
                    "has_explicit_title": child["has_explicit_title"],
                    "excerpt": child["excerpt"],
                    "body_html": child["rendered_body"],
                    "kind": child["kind"],
                    "depth": min(depth, 4),
                }
            )
            _walk(cid, depth + 1)

    _walk(entry["id"], 0)
    return result


def append_yaml_dict_list(fm: list[str], key: str, items: list[dict[str, Any]]) -> None:
    if not items:
        return
    fm.append(f"{key}:")
    for item in items:
        first = True
        for k, v in item.items():
            prefix = "  - " if first else "    "
            first = False
            if isinstance(v, bool):
                fm.append(f"{prefix}{k}: {'true' if v else 'false'}")
            elif isinstance(v, int):
                fm.append(f"{prefix}{k}: {v}")
            else:
                fm.append(f"{prefix}{k}: {yaml_quote(v)}")


def render_ssg_post(
    entry: dict[str, Any],
    entry_lookup: dict[str, dict[str, Any]],
    children_map: dict[str, list[dict[str, Any]]],
) -> str:
    """Produces a clean HTML content file with YAML front matter compatible
    with both Hugo and Jekyll, placing posts under /<space-slug>/<id>/."""
    meta = entry["meta"]
    pid = entry["id"]
    space_name = entry["space_name"]
    space_slug = entry["space_slug"]
    space_icon = entry["space_icon"]
    permalink = entry["permalink"]
    title = entry["title"]
    has_explicit_title = entry["has_explicit_title"]
    kind = entry["kind"]
    created_raw = entry["created"]
    updated_raw = str(meta.get("updated") or meta.get("modified") or "").strip()
    dt = parse_timestamp(created_raw)
    iso_date = dt.strftime("%Y-%m-%dT%H:%M:%SZ") if created_raw else "1970-01-01T00:00:00Z"

    author = entry["author"]
    bookmark_url = str(meta.get("url") or "").strip()
    raw_tags = meta.get("tags") or []
    tags = [str(t).strip() for t in raw_tags if str(t).strip()] if isinstance(raw_tags, list) else []

    ancestors = build_thread_ancestors(entry, entry_lookup)
    descendants = build_thread_descendants(entry, children_map)
    direct_reply_count = len(children_map.get(pid, []))
    immediate_parent = ancestors[-1] if ancestors else None

    fm: list[str] = [
        "---",
        "layout: post",
        f"title: {yaml_quote(title)}",
        f"has_explicit_title: {'true' if has_explicit_title else 'false'}",
        f"date: {iso_date}",
        f"slug: {yaml_quote(pid)}",
        f"url: {yaml_quote(permalink)}",
        f"permalink: {yaml_quote(permalink)}",
        f"categories: [{yaml_quote(space_slug)}]",
        f"space_slug: {yaml_quote(space_slug)}",
        f"spaces: [{yaml_quote(space_name)}]",
        f"space_icon_type: {yaml_quote(space_icon['type'])}",
        f"space_icon_value: {yaml_quote(space_icon['value'])}",
        f"kinds: [{yaml_quote(kind)}]",
        f"kind: {yaml_quote(kind)}",
        f"reply_count: {direct_reply_count}",
    ]
    if updated_raw:
        fm.append(f"lastmod: {parse_timestamp(updated_raw).strftime('%Y-%m-%dT%H:%M:%SZ')}")
    if author:
        fm.append(f"author: {yaml_quote(author)}")
    if bookmark_url and kind != "quote":
        fm.append(f"external_url: {yaml_quote(bookmark_url)}")
    if tags:
        fm.append("tags:")
        for tag in tags:
            fm.append(f"  - {yaml_quote(tag)}")
    if entry["attachments"]:
        fm.append("attachments:")
        for att in entry["attachments"]:
            fm.append(f"  - {yaml_quote(att['url'])}")

    if immediate_parent:
        fm.append("thread_parent:")
        fm.append(f"  url: {yaml_quote(immediate_parent['url'])}")
        fm.append(f"  space_name: {yaml_quote(immediate_parent['space_name'])}")
        fm.append(f"  space_slug: {yaml_quote(immediate_parent['space_slug'])}")
        fm.append(f"  space_icon_type: {yaml_quote(immediate_parent['space_icon_type'])}")
        fm.append(f"  space_icon_value: {yaml_quote(immediate_parent['space_icon_value'])}")
        fm.append(f"  author: {yaml_quote(immediate_parent['author'])}")
        fm.append(f"  date_display: {yaml_quote(immediate_parent['date_display'])}")
        fm.append(f"  title: {yaml_quote(immediate_parent['title'])}")
        fm.append(f"  excerpt: {yaml_quote(immediate_parent['excerpt'])}")

    ancestor_items = [
        {
            "id": a["id"],
            "url": a["url"],
            "space_name": a["space_name"],
            "space_slug": a["space_slug"],
            "space_icon_type": a["space_icon_type"],
            "space_icon_value": a["space_icon_value"],
            "author": a["author"],
            "date_display": a["date_display"],
            "title": a["title"],
            "has_explicit_title": a["has_explicit_title"],
            "excerpt": a["excerpt"],
            "body_html": entry_lookup[a["id"]]["rendered_body"]
            if a["in_vault"] and a["id"] in entry_lookup
            else (f"<p>{_esc(a['excerpt'])}</p>" if a["excerpt"] else ""),
        }
        for a in ancestors
    ]
    append_yaml_dict_list(fm, "thread_ancestors", ancestor_items)
    append_yaml_dict_list(fm, "thread_replies", descendants)
    fm.append("---")

    return "\n".join(fm) + "\n\n" + entry["rendered_body"] + "\n"


def collect_space(
    space_dir: Path,
    space_meta: dict[str, Any],
    slug_override: str | None = None,
) -> dict[str, Any] | None:
    name = str(space_meta.get("name") or space_dir.name).strip()
    slug = slug_override or slugify(name)
    entries_dir = find_entries_dir(space_dir)
    if entries_dir is None:
        print(f"  [skip] {space_dir.name}: no entries/ or posts/")
        return None

    drive_index = build_drive_index(space_dir)
    space_icon = resolve_space_icon(space_meta, space_dir, slug, drive_index)

    entries: list[dict[str, Any]] = []
    for entry_file in sorted(entries_dir.glob("*.html")):
        meta, raw_body = parse_frontmatter(
            entry_file.read_text(encoding="utf-8", errors="replace")
        )
        pid = str(meta.get("id") or entry_file.stem).strip()
        meta["id"] = pid
        title, has_explicit_title = derive_title(meta, raw_body)
        plain = strip_html(raw_body)
        excerpt = (plain[:180] + "…") if len(plain) > 183 else plain
        created = str(meta.get("created") or meta.get("date") or "").strip()
        author = str(meta.get("author") or space_meta.get("author") or "").strip()
        kind = str(meta.get("kind") or "note").strip()

        attachments = normalize_attachments(meta, slug, drive_index)
        first_img = next((a["url"] for a in attachments if a["media_kind"] == "image"), "")

        entries.append(
            {
                "id": pid,
                "meta": meta,
                "raw_body": raw_body,
                "rendered_body": "",
                "title": title,
                "has_explicit_title": has_explicit_title,
                "excerpt": excerpt,
                "created": created,
                "date_display": format_display_date(created),
                "date_prefix": parse_timestamp(created).strftime("%Y-%m-%d"),
                "author": author,
                "kind": kind,
                "space_dir": space_dir,
                "space_name": name,
                "space_slug": slug,
                "space_icon": space_icon,
                "drive_index": drive_index,
                "attachments": attachments,
                "thumb_url": first_img,
                "permalink": f"/{slug}/{pid}/",
            }
        )

    entries.sort(key=lambda e: e["created"], reverse=True)
    return {
        "dir": space_dir,
        "meta": space_meta,
        "name": name,
        "slug": slug,
        "space_icon": space_icon,
        "drive_index": drive_index,
        "description": str(space_meta.get("description") or "").strip(),
        "entries": entries,
    }


def prepare_rendered_bodies(
    spaces: list[dict[str, Any]],
    entry_lookup: dict[str, dict[str, Any]],
) -> None:
    """Rewrites links/media, extracts & renders quote cards (including cross-space),
    and attaches visible media blocks on every entry before thread serialization."""
    # First pass: resolve media & thumbnails so quote cards can show quoted image thumbnails
    for space in spaces:
        slug = space["slug"]
        drive_index = space["drive_index"]
        for entry in space["entries"]:
            body = rewrite_body_links(entry["raw_body"], slug, drive_index, entry_lookup)
            entry["_rewritten_body"] = body

            tracked = {a["url"] for a in entry["attachments"]}
            extra_media = collect_linked_drive_media(body, slug, drive_index, tracked)
            if extra_media:
                entry["attachments"].extend(extra_media)
                if not entry["thumb_url"]:
                    entry["thumb_url"] = next(
                        (a["url"] for a in extra_media if a["media_kind"] == "image"), ""
                    )

            if not entry["thumb_url"]:
                img_match = re.search(
                    r'<img\b[^>]*\bsrc=(["\'])([^"\']+)\1', body, re.IGNORECASE
                )
                if img_match:
                    entry["thumb_url"] = img_match.group(2)

    # Second pass: assemble final HTML body including bookmark card, body, quote cards, attachments
    for space in spaces:
        slug = space["slug"]
        for entry in space["entries"]:
            meta = entry["meta"]
            body = entry["_rewritten_body"]
            attachments_html = render_attachments_html(entry["attachments"], body)

            quote_refs = collect_quote_refs(meta, entry["raw_body"])
            quote_blocks: list[str] = []
            seen_quote_keys: set[str] = set()
            for qref in quote_refs:
                qinfo = resolve_entry_ref(qref, entry_lookup)
                if not qinfo:
                    continue
                qkey = f"{qinfo['id']}|{qinfo['url']}"
                if qkey in seen_quote_keys:
                    continue
                seen_quote_keys.add(qkey)
                qhtml = render_quote_card_html(qinfo, slug)
                if qhtml:
                    quote_blocks.append(qhtml)

            bookmark_url = str(meta.get("url") or "").strip()
            show_bookmark = bool(bookmark_url) and not (
                entry["kind"].lower() == "quote" and quote_blocks
            )

            parts: list[str] = []
            if show_bookmark:
                parts.append(
                    f'<a class="md-bookmark-card" href="{_esc(bookmark_url)}" rel="noopener noreferrer">'
                    '<span class="md-bookmark-label">'
                    '<svg viewBox="0 0 24 24" aria-hidden="true"><path d="M3.9 12c0-1.71 1.39-3.1 3.1-3.1h4V7H7c-2.76 0-5 2.24-5 5s2.24 5 5 5h4v-1.9H7c-1.71 0-3.1-1.39-3.1-3.1zM8 13h8v-2H8v2zm9-6h-4v1.9h4c1.71 0 3.1 1.39 3.1 3.1s-1.39 3.1-3.1 3.1h-4V17h4c2.76 0 5-2.24 5-5s-2.24-5-5-5z"/></svg>'
                    "Bookmark"
                    "</span>"
                    f'<span class="md-bookmark-url">{_esc(bookmark_url)}</span>'
                    "</a>"
                )
            if body:
                parts.append(body)
            if quote_blocks:
                parts.extend(quote_blocks)
            if attachments_html:
                parts.append(attachments_html)

            entry["rendered_body"] = "\n\n".join(parts)


def write_space_outputs(
    space: dict[str, Any],
    out_root: Path,
    entry_lookup: dict[str, dict[str, Any]],
    children_map: dict[str, list[dict[str, Any]]],
) -> None:
    slug = space["slug"]
    name = space["name"]
    space_icon = space["space_icon"]
    entries = space["entries"]

    # 1. Write posts into _posts/<space-slug>/YYYY-MM-DD-<id>.html
    posts_dir = out_root / "_posts" / slug
    posts_dir.mkdir(parents=True, exist_ok=True)
    for entry in entries:
        filename = f"{entry['date_prefix']}-{entry['id']}.html"
        rendered = render_ssg_post(entry, entry_lookup, children_map)
        (posts_dir / filename).write_text(rendered, encoding="utf-8")

    # 2. Write Hugo section index (_index.md) and Jekyll space index (index.html)
    space_page_dir = out_root / slug
    space_page_dir.mkdir(parents=True, exist_ok=True)

    hugo_sec = [
        "---",
        f"title: {yaml_quote(name)}",
        f"space_slug: {yaml_quote(slug)}",
        f"space_icon_type: {yaml_quote(space_icon['type'])}",
        f"space_icon_value: {yaml_quote(space_icon['value'])}",
    ]
    if space["description"]:
        hugo_sec.append(f"description: {yaml_quote(space['description'])}")
    hugo_sec.append("---\n")
    (space_page_dir / "_index.md").write_text("\n".join(hugo_sec), encoding="utf-8")

    jekyll_sec = [
        "---",
        "layout: page",
        f"title: {yaml_quote(name)}",
        f"space_slug: {yaml_quote(slug)}",
        f"space_icon_type: {yaml_quote(space_icon['type'])}",
        f"space_icon_value: {yaml_quote(space_icon['value'])}",
    ]
    if space["description"]:
        jekyll_sec.append(f"description: {yaml_quote(space['description'])}")
    jekyll_sec.append("---\n")
    (space_page_dir / "index.html").write_text("\n".join(jekyll_sec), encoding="utf-8")

    # 3. Copy space drive/ (and any extra files/media folders) into drive/<space-slug>/
    drive_out = out_root / "drive" / slug
    for folder_name, src_dir in space["drive_index"]["source_dirs"]:
        dest = drive_out if folder_name == "drive" else (drive_out / folder_name)
        shutil.copytree(src_dir, dest, dirs_exist_ok=True)

    if space_icon.get("copy_src") and space_icon.get("copy_dest"):
        drive_out.mkdir(parents=True, exist_ok=True)
        shutil.copy2(space_icon["copy_src"], drive_out / space_icon["copy_dest"])

    print(f"  [ok] {name}: {len(entries)} post(s) -> /{slug}/<id>/")


def install_theme_and_configs(
    spaces: list[dict[str, Any]],
    out_root: Path,
    site_title: str,
    single_space: dict[str, Any] | None = None,
) -> None:
    if not TEMPLATE_DIR.is_dir():
        sys.exit(f"error: template directory not found at {TEMPLATE_DIR}")

    mount_blocks: list[str] = []
    for s in spaces:
        slug = s["slug"]
        mount_blocks.append(
            f'[[module.mounts]]\n  source = "{slug}/_index.md"\n  target = "content/{slug}/_index.md"'
        )
        mount_blocks.append(
            f'[[module.mounts]]\n  source = "_posts/{slug}"\n  target = "content/{slug}"'
        )

    # Ensure drive/ exists so Hugo's static mount never fails on vaults without media
    (out_root / "drive").mkdir(parents=True, exist_ok=True)

    brand_icon_type = single_space["space_icon"]["type"] if single_space else "letter"
    brand_icon_value = single_space["space_icon"]["value"] if single_space else "C"

    hugo_tpl = (TEMPLATE_DIR / "config" / "hugo.toml.in").read_text(encoding="utf-8")
    hugo_cfg = (
        hugo_tpl.replace("__SITE_TITLE__", json.dumps(site_title, ensure_ascii=False))
        .replace("__BRAND_ICON_TYPE__", json.dumps(brand_icon_type, ensure_ascii=False))
        .replace("__BRAND_ICON_VALUE__", json.dumps(brand_icon_value, ensure_ascii=False))
        .replace("__SPACE_MOUNTS__", "\n\n".join(mount_blocks))
    )
    (out_root / "hugo.toml").write_text(hugo_cfg, encoding="utf-8")

    jekyll_tpl = (TEMPLATE_DIR / "config" / "_config.yml.in").read_text(encoding="utf-8")
    jekyll_cfg = (
        jekyll_tpl.replace("__SITE_TITLE__", yaml_quote(site_title))
        .replace("__BRAND_ICON_TYPE__", yaml_quote(brand_icon_type))
        .replace("__BRAND_ICON_VALUE__", yaml_quote(brand_icon_value))
    )
    (out_root / "_config.yml").write_text(jekyll_cfg, encoding="utf-8")

    (out_root / "_index.md").write_text(
        f"---\ntitle: {yaml_quote(site_title)}\n---\n", encoding="utf-8"
    )
    (out_root / "index.html").write_text(
        f"---\nlayout: home\ntitle: {yaml_quote(site_title)}\n---\n", encoding="utf-8"
    )

    shutil.copytree(TEMPLATE_DIR / "assets", out_root / "assets", dirs_exist_ok=True)
    shutil.copytree(TEMPLATE_DIR / "hugo" / "layouts", out_root / "layouts", dirs_exist_ok=True)
    shutil.copytree(TEMPLATE_DIR / "jekyll" / "_layouts", out_root / "_layouts", dirs_exist_ok=True)
    shutil.copytree(TEMPLATE_DIR / "jekyll" / "_includes", out_root / "_includes", dirs_exist_ok=True)


def main(vault: Path, out: Path) -> None:
    if not vault.exists() or not vault.is_dir():
        sys.exit(f"error: {vault} is not a directory")

    out.mkdir(parents=True, exist_ok=True)
    if (out / "_posts").exists():
        shutil.rmtree(out / "_posts")

    raw_spaces: list[tuple[Path, dict[str, Any]]] = []
    direct_meta = read_space_meta(vault)
    if direct_meta is not None and find_entries_dir(vault) is not None:
        print(f"Single-space mode: {vault.name}")
        raw_spaces.append((vault, direct_meta))
    else:
        print(f"Vault mode: {vault}")
        for child in sorted(vault.iterdir()):
            if not child.is_dir():
                continue
            meta = read_space_meta(child)
            if meta is not None:
                raw_spaces.append((child, meta))

    if not raw_spaces:
        print("No spaces found. Nothing to generate.")
        print("  (expected <vault>/<space-id>/space.json or space.html)")
        return

    collected: list[dict[str, Any]] = []
    entry_lookup: dict[str, dict[str, Any]] = {}
    used_slugs: set[str] = set()

    for space_dir, meta in raw_spaces:
        base_slug = slugify(str(meta.get("name") or space_dir.name).strip())
        slug = base_slug
        n = 2
        while slug in used_slugs:
            slug = f"{base_slug}-{n}"
            n += 1
        used_slugs.add(slug)

        space_data = collect_space(space_dir, meta, slug_override=slug)
        if space_data is None:
            continue
        collected.append(space_data)
        for entry in space_data["entries"]:
            entry_lookup[entry["id"]] = entry
            entry_lookup[f"{slug}/{entry['id']}"] = entry
            entry_lookup[f"{space_dir.name}/{entry['id']}"] = entry

    prepare_rendered_bodies(collected, entry_lookup)

    children_map: dict[str, list[dict[str, Any]]] = {}
    for space_data in collected:
        for entry in space_data["entries"]:
            parent_ref = get_parent_ref(entry["meta"])
            parent_info = resolve_entry_ref(parent_ref, entry_lookup)
            if parent_info and parent_info["in_vault"] and parent_info["id"]:
                children_map.setdefault(parent_info["id"], []).append(entry)

    for space_data in collected:
        write_space_outputs(space_data, out, entry_lookup, children_map)

    single_space = collected[0] if len(collected) == 1 else None
    site_title = single_space["name"] if single_space else "Cartoria"
    install_theme_and_configs(collected, out, site_title, single_space=single_space)
    print(f"\nGenerated {len(collected)} space(s) into {out} (Hugo & Jekyll ready)")


if __name__ == "__main__":
    if len(sys.argv) != 3:
        sys.exit("Usage: static_site.py <vault-or-space-dir> <output-dir>")
    main(Path(sys.argv[1]), Path(sys.argv[2]))