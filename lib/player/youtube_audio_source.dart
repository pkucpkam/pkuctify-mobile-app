import 'package:just_audio/just_audio.dart';

import '../data/youtube_library.dart';

/// Nguồn phát cho một bài YouTube chưa tải về.
///
/// Chỉ mở luồng khi ExoPlayer thật sự cần đọc dữ liệu (lúc sắp phát bài đó),
/// không mở trước cho cả hàng đợi. Dữ liệu do youtube_explode tải vào một
/// file tạm (xem [YouTubeLibrary.openForPlayback]); ExoPlayer đọc từ file đó
/// qua proxy cục bộ của just_audio, phần chưa tải tới thì chờ. Nhờ vậy vừa
/// tải vừa phát được, tua lại không phải tải lại.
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
    final audio = await youtube.openForPlayback(videoId);
    final total = audio.totalBytes;
    final from = (start ?? 0).clamp(0, total);
    final to = (end ?? total).clamp(from, total);

    return StreamAudioResponse(
      sourceLength: total,
      contentLength: to - from,
      offset: from,
      stream: audio.read(from, to),
      contentType: audio.mimeType,
    );
  }
}
