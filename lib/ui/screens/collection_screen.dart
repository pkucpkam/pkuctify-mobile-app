import 'package:flutter/material.dart';

import '../../app_scope.dart';
import '../../data/media_library.dart';
import '../../data/models.dart';
import '../../data/youtube_library.dart';
import '../../theme/app_theme.dart';
import '../../utils/format.dart';
import '../widgets/artwork.dart';
import '../widgets/buttons.dart';
import '../widgets/tiles.dart';

enum CollectionKind { album, artist, liked, allSongs, youtube }

/// Trang chi tiết dùng chung cho album, nghệ sĩ, bài đã thích, tất cả bài,
/// playlist YouTube.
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
    this.youTubePlaylistId,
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

  /// Với [CollectionKind.youtube]: bài lấy từ playlist này, không dùng
  /// [songsOf].
  final String? youTubePlaylistId;

  @override
  Widget build(BuildContext context) {
    final scope = AppScope.of(context);
    final library = scope.library;
    final youtube = scope.youtube;
    final player = scope.player;
    final padding = MediaQuery.paddingOf(context);
    final ytId = youTubePlaylistId;
    final color = kind == CollectionKind.liked
        ? AppColors.likedStart
        : colorForSeed(seed);

    return Scaffold(
      body: ListenableBuilder(
        listenable: Listenable.merge([library, youtube, player]),
        builder: (context, _) {
          final ytPlaylist = ytId == null ? null : youtube.playlistById(ytId);
          final songs = ytId == null
              ? songsOf(library)
              : (ytPlaylist?.tracks ?? const <Song>[]);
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
                actions: [
                  if (ytPlaylist != null)
                    _YouTubeMenu(playlist: ytPlaylist, busy: youtube.busy),
                ],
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
                        child: _HeaderArt(
                          kind: kind,
                          albumId: albumId,
                          url: ytPlaylist?.coverUrl,
                        ),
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
                              '${formatTotal(totalDuration(songs))}'
                              '${_downloadSummary(youtube, songs)}',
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
                      status: song.isYouTube
                          ? _DownloadStatus(song: song, youtube: youtube)
                          : null,
                      onTap: () => player.playSongs(
                        songs,
                        index: i,
                        queueId: queueId,
                        title: title,
                      ),
                      onLongPress: song.isYouTube
                          ? () => _trackActions(
                                context,
                                youtube,
                                ytPlaylist,
                                song,
                              )
                          : null,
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

String _downloadSummary(YouTubeLibrary youtube, List<Song> songs) {
  if (!songs.any((s) => s.isYouTube)) return '';
  final done = youtube.downloadedCount(songs);
  final queued = youtube.queuedCount(songs);
  if (queued > 0) return ' • đang tải ($done/${songs.length})';
  if (done == 0) return '';
  return done == songs.length ? ' • đã tải hết' : ' • $done đã tải';
}

/// Biểu tượng cuối dòng của bài YouTube: đã tải / đang tải / đang chờ.
class _DownloadStatus extends StatelessWidget {
  const _DownloadStatus({required this.song, required this.youtube});

  final Song song;
  final YouTubeLibrary youtube;

  @override
  Widget build(BuildContext context) {
    if (youtube.isDownloaded(song)) {
      return const Icon(
        Icons.download_done,
        size: 18,
        color: AppColors.accent,
      );
    }
    if (youtube.downloadingId == song.videoId) {
      return ValueListenableBuilder<double>(
        valueListenable: youtube.downloadProgress,
        builder: (context, value, _) => SizedBox.square(
          dimension: 16,
          child: CircularProgressIndicator(
            value: value <= 0 ? null : value,
            strokeWidth: 2,
            color: AppColors.accent,
            backgroundColor: AppColors.surfaceHigher,
          ),
        ),
      );
    }
    if (youtube.isQueued(song)) {
      return const Icon(
        Icons.schedule,
        size: 18,
        color: AppColors.textTertiary,
      );
    }
    return const SizedBox.shrink();
  }
}

/// Nhấn giữ một bài YouTube: tải về / xoá bản tải / gỡ khỏi danh sách.
Future<void> _trackActions(
  BuildContext context,
  YouTubeLibrary youtube,
  YtPlaylist? playlist,
  Song song,
) async {
  final downloaded = youtube.isDownloaded(song);
  final queued = youtube.isQueued(song);

  final action = await showModalBottomSheet<String>(
    context: context,
    backgroundColor: AppColors.surfaceHigh,
    builder: (context) => SafeArea(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          ListTile(
            title: Text(song.title, maxLines: 1, overflow: TextOverflow.ellipsis),
            subtitle: Text(song.artist, style: AppText.secondary),
          ),
          if (downloaded)
            ListTile(
              leading: const Icon(Icons.delete_outline),
              title: const Text('Xoá bản đã tải'),
              subtitle: const Text(
                'Bài vẫn trong danh sách, nghe online khi có mạng',
                style: AppText.caption,
              ),
              onTap: () => Navigator.pop(context, 'delete'),
            )
          else if (queued)
            ListTile(
              leading: const Icon(Icons.close),
              title: const Text('Huỷ tải'),
              onTap: () => Navigator.pop(context, 'cancel'),
            )
          else
            ListTile(
              leading: const Icon(Icons.download),
              title: const Text('Tải về để nghe offline'),
              onTap: () => Navigator.pop(context, 'download'),
            ),
          if (playlist != null)
            ListTile(
              leading: const Icon(Icons.remove_circle_outline),
              title: const Text('Gỡ khỏi danh sách này'),
              subtitle: playlist.isSingles
                  ? null
                  : const Text(
                      'Lần "Làm mới" sau bài sẽ quay lại nếu vẫn còn trên YouTube',
                      style: AppText.caption,
                    ),
              onTap: () => Navigator.pop(context, 'remove'),
            ),
        ],
      ),
    ),
  );

  switch (action) {
    case 'download':
      youtube.download([song]);
    case 'cancel':
      youtube.cancelDownloads([song]);
    case 'delete':
      await youtube.deleteDownloads([song]);
    case 'remove':
      await youtube.removeTrack(playlist!.id, song.id);
  }
}

/// Nút ⋮ của playlist YouTube: làm mới từ YouTube, gỡ khỏi thư viện.
class _YouTubeMenu extends StatelessWidget {
  const _YouTubeMenu({required this.playlist, required this.busy});

  final YtPlaylist playlist;
  final bool busy;

  @override
  Widget build(BuildContext context) {
    if (busy) {
      return const Padding(
        padding: EdgeInsets.all(14),
        child: SizedBox.square(
          dimension: 20,
          child: CircularProgressIndicator(strokeWidth: 2),
        ),
      );
    }
    return PopupMenuButton<String>(
      icon: const Icon(Icons.more_vert),
      color: AppColors.surfaceHigh,
      onSelected: (value) => _onSelected(context, value),
      itemBuilder: (_) {
        final youtube = AppScope.of(context).youtube;
        final tracks = playlist.tracks;
        final done = youtube.downloadedCount(tracks);
        final queued = youtube.queuedCount(tracks);
        final remaining = tracks.length - done - queued;
        return [
          if (remaining > 0)
            PopupMenuItem(
              value: 'download',
              child: Text(
                done == 0
                    ? 'Tải cả danh sách (${tracks.length} bài)'
                    : 'Tải nốt $remaining bài còn lại',
                style: AppText.body,
              ),
            ),
          if (queued > 0)
            const PopupMenuItem(
              value: 'cancel',
              child: Text('Dừng tải', style: AppText.body),
            ),
          if (done > 0)
            PopupMenuItem(
              value: 'delete_files',
              child: Text('Xoá $done bản đã tải', style: AppText.body),
            ),
          if (!playlist.isSingles)
            const PopupMenuItem(
              value: 'refresh',
              child: Text('Làm mới từ YouTube', style: AppText.body),
            ),
          const PopupMenuItem(
            value: 'remove',
            child: Text('Gỡ khỏi thư viện', style: AppText.body),
          ),
        ];
      },
    );
  }

  Future<void> _onSelected(BuildContext context, String value) async {
    final youtube = AppScope.of(context).youtube;
    final messenger = ScaffoldMessenger.of(context);
    final navigator = Navigator.of(context);

    switch (value) {
      case 'download':
        final added = youtube.download(playlist.tracks);
        messenger.showSnackBar(
          SnackBar(content: Text('Đang tải $added bài về máy...')),
        );
        return;
      case 'cancel':
        youtube.cancelDownloads(playlist.tracks);
        return;
      case 'delete_files':
        await youtube.deleteDownloads(playlist.tracks);
        messenger.showSnackBar(
          const SnackBar(content: Text('Đã xoá bản tải, vẫn nghe online được')),
        );
        return;
    }

    if (value == 'remove') {
      navigator.pop();
      // Bản tải của bài không còn ở playlist nào khác cũng bị xoá theo.
      await youtube.removePlaylist(playlist.id);
      messenger.showSnackBar(
        SnackBar(content: Text('Đã gỡ "${playlist.title}"')),
      );
      return;
    }

    try {
      final count = await youtube.refresh(playlist.id);
      messenger.showSnackBar(
        SnackBar(content: Text('Đã cập nhật: $count bài')),
      );
    } catch (e) {
      messenger.showSnackBar(
        SnackBar(content: Text(youTubeErrorText(e))),
      );
    }
  }
}

class _HeaderArt extends StatelessWidget {
  const _HeaderArt({required this.kind, required this.albumId, this.url});

  final CollectionKind kind;
  final int albumId;
  final String? url;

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
      CollectionKind.youtube => url == null
          ? const IconArtwork(size: _size, icon: Icons.smart_display)
          : Artwork(albumId: 0, url: url, size: _size, highRes: true),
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
