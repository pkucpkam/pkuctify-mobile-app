import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../app_scope.dart';
import '../../data/media_library.dart';
import '../../data/youtube_library.dart';
import '../../theme/app_theme.dart';
import '../navigation.dart';
import '../widgets/artwork.dart';
import '../widgets/buttons.dart';
import '../widgets/tiles.dart';

enum _Filter { songs, albums, artists, youtube }

extension on _Filter {
  String get label => switch (this) {
        _Filter.songs => 'Bài hát',
        _Filter.albums => 'Album',
        _Filter.artists => 'Nghệ sĩ',
        _Filter.youtube => 'YouTube',
      };
}

class LibraryScreen extends StatefulWidget {
  const LibraryScreen({super.key});

  @override
  State<LibraryScreen> createState() => _LibraryScreenState();
}

class _LibraryScreenState extends State<LibraryScreen> {
  _Filter? _filter;

  @override
  Widget build(BuildContext context) {
    final scope = AppScope.of(context);
    final library = scope.library;
    final youtube = scope.youtube;
    final player = scope.player;
    final padding = MediaQuery.paddingOf(context);

    return ListenableBuilder(
      listenable: Listenable.merge([library, youtube, player]),
      builder: (context, _) {
        return CustomScrollView(
          slivers: [
            SliverToBoxAdapter(
              child: Padding(
                padding: EdgeInsets.fromLTRB(
                  AppSpacing.lg,
                  padding.top + AppSpacing.md,
                  AppSpacing.sm,
                  AppSpacing.sm,
                ),
                child: Row(
                  children: [
                    const CircleAvatar(
                      radius: 16,
                      backgroundColor: AppColors.accent,
                      child: Text(
                        'P',
                        style: TextStyle(
                          color: Colors.black,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                    const SizedBox(width: AppSpacing.md),
                    const Expanded(
                      child: Text('Thư viện', style: AppText.display),
                    ),
                    IconButton(
                      tooltip: 'Thêm link YouTube',
                      onPressed: youtube.busy
                          ? null
                          : () => _addYouTube(context, youtube),
                      icon: const Icon(Icons.add_link),
                    ),
                    IconButton(
                      tooltip: 'Quét lại thư viện',
                      onPressed: () => library.load(),
                      icon: const Icon(Icons.refresh),
                    ),
                    PopupMenuButton<String>(
                      tooltip: 'Thư mục nhạc',
                      icon: const Icon(Icons.more_vert),
                      color: AppColors.surfaceHigh,
                      onSelected: (value) => _onMenu(context, library, value),
                      itemBuilder: (_) => [
                        const PopupMenuItem(
                          value: 'add',
                          child: Text('Thêm thư mục nhạc', style: AppText.body),
                        ),
                        for (final folder in library.importFolders)
                          PopupMenuItem(
                            value: 'remove:$folder',
                            child: Text(
                              'Gỡ: ${_folderName(folder)}',
                              style: AppText.body,
                            ),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
            SliverToBoxAdapter(child: _filterBar()),
            ..._content(context, library, youtube),
            SliverToBoxAdapter(
              child: SizedBox(height: padding.bottom + AppSpacing.xl),
            ),
          ],
        );
      },
    );
  }

  static String _downloaded(YouTubeLibrary youtube, YtPlaylist playlist) {
    final done = youtube.downloadedCount(playlist.tracks);
    if (done == 0) return '';
    return done == playlist.tracks.length ? ' • đã tải hết' : ' • $done đã tải';
  }

  static String _folderName(String path) =>
      path.split(RegExp(r'[\\/]')).where((p) => p.isNotEmpty).last;

  Future<void> _onMenu(
    BuildContext context,
    MediaLibrary library,
    String value,
  ) async {
    final messenger = ScaffoldMessenger.of(context);

    if (value.startsWith('remove:')) {
      await library.removeImportFolder(value.substring('remove:'.length));
      messenger.showSnackBar(
        const SnackBar(content: Text('Đã gỡ thư mục khỏi thư viện')),
      );
      return;
    }

    if (library.importing) return;
    final path = await FilePicker.getDirectoryPath(
      dialogTitle: 'Chọn thư mục nhạc',
    );
    if (path == null) return; // người dùng bấm huỷ

    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(
        const SnackBar(
          content: Text('Đang quét thư mục...'),
          duration: Duration(seconds: 30),
        ),
      );
    try {
      final count = await library.importFolder(path);
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: Text(
              count == 0
                  ? 'Không tìm thấy bài nhạc nào trong thư mục này'
                  : 'Đã thêm $count bài hát',
            ),
          ),
        );
    } catch (_) {
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(
          const SnackBar(
            content: Text(
              'Không đọc được thư mục này. Thử chọn thư mục trong bộ nhớ trong.',
            ),
          ),
        );
    }
  }

  /// Hộp thoại dán link video / playlist YouTube.
  Future<void> _addYouTube(BuildContext context, YouTubeLibrary youtube) async {
    final messenger = ScaffoldMessenger.of(context);

    // Vừa copy link trên YouTube thì điền sẵn luôn.
    var initial = '';
    final clip = await Clipboard.getData(Clipboard.kTextPlain);
    final text = clip?.text?.trim() ?? '';
    if (text.contains('youtu')) initial = text;
    if (!context.mounted) return;

    final link = await showDialog<String>(
      context: context,
      builder: (context) => _YouTubeLinkDialog(initial: initial),
    );
    if (link == null || link.trim().isEmpty) return;

    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(
        const SnackBar(
          content: Text('Đang đọc link YouTube...'),
          duration: Duration(minutes: 1),
        ),
      );
    try {
      final result = await youtube.addLink(link);
      final message = switch (result.kind) {
        YtImportKind.playlist =>
          'Đã thêm "${result.title}" (${result.count} bài)',
        YtImportKind.video => result.count == 0
            ? 'Bài này đã có trong "${YouTubeLibrary.singlesTitle}"'
            : 'Đã thêm "${result.title}" vào "${YouTubeLibrary.singlesTitle}"',
      };
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(message)));
      if (mounted) setState(() => _filter = _Filter.youtube);
    } catch (e) {
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(youTubeErrorText(e))));
    }
  }

  Widget _filterBar() {
    return SizedBox(
      height: 52,
      child: ListView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: AppSpacing.lg),
        children: [
          if (_filter != null)
            Padding(
              padding: const EdgeInsets.only(right: AppSpacing.sm),
              child: Center(
                child: Material(
                  color: AppColors.surfaceHigher,
                  shape: const CircleBorder(),
                  child: InkWell(
                    customBorder: const CircleBorder(),
                    onTap: () => setState(() => _filter = null),
                    child: const SizedBox.square(
                      dimension: 34,
                      child: Icon(Icons.close, size: 18),
                    ),
                  ),
                ),
              ),
            ),
          for (final f in _Filter.values)
            if (_filter == null || _filter == f)
              Padding(
                padding: const EdgeInsets.only(right: AppSpacing.sm),
                child: Center(
                  child: PillChip(
                    label: f.label,
                    selected: _filter == f,
                    onTap: () =>
                        setState(() => _filter = _filter == f ? null : f),
                  ),
                ),
              ),
        ],
      ),
    );
  }

  List<Widget> _content(
    BuildContext context,
    MediaLibrary library,
    YouTubeLibrary youtube,
  ) {
    final player = AppScope.of(context).player;
    final ytLists = youtube.playlists;

    Widget youTubeRow(int i) {
      final playlist = ytLists[i];
      final cover = playlist.coverUrl;
      return CollectionRow(
        leading: cover == null
            ? const IconArtwork(size: 56, icon: Icons.smart_display)
            : Artwork(albumId: 0, url: cover, size: 56),
        title: playlist.title,
        subtitle: 'YouTube • ${playlist.tracks.length} bài'
            '${_downloaded(youtube, playlist)}',
        onTap: () => openYouTubePlaylist(context, playlist),
      );
    }

    Widget albumRow(int i) {
      final album = library.albums[i];
      return CollectionRow(
        leading: Artwork(albumId: album.id, size: 56),
        title: album.title,
        subtitle: 'Album • ${album.artist}',
        onTap: () => openAlbum(context, album),
      );
    }

    Widget artistRow(int i) {
      final artist = library.artists[i];
      return CollectionRow(
        leading: Artwork(
          albumId: artist.artworkAlbumId,
          size: 56,
          circle: true,
        ),
        title: artist.name,
        subtitle: 'Nghệ sĩ • ${artist.songs.length} bài',
        onTap: () => openArtist(context, artist),
      );
    }

    switch (_filter) {
      case null:
        final albumCount = library.albums.length;
        return [
          SliverList.builder(
            itemCount:
                2 + ytLists.length + albumCount + library.artists.length,
            itemBuilder: (context, i) {
              if (i == 0) {
                return CollectionRow(
                  leading: const LikedArtwork(size: 56),
                  title: 'Bài hát đã thích',
                  subtitle: 'Danh sách phát • ${library.likedSongs.length} bài',
                  onTap: () => openLiked(context),
                );
              }
              if (i == 1) {
                return CollectionRow(
                  leading: const IconArtwork(
                    size: 56,
                    icon: Icons.library_music,
                  ),
                  title: 'Tất cả bài hát',
                  subtitle: 'Danh sách phát • ${library.songs.length} bài',
                  onTap: () => openAllSongs(context),
                );
              }
              var k = i - 2;
              if (k < ytLists.length) return youTubeRow(k);
              k -= ytLists.length;
              return k < albumCount ? albumRow(k) : artistRow(k - albumCount);
            },
          ),
        ];
      case _Filter.songs:
        final songs = library.songs;
        final currentId = player.current?.id;
        return [
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.lg,
                AppSpacing.xs,
                AppSpacing.lg,
                AppSpacing.sm,
              ),
              child: Align(
                alignment: Alignment.centerLeft,
                child: PillButton(
                  label: 'Phát ngẫu nhiên',
                  icon: Icons.shuffle,
                  onPressed: songs.isEmpty
                      ? null
                      : () => player.playSongs(
                            songs,
                            queueId: 'all',
                            title: 'Tất cả bài hát',
                            shuffle: true,
                          ),
                ),
              ),
            ),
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
                  queueId: 'all',
                  title: 'Tất cả bài hát',
                ),
              );
            },
          ),
        ];
      case _Filter.albums:
        return [
          SliverList.builder(
            itemCount: library.albums.length,
            itemBuilder: (context, i) => albumRow(i),
          ),
        ];
      case _Filter.artists:
        return [
          SliverList.builder(
            itemCount: library.artists.length,
            itemBuilder: (context, i) => artistRow(i),
          ),
        ];
      case _Filter.youtube:
        if (ytLists.isEmpty) {
          return [
            const SliverToBoxAdapter(
              child: Padding(
                padding: EdgeInsets.all(32),
                child: Text(
                  'Bấm nút 🔗 ở trên rồi dán link video hoặc playlist '
                  'YouTube. Nhạc YouTube cần internet để nghe.',
                  textAlign: TextAlign.center,
                  style: AppText.secondary,
                ),
              ),
            ),
          ];
        }
        return [
          SliverList.builder(
            itemCount: ytLists.length,
            itemBuilder: (context, i) => youTubeRow(i),
          ),
        ];
    }
  }
}

