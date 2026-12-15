import 'package:flutter/widgets.dart';

import 'data/media_library.dart';
import 'player/player_controller.dart';

/// Đưa [MediaLibrary] và [PlayerController] xuống toàn bộ cây widget.
///
/// Không đăng ký dependency: hai object này sống suốt vòng đời app, widget
/// nào cần cập nhật thì tự lắng nghe bằng `ListenableBuilder`.
class AppScope extends InheritedWidget {
  const AppScope({
    super.key,
    required this.library,
    required this.player,
    required super.child,
  });

  final MediaLibrary library;
  final PlayerController player;

  static AppScope of(BuildContext context) {
    final scope = context.getInheritedWidgetOfExactType<AppScope>();
    assert(scope != null, 'Không tìm thấy AppScope phía trên context này.');
    return scope!;
  }

  @override
  bool updateShouldNotify(AppScope oldWidget) =>
      library != oldWidget.library || player != oldWidget.player;
}
