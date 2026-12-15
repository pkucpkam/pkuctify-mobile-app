import 'package:flutter/material.dart';

import '../../app_scope.dart';
import '../../theme/app_theme.dart';
import '../navigation.dart';
import '../widgets/artwork.dart';
import '../widgets/buttons.dart';
import '../widgets/shelves.dart';
import '../widgets/tiles.dart';

class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key});

  static String _greeting() {
    final hour = DateTime.now().hour;
    if (hour >= 5 && hour < 11) return 'Chào buổi sáng';
    if (hour >= 11 && hour < 13) return 'Chào buổi trưa';
    if (hour >= 13 && hour < 18) return 'Chào buổi chiều';
    return 'Chào buổi tối';
  }

  @override
  Widget build(BuildContext context) {
    final scope = AppScope.of(context);
    final library = scope.library;
    final player = scope.player;
    final padding = MediaQuery.paddingOf(context);

    return ListenableBuilder(
      listenable: library,
      builder: (context, _) {
        final header = SliverToBoxAdapter(
          child: Padding(
            padding: EdgeInsets.fromLTRB(
              AppSpacing.lg,
              padding.top + AppSpacing.lg,
              AppSpacing.sm,
              AppSpacing.md,
            ),
            child: Row(
              children: [
                Expanded(child: Text(_greeting(), style: AppText.display)),
                IconButton(
                  tooltip: 'Quét lại thư viện',
                  onPressed: () => library.load(),
                  icon: const Icon(Icons.refresh),
                ),
              ],
            ),
          ),
        );

        if (library.songs.isEmpty) {
          return CustomScrollView(
            slivers: [
              header,
              const SliverFillRemaining(
                hasScrollBody: false,
                child: Center(
                  child: Padding(
                    padding: EdgeInsets.all(32),
                    child: Text(
                      'Chưa tìm thấy bài hát nào.\n'
                      'Hãy chép file nhạc (mp3, m4a, flac…) vào máy '
                      'rồi bấm làm mới ở góc trên.',
                      textAlign: TextAlign.center,
                      style: AppText.secondary,
                    ),
                  ),
                ),
              ),
            ],
          );
        }

        final quickTiles = <Widget>[
          QuickTile(
            leading: const LikedArtwork(size: 56, radius: 0),
            title: 'Bài hát đã thích',
            onTap: () => openLiked(context),
          ),
          for (final album in library.recentAlbums.take(5))
            QuickTile(
              leading: Artwork(albumId: album.id, size: 56, radius: 0),
              title: album.title,
              onTap: () => openAlbum(context, album),
            ),
        ];

        return CustomScrollView(
          slivers: [
            header,
            SliverPadding(
              padding: const EdgeInsets.symmetric(horizontal: AppSpacing.lg),
              sliver: SliverGrid(
                gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: 2,
                  mainAxisExtent: 56,
                  mainAxisSpacing: AppSpacing.sm,
                  crossAxisSpacing: AppSpacing.sm,
                ),
                delegate: SliverChildListDelegate(quickTiles),
              ),
            ),
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(
                  AppSpacing.lg,
                  AppSpacing.lg,
                  AppSpacing.lg,
                  0,
                ),
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: PillButton(
                    label: 'Phát ngẫu nhiên tất cả',
                    icon: Icons.shuffle,
                    onPressed: () => player.playSongs(
                      library.songs,
                      queueId: 'all',
                      title: 'Tất cả bài hát',
                      shuffle: true,
                    ),
                  ),
                ),
              ),
            ),
            const SliverToBoxAdapter(child: SectionHeader('Mới thêm gần đây')),
            SliverToBoxAdapter(
              child: AlbumShelf(
                albums: library.recentAlbums.take(12).toList(),
              ),
            ),
            const SliverToBoxAdapter(child: SectionHeader('Nghệ sĩ của bạn')),
            SliverToBoxAdapter(
              child: ArtistShelf(
                artists: library.topArtists.take(12).toList(),
              ),
            ),
            SliverToBoxAdapter(
              child: SizedBox(height: padding.bottom + AppSpacing.xl),
            ),
          ],
        );
      },
    );
  }
}