class _YouTubeLinkDialog extends StatefulWidget {
  const _YouTubeLinkDialog({required this.initial});

  final String initial;

  @override
  State<_YouTubeLinkDialog> createState() => _YouTubeLinkDialogState();
}

class _YouTubeLinkDialogState extends State<_YouTubeLinkDialog> {
  late final _controller = TextEditingController(text: widget.initial);

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      backgroundColor: AppColors.surfaceHigh,
      title: const Text('Thêm từ YouTube', style: AppText.title),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          TextField(
            controller: _controller,
            autofocus: widget.initial.isEmpty,
            keyboardType: TextInputType.url,
            style: AppText.body,
            decoration: const InputDecoration(
              hintText: 'https://youtube.com/playlist?list=...',
            ),
            onSubmitted: (value) => Navigator.pop(context, value),
          ),
          const SizedBox(height: AppSpacing.md),
          const Text(
            'Nhận link video lẻ, playlist (cả YouTube Music) và Mix đề xuất. '
            'Link video đang mở trong Mix/playlist sẽ thêm cả danh sách; '
            'muốn thêm 1 bài thì xoá phần "&list=..." đi.',
            style: AppText.caption,
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Huỷ'),
        ),
        TextButton(
          onPressed: () => Navigator.pop(context, _controller.text),
          child: const Text('Thêm'),
        ),
      ],
    );
  }
}
