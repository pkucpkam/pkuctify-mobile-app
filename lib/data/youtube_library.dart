import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';
import 'package:youtube_explode_dart/youtube_explode_dart.dart';

import 'models.dart';

/// Một danh sách phát lấy từ YouTube (hoặc nhóm "bài lẻ" dán từng link).
class YtPlaylist {
  YtPlaylist({
    required this.id,
    required this.title,
    required this.author,
    required this.tracks,
    required this.updatedAt,
  });

  factory YtPlaylist.fromMap(Map<String, dynamic> map) => YtPlaylist(
        id: map['id'] as String,
        title: map['title'] as String? ?? 'Playlist YouTube',
        author: map['author'] as String? ?? '',
        updatedAt: (map['updatedAt'] as num?)?.toInt() ?? 0,
        tracks: [
          for (final m in (map['tracks'] as List?) ?? const [])
            Song.fromMap(Map<Object?, Object?>.from(m as Map)),
        ],
      );

  Map<String, Object?> toMap() => {
        'id': id,
        'title': title,
        'author': author,
        'updatedAt': updatedAt,
        'tracks': [for (final s in tracks) s.toMap()],
      };

  /// ID playlist trên YouTube, hoặc [YouTubeLibrary.singlesId].
  final String id;
  String title;
  String author;
  List<Song> tracks;

  /// Lần đồng bộ gần nhất (ms từ epoch).
  int updatedAt;

  bool get isSingles => id == YouTubeLibrary.singlesId;
  String? get coverUrl => tracks.isEmpty ? null : tracks.first.artUrl;
}

enum YtImportKind { playlist, video }

class YtImportResult {
  const YtImportResult(this.kind, this.title, this.count, {this.playlistId});

  final YtImportKind kind;
  final String title;

  /// Số bài của playlist, hoặc 1 / 0 (đã có sẵn) với link bài lẻ.
  final int count;
  final String? playlistId;
}

/// Nhạc YouTube của app: các playlist đã import + bài lẻ, và bản tải về.
///
/// Chỉ lưu thông tin bài (video ID, tên, kênh, ảnh) xuống file. URL luồng
/// audio thì hết hạn sau vài giờ nên KHÔNG lưu, mà lấy lúc sắp phát
/// (xem [openForPlayback]).
///
/// Bản tải về nằm ở `<thư mục riêng của app>/youtube/<videoId>.m4a` (kèm
/// `<videoId>.jpg` làm ảnh bìa). Không cần quyền ghi bộ nhớ; gỡ app thì mất.
class YouTubeLibrary extends ChangeNotifier {
  static const singlesId = 'singles';
  static const singlesTitle = 'Bài lẻ từ YouTube';

  /// Tạo lúc cần lần đầu, để người chỉ nghe offline không tốn gì.
  YoutubeExplode? _yt;
  YoutubeExplode get _client => _yt ??= YoutubeExplode();

  /// Dùng chung cho mọi lần tải luồng audio.
  final http.Client httpClient = http.Client();

  List<YtPlaylist> playlists = const [];
  Map<int, Song> _songById = const {};

  /// Đang import / đồng bộ (dùng để chặn bấm đúp).
  bool busy = false;

  /// Thông báo ngắn cho người dùng (lỗi tải...). Gán trong app.dart.
  void Function(String message) onNotice = (_) {};

  Iterable<Song> get allSongs => _songById.values;
  Song? songById(int id) => _songById[id];

  YtPlaylist? playlistById(String id) {
    for (final p in playlists) {
      if (p.id == id) return p;
    }
    return null;
  }

  // ------------------------------------------------------------ Lưu / đọc

  Future<File> _file() async {
    final dir = await getApplicationSupportDirectory();
    return File('${dir.path}/youtube_library.json');
  }

  /// Đọc file JSON nhỏ trong máy, không cần mạng.
  Future<void> load() async {
    await _scanDownloads();
    try {
      final file = await _file();
      if (await file.exists()) {
        final data =
            jsonDecode(await file.readAsString()) as Map<String, dynamic>;
        playlists = [
          for (final m in (data['playlists'] as List?) ?? const [])
            YtPlaylist.fromMap(Map<String, dynamic>.from(m as Map)),
        ];
      }
    } catch (e) {
      debugPrint('Không đọc được thư viện YouTube: $e');
    }
    _reindex();
    notifyListeners();
  }

  Future<void> _save() async {
    final file = await _file();
    await file.writeAsString(
      jsonEncode({'playlists': [for (final p in playlists) p.toMap()]}),
    );
  }

  void _reindex() {
    _songById = {
      for (final p in playlists)
        for (final s in p.tracks) s.id: s,
    };
  }

  Future<void> _commit() async {
    _reindex();
    notifyListeners();
    await _save();
    await _deleteOrphanDownloads();
  }

  // --------------------------------------------------------------- Import

