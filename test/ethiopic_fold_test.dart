import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:wuludebrihan/data/ethiopic_fold.dart';

void main() {
  test('matches the Python indexer on shared vectors', () {
    final vectors = jsonDecode(File('tools/fold_vectors.json').readAsStringSync()) as List<dynamic>;
    for (final v in vectors.cast<List<dynamic>>()) {
      expect(foldEthiopic(v[0] as String), v[1], reason: v[0] as String);
    }
  });

  test('FTS query is a safe prefix query', () {
    expect(buildFtsQuery('ብርሃን ሕይወት'), 'ብርሀን* ህይወት*');
    expect(buildFtsQuery('"OR" NEAR * -x'), 'or* near* x*');
    expect(buildFtsQuery('  ፤። '), isNull);
  });
}
