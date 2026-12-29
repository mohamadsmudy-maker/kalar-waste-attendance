// lib/screens/admin/held_shift_sheet.dart
//
// 🛟 شەفتێکی ڕاگیراو: کەم کەس دەستیان بە کار کردبوو (لەوانەیە ئینتەرنێت یان سێرڤەر وەستابێت)، بۆیە ئەپەکە
// نازانێت کێ نەهاتووە. سەرپەرشتیار بۆ هەر ناوێک دەڵێت «هات» یان «نەهات»؛ تا هەموویان دیاری نەکرێن تۆمار ناکرێت.
import 'package:flutter/material.dart';

import '../../services/duty_review.dart';
import '../../theme.dart';
import '../attendance_widgets.dart';

/// → ئەوانەی نەهاتبوون، یان null (پاشگەزبوونەوە)
Future<Set<int>?> showHeldShift(BuildContext context, HeldShift h) => showAttSheet<Set<int>>(context, (_) => _HeldShift(h));

class _HeldShift extends StatefulWidget {
  const _HeldShift(this.h);

  final HeldShift h;

  @override
  State<_HeldShift> createState() => _HeldShiftState();
}

class _HeldShiftState extends State<_HeldShift> {
  /// ژمارەی کەسەکە ← هات؟ (ئەوەی لێرەدا نییە هێشتا دیاری نەکراوە)
  final _came = <int, bool>{};

  void _all(bool came) => setState(() {
        for (final p in widget.h.people) {
          _came[p.id] = came;
        }
      });

  @override
  Widget build(BuildContext context) {
    final h = widget.h, people = h.people;
    final left = people.length - _came.length;
    final absent = {
      for (final e in _came.entries)
        if (!e.value) e.key,
    };
    return AttSheetFrame(
      title: 'کێ هاتبوو؟',
      subtitle: '${h.teamName} • ${h.shiftName} • ${kuLongDate(h.day)}',
      icon: Icons.how_to_reg_rounded,
      accent: attBlue,
      button: attSheetButton(
        key: const Key('held-save'),
        label: left > 0 ? 'هێشتا $left کەس دیاری نەکراوە' : 'تۆمارکردن (${people.length - absent.length} هات، ${absent.length} نەهات)',
        icon: Icons.save_rounded,
        color: attBlue,
        onPressed: left > 0 ? null : () => Navigator.pop(context, absent),
      ),
      children: [
        AttSheetFrame.info('ئەمانە دەستیان بە کار نەکرد. بۆ هەر یەکێک بڵێ هاتبوو یان نا؛ ئەوەی «نەهات» بێت مووچەی ئەو ڕۆژەی پێ نادرێت.'),
        const SizedBox(height: 12),
        Row(children: [
          Expanded(child: _quick('هەموویان هاتبوون', Icons.done_all_rounded, attGreen, 'held-all-came', () => _all(true))),
          const SizedBox(width: 8),
          Expanded(child: _quick('کەس نەهاتبوو', Icons.person_off_rounded, attRed, 'held-all-absent', () => _all(false))),
        ]),
        const SizedBox(height: 12),
        for (final p in people) _row(p),
      ],
    );
  }

  Widget _quick(String label, IconData icon, Color c, String key, VoidCallback onTap) => OutlinedButton.icon(
        key: Key(key),
        style: OutlinedButton.styleFrom(
          foregroundColor: AppColors.fg(c),
          side: BorderSide(color: c.withValues(alpha: .5)),
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 12),
        ),
        onPressed: onTap,
        icon: Icon(icon, size: 20),
        label: Text(label, textAlign: TextAlign.center, style: const TextStyle(fontWeight: FontWeight.w800)),
      );

  Widget _row(({int id, String name, bool driver}) p) {
    final came = _came[p.id];
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsetsDirectional.fromSTEB(14, 8, 8, 8),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(AppRadius.lg),
        border: Border.all(color: came == null ? AppColors.line : (came ? attGreen : attRed).withValues(alpha: .5)),
      ),
      child: Row(children: [
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(p.name, style: const TextStyle(fontWeight: FontWeight.w800, height: 1.4)),
            if (p.driver) Text('شۆفێر', style: TextStyle(fontSize: AppText.sm, color: AppColors.muted)),
          ]),
        ),
        const SizedBox(width: 8),
        _choice(p.id, true),
        const SizedBox(width: 6),
        _choice(p.id, false),
      ]),
    );
  }

  Widget _choice(int id, bool came) {
    final on = _came[id] == came, c = came ? attGreen : attRed;
    return Semantics(
      button: true,
      selected: on,
      child: Material(
        color: on ? AppColors.fill(c) : c.withValues(alpha: .08),
        borderRadius: BorderRadius.circular(AppRadius.md),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          key: Key('held-${came ? 'came' : 'absent'}-$id'),
          onTap: () => setState(() => _came[id] = came),
          child: ConstrainedBox(
            constraints: const BoxConstraints(minWidth: 62, minHeight: 44),
            child: Center(
              widthFactor: 1,
              heightFactor: 1,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 10),
                child: Text(came ? 'هات' : 'نەهات',
                    style: TextStyle(fontWeight: FontWeight.w900, color: on ? Colors.white : AppColors.fg(c))),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
