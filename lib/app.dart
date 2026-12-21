import 'package:flutter/material.dart';

import 'app_scope.dart';
import 'data/media_library.dart';
import 'data/youtube_library.dart';
import 'player/player_controller.dart';
import 'theme/app_theme.dart';
import 'ui/shell.dart';

class PkuctifyApp extends StatefulWidget {
  const PkuctifyApp({
    super.key,
    required this.library,
    required this.youtube,
    required this.player,
  });

  final MediaLibrary library;
  final YouTubeLibrary youtube;
  final PlayerController player;

  @override
  State<PkuctifyApp> createState() => _PkuctifyAppState();
}

class _PkuctifyAppState extends State<PkuctifyApp> with WidgetsBindingObserver {
  final _messenger = GlobalKey<ScaffoldMessengerState>();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    void notice(String message) => _messenger.currentState
      ?..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
    widget.player.onNotice = notice;
    widget.youtube.onNotice = notice;
    widget.library.load();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    switch (state) {
      case AppLifecycleState.resumed:
        // Người dùng có thể vừa bật quyền trong Cài đặt rồi quay lại.
        // Chỉ kiểm tra lại, không bật hộp thoại xin quyền (tránh vòng lặp).
        final status = widget.library.status;
        if (status == LibraryStatus.denied ||
            status == LibraryStatus.permanentlyDenied) {
          widget.library.load(request: false);
        }
      case AppLifecycleState.paused:
      case AppLifecycleState.detached:
        widget.player.saveState();
      default:
        break;
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    widget.player.dispose();
    widget.youtube.dispose();
    widget.library.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AppScope(
      library: widget.library,
      youtube: widget.youtube,
      player: widget.player,
      child: MaterialApp(
        title: 'Pkuctify',
        scaffoldMessengerKey: _messenger,
        debugShowCheckedModeBanner: false,
        theme: AppTheme.dark,
        home: const Shell(),
      ),
    );
  }
}
