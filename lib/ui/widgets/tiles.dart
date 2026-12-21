import 'package:flutter/material.dart';

import '../../data/models.dart';
import '../../theme/app_theme.dart';
import 'artwork.dart';

class SectionHeader extends StatelessWidget {
  const SectionHeader(this.title, {super.key});

  final String title;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.lg,
        AppSpacing.xl,
        AppSpacing.lg,
        AppSpacing.md,
      ),
      child: Text(title, style: AppText.title),
    );
  }
}

/// Một dòng bài hát. Bài đang phát được tô màu nhấn (icon tĩnh, không
/// animation để giao diện đứng yên khi không có gì thay đổi).
class SongTile extends StatelessWidget {
  const SongTile({
    super.key,
    required this.song,
    required this.onTap,
    this.isCurrent = false,
    this.leadingNumber,
    this.onLongPress,
    this.status,
  });

  final Song song;
  final VoidCallback onTap;
  final VoidCallback? onLongPress;

  /// Biểu tượng nhỏ cuối dòng (ví dụ trạng thái tải về).
  final Widget? status;
  final bool isCurrent;

  /// Nếu có: hiện số thứ tự thay cho ảnh bìa (dùng trong trang album).
  final int? leadingNumber;

  @override
  Widget build(BuildContext context) {
    final titleColor = isCurrent ? AppColors.accent : AppColors.textPrimary;
    final number = leadingNumber;

    return InkWell(
      onTap: onTap,
      onLongPress: onLongPress,
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.lg,
          vertical: AppSpacing.sm,
        ),
        child: Row(
          children: [
            if (number == null)
              Artwork.song(song, size: 48)
            else
              SizedBox(
                width: 28,
                child: Text(
                  '$number',
                  textAlign: TextAlign.center,
                  style: AppText.secondary.copyWith(
                    color: isCurrent ? AppColors.accent : null,
                  ),
                ),
              ),
            const SizedBox(width: AppSpacing.md),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    song.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppText.body.copyWith(color: titleColor),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    song.artist,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppText.secondary,
                  ),
                ],
              ),
            ),
            if (status != null)
              Padding(
                padding: const EdgeInsets.only(left: AppSpacing.sm),
                child: status,
              ),
            if (isCurrent)
              const Padding(
                padding: EdgeInsets.only(left: AppSpacing.sm),
                child: Icon(Icons.graphic_eq, color: AppColors.accent, size: 18),
              ),
          ],
        ),
      ),
    );
  }
}

/// Một dòng album / nghệ sĩ / danh sách phát trong Thư viện, Tìm kiếm.
class CollectionRow extends StatelessWidget {
  const CollectionRow({
    super.key,
    required this.leading,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  final Widget leading;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.lg,
          vertical: 6,
        ),
        child: Row(
          children: [
            leading,
            const SizedBox(width: AppSpacing.md),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppText.body,
                  ),
                  const SizedBox(height: 2),
                  Text(
                    subtitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppText.secondary,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Ô truy cập nhanh 2 cột ở Trang chủ.
class QuickTile extends StatelessWidget {
  const QuickTile({
    super.key,
    required this.leading,
    required this.title,
    required this.onTap,
  });

  final Widget leading;
  final String title;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: AppColors.surfaceHigh,
      borderRadius: BorderRadius.circular(AppRadius.sm),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Row(
          children: [
            leading,
            const SizedBox(width: AppSpacing.sm),
            Expanded(
              child: Text(
                title,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: AppText.label,
              ),
            ),
            const SizedBox(width: AppSpacing.sm),
          ],
        ),
      ),
    );
  }
}
