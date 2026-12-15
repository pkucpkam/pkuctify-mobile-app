import 'dart:collection';

import 'package:flutter/services.dart';

/// Bộ nhớ đệm ảnh bìa album (LRU, giới hạn số lượng).
///
/// - Ảnh được thu nhỏ ngay bên Android (thumbnail), Dart chỉ nhận vài chục KB.
/// - Mỗi album chỉ tải một lần cho mỗi cỡ; album không có ảnh cũng được nhớ
///   lại (null) để khỏi hỏi lại.
class ArtworkCache {
  ArtworkCache._();
  static final ArtworkCache instance = ArtworkCache._();

  static const _channel = MethodChannel('pkuctify/media');
  static const _maxEntries = 150;

  final LinkedHashMap<String, Uint8List?> _cache = LinkedHashMap();
  final Map<String, Future<Uint8List?>> _pending = {};

  static String _key(int albumId, int size) => '$albumId@$size';

  bool contains(int albumId, int size) =>
      _cache.containsKey(_key(albumId, size));

  Uint8List? peek(int albumId, int size) {
    final key = _key(albumId, size);
    if (!_cache.containsKey(key)) return null;
    // Đưa lên cuối để đánh dấu "mới dùng".
    final value = _cache.remove(key);
    _cache[key] = value;
    return value;
  }

  Future<Uint8List?> load(int albumId, int size) {
    final key = _key(albumId, size);
    if (_cache.containsKey(key)) return Future.value(peek(albumId, size));
    return _pending[key] ??= _fetch(albumId, size, key);
  }

  Future<Uint8List?> _fetch(int albumId, int size, String key) async {
    Uint8List? bytes;
    try {
      bytes = await _channel.invokeMethod<Uint8List>(
        'getArtwork',
        {'albumId': albumId, 'size': size},
      );
    } on PlatformException {
      bytes = null;
    }
    _pending.remove(key);
    _cache[key] = bytes;
    while (_cache.length > _maxEntries) {
      _cache.remove(_cache.keys.first);
    }
    return bytes;
  }
}
