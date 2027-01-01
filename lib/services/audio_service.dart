import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:just_audio/just_audio.dart';
import 'package:path/path.dart' as p;

/// Optional Mezmur audio: streams or plays a locally downloaded copy.
class AudioService extends ChangeNotifier {
  AudioService(this._cacheDir, {http.Client? client}) : _client = client ?? http.Client();

  final Directory _cacheDir;
  final http.Client _client;
  AudioPlayer? _player;
  String? _currentUrl;
  final Set<String> _downloading = {};

  String? get currentUrl => _currentUrl;
  bool get isPlaying => _player?.playing ?? false;
  bool isDownloading(String url) => _downloading.contains(url);

  File cachedFile(String url) =>
      File(p.join(_cacheDir.path, '${sha1.convert(url.codeUnits)}${p.extension(Uri.parse(url).path)}'));

  Future<bool> isDownloaded(String url) => cachedFile(url).exists();

  Future<void> toggle(String url) async {
    final player = _player ??= AudioPlayer();
    if (_currentUrl == url && player.playing) {
      await player.pause();
      notifyListeners();
      return;
    }
    if (_currentUrl != url) {
      final local = cachedFile(url);
      if (await local.exists()) {
        await player.setFilePath(local.path);
      } else {
        await player.setUrl(url);
      }
      _currentUrl = url;
    }
    notifyListeners();
    await player.play();
    notifyListeners();
  }

  Future<void> stop() async {
    await _player?.stop();
    _currentUrl = null;
    notifyListeners();
  }

  Future<bool> download(String url) async {
    if (_downloading.contains(url)) return false;
    _downloading.add(url);
    notifyListeners();
    final target = cachedFile(url);
    final partial = File('${target.path}.part');
    try {
      await _cacheDir.create(recursive: true);
      final response = await _client.send(http.Request('GET', Uri.parse(url)));
      if (response.statusCode != 200) return false;
      final sink = partial.openWrite();
      await response.stream.pipe(sink);
      await partial.rename(target.path);
      return true;
    } on Object {
      if (await partial.exists()) await partial.delete();
      return false;
    } finally {
      _downloading.remove(url);
      notifyListeners();
    }
  }

  @override
  void dispose() {
    _player?.dispose();
    super.dispose();
  }
}
