import 'package:flutter/material.dart';

import '../../app_scope.dart';
import '../../data/models.dart';
import '../../theme/app_theme.dart';

/// Nút dạng viên thuốc. filled = nền xanh chữ đen; không filled = viền.
class PillButton extends StatelessWidget {
  const PillButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.icon,
    this.filled = true,
  });

  final String label;
  final VoidCallback? onPressed;
  final IconData? icon;
  final bool filled;

  @override
  Widget build(BuildContext context) {
    final foreground = filled ? Colors.black : AppColors.textPrimary;
    return Material(
      color: filled ? AppColors.accent : Colors.transparent,
      shape: StadiumBorder(
        side: filled
            ? BorderSide.none
            : const BorderSide(color: AppColors.textTertiary),
      ),
      child: InkWell(
        customBorder: const StadiumBorder(),
        onTap: onPressed,
        child: Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.xl,
            vertical: AppSpacing.md,
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (icon != null) ...[
                Icon(icon, color: foreground, size: 20),
                const SizedBox(width: AppSpacing.sm),
              ],
              Text(
                label,
                style: AppText.label.copyWith(color: foreground, fontSize: 15),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Nút tròn: nút phát xanh lá, nút play/pause trắng ở màn đang phát.
class CircleIconButton extends StatelessWidget {
  const CircleIconButton({
    super.key,
    required this.icon,
    required this.onPressed,
    this.size = 56,
    this.background = AppColors.accent,
    this.foreground = Colors.black,
  });

  final IconData icon;
  final VoidCallback? onPressed;
  final double size;
  final Color background;
  final Color foreground;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: background,
      shape: const CircleBorder(),
      child: InkWell(
        customBorder: const CircleBorder(),
        onTap: onPressed,
        child: SizedBox.square(
          dimension: size,
          child: Icon(icon, color: foreground, size: size * 0.55),
        ),
      ),
    );
  }
}

/// Chip lọc ở màn Thư viện.
class PillChip extends StatelessWidget {
  const PillChip({
    super.key,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: selected ? AppColors.accent : AppColors.surfaceHigher,
      shape: const StadiumBorder(),
      child: InkWell(
        customBorder: const StadiumBorder(),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          child: Text(
            label,
            style: AppText.label.copyWith(
              color: selected ? Colors.black : AppColors.textPrimary,
            ),
          ),
        ),
      ),
    );
  }
}

/// Nút trái tim, tự cập nhật khi danh sách đã thích thay đổi.
class FavoriteButton extends StatelessWidget {
  const FavoriteButton({super.key, required this.song, this.size = 24});

  final Song song;
  final double size;

  @override
  Widget build(BuildContext context) {
    final library = AppScope.of(context).library;
    return ListenableBuilder(
      listenable: library,
      builder: (context, _) {
        final liked = library.isFavorite(song.id);
        return IconButton(
          tooltip: liked ? 'Bỏ thích' : 'Thích',
          onPressed: () => library.toggleFavorite(song.id),
          icon: Icon(
            liked ? Icons.favorite : Icons.favorite_border,
            color: liked ? AppColors.accent : AppColors.textPrimary,
            size: size,
          ),
        );
      },
    );
  }
}
