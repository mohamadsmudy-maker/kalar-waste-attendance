// lib/screens/admin/weekly_screen.dart
//
// 📊 هەفتەی ڕابردوو (سەرپەرشتیار): ڕێژەی ئامادەبوون، لێبڕین، مۆڵەت و زۆرترین ئامادەنەبوون.
// لە «ئامار» ← «ڕاپۆرت و وردەکاری» و لە ئاگادارکردنەوەی هەینییانەوە دەکرێتەوە.
import 'package:flutter/material.dart';

import '../../services/admin_tools.dart';
import '../../services/attendance_service.dart';
import '../../theme.dart';
import '../../widgets/pro_ui.dart';
import '../attendance_widgets.dart';
import '../worker_profile_screen.dart';

class WeeklyScreen extends StatefulWidget {
  const WeeklyScreen({super.key, this.teams = const [], this.shifts = const [], this.loader});

  final List<AttTeam> teams;
  final List<AttShift> shifts;

  /// بۆ تاقیکردنەوە: لەبری Supabase
  final Future<WeeklyReport?> Function()? loader;

  @override
  State<WeeklyScreen> createState() => _WeeklyScreenState();
}

class _WeeklyScreenState extends State<WeeklyScreen> {
  WeeklyReport? _week;
  bool _loaded = false, _error = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final w = await (widget.loader ?? WeeklyReport.load)();
      if (!mounted) return;
      setState(() {
        _week = w;
        _loaded = true;
        _error = false;
      });
    } catch (e) {
      debugPrint('⚠️ weekly: $e');
      if (mounted) setState(() => _error = true);
    }
  }

  void _openWorker(int id) => Navigator.of(context).push(MaterialPageRoute(
      builder: (_) =>
          WorkerProfileScreen(workerId: id, mode: ProfileMode.admin, teams: widget.teams, shifts: widget.shifts)));

  @override
  Widget build(BuildContext context) {
    final w = _week;
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        appBar: AppBar(title: const Text('هەفتەی ڕابردوو', style: TextStyle(fontWeight: FontWeight.w900))),
        body: _error && !_loaded
            ? attErrorView('نەتوانرا بار بکرێت', _load)
            : !_loaded
                ? const Center(child: CircularProgressIndicator())
                : RefreshIndicator(
                    onRefresh: _load,
                    child: ProPage(maxWidth: ProWidth.form, children: [
                      if (w == null || w.rate == null)
                        ProCard(
                          child: attEmptyView(
                              Icons.hourglass_empty_rounded, 'لەم هەفتەیەدا هیچ ئامادەبوونێک تۆمار نەکراوە'),
                        )
                      else ...[
                        _hero(w, w.rate!),
                        const SizedBox(height: 12),
                        _facts(w),
                      ],
                      if (w != null && w.topAbsent.isNotEmpty) ...[
                        const SizedBox(height: 12),
                        _absent(w),
                      ],
                    ]),
                  ),
      ),
    );
  }

  Widget _hero(WeeklyReport w, double rate) => Container(
        padding: const EdgeInsets.fromLTRB(18, 16, 18, 18),
        decoration: BoxDecoration(gradient: AppColors.emblemGradient, borderRadius: BorderRadius.circular(AppRadius.xl)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text('${w.from.day}/${w.from.month} – ${w.to.day}/${w.to.month}',
              style: const TextStyle(color: Color(0xCCFFFFFF), fontSize: AppText.md, fontWeight: FontWeight.w700)),
          const SizedBox(height: 4),
          Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
            Text('${(rate * 100).round()}٪',
                style: TextStyle(
                    fontFamily: AppTheme.display, fontSize: 40, height: 1.2, fontWeight: FontWeight.w800, color: Colors.white)),
            const SizedBox(width: 10),
            const Padding(
              padding: EdgeInsets.only(bottom: 8),
              child: Text('ئامادەبوون', style: TextStyle(color: Colors.white, fontSize: AppText.lg, fontWeight: FontWeight.w700)),
            ),
          ]),
          const SizedBox(height: 10),
          ClipRRect(
            borderRadius: BorderRadius.circular(6),
            child: LinearProgressIndicator(
              value: rate,
              minHeight: 9,
              backgroundColor: const Color(0x40FFFFFF),
              valueColor: const AlwaysStoppedAnimation(AppColors.gold),
            ),
          ),
          const SizedBox(height: 10),
          Text('${AttendanceService.money(w.present)} ئامادە  •  ${AttendanceService.money(w.absent)} ئامادەنەبوو',
              style: const TextStyle(color: Color(0xE6FFFFFF), fontSize: AppText.md, fontWeight: FontWeight.w600)),
        ]),
      );

  Widget _facts(WeeklyReport w) => ProGrid(minWidth: 200, maxCols: 3, minCols: 1, children: [
        ProStat(
          icon: Icons.remove_circle_outline_rounded,
          label: 'لێبڕین',
          value: '${w.deductionCount}',
          note: w.deductionCount == 0 ? null : '${AttendanceService.money(w.deductions)} د.',
          color: attRed,
          quiet: w.deductionCount == 0,
        ),
        ProStat(
          icon: Icons.add_circle_outline_rounded,
          label: 'ئیزافی',
          value: '${w.overtimeCount}',
          color: attGreen,
          quiet: w.overtimeCount == 0,
        ),
        ProStat(
          icon: Icons.event_busy_rounded,
          label: 'مۆڵەت',
          value: '${w.leaves}',
          color: attBlue,
          quiet: w.leaves == 0,
        ),
      ]);

  Widget _absent(WeeklyReport w) => ProPanel(
        title: 'زۆرترین ئامادەنەبوون',
        icon: Icons.person_off_rounded,
        color: attRed,
        count: w.topAbsent.length,
        children: [
          for (final (i, (id, name, days)) in w.topAbsent.indexed)
            InkWell(
              key: Key('week-absent-$id'),
              borderRadius: BorderRadius.circular(AppRadius.md),
              onTap: () => _openWorker(id),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 8),
                child: Row(children: [
                  Container(
                    width: 28,
                    height: 28,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(color: attRed.withValues(alpha: .1), shape: BoxShape.circle),
                    child: Text('${i + 1}',
                        style: TextStyle(color: AppColors.fg(attRed), fontWeight: FontWeight.w800, fontSize: AppText.sm)),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontWeight: FontWeight.w700, fontSize: AppText.md)),
                  ),
                  Text('$days ڕۆژ', style: TextStyle(color: AppColors.fg(attRed), fontWeight: FontWeight.w900)),
                  const SizedBox(width: 4),
                  Icon(Icons.chevron_right_rounded, color: AppColors.muted, size: 20),
                ]),
              ),
            ),
        ],
      );
}
