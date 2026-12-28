// lib/screens/store/store_widgets.dart
//
// 🧩 پارچە هاوبەشەکانی پەنجەرەکانی مەخزەن (هاتنی کەرەستە، دانی کەرەستە بە چاودێر…):
//   • StoreItemGrid     کارتی کەرەستەکان بە ئایکۆن، ماوە، گەڕان و نیشانەی هەڵبژاردن
//   • StoreQtyInput     خانەی بڕ بە دوگمەی − / + و دوگمەی خێرا (10، 50، 100…)
//   • StoreStockPreview ئێستا ← دواتر، بە ژمارەی گۆڕان
import 'package:flutter/material.dart';

import '../../services/digits.dart';
import '../../services/store_service.dart';
import '../../theme.dart';
import 'store_screen.dart' show storeItemIcon;

/// 🧺 کارتی کەرەستەکان: هەڵبژاردنی یەک یان چەند کەرەستە
class StoreItemGrid extends StatefulWidget {
  const StoreItemGrid({
    super.key,
    required this.items,
    required this.selected,
    required this.onTap,
    this.keyPrefix = 'store-item',
    this.badges = const {},
    this.disableEmpty = false,
    this.enabled = true,
    this.searchAt = 8,
  });

  final List<StoreItem> items;

  /// ئایدیی کەرەستە هەڵبژێردراوەکان
  final Set<int> selected;
  final ValueChanged<StoreItem> onTap;
  final String keyPrefix;

  /// دەقی بچووک لەسەر کارت (بۆ نموونە «+20» کە پێشتر خراوەتە ناو وەسڵ)
  final Map<int, String> badges;

  /// کەرەستەی بەتاڵ (ماوە = 0) ناچالاک بێت (بۆ دان، نەک بۆ هاتن)
  final bool disableEmpty;
  final bool enabled;

  /// لە چەند کەرەستە زیاتر بوو خانەی گەڕان دەردەکەوێت
  final int searchAt;

  @override
  State<StoreItemGrid> createState() => _StoreItemGridState();
}

class _StoreItemGridState extends State<StoreItemGrid> {
  String _q = '';

