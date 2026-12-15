import 'package:flutter/material.dart';

import '../../data/models.dart';
import '../../theme/app_theme.dart';
import '../navigation.dart';
import 'artwork.dart';

/// Hàng album cuộn ngang.
class AlbumShelf extends StatelessWidget {
  const AlbumShelf({super.key, required this.albums});

  final List<Album> albums;

  static const double _cardWidth = 140;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 200,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: AppSpacing.lg),
        itemCount: albums.length,
        separatorBuilder: (_, __) => const SizedBox(width: 14),
        itemBuilder: (context, i) {
          final album = albums[i];
          return GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () => openAlbum(context, album),
            child: SizedBox(
              width: _cardWidth,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Artwork(albumId: album.id, size: _cardWidth),
                  const SizedBox(height: AppSpacing.sm),
                  Text(
                    album.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppText.label,
                  ),
                  const SizedBox(height: 2),
                  Text(
                    album.artist,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppText.secondary,
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}

/// Hàng nghệ sĩ cuộn ngang (ảnh tròn).
class ArtistShelf extends StatelessWidget {
  const ArtistShelf({super.key, required this.artists});

  final List<Artist> artists;

  static const double _size = 120;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 176,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: AppSpacing.lg),
        itemCount: artists.length,
        separatorBuilder: (_, __) => const SizedBox(width: 14),
        itemBuilder: (context, i) {
          final artist = artists[i];
          return GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () => openArtist(context, artist),
            child: SizedBox(
              width: _size,
              child: Column(
                children: [
                  Artwork(
                    albumId: artist.artworkAlbumId,
                    size: _size,
                    circle: true,
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  Text(
                    artist.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    textAlign: TextAlign.center,
                    style: AppText.label,
                  ),
                  const SizedBox(height: 2),
                  const Text('Nghệ sĩ', style: AppText.secondary),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}
