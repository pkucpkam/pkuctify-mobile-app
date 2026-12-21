import 'dart:async';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:just_audio/just_audio.dart';
import 'package:just_audio_background/just_audio_background.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../data/media_library.dart';
import '../data/models.dart';
import '../data/youtube_library.dart';
import 'youtube_audio_source.dart';

/// Bọc [AudioPlayer]: hàng đợi, phát/tạm dừng, ngẫu nhiên, lặp lại,
/// và lưu lại bài đang nghe dở.
///
/// Chỉ notifyListeners khi đổi bài / đổi trạng thái phát, KHÔNG notify theo
/// vị trí phát. Thanh tiến trình tự cập nhật riêng (xem PositionBuilder).
class PlayerController extends ChangeNotifier {
  PlayerController(this._library, this._youtube) {
    _init();
  }

  final MediaLibrary _library;
  final YouTubeLibrary _youtube;

  /// Thông báo ngắn cho người dùng (mất mạng, bài lỗi...). Gán trong app.dart.
  void Function(String message) onNotice = (_) {};

  /// Chống nhảy bài liên tục khi mất mạng giữa chừng.
  int _skipStreak = 0;
  final AudioPlayer player = AudioPlayer();
  final List<StreamSubscription<Object?>> _subs = [];

  /// Giới hạn hàng đợi: hàng đợi quá lớn làm nặng media session của Android.
  static const _maxQueue = 300;

  static const _kQueue = 'queue_ids';
  static const _kIndex = 'queue_index';
  static const _kPosition = 'queue_position_ms';
  static const _kQueueId = 'queue_id';
  static const _kTitle = 'queue_title';
  static const _kShuffle = 'queue_shuffle';
  static const _kLoop = 'queue_loop';

  List<Song> _queue = const [];
  String _queueId = '';
  String _queueTitle = '';
  int? _index;
  bool _playing = false;
  bool _shuffle = false;
  LoopMode _loopMode = LoopMode.off;
  bool _restored = false;

  Song? get current {
    final i = _index;
    if (i == null || i < 0 || i >= _queue.length) return null;
    return _queue[i];
  }

  bool get playing => _playing;
  bool get shuffle => _shuffle;
  LoopMode get loopMode => _loopMode;

  /// Định danh nguồn phát ('album:12', 'liked', 'all', ...).
  String get queueId => _queueId;
  String get queueTitle => _queueTitle;

  void _init() {
    _subs
      ..add(player.currentIndexStream.listen((i) {
        if (i != null && i != _index) {
          _index = i;
          notifyListeners();
        }
      }))
      ..add(player.playingStream.listen((p) {
        if (p == _playing) return;
        _playing = p;
        notifyListeners();
        if (!p) saveState();
      }))
      ..add(player.shuffleModeEnabledStream.listen((s) {
        if (s == _shuffle) return;
        _shuffle = s;
        notifyListeners();
      }))
      ..add(player.loopModeStream.listen((m) {
        if (m == _loopMode) return;
        _loopMode = m;
        notifyListeners();
      }))
      ..add(player.processingStateStream.listen((state) {
        // Hết hàng đợi: dừng hẳn và quay về đầu, giống các app nghe nhạc khác.
        if (state == ProcessingState.completed) {
          player.pause();
          player.seek(Duration.zero, index: 0);
        }
      }))
      ..add(player.playbackEventStream.listen(
        (event) {
          if (event.processingState == ProcessingState.ready) _skipStreak = 0;
        },
        onError: (Object e, StackTrace st) {
          debugPrint('Lỗi phát nhạc: $e');
          _onTrackError();
        },
      ));

    _library.addListener(_onLibraryChanged);
  }

  void _onLibraryChanged() {
    if (!_restored && _library.status == LibraryStatus.ready) {
      _restored = true;
      restore();
    }
  }

