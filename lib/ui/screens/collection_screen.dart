import 'package:flutter/material.dart';

import '../../app_scope.dart';
import '../../data/media_library.dart';
import '../../data/models.dart';
import '../../theme/app_theme.dart';
import '../../utils/format.dart';
import '../widgets/artwork.dart';
import '../widgets/buttons.dart';
import '../widgets/tiles.dart';

enum CollectionKind { album, artist, liked, allSongs }

/// Trang chi tiết dùng chung cho album, nghệ sĩ, bài đã thích, tất cả bài.
class CollectionScreen extends StatelessWidget {
  const CollectionScreen({
    super.key,
    required this.queueId,
    required this.title,
    required this.subtitle,
    required this.kind,
    required this.songsOf,
    this.albumId = 0,
    this.seed = 0,
  });

  final String queueId;
  final String title;
  final String subtitle;
  final CollectionKind kind;

  /// Lấy danh sách bài từ thư viện mỗi lần dựng lại, để luôn mới nhất
  /// (ví dụ vừa bỏ thích một bài).
  final List<Song> Function(MediaLibrary library) songsOf;
  final int albumId;
  final int seed;

  @override
  Widget build(BuildContext context) {
    final scope = AppScope.of(context);
    final library = scope.library;
    final player = scope.player;
    final padding = MediaQuery.paddingOf(context);
    final color = kind == CollectionKind.liked
        ? AppColors.likedStart
        : colorForSeed(seed);

    return Scaffold(
      body: ListenableBuilder(
        listenable: Listenable.merge([library, player]),
        builder: (context, _) {
          final songs = songsOf(library);
          final currentId = player.current?.id;
          final isActive = player.queueId == queueId && player.current != null;

          void playAll({bool shuffle = false}) => player.playSongs(
                songs,
                queueId: queueId,
                title: title,
                shuffle: shuffle,
              );

          return CustomScrollView(
            slivers: [
              SliverAppBar(
                pinned: true,
                expandedHeight: 330,
                backgroundColor:
                    Color.lerp(color, AppColors.background, 0.55),
                flexibleSpace: FlexibleSpaceBar(
                  titlePadding: const EdgeInsetsDirectional.only(
                    start: 56,
                    end: AppSpacing.lg,
                    bottom: AppSpacing.lg,
                  ),
                  expandedTitleScale: 1.6,
                  title: Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                      color: AppColors.textPrimary,
                    ),
                  ),
                  background: DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [color, AppColors.background],
                      ),
                    ),
                    child: Padding(
                      padding: EdgeInsets.only(
                        top: padding.top + kToolbarHeight,
                        bottom: 56,
                      ),
                      child: Center(
                        child: _HeaderArt(kind: kind, albumId: albumId),
                      ),
                    ),
                  ),
                ),
              ),
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(
                    AppSpacing.lg,
                    AppSpacing.sm,
                    AppSpacing.sm,
                    AppSpacing.sm,
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(subtitle, style: AppText.secondary),
                            const SizedBox(height: AppSpacing.xs),
                            Text(
                              '${songs.length} bài hát • '
                              '${formatTotal(totalDuration(songs))}',
                              style: AppText.caption,
                            ),
                          ],
                        ),
                      ),
                      IconButton(
                        tooltip: 'Phát ngẫu nhiên',
                        onPressed:
                            songs.isEmpty ? null : () => playAll(shuffle: true),
                        icon: Icon(
                          Icons.shuffle,
                          color: isActive && player.shuffle
                              ? AppColors.accent
                              : AppColors.textSecondary,
                        ),
                      ),
                      const SizedBox(width: AppSpacing.sm),
                      CircleIconButton(
                        size: 52,
                        icon: isActive && player.playing
                            ? Icons.pause
                            : Icons.play_arrow,
                        onPressed: songs.isEmpty
                            ? null
                            : () {
                                if (isActive) {
                                  player.togglePlay();
                                } else {
                                  playAll();
                                }
                              },
                      ),
                      const SizedBox(width: AppSpacing.sm),
                    ],
                  ),
                ),
              ),
              if (songs.isEmpty)
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.all(32),
                    child: Text(
                      kind == CollectionKind.liked
                          ? 'Bấm ♥ ở bài đang phát để lưu bài vào đây.'
                          : 'Không có bài hát nào.',
                      textAlign: TextAlign.center,
                      style: AppText.secondary,
                    ),
                  ),
                )
              else
                SliverList.builder(
                  itemCount: songs.length,
                  itemBuilder: (context, i) {
                    final song = songs[i];
                    return SongTile(
                      song: song,
                      isCurrent: song.id == currentId,
                      leadingNumber: kind == CollectionKind.album
                          ? (song.track > 0 ? song.track : i + 1)
                          : null,
                      onTap: () => player.playSongs(
                        songs,
                        index: i,
                        queueId: queueId,
                        title: title,
                      ),
                    );
                  },
                ),
              SliverToBoxAdapter(
                child: SizedBox(height: padding.bottom + AppSpacing.xl),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _HeaderArt extends StatelessWidget {
  const _HeaderArt({required this.kind, required this.albumId});

  final CollectionKind kind;
  final int albumId;

  static const double _size = 200;

  @override
  Widget build(BuildContext context) {
    final Widget art = switch (kind) {
      CollectionKind.album =>
        Artwork(albumId: albumId, size: _size, highRes: true),
      CollectionKind.artist =>
        Artwork(albumId: albumId, size: _size, highRes: true, circle: true),
      CollectionKind.liked => const LikedArtwork(size: _size),
      CollectionKind.allSongs =>
        const IconArtwork(size: _size, icon: Icons.library_music),
    };

    return DecoratedBox(
      decoration: BoxDecoration(
        shape: kind == CollectionKind.artist
            ? BoxShape.circle
            : BoxShape.rectangle,
        boxShadow: const [
          BoxShadow(
            color: Color(0x80000000),
            blurRadius: 24,
            offset: Offset(0, 8),
          ),
        ],
      ),
      child: art,
    );
  }
}
