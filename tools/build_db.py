#!/usr/bin/env python3
"""Build the offline content database (assets/db/wuludebrihan.db).

Runs in CI (GitHub Actions) — never on the phone. Inputs are reviewed,
structured sources under ``content/``:

* JSON (``*.json``) for every section,
* Markdown with a front-matter header for Mezmur (``content/mezmur/*.md``),
* plain-text / OCR output for Bible books (``content/bible/text/<BOOK>.txt``,
  one ``<chapter>:<verse> <text>`` per line). EPUB sources should first be
  converted to Markdown/text (e.g. ``pandoc book.epub -t plain``) and reviewed.

Raw PDFs are intentionally NOT supported: text must be proofread before it
ships. Usage::

    python tools/build_db.py                       # content/ -> assets/db/wuludebrihan.db
    python tools/build_db.py --require-reviewed    # fail if any entry is still a sample
    python tools/build_db.py --out build/pack.db --pack-manifest build/pack.json
"""
from __future__ import annotations

import argparse
import hashlib
import json
import os
import re
import sqlite3
import sys
import unicodedata
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
from ethiopic_fold import fold  # noqa: E402

ROOT = Path(__file__).resolve().parents[1]
SCHEMA_VERSION = 1

SCHEMA = """
CREATE TABLE meta (key TEXT PRIMARY KEY, value TEXT NOT NULL);

CREATE TABLE bible_books (
  id TEXT PRIMARY KEY, sort INTEGER NOT NULL, testament TEXT NOT NULL CHECK (testament IN ('old','new')),
  name_am TEXT NOT NULL, name_en TEXT NOT NULL, chapter_count INTEGER);
CREATE TABLE bible_verses (
  id INTEGER PRIMARY KEY, book_id TEXT NOT NULL REFERENCES bible_books(id),
  chapter INTEGER NOT NULL, verse INTEGER NOT NULL, text TEXT NOT NULL,
  UNIQUE (book_id, chapter, verse));
CREATE INDEX bible_verses_loc ON bible_verses (book_id, chapter, verse);

CREATE TABLE mezmur_seasons (id TEXT PRIMARY KEY, sort INTEGER NOT NULL, name_am TEXT NOT NULL, name_en TEXT NOT NULL);
CREATE TABLE mezmur (
  id INTEGER PRIMARY KEY, slug TEXT NOT NULL UNIQUE, title TEXT NOT NULL,
  season_id TEXT NOT NULL REFERENCES mezmur_seasons(id), tags TEXT NOT NULL DEFAULT '',
  lyrics TEXT NOT NULL, audio_url TEXT, sort INTEGER NOT NULL, review_status TEXT NOT NULL);
CREATE INDEX mezmur_season ON mezmur (season_id, sort);

CREATE TABLE sinksar (
  id INTEGER PRIMARY KEY, month INTEGER NOT NULL CHECK (month BETWEEN 0 AND 13),
  day INTEGER NOT NULL CHECK (day BETWEEN 1 AND 30), title TEXT NOT NULL, summary TEXT NOT NULL,
  is_major_feast INTEGER NOT NULL DEFAULT 0);
CREATE INDEX sinksar_day ON sinksar (month, day);

CREATE TABLE gitsawe (
  id INTEGER PRIMARY KEY, month INTEGER NOT NULL, day INTEGER NOT NULL, title TEXT,
  pauline TEXT, catholic TEXT, acts TEXT, misbak TEXT, gospel TEXT, note TEXT,
  UNIQUE (month, day));

CREATE TABLE topics (id TEXT PRIMARY KEY, parent_id TEXT REFERENCES topics(id), title TEXT NOT NULL, sort INTEGER NOT NULL);
CREATE TABLE lessons (
  id INTEGER PRIMARY KEY, slug TEXT NOT NULL UNIQUE, topic_id TEXT NOT NULL REFERENCES topics(id),
  title TEXT NOT NULL, body TEXT NOT NULL, sort INTEGER NOT NULL);

CREATE TABLE answer_categories (id TEXT PRIMARY KEY, title TEXT NOT NULL, sort INTEGER NOT NULL);
CREATE TABLE answers (
  id INTEGER PRIMARY KEY, slug TEXT NOT NULL UNIQUE, category_id TEXT NOT NULL REFERENCES answer_categories(id),
  question TEXT NOT NULL, answer TEXT NOT NULL, refs TEXT NOT NULL DEFAULT '');

CREATE TABLE living_verses (id INTEGER PRIMARY KEY, ref TEXT NOT NULL, text TEXT NOT NULL);
CREATE TABLE living_modules (
  id INTEGER PRIMARY KEY, slug TEXT NOT NULL UNIQUE, category TEXT NOT NULL,
  title TEXT NOT NULL, body TEXT NOT NULL, sort INTEGER NOT NULL);

-- Full-text indexes over folded text (see tools/ethiopic_fold.py); docid = row id.
CREATE VIRTUAL TABLE bible_fts   USING fts4(body);
CREATE VIRTUAL TABLE mezmur_fts  USING fts4(body);
CREATE VIRTUAL TABLE lessons_fts USING fts4(body);
CREATE VIRTUAL TABLE answers_fts USING fts4(body);
"""


