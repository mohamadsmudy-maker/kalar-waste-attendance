// lib/widgets/refresh_bus.dart
//
// 🔄 دوگمەی نوێکردنەوەی سەرەوەی پانێڵ: هەر بەشێک کە کراوەتەوە، داتای خۆی دووبارە لە سێرڤەر دەهێنێتەوە.
// (لە کۆمپیوتەر ڕاکێشان بۆ خوارەوە بە ماوس کار ناکات، بۆیە ئەم دوگمەیە تاکە ڕێگایە.)
// هەروەها کاتێک ئینتەرنێت دەگەڕێتەوە (internetBack).
import 'dart:async';

import 'package:flutter/widgets.dart';

class RefreshBus {
  RefreshBus._();

  static final _n = ValueNotifier<int>(0);

  static DateTime? _backAt;
  static Timer? _later;

  static void fire() => _n.value++;

  /// 📶 ئینتەرنێت گەڕایەوە: پەڕە کراوەکان خۆیان نوێ دەبنەوە. ئینتەرنێتی لاواز کە بەردەوام
  /// دێت و دەچێت، زۆرترین خولەکێک جارێک پەڕەکان بار دەکاتەوە.
  static void internetBack() {
    final at = _backAt, now = DateTime.now();
    final wait = at == null ? Duration.zero : at.add(const Duration(minutes: 1)).difference(now);
    _later?.cancel();
    if (wait > Duration.zero) {
      _later = Timer(wait, internetBack);
      return;
    }
    _backAt = now;
    fire();
  }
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
