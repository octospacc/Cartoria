#!/usr/bin/env python3
"""
bsky2vault.py — convert a Bluesky / atproto CAR repository export into a
vault-app space zip.

Layout produced (matches VaultStore.importSpaceZip):

    <spaceId>/space.html            frontmatter {id,name,icon,created} + <h1>
    <spaceId>/posts/<postId>.html   frontmatter {id,kind,created,parent,
                                                 quotedPostId?,...}
    <spaceId>/drive/<fileId>.<ext>  downloaded image/video blobs
    <spaceId>/drive_meta.json       {fileId: {name, created}}

Quotes:
  * Own-repo quotes (quoted post is in this export) → `quotedPostId` in
    frontmatter; no HTML blockquote. The app looks up the referenced post
    and renders it as an inner card.
  * External quotes (quoted post is another account's) → semantic
    <blockquote data-author data-uri>…</blockquote> in the post body. The
    app parses this into a structured QuotedExternal on load and renders
    it as an inner card.

Media caching:
  Blobs are stored by CID under <car>.cache/<did>/<cid>. Content-addressed,
  so a cache hit is guaranteed to match the requested blob. Re-runs and
  incremental exports reuse the cache.

Usage:
    pip install cbor2 requests
    python bsky2vault.py backup.car -o bluesky.zip
    python bsky2vault.py backup.car -o bluesky.zip --no-fetch-quotes
    python bsky2vault.py backup.car -o bluesky.zip --no-media
    python bsky2vault.py backup.car --limit 20 -v
"""

from __future__ import annotations

import argparse
import base64
import json
import os
import re
import sys
import time
# import uuid
import zipfile
from datetime import datetime, timezone
from pathlib import Path
from typing import Any

try:
    import cbor2
except ImportError:
    sys.exit("Missing dependency. Run: pip install cbor2")
try:
    import requests
except ImportError:
    sys.exit("Missing dependency. Run: pip install requests")


def uuid7(unix_ms=None):
    if unix_ms is None:
        unix_ms = int(time.time() * 1000)
    unix_ms &= 0xFFFFFFFFFFFF
    rand_a = int.from_bytes(os.urandom(2), "big") & 0x0FFF
    rand_b = int.from_bytes(os.urandom(8), "big") & 0x3FFFFFFFFFFFFFFF
    t_high = (unix_ms >> 16) & 0xFFFFFFFF
    t_mid = unix_ms & 0xFFFF
    seg4 = (0b10 << 14) | ((rand_b >> 48) & 0x3FFF)
    seg5 = rand_b & 0xFFFFFFFFFFFF
    return f"{t_high:08x}-{t_mid:04x}-7{rand_a:03x}-{seg4:04x}-{seg5:012x}"


# ── CAR / CID primitives ───────────────────────────────────────────────────

def read_uvarint(buf: bytes, pos: int) -> tuple[int, int]:
    x = 0
    s = 0
    while True:
        if pos >= len(buf):
            raise ValueError("truncated uvarint")
        b = buf[pos]
        pos += 1
        if b < 0x80:
            return x | (b << s), pos
        x |= (b & 0x7F) << s
        s += 7


def _cid_str(raw: bytes) -> str:
    return "b" + base64.b32encode(raw).decode().lower().rstrip("=")


def parse_cid(buf: bytes, pos: int) -> tuple[str, int]:
    start = pos
    if buf[pos] == 0x12 and buf[pos + 1] == 0x20:
        pos += 34
        return _cid_str(buf[start:pos]), pos
    _version, pos = read_uvarint(buf, pos)
    _codec, pos = read_uvarint(buf, pos)
    _mh_code, pos = read_uvarint(buf, pos)
    mh_len, pos = read_uvarint(buf, pos)
    pos += mh_len
    return _cid_str(buf[start:pos]), pos


def cid_of(v: Any) -> str:
    if isinstance(v, cbor2.CBORTag) and v.tag == 42:
        b = bytes(v.value)
        return _cid_str(b[1:] if b and b[0] == 0 else b)
    if isinstance(v, (bytes, bytearray)):
        b = bytes(v)
        return _cid_str(b[1:] if b and b[0] == 0 else b)
    if isinstance(v, dict) and "$link" in v:
        return str(v["$link"])
    return str(v)


