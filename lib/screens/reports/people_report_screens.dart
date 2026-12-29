// lib/screens/reports/people_report_screens.dart
//
// ✅ ڕاپۆرتی ئامادەبوون • 💸 لێبڕین و ئیزافی • 👥 کارمەندان • 🚛 جووڵەی ئۆتۆمبێل
import 'package:flutter/material.dart';

import '../../services/attendance_service.dart' show leaveKinds;
import '../../services/features.dart';
import '../../services/hub_pdf.dart';
import '../../services/people_reports.dart';
import '../../services/store_report.dart' show ReportRange;
import '../../services/store_service.dart' show storeQty;
import '../../services/vehicle_swap_service.dart' show swapReasons;
import '../../theme.dart';
import '../attendance_widgets.dart';
import 'report_kit.dart';
import 'report_page.dart';

String _pct(double? r) => r == null ? '—' : '${(r * 100).round()}٪';
String _dm(DateTime d) => '${d.day}/${d.month}/${d.year}';
String _money(num v) => '${storeQty(v.round())} د.';
double _share(num v, num max) => max <= 0 ? 0 : (v / max).toDouble();
Color _rateColor(double? r) => r == null
    ? AppColors.muted
    : r >= .9
    ? AppColors.present
    : r >= .75
    ? AppColors.warn
    : AppColors.absent;

/// جیاوازی بە خاڵی سەدی (نەک ٪ لە ٪)
({String text, Color color, IconData? icon}) _points(double? now, double? prev, String label) {
  if (now == null) return (text: 'هیچ تۆمارێک نییە', color: Colors.white60, icon: null);
  if (prev == null) return (text: '$label تۆمار نییە', color: Colors.white60, icon: null);
  final p = ((now - prev) * 100).round();
  if (p == 0) return (text: 'وەک $label', color: Colors.white70, icon: Icons.trending_flat_rounded);
  return (
    text: '${p.abs()} خاڵ ${p > 0 ? 'باشتر' : 'خراپتر'} لە $label',
    color: p > 0 ? const Color(0xFF9FE3B9) : const Color(0xFFFFC98B),
    icon: p > 0 ? Icons.trending_up_rounded : Icons.trending_down_rounded,
  );
}

/// کرتە لە ناوی کەسێک ← ڕاپۆرتی خۆی
typedef OpenPerson = void Function(int id, String name);

// ═════════════════════════ ئامادەبوون ═════════════════════════

class AttendanceReportScreen extends StatelessWidget {
  const AttendanceReportScreen({super.key, this.initial, this.onPerson, this.onSupervisors});
  final ReportRange? initial;
  final OpenPerson? onPerson;

  /// کردنەوەی ڕاپۆرتی چاودێران (ناردنی لیست لە کاتی خۆیدا)
  final VoidCallback? onSupervisors;

  /// لە شەممەوە، وەک هەفتەی کار
  static const _week = [(6, 'شەممە'), (7, 'یەکشەممە'), (1, 'دووشەممە'), (2, 'سێشەممە'), (3, 'چوارشەممە'), (4, 'پێنجشەممە'), (5, 'هەینی')];

  @override
  Widget build(BuildContext context) => ReportPage<AttendanceReport>(
    title: 'ڕاپۆرتی ئامادەبوون',
    subtitle: 'ڕێژە، غیاب، مۆڵەت و بەکارهێنانی ئەپ',
    initial: initial,
    load: (r) => AttendanceReport.loader(r),
    left: (_, r) => _left(r),
    right: (_, r) => _right(r),
    doc: _doc,
  );

