// 🎯 وردترین شوێن.
//
// خوێندنەوەی یەکەم زۆرجار لە تاوەر یان Wi-Fi ـە (±١٠٠ مەتر یان زیاتر) تا GPS
// «گەرم» دەبێت. ئەگەر ورد نەبوو، چەند جارێکی تر دەپرسین و وردترینیان هەڵدەبژێرین.
import 'package:geolocator/geolocator.dart';

/// [read] یەک خوێندنەوە دەکات لە ماوەی [limit]دا. هەڵەی خوێندنەوەی یەکەم دەگەڕێتەوە بۆ
/// بانگکەر؛ هەڵەی دواتر کۆتایی بە باشترکردن دەهێنێت.
Future<Position> bestFix(
  Future<Position> Function(Duration limit) read, {
  required Duration timeout,
  double goodEnough = 20,
  int extraReads = 4,
  Duration pause = const Duration(milliseconds: 700),
}) async {
  var best = await read(timeout);
  for (var i = 0; i < extraReads && best.accuracy > goodEnough; i++) {
    await Future<void>.delayed(pause);
    try {
      final p = await read(const Duration(seconds: 3));
      if (p.accuracy < best.accuracy) best = p;
    } catch (_) {
      break;
    }
  }
  return best;
}