def read_car(path: str) -> tuple[list[str], dict[str, bytes]]:
    data = open(path, "rb").read()
    pos = 0
    hlen, pos = read_uvarint(data, pos)
    header = cbor2.loads(data[pos:pos + hlen])
    pos += hlen
    roots = [cid_of(r) for r in header.get("roots", [])]
    blocks: dict[str, bytes] = {}
    while pos < len(data):
        blen, pos = read_uvarint(data, pos)
        if blen == 0:
            break
        chunk = data[pos:pos + blen]
        pos += blen
        cid, off = parse_cid(chunk, 0)
        blocks[cid] = chunk[off:]
    return roots, blocks


def decode(blocks: dict[str, bytes], cid: str) -> Any:
    return cbor2.loads(blocks[cid])


# ── MST walk ───────────────────────────────────────────────────────────────

def walk_mst(
    blocks: dict[str, bytes],
    cid: str,
    prefix: bytes,
    out: list[tuple[str, str]],
    depth: int = 0,
) -> None:
    if depth > 64:
        return
    node = decode(blocks, cid)
    left = node.get("l")
    if left is not None:
        walk_mst(blocks, cid_of(left), prefix, out, depth + 1)
    prev_key = prefix
    for e in node.get("e", []):
        key = prev_key[: int(e["p"])] + bytes(e["k"])
        out.append((key.decode("utf-8", "replace"), cid_of(e["v"])))
        tree = e.get("t")
        if tree is not None:
            walk_mst(blocks, cid_of(tree), key, out, depth + 1)
        prev_key = key


def enumerate_records(
    roots: list[str], blocks: dict[str, bytes]
) -> tuple[str | None, list[tuple[str, str]]]:
    did: str | None = None
    for root in roots:
        try:
            commit = decode(blocks, root)
        except Exception:
            continue
        if not isinstance(commit, dict) or "data" not in commit:
            continue
        did = commit.get("did") or did
        paths: list[tuple[str, str]] = []
        walk_mst(blocks, cid_of(commit["data"]), b"", paths)
        if paths:
            return did, paths
    print("warning: could not walk MST; falling back to flat record scan "
          "(reply threading will be lost)", file=sys.stderr)
    flat: list[tuple[str, str]] = []
    for cid, raw in blocks.items():
        try:
            obj = cbor2.loads(raw)
        except Exception:
            continue
        if isinstance(obj, dict) and obj.get("$type") == "app.bsky.feed.post":
            flat.append((f"app.bsky.feed.post/{cid}", cid))
    return did, flat


# ── HTML rendering ─────────────────────────────────────────────────────────

def esc(s: str) -> str:
    return (s.replace("&", "&amp;").replace("<", "&lt;").replace(">", "&gt;")
             .replace('"', "&quot;").replace("'", "&#39;"))


def render_facets(text: str, facets: list[dict]) -> str:
    """Turn plain text + Bluesky facets into HTML with <a> tags.

    Facet byte ranges are UTF-8 byte offsets, so the whole function works
    on the encoded bytes, not on Python str indices. Multibyte characters
    (emoji, CJK) would otherwise shift all subsequent ranges.

    Feature types handled:
      * app.bsky.richtext.facet#link    -> <a href="uri">
      * app.bsky.richtext.facet#mention -> <a href="bsky.app/profile/did">
      * app.bsky.richtext.facet#tag     -> <a href="bsky.app/hashtag/tag">

    Unknown feature types are rendered as plain text. Overlapping or
    out-of-range facets are dropped.
    """
    if not facets:
        return esc(text)

    # Sort by start byte; drop anything malformed before we emit.
    indexed: list[tuple[int, int, dict]] = []
    for f in facets:
        if not isinstance(f, dict):
            continue
        idx = f.get("index")
        if not isinstance(idx, dict):
            continue
        try:
            s = int(idx.get("byteStart", 0))
            e = int(idx.get("byteEnd", 0))
        except (TypeError, ValueError):
            continue
        if e <= s:
            continue
        indexed.append((s, e, f))
    indexed.sort(key=lambda t: t[0])

    data = text.encode("utf-8")
    out = bytearray()
    pos = 0
    for s, e, f in indexed:
        if s < pos or e > len(data):
            continue
        if s > pos:
            out.extend(esc(data[pos:s].decode("utf-8", "replace")).encode())
        display = data[s:e].decode("utf-8", "replace")

        # Only real URL links get wrapped in <a>. Mentions and hashtags
        # pass through as plaintext — see _facet_link_href's docstring.
        href = _facet_link_href(f)
        if href:
            shown = _expand_truncated_url(display, href)
            out.extend(f'<a href="{esc(href)}">{esc(shown)}</a>'.encode())
        else:
            out.extend(esc(display).encode())
        pos = e
    if pos < len(data):
        out.extend(esc(data[pos:].decode("utf-8", "replace")).encode())
    return out.decode("utf-8")