class ContentError(Exception):
    pass


def nfc(value):
    return unicodedata.normalize("NFC", value.strip()) if isinstance(value, str) else value


def load_json(path: Path):
    try:
        return json.loads(path.read_text(encoding="utf-8"))
    except json.JSONDecodeError as exc:
        raise ContentError(f"{path}: invalid JSON ({exc})") from exc


def require(entry: dict, keys, where: str):
    missing = [k for k in keys if not (isinstance(entry.get(k), (str, int)) and str(entry.get(k)).strip())]
    if missing:
        raise ContentError(f"{where}: missing required field(s) {', '.join(missing)}")


def parse_front_matter(path: Path) -> dict:
    text = path.read_text(encoding="utf-8")
    match = re.match(r"^---\s*\n(.*?)\n---\s*\n(.*)$", text, re.S)
    if not match:
        raise ContentError(f"{path}: expected a '---' front-matter header")
    meta = {}
    for line in match.group(1).splitlines():
        if not line.strip():
            continue
        key, _, value = line.partition(":")
        meta[key.strip()] = value.strip()
    if "tags" in meta:
        meta["tags"] = [t.strip() for t in meta["tags"].split(",") if t.strip()]
    meta["lyrics"] = match.group(2).strip()
    return meta


def parse_verse_text(path: Path) -> dict:
    """OCR/plain-text format: '<chapter>:<verse> <text>' per line, '#' comments."""
    chapters: dict[int, list] = {}
    review_status = "reviewed"
    for number, line in enumerate(path.read_text(encoding="utf-8").splitlines(), 1):
        stripped = line.strip()
        if not stripped:
            continue
        if stripped.startswith("#"):
            m = re.match(r"#\s*review_status:\s*(\w+)", stripped)
            if m:
                review_status = m.group(1)
            continue
        m = re.match(r"^(\d+):(\d+)\s+(.+)$", stripped)
        if not m:
            raise ContentError(f"{path}:{number}: expected '<chapter>:<verse> <text>'")
        chapters.setdefault(int(m.group(1)), []).append({"verse": int(m.group(2)), "text": m.group(3)})
    return {
        "book": path.stem,
        "review_status": review_status,
        "chapters": [{"chapter": c, "verses": v} for c, v in sorted(chapters.items())],
    }


