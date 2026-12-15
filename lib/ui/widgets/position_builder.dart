import 'dart:async';

import 'package:flutter/material.dart';
import 'package:just_audio/just_audio.dart';

import '../../theme/app_theme.dart';
import '../../utils/format.dart';

/// Vẽ lại theo vị trí phát, nhưng CHỈ khi:
///   - đang phát, và
///   - app đang hiện trên màn hình.
/// Tắt màn hình / tạm dừng => timer bị huỷ, không tốn CPU.
/// Tần suất cập nhật do [interval] quyết định (mặc định 2 lần/giây),
/// thay vì theo từng khung hình.
class PositionBuilder extends StatefulWidget {
  const PositionBuilder({
    super.key,
    required this.player,
    required this.builder,
    this.interval = const Duration(milliseconds: 500),
    this.fallbackDuration = Duration.zero,
  });

  final AudioPlayer player;
  final Widget Function(
    BuildContext context,
    Duration position,
    Duration duration,
  ) builder;
  final Duration interval;
  final Duration fallbackDuration;

  @override
  State<PositionBuilder> createState() => _PositionBuilderState();
}

class _PositionBuilderState extends State<PositionBuilder>
    with WidgetsBindingObserver {
  Timer? _timer;
  StreamSubscription<bool>? _playingSub;
  StreamSubscription<int?>? _indexSub;
  bool _foreground = true;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    final lifecycle = WidgetsBinding.instance.lifecycleState;
    _foreground = lifecycle == null || lifecycle == AppLifecycleState.resumed;
    _playingSub = widget.player.playingStream.listen((_) => _sync());
    _indexSub = widget.player.currentIndexStream.listen((_) {
      if (mounted) setState(() {});
    });
    _sync();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _foreground = state == AppLifecycleState.resumed;
    _sync();
    if (_foreground && mounted) setState(() {});
  }

  void _sync() {
    final shouldTick = _foreground && widget.player.playing;
    if (shouldTick && _timer == null) {
      _timer = Timer.periodic(widget.interval, (_) {
        if (mounted) setState(() {});
      });
    } else if (!shouldTick && _timer != null) {
      _timer!.cancel();
      _timer = null;
      if (mounted) setState(() {});
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _timer?.cancel();
    _playingSub?.cancel();
    _indexSub?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final duration = widget.player.duration ?? widget.fallbackDuration;
    return widget.builder(context, widget.player.position, duration);
  }
}

/// Thanh tua + nhãn thời gian ở màn đang phát.
class SeekBar extends StatefulWidget {
  const SeekBar({
    super.key,
    required this.player,
    required this.fallbackDuration,
  });

  final AudioPlayer player;
  final Duration fallbackDuration;

  @override
  State<SeekBar> createState() => _SeekBarState();
}

class _SeekBarState extends State<SeekBar> {
  double? _dragMs;

  @override
  Widget build(BuildContext context) {
    return PositionBuilder(
      player: widget.player,
      fallbackDuration: widget.fallbackDuration,
      builder: (context, position, duration) {
        final maxMs = duration.inMilliseconds <= 0
            ? 1.0
            : duration.inMilliseconds.toDouble();
        final valueMs =
            (_dragMs ?? position.inMilliseconds.toDouble()).clamp(0.0, maxMs);

        return Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            RepaintBoundary(
              child: Slider(
                value: valueMs,
                max: maxMs,
                onChanged: (v) => setState(() => _dragMs = v),
                onChangeEnd: (v) async {
                  await widget.player.seek(Duration(milliseconds: v.round()));
                  if (mounted) setState(() => _dragMs = null);
                },
              ),
            ),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  formatDuration(Duration(milliseconds: valueMs.round())),
                  style: AppText.caption,
                ),
                Text(formatDuration(duration), style: AppText.caption),
              ],
            ),
          ],
        );
      },
    );
  }
}
