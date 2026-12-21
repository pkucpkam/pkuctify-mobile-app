import 'package:flutter_test/flutter_test.dart';
import 'package:pkuctify/data/models.dart';
import 'package:pkuctify/data/youtube_library.dart';

void main() {
  group('youTubeSongId', () {
    test('ổn định và luôn âm (không trùng ID bài trong máy)', () {
      const ids = ['dQw4w9WgXcQ', 'Dpp1sIL1m5Q', 'a', '___________'];
      for (final v in ids) {
        final id = youTubeSongId(v);
        expect(id, lessThan(0));
        expect(youTubeSongId(v), id);
      }
      expect(youTubeSongId('dQw4w9WgXcQ'), isNot(youTubeSongId('Dpp1sIL1m5Q')));
    });
  });

  test('Song YouTube lưu / đọc lại giữ nguyên ảnh và video ID', () {
    final song = Song(
      id: youTubeSongId('dQw4w9WgXcQ'),
      title: 'Never Gonna Give You Up',
      artist: 'Rick Astley',
      album: 'YouTube',
      albumId: 0,
      track: 0,
      duration: const Duration(minutes: 3, seconds: 33),
      dateAdded: 0,
      uri: '${Song.youTubeScheme}dQw4w9WgXcQ',
      source: 'youtube',
      artUrl: 'https://i.ytimg.com/vi/dQw4w9WgXcQ/mqdefault.jpg',
    );
    final back = Song.fromMap(song.toMap());
    expect(back.isYouTube, isTrue);
    expect(back.videoId, 'dQw4w9WgXcQ');
    expect(back.artUrl, song.artUrl);
  });
}
