# Pkuctify

Trình nghe nhạc cho Android: gọn nhẹ, không quảng cáo. Nhạc trong máy nghe
hoàn toàn offline; khi có mạng thì nghe thêm được playlist YouTube.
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
- Nhạc YouTube: dán link video lẻ hoặc playlist (cả YouTube Music) bằng nút 🔗
  ở Thư viện. Xem mục dưới.

## Nhạc YouTube

- **Thêm:** Thư viện → nút 🔗 → dán link. Nếu vừa copy link thì app điền sẵn.
  Link playlist tạo thành một danh sách. Link video lẻ được gom vào
  "Bài lẻ từ YouTube".
- **Đồng bộ:** mở playlist → ⋮ → *Làm mới từ YouTube* để lấy bài mới thêm hoặc
  bỏ bài đã xoá. Nhấn giữ một bài để gỡ nó khỏi danh sách.
- **Lưu gì:** chỉ lưu video ID, tên, kênh và link ảnh vào
  `youtube_library.json`. URL luồng audio hết hạn sau vài giờ nên lấy lúc sắp
  phát từng bài, không lấy trước cho cả hàng đợi.
- **Tải về nghe offline:** mở playlist → ⋮ → *Tải cả danh sách* (hoặc nhấn
  giữ một bài → *Tải về*). App tải lần lượt từng bài ra file `.m4a` (AAC, giữ
  nguyên chất lượng gốc, khoảng 3–4 MB một bài) kèm ảnh bìa. Bài đã tải có dấu
  ✓ và phát từ file, không tốn mạng. Tải dở thì bấm lại để tải tiếp các bài
  còn thiếu.
  - File nằm ở `Android/data/com.pkucpkam.pkuctify/files/youtube/<videoId>.m4a`.
    Không cần quyền ghi bộ nhớ, nhưng **gỡ app là mất**, và app nghe nhạc khác
    không thấy các file này.
  - Gỡ playlist hoặc gỡ bài thì bản tải của bài không còn ở playlist nào khác
    cũng bị xoá. Muốn giữ bài nhưng xoá file: ⋮ → *Xoá bản đã tải*.
- **Offline:** danh sách và tên bài vẫn hiện. Hàng đợi trộn (ví dụ "Bài hát đã
  thích") tự bỏ qua bài YouTube **chưa tải** và chỉ phát những bài có sẵn trong máy. Bài YouTube lỗi
  (bị xoá, chặn vùng) thì tự chuyển bài; lỗi liền 3 bài thì dừng và báo kiểm
  tra mạng.
- **Giới hạn:** playlist phải để *Công khai* hoặc *Không công khai*. Riêng tư,
  "Video đã thích" và "Xem sau" không đọc được. Mix/Radio (`list=RD...`) lấy
  được khoảng 25–50 bài YouTube đang đề xuất. Link `watch?v=...&list=...` thêm
  cả danh sách; muốn thêm một bài thì xoá phần `&list=...`.
- **Khi phát online:** app để youtube_explode tải luồng vào bộ đệm tạm, vừa tải
  vừa phát (mở một bài mất khoảng 1–3 giây). Lỗi thì app hiện lý do thật (403,
  YouTube đòi xác minh bot...).
  - Client chính là `visionos` (giống yt-dlp): có luồng audio-only m4a, không
    cần giải JS hay PO token, nhưng phải gửi kèm visitorData + cookie của trang
    xem video. Hỏng thì thử `androidSdkless` rồi `ios`; client nào chạy được
    thì các bài sau thử nó trước.
  - Không dùng client web / tv: luồng audio-only của chúng không còn URL
    (YouTube chỉ phát qua SABR). `androidSdkless` / `ios` bị 403 với MV của
    hãng đĩa (VEVO, HYBE...) vì đòi PO token. (Thử 12/2026.)
  - YouTube lại chặn kiểu mới: xem `_DEFAULT_CLIENTS` và `INNERTUBE_CLIENTS`
    trong `yt_dlp/extractor/youtube/_video.py` / `_base.py` của yt-dlp để biết
    client nào đang dùng được, rồi sửa `_clientSets` trong
    `lib/data/youtube_library.dart`. Bản debug in cảnh báo của youtube_explode
    ra logcat (`[YoutubeExplode...]`) để biết client nào hỏng và vì sao.
- Dùng [`youtube_explode_dart`](https://pub.dev/packages/youtube_explode_dart).
  Khi YouTube đổi cách hoạt động mà phát không được nữa, thường chỉ cần nâng
  phiên bản gói này lên.
- Lấy luồng audio trực tiếp như vậy là trái điều khoản của YouTube. Chỉ dùng cho
  máy cá nhân, đừng đưa bản có tính năng này lên Play Store.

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
| Mạng | Không SDK analytics hay quảng cáo. Chỉ dùng mạng cho nhạc YouTube; bộ đọc YouTube chỉ được tạo khi bạn thật sự dùng tới |
| Nhạc YouTube | Ưu tiên luồng AAC/m4a (Android giải mã phần cứng); lấy URL từng bài lúc sắp phát; tải theo Range để tua mà không phải tải lại cả bài |

Máy Xiaomi/Oppo/Vivo hay tự tắt app chạy nền. Nếu nhạc tự dừng sau một lúc, vào
**Cài đặt → Pin → Pkuctify → Không hạn chế**.

## Cấu trúc

```
lib/
  main.dart, app.dart, app_scope.dart
  theme/app_theme.dart        # design tokens: màu, spacing, bo góc, chữ
  data/                       # models, MediaLibrary, YouTubeLibrary, ArtworkCache
  player/player_controller.dart
  player/youtube_audio_source.dart   # luồng YouTube, lấy URL lúc cần
  ui/shell.dart               # 3 tab + mini player + bottom bar
  ui/screens/                 # home, search, library, collection, now playing
  ui/widgets/                 # artwork, buttons, tiles, shelves, mini player, seek bar
android/app/src/main/
  AndroidManifest.xml
  kotlin/com/pkucpkam/pkuctify/MainActivity.kt   # kênh MediaStore
```

Muốn đổi màu nhấn hay cỡ chữ thì sửa `lib/theme/app_theme.dart`, mọi màn hình
sẽ đổi theo.
