# Pkuctify

Trình nghe nhạc offline cho Android: gọn nhẹ, không quảng cáo, không cần mạng.
Giao diện tối, nhấn màu xanh lá.

## Chạy lần đầu

Thư mục này mới có code Dart và các file Android đã tuỳ chỉnh. Phần khung nền
tảng (Gradle, icon, theme...) bạn tạo bằng `flutter create`. Lệnh này **không ghi
đè** các file đã có:

```bash
flutter create --project-name pkuctify --org com.pkucpkam --platforms android .
flutter pub get
flutter run
```

> `--org com.pkucpkam` phải giữ đúng, vì `MainActivity.kt` nằm ở package
> `com.pkucpkam.pkuctify`.

Build bản dùng thật (nhỏ, nhanh, ít hao pin hơn bản debug):

```bash
flutter build apk --release --split-per-abi
# cài file: build/app/outputs/flutter-apk/app-arm64-v8a-release.apk
```

## Tính năng

- Trang chủ: lời chào, ô truy cập nhanh, album mới thêm, nghệ sĩ.
- Tìm kiếm: gõ có dấu hay không dấu đều được ("son tung" ra "Sơn Tùng").
- Thư viện: lọc theo bài hát / album / nghệ sĩ, danh sách "Bài hát đã thích".
- Trang album / nghệ sĩ, nút phát và phát ngẫu nhiên.
- Màn đang phát: tua, trước/sau, ngẫu nhiên, lặp lại (tất cả / một bài), thích.
- Phát nền, có nút điều khiển trên thanh thông báo, màn hình khóa và tai nghe.
- Nhớ bài đang nghe dở và vị trí để mở lại là nghe tiếp.

## Cách app tiết kiệm pin

| Chỗ | Cách làm |
|---|---|
| Đọc thư viện | Đọc MediaStore (Android đã index sẵn), không tự quét file |
| Ảnh bìa | Android thu nhỏ về 240 hoặc 720px rồi mới gửi sang Dart; Flutter giải mã đúng cỡ hiển thị (`cacheWidth`); cache LRU 150 ảnh |
| Thanh tiến trình | Cập nhật 2 lần/giây (mini player 1 lần/giây), **dừng hẳn** khi tạm dừng hoặc khi app vào nền |
| Trạng thái | `PlayerController` chỉ báo khi đổi bài hoặc đổi play/pause, không báo theo vị trí phát |
| Phát nền | `androidStopForegroundOnPause`: tạm dừng thì nhả service và wakelock |
| Lưu trạng thái | Chỉ lưu khi tạm dừng hoặc khi app vào nền, không có timer |
| Hàng đợi | Tối đa 300 bài, nạp dần (lazy), khôi phục với `preload: false` |
| Giao diện | Không có animation chạy liên tục, nền đen OLED, font hệ thống |
| Mạng | Không khai báo quyền INTERNET, không SDK analytics hay quảng cáo |

Máy Xiaomi/Oppo/Vivo hay tự tắt app chạy nền. Nếu nhạc tự dừng sau một lúc, vào
**Cài đặt → Pin → Pkuctify → Không hạn chế**.

## Cấu trúc

```
lib/
  main.dart, app.dart, app_scope.dart
  theme/app_theme.dart        # design tokens: màu, spacing, bo góc, chữ
  data/                       # models, MediaLibrary, ArtworkCache
  player/player_controller.dart
  ui/shell.dart               # 3 tab + mini player + bottom bar
  ui/screens/                 # home, search, library, collection, now playing
  ui/widgets/                 # artwork, buttons, tiles, shelves, mini player, seek bar
android/app/src/main/
  AndroidManifest.xml
  kotlin/com/pkucpkam/pkuctify/MainActivity.kt   # kênh MediaStore
```

Muốn đổi màu nhấn hay cỡ chữ thì sửa `lib/theme/app_theme.dart`, mọi màn hình
sẽ đổi theo.
