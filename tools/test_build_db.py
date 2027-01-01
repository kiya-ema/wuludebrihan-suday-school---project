"""Tests for the content pipeline. Run: python -m unittest discover -s tools -p 'test_*.py'"""
import json
import shutil
import sqlite3
import tempfile
import unittest
from pathlib import Path

import build_db
from ethiopic_fold import fold

ROOT = Path(__file__).resolve().parents[1]


class FoldTest(unittest.TestCase):
    def test_shared_vectors(self):
        for raw, expected in json.loads((ROOT / "tools" / "fold_vectors.json").read_text(encoding="utf-8")):
            self.assertEqual(fold(raw), expected, raw)


class BuildTest(unittest.TestCase):
    def setUp(self):
        self.tmp = Path(tempfile.mkdtemp())
        self.content = self.tmp / "content"
        shutil.copytree(ROOT / "content", self.content)
        self.out = self.tmp / "out.db"

    def tearDown(self):
        shutil.rmtree(self.tmp)

    def test_builds_seed_content(self):
        info = build_db.build(self.content, self.out)
        self.assertEqual(info["counts"]["bible_books"], 81)
        db = sqlite3.connect(self.out)
        self.assertEqual(db.execute("select count(*) from bible_books where testament='old'").fetchone()[0], 54)
        self.assertEqual(db.execute("select count(*) from bible_books where testament='new'").fetchone()[0], 27)
        self.assertEqual(dict(db.execute("select key, value from meta"))["schema_version"], "1")
        # Markdown + JSON mezmur sources are both imported.
        self.assertIsNotNone(db.execute("select 1 from mezmur where slug='debre-zeit-001'").fetchone())
        # OCR/plain-text Bible import.
        self.assertEqual(db.execute("select count(*) from bible_verses where book_id='JHN'").fetchone()[0], 5)

    def test_fts_matches_homophone_spelling(self):
        build_db.build(self.content, self.out)
        db = sqlite3.connect(self.out)
        # Lyrics say "ብርሃን"; users often type "ብርሀን".
        rows = db.execute(
            "select m.slug from mezmur_fts f join mezmur m on m.id = f.docid where mezmur_fts match ?",
            (fold("ብርሀን") + "*",),
        ).fetchall()
        self.assertIn(("meskel-001",), rows)
        rows = db.execute("select docid from bible_fts where bible_fts match ?", (fold("ጨለማ") + "*",)).fetchall()
        self.assertGreaterEqual(len(rows), 2)

    def test_output_is_deterministic(self):
        first = build_db.build(self.content, self.out)["sha256"]
        second = build_db.build(self.content, self.tmp / "again.db")["sha256"]
        self.assertEqual(first, second)

    def test_require_reviewed_rejects_samples(self):
        with self.assertRaises(build_db.ContentError):
            build_db.build(self.content, self.out, require_reviewed=True)

    def _edit(self, rel, mutate):
        path = self.content / rel
        doc = json.loads(path.read_text(encoding="utf-8"))
        mutate(doc)
        path.write_text(json.dumps(doc, ensure_ascii=False), encoding="utf-8")

    def test_rejects_unknown_season(self):
        self._edit("mezmur/mezmur.json", lambda d: d["mezmur"][0].update(season="nope"))
        with self.assertRaisesRegex(build_db.ContentError, "unknown season"):
            build_db.build(self.content, self.out)

    def test_rejects_duplicate_verse(self):
        self._edit("bible/text/GEN.json", lambda d: d["chapters"][0]["verses"].append({"verse": 1, "text": "dup"}))
        with self.assertRaisesRegex(build_db.ContentError, "duplicate verse"):
            build_db.build(self.content, self.out)

    def test_rejects_wrong_book_count(self):
        self._edit("bible/books.json", lambda d: d["books"].pop())
        with self.assertRaisesRegex(build_db.ContentError, "expected 81"):
            build_db.build(self.content, self.out)

    def test_rejects_invalid_ethiopian_date(self):
        self._edit("sinksar/sinksar.json", lambda d: d["entries"][0].update(day=31))
        with self.assertRaisesRegex(build_db.ContentError, "invalid Ethiopian date"):
            build_db.build(self.content, self.out)

    def test_rejects_bad_ocr_line(self):
        (self.content / "bible" / "text" / "MAT.txt").write_text("not a verse line\n", encoding="utf-8")
        with self.assertRaisesRegex(build_db.ContentError, "expected '<chapter>:<verse> <text>'"):
            build_db.build(self.content, self.out)


if __name__ == "__main__":
    unittest.main()
