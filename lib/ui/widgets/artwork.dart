import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../../data/artwork_cache.dart';
import '../../theme/app_theme.dart';

/// Ảnh bìa album. Ảnh được giải mã đúng kích thước hiển thị (cacheWidth)
/// để không tốn RAM cho ảnh gốc vài nghìn pixel.
class Artwork extends StatefulWidget {
  const Artwork({
    super.key,
    required this.albumId,
    required this.size,
    this.radius = AppRadius.sm,
    this.circle = false,
    this.highRes = false,
  });

  final int albumId;
  final double size;
  final double radius;
  final bool circle;

  /// Bản lớn cho màn đang phát / đầu trang album.
  final bool highRes;

  @override
  State<Artwork> createState() => _ArtworkState();
}

class _ArtworkState extends State<Artwork> {
  Uint8List? _bytes;

  int get _bucket => widget.highRes ? 720 : 240;

  @override
  void initState() {
    super.initState();
    _resolve();
  }

  @override
  void didUpdateWidget(Artwork oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.albumId != widget.albumId ||
        oldWidget.highRes != widget.highRes) {
      _resolve();
    }
  }

  void _resolve() {
    final cache = ArtworkCache.instance;
    final albumId = widget.albumId;
    final bucket = _bucket;
    if (cache.contains(albumId, bucket)) {
      _bytes = cache.peek(albumId, bucket);
      return;
    }
    _bytes = null;
    cache.load(albumId, bucket).then((bytes) {
      if (!mounted || widget.albumId != albumId || _bucket != bucket) return;
      setState(() => _bytes = bytes);
    });
  }

  @override
  Widget build(BuildContext context) {
    final size = widget.size;
    final pixels = (size * MediaQuery.devicePixelRatioOf(context)).round();
    final bytes = _bytes;

    final Widget image = bytes == null
        ? _Placeholder(size: size)
        : Image.memory(
            bytes,
            width: size,
            height: size,
            fit: BoxFit.cover,
            cacheWidth: pixels,
            gaplessPlayback: true,
            filterQuality: FilterQuality.medium,
          );

    return SizedBox.square(
      dimension: size,
      child: widget.circle
          ? ClipOval(child: image)
          : ClipRRect(
              borderRadius: BorderRadius.circular(widget.radius),
              child: image,
            ),
    );
  }
}

class _Placeholder extends StatelessWidget {
  const _Placeholder({required this.size});

  final double size;

  @override
  Widget build(BuildContext context) {
    return ColoredBox(
      color: AppColors.surfaceHigher,
      child: Center(
        child: Icon(
          Icons.music_note_rounded,
          color: AppColors.textTertiary,
          size: size * 0.42,
        ),
      ),
    );
  }
}

/// Ảnh đại diện cho "Bài hát đã thích".
class LikedArtwork extends StatelessWidget {
  const LikedArtwork({super.key, required this.size, this.radius = AppRadius.sm});

  final double size;
  final double radius;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(radius),
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [AppColors.likedStart, AppColors.likedEnd],
        ),
      ),
      child: Icon(Icons.favorite, color: Colors.white, size: size * 0.42),
    );
  }
}

/// Ảnh đại diện chung (ví dụ "Tất cả bài hát").
class IconArtwork extends StatelessWidget {
  const IconArtwork({
    super.key,
    required this.size,
    required this.icon,
    this.radius = AppRadius.sm,
  });

  final double size;
  final IconData icon;
  final double radius;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(radius),
        color: AppColors.surfaceHigher,
      ),
      child: Icon(icon, color: AppColors.textSecondary, size: size * 0.42),
    );
  }
}