  List<Widget> _left(AttendanceReport r) => [
    ReportHero(
      key: const Key('att-hero'),
      label: 'ڕێژەی ئامادەبوون',
      value: r.rate == null ? '—' : '${(r.rate! * 100).round()}',
      unit: r.rate == null ? '' : '٪',
      delta: _points(r.rate, r.prevRate, r.range.prevLabel),
      minis: [
        (Icons.how_to_reg_rounded, storeQty(r.present), 'ئامادە'),
        (Icons.event_busy_rounded, storeQty(r.absent), 'غیاب'),
        (Icons.beach_access_rounded, storeQty(r.leaveDays), 'ڕۆژی مۆڵەت'),
        (Icons.groups_rounded, '${r.people}', 'کەس'),
      ],
      note: r.auto > 0 ? '${r.auto} لە غیابەکان خۆکارن: کەسەکە لە ئەپ دەستی بە کار نەکردووە' : null,
    ),
    if (r.noData > 0)
      ReportCard(
        key: const Key('att-nodata'),
        title: '${r.noData} شەفت بێ داتایە',
        icon: Icons.help_outline_rounded,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'نە چاودێر لیستی ناردووە و نە کەس لە ئەپ دەستی بە کار کردووە. لە ڕێژەکەدا هەژمار ناکرێن، '
              'بەڵام لە مووچەدا وەک غیاب ماون: لیستەکانیان بنێرن یان ڕاستیان بکەنەوە.',
              style: TextStyle(color: AppColors.muted, fontSize: AppText.sm),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final d in r.noDataDays.take(12)) _chip('${d.d.day}/${d.d.month} • ${d.team} • ${d.shift}'),
                if (r.noData > 12) _chip('+${r.noData - 12}'),
              ],
            ),
          ],
        ),
      ),
    ReportCard(
      key: const Key('att-chart'),
      title: r.range.monthly ? 'غیاب مانگ بە مانگ' : 'غیاب ڕۆژ بە ڕۆژ',
      icon: Icons.bar_chart_rounded,
      child: ReportBars(
        range: r.range,
        unit: 'غیاب',
        color: AppColors.absent,
        points: [for (final s in r.series) ReportPoint(s.d, s.absent)],
      ),
    ),
    ReportCard(
      key: const Key('att-teams'),
      title: 'تیم و شەفتەکان',
      icon: Icons.groups_rounded,
      child: r.teams.isEmpty
          ? const ReportEmpty('لەم ماوەیەدا هیچ تۆمارێک نییە')
          : Column(
              children: [
                for (final t in r.teams)
                  ReportMeter(
                    label: '${t.name} • ${t.shift}',
                    value: _pct(t.rate),
                    share: t.rate ?? 0,
                    color: _rateColor(t.rate),
                    sub: [
                      '${t.people} کەس',
                      '${t.absent} غیاب',
                      if (t.prevRate != null) 'پێشوو ${_pct(t.prevRate)}',
                      if (t.noData > 0) '${t.noData} شەفت بێ داتا',
                    ].join(' • '),
                  ),
              ],
            ),
    ),
    if (r.weekdays.isNotEmpty)
      ReportCard(
        key: const Key('att-week'),
        title: 'ڕۆژەکانی هەفتە',
        icon: Icons.calendar_view_week_rounded,
        child: Column(
          children: [
            for (final (d, name) in _week)
              for (final w in r.weekdays.where((w) => w.day == d))
                ReportMeter(
                  label: name,
                  value: _pct(presenceRate(w.present, w.absent)),
                  share: presenceRate(w.present, w.absent) ?? 0,
                  color: _rateColor(presenceRate(w.present, w.absent)),
                  sub: '${w.absent} غیاب لە ${w.present + w.absent}',
                ),
          ],
        ),
      ),
  ];

  static Widget _chip(String t) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
    decoration: BoxDecoration(color: AppColors.wash, borderRadius: BorderRadius.circular(AppRadius.sm)),
    child: Text(t, style: const TextStyle(fontSize: AppText.xs, fontWeight: FontWeight.w700)),
  );

  List<Widget> _right(AttendanceReport r) {
    final away = r.absentees, leave = r.onLeave, perfect = r.perfect;
    final maxA = away.isEmpty ? 0 : away.first.absent;
    int a(String k) => r.app[k] ?? 0;
    return [
      ReportLists(
        lists: [
          ReportList('غیاب', Icons.event_busy_rounded, away.length, (i) => '${away[i].name} ${away[i].team}', (i) {
            final w = away[i];
            return ReportRank(
              rank: i + 1,
              title: w.name,
              sub: '${w.team} • ${jobNames[w.job] ?? w.job}${w.last == null ? '' : ' • دوایین: ${w.last!.day}/${w.last!.month}'}',
              value: '${w.absent} غیاب',
              share: _share(w.absent, maxA),
              color: AppColors.absent,
              chips: [
                ('ئامادەبوون ${_pct(w.rate)}', _rateColor(w.rate)),
                if (w.auto > 0) ('${w.auto} خۆکار', AppColors.muted),
                if (w.leave > 0) ('${w.leave} ڕۆژ مۆڵەت', AppColors.leave),
              ],
              onTap: onPerson == null ? null : () => onPerson!(w.id, w.name),
            );
          }, 'هیچ غیابێک نییە'),
          ReportList('مۆڵەت', Icons.beach_access_rounded, leave.length, (i) => '${leave[i].name} ${leave[i].team}', (i) {
            final w = leave[i];
            return ReportRank(
              rank: i + 1,
              title: w.name,
              sub: w.team,
              value: '${w.leave} ڕۆژ',
              share: _share(w.leave, leave.first.leave),
              color: AppColors.leave,
              onTap: onPerson == null ? null : () => onPerson!(w.id, w.name),
            );
          }, 'کەس مۆڵەتی نەبووە'),
          ReportList('بێ غیاب', Icons.emoji_events_rounded, perfect.length, (i) => '${perfect[i].name} ${perfect[i].team}', (i) {
            final w = perfect[i];
            return ReportRank(
              rank: i + 1,
              title: w.name,
              sub: '${w.team} • ${jobNames[w.job] ?? w.job}',
              value: '${w.present} ئامادە',
              share: _share(w.present, perfect.first.present),
              color: AppColors.present,
              onTap: onPerson == null ? null : () => onPerson!(w.id, w.name),
            );
          }, 'هێشتا کەس نییە'),
        ],
      ),
      if (r.leaves.isNotEmpty)
        ReportCard(
          key: const Key('att-leaves'),
          title: 'جۆری مۆڵەت',
          icon: Icons.beach_access_rounded,
          child: ReportFacts([
            for (final l in r.leaves) (leaveKinds[l.kind] ?? l.kind, '${l.days} ڕۆژ • ${l.people} کەس', null),
          ]),
        ),
      ReportCard(
        key: const Key('att-app'),
        title: 'بەکارهێنانی ئەپ',
        icon: Icons.phone_android_rounded,
        child: ReportFacts([
          ('ئەکاونتیان هەیە', '${a('accounts')} لە ${a('staff')}', null),
          ('لە ئەپ دەستیان بە کار کردووە', '${a('people')} کەس • ${a('sessions')} جار', null),
          if (!FeatureService.current.value.lateIsAbsent)
            ('زیاتر لە 15 خولەک درەنگ', '${a('late')} جار', a('late') > 0 ? AppColors.warn : null),
          ('پێش کات ڕۆیشتوون', '${a('early')} جار', a('early') > 0 ? AppColors.warn : null),
          ('GPS ـی ساختە', '${a('mocked')} جار', a('mocked') > 0 ? AppColors.absent : null),
          ('پشکنینی وەڵامنەدراو', '${a('missed')} لە ${a('checks')}', a('missed') > 0 ? AppColors.absent : null),
        ]),
      ),
      if (onSupervisors != null)
        ReportCard(
          title: 'ناردنی لیست لەلایەن چاودێران',
          icon: Icons.assignment_ind_rounded,
          child: OutlinedButton.icon(
            key: const Key('att-supervisors'),
            onPressed: onSupervisors,
            icon: const Icon(Icons.schedule_send_rounded),
            label: const Text('کێ لە کاتی خۆیدا ناردوویەتی'),
          ),
        ),
    ];
  }

  ReportDoc _doc(AttendanceReport r) => ReportDoc(
    kpis: [
      HubPdfKpi('ڕێژەی ئامادەبوون', _pct(r.rate), _points(r.rate, r.prevRate, r.range.prevLabel).text),
      HubPdfKpi('ئامادە', storeQty(r.present)),
      HubPdfKpi('غیاب', storeQty(r.absent), r.auto > 0 ? '${r.auto} خۆکار' : ''),
      HubPdfKpi('ڕۆژی مۆڵەت', '${r.leaveDays}'),
    ],
    attention: [
      if (r.noData > 0) '${r.noData} شەفت بێ داتایە: لیست نەنێردراوە و لە ڕێژەدا هەژمار نەکراوە',
      if ((r.app['mocked'] ?? 0) > 0) '${r.app['mocked']} جار GPS ـی ساختە بەکارهاتووە',
    ],
    tables: [
      HubPdfTable('تیم و شەفتەکان', const ['تیم', 'شەفت', 'کەس', 'ئامادە', 'غیاب', 'ڕێژە', 'پێشوو', 'بێ داتا'], [
        for (final t in r.teams)
          [t.name, t.shift, '${t.people}', '${t.present}', '${t.absent}', _pct(t.rate), _pct(t.prevRate), '${t.noData}'],
      ]),
      HubPdfTable('کارمەندان', const ['ناو', 'تیم', 'کار', 'ئامادە', 'غیاب', 'خۆکار', 'مۆڵەت', 'ڕێژە'], [
        for (final w in r.workers)
          [w.name, w.team, jobNames[w.job] ?? w.job, '${w.present}', '${w.absent}', '${w.auto}', '${w.leave}', _pct(w.rate)],
      ]),
      HubPdfTable('شەفتە بێ داتاکان', const ['بەروار', 'تیم', 'شەفت'], [
        for (final d in r.noDataDays) [_dm(d.d), d.team, d.shift],
      ]),
    ],
  );
}

