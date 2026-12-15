import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:permission_handler/permission_handler.dart';

import '../app_scope.dart';
import '../data/media_library.dart';
import '../theme/app_theme.dart';
import 'screens/home_screen.dart';
import 'screens/library_screen.dart';
import 'screens/search_screen.dart';
import 'widgets/buttons.dart';
import 'widgets/mini_player.dart';

/// Khung chính: 3 tab, mỗi tab có Navigator riêng để mở album/nghệ sĩ
/// mà thanh phát nhỏ và thanh điều hướng vẫn nằm yên bên dưới.
class Shell extends StatefulWidget {
  const Shell({super.key});

  @override
  State<Shell> createState() => _ShellState();
}

class _ShellState extends State<Shell> {
  int _tab = 0;
  final _navigatorKeys = List.generate(3, (_) => GlobalKey<NavigatorState>());

  static const _tabs = [
    _TabItem('Trang chủ', Icons.home_outlined, Icons.home_filled),
    _TabItem('Tìm kiếm', Icons.search, Icons.search),
    _TabItem('Thư viện', Icons.library_music_outlined, Icons.library_music),
  ];

  void _selectTab(int index) {
    if (index == _tab) {
      // Bấm lại tab đang mở => quay về trang đầu của tab.
      _navigatorKeys[index].currentState?.popUntil((route) => route.isFirst);
    } else {
      setState(() => _tab = index);
    }
  }

  void _handleBack() {
    final navigator = _navigatorKeys[_tab].currentState;
    if (navigator != null && navigator.canPop()) {
      navigator.pop();
    } else if (_tab != 0) {
      setState(() => _tab = 0);
    } else {
      SystemNavigator.pop();
    }
  }

  Widget _rootOf(int index) => switch (index) {
        0 => const HomeScreen(),
        1 => const SearchScreen(),
        _ => const LibraryScreen(),
      };

  @override
  Widget build(BuildContext context) {
    final library = AppScope.of(context).library;

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _handleBack();
      },
      child: Scaffold(
        extendBody: true,
        body: ListenableBuilder(
          listenable: library,
          builder: (context, _) {
            if (library.status != LibraryStatus.ready) {
              return LibraryGate(library: library);
            }
            return IndexedStack(
              index: _tab,
              children: [
                for (var i = 0; i < _tabs.length; i++)
                  Navigator(
                    key: _navigatorKeys[i],
                    onGenerateRoute: (settings) => MaterialPageRoute<void>(
                      settings: settings,
                      builder: (_) => Material(
                        color: AppColors.background,
                        child: _rootOf(i),
                      ),
                    ),
                  ),
              ],
            );
          },
        ),
        bottomNavigationBar: DecoratedBox(
          decoration: const BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              stops: [0, 0.45, 1],
              colors: [Color(0x00000000), Color(0xE6000000), Colors.black],
            ),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const MiniPlayer(),
              _BottomBar(tabs: _tabs, index: _tab, onTap: _selectTab),
            ],
          ),
        ),
      ),
    );
  }
}

class _TabItem {
  const _TabItem(this.label, this.icon, this.activeIcon);

  final String label;
  final IconData icon;
  final IconData activeIcon;
}

class _BottomBar extends StatelessWidget {
  const _BottomBar({
    required this.tabs,
    required this.index,
    required this.onTap,
  });

  final List<_TabItem> tabs;
  final int index;
  final ValueChanged<int> onTap;

  @override
  Widget build(BuildContext context) {
    final bottom = MediaQuery.paddingOf(context).bottom;
    return Padding(
      padding: EdgeInsets.only(top: AppSpacing.md, bottom: bottom + 6),
      child: Row(
        children: [
          for (var i = 0; i < tabs.length; i++)
            Expanded(
              child: InkResponse(
                onTap: () => onTap(i),
                radius: 36,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      i == index ? tabs[i].activeIcon : tabs[i].icon,
                      size: 26,
                      color: i == index
                          ? AppColors.textPrimary
                          : AppColors.textSecondary,
                    ),
                    const SizedBox(height: AppSpacing.xs),
                    Text(
                      tabs[i].label,
                      style: AppText.caption.copyWith(
                        fontSize: 10,
                        color: i == index
                            ? AppColors.textPrimary
                            : AppColors.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// Màn chờ / xin quyền / báo lỗi trước khi vào thư viện.
class LibraryGate extends StatelessWidget {
  const LibraryGate({super.key, required this.library});

  final MediaLibrary library;

  @override
  Widget build(BuildContext context) {
    return switch (library.status) {
      LibraryStatus.idle ||
      LibraryStatus.loading ||
      LibraryStatus.ready =>
        const Center(child: CircularProgressIndicator()),
      LibraryStatus.denied => _GateMessage(
          icon: Icons.library_music_outlined,
          title: 'Cần quyền đọc nhạc',
          body: 'Pkuctify chỉ đọc các file nhạc có sẵn trong máy để phát. '
              'Không có gì được gửi ra ngoài.',
          action: PillButton(
            label: 'Cấp quyền',
            onPressed: () => library.load(),
          ),
        ),
      LibraryStatus.permanentlyDenied => _GateMessage(
          icon: Icons.lock_outline,
          title: 'Quyền đọc nhạc đang bị tắt',
          body: 'Vào Cài đặt → Quyền → "Nhạc và âm thanh" để bật lại, '
              'rồi quay về app.',
          action: PillButton(
            label: 'Mở cài đặt',
            onPressed: () => openAppSettings(),
          ),
        ),
      LibraryStatus.error => _GateMessage(
          icon: Icons.error_outline,
          title: 'Không đọc được thư viện',
          body: library.errorMessage ?? 'Đã có lỗi xảy ra.',
          action: PillButton(
            label: 'Thử lại',
            onPressed: () => library.load(),
          ),
        ),
    };
  }
}

class _GateMessage extends StatelessWidget {
  const _GateMessage({
    required this.icon,
    required this.title,
    required this.body,
    required this.action,
  });

  final IconData icon;
  final String title;
  final String body;
  final Widget action;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 64, color: AppColors.textTertiary),
            const SizedBox(height: AppSpacing.lg),
            Text(title, textAlign: TextAlign.center, style: AppText.title),
            const SizedBox(height: AppSpacing.sm),
            Text(body, textAlign: TextAlign.center, style: AppText.secondary),
            const SizedBox(height: AppSpacing.xl),
            action,
          ],
        ),
      ),
    );
  }
}
