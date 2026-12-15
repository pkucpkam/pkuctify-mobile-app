import 'dart:math';

import 'package:flutter/material.dart';
import 'package:just_audio/just_audio.dart';

import '../../app_scope.dart';
import '../../theme/app_theme.dart';
import '../../utils/format.dart';
import '../widgets/artwork.dart';
import '../widgets/buttons.dart';
import '../widgets/position_builder.dart';

/// Màn hình đang phát, trượt lên từ thanh phát nhỏ.
class NowPlayingScreen extends StatelessWidget {
  const NowPlayingScreen({super.key});

  static Future<void> open(BuildContext context) {
    return Navigator.of(context, rootNavigator: true).push<void>(
      PageRouteBuilder<void>(
        transitionDuration: const Duration(milliseconds: 280),
        reverseTransitionDuration: const Duration(milliseconds: 220),
        pageBuilder: (_, __, ___) => const NowPlayingScreen(),
        transitionsBuilder: (_, animation, __, child) => SlideTransition(
          position: Tween(begin: const Offset(0, 1), end: Offset.zero).animate(
            CurvedAnimation(parent: animation, curve: Curves.easeOutCubic),
          ),
          child: child,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final player = AppScope.of(context).player;

    return ListenableBuilder(
      listenable: player,
      builder: (context, _) {
        final song = player.current;
        if (song == null) {
          return Scaffold(
            appBar: AppBar(),
            body: const Center(
              child: Text('Chưa có bài nào đang phát', style: AppText.secondary),
            ),
          );
        }

        final color = colorForSeed(song.albumId);

        return Scaffold(
          body: DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                stops: const [0, 0.85],
                colors: [
                  Color.lerp(color, Colors.black, 0.1)!,
                  AppColors.background,
                ],
              ),
            ),
            child: SafeArea(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xl),
                child: Column(
                  children: [
                    const SizedBox(height: AppSpacing.sm),
                    _TopBar(source: player.queueTitle),
                    const SizedBox(height: AppSpacing.xl),
                    Expanded(
                      child: LayoutBuilder(
                        builder: (context, constraints) {
                          final size = min(
                            constraints.maxWidth,
                            constraints.maxHeight,
                          );
                          return Center(
                            child: DecoratedBox(
                              decoration: const BoxDecoration(
                                boxShadow: [
                                  BoxShadow(
                                    color: Color(0x80000000),
                                    blurRadius: 32,
                                    offset: Offset(0, 12),
                                  ),
                                ],
                              ),
                              child: Artwork(
                                albumId: song.albumId,
                                size: size,
                                radius: AppRadius.md,
                                highRes: true,
                              ),
                            ),
                          );
                        },
                      ),
                    ),
                    const SizedBox(height: AppSpacing.xl),
                    Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                song.title,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: AppText.display.copyWith(fontSize: 22),
                              ),
                              const SizedBox(height: AppSpacing.xs),
                              Text(
                                song.artist,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: AppText.body.copyWith(
                                  color: AppColors.textSecondary,
                                  fontSize: 16,
                                ),
                              ),
                            ],
                          ),
                        ),
                        FavoriteButton(song: song, size: 28),
                      ],
                    ),
                    const SizedBox(height: AppSpacing.md),
                    SeekBar(
                      player: player.player,
                      fallbackDuration: song.duration,
                    ),
                    const SizedBox(height: AppSpacing.sm),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        IconButton(
                          tooltip: 'Ngẫu nhiên',
                          onPressed: player.toggleShuffle,
                          icon: Icon(
                            Icons.shuffle,
                            color: player.shuffle
                                ? AppColors.accent
                                : AppColors.textPrimary,
                          ),
                        ),
                        IconButton(
                          tooltip: 'Bài trước',
                          iconSize: 40,
                          onPressed: player.previous,
                          icon: const Icon(Icons.skip_previous_rounded),
                        ),
                        CircleIconButton(
                          size: 68,
                          background: Colors.white,
                          foreground: Colors.black,
                          icon: player.playing ? Icons.pause : Icons.play_arrow,
                          onPressed: player.togglePlay,
                        ),
                        IconButton(
                          tooltip: 'Bài tiếp',
                          iconSize: 40,
                          onPressed: player.next,
                          icon: const Icon(Icons.skip_next_rounded),
                        ),
                        IconButton(
                          tooltip: 'Lặp lại',
                          onPressed: player.cycleLoopMode,
                          icon: Icon(
                            player.loopMode == LoopMode.one
                                ? Icons.repeat_one
                                : Icons.repeat,
                            color: player.loopMode == LoopMode.off
                                ? AppColors.textPrimary
                                : AppColors.accent,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: AppSpacing.xl),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

class _TopBar extends StatelessWidget {
  const _TopBar({required this.source});

  final String source;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        IconButton(
          tooltip: 'Thu nhỏ',
          onPressed: () => Navigator.of(context).pop(),
          icon: const Icon(Icons.keyboard_arrow_down_rounded, size: 32),
        ),
        Expanded(
          child: Column(
            children: [
              Text(
                'ĐANG PHÁT TỪ',
                style: AppText.caption.copyWith(
                  letterSpacing: 1,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                source.isEmpty ? 'Thư viện của bạn' : source,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AppText.label,
              ),
            ],
          ),
        ),
        const SizedBox(width: 48),
      ],
    );
  }
}