  /// Nhận link video, link playlist (youtube.com, youtu.be, music.youtube.com)
  /// và Mix / danh sách đề xuất (list=RD...).
  ///
  /// Link `watch?v=...&list=...` được coi là playlist. Muốn thêm đúng một bài
  /// thì bỏ phần `&list=...` đi.
  Future<YtImportResult> addLink(String link) async {
    // Link Shorts có đuôi "?si=..." thì bộ đọc ID không nhận, cắt đi.
    final text = link.trim().replaceFirstMapped(
          RegExp(r'(/shorts/[^?&/]+)[?&].*$'),
          (m) => m[1]!,
        );
    final listId = PlaylistId.parsePlaylistId(text);
    final videoId = VideoId.parseVideoId(text);

    return _run(() async {
      if (listId != null) return _importPlaylist(listId, seedVideoId: videoId);
      if (videoId != null) return _addSingle(videoId);
      throw const FormatException('Không phải link video hay playlist YouTube');
    });
  }

  /// Lấy lại danh sách bài của playlist (bài mới thêm / đã xoá trên YouTube).
  Future<int> refresh(String playlistId) => _run(() async {
        final playlist = playlistById(playlistId);
        if (playlist == null || playlist.isSingles) return 0;
        final result = await _importPlaylist(
          playlistId,
          seedVideoId:
              playlist.tracks.isEmpty ? null : playlist.tracks.first.videoId,
        );
        return result.count;
      });

  /// Mix / danh sách YouTube tự sinh (RD...), trừ playlist do YouTube Music
  /// biên tập (RDCLAK...) vốn là playlist bình thường.
  static bool _isMix(String listId) =>
      listId.startsWith('RD') && !listId.startsWith('RDCLAK');

  Future<T> _run<T>(Future<T> Function() task) async {
    if (busy) throw StateError('Đang xử lý link khác');
    busy = true;
    notifyListeners();
    try {
      return await task();
    } finally {
      busy = false;
      notifyListeners();
    }
  }

  Future<YtImportResult> _importPlaylist(
    String listId, {
    String? seedVideoId,
  }) async {
    final now = DateTime.now().millisecondsSinceEpoch;
    String? title;
    var author = '';
    final tracks = <Song>[];
    final seen = <String>{};

    void addItems(Iterable<_PlaylistItem> items) {
      for (final item in items) {
        if (!seen.add(item.videoId)) continue;
        tracks.add(_song(
          videoId: item.videoId,
          title: item.title,
          author: item.author.isEmpty ? author : item.author,
          duration: item.duration,
          now: now,
        ));
      }
    }

    if (_isMix(listId)) {
      // Mix không có trang playlist; đọc danh sách trong khung "Đang phát"
      // của trang xem video. Mix dạng RD<videoId> tự suy ra video gốc.
      final seed = seedVideoId ??
          (listId.length == 13 ? listId.substring(2) : null);
      if (seed == null) {
        throw StateError(
          'Mix này cần link có cả video, dạng watch?v=...&list=RD...',
        );
      }
      final page = await _watchPlaylist(seed, listId);
      title = page.title ?? 'Mix YouTube';
      addItems(page.items);
    } else {
      // Thử thư viện trước. Thư viện có thể báo lỗi (một số playlist đề xuất
      // bị nó tưởng là riêng tư) hoặc ra 0 bài (YouTube đã đổi trang playlist
      // sang dạng "lockupViewModel"), khi đó tự đọc qua API nội bộ.
      try {
        final meta = await _client.playlists.get(listId);
        title = meta.title;
        author = meta.author;
        await for (final v in _client.playlists.getVideos(meta.id)) {
          if (seen.add(v.id.value)) tracks.add(_songFromVideo(v, now));
        }
      } catch (e) {
        if (_isNetworkError(e)) rethrow;
        debugPrint('youtube_explode không đọc được playlist: $e');
      }

      if (tracks.isEmpty) {
        final page = await _browsePlaylist(listId);
        title ??= page.title;
        addItems(page.items);
      }
    }

    if (tracks.isEmpty) {
      throw StateError(
        'Không đọc được bài nào trong danh sách này. Playlist riêng tư thì '
        'phải chuyển sang Công khai / Không công khai.',
      );
    }

    final meta = (title: title ?? 'Playlist YouTube', author: author);
    final id = listId;
    final existing = playlistById(id);
    if (existing != null) {
      existing
        ..title = meta.title
        ..author = meta.author
        ..tracks = tracks
        ..updatedAt = now;
    } else {
      playlists = [
        ...playlists,
        YtPlaylist(
          id: id,
          title: meta.title,
          author: meta.author,
          tracks: tracks,
          updatedAt: now,
        ),
      ];
    }
    await _commit();
    return YtImportResult(
      YtImportKind.playlist,
      meta.title,
      tracks.length,
      playlistId: id,
    );
  }