// ═════════════════════════ لێبڕین و ئیزافی ═════════════════════════

class AdjustReportScreen extends StatelessWidget {
  const AdjustReportScreen({super.key, this.initial, this.onPerson});
  final ReportRange? initial;
  final OpenPerson? onPerson;

  @override
  Widget build(BuildContext context) => ReportPage<AdjustReport>(
    title: 'ڕاپۆرتی لێبڕین و ئیزافی',
    subtitle: 'هۆکار، تیم، کێ داویەتی و بۆ کێ',
    initial: initial,
    load: (r) => AdjustReport.loader(r),
    left: (_, r) => _left(r),
    right: (_, r) => [_lists(r)],
    doc: _doc,
  );

  List<Widget> _left(AdjustReport r) => [
    ReportHero(
      key: const Key('adj-hero'),
      label: 'کۆی لێبڕین',
      value: storeQty(r.deduction.round()),
      unit: 'دینار',
      delta: reportDelta(r.deduction, r.prevDeduction, r.range.prevLabel),
      minis: [
        (Icons.money_off_rounded, '${r.deductions}', 'لێبڕین'),
        (Icons.person_rounded, '${r.deductionPeople}', 'کەس'),
        (Icons.more_time_rounded, '${r.overtimes}', 'ئیزافی'),
        (Icons.hourglass_top_rounded, '${r.pending}', 'چاوەڕوان'),
      ],
      note: 'ئیزافی: ${_money(r.overtime)}${r.overtimeDays > 0 ? ' + ${storeQty(r.overtimeDays)} ڕۆژ' : ''}',
    ),
    ReportCard(
      title: r.range.monthly ? 'لێبڕین مانگ بە مانگ' : 'لێبڕین ڕۆژ بە ڕۆژ',
      icon: Icons.bar_chart_rounded,
      child: ReportBars(
        range: r.range,
        unit: 'دینار',
        color: AppColors.absent,
        points: [for (final s in r.series) ReportPoint(s.d, s.deduction)],
      ),
    ),
    for (final ded in const [true, false])
      if (r.reasons.any((x) => x.deduction == ded))
        ReportCard(
          key: Key('adj-reasons-$ded'),
          title: ded ? 'هۆکاری لێبڕین' : 'هۆکاری ئیزافی',
          icon: ded ? Icons.gavel_rounded : Icons.more_time_rounded,
          child: _meters([
            for (final x in r.reasons.where((x) => x.deduction == ded).take(10)) (x.why, x.sum, '${x.n} جار'),
          ], ded ? AppColors.absent : AppColors.present),
        ),
    if (r.teams.any((t) => t.deduction > 0))
      ReportCard(
        title: 'لێبڕین بەپێی تیم',
        icon: Icons.groups_rounded,
        child: _meters([
          for (final t in r.teams) (t.name, t.deduction, 'ئیزافی ${_money(t.overtime)}'),
        ], AppColors.warn),
      ),
  ];

