/// Search normalisation for Ge'ez/Amharic. Must stay identical to
/// `tools/ethiopic_fold.py` (both are tested against `tools/fold_vectors.json`).
library;

const _rowFolds = <int, int>{
  0x1210: 0x1200, // ሐ -> ሀ
  0x1280: 0x1200, // ኀ -> ሀ
  0x1220: 0x1230, // ሠ -> ሰ
  0x12D0: 0x12A0, // ዐ -> አ
  0x1340: 0x1338, // ፀ -> ጸ
};
const _fourthOrder = <int, int>{0x1203: 0x1200, 0x12A3: 0x12A0};

bool _isAsciiAlnum(int cp) =>
    (cp >= 0x30 && cp <= 0x39) || (cp >= 0x41 && cp <= 0x5A) || (cp >= 0x61 && cp <= 0x7A);

bool _isSpace(int cp) => cp == 0x20 || (cp >= 0x09 && cp <= 0x0D) || cp == 0xA0 || cp == 0x3000 || cp == 0x1680 || (cp >= 0x2000 && cp <= 0x200A) || cp == 0x2028 || cp == 0x2029 || cp == 0x202F || cp == 0x205F;

String foldEthiopic(String input) {
  final buffer = StringBuffer();
  for (final rune in input.runes) {
    if (_isSpace(rune)) {
      buffer.write(' ');
      continue;
    }
    var cp = rune;
    for (final entry in _rowFolds.entries) {
      if (cp >= entry.key && cp <= entry.key + 7) {
        cp = entry.value + (cp - entry.key);
        break;
      }
    }
    cp = _fourthOrder[cp] ?? cp;
    if (cp >= 0x1360 && cp <= 0x1368) {
      buffer.write(' ');
    } else if (cp < 0x80) {
      buffer.write(_isAsciiAlnum(cp) ? String.fromCharCode(cp).toLowerCase() : ' ');
    } else {
      buffer.writeCharCode(cp);
    }
  }
  return buffer.toString().split(' ').where((t) => t.isNotEmpty).join(' ');
}

/// Builds a safe SQLite FTS4 MATCH expression: every folded token becomes a
/// prefix query (`token*`), operators and quotes are stripped.
String? buildFtsQuery(String raw) {
  final symbol = RegExp(r'[^\p{L}\p{M}\p{N}]', unicode: true);
  final tokens = foldEthiopic(raw)
      .split(' ')
      .map((t) => t.replaceAll(symbol, ''))
      .where((t) => t.isNotEmpty)
      .take(8)
      .map((t) => '$t*')
      .toList();
  return tokens.isEmpty ? null : tokens.join(' ');
}