  Future<YtImportResult> _addSingle(String videoId) async {
    final now = DateTime.now().millisecondsSinceEpoch;
    var singles = playlistById(singlesId);
    if (singles?.tracks.any((s) => s.videoId == videoId) ?? false) {
      final song = singles!.tracks.firstWhere((s) => s.videoId == videoId);
      return YtImportResult(YtImportKind.video, song.title, 0,
          playlistId: singlesId);
    }

    final video = await _client.videos.get(videoId);
    final song = _songFromVideo(video, now);
    if (singles == null) {
      singles = YtPlaylist(
        id: singlesId,
        title: singlesTitle,
        author: '',
        tracks: [song],
        updatedAt: now,
      );
      // Bài lẻ luôn nằm đầu danh sách.
      playlists = [singles, ...playlists];
    } else {
      singles
        ..tracks = [...singles.tracks, song]
        ..updatedAt = now;
    }
    await _commit();
    return YtImportResult(YtImportKind.video, song.title, 1,
        playlistId: singlesId);
  }

  Future<void> removePlaylist(String playlistId) async {
    playlists = [
      for (final p in playlists)
        if (p.id != playlistId) p,
    ];
    await _commit();
  }

  Future<void> removeTrack(String playlistId, int songId) async {
    final playlist = playlistById(playlistId);
    if (playlist == null) return;
    playlist.tracks = [
      for (final s in playlist.tracks)
        if (s.id != songId) s,
    ];
    if (playlist.isSingles && playlist.tracks.isEmpty) {
      await removePlaylist(playlistId);
      return;
    }
    await _commit();
  }

  static Song _songFromVideo(Video v, int now) => _song(
        videoId: v.id.value,
        title: v.title,
        author: v.author,
        duration: v.duration,
        now: now,
        artUrl: v.thumbnails.mediumResUrl,
      );

  static Song _song({
    required String videoId,
    required String title,
    required String author,
    required Duration? duration,
    required int now,
    String? artUrl,
  }) {
    final id = youTubeSongId(videoId);
    return Song(
      id: id,
      title: title,
      // Kênh tự sinh của YouTube Music có đuôi " - Topic".
      artist: author.replaceFirst(RegExp(r' - Topic$'), ''),
      album: 'YouTube',
      // Chỉ dùng để sinh màu nền, không trỏ tới album nào trong máy.
      albumId: id,
      track: 0,
      duration: duration ?? Duration.zero,
      dateAdded: now ~/ 1000,
      uri: '${Song.youTubeScheme}$videoId',
      source: 'youtube',
      artUrl: artUrl ?? 'https://i.ytimg.com/vi/$videoId/mqdefault.jpg',
    );
  }

  // ------------------------------------- Đọc playlist qua API nội bộ

  static const _webClient = {
    'clientName': 'WEB',
    'clientVersion': '2.20251201.01.00',
    // Tiếng Anh để nhận ra "[Private video]" / "[Deleted video]".
    'hl': 'en',
    'gl': 'US',
  };

  /// Đọc toàn bộ bài của playlist bằng endpoint `browse` (giống trình duyệt),
  /// lần theo các trang tiếp (continuation) tới hết.
  Future<_PlaylistPage> _browsePlaylist(String listId) async {
    final items = <_PlaylistItem>[];
    String? title;
    var body = <String, Object?>{
      'context': {'client': _webClient},
      'browseId': 'VL$listId',
    };

    // Tối đa 60 trang (~6000 bài), tránh lặp vô hạn nếu YouTube trả về lạ.
    for (var page = 0; page < 60; page++) {
      final json = await _innertube('browse', body);
      title ??= _text(
            _at(json, ['metadata', 'playlistMetadataRenderer', 'title']),
          ) ??
          _text(_at(json, ['microformat', 'microformatDataRenderer', 'title']));

      final before = items.length;
      String? next;
      _walk(json, (key, value) {
        switch (key) {
          case 'playlistVideoRenderer' || 'playlistPanelVideoRenderer':
            final item = _fromClassic(value);
            if (item != null) items.add(item);
          case 'lockupViewModel':
            final item = _fromLockup(value);
            if (item != null) items.add(item);
          case 'continuationItemRenderer':
            _walk(value, (k, v) {
              if (k == 'continuationCommand' && v['token'] is String) {
                next = v['token'] as String;
              }
            });
        }
      });

      final token = next;
      if (token == null || items.length == before) break;
      body = {
        'context': {'client': _webClient},
        'continuation': token,
      };
    }
    return _PlaylistPage(title, items);
  }

  /// Danh sách của Mix: khung "Đang phát" trên trang xem video (endpoint
  /// `next`), mỗi bài là một playlistPanelVideoRenderer.
  Future<_PlaylistPage> _watchPlaylist(String videoId, String listId) async {
    final json = await _innertube('next', {
      'context': {'client': _webClient},
      'videoId': videoId,
      'playlistId': listId,
    });
    final panel = _at(json, [
      'contents',
      'twoColumnWatchNextResults',
      'playlist',
      'playlist',
    ]);
    final items = <_PlaylistItem>[];
    _walk(panel, (key, value) {
      if (key == 'playlistPanelVideoRenderer') {
        final item = _fromClassic(value);
        if (item != null) items.add(item);
      }
    });
    return _PlaylistPage(_text(_at(panel, ['title'])), items);
  }