class Builder:
    def __init__(self, content: Path, require_reviewed: bool):
        self.content = content
        self.require_reviewed = require_reviewed
        self.samples: list[str] = []
        self.counts: dict[str, int] = {}

    def check_review(self, entry: dict, where: str):
        status = entry.get("review_status", "reviewed")
        if status not in ("reviewed", "sample"):
            raise ContentError(f"{where}: review_status must be 'reviewed' or 'sample'")
        if status == "sample":
            self.samples.append(where)

    def build(self, db: sqlite3.Connection):
        db.executescript(SCHEMA)
        self.bible(db)
        self.mezmur(db)
        self.sinksar(db)
        self.gitsawe(db)
        self.foundations(db)
        self.answers(db)
        self.living(db)
        if self.require_reviewed and self.samples:
            preview = "\n  ".join(self.samples[:20])
            raise ContentError(f"{len(self.samples)} entries are still samples (--require-reviewed):\n  {preview}")

    # -- sections ---------------------------------------------------------
    def bible(self, db):
        books = load_json(self.content / "bible" / "books.json")["books"]
        ids = set()
        for b in books:
            require(b, ["id", "order", "testament", "name_am", "name_en"], f"bible/books.json:{b.get('id')}")
            if b["id"] in ids:
                raise ContentError(f"bible/books.json: duplicate book id {b['id']}")
            ids.add(b["id"])
            db.execute(
                "INSERT INTO bible_books VALUES (?,?,?,?,?,?)",
                (b["id"], b["order"], b["testament"], nfc(b["name_am"]), nfc(b["name_en"]), b.get("chapter_count")),
            )
        if len(books) != 81:
            raise ContentError(f"bible/books.json: expected 81 books, found {len(books)}")

        verse_count = 0
        text_dir = self.content / "bible" / "text"
        sources = sorted(text_dir.glob("*.json")) + sorted(text_dir.glob("*.txt"))
        for path in sources:
            doc = load_json(path) if path.suffix == ".json" else parse_verse_text(path)
            book = doc.get("book")
            if book not in ids:
                raise ContentError(f"{path.name}: unknown book id {book!r}")
            self.check_review(doc, f"bible/{path.name}")
            for chapter in doc["chapters"]:
                for v in chapter["verses"]:
                    text = nfc(v["text"])
                    if not text:
                        raise ContentError(f"{path.name} {chapter['chapter']}:{v['verse']}: empty verse")
                    try:
                        cur = db.execute(
                            "INSERT INTO bible_verses (book_id, chapter, verse, text) VALUES (?,?,?,?)",
                            (book, int(chapter["chapter"]), int(v["verse"]), text),
                        )
                    except sqlite3.IntegrityError as exc:
                        raise ContentError(f"{path.name} {chapter['chapter']}:{v['verse']}: duplicate verse") from exc
                    db.execute("INSERT INTO bible_fts (docid, body) VALUES (?, ?)", (cur.lastrowid, fold(text)))
                    verse_count += 1
        self.counts["bible_books"] = len(books)
        self.counts["bible_verses"] = verse_count

    def mezmur(self, db):
        seasons = load_json(self.content / "mezmur" / "seasons.json")["seasons"]
        season_ids = set()
        for sort, s in enumerate(seasons, 1):
            require(s, ["id", "name_am", "name_en"], f"mezmur/seasons.json:{s.get('id')}")
            season_ids.add(s["id"])
            db.execute("INSERT INTO mezmur_seasons VALUES (?,?,?,?)", (s["id"], sort, nfc(s["name_am"]), nfc(s["name_en"])))

        entries = []
        for path in sorted((self.content / "mezmur").glob("*.json")):
            if path.name == "seasons.json":
                continue
            entries += [(f"mezmur/{path.name}", e) for e in load_json(path)["mezmur"]]
        for path in sorted((self.content / "mezmur").glob("*.md")):
            entries.append((f"mezmur/{path.name}", parse_front_matter(path)))

        slugs = set()
        for sort, (where, m) in enumerate(entries, 1):
            where = f"{where}:{m.get('id')}"
            require(m, ["id", "title", "season", "lyrics"], where)
            if m["id"] in slugs:
                raise ContentError(f"{where}: duplicate mezmur id")
            slugs.add(m["id"])
            if m["season"] not in season_ids:
                raise ContentError(f"{where}: unknown season {m['season']!r}")
            self.check_review(m, where)
            tags = ", ".join(nfc(t) for t in m.get("tags", []))
            title, lyrics = nfc(m["title"]), nfc(m["lyrics"])
            cur = db.execute(
                "INSERT INTO mezmur (slug, title, season_id, tags, lyrics, audio_url, sort, review_status) VALUES (?,?,?,?,?,?,?,?)",
                (m["id"], title, m["season"], tags, lyrics, m.get("audio_url") or None, sort, m.get("review_status", "reviewed")),
            )
            db.execute("INSERT INTO mezmur_fts (docid, body) VALUES (?, ?)", (cur.lastrowid, fold(f"{title} {tags} {lyrics}")))
        self.counts["mezmur"] = len(entries)

    def sinksar(self, db):
        doc = load_json(self.content / "sinksar" / "sinksar.json")
        for e in doc["entries"]:
            where = f"sinksar:{e.get('month')}/{e.get('day')}"
            require(e, ["title", "summary"], where)
            if not (0 <= int(e["month"]) <= 13 and 1 <= int(e["day"]) <= 30):
                raise ContentError(f"{where}: invalid Ethiopian date")
            self.check_review(e, where)
            db.execute(
                "INSERT INTO sinksar (month, day, title, summary, is_major_feast) VALUES (?,?,?,?,?)",
                (int(e["month"]), int(e["day"]), nfc(e["title"]), nfc(e["summary"]), int(bool(e.get("is_major_feast")))),
            )
        self.counts["sinksar"] = len(doc["entries"])

    def gitsawe(self, db):
        doc = load_json(self.content / "gitsawe" / "gitsawe.json")
        for r in doc["readings"]:
            where = f"gitsawe:{r.get('month')}/{r.get('day')}"
            if not (1 <= int(r["month"]) <= 13 and 1 <= int(r["day"]) <= 30):
                raise ContentError(f"{where}: invalid Ethiopian date")
            if not any(r.get(k) for k in ("pauline", "catholic", "acts", "misbak", "gospel")):
                raise ContentError(f"{where}: at least one reading is required")
            self.check_review(r, where)
            try:
                db.execute(
                    "INSERT INTO gitsawe (month, day, title, pauline, catholic, acts, misbak, gospel, note) VALUES (?,?,?,?,?,?,?,?,?)",
                    (int(r["month"]), int(r["day"]), nfc(r.get("title")), nfc(r.get("pauline")), nfc(r.get("catholic")),
                     nfc(r.get("acts")), nfc(r.get("misbak")), nfc(r.get("gospel")), nfc(r.get("note"))),
                )
            except sqlite3.IntegrityError as exc:
                raise ContentError(f"{where}: duplicate day") from exc
        self.counts["gitsawe"] = len(doc["readings"])

    def foundations(self, db):
        doc = load_json(self.content / "foundations" / "foundations.json")
        topic_ids = {t["id"] for t in doc["topics"]}
        for t in doc["topics"]:
            require(t, ["id", "title"], f"foundations topic {t.get('id')}")
            if t.get("parent_id") and t["parent_id"] not in topic_ids:
                raise ContentError(f"foundations topic {t['id']}: unknown parent {t['parent_id']!r}")
        # Insert parents before children so the foreign key is always satisfied.
        pending = list(doc["topics"])
        inserted: set[str] = set()
        while pending:
            progress = False
            for t in list(pending):
                if not t.get("parent_id") or t["parent_id"] in inserted:
                    db.execute("INSERT INTO topics VALUES (?,?,?,?)", (t["id"], t.get("parent_id"), nfc(t["title"]), t.get("sort", 0)))
                    inserted.add(t["id"])
                    pending.remove(t)
                    progress = True
            if not progress:
                raise ContentError("foundations: topic parent cycle")
        for lesson in doc["lessons"]:
            where = f"foundations lesson {lesson.get('id')}"
            require(lesson, ["id", "topic_id", "title", "body"], where)
            if lesson["topic_id"] not in topic_ids:
                raise ContentError(f"{where}: unknown topic {lesson['topic_id']!r}")
            self.check_review(lesson, where)
            title, body = nfc(lesson["title"]), nfc(lesson["body"])
            cur = db.execute(
                "INSERT INTO lessons (slug, topic_id, title, body, sort) VALUES (?,?,?,?,?)",
                (lesson["id"], lesson["topic_id"], title, body, lesson.get("sort", 0)),
            )
            db.execute("INSERT INTO lessons_fts (docid, body) VALUES (?, ?)", (cur.lastrowid, fold(f"{title} {body}")))
        self.counts["lessons"] = len(doc["lessons"])

    def answers(self, db):
        doc = load_json(self.content / "answers" / "answers.json")
        categories = set()
        for sort, c in enumerate(doc["categories"], 1):
            require(c, ["id", "title"], f"answers category {c.get('id')}")
            categories.add(c["id"])
            db.execute("INSERT INTO answer_categories VALUES (?,?,?)", (c["id"], nfc(c["title"]), sort))
        for a in doc["answers"]:
            where = f"answers {a.get('id')}"
            require(a, ["id", "category", "question", "answer"], where)
            if a["category"] not in categories:
                raise ContentError(f"{where}: unknown category {a['category']!r}")
            self.check_review(a, where)
            q, ans = nfc(a["question"]), nfc(a["answer"])
            refs = "; ".join(nfc(r) for r in a.get("references", []))
            cur = db.execute(
                "INSERT INTO answers (slug, category_id, question, answer, refs) VALUES (?,?,?,?,?)",
                (a["id"], a["category"], q, ans, refs),
            )
            db.execute("INSERT INTO answers_fts (docid, body) VALUES (?, ?)", (cur.lastrowid, fold(f"{q} {ans}")))
        self.counts["answers"] = len(doc["answers"])

    def living(self, db):
        doc = load_json(self.content / "living" / "living.json")
        for v in doc["daily_verses"]:
            require(v, ["ref", "text"], "living daily verse")
            db.execute("INSERT INTO living_verses (ref, text) VALUES (?, ?)", (nfc(v["ref"]), nfc(v["text"])))
        for sort, m in enumerate(doc["modules"], 1):
            where = f"living module {m.get('id')}"
            require(m, ["id", "category", "title", "body"], where)
            self.check_review(m, where)
            db.execute(
                "INSERT INTO living_modules (slug, category, title, body, sort) VALUES (?,?,?,?,?)",
                (m["id"], nfc(m["category"]), nfc(m["title"]), nfc(m["body"]), sort),
            )
        self.counts["living_modules"] = len(doc["modules"])


