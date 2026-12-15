import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:just_audio_background/just_audio_background.dart';

import 'app.dart';
import 'data/media_library.dart';
import 'player/player_controller.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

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
  final player = PlayerController(library);
  runApp(PkuctifyApp(library: library, player: player));
}