  Future<Map<String, dynamic>> _innertube(
    String endpoint,
    Map<String, Object?> body,
  ) async {
    final res = await httpClient.post(
      Uri.parse('https://www.youtube.com/youtubei/v1/$endpoint?prettyPrint=false'),
      headers: const {
        'Content-Type': 'application/json',
        'User-Agent': 'Mozilla/5.0 (Windows NT 10.0; Win64; x64) '
            'AppleWebKit/537.36 (KHTML, like Gecko) '
            'Chrome/131.0.0.0 Safari/537.36',
        'X-YouTube-Client-Name': '1',
        'X-YouTube-Client-Version': '2.20251201.01.00',
        'Origin': 'https://www.youtube.com',
      },
      body: jsonEncode(body),
    );
    if (res.statusCode != 200) {
      throw http.ClientException(
        'YouTube trả về lỗi ${res.statusCode}',
        res.request?.url,
      );
    }
    return jsonDecode(utf8.decode(res.bodyBytes)) as Map<String, dynamic>;
  }

  /// Dạng cũ: playlistVideoRenderer.
  static _PlaylistItem? _fromClassic(Map<String, dynamic> r) {
    final id = r['videoId'];
    if (id is! String) return null;
    if (r['isPlayable'] == false) return null;
    final title = _text(r['title']);
    if (title == null || _isHidden(title)) return null;
    final seconds = int.tryParse('${r['lengthSeconds'] ?? ''}');
    return _PlaylistItem(
      id,
      title,
      _text(r['shortBylineText']) ?? _text(r['longBylineText']) ?? '',
      seconds == null
          ? _parseClock(_text(r['lengthText']))
          : Duration(seconds: seconds),
    );
  }

  /// Dạng mới: lockupViewModel (contentId / metadata.lockupMetadataViewModel).
  static _PlaylistItem? _fromLockup(Map<String, dynamic> r) {
    if (r['contentType'] != 'LOCKUP_CONTENT_TYPE_VIDEO') return null;
    final id = r['contentId'];
    if (id is! String) return null;
    final meta = _at(r, ['metadata', 'lockupMetadataViewModel']);
    final title = _text(_at(meta, ['title']));
    if (title == null || _isHidden(title)) return null;

    // Dòng phụ đầu tiên thường là tên kênh, các dòng sau là lượt xem / ngày.
    final author = _text(_at(meta, [
          'metadata',
          'contentMetadataViewModel',
          'metadataRows',
          0,
          'metadataParts',
          0,
          'text',
        ])) ??
        '';

    // Thời lượng nằm ở nhãn góc ảnh, ví dụ "3:45".
    Duration? duration;
    _walk(r['contentImage'], (k, v) {
      if (duration == null && k == 'thumbnailBadgeViewModel') {
        duration = _parseClock(_text(v['text']));
      }
    });

    return _PlaylistItem(id, title, author, duration);
  }

  static bool _isHidden(String title) =>
      title == '[Private video]' || title == '[Deleted video]';

  /// Duyệt mọi Map lồng nhau, gọi [visit] với (khoá, giá trị Map).
  static void _walk(
    Object? node,
    void Function(String key, Map<String, dynamic> value) visit,
  ) {
    if (node is Map<String, dynamic>) {
      node.forEach((key, value) {
        if (value is Map<String, dynamic>) visit(key, value);
        _walk(value, visit);
      });
    } else if (node is List) {
      for (final e in node) {
        _walk(e, visit);
      }
    }
  }

  static Object? _at(Object? node, List<Object> path) {
    var current = node;
    for (final key in path) {
      if (key is String && current is Map) {
        current = current[key];
      } else if (key is int && current is List && key < current.length) {
        current = current[key];
      } else {
        return null;
      }
    }
    return current;
  }

  /// Chữ trong các dạng YouTube hay dùng: "abc", {simpleText}, {content},
  /// {runs: [{text}]}.
  static String? _text(Object? node) {
    if (node is String) return node.isEmpty ? null : node;
    if (node is! Map) return null;
    final direct = node['simpleText'] ?? node['content'];
    if (direct is String && direct.isNotEmpty) return direct;
    final runs = node['runs'];
    if (runs is List) {
      final text = runs.map((r) => r is Map ? r['text'] ?? '' : '').join();
      if (text.isNotEmpty) return text;
    }
    return null;
  }

  /// "3:45" / "1:02:45" -> Duration.
  static Duration? _parseClock(String? text) {
    if (text == null) return null;
    final match = RegExp(r'^(?:(\d+):)?(\d{1,2}):(\d{2})$').firstMatch(text.trim());
    if (match == null) return null;
    return Duration(
      hours: int.tryParse(match[1] ?? '0') ?? 0,
      minutes: int.parse(match[2]!),
      seconds: int.parse(match[3]!),
    );
  }

  // ------------------------------------------------------- Luồng audio