  Widget _meters(List<(String, num, String)> l, Color c) {
    final max = l.fold<num>(0, (a, x) => x.$2 > a ? x.$2 : a);
    return Column(
      children: [
        for (final (label, v, sub) in l)
          ReportMeter(label: label, value: _money(v), share: _share(v, max), color: c, sub: sub),
      ],
    );
  }

  Widget _lists(AdjustReport r) {
    final ded = [for (final p in r.people) if (p.deductions > 0) p];
    final ot = [for (final p in r.people) if (p.overtimes > 0) p]
      ..sort((a, b) {
        final c = b.overtime.compareTo(a.overtime);
        return c != 0 ? c : b.overtimeDays.compareTo(a.overtimeDays);
      });
    final maxG = r.givers.fold<int>(0, (a, g) => g.deductions + g.overtimes > a ? g.deductions + g.overtimes : a);
    return ReportLists(
      lists: [
        ReportList('لێبڕین', Icons.money_off_rounded, ded.length, (i) => '${ded[i].name} ${ded[i].team}', (i) {
          final p = ded[i];
          return ReportRank(
            rank: i + 1,
            title: p.name,
            sub: '${p.team} • ${p.deductions} جار',
            value: _money(p.deduction),
            share: _share(p.deduction, ded.first.deduction),
            color: AppColors.absent,
            onTap: onPerson == null ? null : () => onPerson!(p.id, p.name),
          );
        }, 'هیچ لێبڕینێک نییە'),
        ReportList('ئیزافی', Icons.more_time_rounded, ot.length, (i) => '${ot[i].name} ${ot[i].team}', (i) {
          final p = ot[i];
          return ReportRank(
            rank: i + 1,
            title: p.name,
            sub: '${p.team} • ${p.overtimes} جار',
            value: [
              if (p.overtime > 0) _money(p.overtime),
              if (p.overtimeDays > 0) '${storeQty(p.overtimeDays)} ڕۆژ',
            ].join(' + '),
            share: _share(p.overtime, ot.first.overtime),
            color: AppColors.present,
            onTap: onPerson == null ? null : () => onPerson!(p.id, p.name),
          );
        }, 'هیچ ئیزافییەک نییە'),
        ReportList('کێ داویەتی', Icons.assignment_ind_rounded, r.givers.length, (i) => r.givers[i].name, (i) {
          final g = r.givers[i];
          return ReportRank(
            rank: i + 1,
            title: g.name,
            sub: 'بڕی لێبڕین: ${_money(g.sum)}',
            value: '${g.deductions + g.overtimes} تۆمار',
            share: _share(g.deductions + g.overtimes, maxG),
            color: AppColors.brand,
            chips: [('${g.deductions} لێبڕین', AppColors.absent), ('${g.overtimes} ئیزافی', AppColors.present)],
          );
        }, 'هیچ تۆمارێک نییە'),
      ],
    );
  }