def sha256_file(path: Path) -> str:
    digest = hashlib.sha256()
    with path.open("rb") as fh:
        for chunk in iter(lambda: fh.read(1 << 16), b""):
            digest.update(chunk)
    return digest.hexdigest()


def build(content: Path, out: Path, require_reviewed: bool = False) -> dict:
    manifest = load_json(content / "manifest.json")
    if manifest.get("schema_version") != SCHEMA_VERSION:
        raise ContentError(f"content/manifest.json: schema_version must be {SCHEMA_VERSION}")
    out.parent.mkdir(parents=True, exist_ok=True)
    tmp = out.with_suffix(out.suffix + ".tmp")
    if tmp.exists():
        tmp.unlink()
    builder = Builder(content, require_reviewed)
    db = sqlite3.connect(tmp)
    try:
        db.execute("PRAGMA foreign_keys = ON")
        with db:
            builder.build(db)
            meta = {
                "schema_version": str(SCHEMA_VERSION),
                "content_version": str(manifest["content_version"]),
                "built_at": os.environ.get("SOURCE_DATE_EPOCH", "0"),
                "sample_entries": str(len(builder.samples)),
            }
            db.executemany("INSERT INTO meta VALUES (?, ?)", sorted(meta.items()))
        for table in ("bible_fts", "mezmur_fts", "lessons_fts", "answers_fts"):
            db.execute(f"INSERT INTO {table}({table}) VALUES ('optimize')")
        db.commit()
        db.execute("VACUUM")
    finally:
        db.close()
    os.replace(tmp, out)
    return {
        "version": manifest["content_version"],
        "schema_version": SCHEMA_VERSION,
        "sha256": sha256_file(out),
        "size_bytes": out.stat().st_size,
        "counts": builder.counts,
        "sample_entries": len(builder.samples),
    }


def main(argv=None) -> int:
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--content", type=Path, default=ROOT / "content")
    parser.add_argument("--out", type=Path, default=ROOT / "assets" / "db" / "wuludebrihan.db")
    parser.add_argument("--require-reviewed", action="store_true", help="fail if any entry has review_status 'sample'")
    parser.add_argument("--pack-manifest", type=Path, help="also write a content-pack manifest JSON here")
    args = parser.parse_args(argv)
    try:
        info = build(args.content, args.out, args.require_reviewed)
    except ContentError as exc:
        print(f"error: {exc}", file=sys.stderr)
        return 1
    if args.pack_manifest:
        args.pack_manifest.parent.mkdir(parents=True, exist_ok=True)
        args.pack_manifest.write_text(json.dumps(info, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
    print(json.dumps(info, ensure_ascii=False, indent=2))
    return 0


if __name__ == "__main__":
    sys.exit(main())
