import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:http/http.dart' as http;
import 'package:path/path.dart' as p;

import '../data/content_store.dart';
import 'remote_service.dart';

enum PackCheckResult { upToDate, updated, unavailable, requiresAppUpdate, failed }

/// Downloads newer offline content published by admins (no APK rebuild).
class ContentPackService {
  ContentPackService({
    required this.remote,
    required this.store,
    required this.tempDir,
    required this.appBuild,
    http.Client? client,
  }) : _client = client ?? http.Client();

  final RemoteService remote;
  final ContentStore store;
  final Directory tempDir;
  final int appBuild;
  final http.Client _client;

  Future<PackCheckResult> checkAndInstall() async {
    final pack = await remote.latestContentPack();
    if (pack == null) return PackCheckResult.unavailable;
    if (pack.version <= store.contentVersion) return PackCheckResult.upToDate;
    if (pack.minAppBuild > appBuild) return PackCheckResult.requiresAppUpdate;

    final file = File(p.join(tempDir.path, 'content-pack-${pack.version}.db'));
    try {
      final response = await _client.send(http.Request('GET', Uri.parse(pack.downloadUrl)));
      if (response.statusCode != 200) return PackCheckResult.failed;
      final sink = file.openWrite();
      final digestSink = _DigestSink();
      final hasher = sha256.startChunkedConversion(digestSink);
      await for (final chunk in response.stream) {
        hasher.add(chunk);
        sink.add(chunk);
      }
      hasher.close();
      await sink.close();
      if (digestSink.value.toString() != pack.sha256.toLowerCase()) return PackCheckResult.failed;
      await store.installPack(file);
      return PackCheckResult.updated;
    } on Object {
      return PackCheckResult.failed;
    } finally {
      if (await file.exists()) await file.delete();
    }
  }
}

class _DigestSink implements Sink<Digest> {
  late Digest value;

  @override
  void add(Digest data) => value = data;

  @override
  void close() {}
}