  ReportDoc _doc(AdjustReport r) => ReportDoc(
    kpis: [
      HubPdfKpi('کۆی لێبڕین', _money(r.deduction), reportDelta(r.deduction, r.prevDeduction, r.range.prevLabel).text),
      HubPdfKpi('ژمارەی لێبڕین', '${r.deductions}', '${r.deductionPeople} کەس'),
      HubPdfKpi('کۆی ئیزافی', _money(r.overtime), reportDelta(r.overtime, r.prevOvertime, r.range.prevLabel).text),
      HubPdfKpi('ڕۆژی ئیزافی', storeQty(r.overtimeDays), '${r.overtimePeople} کەس'),
    ],
    attention: [if (r.pending > 0) '${r.pending} تۆمار چاوەڕوانی پەسەندکردنن'],
    tables: [
      HubPdfTable('هۆکارەکان', const ['جۆر', 'هۆکار', 'جار', 'بڕ'], [
        for (final x in r.reasons) [x.deduction ? 'لێبڕین' : 'ئیزافی', x.why, '${x.n}', storeQty(x.sum.round())],
      ]),
      HubPdfTable('کارمەندان', const ['ناو', 'تیم', 'لێبڕین', 'جار', 'ئیزافی', 'ڕۆژی ئیزافی'], [
        for (final p in r.people)
          [
            p.name,
            p.team,
            storeQty(p.deduction.round()),
            '${p.deductions}',
            storeQty(p.overtime.round()),
            storeQty(p.overtimeDays),
          ],
      ]),
      HubPdfTable('کێ داویەتی', const ['ناو', 'لێبڕین', 'ئیزافی', 'بڕی لێبڕین'], [
        for (final g in r.givers) [g.name, '${g.deductions}', '${g.overtimes}', storeQty(g.sum.round())],
      ]),
    ],
  );
}

// ═════════════════════════ کارمەندان ═════════════════════════

class StaffReportScreen extends StatelessWidget {
  const StaffReportScreen({super.key, this.onPerson});
  final OpenPerson? onPerson;