  /// Các client YouTube thử lần lượt (tình hình 12/2026, theo yt-dlp):
  ///
  /// 1. visionos: luồng audio-only AAC, không cần giải JS hay PO token.
  ///    Phải gửi kèm visitorData + cookie của trang xem video, không thì
  ///    YouTube đòi "xác minh không phải bot".
  /// 2. androidSdkless / ios: dự phòng. MV của hãng đĩa (VEVO, HYBE...) thì
  ///    hai client này hay bị 403 vì đòi PO token.
  ///
  /// Không dùng web / tv: luồng audio-only của web và tv thường không còn
  /// URL (YouTube chỉ cho phát qua SABR); tv_samsung thì phải giải chữ ký
  /// bằng JS mà giải xong vẫn bị 403 (thử 12/2026).
  static final List<({List<YoutubeApiClient> clients, bool watchPage})>
      _clientSets = [
    (clients: [_visionOs], watchPage: true),
    (clients: [YoutubeApiClient.androidSdkless], watchPage: false),
    (clients: [YoutubeApiClient.ios], watchPage: false),
  ];

  static const _visionOsAgent = 'Mozilla/5.0 (Macintosh; Intel Mac OS X '
      '15_7_3) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/26.0 '
      'Safari/605.1.15';

  /// Theo `INNERTUBE_CLIENTS['visionos']` của yt-dlp.
  static const _visionOs = YoutubeApiClient(
    {
      'context': {
        'client': {
          'clientName': 'VISIONOS',
          'clientVersion': '1.02',
          'deviceMake': 'Apple',
          'deviceModel': 'RealityDevice17,1',
          'userAgent': _visionOsAgent,
          'osName': 'visionOS',
          'osVersion': '26.5.23O471',
          'hl': 'en',
          'timeZone': 'UTC',
          'utcOffsetMinutes': 0,
        },
      },
      'contentCheckOk': true,
      'racyCheckOk': true,
    },
    'https://www.youtube.com/youtubei/v1/player?prettyPrint=false',
    headers: {
      'User-Agent': _visionOsAgent,
      'X-YouTube-Client-Name': '101',
      'X-YouTube-Client-Version': '1.02',
    },
  );

  /// Bộ client đã mở được luồng gần nhất: bài sau thử nó trước. Bài trong
  /// cùng playlist thường bị chặn giống nhau, khỏi tốn ~5 giây thử lại
  /// client hỏng cho từng bài.
  int _preferredClientSet = 0;

  /// Lỗi gần nhất khi mở luồng, để báo cho người dùng.
  Object? lastStreamError;

  /// Mở luồng audio của video, chờ tới khi nhận được gói dữ liệu đầu tiên.
  ///
  /// Dữ liệu do chính youtube_explode tải (tự chia nhỏ, đúng kiểu header
  /// của từng client, tự lấy URL mới khi bị 403), app không tự gọi URL.
  Future<_AudioHandle> _openAudio(String videoId) async {
    Object? lastError;
    final order = [
      _preferredClientSet,
      for (var i = 0; i < _clientSets.length; i++)
        if (i != _preferredClientSet) i,
    ];
    final watch = Stopwatch()..start();
    for (final i in order) {
      final set = _clientSets[i];
      StreamIterator<List<int>>? iterator;
      try {
        final manifest = await _client.videos.streamsClient.getManifest(
          videoId,
          ytClients: set.clients,
          requireWatchPage: set.watchPage,
        );
        final info = _pickAudio(manifest);
        if (info == null) throw StateError('Không có luồng audio');

        iterator = StreamIterator(_client.videos.streamsClient.get(info));
        final hasData =
            await iterator.moveNext().timeout(const Duration(seconds: 15));
        if (!hasData) throw StateError('Luồng audio rỗng');
        _preferredClientSet = i;
        debugPrint('Mở luồng $videoId bằng bộ client #$i (itag ${info.tag}) '
            'mất ${watch.elapsedMilliseconds} ms');
        return _AudioHandle(info, iterator, iterator.current);
      } catch (e) {
        await iterator?.cancel();
        if (e is SocketException) rethrow; // mất mạng, thử client khác vô ích
        debugPrint('Bộ client #$i không mở được luồng $videoId: $e');
        lastError = e;
      }
    }
    throw lastError ?? StateError('Không mở được luồng audio');
  }

  /// Ưu tiên AAC (m4a): Android giải mã phần cứng, đỡ pin hơn Opus.
  /// Bỏ các luồng không có URL (YouTube chỉ cho phát qua SABR).
  static AudioStreamInfo? _pickAudio(StreamManifest manifest) {
    final audio =
        manifest.audioOnly.where((s) => s.url.host.isNotEmpty).toList();
    if (audio.isEmpty) return null;
    final aac = audio.where((s) => s.container == StreamContainer.mp4);
    return (aac.isNotEmpty ? aac : audio).withHighestBitrate();
  }

  static String _extensionOf(AudioStreamInfo info) =>
      info.container == StreamContainer.mp4 ? 'm4a' : 'webm';

  // ---------------------------------------------------- Bộ đệm khi phát

  /// Bài đang/đã phát online gần đây: tải vào file tạm, vừa tải vừa phát.
  final Map<String, CachedAudio> _cache = {};
  final Map<String, Future<CachedAudio>> _opening = {};
  Directory? _cacheDirectory;

