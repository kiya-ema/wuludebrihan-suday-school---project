import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:wuludebrihan/data/content_db.dart';
import 'package:wuludebrihan/data/user_db.dart';

/// Runs against the database produced by `python tools/build_db.py`.
void main() {
  sqfliteFfiInit();
  late ContentDb db;

  setUpAll(() async {
    final path = File('assets/db/wuludebrihan.db').absolute.path;
    expect(File(path).existsSync(), isTrue, reason: 'run `python tools/build_db.py` first');
    db = await ContentDb.open(path, factory: databaseFactoryFfi);
  });

  tearDownAll(() => db.close());

  test('meta and schema', () async {
    final meta = await db.meta();
    expect(meta['schema_version'], '${ContentDb.supportedSchemaVersion}');
    expect(await db.contentVersion(), greaterThan(0));
  });

  test('81 books split 54/27', () async {
    expect(await db.books(), hasLength(81));
    expect(await db.books(testament: 'old'), hasLength(54));
    expect(await db.books(testament: 'new'), hasLength(27));
    expect((await db.book('JHN'))!.nameAm, 'ወንጌል ዘዮሐንስ');
  });

  test('chapter navigation and verse search', () async {
    expect(await db.chapters('PSA'), [23]);
    final verses = await db.verses('GEN', 1);
    expect(verses.first.text, startsWith('በመጀመሪያ'));
    final hits = await db.searchVerses('ብርሀን'); // homophone spelling of ብርሃን
    expect(hits.map((v) => v.bookId), containsAll(['GEN', 'JHN']));
  });

  test('mezmur filter + search', () async {
    final seasons = await db.seasons();
    expect(seasons.map((s) => s.id), containsAll(['meskel', 'genna', 'timkat', 'abiy_tsom', 'tinsae']));
    final meskel = await db.mezmurList(seasonId: 'meskel');
    expect(meskel, isNotEmpty);
    expect((await db.mezmurList(query: 'ዮርዳኖስ')).single.seasonId, 'timkat');
    expect(await db.mezmurList(seasonId: 'genna', query: 'ዮርዳኖስ'), isEmpty);
  });

  test('sinksar includes monthly commemorations', () async {
    final meskel = await db.sinksar(1, 17);
    expect(meskel.first.title, 'በዓለ መስቀል');
    final michael = await db.sinksar(3, 12);
    expect(michael.single.title, 'ቅዱስ ሚካኤል');
    expect(michael.single.isMonthly, isTrue);
  });

  test('gitsawe, foundations, answers, living, global search', () async {
    expect((await db.gitsawe(1, 17))!.gospel, isNotEmpty);
    expect(await db.gitsawe(2, 2), isNull);
    final roots = await db.topics();
    expect(roots.map((t) => t.id), contains('prayer'));
    expect((await db.topics(parentId: 'prayer')).single.id, 'prayer-hours');
    expect(await db.answers(categoryId: 'fasting'), hasLength(1));
    expect(await db.verseOfTheDay(DateTime(2027, 1, 1)), isNotNull);
    final results = await db.searchAll('መስቀል');
    expect(results.mezmur, isNotEmpty);
    expect(results.answers, isNotEmpty);
  });

  test('user data: bookmarks, highlights, settings', () async {
    final dir = await Directory.systemTemp.createTemp('wb_user');
    final user = await UserDb.open('${dir.path}/user.db', factory: databaseFactoryFfi);
    expect(await user.toggleBookmark('mezmur', 'meskel-001', 'x'), isTrue);
    expect(await user.isBookmarked('mezmur', 'meskel-001'), isTrue);
    expect(await user.toggleBookmark('mezmur', 'meskel-001', 'x'), isFalse);
    await user.setHighlight('GEN', 1, 3, 2);
    expect(await user.highlights('GEN', 1), {3: 2});
    await user.setHighlight('GEN', 1, 3, null);
    expect(await user.highlights('GEN', 1), isEmpty);
    await user.setSetting('reader_scale', '1.2');
    expect(await user.setting('reader_scale'), '1.2');
    await user.close();
    await dir.delete(recursive: true);
  });
}
