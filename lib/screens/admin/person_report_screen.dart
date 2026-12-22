import 'package:flutter/material.dart';

import '../../services/attendance_service.dart';
import '../../services/payroll_excel.dart';
import '../../services/store_report.dart';
import '../../services/store_service.dart';
import '../../theme.dart';
import '../attendance_widgets.dart';
import '../worker_profile_screen.dart';

/// 👤 ڕاپۆرتی یەک کەس: ١٢ مانگ ڕۆژی کار، غیاب، مۆڵەت، لێبڕین، ئیزافی و مووچە،
/// لەگەڵ ئەو کەرەستانەی لە مەخزەن وەریگرتووە.
class PersonReportScreen extends StatefulWidget {
  const PersonReportScreen({
    super.key,
    required this.workerId,
    required this.name,
    required this.month,
    this.payroll,
    this.history,
    this.teams = const [],
    this.shifts = const [],
  });

  final int workerId;
  final String name;

  /// دوایین مانگ
  final DateTime month;
  final Future<List<PayrollRow>> Function(DateTime month)? payroll;
  final Future<List<StoreMove>> Function()? history;
  final List<AttTeam> teams;
  final List<AttShift> shifts;

  @override
  State<PersonReportScreen> createState() => _PersonReportScreenState();
}

class _PersonReportScreenState extends State<PersonReportScreen> {
  List<(DateTime, PayrollRow?)>? _months;
  List<StoreMove>? _moves;
  Object? _err;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final ms = [
      for (var i = 11; i >= 0; i--)
        DateTime(widget.month.year, widget.month.month - i),
    ];
    final pay = widget.payroll ?? AttendanceService.payroll;
    try {
      final rows = await Future.wait([
        for (final m in ms)
          pay(m)
              .then<List<PayrollRow>>((r) => r)
              .catchError((Object _) => const <PayrollRow>[]),
      ]);
      if (!mounted) return;
      setState(
        () => _months = [
          for (final (i, m) in ms.indexed)
            (
              m,
              // دوو شەفت و ئیشی شەفت ڕیزی جیایان هەیە: هەموویان کۆ دەکرێنەوە
              PayrollRow.combine([for (final r in rows[i]) if (r.workerId == widget.workerId) r]),
            ),
        ],
      );
    } catch (e) {
      if (mounted) setState(() => _err = e);
    }
    try {
      final h =
          await (widget.history ??
              () => StoreService.history(worker: widget.workerId))();
      if (mounted) setState(() => _moves = h);
    } catch (e) {
      debugPrint('⚠️ person moves: $e');
      if (mounted) setState(() => _moves = const []);
    }
  }

  @override
  Widget build(BuildContext context) {
    final months = _months;
    final have = [
      for (final (_, r) in months ?? const <(DateTime, PayrollRow?)>[]) ?r,
    ];
    num sum(num Function(PayrollRow) f) =>
        have.fold<num>(0, (a, r) => a + f(r));
    final last = have.isEmpty ? null : have.last;
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        backgroundColor: AppColors.wash,
        appBar: AppBar(
          titleSpacing: 0,
          title: Column(
            children: [
              Text(
                widget.name,
                style: const TextStyle(fontWeight: FontWeight.w900),
              ),
              Text(
                last == null
                    ? 'ڕاپۆرتی ١٢ مانگ'
                    : '${last.title.isEmpty ? jobNames[last.job] ?? last.job : last.title} • ڕاپۆرتی ١٢ مانگ',
                style: const TextStyle(
                  fontSize: AppText.xs,
                  color: Colors.white70,
                ),
              ),
            ],
          ),
          actions: [
            IconButton(
              key: const Key('person-profile'),
              tooltip: 'پڕۆفایل',
              icon: const Icon(Icons.account_circle_rounded),
              onPressed: () => Navigator.of(context).push(
                MaterialPageRoute(
                  builder: (_) => WorkerProfileScreen(
                    workerId: widget.workerId,
                    mode: ProfileMode.admin,
                    teams: widget.teams,
                    shifts: widget.shifts,
                  ),
                ),
              ),
            ),
          ],
        ),
        body: _err != null
            ? attErrorView('نەتوانرا بار بکرێت', () {
                setState(() => _err = null);
                _load();
              })
            : months == null
            ? const Center(child: CircularProgressIndicator())
            : ListView(
                key: const Key('person-report'),
                padding: const EdgeInsets.all(14),
                children: [
                  Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 900),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Wrap(
                            spacing: 10,
                            runSpacing: 10,
                            children: [
                              _stat(
                                'ڕۆژی کار',
                                AttendanceService.money(sum((r) => r.workDays)),
                                AppColors.present,
                              ),
                              _stat(
                                'غیاب',
                                '${sum((r) => r.daysAbsent)} ڕۆژ',
                                attRed,
                              ),
                              _stat(
                                'مۆڵەت',
                                '${sum((r) => r.daysLeave)} ڕۆژ',
                                AppColors.warn,
                              ),
                              _stat(
                                'لێبڕین',
                                '${AttendanceService.money(sum((r) => r.deductions))} د.',
                                attRed,
                              ),
                              _stat(
                                'ئیزافی',
                                '${AttendanceService.money(sum((r) => r.overtime))} د.',
                                AppColors.brand,
                              ),
                              _stat(
                                'کۆی مووچە',
                                '${AttendanceService.money(sum((r) => r.net))} د.',
                                AppColors.brandDeep,
                              ),
                            ],
                          ),
                          const SizedBox(height: 14),
                          _card('ڕۆژی کار بەپێی مانگ', _chart(months)),
                          _card('مانگ بە مانگ', _table(months)),
                          _card('کەرەستەی وەرگیراو', _movesList()),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
      ),
    );
  }

  Widget _stat(String label, String value, Color color) => Container(
    width: 140,
    padding: const EdgeInsets.all(12),
    decoration: BoxDecoration(
      color: AppColors.surface,
      borderRadius: BorderRadius.circular(AppRadius.lg),
      border: Border.all(color: AppColors.line),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: TextStyle(color: AppColors.muted, fontSize: AppText.sm),
        ),
        const SizedBox(height: 4),
        FittedBox(
          fit: BoxFit.scaleDown,
          alignment: AlignmentDirectional.centerStart,
          child: Text(
            value,
            maxLines: 1,
            style: TextStyle(
              color: AppColors.fg(color),
              fontWeight: FontWeight.w900,
              fontSize: AppText.lg,
            ),
          ),
        ),
      ],
    ),
  );

  Widget _card(String title, Widget child) => Container(
    margin: const EdgeInsets.only(bottom: 12),
    padding: const EdgeInsets.all(14),
    decoration: BoxDecoration(
      color: AppColors.surface,
      borderRadius: BorderRadius.circular(AppRadius.lg),
      border: Border.all(color: AppColors.line),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          title,
          style: const TextStyle(
            fontWeight: FontWeight.w900,
            fontSize: AppText.md,
          ),
        ),
        const SizedBox(height: 12),
        child,
      ],
    ),
  );

  Widget _chart(List<(DateTime, PayrollRow?)> months) => SizedBox(
    key: const Key('person-chart'),
    height: 150,
    child: LayoutBuilder(builder: (_, box) => Row(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        for (final (m, r) in months)
          Expanded(
            child: Tooltip(
              message: '${kuMonths[m.month - 1]}: ${r?.workDays ?? 0} ڕۆژ',
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 3),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    FittedBox(
                      child: Text(
                        '${r?.workDays ?? '—'}',
                        style: const TextStyle(fontSize: AppText.xs),
                      ),
                    ),
                    const SizedBox(height: 2),
                    Flexible(
                      child: FractionallySizedBox(
                        heightFactor: ((r?.workDays ?? 0) / 30)
                            .clamp(.02, 1)
                            .toDouble(),
                        child: Container(
                          decoration: BoxDecoration(
                            color: r == null
                                ? AppColors.line
                                : r.daysAbsent > 3
                                ? attRed
                                : AppColors.present,
                            borderRadius: const BorderRadius.vertical(
                              top: Radius.circular(4),
                            ),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 4),
                    SizedBox(
                      height: 16,
                      child: FittedBox(
                        child: Text(
                          // ستوونی تەسک: ژمارەی مانگ (ناوەکە لە tooltip دایە)
                          box.maxWidth / months.length < 48 ? '${m.month}' : kuMonths[m.month - 1],
                          style: TextStyle(
                            fontSize: AppText.xs,
                            color: AppColors.muted,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
      ],
    )),
  );

  Widget _table(List<(DateTime, PayrollRow?)> months) {
    final rows = [
      for (final (m, r) in months.reversed)
        if (r != null) (m, r),
    ];
    if (rows.isEmpty) {
      return Text(
        'هیچ مووچەیەک تۆمار نەکراوە',
        style: TextStyle(color: AppColors.muted),
      );
    }
    const h = TextStyle(fontWeight: FontWeight.w800, fontSize: AppText.sm);
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: DataTable(
        headingRowHeight: 36,
        dataRowMinHeight: 34,
        dataRowMaxHeight: 40,
        columnSpacing: 22,
        columns: const [
          DataColumn(label: Text('مانگ', style: h)),
          DataColumn(label: Text('کار', style: h), numeric: true),
          DataColumn(label: Text('غیاب', style: h), numeric: true),
          DataColumn(label: Text('مۆڵەت', style: h), numeric: true),
          DataColumn(label: Text('لێبڕین', style: h), numeric: true),
          DataColumn(label: Text('ئیزافی', style: h), numeric: true),
          DataColumn(label: Text('مووچە', style: h), numeric: true),
        ],
        rows: [
          for (final (m, r) in rows)
            DataRow(
              cells: [
                DataCell(Text('${kuMonths[m.month - 1]} ${m.year}')),
                DataCell(Text('${r.workDays}')),
                DataCell(
                  Text(
                    '${r.daysAbsent}',
                    style: TextStyle(color: r.daysAbsent > 0 ? attRed : null),
                  ),
                ),
                DataCell(Text('${r.daysLeave}')),
                DataCell(Text(AttendanceService.money(r.deductions))),
                DataCell(Text(AttendanceService.money(r.overtime))),
                DataCell(
                  Text(
                    AttendanceService.money(r.net),
                    style: const TextStyle(fontWeight: FontWeight.w800),
                  ),
                ),
              ],
            ),
        ],
      ),
    );
  }

  Widget _movesList() {
    final m = _moves;
    if (m == null) {
      return const Center(child: CircularProgressIndicator(strokeWidth: 2.5));
    }
    final out = m.where((x) => x.kind == 'out' || x.kind == 'return').toList();
    if (out.isEmpty) {
      return Text(
        'هیچ کەرەستەیەکی وەرنەگرتووە',
        style: TextStyle(color: AppColors.muted),
      );
    }
    return Column(
      children: [
        for (final x in out.take(30))
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 5),
            child: Row(
              children: [
                Icon(
                  x.kind == 'return'
                      ? Icons.assignment_return_rounded
                      : Icons.outbox_rounded,
                  size: 20,
                  color: x.kind == 'return'
                      ? AppColors.present
                      : AppColors.brand,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    '${x.item}${x.note.isEmpty ? '' : ' • ${x.note}'}',
                  ),
                ),
                Text(
                  '${x.kind == 'return' ? '+' : ''}${AttendanceService.money(x.qty)} ${x.unit}',
                  style: const TextStyle(fontWeight: FontWeight.w800),
                ),
                const SizedBox(width: 10),
                Text(
                  '${x.at.year}/${x.at.month}/${x.at.day}',
                  style: TextStyle(
                    color: AppColors.muted,
                    fontSize: AppText.sm,
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }
}