  @override
  Widget build(BuildContext context) => ReportPage<StaffReport>(
    title: 'ڕاپۆرتی کارمەندان',
    subtitle: 'ژمارە، ئەکاونت و زانیاریی کەم',
    period: false,
    load: (_) => StaffReport.loader(),
    left: (_, r) => _left(r),
    right: (_, r) => [_lists(r)],
    doc: _doc,
  );

  List<(String, int)> _gaps(StaffReport r) => [
    ('ئەکاونتی ئەپ', r.count((x) => x.account)),
    ('ژمارەی مۆبایل', r.count((x) => x.phone || !x.hasPhone)),
    ('وێنە', r.count((x) => x.photo)),
    ('بەرواری دامەزراندن', r.count((x) => x.hired != null)),
    ('بەڵگەنامە', r.count((x) => x.docs > 0)),
  ];

  List<Widget> _left(StaffReport r) {
    final n = r.rows.length;
    Widget group(String title, IconData icon, Map<String, int> m) {
      final l = m.entries.toList()..sort((a, b) => b.value.compareTo(a.value));
      return ReportCard(
        title: title,
        icon: icon,
        child: Column(
          children: [
            for (final e in l)
              ReportMeter(label: e.key, value: '${e.value} کەس', share: _share(e.value, n), color: AppColors.brand),
          ],
        ),
      );
    }

    return [
      ReportHero(
        key: const Key('staff-hero'),
        label: 'کارمەندی چالاک',
        value: '$n',
        unit: 'کەس',
        delta: (
          text: 'زانیاری ${_pct(r.complete)} تەواوە',
          color: r.complete >= .8 ? const Color(0xFF9FE3B9) : const Color(0xFFFFC98B),
          icon: Icons.fact_check_rounded,
        ),
        minis: [
          for (final (k, icon) in const [
            ('worker', Icons.cleaning_services_rounded),
            ('driver', Icons.local_shipping_rounded),
            ('supervisor', Icons.verified_user_rounded),
            ('staff', Icons.badge_rounded),
          ])
            (icon, '${r.count((x) => x.job == k)}', jobNames[k]!),
        ],
        note: [
          if (r.count((x) => x.foreign) > 0) '${r.count((x) => x.foreign)} کەسی بیانی',
          if (r.removed > 0) '${r.removed} کەس لابراون',
        ].join(' • '),
      ),
      ReportCard(
        key: const Key('staff-gaps'),
        title: 'تەواویی زانیاری',
        icon: Icons.fact_check_rounded,
        child: Column(
          children: [
            for (final (label, have) in _gaps(r))
              ReportMeter(
                label: label,
                value: _pct(n == 0 ? null : have / n),
                share: _share(have, n),
                color: _rateColor(n == 0 ? null : have / n),
                sub: have == n ? 'هەمووی هەیە' : '${n - have} کەس نییەتی',
              ),
          ],
        ),
      ),
      group('بەپێی تیم', Icons.groups_rounded, r.by((x) => x.team)),
    ];
  }

  Widget _lists(StaffReport r) {
    final gaps = [for (final x in r.rows) if (x.missing.isNotEmpty) x]
      ..sort((a, b) => b.missing.length.compareTo(a.missing.length));
    final noAcc = [for (final x in r.rows) if (!x.account) x];
    final unseen = [for (final x in r.rows) if (x.account && x.seen == null) x];
    final items = [for (final x in r.rows) if (x.items > 0) x]..sort((a, b) => b.items.compareTo(a.items));
    Widget row(int i, StaffRow x, String value, double share, Color c, [List<(String, Color)> chips = const []]) => ReportRank(
      rank: i + 1,
      title: x.name,
      sub: '${x.team} • ${jobNames[x.job] ?? x.job}',
      value: value,
      share: share,
      color: c,
      chips: chips,
      onTap: onPerson == null ? null : () => onPerson!(x.id, x.name),
    );
    String s(StaffRow x) => '${x.name} ${x.team}';
    return ReportLists(
      lists: [
        ReportList('زانیاریی کەم', Icons.rule_rounded, gaps.length, (i) => s(gaps[i]), (i) {
          final x = gaps[i];
          return row(i, x, '${x.missing.length} کەمە', x.missing.length / 4, AppColors.warn, [
            for (final m in x.missing) (m, AppColors.warn),
          ]);
        }, 'زانیاریی هەمووان تەواوە'),
        ReportList('بێ ئەکاونت', Icons.no_accounts_rounded, noAcc.length, (i) => s(noAcc[i]),
            (i) => row(i, noAcc[i], noAcc[i].hasPhone ? 'بێ ئەکاونت' : 'مۆبایلی نییە', 1, AppColors.absent),
            'هەمووان ئەکاونتیان هەیە'),
        ReportList('ئەپی نەکردووەتەوە', Icons.phonelink_off_rounded, unseen.length, (i) => s(unseen[i]),
            (i) => row(i, unseen[i], 'هیچ جار', 1, AppColors.muted), 'هەمووان ئەپیان بەکارهێناوە'),
        ReportList('کەرەستەی لایە', Icons.inventory_2_rounded, items.length, (i) => s(items[i]),
            (i) => row(i, items[i], '${items[i].items} جۆر', _share(items[i].items, items.first.items), AppColors.brand),
            'هێشتا هیچ کەرەستەیەک نەدراوە'),
      ],
    );
  }

