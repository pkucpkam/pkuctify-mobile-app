import 'package:http/http.dart' as http;
import 'package:just_audio/just_audio.dart';

import '../data/youtube_library.dart';

/// Nguồn phát cho một bài YouTube.
///
/// Chỉ lấy URL luồng audio khi ExoPlayer thật sự cần đọc dữ liệu (lúc sắp
/// phát bài đó), không lấy trước cho cả hàng đợi. Nhờ vậy:
/// - playlist 300 bài vẫn mở ngay, không gọi YouTube 300 lần;
/// - URL không kịp hết hạn dù hàng đợi để từ hôm qua.
///
/// Dữ liệu đi qua proxy cục bộ của just_audio, tải theo từng khoảng byte
/// (Range) nên tua tới / lui vẫn được.
// ignore: experimental_member_use
class YouTubeAudioSource extends StreamAudioSource {
  YouTubeAudioSource({
    required this.videoId,
    required this.youtube,
    super.tag,
  });

  final String videoId;
  final YouTubeLibrary youtube;

  @override
  Future<StreamAudioResponse> request([int? start, int? end]) async {
    try {
      return await _open(start, end, fresh: false);
    } on _Forbidden {
      // URL cũ bị từ chối (hết hạn, hoặc YouTube chặn tải lặp lại):
      // lấy URL mới rồi thử lại đúng một lần.
      return _open(start, end, fresh: true);
    }
  }

  Future<StreamAudioResponse> _open(
    int? start,
    int? end, {
    required bool fresh,
  }) async {
    final info = await youtube.audioStream(videoId, fresh: fresh);
    final total = info.size.totalBytes;
    final from = start ?? 0;
    final to = (end ?? total).clamp(from, total);

    final request = http.Request('GET', info.url)
      ..headers['Range'] = 'bytes=$from-${to - 1}';
    final response = await youtube.httpClient.send(request);

    if (response.statusCode == 403 || response.statusCode == 410) {
      await response.stream.drain<void>();
      throw _Forbidden();
    }
    if (response.statusCode >= 400) {
      await response.stream.drain<void>();
      throw http.ClientException(
        'YouTube trả về lỗi ${response.statusCode}',
        info.url,
      );
    }

    return StreamAudioResponse(
      sourceLength: total,
      contentLength: to - from,
      offset: from,
      stream: response.stream,
      contentType: info.codec.mimeType,
    );
  }
}

class _Forbidden implements Exception {}
