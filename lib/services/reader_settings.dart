import 'package:flutter/foundation.dart';

import '../data/user_db.dart';

/// Reader font scaling (A- / A+) shared by every reader surface.
class ReaderSettings extends ChangeNotifier {
  ReaderSettings(this._userDb, this._scale);

  static const minScale = 0.8;
  static const maxScale = 2.2;
  static const step = 0.1;

  final UserDb? _userDb;
  double _scale;

  double get scale => _scale;

  static Future<ReaderSettings> load(UserDb db) async =>
      ReaderSettings(db, double.tryParse(await db.setting('reader_scale') ?? '') ?? 1.0);

  void increase() => _set(_scale + step);
  void decrease() => _set(_scale - step);

  void _set(double value) {
    final next = double.parse(value.clamp(minScale, maxScale).toStringAsFixed(2));
    if (next == _scale) return;
    _scale = next;
    _userDb?.setSetting('reader_scale', '$next');
    notifyListeners();
  }
}