  /// Giữ tối đa chừng này bài trong bộ đệm (khoảng 60–80 MB).
  static const _maxCached = 20;

  Future<Directory> _cacheDir() async {
    final cached = _cacheDirectory;
    if (cached != null) return cached;
    final base = await getTemporaryDirectory();
    final dir = Directory('${base.path}/yt_play_cache');
    // Mỗi lần mở app bắt đầu bộ đệm mới, khỏi phải nhớ file nào còn dùng.
    if (await dir.exists()) await dir.delete(recursive: true);
    await dir.create(recursive: true);
    return _cacheDirectory = dir;
  }

  /// Bộ đệm của một bài: có sẵn thì dùng lại, chưa có thì bắt đầu tải.
  Future<CachedAudio> openForPlayback(String videoId) {
    final existing = _cache[videoId];
    if (existing != null && existing.error == null) {
      return Future.value(existing);
    }
    return _opening[videoId] ??= _startCache(videoId).whenComplete(
      () => _opening.remove(videoId),
    );
  }

  Future<CachedAudio> _startCache(String videoId) async {
    final dir = await _cacheDir();
    final _AudioHandle handle;
    try {
      handle = await _openAudio(videoId);
    } catch (e) {
      lastStreamError = e;
      rethrow;
    }
    lastStreamError = null;

    _evictCache();
    final file = File('${dir.path}/$videoId');
    final entry = CachedAudio._(
      file,
      handle.info.size.totalBytes,
      handle.info.codec.mimeType,
      _extensionOf(handle.info),
    );
    _cache[videoId] = entry;
    unawaited(entry._fill(handle).catchError((Object e) {
      lastStreamError = e;
    }));
    return entry;
  }

  void _evictCache() {
    while (_cache.length >= _maxCached) {
      final oldest = _cache.keys.first;
      _cache.remove(oldest)?._dispose();
    }
  }

  // ------------------------------------------------------------- Tải về

  Directory? _dir;

  /// videoId -> đường dẫn file audio / ảnh bìa đã tải.
  final Map<String, String> _files = {};
  final Map<String, String> _arts = {};

  /// Hàng chờ tải (giữ thứ tự thêm vào), tải lần lượt từng bài.
  final Map<String, Song> _queue = {};
  bool _working = false;
  bool _cancelCurrent = false;

  /// Bài đang tải và tiến độ 0..1. Tách riêng để thanh tiến độ cập nhật
  /// mà không dựng lại cả danh sách.
  String? downloadingId;
  final ValueNotifier<double> downloadProgress = ValueNotifier(0);

  bool isDownloaded(Song song) => _files.containsKey(song.videoId);
  bool isQueued(Song song) => _queue.containsKey(song.videoId);
  String? audioFileFor(Song song) => _files[song.videoId];
  String? artFileFor(Song song) => _arts[song.videoId];

  int downloadedCount(Iterable<Song> songs) =>
      songs.where((s) => s.isYouTube && isDownloaded(s)).length;
  int queuedCount(Iterable<Song> songs) =>
      songs.where((s) => s.isYouTube && isQueued(s)).length;

  Future<Directory> _downloadDir() async {
    final cached = _dir;
    if (cached != null) return cached;
    Directory? base;
    try {
      // Android/data/<app>/files: không cần xin quyền, cắm cáp vào máy tính
      // vẫn chép ra được.
      base = await getExternalStorageDirectory();
    } catch (_) {}
    base ??= await getApplicationSupportDirectory();
    final dir = Directory('${base.path}/youtube');
    await dir.create(recursive: true);
    return _dir = dir;
  }

  Future<void> _scanDownloads() async {
    try {
      final dir = await _downloadDir();
      await for (final entry in dir.list()) {
        if (entry is! File) continue;
        final name = entry.uri.pathSegments.last;
        final dot = name.lastIndexOf('.');
        if (dot <= 0) continue;
        final id = name.substring(0, dot);
        switch (name.substring(dot + 1)) {
          case 'm4a' || 'webm':
            _files[id] = entry.path;
          case 'jpg':
            _arts[id] = entry.path;
          case 'part':
            // Lần trước tải dở (app bị tắt): bỏ, lần sau tải lại từ đầu.
            await entry.delete();
        }
      }
    } catch (e) {
      debugPrint('Không đọc được thư mục tải về: $e');
    }
  }

  /// Thêm các bài chưa tải vào hàng chờ. Trả về số bài được thêm.
  int download(Iterable<Song> songs) {
    var added = 0;
    for (final s in songs) {
      if (!s.isYouTube || isDownloaded(s) || isQueued(s)) continue;
      _queue[s.videoId] = s;
      added++;
    }
    if (added > 0) {
      notifyListeners();
      unawaited(_work());
    }
    return added;
  }

