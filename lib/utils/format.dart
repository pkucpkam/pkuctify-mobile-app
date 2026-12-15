import 'package:flutter/painting.dart';

/// 3:07 hoặc 1:02:45
String formatDuration(Duration d) {
  final total = d.inSeconds < 0 ? 0 : d.inSeconds;
  final h = total ~/ 3600;
  final m = (total % 3600) ~/ 60;
  final s = (total % 60).toString().padLeft(2, '0');
  if (h > 0) return '$h:${m.toString().padLeft(2, '0')}:$s';
  return '$m:$s';
}

/// "1 giờ 12 phút" / "38 phút"
String formatTotal(Duration d) {
  final h = d.inHours;
  final m = d.inMinutes % 60;
  if (h > 0) return '$h giờ $m phút';
  return '${d.inMinutes} phút';
}

final Map<int, String> _vietnameseMap = _buildVietnameseMap();

Map<int, String> _buildVietnameseMap() {
  const groups = {
    'a': 'àáạảãâầấậẩẫăằắặẳẵ',
    'e': 'èéẹẻẽêềếệểễ',
    'i': 'ìíịỉĩ',
    'o': 'òóọỏõôồốộổỗơờớợởỡ',
    'u': 'ùúụủũưừứựửữ',
    'y': 'ỳýỵỷỹ',
    'd': 'đ',
  };
  final map = <int, String>{};
  groups.forEach((base, chars) {
    for (final rune in chars.runes) {
      map[rune] = base;
    }
  });
  return map;
}

/// Chữ thường, bỏ dấu tiếng Việt: "Sơn Tùng" -> "son tung".
/// Dùng cho tìm kiếm, gõ có dấu hay không dấu đều ra.
String normalizeText(String input) {
  final buffer = StringBuffer();
  for (final rune in input.toLowerCase().runes) {
    // Dấu tổ hợp (chuỗi dạng NFD)
    if (rune >= 0x300 && rune <= 0x36F) continue;
    buffer.write(_vietnameseMap[rune] ?? String.fromCharCode(rune));
  }
  return buffer.toString();
}

/// Màu nền ổn định cho album/nghệ sĩ, sinh từ id. Rẻ hơn nhiều so với
/// phân tích màu chủ đạo của ảnh bìa (không tốn CPU/pin).
Color colorForSeed(int seed) {
  final hue = (seed.abs() * 47 % 360).toDouble();
  return HSLColor.fromAHSL(1, hue, 0.42, 0.34).toColor();
}
