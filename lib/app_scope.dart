import 'package:flutter/widgets.dart';

import 'data/media_library.dart';
import 'data/youtube_library.dart';
import 'player/player_controller.dart';

/// Đưa [MediaLibrary], [YouTubeLibrary] và [PlayerController] xuống toàn bộ
/// cây widget.
///
/// Không đăng ký dependency: hai object này sống suốt vòng đời app, widget
/// nào cần cập nhật thì tự lắng nghe bằng `ListenableBuilder`.
class AppScope extends InheritedWidget {
  const AppScope({
    super.key,
    required this.library,
    required this.youtube,
    required this.player,
    required super.child,
  });

  final MediaLibrary library;
  final YouTubeLibrary youtube;
  final PlayerController player;

  static AppScope of(BuildContext context) {
    final scope = context.getInheritedWidgetOfExactType<AppScope>();
    assert(scope != null, 'Không tìm thấy AppScope phía trên context này.');
    return scope!;
  }

  @override
  bool updateShouldNotify(AppScope oldWidget) =>
      library != oldWidget.library ||
      youtube != oldWidget.youtube ||
      player != oldWidget.player;
}