# def _facet_href(facet: dict) -> str | None:
#     """Extract the first usable target URL from a facet's features."""
#     for ft in facet.get("features") or []:
#         if not isinstance(ft, dict):
#             continue
#         t = ft.get("$type")
#         if t == "app.bsky.richtext.facet#link":
#             uri = ft.get("uri")
#             if uri:
#                 return str(uri)
#         elif t == "app.bsky.richtext.facet#mention":
#             did = ft.get("did")
#             if did:
#                 return f"https://bsky.app/profile/{did}"
#         elif t == "app.bsky.richtext.facet#tag":
#             tag = ft.get("tag")
#             if tag:
#                 return f"https://bsky.app/hashtag/{tag}"
#     return None


def _facet_link_href(facet: dict) -> str | None:
    """Extract a URL from a facet's #link feature, or None.

    #mention and #tag features are deliberately not returned: mentions
    are conversational addresses (`@alice.bsky.social`) and hashtags are
    already surfaced as post.tags — rendering either as <a> would take the
    reader out of the vault to a Bluesky page they don't need. Only real
    URL links benefit from an anchor, because the *target* differs from the
    display (arbitrary client-side truncation).
    """
    for ft in facet.get("features") or []:
        if not isinstance(ft, dict):
            continue
        if ft.get("$type") == "app.bsky.richtext.facet#link":
            uri = ft.get("uri")
            if uri:
                return str(uri)
    return None


def _expand_truncated_url(display: str, href: str) -> str:
    """If [display] is a truncated form of [href], return [href].

    Distinguishes two cases the app cares about differently:
      * display = "example.com/…"           -> href   (truncation, expand)
      * display = "this article"            -> "this article" (label, keep)

    The heuristic: strip a trailing ellipsis and whitespace, then check
    if what remains appears inside the href. A true label like "this
    article" won't match anything in the URL; a truncated URL will.
    """
    d = display.strip()
    for suffix in ("…", "...", ".."):
        if d.endswith(suffix):
            d = d[: -len(suffix)]
            break
    d = d.strip().rstrip("/").strip()
    if not d:
        return display
    if d.lower() in href.lower():
        return href
    return display


def body_to_html(text: str, facets: list[dict] | None = None) -> str:
    if not text:
        return ""
    rendered = render_facets(text, facets or [])
    stripped = rendered.strip()
    if not stripped:
        return ""
    paras = re.split(r"\n\s*\n", stripped)
    out = []
    for para in paras:
        lines = "<br>".join(para.split("\n"))
        out.append(f"<p>{lines}</p>")
    return "\n".join(out)


def make_document(meta: dict[str, Any], body: str) -> str:
    return "<!---\n" + json.dumps(meta, indent=2, ensure_ascii=False) + "\n--->\n\n" + body


def render_quotes_as_blockquote(quotes: list[dict[str, Any]]) -> str:
    """Serialise external quotes as <blockquote> HTML.

    [quotes] items are dicts with optional keys: author, uri, text.
    Multiple quotes are emitted sequentially; the app parses them all.
    """
    if not quotes:
        return ""
    parts: list[str] = []
    for q in quotes:
        attrs = ""
        if q.get("author"):
            attrs += f' data-author="{esc(q["author"])}"'
        if q.get("uri"):
            attrs += f' data-uri="{esc(q["uri"])}"'
        text = esc(q.get("text") or "")
        parts.append(f"<blockquote{attrs}>{text}</blockquote>")
    return "\n".join(parts)


# ── Media helpers ──────────────────────────────────────────────────────────

MIME_EXT = {
    "image/jpeg": "jpg", "image/jpg": "jpg", "image/png": "png",
    "image/webp": "webp", "image/gif": "gif", "image/avif": "avif",
    "image/heic": "heic",
    "video/mp4": "mp4", "video/quicktime": "mov", "video/webm": "webm",
    "audio/mpeg": "mp3", "audio/mp4": "m4a", "audio/wav": "wav",
    "application/pdf": "pdf",
}


