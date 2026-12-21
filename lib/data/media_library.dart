import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../utils/format.dart';
import 'models.dart';

enum LibraryStatus { idle, loading, denied, permanentlyDenied, ready, error }

/// Thư viện nhạc trong máy (nhạc YouTube nằm riêng ở YouTubeLibrary).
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

  /// Bài lấy từ MediaStore, và bài đã thêm từ thư mục người dùng chọn.
  List<Song> _mediaSongs = const [];
  List<Song> _imported = const [];
  List<String> _importFolders = const [];

  /// Đang quét một thư mục (dùng để chặn bấm đúp).
  bool importing = false;

  List<String> get importFolders => _importFolders;

  bool _busy = false;

  /// Bài từ nguồn khác (YouTube), để "Bài hát đã thích" và việc khôi phục
  /// hàng đợi thấy được cả chúng. Gán trong main().
  Iterable<Song> Function() extraSongs = () => const [];
  Song? Function(int id) extraSongById = (_) => null;

  Song? songById(int id) => _songById[id] ?? extraSongById(id);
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
        _mediaSongs = list;
        await _readImported();
        _index([..._mediaSongs, ..._imported]);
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

  // ------------------------------------------------- Thêm nhạc từ thư mục

  /// Quét một thư mục do người dùng chọn, rồi lưu kết quả xuống file.
  /// Quét lại đúng thư mục đó sẽ thay thế kết quả cũ của nó.
  /// Trả về số bài tìm thấy.
  Future<int> importFolder(String folderPath) async {
    importing = true;
    notifyListeners();
    try {
      final raw = await _channel.invokeListMethod<Object?>(
            'scanFolder',
            {'path': folderPath},
          ) ??
          const [];
      final fresh = [
        for (final item in raw) Song.fromMap(item! as Map<Object?, Object?>),
      ];

      _imported = [
        for (final s in _imported)
          if (s.source != folderPath) s,
        ...fresh,
      ];
      if (!_importFolders.contains(folderPath)) {
        _importFolders = [..._importFolders, folderPath];
      }
      await _writeImported();
      _index([..._mediaSongs, ..._imported]);
      return fresh.length;
    } finally {
      importing = false;
      notifyListeners();
    }
  }

  /// Gỡ một thư mục đã thêm: bỏ các bài của nó khỏi thư viện.
  Future<void> removeImportFolder(String folderPath) async {
    _imported = [
      for (final s in _imported)
        if (s.source != folderPath) s,
    ];
    _importFolders = [
      for (final f in _importFolders)
        if (f != folderPath) f,
    ];
    await _writeImported();
    _index([..._mediaSongs, ..._imported]);
    notifyListeners();
  }

  Future<File> _cacheFile() async {
    final dir = await getApplicationSupportDirectory();
    return File('${dir.path}/imported_library.json');
  }

  /// Đọc danh sách đã thêm. Lỗi đọc thì bỏ qua, app vẫn chạy với MediaStore.
  Future<void> _readImported() async {
    try {
      final file = await _cacheFile();
      if (!await file.exists()) return;
      final data = jsonDecode(await file.readAsString()) as Map<String, dynamic>;
      _importFolders = [
        for (final f in (data['folders'] as List?) ?? const []) f as String,
      ];
      _imported = [
        for (final m in (data['songs'] as List?) ?? const [])
          Song.fromMap(Map<Object?, Object?>.from(m as Map)),
      ];
    } catch (e) {
      debugPrint('Không đọc được thư viện đã thêm: $e');
    }
  }

  Future<void> _writeImported() async {
    final file = await _cacheFile();
    await file.writeAsString(
      jsonEncode({
        'folders': _importFolders,
        'songs': [for (final s in _imported) s.toMap()],
      }),
    );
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
    for (final s in [...songs, ...extraSongs()]) {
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

  List<Song> get likedSongs => [
        for (final s in songs)
          if (_favorites.contains(s.id)) s,
        for (final s in extraSongs())
          if (_favorites.contains(s.id)) s,
      ];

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