  @override
  Widget build(BuildContext context) {
    final q = _q.trim();
    final shown = [
      for (final i in widget.items)
        if (q.isEmpty || i.name.contains(q)) i,
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (widget.items.length > widget.searchAt)
          Padding(
            padding: const EdgeInsets.only(bottom: AppSpace.sm),
            child: TextField(
              key: Key('${widget.keyPrefix}-search'),
              onChanged: (v) => setState(() => _q = v),
              decoration: const InputDecoration(
                prefixIcon: Icon(Icons.search_rounded),
                hintText: 'گەڕان بە ناوی کەرەستە',
                isDense: true,
              ),
            ),
          ),
        LayoutBuilder(
          builder: (context, box) {
            // ٥، ٦ یان ٩ کەرەستە: سێ ستوون، بۆ ئەوەی ڕیزی کۆتایی نیوە بەتاڵ نەبێت
            final cols = box.maxWidth >= 560 && !const {3, 5, 6, 9}.contains(shown.length)
                ? 4
                : box.maxWidth >= 360
                ? 3
                : 2;
            final w = (box.maxWidth - AppSpace.sm * (cols - 1)) / cols;
            return Wrap(
              spacing: AppSpace.sm,
              runSpacing: AppSpace.sm,
              children: [
                for (final it in shown) SizedBox(width: w, child: _card(it)),
                if (shown.isEmpty)
                  Padding(
                    padding: const EdgeInsets.all(AppSpace.md),
                    child: Text(
                      'هیچ کەرەستەیەک بەم ناوە نییە',
                      style: TextStyle(color: AppColors.muted),
                    ),
                  ),
              ],
            );
          },
        ),
      ],
    );
  }

  Widget _card(StoreItem it) {
    final on = widget.selected.contains(it.id);
    final empty = it.onHand <= 0;
    final off = !widget.enabled || (widget.disableEmpty && empty);
    final low = !empty && it.low;
    final badge = widget.badges[it.id];
    final stockColor = empty
        ? AppColors.danger
        : low
        ? AppColors.warn
        : AppColors.muted;
    return Semantics(
      selected: on,
      button: true,
      label: '${it.name}، ${storeQty(it.onHand)} ${it.unit}',
      excludeSemantics: true,
      child: Opacity(
        opacity: off && !on ? .45 : 1,
        child: Material(
          color: on ? AppColors.mint : AppColors.surface,
          borderRadius: BorderRadius.circular(AppRadius.lg),
          child: InkWell(
            key: Key('${widget.keyPrefix}-${it.id}'),
            borderRadius: BorderRadius.circular(AppRadius.lg),
            onTap: off ? null : () => widget.onTap(it),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 160),
              constraints: const BoxConstraints(minHeight: 64),
              padding: const EdgeInsets.fromLTRB(10, 9, 10, 9),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(AppRadius.lg),
                border: Border.all(
                  color: on ? AppColors.brand : AppColors.line,
                  width: on ? 1.8 : 1,
                ),
              ),
              child: Row(
                children: [
                  Container(
                    width: 36,
                    height: 36,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: on ? AppColors.brand : AppColors.wash,
                      borderRadius: BorderRadius.circular(AppRadius.md),
                    ),
                    child: Icon(
                      on
                          ? Icons.check_rounded
                          : storeItemIcon(it.name, fuel: it.fuel),
                      size: 20,
                      color: on ? Colors.white : AppColors.brand,
                    ),
                  ),
                  const SizedBox(width: AppSpace.sm),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          it.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontWeight: FontWeight.w800,
                            fontSize: AppText.sm,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          '${storeQty(it.onHand)} ${it.unit}${empty
                              ? ' • نەماوە'
                              : low
                              ? ' • کەمە'
                              : ''}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: AppText.xs,
                            color: stockColor,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (badge != null)
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 6,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: AppColors.brand,
                        borderRadius: BorderRadius.circular(AppRadius.sm),
                      ),
                      child: Text(
                        badge,
                        textDirection: TextDirection.ltr,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: AppText.tiny,
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// 🔢 خانەی بڕ: ژمارەی گەورە، − / +، و دوگمەی خێرا
class StoreQtyInput extends StatelessWidget {
  const StoreQtyInput({
    super.key,
    required this.controller,
    required this.unit,
    this.label = 'بڕ',
    this.fieldKey,
    this.quick = const [10, 50, 100, 500],
    this.max,
    this.enabled = true,
    this.autofocus = false,
    this.onChanged,
    this.onSubmitted,
    this.focusNode,
  });

  final TextEditingController controller;
  final String unit;
  final String label;
  final Key? fieldKey;

  /// دوگمە خێراکان: ژمارەکە زیاد دەکەن (+10…)
  final List<num> quick;

  /// زۆرترین بڕی ڕێگەپێدراو (بۆ دان)؛ null = بێ سنوور
  final num? max;
  final bool enabled;
  final bool autofocus;
  final VoidCallback? onChanged;
  final VoidCallback? onSubmitted;
  final FocusNode? focusNode;

  num get _v => parseNum(controller.text) ?? 0;

  void _set(num v) {
    var n = v < 0 ? 0 : v;
    if (max != null && n > max!) n = max!;
    controller.text = n == 0 ? '' : storeQty(n).replaceAll(',', '');
    controller.selection = TextSelection.collapsed(
      offset: controller.text.length,
    );
    onChanged?.call();
  }

  @override
  Widget build(BuildContext context) {
    final over = max != null && _v > max!;
    Widget step(IconData icon, String tip, num d, String k) =>
        IconButton.filledTonal(
          key: fieldKey == null
              ? null
              : Key('${(fieldKey as ValueKey).value}-$k'),
          tooltip: tip,
          onPressed: enabled ? () => _set(_v + d) : null,
          icon: Icon(icon),
          style: IconButton.styleFrom(minimumSize: const Size(56, 56), backgroundColor: AppColors.mint, foregroundColor: AppColors.brand),
        );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            step(Icons.add_rounded, 'زیادکردن', 1, 'plus'),
            const SizedBox(width: AppSpace.sm),
            Expanded(
              child: ListenableBuilder(
                listenable: focusNode ?? controller,
                builder: (context, _) => TextField(
                key: fieldKey,
                controller: controller,
                focusNode: focusNode,
                autofocus: autofocus,
                enabled: enabled,
                textAlign: TextAlign.center,
                textDirection: TextDirection.ltr,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                inputFormatters: decimalInput,
                textInputAction: TextInputAction.done,
                onChanged: (_) => onChanged?.call(),
                onSubmitted: (_) => onSubmitted?.call(),
                style: const TextStyle(
                  fontSize: AppText.h1,
                  fontWeight: FontWeight.w900,
                ),
                decoration: InputDecoration(
                  floatingLabelBehavior: FloatingLabelBehavior.always,
                  floatingLabelAlignment: FloatingLabelAlignment.center,
                  contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 14),
                  labelText: '$label ($unit)',
                  // نیشاندەری نووسین نابێت بەسەر سفرەکەدا بێت
                  hintText: focusNode?.hasFocus == true ? null : '0',
                  hintStyle: TextStyle(color: AppColors.outlineStrong),
                  helperText: max == null ? null : 'لە مەخزەن: ${storeQty(max!)} $unit',
                  errorText: over ? 'ئەوەندە لە مەخزەن نییە' : null,
                ),
              ),
              ),
            ),
            const SizedBox(width: AppSpace.sm),
            step(Icons.remove_rounded, 'کەمکردن', -1, 'minus'),
          ],
        ),
        if (quick.isNotEmpty) ...[
          const SizedBox(height: AppSpace.sm),
          Wrap(
            spacing: AppSpace.sm,
            runSpacing: AppSpace.xs,
            alignment: WrapAlignment.center,
            children: [
              for (final n in quick)
                ActionChip(
                  backgroundColor: AppColors.wash,
                  side: BorderSide.none,
                  key: fieldKey == null
                      ? null
                      : Key('${(fieldKey as ValueKey).value}-q$n'),
                  onPressed: enabled ? () => _set(_v + n) : null,
                  label: Text(
                    '+${storeQty(n)}',
                    textDirection: TextDirection.ltr,
                  ),
                  labelStyle: const TextStyle(fontWeight: FontWeight.w800),
                  visualDensity: VisualDensity.compact,
                ),
              if (max != null && max! > 0)
                ActionChip(
                  key: fieldKey == null
                      ? null
                      : Key('${(fieldKey as ValueKey).value}-all'),
                  onPressed: enabled ? () => _set(max!) : null,
                  label: Text('هەمووی (${storeQty(max!)})'),
                  labelStyle: const TextStyle(fontWeight: FontWeight.w800),
                  visualDensity: VisualDensity.compact,
                ),
            ],
          ),
        ],
      ],
    );
  }
}