def ext_for(mime: str) -> str:
    return MIME_EXT.get((mime or "").lower(), "bin")


def blob_parts(blob: Any) -> tuple[str | None, str, int]:
    if not isinstance(blob, dict):
        return None, "application/octet-stream", 0
    ref = blob.get("ref")
    cid = cid_of(ref) if ref is not None else None
    return cid, blob.get("mimeType") or "application/octet-stream", int(blob.get("size") or 0)


class MediaCache:
    def __init__(self, root: Path, did: str, verbose: bool = False,
                 bypass_read: bool = False) -> None:
        self.dir = root / did.replace(":", "_").replace("/", "_")
        self.dir.mkdir(parents=True, exist_ok=True)
        self.verbose = verbose
        self.bypass_read = bypass_read
        self.hits = 0
        self.writes = 0

    def path(self, cid: str) -> Path:
        return self.dir / cid

    def get(self, cid: str, expected_size: int = 0) -> bytes | None:
        if self.bypass_read:
            return None
        p = self.path(cid)
        if not p.is_file():
            return None
        try:
            data = p.read_bytes()
        except OSError:
            return None
        if expected_size and len(data) != expected_size:
            if self.verbose:
                print(f"  ! cache mismatch for {cid[:16]}…; re-downloading",
                      file=sys.stderr)
            try:
                p.unlink()
            except OSError:
                pass
            return None
        self.hits += 1
        return data

    def put(self, cid: str, data: bytes) -> None:
        p = self.path(cid)
        tmp = p.with_suffix(".tmp")
        tmp.write_bytes(data)
        os.replace(tmp, p)
        self.writes += 1


class MediaFetcher:
    def __init__(self, session: requests.Session, pds_override: str | None,
                 cache: MediaCache, delay: float, verbose: bool) -> None:
        self.s = session
        self.pds_override = pds_override
        self.cache = cache
        self.delay = delay
        self.verbose = verbose
        self._pds_cache: dict[str, str] = {}

    def resolve_pds(self, did: str) -> str:
        if self.pds_override:
            return self.pds_override.rstrip("/")
        if did in self._pds_cache:
            return self._pds_cache[did]
        url = (f"https://{did[8:].replace('%3A', ':')}/.well-known/did.json"
               if did.startswith("did:web:") else f"https://plc.directory/{did}")
        pds = ""
        try:
            doc = self.s.get(url, timeout=20).json()
            for svc in doc.get("service", []):
                if str(svc.get("id", "")).endswith("#atproto_pds"):
                    ep = svc.get("serviceEndpoint")
                    pds = ep if isinstance(ep, str) else (ep or {}).get("url", "")
                    break
        except Exception as exc:
            if self.verbose:
                print(f"  ! PDS resolve failed for {did}: {exc}", file=sys.stderr)
        self._pds_cache[did] = pds.rstrip("/")
        return self._pds_cache[did]

    def fetch(self, did: str, cid: str, mime: str, size: int = 0) -> bytes | None:
        cached = self.cache.get(cid, expected_size=size)
        if cached is not None:
            return cached

        if self.delay:
            time.sleep(self.delay)

        pds = self.resolve_pds(did)
        candidates: list[str] = []
        if pds:
            candidates.append(
                f"{pds}/xrpc/com.atproto.sync.getBlob?did={did}&cid={cid}")
        if (mime or "").startswith("image/"):
            candidates.append(
                f"https://cdn.bsky.app/img/feed_fullsize/plain/{did}/{cid}")

        is_video = (mime or "").startswith("video/")
        timeout = 300 if is_video else 60
        chunk = 256 * 1024

        for url in candidates:
            for attempt in range(3):
                try:
                    with self.s.get(url, timeout=timeout,
                                    allow_redirects=True, stream=True) as r:
                        if r.status_code == 200:
                            data = b"".join(r.iter_content(chunk_size=chunk))
                            if data:
                                self.cache.put(cid, data)
                                return data
                        if r.status_code in (400, 404):
                            break
                except requests.RequestException:
                    pass
                time.sleep(1.5 * (attempt + 1))
            if self.verbose:
                print(f"  ! blob {cid[:16]}… failed from {url.split('?')[0]}",
                      file=sys.stderr)
        return None


# ── External quote fetcher ─────────────────────────────────────────────────