  /// Bài YouTube không phát được (video bị xoá / chặn vùng / mất mạng):
  /// báo rồi chuyển bài kế, nhưng dừng hẳn nếu lỗi liền mấy bài (thường là
  /// do mất mạng, nhảy tiếp chỉ tốn pin).
  Future<void> _onTrackError() async {
    final song = current;
    if (song == null || !_needsNetwork(song)) return;
    _skipStreak++;
    // Lý do thật (403, YouTube đòi xác minh...) để biết đường sửa.
    final cause = _youtube.lastStreamError;
    final reason = cause == null ? '' : ': ${youTubeErrorText(cause)}';
    if (_skipStreak >= 3 || !player.hasNext) {
      _skipStreak = 0;
      await player.pause();
      onNotice('Không phát được nhạc YouTube$reason');
      return;
    }
    onNotice('Bỏ qua "${song.title}"$reason');
    await player.seekToNext();
    unawaited(player.play());
  }

  AudioSource _sourceFor(Song song) {
    if (!song.isYouTube) return _localSource(song);

    final art = _youtube.artFileFor(song);
    final tag = MediaItem(
      id: '${song.id}',
      title: song.title,
      artist: song.artist,
      album: song.album,
      duration: song.duration == Duration.zero ? null : song.duration,
      artUri: art != null
          ? Uri.file(art)
          : (song.artUrl == null ? null : Uri.parse(song.artUrl!)),
    );

    // Đã tải về: phát file trong máy, không cần mạng.
    final file = _youtube.audioFileFor(song);
    if (file != null) return AudioSource.file(file, tag: tag);

    return YouTubeAudioSource(videoId: song.videoId, youtube: _youtube, tag: tag);
  }

  /// Bài cần mạng mới phát được: bài YouTube chưa tải về.
  bool _needsNetwork(Song s) => s.isYouTube && !_youtube.isDownloaded(s);

  AudioSource _localSource(Song song) => AudioSource.uri(
        Uri.parse(song.uri),
        tag: MediaItem(
          id: '${song.id}',
          title: song.title,
          artist: song.artist,
          album: song.album,
          duration: song.duration,
          // Bài từ thư mục tự thêm không có ảnh bìa trong MediaStore.
          artUri: song.albumId <= 0 ? null : Uri.parse(
            'content://media/external/audio/albumart/${song.albumId}',
          ),
        ),
      );

  /// Phát danh sách [songs], bắt đầu từ [index].
  Future<void> playSongs(
    List<Song> songs, {
    int index = 0,
    required String queueId,
    required String title,
    bool shuffle = false,
  }) async {
    if (songs.isEmpty) return;

    // Hàng đợi có bài YouTube chưa tải mà đang offline: bỏ các bài đó đi,
    // chỉ phát bài có sẵn trong máy. Không còn bài nào thì báo và thôi.
    if (songs.any(_needsNetwork) && !await YouTubeLibrary.isOnline()) {
      final picked = songs[index.clamp(0, songs.length - 1)];
      final local = [for (final s in songs) if (!_needsNetwork(s)) s];
      if (local.isEmpty) {
        onNotice('Đang offline: tải bài về trước để nghe không cần mạng');
        return;
      }
      onNotice(
        'Đang offline: bỏ qua ${songs.length - local.length} bài chưa tải về',
      );
      final keep = local.indexOf(picked);
      songs = local;
      index = keep < 0 ? 0 : keep;
    }
    _skipStreak = 0;

    var start = index.clamp(0, songs.length - 1);
    if (shuffle) start = Random().nextInt(songs.length);

    var queue = songs;
    if (songs.length > _maxQueue) {
      queue = [
        for (var k = 0; k < _maxQueue; k++) songs[(start + k) % songs.length],
      ];
      start = 0;
    }

    _queue = List.unmodifiable(queue);
    _queueId = queueId;
    _queueTitle = title;
    _index = start;
    notifyListeners();

    try {
      await player.setShuffleModeEnabled(shuffle);
      await player.setAudioSources(
        [for (final s in _queue) _sourceFor(s)],
        initialIndex: start,
        initialPosition: Duration.zero,
      );
      unawaited(player.play());
    } catch (e) {
      debugPrint('Không phát được: $e');
    }
  }

