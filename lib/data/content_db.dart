import 'package:sqflite/sqflite.dart';

import 'ethiopic_fold.dart';
import 'models.dart';

/// Read-only access to the offline content database built by
/// `tools/build_db.py`. All screens read from here; nothing is parsed on the phone.
class ContentDb {
  ContentDb(this._db);

  static const supportedSchemaVersion = 1;

  final Database _db;

  static Future<ContentDb> open(String path, {DatabaseFactory? factory}) async {
    final f = factory ?? databaseFactory;
    final db = await f.openDatabase(path, options: OpenDatabaseOptions(readOnly: true, singleInstance: false));
    return ContentDb(db);
  }

  Future<void> close() => _db.close();

  Future<Map<String, String>> meta() async {
    final rows = await _db.query('meta');
    return {for (final r in rows) r['key']! as String: r['value']! as String};
  }

  Future<int> contentVersion() async => int.tryParse((await meta())['content_version'] ?? '') ?? 0;

  // -- Bible ---------------------------------------------------------------
  Future<List<BibleBook>> books({String? testament}) async {
    final rows = await _db.query(
      'bible_books',
      where: testament == null ? null : 'testament = ?',
      whereArgs: testament == null ? null : [testament],
      orderBy: 'sort',
    );
    return rows.map(BibleBook.fromRow).toList();
  }

  Future<BibleBook?> book(String id) async {
    final rows = await _db.query('bible_books', where: 'id = ?', whereArgs: [id]);
    return rows.isEmpty ? null : BibleBook.fromRow(rows.first);
  }

  /// Chapters that have text in this content version.
  Future<List<int>> chapters(String bookId) async {
    final rows = await _db.rawQuery(
      'SELECT DISTINCT chapter FROM bible_verses WHERE book_id = ? ORDER BY chapter',
      [bookId],
    );
    return rows.map((r) => r['chapter']! as int).toList();
  }

  Future<List<Verse>> verses(String bookId, int chapter) async {
    final rows = await _db.query(
      'bible_verses',
      where: 'book_id = ? AND chapter = ?',
      whereArgs: [bookId, chapter],
      orderBy: 'verse',
    );
    return rows.map(Verse.fromRow).toList();
  }

  Future<List<Verse>> searchVerses(String query, {int limit = 100}) async {
    final fts = buildFtsQuery(query);
    if (fts == null) return const [];
    final rows = await _db.rawQuery(
      'SELECT v.* FROM bible_fts f JOIN bible_verses v ON v.id = f.docid '
      'JOIN bible_books b ON b.id = v.book_id '
      'WHERE bible_fts MATCH ? ORDER BY b.sort, v.chapter, v.verse LIMIT ?',
      [fts, limit],
    );
    return rows.map(Verse.fromRow).toList();
  }

  // -- Mezmur --------------------------------------------------------------
  Future<List<MezmurSeason>> seasons() async =>
      (await _db.query('mezmur_seasons', orderBy: 'sort')).map(MezmurSeason.fromRow).toList();

  Future<List<Mezmur>> mezmurList({String? seasonId, String? query, int limit = 500}) async {
    final fts = query == null ? null : buildFtsQuery(query);
    final where = <String>[];
    final args = <Object?>[];
    if (seasonId != null) {
      where.add('m.season_id = ?');
      args.add(seasonId);
    }
    var sql = 'SELECT m.* FROM mezmur m';
    if (fts != null) {
      sql += ' JOIN mezmur_fts f ON f.docid = m.id';
      where.add('mezmur_fts MATCH ?');
      args.add(fts);
    }
    if (where.isNotEmpty) sql += ' WHERE ${where.join(' AND ')}';
    sql += ' ORDER BY m.sort LIMIT ?';
    args.add(limit);
    return (await _db.rawQuery(sql, args)).map(Mezmur.fromRow).toList();
  }

  Future<Mezmur?> mezmur(int id) async {
    final rows = await _db.query('mezmur', where: 'id = ?', whereArgs: [id]);
    return rows.isEmpty ? null : Mezmur.fromRow(rows.first);
  }

