import 'package:flutter/material.dart';

/// تۆڕێک کە هەرگیز جێگەی بەتاڵ لە کۆتاییدا ناهێڵێتەوە:
/// کارتەکان بە یەکسانی بەسەر ڕیزەکاندا دابەش دەبن و هەموو ڕیزێک پڕ دەبێت.
class EvenGrid extends StatelessWidget {
  const EvenGrid({super.key, required this.children, required this.cols, this.gap = 10});

  final List<Widget> children;

  /// زۆرترین ژمارەی کارت لە ڕیزێکدا، بەپێی پانیی بەردەست
  final int Function(double width) cols;
  final double gap;

  /// ٥ کارت بە ٤ ستوون → [٣، ٢]؛ بە ٢ ستوون → [٢، ٢، ١]
  static List<int> rowSizes(int n, int cols) {
    if (n <= 0) return const [];
    final c = cols < 1 ? 1 : cols;
    final rows = (n / c).ceil();
    final base = n ~/ rows, extra = n % rows;
    return [for (var i = 0; i < rows; i++) base + (i < extra ? 1 : 0)];
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (_, box) {
      var at = 0;
      final rows = <Widget>[];
      for (final size in rowSizes(children.length, cols(box.maxWidth))) {
        if (rows.isNotEmpty) rows.add(SizedBox(height: gap));
        final part = children.sublist(at, at + size);
        at += size;
        rows.add(
          size == 1
              ? part.first
              : IntrinsicHeight(
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      for (final (i, w) in part.indexed) ...[
                        if (i > 0) SizedBox(width: gap),
                        Expanded(child: w),
                      ],
                    ],
                  ),
                ),
        );
      }
      return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: rows);
    },
  );
}