  /// Bỏ các bài khỏi hàng chờ (bài đang tải dở cũng dừng).
  void cancelDownloads(Iterable<Song> songs) {
    for (final s in songs) {
      _queue.remove(s.videoId);
      if (s.videoId == downloadingId) _cancelCurrent = true;
    }
    notifyListeners();
  }

  /// Xoá bản tải về của các bài (bài vẫn còn trong playlist, nghe online).
  Future<void> deleteDownloads(Iterable<Song> songs) async {
    cancelDownloads(songs);
    for (final s in songs) {
      await _deleteFiles(s.videoId);
    }
    notifyListeners();
  }

  Future<void> _deleteFiles(String videoId) async {
    for (final path in [_files.remove(videoId), _arts.remove(videoId)]) {
      if (path == null) continue;
      try {
        await File(path).delete();
      } catch (_) {}
    }
  }

  /// Bài đã gỡ khỏi mọi playlist thì xoá luôn bản tải cho đỡ tốn bộ nhớ.
  Future<void> _deleteOrphanDownloads() async {
    final alive = {for (final s in allSongs) s.videoId};
    final orphans = [
      for (final id in {..._files.keys, ..._arts.keys, ..._queue.keys})
        if (!alive.contains(id)) id,
    ];
    if (orphans.isEmpty) return;
    for (final id in orphans) {
      _queue.remove(id);
      if (id == downloadingId) _cancelCurrent = true;
      await _deleteFiles(id);
    }
    notifyListeners();
  }

  Future<void> _work() async {
    if (_working) return;
    _working = true;
    var done = 0;
    var networkErrors = 0;
    try {
      while (_queue.isNotEmpty) {
        final song = _queue.values.first;
        downloadingId = song.videoId;
        downloadProgress.value = 0;
        _cancelCurrent = false;
        notifyListeners();

        try {
          await _downloadOne(song);
          done++;
          networkErrors = 0;
        } on _Cancelled {
          // người dùng bấm dừng / gỡ bài
        } catch (e) {
          debugPrint('Tải "${song.title}" lỗi: $e');
          if (_isNetworkError(e)) {
            networkErrors++;
            if (networkErrors >= 3) {
              _queue.clear();
              onNotice('Mất kết nối, đã dừng tải. Có mạng thì bấm tải lại.');
              break;
            }
          } else {
            onNotice('Không tải được "${song.title}": ${youTubeErrorText(e)}');
          }
        }
        _queue.remove(song.videoId);
      }
    } finally {
      _working = false;
      downloadingId = null;
      notifyListeners();
    }
    if (done > 1 && _queue.isEmpty) onNotice('Đã tải xong $done bài');
  }

  static bool _isNetworkError(Object e) =>
      e is SocketException ||
      e is TimeoutException ||
      e is http.ClientException ||
      e is HttpException;

  Future<void> _downloadOne(Song song) async {
    final dir = await _downloadDir();
    final id = song.videoId;

    final cached = _cache[id];
    if (cached != null && cached.complete) {
      // Vừa nghe online xong: chép từ bộ đệm, khỏi tải lại.
      final target = await cached.file.copy('${dir.path}/$id.${cached.extension}');
      _files[id] = target.path;
    } else {
      await _downloadAudio(dir, id);
    }

    // Ảnh bìa (~15 KB) để lúc offline vẫn có ảnh. Lỗi thì thôi.
    final url = song.artUrl;
    if (url != null) {
      try {
        final res = await httpClient.get(Uri.parse(url));
        if (res.statusCode == 200) {
          final art = File('${dir.path}/$id.jpg');
          await art.writeAsBytes(res.bodyBytes);
          _arts[id] = art.path;
        }
      } catch (_) {}
    }
    notifyListeners();
  }

  Future<void> _downloadAudio(Directory dir, String id) async {
    final handle = await _openAudio(id);
    final info = handle.info;
    final total = info.size.totalBytes;
    final ext = _extensionOf(info);
    final part = File('${dir.path}/$id.part');
    final out = await part.open(mode: FileMode.write);

    var received = 0;
    var lastPercent = -1;
    var chunk = handle.first;
    try {
      while (true) {
        if (_cancelCurrent) throw _Cancelled();
        await out.writeFrom(chunk);
        received += chunk.length;
        final percent = total == 0 ? 0 : received * 100 ~/ total;
        if (percent != lastPercent) {
          lastPercent = percent;
          downloadProgress.value = percent / 100;
        }
        final more = await handle.iterator
            .moveNext()
            .timeout(const Duration(seconds: 30));
        if (!more) break;
        chunk = handle.iterator.current;
      }
      await out.close();
      if (received < total) {
        throw const HttpException('Tải thiếu dữ liệu');
      }
    } catch (_) {
      await handle.iterator.cancel();
      await out.close().catchError((_) {});
      if (await part.exists()) await part.delete();
      rethrow;
    }

    final target = await part.rename('${dir.path}/$id.$ext');
    _files[id] = target.path;
  }

  /// Kiểm tra nhanh có mạng không (tra DNS, hệ điều hành có cache).
  static Future<bool> isOnline() async {
    try {
      final result = await InternetAddress.lookup('www.youtube.com')
          .timeout(const Duration(seconds: 3));
      return result.isNotEmpty && result.first.rawAddress.isNotEmpty;
    } catch (_) {
      return false;
    }
  }

