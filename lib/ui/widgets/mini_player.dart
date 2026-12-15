import 'package:flutter/material.dart';

import '../../app_scope.dart';
import '../../theme/app_theme.dart';
import '../../utils/format.dart';
import '../screens/now_playing_screen.dart';
import 'artwork.dart';
import 'buttons.dart';
import 'position_builder.dart';

/// Thanh phát nhỏ nằm trên thanh điều hướng.
class MiniPlayer extends StatelessWidget {
  const MiniPlayer({super.key});

  @override
  Widget build(BuildContext context) {
    final player = AppScope.of(context).player;

    return ListenableBuilder(
      listenable: player,
      builder: (context, _) {
        final song = player.current;
        if (song == null) return const SizedBox.shrink();

        final background =
            Color.lerp(colorForSeed(song.albumId), Colors.black, 0.35)!;

        return Padding(
          padding: const EdgeInsets.symmetric(horizontal: AppSpacing.sm),
          child: Material(
            color: background,
            borderRadius: BorderRadius.circular(AppRadius.md),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: () => NowPlayingScreen.open(context),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(8, 8, 4, 6),
                    child: Row(
                      children: [
                        Artwork(albumId: song.albumId, size: 40),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                song.title,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: AppText.label,
                              ),
                              const SizedBox(height: 2),
                              Text(
                                song.artist,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: AppText.secondary.copyWith(fontSize: 12),
                              ),
                            ],
                          ),
                        ),
                        FavoriteButton(song: song, size: 22),
                        IconButton(
                          tooltip: player.playing ? 'Tạm dừng' : 'Phát',
                          onPressed: player.togglePlay,
                          icon: Icon(
                            player.playing ? Icons.pause : Icons.play_arrow,
                            size: 28,
                          ),
                        ),
                      ],
                    ),
                  ),
                  // Mini player chỉ cần cập nhật 1 lần/giây.
                  PositionBuilder(
                    player: player.player,
                    interval: const Duration(seconds: 1),
                    fallbackDuration: song.duration,
                    builder: (context, position, duration) {
                      final fraction = duration.inMilliseconds <= 0
                          ? 0.0
                          : (position.inMilliseconds / duration.inMilliseconds)
                              .clamp(0.0, 1.0);
                      return Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: AppSpacing.sm,
                        ),
                        child: LinearProgressIndicator(
                          value: fraction,
                          minHeight: 2,
                          color: Colors.white,
                          backgroundColor: Colors.white24,
                        ),
                      );
                    },
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}
