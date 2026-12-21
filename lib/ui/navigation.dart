import 'package:flutter/material.dart';

import '../data/models.dart';
import '../data/youtube_library.dart';
import 'screens/collection_screen.dart';

/// Mở trang trong tab hiện tại (thanh phát nhỏ + thanh điều hướng vẫn giữ).
Future<void> _push(BuildContext context, Widget screen) =>
    Navigator.of(context).push<void>(
      MaterialPageRoute<void>(builder: (_) => screen),
    );

Future<void> openAlbum(BuildContext context, Album album) => _push(
      context,
      CollectionScreen(
        queueId: 'album:${album.id}',
        title: album.title,
        subtitle: 'Album • ${album.artist}',
        kind: CollectionKind.album,
        albumId: album.id,
        seed: album.id,
        songsOf: (library) => library.albumById(album.id)?.songs ?? const [],
      ),
    );

Future<void> openArtist(BuildContext context, Artist artist) => _push(
      context,
      CollectionScreen(
        queueId: 'artist:${artist.name}',
        title: artist.name,
        subtitle: 'Nghệ sĩ',
        kind: CollectionKind.artist,
        albumId: artist.artworkAlbumId,
        seed: artist.name.hashCode,
        songsOf: (library) =>
            library.artistByName(artist.name)?.songs ?? const [],
      ),
    );

Future<void> openLiked(BuildContext context) => _push(
      context,
      CollectionScreen(
        queueId: 'liked',
        title: 'Bài hát đã thích',
        subtitle: 'Danh sách phát',
        kind: CollectionKind.liked,
        songsOf: (library) => library.likedSongs,
      ),
    );

Future<void> openAllSongs(BuildContext context) => _push(
      context,
      CollectionScreen(
        queueId: 'all',
        title: 'Tất cả bài hát',
        subtitle: 'Danh sách phát',
        kind: CollectionKind.allSongs,
        seed: 7,
        songsOf: (library) => library.songs,
      ),
    );

Future<void> openYouTubePlaylist(BuildContext context, YtPlaylist playlist) =>
    _push(
      context,
      CollectionScreen(
        queueId: 'yt:${playlist.id}',
        title: playlist.title,
        subtitle: playlist.isSingles
            ? 'YouTube • nhấn giữ một bài để gỡ'
            : 'Playlist YouTube${playlist.author.isEmpty ? '' : ' • ${playlist.author}'}',
        kind: CollectionKind.youtube,
        youTubePlaylistId: playlist.id,
        seed: playlist.id.hashCode,
        songsOf: (_) => const [],
      ),
    );
