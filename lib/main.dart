import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:just_audio_background/just_audio_background.dart';
import 'package:logging/logging.dart';

import 'app.dart';
import 'data/media_library.dart';
import 'data/youtube_library.dart';
import 'player/player_controller.dart';
import 'ui/widgets/artwork.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // Bản debug: in cảnh báo của youtube_explode (client bị chặn, bị 403,
  // đòi xác minh bot...) để biết vì sao một bài không phát được.
  if (kDebugMode) {
    Logger.root.level = Level.WARNING;
    Logger.root.onRecord.listen((r) {
      final msg = r.message.split('\n').first;
      debugPrint('[${r.loggerName}] '
          '${msg.length > 300 ? msg.substring(0, 300) : msg}');
    });
  }

  await JustAudioBackground.init(
    androidNotificationChannelId: 'com.pkucpkam.pkuctify.playback',
    androidNotificationChannelName: 'Phát nhạc',
    androidNotificationOngoing: true,
    // Tạm dừng => thoát foreground service, nhả wakelock => không hao pin.
    androidStopForegroundOnPause: true,
  );

  SystemChrome.setSystemUIOverlayStyle(const SystemUiOverlayStyle(
    statusBarColor: Colors.transparent,
    statusBarIconBrightness: Brightness.light,
    systemNavigationBarColor: Colors.black,
    systemNavigationBarIconBrightness: Brightness.light,
  ));

  final library = MediaLibrary();
  // Chỉ đọc một file JSON nhỏ trong máy, không đụng tới mạng.
  final youtube = YouTubeLibrary();
  await youtube.load();
  library
    ..extraSongs = (() => youtube.allSongs)
    ..extraSongById = youtube.songById;
  // Bài YouTube đã tải: dùng ảnh bìa đã lưu để offline vẫn có ảnh.
  Artwork.localArtFor = (song) => song.isYouTube ? youtube.artFileFor(song) : null;

  final player = PlayerController(library, youtube);
  runApp(PkuctifyApp(library: library, youtube: youtube, player: player));
}