  ReportDoc _doc(StaffReport r) => ReportDoc(
    kpis: [
      HubPdfKpi('کارمەند', '${r.rows.length}'),
      for (final k in jobNames.keys) HubPdfKpi(jobNames[k]!, '${r.count((x) => x.job == k)}'),
      HubPdfKpi('تەواویی زانیاری', _pct(r.complete)),
    ],
    attention: [
      for (final (label, have) in _gaps(r))
        if (have < r.rows.length) '$label: ${r.rows.length - have} کەس نییەتی',
    ],
    tables: [
      HubPdfTable('کارمەندان', const ['ناو', 'تیم', 'کار', 'ئەکاونت', 'بەکارهێنانی ئەپ', 'زانیاریی کەم'], [
        for (final x in r.rows)
          [
            x.name,
            x.team,
            jobNames[x.job] ?? x.job,
            x.account ? 'هەیە' : 'نییە',
            x.seen == null ? '—' : _dm(x.seen!),
            x.missing.isEmpty ? 'تەواوە' : x.missing.join('، '),
          ],
      ]),
    ],
  );
}

// ═════════════════════════ جووڵەی ئۆتۆمبێل ═════════════════════════

class FleetReportScreen extends StatelessWidget {
  const FleetReportScreen({super.key, this.initial});
  final ReportRange? initial;

  @override
  Widget build(BuildContext context) => ReportPage<FleetReport>(
    title: 'ڕاپۆرتی جووڵەی ئۆتۆمبێل',
    subtitle: 'کیلۆمەتر، ڕۆژی کار، وەستان و گۆڕین',
    initial: initial,
    load: (r) => FleetReport.loader(r),
    left: (_, r) => _left(r),
    right: (_, r) => [_lists(r)],
    doc: _doc,
  );

  List<Widget> _left(FleetReport r) => [
    ReportHero(
      key: const Key('fleet-hero'),
      label: 'کۆی ڕێگای بڕاو',
      value: storeQty(r.km.round()),
      unit: 'کم',
      delta: reportDelta(r.km, r.prevKm, r.range.prevLabel, upIsBad: false),
      minis: [
        (Icons.local_shipping_rounded, '${r.moved.length}/${r.vehicles.length}', 'جووڵاوە'),
        (Icons.route_rounded, '${r.trips}', 'گەشت'),
        (Icons.car_crash_rounded, '${r.downDays}', 'ڕۆژی وەستان'),
        (Icons.swap_horiz_rounded, '${r.swaps.fold<int>(0, (a, s) => a + s.n)}', 'گۆڕین'),
      ],
      note: r.vehicles.any((v) => v.stopped) ? 'ئێستا وەستاوە: ${r.vehicles.where((v) => v.stopped).map((v) => v.name).join('، ')}' : null,
    ),
    ReportCard(
      title: r.range.monthly ? 'کیلۆمەتر مانگ بە مانگ' : 'کیلۆمەتر ڕۆژ بە ڕۆژ',
      icon: Icons.bar_chart_rounded,
      child: ReportBars(
        range: r.range,
        unit: 'کم',
        points: [for (final s in r.series) ReportPoint(s.d, s.km.round())],
      ),
    ),
    if (r.swaps.isNotEmpty)
      ReportCard(
        title: 'هۆکاری گۆڕینی ئۆتۆمبێل',
        icon: Icons.swap_horiz_rounded,
        child: ReportFacts([for (final s in r.swaps) (swapReasons[s.reason] ?? s.reason, '${s.n} جار', null)]),
      ),
  ];

