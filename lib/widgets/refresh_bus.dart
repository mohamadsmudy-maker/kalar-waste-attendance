// lib/widgets/refresh_bus.dart
//
// 🔄 دوگمەی نوێکردنەوەی سەرەوەی پانێڵ: هەر بەشێک کە کراوەتەوە، داتای خۆی دووبارە لە سێرڤەر دەهێنێتەوە.
// (لە کۆمپیوتەر ڕاکێشان بۆ خوارەوە بە ماوس کار ناکات، بۆیە ئەم دوگمەیە تاکە ڕێگایە.)
import 'package:flutter/widgets.dart';

class RefreshBus {
  RefreshBus._();

  static final _n = ValueNotifier<int>(0);

  static void fire() => _n.value++;
}

/// بەشێک کە بە دوگمەی سەرەوە نوێ دەبێتەوە
mixin RefreshOn<T extends StatefulWidget> on State<T> {
  void onRefreshAll();

  void _go() {
    if (mounted) onRefreshAll();
  }

  @override
  void initState() {
    super.initState();
    RefreshBus._n.addListener(_go);
  }

  @override
  void dispose() {
    RefreshBus._n.removeListener(_go);
    super.dispose();
  }
}
