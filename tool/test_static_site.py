#!/usr/bin/env python3
"""Unit and integration tests for Cartoria's static site generator."""

from __future__ import annotations

import json
import shutil
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
import static_site as ss  # noqa: E402


def write_entry(
    space_dir: Path,
    entry_id: str,
    meta: dict,
    body_html: str,
    filename: str | None = None,
) -> Path:
    entries_dir = space_dir / "entries"
    entries_dir.mkdir(parents=True, exist_ok=True)
    payload = {"id": entry_id, **meta}
    fname = filename or f"{entry_id}.html"
    content = f"<!--- {json.dumps(payload, ensure_ascii=False)} --->\n\n{body_html}\n"
    path = entries_dir / fname
    path.write_text(content, encoding="utf-8")
    return path


class TestColorsAndConfig(unittest.TestCase):
    def test_hex_color_normalization(self) -> None:
        self.assertEqual(ss.normalize_hex_color("#A0432B"), "#a0432b")
        self.assertEqual(ss.normalize_hex_color("0xFFA0432B"), "#a0432b")
        self.assertEqual(ss.normalize_hex_color("#abc"), "#aabbcc")
        self.assertEqual(ss.normalize_hex_color("not-a-color"), "")

    def test_default_palette_matches_cartoria_seed(self) -> None:
        seed, light, dark = ss.generate_material_palettes(ss.DEFAULT_SEED_COLOR)
        self.assertEqual(seed, "#a0432b")
        self.assertEqual(light["primary"], "#a0432b")
        self.assertEqual(dark["primary"], "#ffb4a2")

    def test_custom_seed_and_overrides(self) -> None:
        seed, light, dark = ss.generate_material_palettes(
            "#2563EB",
            overrides={"background": "#fafafa", "dark-surface": "#111111"},
        )
        self.assertEqual(seed, "#2563eb")
        self.assertEqual(light["background"], "#fafafa")
        self.assertEqual(dark["surface"], "#111111")
        self.assertNotEqual(light["primary"], "#a0432b")

    def test_card_order_normalization(self) -> None:
        self.assertEqual(
            ss.normalize_card_order(None),
            ["body", "bookmark", "attachments", "quotes"],
        )
        self.assertEqual(
            ss.normalize_card_order("bookmark, body"),
            ["bookmark", "body", "attachments", "quotes"],
        )


