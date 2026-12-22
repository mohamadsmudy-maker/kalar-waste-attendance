// lib/widgets/min_box.dart
import 'package:flutter/widgets.dart';

/// وەک SizedBox بۆ دوگمە، بەڵام [height] کەمترین بەرزییە: ئەگەر نووسینی مۆبایل
/// گەورە کرابێت دوگمەکە بەرز دەبێتەوە و دەقەکە نابڕدرێت.
class MinBox extends StatelessWidget {
  const MinBox({super.key, required this.height, this.width, required this.child});

  final double height;
  final double? width;
  final Widget child;

  @override
  Widget build(BuildContext context) => ConstrainedBox(
        constraints: BoxConstraints(minHeight: height, minWidth: width ?? 0, maxWidth: width ?? double.infinity),
        child: child,
      );
}
