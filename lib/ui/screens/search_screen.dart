import 'package:flutter/material.dart';

import '../../app_scope.dart';
import '../../data/media_library.dart';
import '../../data/models.dart';
import '../../player/player_controller.dart';
import '../../theme/app_theme.dart';
import '../../utils/format.dart';
import '../navigation.dart';
import '../widgets/artwork.dart';
import '../widgets/tiles.dart';

class SearchScreen extends StatefulWidget {
  const SearchScreen({super.key});

  @override
  State<SearchScreen> createState() => _SearchScreenState();
}

class _SearchScreenState extends State<SearchScreen> {
  final _controller = TextEditingController();
  String _query = '';

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final scope = AppScope.of(context);
    final library = scope.library;
    final player = scope.player;
    final padding = MediaQuery.paddingOf(context);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: EdgeInsets.fromLTRB(
            AppSpacing.lg,
            padding.top + AppSpacing.lg,
            AppSpacing.lg,
            AppSpacing.md,
          ),
          child: const Text('Tìm kiếm', style: AppText.display),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: AppSpacing.lg),
          child: _SearchField(
            controller: _controller,
            showClear: _query.isNotEmpty,
            onChanged: (value) => setState(() => _query = value.trim()),
            onClear: () {
              _controller.clear();
              setState(() => _query = '');
            },
          ),
        ),
        const SizedBox(height: AppSpacing.md),
        Expanded(
          child: ListenableBuilder(
            listenable: Listenable.merge([library, player]),
            builder: (context, _) => _query.isEmpty
                ? _BrowseGrid(artists: library.topArtists)
                : _Results(query: _query, library: library, player: player),
          ),
        ),
      ],
    );
  }
}

class _SearchField extends StatelessWidget {
  const _SearchField({
    required this.controller,
    required this.showClear,
    required this.onChanged,
    required this.onClear,
  });

  final TextEditingController controller;
  final bool showClear;
  final ValueChanged<String> onChanged;
  final VoidCallback onClear;

  @override
  Widget build(BuildContext context) {
    return TextField(
      controller: controller,
      onChanged: onChanged,
      textInputAction: TextInputAction.search,
      cursorColor: Colors.black,
      style: const TextStyle(
        color: Colors.black,
        fontSize: 15,
        fontWeight: FontWeight.w500,
      ),
      decoration: InputDecoration(
        filled: true,
        fillColor: Colors.white,
        isDense: true,
        hintText: 'Bạn muốn nghe gì?',
        hintStyle: const TextStyle(
          color: Colors.black54,
          fontWeight: FontWeight.w500,
        ),
        prefixIcon: const Icon(Icons.search, color: Colors.black87),
        suffixIcon: showClear
            ? IconButton(
                tooltip: 'Xoá',
                onPressed: onClear,
                icon: const Icon(Icons.close, color: Colors.black87),
              )
            : null,
        contentPadding: const EdgeInsets.symmetric(vertical: 12),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppRadius.sm),
          borderSide: BorderSide.none,
        ),
      ),
    );
  }
}

/// Khi chưa gõ gì: lưới thẻ nghệ sĩ nhiều màu để duyệt.
class _BrowseGrid extends StatelessWidget {
  const _BrowseGrid({required this.artists});

  final List<Artist> artists;

  @override
  Widget build(BuildContext context) {
    final bottom = MediaQuery.paddingOf(context).bottom;
    return CustomScrollView(
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      slivers: [
        const SliverToBoxAdapter(
          child: Padding(
            padding: EdgeInsets.fromLTRB(
              AppSpacing.lg,
              AppSpacing.sm,
              AppSpacing.lg,
              AppSpacing.md,
            ),
            child: Text('Duyệt theo nghệ sĩ', style: AppText.title),
          ),
        ),
        SliverPadding(
          padding: const EdgeInsets.symmetric(horizontal: AppSpacing.lg),
          sliver: SliverGrid.builder(
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 2,
              childAspectRatio: 1.75,
              mainAxisSpacing: AppSpacing.md,
              crossAxisSpacing: AppSpacing.md,
            ),
            itemCount: artists.length,
            itemBuilder: (context, i) => _ArtistCard(artist: artists[i]),
          ),
        ),
        SliverToBoxAdapter(child: SizedBox(height: bottom + AppSpacing.xl)),
      ],
    );
  }
}

class _ArtistCard extends StatelessWidget {
  const _ArtistCard({required this.artist});

  final Artist artist;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: colorForSeed(artist.name.hashCode),
      borderRadius: BorderRadius.circular(AppRadius.sm),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => openArtist(context, artist),
        child: Stack(
          children: [
            Positioned(
              left: AppSpacing.md,
              top: AppSpacing.md,
              right: 56,
              child: Text(
                artist.name,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: AppText.bodyStrong,
              ),
            ),
            Positioned(
              right: -12,
              bottom: -4,
              child: Transform.rotate(
                angle: 0.42,
                child: Artwork(albumId: artist.artworkAlbumId, size: 72),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Results extends StatelessWidget {
  const _Results({
    required this.query,
    required this.library,
    required this.player,
  });

  final String query;
  final MediaLibrary library;
  final PlayerController player;

  @override
  Widget build(BuildContext context) {
    final artists = library.searchArtists(query);
    final albums = library.searchAlbums(query);
    final songs = library.searchSongs(query);
    final currentId = player.current?.id;
    final bottom = MediaQuery.paddingOf(context).bottom;

    if (artists.isEmpty && albums.isEmpty && songs.isEmpty) {
      return Padding(
        padding: const EdgeInsets.all(32),
        child: Text(
          'Không tìm thấy "$query"',
          textAlign: TextAlign.center,
          style: AppText.secondary,
        ),
      );
    }

    return CustomScrollView(
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      slivers: [
        SliverList.list(
          children: [
            for (final artist in artists)
              CollectionRow(
                leading: Artwork(
                  albumId: artist.artworkAlbumId,
                  size: 56,
                  circle: true,
                ),
                title: artist.name,
                subtitle: 'Nghệ sĩ',
                onTap: () => openArtist(context, artist),
              ),
            for (final album in albums)
              CollectionRow(
                leading: Artwork(albumId: album.id, size: 56),
                title: album.title,
                subtitle: 'Album • ${album.artist}',
                onTap: () => openAlbum(context, album),
              ),
          ],
        ),
        SliverList.builder(
          itemCount: songs.length,
          itemBuilder: (context, i) {
            final song = songs[i];
            return SongTile(
              song: song,
              isCurrent: song.id == currentId,
              onTap: () => player.playSongs(
                songs,
                index: i,
                queueId: 'search',
                title: 'Kết quả tìm kiếm',
              ),
            );
          },
        ),
        SliverToBoxAdapter(child: SizedBox(height: bottom + AppSpacing.xl)),
      ],
    );
  }
}