class TestVaultConversion(unittest.TestCase):
    def setUp(self) -> None:
        self.tmp = Path(tempfile.mkdtemp(prefix="cartoria_test_"))
        self.vault = self.tmp / "vault"
        self.out = self.tmp / "out"
        self.vault.mkdir()

        # Space 1: Notes
        self.space1 = self.vault / "space-notes"
        self.space1.mkdir()
        (self.space1 / "space.json").write_text(
            json.dumps(
                {
                    "id": "space-notes",
                    "name": "Field Notes",
                    "description": "Research and clippings",
                    "icon": "auto_stories",
                }
            ),
            encoding="utf-8",
        )
        drive1 = self.space1 / "drive"
        drive1.mkdir()
        # Minimal valid 1x1 PNG
        png_1x1 = (
            b"\x89PNG\r\n\x1a\n\x00\x00\x00\rIHDR\x00\x00\x00\x01\x00\x00\x00\x01"
            b"\x08\x06\x00\x00\x00\x1f\x15\xc4\x89\x00\x00\x00\nIDATx\x9cc\x00\x01"
            b"\x00\x00\x05\x00\x01\r\n-\xb4\x00\x00\x00\x00IEND\xaeB`\x82"
        )
        (drive1 / "photo1.png").write_bytes(png_1x1)
        (drive1 / "photo2.png").write_bytes(png_1x1)
        (drive1 / "paper.pdf").write_bytes(b"%PDF-1.4\n")

        # Space 2: Quotes target
        self.space2 = self.vault / "space-reading"
        self.space2.mkdir()
        (self.space2 / "space.json").write_text(
            json.dumps({"id": "space-reading", "name": "Reading Room", "icon": "📚"}),
            encoding="utf-8",
        )

        # Root entry in Reading Room
        write_entry(
            self.space2,
            "11111111-1111-1111-1111-111111111111",
            {
                "title": "Foundational Idea",
                "created": "2026-01-10T10:00:00Z",
                "author": "andrea",
                "kind": "note",
                "tags": ["architecture"],
            },
            "<p>Original root post in Reading Room.</p>",
        )

        # Bookmark + attachments + cross-space quote in Field Notes
        write_entry(
            self.space1,
            "22222222-2222-2222-2222-222222222222",
            {
                "title": "Bookmark With Media And Quote",
                "created": "2026-01-11T12:00:00Z",
                "author": "andrea",
                "kind": "bookmark",
                "url": "https://example.org/article",
                "description": "Concise summary of the linked article.",
                "attachments": ["drive/photo1.png", "drive/photo2.png", "drive/paper.pdf"],
                "quote_of": "11111111-1111-1111-1111-111111111111",
                "tags": ["web", "design"],
            },
            '<p>Commentary above the bookmark card with inline image <img src="drive/photo1.png">.</p>',
        )

        # Reply to the bookmark post
        write_entry(
            self.space1,
            "33333333-3333-3333-3333-333333333333",
            {
                "created": "2026-01-11T13:00:00Z",
                "author": "andrea",
                "kind": "note",
                "reply_to": "22222222-2222-2222-2222-222222222222",
            },
            "<p>Follow-up thought in thread.</p>",
        )

    def tearDown(self) -> None:
        shutil.rmtree(self.tmp, ignore_errors=True)

    def test_full_generation_layout_and_search_index(self) -> None:
        ss.main(self.vault, self.out, page_size=15)

        # 1. search-index.json exists, has all 3 entries, and is mounted in hugo.toml
        search_index_path = self.out / "search-index.json"
        self.assertTrue(search_index_path.is_file())
        records = json.loads(search_index_path.read_text(encoding="utf-8"))
        self.assertEqual(len(records), 3)
        titles = {r["t"] for r in records}
        self.assertIn("Foundational Idea", titles)
        self.assertIn("Bookmark With Media And Quote", titles)

        hugo_toml = (self.out / "hugo.toml").read_text(encoding="utf-8")
        self.assertIn('source = "search-index.json"', hugo_toml)
        self.assertIn('target = "static/search-index.json"', hugo_toml)
        self.assertIn("pagerSize = 15", hugo_toml)
        self.assertIn("home_threads = false", hugo_toml)

        # 2. Card section order: body -> bookmark -> attachments -> quotes
        post_file = (
            self.out
            / "_posts"
            / "field-notes"
            / "2026-01-11-22222222-2222-2222-2222-222222222222.html"
        )
        post_html = post_file.read_text(encoding="utf-8")
        idx_body = post_html.index("Commentary above the bookmark card")
        idx_bm = post_html.index('class="md-bookmark-card"')
        idx_att = post_html.index('class="md-file-chip"')
        idx_quote = post_html.index('class="md-quote-card"')
        self.assertLess(idx_body, idx_bm)
        self.assertLess(idx_bm, idx_att)
        self.assertLess(idx_att, idx_quote)
        self.assertIn('loading="lazy"', post_html)

        # 3. Thread relationships and backlinks
        root_file = (
            self.out
            / "_posts"
            / "reading-room"
            / "2026-01-10-11111111-1111-1111-1111-111111111111.html"
        )
        root_html = root_file.read_text(encoding="utf-8")
        self.assertIn("quote_count: 1", root_html)
        self.assertIn("quoting_posts:", root_html)

        reply_file = (
            self.out
            / "_posts"
            / "field-notes"
            / "2026-01-11-33333333-3333-3333-3333-333333333333.html"
        )
        reply_html = reply_file.read_text(encoding="utf-8")
        self.assertIn("is_reply: true", reply_html)
        self.assertIn("has_in_vault_parent: true", reply_html)
        self.assertIn("thread_ancestors:", reply_html)

        # 4. Re-run preserves user customizations in hugo.toml & custom.css
        custom_css = self.out / "assets" / "custom.css"
        custom_css.write_text("body { --custom-marker: 1; }\n", encoding="utf-8")
        ss.main(self.vault, self.out, home_threads=True)
        hugo_toml_2 = (self.out / "hugo.toml").read_text(encoding="utf-8")
        self.assertIn("pagerSize = 15", hugo_toml_2)
        self.assertIn("home_threads = true", hugo_toml_2)
        self.assertIn("--custom-marker: 1", custom_css.read_text(encoding="utf-8"))

        style_css = (self.out / "assets" / "style.css").read_text(encoding="utf-8")
        self.assertIn("[hidden]", style_css)
        self.assertIn("display: none !important", style_css)

        bm_rec = next(r for r in records if r["k"] == "bookmark")
        self.assertEqual(bm_rec["l"], "https://example.org/article")

    def test_search_index_preserves_full_body_without_truncation(self) -> None:
        long_padding = "lorem ipsum dolor sit amet " * 150  # > 4,000 chars
        tail_marker = "needle-beyond-four-thousand-chars"
        write_entry(
            self.space1,
            "44444444-4444-4444-4444-444444444444",
            {
                "title": "Long Essay",
                "created": "2026-01-12T09:00:00Z",
                "author": "andrea",
                "kind": "note",
            },
            f"<p>{long_padding} {tail_marker}</p>",
        )
        ss.main(self.vault, self.out)
        records = json.loads((self.out / "search-index.json").read_text(encoding="utf-8"))
        long_rec = next(r for r in records if r["t"] == "Long Essay")
        self.assertGreater(len(long_rec["b"]), 4000)
        self.assertIn(tail_marker, long_rec["b"])

    def test_media_preload_metadata_for_attachments_and_inline_tags(self) -> None:
        drive1 = self.space1 / "drive"
        (drive1 / "clip.mp4").write_bytes(b"\x00\x00\x00\x18ftypmp42")
        (drive1 / "voice.mp3").write_bytes(b"ID3")

        write_entry(
            self.space1,
            "55555555-5555-5555-5555-555555555555",
            {
                "title": "Media Preload Check",
                "created": "2026-01-13T10:00:00Z",
                "author": "andrea",
                "kind": "note",
                "attachments": ["drive/clip.mp4", "drive/voice.mp3"],
            },
            '<p>Inline media:</p><video controls preload="none" src="drive/clip.mp4"></video>'
            '<audio controls src="drive/voice.mp3"></audio>',
        )

        ss.main(self.vault, self.out)
        post_html = (
            self.out
            / "_posts"
            / "field-notes"
            / "2026-01-13-55555555-5555-5555-5555-555555555555.html"
        ).read_text(encoding="utf-8")

        self.assertNotIn('preload="none"', post_html)
        self.assertGreaterEqual(post_html.count('preload="metadata"'), 4)

    def test_linkify_plaintext_urls_preserves_existing_html(self) -> None:
        write_entry(
            self.space1,
            "66666666-6666-6666-6666-666666666666",
            {
                "title": "Linkify Check",
                "created": "2026-01-14T10:00:00Z",
                "author": "andrea",
                "kind": "note",
            },
            '<p>Visit https://example.org/docs?a=1&b=2 and (https://en.wikipedia.org/wiki/Rust_(programming_language)).</p>'
            '<p>Existing <a href="https://already.linked">https://already.linked</a> and '
            '<code>https://in.code.block</code> and <img src="https://img.example.org/a.png">.</p>',
        )

        ss.main(self.vault, self.out)
        post_html = (
            self.out
            / "_posts"
            / "field-notes"
            / "2026-01-14-66666666-6666-6666-6666-666666666666.html"
        ).read_text(encoding="utf-8")

        self.assertIn(
            '<a href="https://example.org/docs?a=1&amp;b=2" target="_blank" rel="noopener noreferrer">'
            "https://example.org/docs?a=1&amp;b=2</a>",
            post_html,
        )
        self.assertIn(
            '(<a href="https://en.wikipedia.org/wiki/Rust_(programming_language)" target="_blank" rel="noopener noreferrer">'
            "https://en.wikipedia.org/wiki/Rust_(programming_language)</a>).",
            post_html,
        )
        self.assertIn('<a href="https://already.linked">https://already.linked</a>', post_html)
        self.assertIn("<code>https://in.code.block</code>", post_html)
        self.assertIn('<img src="https://img.example.org/a.png"', post_html)

    def test_space_icons_exported_for_material_and_emoji_spaces(self) -> None:
        ss.main(self.vault, self.out)

        notes_index = (self.out / "field-notes" / "_index.md").read_text(encoding="utf-8")
        self.assertIn("icon_type: material", notes_index)
        self.assertIn("icon_value: auto_stories", notes_index)

        reading_index = (self.out / "reading-room" / "_index.md").read_text(encoding="utf-8")
        self.assertIn("icon_type: emoji", reading_index)
        self.assertIn("icon_value: 📚", reading_index)

        if shutil.which("hugo"):
            public_dir = self.tmp / "public_icons"
            subprocess.run(
                ["hugo", "--source", str(self.out), "--destination", str(public_dir)],
                check=True,
                capture_output=True,
                text=True,
            )
            spaces_html = (public_dir / "spaces" / "index.html").read_text(encoding="utf-8")
            self.assertIn("md-space-card-icon", spaces_html)
            self.assertIn("auto_stories", spaces_html)
            self.assertIn("📚", spaces_html)

    @unittest.skipUnless(shutil.which("hugo"), "hugo binary not installed")
    def test_hugo_build_succeeds_and_emits_search_index(self) -> None:
        ss.main(self.vault, self.out)
        public_dir = self.tmp / "public"
        res = subprocess.run(
            ["hugo", "--source", str(self.out), "--destination", str(public_dir)],
            capture_output=True,
            text=True,
            check=False,
        )
        self.assertEqual(res.returncode, 0, msg=f"Hugo failed:\n{res.stderr}\n{res.stdout}")
        self.assertTrue((public_dir / "search-index.json").is_file())
        self.assertTrue((public_dir / "index.html").is_file())
        self.assertTrue(
            (
                public_dir
                / "field-notes"
                / "33333333-3333-3333-3333-333333333333"
                / "index.html"
            ).is_file()
        )


if __name__ == "__main__":
    unittest.main()