  Widget _lists(FleetReport r) {
    final moved = r.moved, down = r.down, idle = r.idle, stops = r.stops;
    String s(FleetRow v) => '${v.label} ${v.driver ?? ''}';
    String sub(FleetRow v) => [
      v.driver ?? 'شۆفێر نییە',
      if (v.days > 0) '${v.days} ڕۆژ کار',
      if (v.trips > 0) '${v.trips} گەشت',
    ].join(' • ');
    return ReportLists(
      hint: 'گەڕان: کۆدی ئۆتۆمبێل یان ناوی شۆفێر',
      lists: [
        ReportList('کیلۆمەتر', Icons.speed_rounded, moved.length, (i) => s(moved[i]), (i) {
          final v = moved[i];
          return ReportRank(
            rank: i + 1,
            title: v.label,
            sub: sub(v),
            value: '${storeQty(v.km.round())} کم',
            share: _share(v.km, moved.first.km),
            color: AppColors.brand,
            chips: [
              if (v.days > 0) ('${storeQty((v.km / v.days).round())} کم/ڕۆژ', AppColors.brand),
              if (v.down > 0) ('${v.down} ڕۆژ وەستاوە', AppColors.warn),
              if (v.swaps > 0) ('${v.swaps} جار گۆڕاوە', AppColors.muted),
            ],
          );
        }, 'لەم ماوەیەدا هیچ کیلۆمەترێک تۆمار نەکراوە'),
        ReportList('وەستان', Icons.car_crash_rounded, down.length, (i) => s(down[i]), (i) {
          final v = down[i];
          return ReportRank(
            rank: i + 1,
            title: v.label,
            sub: sub(v),
            value: '${v.down} ڕۆژ',
            share: _share(v.down, down.first.down),
            color: attRed,
            chips: [if (v.stopped) ('ئێستا وەستاوە', attRed)],
          );
        }, 'هیچ ئۆتۆمبێلێک نەوەستاوە'),
        ReportList('بێ جووڵە', Icons.do_not_disturb_on_outlined, idle.length, (i) => s(idle[i]), (i) {
          final v = idle[i];
          return ReportRank(rank: i + 1, title: v.label, sub: sub(v), value: '0 کم', share: 0, color: AppColors.muted);
        }, 'هەموو ئۆتۆمبێلەکان جووڵاون'),
        ReportList('مێژووی وەستان', Icons.history_rounded, stops.length, (i) => '${stops[i].vehicle} ${stops[i].note}', (i) {
          final x = stops[i];
          return ReportRank(
            rank: i + 1,
            title: x.vehicle,
            sub: x.note,
            value: '${x.from.day}/${x.from.month} – ${x.to == null ? 'ئێستا' : '${x.to!.day}/${x.to!.month}'}',
            share: x.to == null ? 1 : 0,
            color: x.to == null ? attRed : AppColors.muted,
          );
        }, 'هیچ وەستانێک تۆمار نەکراوە'),
      ],
    );
  }

  ReportDoc _doc(FleetReport r) => ReportDoc(
    kpis: [
      HubPdfKpi('کیلۆمەتر', storeQty(r.km.round()), reportDelta(r.km, r.prevKm, r.range.prevLabel).text),
      HubPdfKpi('ئۆتۆمبێلی جووڵاو', '${r.moved.length}', 'لە ${r.vehicles.length}'),
      HubPdfKpi('گەشت', '${r.trips}'),
      HubPdfKpi('ڕۆژی وەستان', '${r.downDays}'),
    ],
    attention: [
      for (final v in r.vehicles)
        if (v.stopped) '${v.label} ئێستا وەستاوە',
    ],
    tables: [
      HubPdfTable('ئۆتۆمبێلەکان', const ['ئۆتۆمبێل', 'شۆفێر', 'کم', 'ڕۆژی کار', 'گەشت', 'ڕۆژی وەستان', 'گۆڕین'], [
        for (final v in r.vehicles)
          [v.label, v.driver ?? '—', storeQty(v.km.round()), '${v.days}', '${v.trips}', '${v.down}', '${v.swaps}'],
      ]),
      HubPdfTable('مێژووی وەستان', const ['ئۆتۆمبێل', 'لە', 'تا', 'تێبینی'], [
        for (final x in r.stops) [x.vehicle, _dm(x.from), x.to == null ? 'ئێستا' : _dm(x.to!), x.note],
      ]),
    ],
  );
}