  // -- Sinksar / Gitsawe --------------------------------------------------
  /// Entries for an Ethiopian month/day, including monthly commemorations.
  Future<List<SinksarEntry>> sinksar(int month, int day) async {
    final rows = await _db.query(
      'sinksar',
      where: '(month = ? OR month = 0) AND day = ?',
      whereArgs: [month, day],
      orderBy: 'is_major_feast DESC, month DESC, id',
    );
    return rows.map(SinksarEntry.fromRow).toList();
  }

  Future<GitsaweReading?> gitsawe(int month, int day) async {
    final rows = await _db.query('gitsawe', where: 'month = ? AND day = ?', whereArgs: [month, day]);
    return rows.isEmpty ? null : GitsaweReading.fromRow(rows.first);
  }

  // -- Foundations ---------------------------------------------------------
  Future<List<Topic>> topics({String? parentId}) async {
    final rows = await _db.query(
      'topics',
      where: parentId == null ? 'parent_id IS NULL' : 'parent_id = ?',
      whereArgs: parentId == null ? null : [parentId],
      orderBy: 'sort',
    );
    return rows.map(Topic.fromRow).toList();
  }

  Future<List<Lesson>> lessons(String topicId) async =>
      (await _db.query('lessons', where: 'topic_id = ?', whereArgs: [topicId], orderBy: 'sort'))
          .map(Lesson.fromRow)
          .toList();

  Future<Lesson?> lesson(int id) async {
    final rows = await _db.query('lessons', where: 'id = ?', whereArgs: [id]);
    return rows.isEmpty ? null : Lesson.fromRow(rows.first);
  }

  // -- Orthodox answers ----------------------------------------------------
  Future<List<AnswerCategory>> answerCategories() async =>
      (await _db.query('answer_categories', orderBy: 'sort')).map(AnswerCategory.fromRow).toList();

  Future<List<Answer>> answers({String? categoryId, String? query}) async {
    final fts = query == null ? null : buildFtsQuery(query);
    final where = <String>[];
    final args = <Object?>[];
    var sql = 'SELECT a.* FROM answers a';
    if (fts != null) {
      sql += ' JOIN answers_fts f ON f.docid = a.id';
      where.add('answers_fts MATCH ?');
      args.add(fts);
    }
    if (categoryId != null) {
      where.add('a.category_id = ?');
      args.add(categoryId);
    }
    if (where.isNotEmpty) sql += ' WHERE ${where.join(' AND ')}';
    sql += ' ORDER BY a.id';
    return (await _db.rawQuery(sql, args)).map(Answer.fromRow).toList();
  }

  // -- Christian living ----------------------------------------------------
  Future<List<DailyVerse>> dailyVerses() async => (await _db.query('living_verses', orderBy: 'id'))
      .map((r) => DailyVerse(ref: r['ref']! as String, text: r['text']! as String))
      .toList();

  Future<DailyVerse?> verseOfTheDay(DateTime date) async {
    final verses = await dailyVerses();
    if (verses.isEmpty) return null;
    final dayOfYear = date.difference(DateTime(date.year)).inDays;
    return verses[dayOfYear % verses.length];
  }

  Future<List<LivingModule>> livingModules() async =>
      (await _db.query('living_modules', orderBy: 'sort')).map(LivingModule.fromRow).toList();

  // -- Global search -------------------------------------------------------
  Future<SearchResults> searchAll(String query, {int perSection = 20}) async {
    final fts = buildFtsQuery(query);
    if (fts == null) return const SearchResults();
    final lessonRows = await _db.rawQuery(
      'SELECT l.* FROM lessons_fts f JOIN lessons l ON l.id = f.docid WHERE lessons_fts MATCH ? LIMIT ?',
      [fts, perSection],
    );
    return SearchResults(
      mezmur: await mezmurList(query: query, limit: perSection),
      verses: await searchVerses(query, limit: perSection),
      lessons: lessonRows.map(Lesson.fromRow).toList(),
      answers: (await answers(query: query)).take(perSection).toList(),
    );
  }
}