/// 📦 ئێستا ← دواتر
class StoreStockPreview extends StatelessWidget {
  const StoreStockPreview({super.key, required this.item, required this.delta});

  final StoreItem item;

  /// گۆڕان: + بۆ هاتن، − بۆ دان
  final num delta;

  @override
  Widget build(BuildContext context) {
    final after = item.onHand + delta;
    final bad = after < 0;
    final color = bad ? AppColors.danger : AppColors.brand;
    Widget box(String label, num v, {bool strong = false}) => Expanded(
      child: Column(
        children: [
          Text(
            label,
            style: TextStyle(fontSize: AppText.sm, color: AppColors.muted, fontWeight: FontWeight.w700),
          ),
          Row(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              Flexible(
                child: Text(
                  storeQty(v),
                  textDirection: TextDirection.ltr,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: AppText.xl, fontWeight: FontWeight.w900, color: strong ? color : AppColors.ink),
                ),
              ),
              const SizedBox(width: 4),
              Text(item.unit, style: TextStyle(fontSize: AppText.sm, color: AppColors.muted)),
            ],
          ),
        ],
      ),
    );
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpace.md,
        vertical: AppSpace.sm,
      ),
      decoration: BoxDecoration(
        color: (bad ? AppColors.danger : AppColors.mint).withValues(
          alpha: bad ? .08 : .55,
        ),
        borderRadius: BorderRadius.circular(AppRadius.md),
      ),
      child: Row(
        children: [
          box('ئێستا', item.onHand),
          Column(
            children: [
              Icon(Icons.arrow_forward_rounded, color: color),
              if (delta != 0)
                Text(
                  '${delta > 0 ? '+' : '−'}${storeQty(delta.abs())}',
                  textDirection: TextDirection.ltr,
                  style: TextStyle(
                    fontWeight: FontWeight.w900,
                    color: color,
                    fontSize: AppText.sm,
                  ),
                ),
            ],
          ),
          box(delta >= 0 ? 'دوای هاتن' : 'دوای دان', after, strong: true),
        ],
      ),
    );
  }
}

/// کارتی هەنگاوێکی فۆرم: ژمارە، ناونیشان، تێبینیی لای چەپ
class StoreStep extends StatelessWidget {
  const StoreStep(
    this.n,
    this.title, {
    super.key,
    required this.child,
    this.trailing,
    this.margin = const EdgeInsets.only(bottom: 12),
  });

  final int n;
  final String title;
  final String? trailing;
  final EdgeInsetsGeometry margin;
  final Widget child;

  @override
  Widget build(BuildContext context) => Container(
        margin: margin,
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.circular(AppRadius.xl),
          border: Border.all(color: AppColors.line),
        ),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [
            Container(
              width: 28,
              height: 28,
              alignment: Alignment.center,
              decoration: BoxDecoration(color: AppColors.mint, shape: BoxShape.circle),
              child: Text('$n',
                  style: TextStyle(fontWeight: FontWeight.w900, fontSize: AppText.md, color: AppColors.deepText, height: 1.2)),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontWeight: FontWeight.w900, fontSize: AppText.lg)),
            ),
            if (trailing != null)
              Text(trailing!, style: TextStyle(color: AppColors.muted, fontSize: AppText.sm, fontWeight: FontWeight.w700)),
          ]),
          const SizedBox(height: 14),
          child,
        ]),
      );
}
