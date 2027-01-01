"""Search normalisation for Ge'ez/Amharic text.

Mirrored exactly by ``lib/data/ethiopic_fold.dart``; both implementations are
tested against ``tools/fold_vectors.json`` so the offline index built here
matches the queries typed on the phone.

* NFC-normalises the text and lower-cases ASCII.
* Folds homophone consonant rows that are commonly interchanged when typing:
  ሐ/ኀ -> ሀ, ሠ -> ሰ, ዐ -> አ, ፀ -> ጸ.
* Folds the 4th order of ሀ and አ (ሃ, ኣ) to the 1st order (ሀ, አ).
* Replaces Ethiopic punctuation (፡ ። ፣ ፤ ፥ ፦ ፧ ፨) and ASCII punctuation with spaces,
  so SQLite's built-in FTS4 "simple" tokenizer splits words correctly.
"""
from __future__ import annotations

import unicodedata

_ROW_FOLDS = {
    0x1210: 0x1200,  # ሐ -> ሀ
    0x1280: 0x1200,  # ኀ -> ሀ
    0x1220: 0x1230,  # ሠ -> ሰ
    0x12D0: 0x12A0,  # ዐ -> አ
    0x1340: 0x1338,  # ፀ -> ጸ
}
_FOURTH_ORDER = {0x1203: 0x1200, 0x12A3: 0x12A0}  # ሃ -> ሀ, ኣ -> አ


def _fold_char(cp: int) -> str:
    for base, target in _ROW_FOLDS.items():
        if base <= cp <= base + 7:
            cp = target + (cp - base)
            break
    cp = _FOURTH_ORDER.get(cp, cp)
    if 0x1360 <= cp <= 0x1368:
        return " "
    ch = chr(cp)
    if cp < 0x80:
        if ch.isalnum():
            return ch.lower()
        return " "
    return ch


def fold(text: str) -> str:
    text = unicodedata.normalize("NFC", text or "")
    folded = "".join(_fold_char(ord(c)) if not c.isspace() else " " for c in text)
    return " ".join(folded.split())
