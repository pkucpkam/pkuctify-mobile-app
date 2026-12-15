import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../utils/format.dart';
import 'models.dart';

enum LibraryStatus { idle, loading, denied, permanentlyDenied, ready, error }

/// Thư viện nhạc trong máy.
///
/// Không tự quét file: đọc thẳng MediaStore của Android (cơ sở dữ liệu nhạc
/// mà hệ điều hành đã index sẵn), nên mở app gần như tức thì và không tốn
/// pin cho việc quét lại.
class MediaLibrary extends ChangeNotifier {
  static const _channel = MethodChannel('pkuctify/media');
  static const _kFavorites = 'favorites';

  LibraryStatus _status = LibraryStatus.idle;
  LibraryStatus get status => _status;
  String? errorMessage;

  List<Song> songs = const [];
  List<Album> albums = const [];
  List<Artist> artists = const [];
  List<Album> recentAlbums = const [];
  List<Artist> topArtists = const [];

  Map<int, Song> _songById = const {};
  Map<int, Album> _albumById = const {};
  Map<String, Artist> _artistByName = const {};
  Set<int> _favorites = {};

  bool _busy = false;

  Song? songById(int id) => _songById[id];
  Album? albumById(int id) => _albumById[id];
  Artist? artistByName(String name) => _artistByName[name];

  /// Đọc (hoặc làm mới) thư viện. Khi đã sẵn sàng thì làm mới "êm",
  /// không chuyển về màn hình loading để giữ nguyên vị trí người dùng.
  Future<void> load({bool request = true}) async {
    if (_busy) return;
    _busy = true;
    final silent = _status == LibraryStatus.ready;
    if (!silent) {
      _status = LibraryStatus.loading;
      notifyListeners();
    }

    try {
      final prefs = await SharedPreferences.getInstance();
      _favorites = (prefs.getStringList(_kFavorites) ?? const [])
          .map(int.tryParse)
          .whereType<int>()
          .toSet();

      final denied = await _ensurePermission(request: request);
      if (denied != null) {
        _status = denied;
      } else {
        final raw =
            await _channel.invokeListMethod<Object?>('getSongs') ?? const [];
        final list = [
          for (final item in raw) Song.fromMap(item! as Map<Object?, Object?>),
        ];
        _index(list);
        _status = LibraryStatus.ready;
      }
    } on PlatformException catch (e) {
      errorMessage = e.message;
      if (!silent) _status = LibraryStatus.error;
    } finally {
      _busy = false;
    }
    notifyListeners();
  }

  /// Trả về null nếu đã có quyền, ngược lại trả về trạng thái bị từ chối.
  Future<LibraryStatus?> _ensurePermission({required bool request}) async {
    final sdk = await _channel.invokeMethod<int>('sdkInt') ?? 33;
    final permission = sdk >= 33 ? Permission.audio : Permission.storage;

    var state = await permission.status;
    if (!state.isGranted && !state.isLimited && request) {
      state = await permission.request();
    }
    if (state.isGranted || state.isLimited) return null;
    return state.isPermanentlyDenied
        ? LibraryStatus.permanentlyDenied
        : LibraryStatus.denied;
  }

  void _index(List<Song> list) {
    songs = list;
    _songById = {for (final s in list) s.id: s};

    final byAlbum = <int, List<Song>>{};
    for (final s in list) {
      (byAlbum[s.albumId] ??= []).add(s);
    }
    albums = [
      for (final entry in byAlbum.entries)
        Album(
          id: entry.key,
          title: entry.value.first.album,
          artist: _mainArtist(entry.value),
          songs: entry.value..sort(_byTrack),
        ),
    ]..sort((a, b) => a.title.toLowerCase().compareTo(b.title.toLowerCase()));
    _albumById = {for (final a in albums) a.id: a};

    final byArtist = <String, List<Song>>{};
    for (final s in list) {
      (byArtist[s.artist] ??= []).add(s);
    }
    artists = [
      for (final entry in byArtist.entries)
        Artist(
          name: entry.key,
          songs: entry.value,
          albums: {for (final s in entry.value) s.albumId}
              .map((id) => _albumById[id])
              .whereType<Album>()
              .toList(),
        ),
    ]..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
    _artistByName = {for (final a in artists) a.name: a};

    recentAlbums = List.of(albums)
      ..sort((a, b) => b.latestAdded.compareTo(a.latestAdded));
    topArtists = List.of(artists)
      ..sort((a, b) => b.songs.length.compareTo(a.songs.length));
  }

  static int _byTrack(Song a, Song b) {
    final byTrack = a.track.compareTo(b.track);
    return byTrack != 0 ? byTrack : a.title.compareTo(b.title);
  }

  static String _mainArtist(List<Song> songs) {
    final counts = <String, int>{};
    for (final s in songs) {
      counts[s.artist] = (counts[s.artist] ?? 0) + 1;
    }
    return counts.entries.reduce((a, b) => b.value > a.value ? b : a).key;
  }

  // ---------------------------------------------------------------- Tìm kiếm

  List<Song> searchSongs(String query, {int limit = 100}) {
    final tokens = normalizeText(query)
        .split(RegExp(r'\s+'))
        .where((t) => t.isNotEmpty)
        .toList();
    if (tokens.isEmpty) return const [];
    final result = <Song>[];
    for (final s in songs) {
      if (tokens.every(s.searchKey.contains)) {
        result.add(s);
        if (result.length >= limit) break;
      }
    }
    return result;
  }

  List<Album> searchAlbums(String query, {int limit = 3}) {
    final q = normalizeText(query.trim());
    if (q.isEmpty) return const [];
    return albums
        .where((a) => normalizeText(a.title).contains(q))
        .take(limit)
        .toList();
  }

  List<Artist> searchArtists(String query, {int limit = 3}) {
    final q = normalizeText(query.trim());
    if (q.isEmpty) return const [];
    return artists
        .where((a) => normalizeText(a.name).contains(q))
        .take(limit)
        .toList();
  }

  // --------------------------------------------------------- Bài hát đã thích

  bool isFavorite(int songId) => _favorites.contains(songId);

  List<Song> get likedSongs =>
      [for (final s in songs) if (_favorites.contains(s.id)) s];

  Future<void> toggleFavorite(int songId) async {
    if (!_favorites.remove(songId)) _favorites.add(songId);
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList(
      _kFavorites,
      [for (final id in _favorites) '$id'],
    );
  }
}
