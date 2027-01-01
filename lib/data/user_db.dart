import 'package:sqflite/sqflite.dart';

/// Per-user data (bookmarks, verse highlights, reader settings). Kept apart
/// from the content DB so content-pack updates never wipe it.
class UserDb {
  UserDb(this._db);

  final Database _db;

  static Future<UserDb> open(String path, {DatabaseFactory? factory}) async {
    final f = factory ?? databaseFactory;
    final db = await f.openDatabase(
      path,
      options: OpenDatabaseOptions(
        version: 1,
        onCreate: (db, _) async {
          await db.execute(
            'CREATE TABLE bookmarks (kind TEXT NOT NULL, ref TEXT NOT NULL, title TEXT NOT NULL, '
            'created_at INTEGER NOT NULL, PRIMARY KEY (kind, ref))',
          );
          await db.execute(
            'CREATE TABLE highlights (book_id TEXT NOT NULL, chapter INTEGER NOT NULL, verse INTEGER NOT NULL, '
            'color INTEGER NOT NULL, created_at INTEGER NOT NULL, PRIMARY KEY (book_id, chapter, verse))',
          );
          await db.execute('CREATE TABLE settings (key TEXT PRIMARY KEY, value TEXT NOT NULL)');
        },
      ),
    );
    return UserDb(db);
  }

  Future<void> close() => _db.close();

  Future<bool> isBookmarked(String kind, String ref) async =>
      (await _db.query('bookmarks', where: 'kind = ? AND ref = ?', whereArgs: [kind, ref])).isNotEmpty;

  /// Returns the new bookmarked state.
  Future<bool> toggleBookmark(String kind, String ref, String title) async {
    if (await isBookmarked(kind, ref)) {
      await _db.delete('bookmarks', where: 'kind = ? AND ref = ?', whereArgs: [kind, ref]);
      return false;
    }
    await _db.insert('bookmarks', {
      'kind': kind,
      'ref': ref,
      'title': title,
      'created_at': DateTime.now().millisecondsSinceEpoch,
    });
    return true;
  }

  Future<List<Map<String, Object?>>> bookmarks(String kind) =>
      _db.query('bookmarks', where: 'kind = ?', whereArgs: [kind], orderBy: 'created_at DESC');

  Future<Map<int, int>> highlights(String bookId, int chapter) async {
    final rows = await _db.query('highlights', where: 'book_id = ? AND chapter = ?', whereArgs: [bookId, chapter]);
    return {for (final r in rows) r['verse']! as int: r['color']! as int};
  }

  Future<void> setHighlight(String bookId, int chapter, int verse, int? color) async {
    if (color == null) {
      await _db.delete('highlights',
          where: 'book_id = ? AND chapter = ? AND verse = ?', whereArgs: [bookId, chapter, verse]);
      return;
    }
    await _db.insert(
      'highlights',
      {
        'book_id': bookId,
        'chapter': chapter,
        'verse': verse,
        'color': color,
        'created_at': DateTime.now().millisecondsSinceEpoch,
      },
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  Future<String?> setting(String key) async {
    final rows = await _db.query('settings', where: 'key = ?', whereArgs: [key]);
    return rows.isEmpty ? null : rows.first['value'] as String;
  }

  Future<void> setSetting(String key, String value) =>
      _db.insert('settings', {'key': key, 'value': value}, conflictAlgorithm: ConflictAlgorithm.replace);
}