  @override
  void dispose() {
    _queue.clear();
    _cancelCurrent = true;
    downloadProgress.dispose();
    _yt?.close();
    httpClient.close();
    super.dispose();
  }
}

class _Cancelled implements Exception {}

class _PlaylistItem {
  const _PlaylistItem(this.videoId, this.title, this.author, this.duration);

  final String videoId;
  final String title;
  final String author;
  final Duration? duration;
}

class _PlaylistPage {
  const _PlaylistPage(this.title, this.items);

  final String? title;
  final List<_PlaylistItem> items;
}

/// Luồng audio đã mở, kèm gói dữ liệu đầu tiên.
class _AudioHandle {
  _AudioHandle(this.info, this.iterator, this.first);

  final AudioStreamInfo info;
  final StreamIterator<List<int>> iterator;
  final List<int> first;
}

/// Một bài đang được tải vào file tạm để phát. Đọc được ngay phần đã tải,
/// phần chưa tới thì chờ.
class CachedAudio {
  CachedAudio._(this.file, this.totalBytes, this.mimeType, this.extension);

  final File file;
  final int totalBytes;
  final String mimeType;
  final String extension;

  int _written = 0;
  bool complete = false;
  Object? error;
  bool _disposed = false;
  final List<Completer<void>> _waiters = [];

  void _wake() {
    for (final w in _waiters) {
      if (!w.isCompleted) w.complete();
    }
    _waiters.clear();
  }

  Future<void> _fill(_AudioHandle handle) async {
    final out = await file.open(mode: FileMode.write);
    try {
      var chunk = handle.first;
      while (true) {
        if (_disposed) break;
        await out.writeFrom(chunk);
        _written += chunk.length;
        _wake();
        final more = await handle.iterator
            .moveNext()
            .timeout(const Duration(seconds: 30));
        if (!more) break;
        chunk = handle.iterator.current;
      }
      complete = !_disposed && _written >= totalBytes;
      if (!_disposed && !complete) {
        throw const HttpException('Luồng audio bị ngắt giữa chừng');
      }
    } catch (e) {
      error = e;
      await handle.iterator.cancel();
      rethrow;
    } finally {
      await out.close();
      _wake();
    }
  }

  /// Đọc byte [from, to) — phần nào chưa tải tới thì chờ.
  Stream<List<int>> read(int from, int to) async* {
    final input = await file.open();
    try {
      var pos = from;
      while (pos < to) {
        while (_written <= pos) {
          final err = error;
          if (err != null) throw err;
          if (complete || _disposed) return;
          final waiter = Completer<void>();
          _waiters.add(waiter);
          await waiter.future.timeout(
            const Duration(seconds: 45),
            onTimeout: () => throw TimeoutException('Mạng quá chậm'),
          );
        }
        final end = to < _written ? to : _written;
        final size = end - pos > 65536 ? 65536 : end - pos;
        await input.setPosition(pos);
        final bytes = await input.read(size);
        if (bytes.isEmpty) return;
        pos += bytes.length;
        yield bytes;
      }
    } finally {
      await input.close();
    }
  }

  void _dispose() {
    _disposed = true;
    _wake();
    file.delete().catchError((_) => file);
  }
}

/// ID ổn định cho bài YouTube, luôn ÂM để không trùng ID bài trong máy
/// (MediaStore và bài từ thư mục đều dương). Cùng một video ở nhiều
/// playlist => cùng một ID (đã thích ở đâu cũng là thích).
int youTubeSongId(String videoId) {
  var hash = 0x811c9dc5; // FNV-1a 32-bit
  for (final unit in videoId.codeUnits) {
    hash ^= unit;
    hash = (hash * 0x01000193) & 0xffffffff;
  }
  return -(hash & 0x3fffffff) - 1;
}

/// Câu báo lỗi dễ hiểu cho các thao tác với YouTube.
String youTubeErrorText(Object error) {
  if (error is FormatException) {
    return 'Link không phải video hay playlist YouTube';
  }
  if (error is SocketException ||
      error is TimeoutException ||
      error is http.ClientException) {
    return 'Không có kết nối mạng';
  }
  if (error is VideoUnavailableException) {
    return 'Video không xem được (đã xoá, riêng tư hoặc bị chặn ở khu vực này)';
  }
  if (error is StateError) return error.message;
  final text = error.toString();
  if (text.contains('not a bot')) {
    return 'YouTube đang chặn, đòi xác minh không phải bot. Thử lại sau hoặc '
        'đổi mạng (Wi-Fi ↔ 4G).';
  }
  if (text.contains('403')) return 'YouTube từ chối luồng (403)';
  // Lỗi lạ: hiện nguyên văn (cắt ngắn) để còn biết đường sửa.
  final firstLine = text.split('\n').first;
  return firstLine.length > 120 ? '${firstLine.substring(0, 120)}…' : firstLine;
}
