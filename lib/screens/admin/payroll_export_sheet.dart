// lib/screens/admin/payroll_export_sheet.dart
//
// 💰 پێش دروستکردنی Excel ـی لیستی مووچە: کۆی گشتی، و «پێشینەی داواکراو» کە لە پووختەی لیستەکەدا دەنووسرێت.
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../services/attendance_service.dart';
import '../../services/digits.dart';
import '../../theme.dart';
import '../attendance_widgets.dart';

/// پێشینەی داواکراوی مووچە لەم ئامێرەدا: هی هەر مانگێک، و دوایین بڕ کە نووسراوە
class PayrollAdvance {
  PayrollAdvance._();

  static String _key(DateTime m) => 'payroll_advance_${m.year}_${m.month}';
  static const _kLast = 'payroll_advance_last';

  static Future<({int? month, int? last})> load(DateTime month) async {
    final p = await SharedPreferences.getInstance();
    return (month: p.getInt(_key(month)), last: p.getInt(_kLast));
  }

  static Future<void> save(DateTime month, int? advance) async {
    final p = await SharedPreferences.getInstance();
    if (advance == null) {
      await p.remove(_key(month));
    } else {
      await p.setInt(_key(month), advance);
      await p.setInt(_kLast, advance);
    }
  }
}

class PayrollExportSheet extends StatefulWidget {
  const PayrollExportSheet({super.key, required this.month, required this.total, required this.count});

  final DateTime month;

  /// کۆی گشتی مووچە بە دینار، و ژمارەی ڕیزەکان
  final num total;
  final int count;

  /// null = پاشگەزبوونەوە. `advance` ـی null = پێشینە نەنووسراوە
  static Future<({int? advance})?> show(BuildContext context, {required DateTime month, required num total, required int count}) =>
      showAttSheet<({int? advance})>(context, (_) => PayrollExportSheet(month: month, total: total, count: count));

  @override
  State<PayrollExportSheet> createState() => _PayrollExportSheetState();
}

class _PayrollExportSheetState extends State<PayrollExportSheet> {
  static const _green = Color(0xFF1D6F42);

  final _text = TextEditingController();
  int? _last;

  int? get _advance => switch (parseWhole(_text.text)) {
    final v? when v > 0 => v,
    _ => null,
  };

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final saved = await PayrollAdvance.load(widget.month);
      if (!mounted) return;
      setState(() {
        if (_text.text.isEmpty && saved.month != null) _text.text = '${saved.month}';
        _last = saved.last;
      });
    } catch (e) {
      debugPrint('⚠️ payroll advance: $e');
    }
  }

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final advance = _advance;
    try {
      await PayrollAdvance.save(widget.month, advance);
    } catch (e) {
      debugPrint('⚠️ payroll advance: $e');
    }
    if (mounted) Navigator.pop(context, (advance: advance));
  }

  @override
  Widget build(BuildContext context) {
    final advance = _advance, last = _last;
    final extra = advance == null ? null : advance - widget.total;
    String dinar(num v) => '${AttendanceService.money(v)} دینار';
    return AttSheetFrame(
      title: 'لیستی مووچە — مانگی ${widget.month.month}/${widget.month.year}',
      subtitle: '${widget.count} ڕیز، بە شێوەی لیستی کۆمپانیا',
      icon: Icons.table_view_rounded,
      accent: _green,
      button: attSheetButton(
        key: const Key('payroll-export'),
        label: 'دروستکردنی Excel',
        icon: Icons.download_rounded,
        color: _green,
        onPressed: _submit,
      ),
      children: [
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(color: AppColors.wash, borderRadius: BorderRadius.circular(AppRadius.lg)),
          child: Column(children: [
            Text('کۆی گشتی مووچە', style: TextStyle(color: AppColors.muted)),
            const SizedBox(height: 4),
            Text(dinar(widget.total),
                style: TextStyle(fontSize: AppText.h2, fontWeight: FontWeight.w900, color: AppColors.ink)),
          ]),
        ),
        AttSheetFrame.label(
          'پێشینەی داواکراوی مووچە',
          // بڕی نووسراو بە فاریزەوە، بۆ ئەوەی سفرەکان بە ئاسانی بخوێنرێنەوە
          trailing: advance == null
              ? null
              : Text(AttendanceService.money(advance),
                  style: TextStyle(fontWeight: FontWeight.w900, color: AppColors.fg(attGreen))),
        ),
        TextField(
          key: const Key('payroll-advance'),
          controller: _text,
          keyboardType: TextInputType.number,
          inputFormatters: wholeInput,
          textDirection: TextDirection.ltr,
          onChanged: (_) => setState(() {}),
          onSubmitted: (_) => _submit(),
          decoration: const InputDecoration(hintText: 'بە ئارەزوو', suffixText: ' دینار'),
        ),
        if (advance == null && last != null)
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: TextButton.icon(
              key: const Key('payroll-advance-last'),
              onPressed: () => setState(() => _text.text = '$last'),
              icon: const Icon(Icons.history_rounded, size: 20),
              label: Text('وەک جاری پێشوو: ${AttendanceService.money(last)}'),
            ),
          ),
        const SizedBox(height: 12),
        if (extra == null)
          AttSheetFrame.info('لە پووختەی لیستەکەدا دەنووسرێت. ئەگەر بەتاڵی بهێڵیتەوە، دەتوانیت دواتر لە Excel ـەکەدا بینووسیت.')
        else if (extra >= 0)
          AttSheetFrame.info('پارەی زیادە: ${dinar(extra)}', color: attGreen, icon: Icons.check_circle_outline_rounded)
        else
          AttSheetFrame.info('پێشینەکە ${dinar(-extra)} لە کۆی مووچە کەمترە',
              color: attOrange, icon: Icons.warning_amber_rounded),
      ],
    );
  }
}
