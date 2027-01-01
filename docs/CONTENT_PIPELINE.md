# Content pipeline

The phone never parses PDFs or raw sources. Reviewed text lives in `content/` and
`tools/build_db.py` (run in CI) turns it into `assets/db/wuludebrihan.db` (SQLite + FTS4).

| Section | Source files | Notes |
| --- | --- | --- |
| Bible (81 books) | `content/bible/books.json`, `content/bible/text/<BOOK>.json` or `<BOOK>.txt` | `.txt` = OCR/plain text, one `chapter:verse text` per line |
| Mezmur | `content/mezmur/*.json`, `content/mezmur/*.md` (front matter) | `season` must exist in `seasons.json`; optional `audio_url` (Supabase Storage `mezmur-audio`) |
| Sinksar | `content/sinksar/sinksar.json` | `month` 1–13, or `0` = every month on that `day` |
| Gitsawe | `content/gitsawe/gitsawe.json` | one row per Ethiopian month/day |
| Foundations | `content/foundations/foundations.json` | nested topics (`parent_id`) + lessons (Markdown subset) |
| Orthodox answers | `content/answers/answers.json` | answers must be written/approved by clergy or teachers |
| Christian living | `content/living/living.json` | daily verses rotate by day of year |

Every entry has `review_status`: `sample` or `reviewed`. The seed data in this repo is
**sample** placeholder content for testing the pipeline — replace it. Once real content is in,
add `--require-reviewed` to the *Build content DB* step in `build-apk.yml` so samples can never ship.

EPUB sources: convert to text/Markdown first (e.g. `pandoc book.epub -t plain`), proofread, then
commit. OCR output must be proofread before commit.

Search: text is normalised by `tools/ethiopic_fold.py` (mirrored in
`lib/data/ethiopic_fold.dart`) so that homophones match — ሐ/ኀ→ሀ, ሠ→ሰ, ዐ→አ, ፀ→ጸ,
ሃ→ሀ, ኣ→አ — and Ethiopic punctuation is ignored.

Run locally (optional): `python tools/build_db.py` and
`python -m unittest discover -s tools -p 'test_*.py'`.