class QuoteCache:
    """Fetch external quote posts via public.api.bsky.app and cache by URI.

    Bluesky's `app.bsky.embed.record` only stores the referenced post's
    URI and CID, not its content. This class resolves URIs into
    {handle, text} via `app.bsky.feed.getPosts`, batching 25 at a time.
    """

    API = "https://public.api.bsky.app/xrpc/app.bsky.feed.getPosts"

    def __init__(self, session: requests.Session, cache_path: Path,
                 delay: float = 0.2, verbose: bool = False) -> None:
        self.s = session
        self.path = cache_path
        self.delay = delay
        self.verbose = verbose
        self.data: dict[str, dict[str, str]] = {}
        if cache_path.exists():
            try:
                self.data = json.loads(cache_path.read_text())
            except Exception:
                self.data = {}

    def get(self, uri: str) -> dict[str, str]:
        return self.data.get(uri, {})

    def fetch_all(self, uris: list[str]) -> int:
        """Fetch every URI not already in the cache. Returns fetch count."""
        todo = [u for u in dict.fromkeys(uris) if u not in self.data]
        if not todo:
            return 0
        fetched = 0
        for i in range(0, len(todo), 25):
            batch = todo[i:i + 25]
            try:
                r = self.s.get(
                    self.API,
                    params={"uris": ",".join(batch)},
                    timeout=30,
                )
                if r.status_code == 200:
                    payload = r.json()
                    for post in payload.get("posts", []):
                        uri = post.get("uri", "")
                        if not uri:
                            continue
                        self.data[uri] = {
                            "handle": (post.get("author") or {}).get("handle", "") or "",
                            "text": ((post.get("record") or {}).get("text") or "").strip(),
                        }
                        fetched += 1
                elif self.verbose:
                    print(f"  ! quote batch HTTP {r.status_code}",
                          file=sys.stderr)
            except Exception as exc:
                if self.verbose:
                    print(f"  ! quote batch error: {exc}", file=sys.stderr)
            if self.delay:
                time.sleep(self.delay)
        if fetched:
            try:
                self.path.write_text(json.dumps(self.data, indent=2,
                                                ensure_ascii=False))
            except OSError:
                pass
        return fetched


# ── Post extraction ────────────────────────────────────────────────────────

HASHTAG_RE = re.compile(r"(?<![\w#])#([A-Za-z0-9_]+)")


def to_created_ms(iso):
    """Parse an ISO8601 timestamp into Unix milliseconds.

    Returns None on failure, so uuid7() can fall back to the current
    time. Handles the trailing `Z` that atproto timestamps always use,
    and treats anything unparseable (empty, null, garbage) as "unknown"
    rather than raising.
    """
    if not iso:
        return None
    try:
        dt = datetime.fromisoformat(iso.replace("Z", "+00:00"))
        return int(dt.timestamp() * 1000)
    except (ValueError, AttributeError, TypeError):
        return None


def now_iso() -> str:
    return datetime.now(timezone.utc).isoformat().replace("+00:00", "Z")


def embeds_of(rec: dict[str, Any]) -> list[dict[str, Any]]:
    e = rec.get("embed")
    if not isinstance(e, dict):
        return []
    if e.get("$type") == "app.bsky.embed.recordWithMedia":
        return [x for x in (e.get("media"), e.get("record")) if isinstance(x, dict)]
    return [e]