  Future<void> togglePlay() async {
    if (player.playing) {
      await player.pause();
      return;
    }
    if (current == null) {
      await playSongs(_library.songs, queueId: 'all', title: 'Tất cả bài hát');
      return;
    }
    unawaited(player.play());
  }

  Future<void> next() async {
    if (player.hasNext) await player.seekToNext();
  }

  Future<void> previous() async {
    if (player.position > const Duration(seconds: 3) || !player.hasPrevious) {
      await player.seek(Duration.zero);
    } else {
      await player.seekToPrevious();
    }
  }

  Future<void> toggleShuffle() async {
    final enable = !_shuffle;
    if (enable) await player.shuffle();
    await player.setShuffleModeEnabled(enable);
  }

  Future<void> cycleLoopMode() async {
    final nextMode = switch (_loopMode) {
      LoopMode.off => LoopMode.all,
      LoopMode.all => LoopMode.one,
      LoopMode.one => LoopMode.off,
    };
    await player.setLoopMode(nextMode);
  }

  // -------------------------------------------------- Lưu / khôi phục trạng thái

  /// Chỉ lưu khi tạm dừng hoặc khi app vào nền, không lưu định kỳ.
  Future<void> saveState() async {
    if (_queue.isEmpty) return;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList(_kQueue, [for (final s in _queue) '${s.id}']);
    await prefs.setInt(_kIndex, _index ?? 0);
    await prefs.setInt(_kPosition, player.position.inMilliseconds);
    await prefs.setString(_kQueueId, _queueId);
    await prefs.setString(_kTitle, _queueTitle);
    await prefs.setBool(_kShuffle, _shuffle);
    await prefs.setInt(_kLoop, _loopMode.index);
  }

  Future<void> restore() async {
    final prefs = await SharedPreferences.getInstance();
    final ids = prefs.getStringList(_kQueue);
    if (ids == null || ids.isEmpty) return;

    final savedIndex = prefs.getInt(_kIndex) ?? 0;
    final savedSongId =
        savedIndex < ids.length ? int.tryParse(ids[savedIndex]) : null;

    final queue = <Song>[];
    for (final id in ids) {
      final song = _library.songById(int.tryParse(id) ?? -1);
      if (song != null) queue.add(song);
    }
    if (queue.isEmpty) return;

    var index = queue.indexWhere((s) => s.id == savedSongId);
    var position = Duration(milliseconds: prefs.getInt(_kPosition) ?? 0);
    if (index < 0) {
      index = 0;
      position = Duration.zero;
    }

    _queue = List.unmodifiable(queue);
    _queueId = prefs.getString(_kQueueId) ?? '';
    _queueTitle = prefs.getString(_kTitle) ?? '';
    _index = index;
    notifyListeners();

    try {
      final loopIndex = (prefs.getInt(_kLoop) ?? 0)
          .clamp(0, LoopMode.values.length - 1);
      await player.setLoopMode(LoopMode.values[loopIndex]);
      await player.setShuffleModeEnabled(prefs.getBool(_kShuffle) ?? false);
      // preload: false => chưa giải mã gì cho tới khi người dùng bấm phát.
      await player.setAudioSources(
        [for (final s in _queue) _sourceFor(s)],
        initialIndex: index,
        initialPosition: position,
        preload: false,
      );
    } catch (e) {
      debugPrint('Không khôi phục được hàng đợi: $e');
    }
  }

  @override
  void dispose() {
    _library.removeListener(_onLibraryChanged);
    for (final sub in _subs) {
      sub.cancel();
    }
    player.dispose();
    super.dispose();
  }
}
