import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

import 'content_db.dart';

/// Owns the active [ContentDb]. The bundled database (built in CI) is copied
/// out of the APK assets; a newer content pack downloaded from Supabase Storage
/// replaces it without an APK rebuild.
class ContentStore extends ChangeNotifier {
  ContentStore._(this._dir, this._db, this._version, this._factory);

  static const assetPath = 'assets/db/wuludebrihan.db';

  /// SHA-256 of the bundled DB, injected by CI; when empty (local debug builds)
  /// the asset is re-copied on every launch.
  static const bundledSha256 = String.fromEnvironment('CONTENT_DB_SHA256');

  final Directory _dir;
  final DatabaseFactory _factory;
  ContentDb _db;
  int _version;

  ContentDb get db => _db;
  int get contentVersion => _version;

  File get _bundledFile => File(p.join(_dir.path, 'bundled.db'));
  File get _packFile => File(p.join(_dir.path, 'pack.db'));
  File get _markerFile => File(p.join(_dir.path, 'bundled.marker'));

  static Future<ContentStore> open(Directory dir, {AssetBundle? bundle, DatabaseFactory? factory}) async {
    final f = factory ?? databaseFactory;
    await dir.create(recursive: true);
    final store = ContentStore._(dir, ContentDb(await _placeholder(f)), 0, f);
    await store._copyBundledIfNeeded(bundle ?? rootBundle);
    await store._openBest();
    return store;
  }

  static Future<Database> _placeholder(DatabaseFactory f) => f.openDatabase(inMemoryDatabasePath);

  Future<void> _copyBundledIfNeeded(AssetBundle bundle) async {
    final marker = bundledSha256;
    if (marker.isNotEmpty && await _bundledFile.exists() && await _markerFile.exists()) {
      if (await _markerFile.readAsString() == marker) return;
    }
    final data = await bundle.load(assetPath);
    final tmp = File('${_bundledFile.path}.tmp');
    await tmp.writeAsBytes(data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes), flush: true);
    await tmp.rename(_bundledFile.path);
    await _markerFile.writeAsString(marker);
  }

  Future<({int version, int schema})?> _inspect(File file) async {
    if (!await file.exists()) return null;
    try {
      final db = await ContentDb.open(file.path, factory: _factory);
      try {
        final meta = await db.meta();
        return (
          version: int.tryParse(meta['content_version'] ?? '') ?? 0,
          schema: int.tryParse(meta['schema_version'] ?? '') ?? 0,
        );
      } finally {
        await db.close();
      }
    } on Object catch (error) {
      debugPrint('Ignoring unreadable content DB ${file.path}: $error');
      return null;
    }
  }

  Future<void> _openBest() async {
    final bundled = await _inspect(_bundledFile);
    final pack = await _inspect(_packFile);
    var chosen = _bundledFile;
    var version = bundled?.version ?? 0;
    if (pack != null && pack.schema == ContentDb.supportedSchemaVersion && pack.version > version) {
      chosen = _packFile;
      version = pack.version;
    }
    final previous = _db;
    _db = await ContentDb.open(chosen.path, factory: _factory);
    _version = version;
    await previous.close();
    notifyListeners();
  }

  /// Validates a downloaded pack (already checksum-verified) and activates it.
  Future<void> installPack(File downloaded) async {
    final info = await _inspect(downloaded);
    if (info == null || info.schema != ContentDb.supportedSchemaVersion) {
      throw const FormatException('Content pack is not a compatible database');
    }
    if (info.version <= _version) return;
    final staged = File('${_packFile.path}.new');
    await downloaded.copy(staged.path);
    final previous = _db;
    _db = ContentDb(await _placeholder(_factory));
    await previous.close();
    await staged.rename(_packFile.path);
    await _openBest();
  }
}