def main() -> int:
    ap = argparse.ArgumentParser(
        description="Convert a Bluesky CAR export to a vault-app space zip.")
    ap.add_argument("car", help="path to the .car repository export")
    ap.add_argument("-o", "--out", help="output zip path")
    ap.add_argument("--space-name", default=None,
                    help="space name (default: profile displayName, else 'Bluesky')")
    ap.add_argument("--icon", default="🦋", help="space emoji (default: 🦋)")
    ap.add_argument("--pds", default=None,
                    help="override PDS host for blob downloads")
    ap.add_argument("--no-media", action="store_true",
                    help="skip downloading image/video blobs")
    ap.add_argument("--no-fetch-quotes", action="store_true",
                    help="do not resolve external quotes via public.api.bsky.app "
                         "(they'll render as 'Tap to view the quoted post')")
    ap.add_argument("--limit", type=int, default=0,
                    help="only convert the first N posts (testing)")
    ap.add_argument("--delay", type=float, default=0.15,
                    help="seconds between fresh downloads (default 0.15)")
    ap.add_argument("--cache-dir", default=None,
                    help="media cache directory (default: <car>.cache/)")
    ap.add_argument("--no-cache", action="store_true",
                    help="ignore existing media cache")
    ap.add_argument("--dry-run", action="store_true",
                    help="parse and report, write nothing")
    ap.add_argument("-v", "--verbose", action="store_true")
    args = ap.parse_args()

    if not os.path.isfile(args.car):
        sys.exit(f"not a file: {args.car}")

    print(f"reading {args.car} …")
    roots, blocks = read_car(args.car)
    print(f"  {len(blocks)} blocks, {len(roots)} root(s)")

    did, records = enumerate_records(roots, blocks)
    if not did:
        sys.exit("could not determine repo DID from the CAR commit")
    print(f"  repo did: {did}")

    raw_post_count = 0
    for _cid, raw in blocks.items():
        try:
            obj = cbor2.loads(raw)
        except Exception:
            continue
        if isinstance(obj, dict) and obj.get("$type") == "app.bsky.feed.post":
            raw_post_count += 1
    print(f"  {len(records)} records in MST, {raw_post_count} post records in raw blocks")
    malformed = sum(1 for k, _ in records if not k.split("/", 1)[0].startswith("app."))
    if malformed:
        print(f"  warning: {malformed} MST key(s) have an unexpected collection "
              f"prefix (possible walk bug)", file=sys.stderr)

    profile: dict[str, Any] = {}
    posts: list[dict[str, Any]] = []

    for key, cid in records:
        if key == "app.bsky.actor.profile/self":
            try:
                profile = decode(blocks, cid) or {}
            except Exception:
                profile = {}
            continue
        collection, _, rkey = key.partition("/")
        if collection != "app.bsky.feed.post":
            continue
        try:
            rec = decode(blocks, cid)
        except Exception:
            continue
        if not isinstance(rec, dict) or not rec.get("createdAt"):
            continue

        # ← New: extract the post's creation time as milliseconds since epoch
        try:
            created_dt = datetime.fromisoformat(
                rec["createdAt"].replace("Z", "+00:00"))
            created_ms = int(created_dt.timestamp() * 1000)
        except (ValueError, AttributeError) as e:
            print(f"  ! bad createdAt {rec['createdAt']!r}: {e}",
                file=sys.stderr)
            created_ms = int(time.time() * 1000)

        posts.append({
            "uri": f"at://{did}/{collection}/{rkey}",
            "rkey": rkey,
            "rec": rec,
            "id": str(uuid7(created_ms)),
            "created": rec["createdAt"],
            "files": [],
            "embed_files": [],
            "link": None,
            "quoted_post_id": None,
            "quoted_external": None,
        })

    posts.sort(key=lambda p: p["created"])
    if args.limit:
        posts = posts[: args.limit]
    print(f"  {len(posts)} posts")

    by_uri = {p["uri"]: p for p in posts}

    # Pass 2: reply parents.
    missing_same_repo = 0
    missing_external = 0
    missing_samples: list[str] = []
    for p in posts:
        reply = p["rec"].get("reply")
        if not isinstance(reply, dict):
            continue
        parent_uri = (reply.get("parent") or {}).get("uri", "")
        root_uri = (reply.get("root") or {}).get("uri", "")
        parent = by_uri.get(parent_uri)
        if parent is None:
            parent = by_uri.get(root_uri)
        if parent is not None and parent is not p:
            p["parent"] = parent["id"]
            continue
        if parent_uri.startswith(f"at://{did}/"):
            missing_same_repo += 1
            if args.verbose and len(missing_samples) < 10:
                missing_samples.append(parent_uri)
        else:
            missing_external += 1
    if missing_same_repo:
        print(f"  warning: {missing_same_repo} replies point to posts that "
              f"should be in this repo but were not found", file=sys.stderr)
        for s in missing_samples:
            print(f"    {s}", file=sys.stderr)
    if missing_external:
        print(f"  note: {missing_external} replies target another user's post "
              f"(not in this export) — left at top level")

    # Pass 3: classify embeds (quotes + external link cards).
    external_quote_uris: list[str] = []
    for p in posts:
        rec = p["rec"]
        for e in embeds_of(rec):
            t = e.get("$type")
            if t == "app.bsky.embed.external" and isinstance(e.get("external"), dict):
                ext = e["external"]
                thumb = ext.get("thumb")
                thumb_url = None
                if isinstance(thumb, dict):
                    tc, _, _ = blob_parts(thumb)
                    if tc:
                        thumb_url = f"https://cdn.bsky.app/img/feed_thumbnail/plain/{did}/{tc}"
                p["link"] = (
                    ext.get("uri") or "",
                    ext.get("title") or "",
                    ext.get("description") or "",
                    thumb_url,
                )
            elif t == "app.bsky.embed.record" and isinstance(e.get("record"), dict):
                q_uri = e["record"].get("uri") or ""
                q_post = by_uri.get(q_uri)
                if q_post is not None:
                    # Own-repo quote → metadata reference
                    p["quoted_post_id"] = q_post["id"]
                elif q_uri:
                    # External quote → resolve via cache (later pass).
                    p["quoted_external"] = {"uri": q_uri, "text": "",
                                            "author": ""}
                    external_quote_uris.append(q_uri)

    # Resolve external quote content.
    if external_quote_uris and not args.no_fetch_quotes and not args.dry_run:
        if args.cache_dir:
            cache_root = Path(args.cache_dir)
        else:
            cache_root = Path(args.car + ".cache")
        cache_root.mkdir(parents=True, exist_ok=True)
        quote_cache = QuoteCache(
            requests.Session(),
            cache_root / "external_quotes.json",
            delay=args.delay,
            verbose=args.verbose,
        )
        print(f"  resolving {len(set(external_quote_uris))} external quote(s) …")
        n = quote_cache.fetch_all(external_quote_uris)
        print(f"    fetched {n} new quote record(s)")
        for p in posts:
            if not p["quoted_external"]:
                continue
            info = quote_cache.get(p["quoted_external"]["uri"])
            if info:
                p["quoted_external"]["author"] = info.get("handle", "") or ""
                p["quoted_external"]["text"] = info.get("text", "") or ""

    space_id = str(uuid7())
    space_name = (args.space_name
                  or (profile.get("displayName") or "").strip()
                  or "Bluesky")
    created_space = now_iso()

    zip_path = args.out or f"bluesky-{datetime.now().strftime('%Y%m%d-%H%M%S')}.zip"

    if args.dry_run:
        print(f"\n[dry run] space '{space_name}' {args.icon} id={space_id}")
        for p in posts:
            kind = "bookmark" if p["link"] else "note"
            marker = ""
            if p["quoted_post_id"]:
                marker = " [quote→own]"
            elif p["quoted_external"]:
                marker = " [quote→ext]"
            print(f"  {p['created']}  {kind:8}  "
                  f"{'reply → ' + p['parent'][:8] if p.get('parent') else 'root':16}  "
                  f"{(p['rec'].get('text') or '').strip().splitlines()[0][:50] if p['rec'].get('text') else '(media)'}{marker}")
        return 0

    # Media cache + fetcher.
    if args.cache_dir:
        cache_root = Path(args.cache_dir)
    else:
        cache_root = Path(args.car + ".cache")
    cache_root.mkdir(parents=True, exist_ok=True)

    session = requests.Session()
    session.headers["User-Agent"] = "bsky2vault/1.2 (vault-app importer)"

    cache = MediaCache(cache_root, did,
                       verbose=args.verbose,
                       bypass_read=args.no_cache)
    print(f"  cache: {cache_root}")

    fetcher = MediaFetcher(session, args.pds, cache, args.delay, args.verbose)

    drive_meta: dict[str, dict[str, str]] = {}
    blob_cache: dict[str, str | None] = {}

    def attach(p: dict[str, Any], blob: Any, label: str) -> None:
        cid, mime, size = blob_parts(blob)
        if not cid:
            return
        if cid in blob_cache:
            fid = blob_cache[cid]
            if fid:
                p["files"].append(fid)
            return
        if args.no_media:
            blob_cache[cid] = None
            return
        ext = ext_for(mime)
        print(f"    ↓ {label} {cid[:16]}… ({mime}, {size} bytes)", flush=True)
        data = fetcher.fetch(did, cid, mime, size=size)
        if not data:
            blob_cache[cid] = None
            return
        fid = uuid7(to_created_ms(p["created"]))   # ← this line is what matters
        name = f"bluesky-{cid[:8]}.{ext}"
        drive_meta[fid] = {"name": name, "created": p["created"]}
        p["embed_files"].append((fid, ext, data))
        p["files"].append(fid)
        blob_cache[cid] = fid

    for i, p in enumerate(posts, 1):
        if args.verbose:
            print(f"  [{i}/{len(posts)}] {p['rkey']}")
        n_img = 0
        for e in embeds_of(p["rec"]):
            t = e.get("$type")
            if t == "app.bsky.embed.images":
                for img in e.get("images", []):
                    if isinstance(img, dict) and isinstance(img.get("image"), dict):
                        n_img += 1
                        attach(p, img["image"], f"img{n_img}")
            elif t == "app.bsky.embed.video":
                if isinstance(e.get("video"), dict):
                    attach(p, e["video"], "video")

    # ── Write the zip ──────────────────────────────────────────────────────
    print(f"writing {zip_path} …")
    os.makedirs(os.path.dirname(os.path.abspath(zip_path)) or ".", exist_ok=True)

    def write(zf: zipfile.ZipFile, arcname: str, data: bytes) -> None:
        info = zipfile.ZipInfo(arcname, date_time=(1980, 1, 1, 0, 0, 0))
        info.compress_type = zipfile.ZIP_DEFLATED
        info.external_attr = 0o644 << 16
        zf.writestr(info, data)

    with zipfile.ZipFile(zip_path, "w", zipfile.ZIP_DEFLATED) as zf:
        base = space_id
        space_meta = {
            "id": space_id,
            "name": space_name,
            "icon": args.icon,
            "created": created_space,
        }
        write(zf, f"{base}/space.html",
              make_document(space_meta, f"<h1>{esc(space_name)}</h1>").encode())

        for p in posts:
            rec = p["rec"]
            text = (rec.get("text") or "").strip()
            facets = rec.get("facets") or []
            body = body_to_html(text, facets)

            # External quotes → semantic <blockquote> in the body.
            if p["quoted_external"]:
                q = p["quoted_external"]
                bq = render_quotes_as_blockquote([q])
                body = (body + "\n" + bq).strip() if body else bq

            link = p["link"]
            kind = "bookmark" if link else "note"
            tags = sorted({t.lower() for t in HASHTAG_RE.findall(text)})

            meta: dict[str, Any] = {
                "id": p["id"],
                "kind": kind,
                "created": p["created"],
            }
            if p.get("parent"):
                meta["parent"] = p["parent"]
            if tags:
                meta["tags"] = tags
            if p["files"]:
                meta["files"] = p["files"]
            if p["quoted_post_id"]:
                meta["quotedPostId"] = p["quoted_post_id"]
            if link:
                url, title, description, thumb = link
                if url:
                    meta["url"] = url
                if title:
                    meta["title"] = title
                if description:
                    meta["description"] = description
                if thumb:
                    meta["thumbnail"] = thumb

            write(zf, f"{base}/posts/{p['id']}.html",
                  make_document(meta, body).encode())

            for fid, ext, data in p["embed_files"]:
                write(zf, f"{base}/drive/{fid}.{ext}", data)

        write(zf, f"{base}/drive_meta.json",
              (json.dumps(drive_meta, indent=2, ensure_ascii=False) + "\n").encode())

    size = os.path.getsize(zip_path)
    n_media = sum(len(p["embed_files"]) for p in posts)
    n_videos = sum(1 for p in posts for (_fid, ext, _d) in p["embed_files"]
                   if ext in ("mp4", "mov", "webm"))
    n_replies = sum(1 for p in posts if p.get("parent"))
    n_links = sum(1 for p in posts if p["link"])
    n_own_quotes = sum(1 for p in posts if p["quoted_post_id"])
    n_ext_quotes = sum(1 for p in posts if p["quoted_external"])
    print(f"done: {zip_path}  ({size/1_048_576:.2f} MB)")
    print(f"  {len(posts)} posts ({n_replies} replies, {n_links} bookmarks), "
          f"{n_media} media file(s) ({n_videos} videos), "
          f"{n_own_quotes} own-quotes, {n_ext_quotes} external-quotes")
    print(f"  cache: {cache.hits} hit(s), {cache.writes} new download(s) "
          f"→ {cache_root}")
    if missing_same_repo or missing_external:
        print(f"  unresolved parents: {missing_same_repo} same-repo, "
              f"{missing_external} external")
    print("import it in the app: Spaces → ⇩ → Import space (.zip)…")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())