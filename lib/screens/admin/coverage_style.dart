// lib/screens/admin/coverage_style.dart
//
// 🎨 ڕەنگ و پارچە هاوبەشەکانی «کۆڵانەکان»: کۆڵانە هەڵنەگیراوەکان، ڕێڕەوی ئۆتۆمبێل و مێژووی داپۆشین.
import 'package:flutter/material.dart';

import '../../theme.dart';
import '../../widgets/pro_ui.dart';

/// هێڵەکانی سەر نەخشە: لەسەر وێنەی ئاسمانی، نەخشەی تاریک و ڕووناکیش دیارن
const covDone = Color(0xFF34D399);
const covMiss = Color(0xFFFF4D55);
const covHand = Color(0xFFA7F3D0);
const covSkip = Color(0xFF9AA3B8);
const covOutside = Color(0xFF60A5FA);

/// ڕەنگی ڕێژەیەک لە کارت و لیستەکاندا
Color covColor(double percent) => percent >= 90
    ? AppColors.present
    : percent >= 60
        ? AppColors.fuel
        : AppColors.danger;

String covKm(double m) => m >= 1000 ? '${(m / 1000).toStringAsFixed(1)} کم' : '${m.round()} م';

/// بازنەی ڕێژە
class CovRing extends StatelessWidget {
  const CovRing(this.percent, {super.key, this.size = 76, this.textKey});

  final double percent;
  final double size;
  final Key? textKey;

  @override
  Widget build(BuildContext context) => SizedBox.square(
        dimension: size,
        child: Stack(fit: StackFit.expand, children: [
          CircularProgressIndicator(
            value: (percent / 100).clamp(0, 1).toDouble(),
            strokeWidth: size * .1,
            strokeCap: StrokeCap.round,
            color: covColor(percent),
            backgroundColor: AppColors.line,
          ),
          Center(
            child: MediaQuery.withClampedTextScaling(
              maxScaleFactor: 1.2,
              child: Text('${percent.round()}٪',
                  key: textKey,
                  style: TextStyle(
                      fontFamily: AppTheme.display,
                      fontFamilyFallback: AppTheme.fallback,
                      fontSize: size * .25,
                      fontWeight: FontWeight.w800,
                      color: AppColors.ink)),
            ),
          ),
        ]),
      );
}

/// ڕێنمای ڕەنگ: هێڵ، ناو و بڕ
class CovLegend extends StatelessWidget {
  const CovLegend(this.color, this.label, this.value, {super.key});

  final Color color;
  final String label, value;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 2),
        child: Row(children: [
          Container(width: 18, height: 5, decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(3))),
          const SizedBox(width: 8),
          Expanded(child: Text(label, style: TextStyle(color: AppColors.muted, fontSize: AppText.sm))),
          Text(value, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: AppText.sm)),
        ]),
      );
}

/// ڕیزێکی کۆڵان: ژمارە، ناو، «نزیک …» و درێژی
class CovStreetRow extends StatelessWidget {
  const CovStreetRow({super.key, required this.n, required this.name, this.near, required this.meters, this.selected = false, this.onTap});

  final int n;
  final String name;
  final String? near;
  final double meters;
  final bool selected;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => Material(
        color: selected ? AppColors.danger.withValues(alpha: .09) : Colors.transparent,
        borderRadius: BorderRadius.circular(AppRadius.md),
        child: InkWell(
          borderRadius: BorderRadius.circular(AppRadius.md),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 9),
            child: Row(children: [
              SizedBox(
                width: 30,
                child: Text('$n',
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: AppText.sm, fontWeight: FontWeight.w800, color: selected ? AppColors.fg(AppColors.danger) : AppColors.muted)),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(name, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w800, height: 1.4)),
                  if (near != null)
                    Text('نزیک $near',
                        maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: AppText.sm, color: AppColors.muted)),
                ]),
              ),
              const SizedBox(width: 8),
              Text(covKm(meters), style: TextStyle(fontWeight: FontWeight.w800, color: AppColors.fg(AppColors.danger))),
            ]),
          ),
        ),
      );
}

/// تێبینییەک کە بەکارهێنەر دەتوانێت کارێکی لەسەر بکات
class CovNote extends StatelessWidget {
  const CovNote(this.icon, this.text, {super.key, this.action, this.onTap, this.color});

  final IconData icon;
  final String text;
  final String? action;
  final VoidCallback? onTap;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final c = color ?? AppColors.hiVisText;
    return ProCard(
      radius: AppRadius.lg,
      accent: c,
      color: Color.alphaBlend(c.withValues(alpha: .06), AppColors.surface),
      border: color == AppColors.muted ? AppColors.line : c.withValues(alpha: .3),
      padding: const EdgeInsets.fromLTRB(14, 11, 14, 11),
      onTap: onTap,
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Icon(icon, size: 20, color: AppColors.fg(c)),
        const SizedBox(width: 10),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(text, style: const TextStyle(fontSize: AppText.sm, height: 1.55, fontWeight: FontWeight.w600)),
            if (action != null)
              Padding(
                padding: const EdgeInsets.only(top: 3),
                child: Text(action!,
                    style: TextStyle(fontSize: AppText.sm, fontWeight: FontWeight.w900, color: AppColors.fg(AppColors.brand))),
              ),
          ]),
        ),
        if (onTap != null) Icon(Icons.chevron_right_rounded, size: 20, color: AppColors.muted),
      ]),
    );
  }
}
