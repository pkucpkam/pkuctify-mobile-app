import '../utils/format.dart';

class Song {
  Song({
    required this.id,
    required this.title,
    required this.artist,
    required this.album,
    required this.albumId,
    required this.track,
    required this.duration,
    required this.dateAdded,
    required this.uri,
    this.source = '',
    this.artUrl,
  });

  /// Tiền tố của [uri] cho bài YouTube: `yt:<videoId>`.
  static const youTubeScheme = 'yt:';

  factory Song.fromMap(Map<Object?, Object?> map) {
    String text(Object? value, String fallback) {
      final s = value as String?;
      if (s == null || s.trim().isEmpty || s == '<unknown>') return fallback;
      return s;
    }

    int number(Object? value) => (value as num?)?.toInt() ?? 0;

    return Song(
      id: number(map['id']),
      title: text(map['title'], 'Không có tiêu đề'),
      artist: text(map['artist'], 'Nghệ sĩ không rõ'),
      album: text(map['album'], 'Album không rõ'),
      albumId: number(map['albumId']),
      // MediaStore lưu số đĩa * 1000 + số bài.
      track: number(map['track']) % 1000,
      duration: Duration(milliseconds: number(map['duration'])),
      dateAdded: number(map['dateAdded']),
      uri: map['uri']! as String,
      source: text(map['source'], ''),
      artUrl: map['artUrl'] as String?,
    );
  }

  /// Dạng lưu xuống file JSON, khớp với [Song.fromMap].
  Map<String, Object?> toMap() => {
        'id': id,
        'title': title,
        'artist': artist,
        'album': album,
        'albumId': albumId,
        'track': track,
        'duration': duration.inMilliseconds,
        'dateAdded': dateAdded,
        'uri': uri,
        'source': source,
        if (artUrl != null) 'artUrl': artUrl,
      };

  final int id;
  final String title;
  final String artist;
  final String album;
  final int albumId;
  final int track;
  final Duration duration;
  final int dateAdded;
  final String uri;

  /// Thư mục đã thêm bài này vào (rỗng nếu bài lấy từ MediaStore,
  /// 'youtube' nếu là bài YouTube).
  final String source;

  /// Ảnh bìa dạng URL (bài YouTube). Bài trong máy dùng ảnh theo [albumId].
  final String? artUrl;

  /// Bài phát qua mạng từ YouTube (cần internet).
  bool get isYouTube => uri.startsWith(youTubeScheme);

  /// ID video YouTube, chỉ có nghĩa khi [isYouTube].
  String get videoId => uri.substring(youTubeScheme.length);

  /// Tính một lần, dùng cho mọi lần tìm kiếm.
  late final String searchKey = normalizeText('$title $artist $album');
}

class Album {
  Album({
    required this.id,
    required this.title,
    required this.artist,
    required this.songs,
  });

  final int id;
  final String title;
  final String artist;
  final List<Song> songs;

  late final int latestAdded = songs.fold<int>(
    0,
    (latest, s) => s.dateAdded > latest ? s.dateAdded : latest,
  );
}

class Artist {
  Artist({required this.name, required this.songs, required this.albums});

  final String name;
  final List<Song> songs;
  final List<Album> albums;

  int get artworkAlbumId {
    if (albums.isNotEmpty) return albums.first.id;
    if (songs.isNotEmpty) return songs.first.albumId;
    return 0;
  }
}

Duration totalDuration(Iterable<Song> songs) =>
    songs.fold<Duration>(Duration.zero, (total, s) => total + s.duration);
