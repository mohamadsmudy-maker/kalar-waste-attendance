// lib/screens/admin/control_tab.dart
//
// 🎛️ کۆنترۆڵی تەواو: هەموو تایبەتمەندییەک لێرە هەڵدەکرێت یان دەکوژێنرێتەوە.
// سێرڤەر خۆی ئەمانە جێبەجێ دەکات، بۆیە ئەپێکی کۆن یان دەستکاریکراو ناتوانێت
// تێیان بپەڕێنێت.
import '../help_screen.dart';
import 'dart:async';

import 'package:flutter/material.dart';

import 'package:file_selector/file_selector.dart';

import '../../services/admin_tools.dart';
import '../../services/push_service.dart';
import '../../services/attendance_service.dart';
import '../../services/backup_service.dart';
import '../../services/digits.dart';
import '../../services/duty_review.dart';
import '../../services/features.dart';
import '../../services/guides_pdf.dart';
import '../../services/ops_service.dart';
import '../attendance_widgets.dart';
import '../places/places_screen.dart';
import 'app_errors_screen.dart';
import 'audit_screen.dart';
import 'backup_screen.dart';
import 'readiness_screen.dart';
import '../../theme.dart';
import '../../widgets/even_grid.dart';
import '../../widgets/pro_frame.dart';
import '../../widgets/att_alert.dart';
import '../../widgets/pro_ui.dart';
import 'alert_switches.dart';

class ControlTab extends StatefulWidget {
  const ControlTab(
      {super.key, this.onOpen, this.teams = AttendanceService.teams, this.setTeamAuto = AttendanceService.setTeamAuto});

  /// بەشێک دەکاتەوە (بۆ نموونە لە «ئامادەبوونی خستنەکار» ەوە)
  final ValueChanged<String>? onOpen;

  /// تیمەکان و سویچی خۆکاریان (دەگۆڕدرێن بۆ تاقیکردنەوە)
  final Future<List<AttTeam>> Function() teams;
  final Future<void> Function(String key, bool on) setTeamAuto;

  @override
  State<ControlTab> createState() => _ControlTabState();
}

class _ControlTabState extends State<ControlTab> with AutomaticKeepAliveClientMixin {
  Map<String, dynamic>? _values;
  bool _saving = false;
  bool _dirty = false;
  bool _cleaning = false;

  @override
  bool get wantKeepAlive => true;

  // 🔔 پەڕەی هەر بەشێک کاتێک ڕێکخستن گۆڕا نوێ دەبێتەوە
  final _tick = ValueNotifier<int>(0);

  @override
  void setState(VoidCallback fn) {
    super.setState(fn);
    _tick.value++;
  }

  @override
  void dispose() {
    _tick.dispose();
    super.dispose();
  }

  /// جۆرە کوژێنراوەکانی ئاگادارکردنەوە لەم مۆبایلە (یەکسەر پاشەکەوت دەبێت، نەک بۆ هەمووان)
  Set<String>? _notifOff;

  @override
  void initState() {
    super.initState();
    _load();
    AdminAlerts.offGroups().then((o) {
      if (mounted) setState(() => _notifOff = o);
    }).catchError((Object _) {
      if (mounted) setState(() => _notifOff = <String>{});
    });
  }

  /// تیمەکان بۆ پایلۆتی قۆناغی ٢
  List<AttTeam>? _teams;
  final Set<String> _teamBusy = {};

  Future<void> _loadTeams() async {
    try {
      final t = await widget.teams();
      if (mounted) setState(() => _teams = t);
    } catch (e) {
      debugPrint('⚠️ teams: $e');
    }
  }

  /// 📱 چەند کەس ئێستا دەتوانن بە مۆبایل دەست پێ بکەن (null = نەزانرا: پرسیارەکە بێ ژمارە دەکرێت)
  Future<PhoneReady?> _ready([String? team]) async {
    try {
      return await DutyReviewApi.ready(team).timeout(const Duration(seconds: 8));
    } catch (e) {
      debugPrint('⚠️ phone ready: $e');
      return null;
    }
  }

  /// پرسیارێک پێش هەڵکردنی دەستپێکردنی کرێکار، لەگەڵ ژمارەی ئامادەکان ([others]: چی بەسەر ئەوانی تردا دێت)
  Future<bool> _askReady(String title, String text, String action, PhoneReady? r,
      {String others = 'ئەوانی تر هێشتا ئامادە نین'}) async {
    final missing = [
      if (r != null) ...[
        if (r.noPhone > 0) '${r.noPhone} بێ مۆبایل',
        if (r.noAccount > 0) '${r.noAccount} بێ ئەکاونت',
        if (r.noLogin > 0) '${r.noLogin} نەچوونەتە ژوورەوەی ئەپ',
        if (r.noPhoto > 0) '${r.noPhoto} بێ وێنەی سەرەکی',
        if (r.newPhone > 0) '${r.newPhone} چاوەڕێی ڕێگەپێدانی مۆبایلی نوێ',
      ],
    ];
    final few = r != null && r.ready * 2 < r.people;
    return await showDialog<bool>(
          context: context,
          builder: (ctx) => AttAlert(
            title: Text(title),
            content: SingleChildScrollView(
              child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Text(text),
                if (r != null && r.people > 0) ...[
                  const SizedBox(height: 14),
                  Container(
                    key: const Key('phone-ready'),
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: (few ? attOrange : attGreen).withValues(alpha: .1),
                      borderRadius: BorderRadius.circular(AppRadius.lg),
                    ),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                      Text('ئێستا ${r.ready} لە ${r.people} کەس ئامادەن',
                          style: TextStyle(fontWeight: FontWeight.w900, color: AppColors.fg(few ? attOrange : attGreen))),
                      const SizedBox(height: 8),
                      ProMeter(r.ready / r.people, color: few ? attOrange : attGreen, height: 6),
                      if (missing.isNotEmpty) ...[
                        const SizedBox(height: 8),
                        Text('$others: ${missing.join('، ')}.',
                            style: TextStyle(fontSize: AppText.sm, height: 1.55, color: AppColors.muted)),
                      ],
                    ]),
                  ),
                ],
              ]),
            ),
            actions: [
              TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('نا')),
              FilledButton(onPressed: () => Navigator.pop(ctx, true), child: Text(action)),
            ],
          ),
        ) ??
        false;
  }

  Future<void> _setTeamPhase(AttTeam t, bool on) async {
    if (on) {
      setState(() => _teamBusy.add(t.key));
      final r = await _ready(t.key);
      if (!mounted) return;
      setState(() => _teamBusy.remove(t.key));
      final ok = await _askReady(
          '«${t.name}» بچێتە قۆناغی 2؟',
          'کرێکار و شۆفێرەکانی ئەم تیمە لە ئەپەکەی خۆیانەوە «دەستپێکردنی کار» دادەگرن.',
          'چوونە قۆناغی 2',
          r);
      if (!ok || !mounted) return;
    }
    setState(() => _teamBusy.add(t.key));
    try {
      await AttendanceService.setTeamPhase2(t.key, on);
      await _loadTeams();
      if (mounted) attSnack(context, on ? '«${t.name}» چووە قۆناغی 2 ✅' : '«${t.name}» گەڕایەوە قۆناغی 1 ✅');
    } catch (e) {
      if (mounted) attSnack(context, friendlyError(e, 'پاشەکەوت نەکرا'), ok: false);
    } finally {
      if (mounted) setState(() => _teamBusy.remove(t.key));
    }
  }

  /// ئەوەی خۆکارە و دوگمەکە دانەگرێت چی بەسەردا دێت (بەپێی ڕێکخستنی پاشەکەوتکراو)
  static String get _missed {
    final f = FeatureService.current.value;
    return 'ئەگەر تا ${f.lateIsAbsent ? '${f.lateMinutes} خولەک دوای سەرەتای کار' : 'کۆتایی شەفت'} دایینەگرێت، '
        'خۆکار ئامادەنەبوو دەبێت و مووچەی ئەو ڕۆژەی پێ نادرێت.';
  }

  /// 📱 ئامادەبوونی خۆکار تەنها بۆ یەک تیم
  Future<void> _setTeamAuto(AttTeam t, bool on) async {
    if (on) {
      setState(() => _teamBusy.add(t.key));
      final r = await _ready(t.key);
      if (!mounted) return;
      setState(() => _teamBusy.remove(t.key));
      final ok = await _askReady(
          'ئامادەبوونی «${t.name}» خۆکار بێت؟',
          'لەم تیمەدا ئەوەی ئەپەکەی ئامادەیە، کاتێک دوگمەی «دەستپێکردنی کار» دادەگرێت ئامادە تۆمار دەکرێت. $_missed\n\n'
              'ئەمە لە شەفتی داهاتووەوە دەست پێدەکات.',
          'هەڵکردن',
          r,
          others: 'ئەوانی تر لە لیستی چاودێردا دەمێننەوە');
      if (!ok || !mounted) return;
    }
    setState(() => _teamBusy.add(t.key));
    try {
      await widget.setTeamAuto(t.key, on);
      await _loadTeams();
      if (mounted) {
        attSnack(context, on ? '«${t.name}»: ئامادەبوون خۆکارە ✅' : '«${t.name}»: چاودێر دووبارە هەمووان دەنێرێت ✅');
      }
    } catch (e) {
      if (mounted) attSnack(context, friendlyError(e, 'پاشەکەوت نەکرا'), ok: false);
    } finally {
      if (mounted) setState(() => _teamBusy.remove(t.key));
    }
  }

  Future<void> _load() async {
    unawaited(_loadTeams());
    final f = await FeatureService.load();
    if (mounted) {
      setState(() {
        _values = {...Features.defaults, ...f.values};
        _dirty = false;
      });
    }
  }

  Future<void> _save() async {
    final v = _values;
    if (v == null) return;
    setState(() => _saving = true);
    try {
      final r = await FeatureService.save(v);
      if (!mounted) return;
      attSnack(context, r == 'ok' ? 'پاشەکەوت کرا ✅ — بۆ هەمووان جێبەجێ دەبێت' : 'تەنها سەرپەرشتیار دەتوانێت', ok: r == 'ok');
      if (r == 'ok') {
        setState(() => _dirty = false);
        // غەرامەی غیابی ئەم مانگە بەپێی سویچ و بڕە نوێیەکە
        unawaited(FeatureService.refreshFines());
      }
    } catch (e) {
      debugPrint('⚠️ save features: $e');
      if (mounted) attSnack(context, friendlyError(e, 'پاشەکەوت نەکرا'), ok: false);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _cleanNow() async {
    setState(() => _cleaning = true);
    try {
      final n = await SelfieCleanup.run();
      if (mounted) attSnack(context, n == 0 ? 'هیچ سێلفییەکی کۆن نییە' : '$n سێلفی کۆن سڕایەوە ✅');
    } catch (e) {
      debugPrint('⚠️ cleanup: $e');
      if (mounted) attSnack(context, friendlyError(e), ok: false);
    } finally {
      if (mounted) setState(() => _cleaning = false);
    }
  }

  bool _publishing = false;

  /// سەرپەرشتیار: APK ـی نوێ بار دەکات؛ هەموو مۆبایلەکان لە کاتی کردنەوەدا ئاگادار دەبن
  Future<void> _publishApk() async {
    final file = await openFile(acceptedTypeGroups: const [
      XTypeGroup(label: 'APK', extensions: ['apk'], uniformTypeIdentifiers: ['com.android.package-archive']),
    ]);
    if (file == null || !mounted) return;
    final buildCtl = TextEditingController(text: '${UpdateService.buildFromName(file.name) ?? ''}');
    final notesCtl = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AttAlert(
        title: const Text('وەشانی نوێی ئەپ'),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          Text(file.name, style: const TextStyle(fontSize: AppText.sm)),
          const SizedBox(height: 8),
          TextField(
            controller: buildCtl,
            keyboardType: TextInputType.number,
            inputFormatters: wholeInput,
            decoration: const InputDecoration(labelText: 'ژمارەی وەشان (build)'),
          ),
          const SizedBox(height: 8),
          TextField(
            controller: notesCtl,
            maxLength: 300,
            decoration: const InputDecoration(labelText: 'چی گۆڕاوە؟ (بۆ کرێکاران دەردەکەوێت)'),
          ),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('پاشگەزبوونەوە')),
          FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('بارکردن')),
        ],
      ),
    );
    final build = parseWhole(buildCtl.text);
    if (ok != true || !mounted) return;
    if (build == null) return attSnack(context, 'ژمارەی وەشان (build) نەنووسراوە', ok: false);
    setState(() => _publishing = true);
    try {
      final r = await UpdateService.publish(await file.readAsBytes(), build, notes: notesCtl.text.trim());
      if (mounted) {
        attSnack(context, r == 'ok' ? 'بارکرا ✅ — مۆبایلەکان لە کاتی کردنەوەدا ئاگادار دەبن' : 'بار نەکرا ($r)', ok: r == 'ok');
      }
    } catch (e) {
      debugPrint('⚠️ publish apk: $e');
      if (mounted) {
        attSnack(context, '$e'.contains('maximum allowed size') || '$e'.contains('413')
            ? 'فایلەکە زۆر گەورەیە (Supabase تا 50 MB وەردەگرێت)'
            : friendlyError(e, 'بار نەکرا'), ok: false);
      }
    } finally {
      if (mounted) setState(() => _publishing = false);
    }
  }

  void _set(String key, Object value) => setState(() {
        _values![key] = value;
        _dirty = true;
      });

  Widget _switch(String key, String title, String subtitle, IconData icon, {bool enabled = true}) => ProSwitchTile(
        icon: icon,
        title: title,
        subtitle: subtitle,
        value: _values![key] == true,
        onChanged: enabled ? (v) => _set(key, v) : null,
      );

  /// ژمارەیەک کە سەر بە سویچی پێشووە: − ژمارە +
  Widget _number(String key, String title, String unit, int min, int max, {bool enabled = true, int step = 1}) {
    final v = (_values![key] as num?)?.toInt() ?? min;
    Widget btn(IconData icon, String tip, VoidCallback? on) => IconButton(
          tooltip: tip,
          visualDensity: VisualDensity.compact,
          color: AppColors.brand,
          onPressed: on,
          icon: Icon(icon, size: 20),
        );
    return Padding(
      padding: const EdgeInsetsDirectional.fromSTEB(64, 0, 8, 10),
      child: Opacity(
        opacity: enabled ? 1 : .5,
        child: Row(children: [
          Expanded(child: Text(title, style: const TextStyle(fontSize: AppText.sm, fontWeight: FontWeight.w700))),
          const SizedBox(width: 8),
          Container(
            decoration: BoxDecoration(
              color: AppColors.wash,
              borderRadius: BorderRadius.circular(AppRadius.md),
              border: Border.all(color: AppColors.line),
            ),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              btn(Icons.remove_rounded, 'کەمکردنەوە', !enabled || v <= min ? null : () => _set(key, (v - step).clamp(min, max))),
              ConstrainedBox(
                constraints: const BoxConstraints(minWidth: 74),
                child: Text('$v $unit',
                    textAlign: TextAlign.center, style: const TextStyle(fontSize: AppText.sm, fontWeight: FontWeight.w900)),
              ),
              btn(Icons.add_rounded, 'زیادکردن', !enabled || v >= max ? null : () => _set(key, (v + step).clamp(min, max))),
            ]),
          ),
        ]),
      ),
    );
  }

  /// 🚦 قۆناغی کار: ١ = تەنها چاودێر ئامادەنەبوون دەنێرێت، ٢ = کرێکاران خۆیان دوگمەی کار دادەگرن.
  /// یەکسەر پاشەکەوت دەکرێت (دوای پرسیار)، جیا لە سویچەکانی تر.
  bool _phaseSaving = false;

  Future<void> _setPhase(bool phase2) async {
    setState(() => _phaseSaving = true);
    final r = phase2 ? await _ready() : null;
    if (!mounted) return;
    setState(() => _phaseSaving = false);
    final ok = await _askReady(
        phase2 ? 'چوونە قۆناغی دووەم؟' : 'گەڕانەوە بۆ قۆناغی یەکەم؟',
        phase2
            ? 'کرێکار و شۆفێرەکان لە ئەپەکەی خۆیانەوە دوگمەی «دەستپێکردنی کار» دادەگرن '
                '(سێلفی، شوێن، پشکنین). چاودێر هێشتا ئامادەنەبوون دەنێرێت و ڕەنگی «هاتوو/نەهاتوو» دەبینێت.'
            : 'دوگمەی کار لە ئەپی کرێکاران لادەبرێت. تەنها چاودێر ئەوانەی نەهاتوون نیشانە دەکات و دەینێرێت.',
        phase2 ? 'چوونە قۆناغی دووەم' : 'گەڕانەوە بۆ قۆناغی یەکەم',
        r);
    if (!ok || !mounted) return;
    setState(() => _phaseSaving = true);
    try {
      final r = await FeatureService.save({'self_attendance': phase2});
      if (!mounted) return;
      if (r == 'ok') {
        setState(() => _values = {..._values!, 'self_attendance': phase2});
        attSnack(context, phase2 ? 'قۆناغی دووەم چالاک کرا ✅' : 'قۆناغی یەکەم چالاک کرا ✅');
      } else {
        attSnack(context, 'تەنها سەرپەرشتیار دەتوانێت', ok: false);
      }
    } catch (e) {
      if (mounted) attSnack(context, friendlyError(e, 'پاشەکەوت نەکرا'), ok: false);
    } finally {
      if (mounted) setState(() => _phaseSaving = false);
    }
  }

  /// 📱 قۆناغی ٢: ئامادەبوونی خۆکار بە دوگمەی کار
  bool _autoSaving = false;

  Future<void> _setPhoneAuto(bool on) async {
    setState(() => _autoSaving = true);
    final r = on ? await _ready() : null;
    if (!mounted) return;
    setState(() => _autoSaving = false);
    final ok = await _askReady(
        on ? 'ئامادەبوونی خۆکار بە دوگمەی کار؟' : 'گەڕانەوە بۆ ناردنی چاودێر؟',
        on
            ? 'ئەوەی ئەپەکەی ئامادەیە، کاتێک دوگمەی «دەستپێکردنی کار» دادەگرێت ئامادە تۆمار دەکرێت. '
                '$_missed\n\n'
                'هەموو کەسی تر وەک ئێستا بە لیستی چاودێر دەنێردرێت. ئەمە لە شەفتی داهاتووەوە دەست پێدەکات.'
            : 'چاودێر دووبارە ئامادەبوونی هەمووان دەنێرێت، و کەس خۆکار ئامادەنەبوو نابێت.',
        on ? 'هەڵکردن' : 'گەڕانەوە',
        r,
        others: 'ئەوانی تر لە لیستی چاودێردا دەمێننەوە');
    if (!ok || !mounted) return;
    setState(() => _autoSaving = true);
    try {
      final r = await FeatureService.setPhoneAuto(on);
      if (!mounted) return;
      if (r == 'ok') {
        setState(() => _values = {..._values!, 'phone_auto_attendance': on});
        attSnack(context, on ? 'ئامادەبوونی خۆکار چالاک کرا ✅' : 'چاودێر دووبارە هەمووان دەنێرێت ✅');
      } else {
        attSnack(context, 'تەنها سەرپەرشتیار دەتوانێت', ok: false);
      }
    } catch (e) {
      if (mounted) attSnack(context, friendlyError(e, 'پاشەکەوت نەکرا'), ok: false);
    } finally {
      if (mounted) setState(() => _autoSaving = false);
    }
  }

  /// یەکێک لە دوو قۆناغەکە
  Widget _phaseOption(bool phase, bool phase2, IconData icon, String title, String about) => Semantics(
        selected: phase == phase2,
        button: true,
        child: ProCard(
          selected: phase == phase2,
          radius: AppRadius.lg,
          padding: const EdgeInsets.all(14),
          onTap: _phaseSaving || phase == phase2 ? null : () => _setPhase(phase),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            ProIcon(icon, solid: phase == phase2, color: phase == phase2 ? AppColors.brand : AppColors.muted),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(title, style: const TextStyle(fontWeight: FontWeight.w900, height: 1.4)),
                const SizedBox(height: 2),
                Text(about, style: TextStyle(fontSize: AppText.sm, height: 1.55, color: AppColors.muted)),
              ]),
            ),
            const SizedBox(width: 8),
            Icon(phase == phase2 ? Icons.check_circle_rounded : Icons.circle_outlined,
                size: 22, color: phase == phase2 ? AppColors.fg(AppColors.brand) : AppColors.muted),
          ]),
        ),
      );

  /// سویچی قۆناغی ٢ بۆ یەک تیم
  Widget _pilot(AttTeam t) => ProSwitchTile(
        title: t.name,
        subtitle: t.selfAttendance ? 'قۆناغی 2 — کرێکار خۆی' : 'قۆناغی 1 — چاودێر',
        value: t.selfAttendance,
        onChanged: _teamBusy.contains(t.key) ? null : (v) => _setTeamPhase(t, v),
      );

  /// سویچی خۆکار بۆ یەک تیم
  Widget _teamAuto(AttTeam t) => ProSwitchTile(
        switchKey: Key('team-auto-${t.key}'),
        title: t.name,
        subtitle: t.phoneAuto ? 'خۆکار بە دوگمەی کار' : 'چاودێر دەینێرێت',
        value: t.phoneAuto,
        onChanged: _teamBusy.contains(t.key) ? null : (v) => _setTeamAuto(t, v),
      );

  /// سویچێک بۆ هەر تیمێک: کۆمپیوتەر کارتی هاوبەرز، مۆبایل یەک کارت بە هێڵی جیاکەرەوە
  Widget _teamSwitches(bool wide, List<AttTeam> teams, Widget Function(AttTeam) tile) => wide
      ? ProGrid(minWidth: 235, maxCols: 4, children: [
          for (final t in teams)
            ProCard(radius: AppRadius.lg, padding: const EdgeInsets.symmetric(horizontal: 6), child: tile(t)),
        ])
      : ProCard(
          radius: AppRadius.lg,
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
          child: Column(children: [
            for (final (i, t) in teams.indexed) ...[
              if (i > 0) Divider(height: 1, indent: 8, endIndent: 8, color: AppColors.line),
              tile(t),
            ],
          ]),
        );

  Widget _phaseCard(bool phase2) => ProCard(
        child: LayoutBuilder(builder: (context, c) {
          final wide = c.maxWidth >= 720;
          // تیمەکانی قۆناغی 2 (چاودێران خۆیان دەنێرن)
          final started = [
            for (final t in _teams ?? const <AttTeam>[])
              if (t.key != 'supervisors' && (phase2 || t.selfAttendance)) t,
          ];
          final auto = _values?['phone_auto_attendance'] == true;
          final one = _phaseOption(false, phase2, Icons.fact_check_rounded, 'قۆناغی 1: چاودێر',
              'چاودێر ئەو کرێکار و شۆفێرانە نیشانە دەکات کە نەهاتوون و دەینێرێت. ئەپی کرێکار دوگمەی کاری تێدا نییە.');
          final two = _phaseOption(true, phase2, Icons.touch_app_rounded, 'قۆناغی 2: کرێکار خۆی',
              'کرێکار و شۆفێر خۆیان «دەستپێکردنی کار» دادەگرن (سێلفی و شوێن). چاودێر دەبینێت کێ هاتووە.');
          return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            ProHeading(
              'قۆناغی کار',
              icon: Icons.flag_rounded,
              hint: phase2
                  ? 'ئێستا: کرێکار و شۆفێرەکان خۆیان دوگمەی کار دادەگرن'
                  : 'ئێستا: تەنها چاودێر لیستی ئامادەنەبوون دەنێرێت',
              trailing: _phaseSaving
                  ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2))
                  : null,
            ),
            const SizedBox(height: 14),
            if (wide)
              Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Expanded(child: one),
                const SizedBox(width: 12),
                Expanded(child: two),
              ])
            else ...[one, const SizedBox(height: 10), two],
            // پایلۆت: هەر تیمێک بە جیا
            if (!phase2 && _teams != null && _teams!.isNotEmpty) ...[
              const SizedBox(height: 18),
              const Text('تاقیکردنەوە: ئەم تیمانە پێشتر بچنە قۆناغی 2', style: TextStyle(fontWeight: FontWeight.w800)),
              const SizedBox(height: 10),
              _teamSwitches(wide, _teams!, _pilot),
            ],
            // 📱 ئامادەبوونی خۆکار: بۆ هەموو تیمەکان، یان یەک یەک
            if (phase2 || started.isNotEmpty) ...[
              const SizedBox(height: 10),
              ProSwitchTile(
                switchKey: const Key('phone-auto-switch'),
                icon: _autoSaving ? Icons.hourglass_top_rounded : Icons.phone_android_rounded,
                title: 'ئامادەبوون خۆکار بێت بە دوگمەی کار',
                subtitle: '${phase2 ? 'بۆ هەموو تیمەکان' : 'بۆ هەموو تیمەکانی قۆناغی 2'}، تەنها ئەوانەی ئەپەکەیان ئامادەیە. '
                    'هەموو کەسی تر لە لیستی چاودێردا دەمێننەوە.',
                value: auto,
                onChanged: _autoSaving ? null : _setPhoneAuto,
              ),
              if (!auto && started.isNotEmpty) ...[
                const SizedBox(height: 14),
                const Text('یان تەنها بۆ ئەم تیمانە خۆکار بێت', style: TextStyle(fontWeight: FontWeight.w800)),
                const SizedBox(height: 10),
                _teamSwitches(wide, started, _teamAuto),
              ],
            ],
          ]);
        }),
      );

  /// ناوەڕۆکی پەڕەی بەشێک: سەر، ڕوونکردنەوە و ڕیزەکان لەناو پانێڵێکدا
  List<Widget> _groupBody(_G g) => [
        ProHeading(g.title, icon: g.icon, hint: g.hint),
        const SizedBox(height: 16),
        if (g.intro != null) ...[g.intro!, const SizedBox(height: 14)],
        if (g.plain)
          ...g.children
        else
          ProPanel(dividers: false, children: [
            for (final (i, c) in g.children.indexed) ...[
              // هێڵ تەنها پێش سویچ/دوگمەیەکی نوێ، نەک پێش ژمارە و تێبینییەکانی هەمان سویچ
              if (i > 0 && c is! _Sub) Divider(height: 1, indent: 8, endIndent: 8, color: AppColors.line),
              c is _Sub ? c.child : c,
            ],
          ]),
      ];

  /// 🧮 مووچە چۆن دەژمێردرێت: بەپێی سویچەکان دەگۆڕێت
  Widget _payFormula(Map<String, dynamic> v) {
    final byDays = v['pay_by_days'] == true, extra = v['rest_day_overtime'] == true;
    Widget part(String t, {Color? c, bool solid = false}) => Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
          decoration: BoxDecoration(
            color: solid ? AppColors.gold : Colors.white.withValues(alpha: .1),
            borderRadius: BorderRadius.circular(AppRadius.md),
          ),
          child: Text(t,
              style: TextStyle(fontSize: AppText.sm, fontWeight: FontWeight.w800, color: solid ? AppColors.brandDeep : c ?? Colors.white)),
        );
    Widget op(String t) =>
        Text(t, style: const TextStyle(color: AppColors.gold, fontSize: AppText.xl, fontWeight: FontWeight.w900, height: 1.2));
    Widget line(List<Widget> l) => Wrap(spacing: 8, runSpacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: l);
    return Container(
      key: const Key('pay-formula'),
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(gradient: AppColors.emblemGradient, borderRadius: BorderRadius.circular(AppRadius.xl)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        const Text('ئێستا مووچە ئاوا دەژمێردرێت', style: TextStyle(color: AppColors.goldSoft, fontWeight: FontWeight.w800)),
        const SizedBox(height: 12),
        line(byDays
            ? [part('ڕۆژانی ئامادە'), op('+'), part('هەینی و پشووەکان'), op('+'), part('مۆڵەت'), op('='), part('ڕۆژی کار', solid: true)]
            : [part('30 ڕۆژ'), op('−'), part('ڕۆژانی ئامادەنەبوون'), op('='), part('ڕۆژی کار', solid: true)]),
        const SizedBox(height: 10),
        line([part('ڕۆژی کار', solid: true), op('×'), part('مووچەی مانگ ÷ 30'), op('='), part('مووچە')]),
        const SizedBox(height: 12),
        Text(
          [
            'مانگەکە 28، 29، 30 یان 31 ڕۆژ بێت، ئەوەی هەموو ڕۆژێک بێت مووچەی تەواو وەردەگرێت؛ یەک ڕۆژ نەیەت: 29 ڕۆژ',
            if (byDays) 'ڕۆژێک کە هیچ تۆمارێکی نییە پارەی بۆ نادرێت',
            (v['saturday_takes_friday'] ?? Features.defaults['saturday_takes_friday']) == true
                ? 'ئەوەی شەممە نەیەت، پارەی هەینی پێشووی نادرێت (جگە لەو تیمانەی هەینی کار دەکەن)؛ هەینی کۆتا ڕۆژی مانگیش لە مانگی خۆیدا'
                : 'ئەوەی شەممە نەیەت، تەنها شەممەکەی لێ دەبڕدرێت؛ هەینییەکەی بە پارەیە',
            'جێگرەوە: ڕۆژەکانی شوێنی تر بە نرخی ئەو شوێنەن؛ ئەگەر شەممە لەوێ بوو، هەینییەکەی پێشووشی (بۆ نموونە جادە ← کابیسە)',
            extra
                ? 'کارکردن لە هەینی یان پشوو = ڕۆژێکی ئیزافی، بۆ هەموو تیمەکان'
                : 'کارکردن لە هەینی = یەک ئیزافی، تەنها بۆ ئەو تیمانەی «هەینیش کار دەکات»یان بۆ هەڵکراوە',
            'کۆی کۆتایی بۆ نزیکترین 250 دینار خڕ دەکرێتەوە، وەک لیستی کۆمپانیا (مووچەی دۆلاری نا)',
          ].map((t) => '•  $t').join('\n'),
          style: const TextStyle(color: Colors.white70, fontSize: AppText.sm, height: 1.7),
        ),
      ]),
    );
  }

  Widget _hint(String text) => Padding(
        padding: const EdgeInsetsDirectional.fromSTEB(64, 0, 8, 12),
        child: Text(text, style: TextStyle(fontSize: AppText.sm, height: 1.55, color: AppColors.muted)),
      );

  Widget _tool(IconData icon, String title, String subtitle, Widget trailing, VoidCallback? onTap) =>
      ProLinkTile(icon: icon, title: title, subtitle: subtitle, trailing: trailing, onTap: onTap);

  /// بەشەکانی ڕێکخستن (هەر یەکە کارتێکە و پەڕەی خۆی هەیە)
  List<_G> _groups(Map<String, dynamic> v) => [
        _G(Icons.build_rounded, 'ئامرازەکان', [
                  _tool(Icons.rocket_launch_rounded, 'ئامادەبوونی خستنەکار',
                      'ئەو خاڵانەی پێش بەکارهێنانی تەواو دەبێت چاک بکرێن', const Icon(Icons.chevron_right_rounded),
                      () async {
                    final key = await Navigator.of(context)
                        .push<String>(MaterialPageRoute(builder: (_) => const ReadinessScreen()));
                    if (key != null) widget.onOpen?.call(key);
                  }),
                  _tool(Icons.bug_report_rounded, 'هەڵەکانی ئەپ',
                      'ئەو هەڵانەی لەسەر مۆبایلی کرێکار و چاودێران ڕوویانداوە', const Icon(Icons.chevron_right_rounded),
                      () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const AppErrorsScreen()))),
                  _tool(Icons.history_rounded, 'تۆماری گۆڕانکارییەکان',
                      'کێ، کەی، چی گۆڕی: ئامادەنەبوون، پارە، کرێکاران، ڕێکخستن', const Icon(Icons.chevron_right_rounded),
                      () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const AuditScreen()))),
                  _tool(
                      Icons.backup_rounded,
                      'یەدەگ (Backup)',
                      AutoBackup.available
                          ? 'ئەم کۆمپیوتەرە ڕۆژی جارێک خۆی یەدەگ دەگرێت'
                          : 'دوایین یەدەگ، و گرتنی یەدەگی نوێ',
                      const Icon(Icons.chevron_right_rounded),
                      () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const BackupScreen()))),
                  _tool(
                      Icons.system_update_rounded,
                      'وەشانی نوێی ئەپ (APK)',
                      'APK ـی نوێ بار بکە؛ هەمووان لە کاتی کردنەوەی ئەپەکەدا ئاگادار دەبن'
                          '${appBuild > 0 ? ' • ئەم ئەپە: $appBuild' : ''}',
                      _publishing ? _spin : const Icon(Icons.upload_rounded),
                      _publishing ? null : _publishApk),
                  _tool(Icons.menu_book_rounded, 'ڕێنمایی چاپکراو (PDF)',
                      'سێ پەڕە: ڕێنمایی کرێکار، ڕێکخستنی مۆبایل (پاتری)، ڕێنمایی چاودێر', const Icon(Icons.print_rounded),
                      () async {
                    try {
                      final path = await GuidesPdf.share();
                      if (path != null && mounted) attSnack(context, 'پاشەکەوت کرا: $path');
                    } catch (e) {
                      if (mounted) attSnack(context, friendlyError(e, 'PDF دروست نەکرا'), ok: false);
                    }
                  }),
                  _tool(Icons.help_outline_rounded, 'یارمەتی ناو ئەپ',
                      'ئەوەی کرێکار، شۆفێر، چاودێر، مەخزەن و وەرشە لە بەشی یارمەتیدا دەیبینن',
                      const Icon(Icons.chevron_right_rounded),
                      () => Navigator.of(context).push(MaterialPageRoute(
                          builder: (_) => const HelpScreen(role: HelpRole.admin)))),
                ], keys: const []),
        if (_notifOff != null) _G(Icons.notifications_rounded, 'ئاگادارکردنەوەکانی ئەم ئامێرە',
                      hint: 'کاتێک شتێکی نوێ دێت لەسەر مۆبایلەکەت دەردەکەوێت؛ دەستی لێ بدە، بەشەکەی دەکرێتەوە. '
                          'ئەم ڕێکخستنە یەکسەر پاشەکەوت دەبێت و تەنها بۆ ئەم مۆبایلەیە.',
                      plain: true,
                      [
                        AlertSwitches(
                          off: _notifOff!,
                          onChanged: (kinds, on) async {
                            setState(() => on ? _notifOff!.removeAll(kinds) : _notifOff!.addAll(kinds));
                            for (final k in kinds) {
                              await AdminAlerts.setGroup(k, on);
                            }
                            await PushService.syncSettings();
                          },
                        ),
                      ], keys: const []),
        _G(Icons.timer_rounded, 'دەستپێکردن و ئامادەنەبوون',
                hint: 'بۆ قۆناغی 2، کاتێک کرێکار خۆی «دەستپێکردنی کار» دادەگرێت', [
                  _switch('late_is_absent', 'دوای کاتی خۆی = ئامادەنەبوو',
                      v['late_is_absent'] == true
                          ? 'کە کاتەکە تەواو بوو دوگمەی «دەستپێکردنی کار» دادەخرێت و ئەو کەسە بە ئامادەنەبوو دەژمێردرێت، نەک درەنگ.'
                          : 'کوژاوە: هەر کاتێک بێت دەتوانێت دەست پێ بکات، و تەنها وەک «درەنگ» لە «پێداچوونەوەی هاتن» دەردەکەوێت.',
                      Icons.timer_off_rounded),
                  _Sub(_number('late_minutes', 'چەند خولەک دوای سەرەتای کار', 'خولەک', 5, 240, step: 5)),
                  _switch('one_start', 'تەنها یەک جار دەستپێکردن لە ڕۆژێکدا',
                      'کرێکار و شۆفێر بۆ هەر شەفتێک یەک جار دەست پێ دەکەن. ئەوەی لە کاتی کاردا ئەپەکە بسڕێتەوە، بۆ ئەو ڕۆژە '
                          'بە ئامادەنەبوو دەژمێردرێت.',
                      Icons.looks_one_rounded),
                  _switch('outage_guard', 'پاراستن لە وەستانی ئینتەرنێت یان سێرڤەر',
                      'ئەگەر لە شەفتێکدا کەم کەس دەستیان پێ کردبوو، کەس خۆکار ئامادەنەبوو نابێت: ئاگادار دەکرێیتەوە و لە '
                          '«پێداچوونەوەی هاتن» خۆت دەڵێیت کێ هاتووە.',
                      Icons.shield_rounded),
                  _Sub(_number('outage_percent', 'ئەگەر کەمتر لەم ڕێژەیە دەستیان پێ کرد', '٪', 10, 90,
                      enabled: v['outage_guard'] == true, step: 5)),
                  _switch('new_phone_wait', 'چاوەڕوانی بۆ مۆبایلی نوێ',
                      'ئەوەی مۆبایلی گۆڕیوە و هێشتا ڕێگەی پێ نەدراوە، لە لیستی چاودێردا دەمێنێتەوە و خۆکار ئامادەنەبوو نابێت',
                      Icons.phonelink_setup_rounded),
                  _switch('auto_end', 'داخستنی خۆکاری دەوام',
                      'ئەوەی «کۆتایی کار» لەبیر دەکات، دەوامەکەی بە کاتی کۆتایی شەفتەکە دادەخرێت (10 خولەک دواتر)',
                      Icons.flag_circle_rounded),
                  _switch('start_reminders', 'بیرخستنەوەی کرێکار',
                      'مۆبایلەکەی 15 خولەک پێش سەرەتای کار ئاگاداری دەکاتەوە، و جارێکی تر ئەگەر هێشتا دەستی پێ نەکردبوو',
                      Icons.alarm_rounded),
                  _switch('start_by_supervisor', 'دەستپێکردن بە مۆبایلی چاودێر',
                      'بۆ کەسێک کە مۆبایلی نییە: چاودێر وێنەی دەگرێت و لەو شوێنەوە دەستی بۆ پێ دەکات. هەمان دوا کاتی هەیە.',
                      Icons.supervisor_account_rounded),
                  _Sub(_hint('ئاگادارکردنەوەی چاودێر لەوانەی هێشتا دەستیان پێ نەکردووە سویچی خۆی هەیە، لە بەشی «ئاگاداری» لە «خۆکار».')),
                ], keys: const [
                  'late_is_absent', 'one_start', 'outage_guard', 'new_phone_wait', 'auto_end', 'start_reminders', 'start_by_supervisor',
                ]),
        _G(Icons.face_rounded, 'ناسینەوەی کرێکار', hint: 'سێلفی، ڕووخسار و GPS لە کاتی دەستپێکردنی کار', [
                  _switch('checkin_selfie', 'سێلفی لە کاتی دەستپێکردن', 'کرێکار پێش دەستپێکردنی کار وێنەی خۆی دەگرێت',
                      Icons.camera_front_rounded),
                  _switch('face_reference', 'وێنەی سەرەکی',
                      'دوای دامەزراندن کرێکار وێنەیەکی ڕوون دەگرێت؛ تا پەسەند نەکرێت دەست بە کار ناکات',
                      Icons.face_retouching_natural_rounded),
                  _switch('liveness', 'پشکنینی زیندوویی',
                      'لە کاتی سێلفی دەبێت سەری بخاتە ناو چێوەکە و چاوی دابخات و بیکاتەوە (وێنەی چاپکراو قبوڵ ناکرێت)',
                      Icons.visibility_rounded),
                  _switch('face_match', 'بەراوردی خۆکاری ڕووخسار',
                      'مۆبایلی کرێکار سێلفییەکە بە وێنەی سەرەکی بەراورد دەکات. لە خوار سنوورەکە، '
                          '«لەوانەیە کەسێکی تر بێت» بۆ ئێوە دەردەکەوێت؛ هیچ سزایەک خۆکار نییە. (تەنها ئەندرۆید و ئایفۆن)',
                      Icons.face_unlock_rounded),
                  _Sub(_number('face_match_min', 'سنووری لێکچوون', '٪', 20, 95,
                      enabled: v['face_match'] == true, step: 5)),
                  _switch('block_mock_location', 'ڕێگری لە GPSی ساختە',
                      'ئەگەر بەرنامەی Fake GPS لە مۆبایلەکەدا بێت کرێکار ناتوانێت دەست بە کار بکات؛ هەر هەوڵێک بۆ سەرپەرشتیار دەردەکەوێت',
                      Icons.gps_off_rounded),
                ], keys: const ['checkin_selfie', 'face_reference', 'liveness', 'face_match', 'block_mock_location']),
        _G(Icons.my_location_rounded, 'شوێن و ڕێڕەو', [
                  _switch('location_tracking', 'ناردنی شوێن لە کاتی کاردا',
                      'ئەگەر کوژایەوە تەنها شوێنی دەستپێک و کۆتایی دەنێردرێت', Icons.my_location_rounded),
                  _Sub(_number('location_interval', 'هەر چەند خولەک جارێک', 'خولەک', 5, 120,
                      enabled: v['location_tracking'] == true)),
                  _switch('detailed_tracking', 'ڕێڕەوی ورد بەسەر کۆڵانەکاندا',
                      'بۆ کرێکاران و چاودێران (لە ڕێکخستن، بەشی تیمەکان): شوێن هەر چەند چرکەیەک، و لە نەخشە دەبینیت '
                          'بە کام کۆڵاندا ڕۆیشتووە. پاتری زیاتر دەخوات.',
                      Icons.route_rounded),
                  _Sub(_number('detailed_seconds', 'هەر چەند چرکە جارێک', 'چرکە', 15, 300,
                      enabled: v['detailed_tracking'] == true && v['location_tracking'] == true, step: 15)),
                  _Sub(_hint('ڕێڕەو هەڵدەگیرێت: چاودێر و شۆفێر 40 ڕۆژ، کرێکار 7 ڕۆژ.')),
                  _Sub(_number('stop_radius', 'وەستان: لە ناو چەند مەتردا', 'م', 3, 100,
                      enabled: v['detailed_tracking'] == true)),
                  _Sub(_hint('GPSی مۆبایل کاتێک کەسەکە وەستاوە ±5–20 مەتر دەلەرزێت. ژمارەی بچووک (وەک 4) واتە زۆربەی '
                      'وەستانەکان وەک جووڵە دەژمێردرێن. بۆ ئەنجامی ڕاست 15–25 م باشترە.')),
                  _switch('attendance_point', 'تەنها لە شوێنی خۆیەوە ئامادەبوون',
                      'بۆ هەر تیم و شەفتێک شوێنی ناردنی ئامادەبوون لەسەر نەخشە دیاری دەکەیت. تەنها لەوێوە دەتوانن بنێرن: '
                          'چاودێر (لیست و ئامادەبوونی خۆی) و کارمەندەکانی (دەستپێکردنی کار). ئەو تیمانەی شوێنیان بۆ '
                          'دانەنراوە سنووردار نین.',
                      Icons.share_location_rounded),
                  _Sub(Padding(
                    padding: const EdgeInsetsDirectional.only(start: 56, bottom: 6),
                    child: ProLinkTile(
                      key: const Key('open-attendance-points'),
                      icon: Icons.map_rounded,
                      color: attBlue,
                      title: 'شوێنی ناردن و کار',
                      subtitle: 'لە کوێ ئامادەبوون دەنێرن، و لە کوێ کار دەکەن',
                      onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const PlacesScreen())),
                    ),
                  )),
                ], keys: const ['location_tracking', 'detailed_tracking', 'attendance_point']),
        _G(Icons.notifications_active_rounded, 'پشکنینەکان', hint: 'دڵنیابوون لەوەی کرێکار لە سەر کارە', [
                  _switch('random_checks', 'پشکنینی لەناکاو', 'لە کاتێکی هەڕەمەکیدا داوای سێلفی لە کرێکار دەکرێت',
                      Icons.notifications_active_rounded),
                  _Sub(_number('random_checks_count', 'چەند جار لە هەر شەفتێکدا', 'جار', 1, 5,
                      enabled: v['random_checks'] == true)),
                  _Sub(_number('random_check_window', 'ماوەی وەڵامدانەوە', 'خولەک', 3, 60,
                      enabled: v['random_checks'] == true)),
                  _switch('stationary_check', 'پشکنین بۆ مۆبایلی وەستاو',
                      'ئەگەر مۆبایل ماوەیەک لە یەک شوێن (60 مەتر) نەجووڵا، داوای سێلفی دەکرێت. '
                          'ئەگەر مۆبایلەکەی جێهێشتبێت، وەڵام نادرێتەوە و بۆ سەرپەرشتیار دەردەکەوێت.',
                      Icons.phone_android_rounded),
                  _Sub(_number('stationary_minutes', 'دوای چەند خولەک وەستان', 'خولەک', 10, 120,
                      enabled: v['stationary_check'] == true, step: 5)),
                ], keys: const ['random_checks', 'stationary_check']),
        _G(Icons.person_rounded, 'ئەپی کرێکار: مۆڵەت و پارە', [
                  _switch('leave_requests', 'داوای مۆڵەت لە ئەپی کرێکار',
                      'کرێکار خۆی داوای مۆڵەت دەکات؛ سەرپەرشتیار پەسەندی دەکات', Icons.event_busy_rounded),
                  _switch('leave_via_supervisor', 'مۆڵەت بە ڕێگەی چاودێر',
                      'داوای کرێکار سەرەتا دەچێت بۆ چاودێری تیمەکەی. ئەگەر پەسەندی کرد، دەچێت بۆ سەرپەرشتیار.',
                      Icons.alt_route_rounded),
                  _number('leave_monthly', 'ژمارەی مۆڵەت لە مانگێکدا', 'جار', 1, 10),
                  _Sub(_hint('زیاتر لەم ژمارەیە تەنها سەرپەرشتیار پەسەندی دەکات و دەبێت هۆکارەکەی بنووسێت.')),
                  _switch('leave_password', 'پاسۆرد بۆ جێهێشتنی کار',
                      'کاتێک کرێکار پێش کات کار جێدەهێڵێت دەبێت پاسۆردەکەی بنووسێت', Icons.password_rounded),
                  _switch('worker_sees_money', 'کرێکار مووچەی خۆی دەبینێت',
                      'مووچە، لێبڕینی ئامادەنەبوون و کۆی پارە لە «مووچە و لێبڕینەکانم»', Icons.payments_rounded),
                  _switch('worker_sees_fines', 'کرێکار لێبڕین و ئیزافی دەبینێت', 'لیستی لێبڕین و ئیزافییەکان لەگەڵ هۆکار',
                      Icons.receipt_long_rounded),
                ], keys: const ['leave_requests', 'leave_via_supervisor', 'leave_password', 'worker_sees_money', 'worker_sees_fines']),
        _G(Icons.record_voice_over_rounded, 'سکاڵا و QR ـی کەرەستە', [
                  _switch('staff_complaints', 'سکاڵا بۆ سەرپەرشتیار',
                      'کرێکار و چاودێر لە ☰ سکاڵا دەنێرن. ئەگەر کوژایەوە دوگمەکە نامێنێت و هیچ سکاڵایەک نانێردرێت.',
                      Icons.record_voice_over_rounded),
                  _Sub(_switch('complaint_photo', 'وێنە لەگەڵ سکاڵا', 'وێنە گرتن یان هەڵبژاردن لە گەلەری',
                      Icons.photo_camera_rounded, enabled: v['staff_complaints'] == true)),
                  _Sub(_switch('complaint_voice', 'دەنگ لەگەڵ سکاڵا', 'تۆمارکردنی دەنگ تا ٢ خولەک',
                      Icons.mic_rounded, enabled: v['staff_complaints'] == true)),
                  _Sub(_number('complaints_per_day', 'زۆرترین سکاڵا لە ٢٤ کاتژمێردا', 'دانە', 1, 20,
                      enabled: v['staff_complaints'] == true)),
                  _switch('pickup_qr', 'QR ـی «بۆ لایەنی تر»',
                      'لە «پرۆفایلەکەم» QR بۆ ئەو لایەنەی کەرەستەی بۆ دەبەیت. ئەگەر کوژایەوە، QR ـی نوێ دروست نابێت '
                          'و مەخزەن QR ـە کۆنەکانیش وەرناگرێت. QR ـی «بۆ خۆم» هەر کار دەکات.',
                      Icons.qr_code_2_rounded),
                ], keys: const ['staff_complaints', 'complaint_photo', 'complaint_voice', 'pickup_qr']),
        _G(Icons.badge_rounded, 'چاودێرەکان', [
                  _switch('supervisor_duty_first', 'سەرەتا دەوامی چاودێر',
                      'وەک ئەپی شۆفێر: چاودێر تا دەوامی خۆی دەست پێ نەکات، لیستی ئامادەبوونی کرێکاران ناکرێتەوە. '
                          'تەنها بۆ ئەو چاودێرانەی شەفتیان بۆ دانراوە.',
                      Icons.timer_rounded),
                  _switch('absence_deadline', 'کۆتا کاتی ئامادەنەبوون',
                      'ئەگەر کوژایەوە چاودێر هەر کاتێک دەتوانێت ئامادەنەبوون بنێرێت', Icons.lock_clock_rounded),
                  _switch('supervisor_requests', 'داوای زیادکردن و لابردنی کرێکار', 'چاودێر دەتوانێت داواکاری بنێرێت',
                      Icons.person_add_alt_1_rounded),
                  _switch('supervisor_adjustments', 'چاودێر ئیزافی و لێبڕین تۆمار دەکات', 'ئەگەر کوژایەوە تەنها سەرپەرشتیار',
                      Icons.edit_note_rounded),
                  _switch('supervisor_tracking', 'ڕێڕەوی چاودێران',
                      'دوای ناردنی لیستی غیابات، شوێن و ڕێڕەوی چاودێر تا کۆتایی شەفت تۆمار دەکرێت. '
                          'لە نەخشە، تیمی «چاودێران» هەڵبژێرە (لە قۆناغی یەکیشدا).',
                      Icons.route_rounded),
                ], keys: const ['supervisor_duty_first', 'absence_deadline', 'supervisor_requests', 'supervisor_adjustments', 'supervisor_tracking']),
        _G(Icons.calculate_rounded, 'ژماردنی مووچە', hint: 'گۆڕانکاری لێرە کار لە مووچەی هەمووان دەکات', intro: _payFormula(v), [
                  _switch('pay_by_days', 'ڕۆژی کار لە لیستی ئامادەبوونەوە',
                      'هەڵکراو: تەنها ئەو ڕۆژانەی تۆمار کراون پارەیان هەیە. کوژاوە: 30 ڕۆژ − ئامادەنەبوون.',
                      Icons.calendar_month_rounded),
                  _switch('rest_day_overtime', 'کارکردن لە هەینی و پشوو = ئیزافی',
                      'هەڵکراو: هەر کەسێک لە هەینی یان پشوو کار بکات ڕۆژێکی ئیزافی وەردەگرێت. '
                          'کوژاوە (بنەڕەت): تەنها ئەو تیمانەی لە «تیم و شەفتەکان» «هەینیش کار دەکات»یان بۆ هەڵکراوە.',
                      Icons.weekend_rounded),
                  _switch('saturday_takes_friday', 'شەممە هەینی دەبات',
                      'هەڵکراو: ئەوەی شەممە نەیەت، هەینی پێشووشی غیابە و پارەی نادرێت (جگە لەو تیمانەی هەینی کار دەکەن، وەک ناوبازاڕ). '
                          'کوژاوە: تەنها شەممەکەی لێ دەبڕدرێت. لە هەموو ئەو مانگانە کار دەکات کە دانەخراون.',
                      Icons.event_repeat_rounded),
                  _switch('absence_fine', 'غەرامەی غیاب',
                      'کەسێک لە مانگێکدا زیاتر لە ${v['absence_fine_days'] ?? 3} ڕۆژ نەهات، بۆ هەر ڕۆژێکی تر جگە لە ڕۆژانەکە غەرامە دەکرێت. '
                          'سیستەم خۆی دەینووسێت. ڕۆژی مۆڵەت و هەینی ناژمێردرێن.',
                      Icons.money_off_rounded),
                  _Sub(_number('absence_fine_days', 'دوای چەند ڕۆژ نەهاتن', 'ڕۆژ', 1, 15, enabled: v['absence_fine'] == true)),
                  _Sub(_number('absence_fine_amount', 'غەرامەی هەر ڕۆژێک', 'دینار', 250, 100000,
                      enabled: v['absence_fine'] == true, step: 250)),
                ], keys: const ['pay_by_days', 'rest_day_overtime', 'saturday_takes_friday', 'absence_fine']),
        _G(Icons.campaign_rounded, 'ئاگادارییەکان', [
                  _switch('together_alerts', 'دوو مۆبایل پێکەوە', 'کاتێک دوو مۆبایل هەموو ڕۆژەکە پێکەوە بوون',
                      Icons.phonelink_ring_rounded),
                  _switch('mismatch_alerts', 'چاودێر و ئەپ یەک ناڵێن',
                      'ئامادەنەبوون بەڵام دوگمەی داگرتووە، یان بە پێچەوانەوە', Icons.compare_arrows_rounded),
                  _Sub(_hint('ئەمانە بۆ خۆتن. ئاگادارییەکانی کارمەندان (غیاب، لێبڕین، مووچە، پشوو …) لە مێنیوەکە ← «ئاگاداری» ← «خۆکار» کۆنترۆڵ دەکرێن.')),
                ], keys: const ['together_alerts', 'mismatch_alerts']),
        _G(Icons.photo_library_rounded, 'وێنەکان', [
                  _number('selfie_keep_days', 'سێلفی دوای چەند ڕۆژ بسڕدرێتەوە', 'ڕۆژ', 14, 365, step: 7),
                  _Sub(_hint('Supabaseی بێبەرامبەر تەنها 1 گیگابایت شوێنی وێنەی هەیە. ئەپی سەرپەرشتیار ڕۆژانە سێلفییە کۆنەکان '
                      'دەسڕێتەوە؛ وێنەی سەرەکی و ئەو سێلفییانەی نیشانە کراون («ئەمە ئەو نییە») دەمێننەوە.')),
                  _tool(Icons.cleaning_services_rounded, 'ئێستا پاکی بکەرەوە',
                      _dirty ? 'سەرەتا گۆڕانکارییەکان پاشەکەوت بکە' : 'سڕینەوەی سێلفییە کۆنەکان بەبێ چاوەڕوانی',
                      _cleaning ? _spin : const Icon(Icons.chevron_right_rounded), _cleaning || _dirty ? null : _cleanNow),
                ], keys: const []),
        _G(Icons.lock_person_rounded, 'ئەکاونت', [
                  _switch('signup', 'دروستکردنی ئەکاونتی نوێ', 'دوگمەی «دروستکردنی ئەکاونت» لە شاشەی چوونەژوورەوە',
                      Icons.app_registration_rounded),
                  _switch('device_lock', 'یەک ئەکاونت بۆ یەک مۆبایل',
                      'ئەکاونتی کرێکار تەنها لەسەر مۆبایلی خۆی دەکرێتەوە؛ یەک مۆبایل بۆ دوو کرێکار بەکارنایەت',
                      Icons.phonelink_lock_rounded),
                ], keys: const ['signup', 'device_lock']),
      ];

  Widget _groupTile(_G g, int i) {
    final v = _values!;
    final isNotif = g.keys.isEmpty && g.title.startsWith('ئاگادارکردنەوەکانی');
    final total = isNotif ? AdminAlerts.groups.length : g.keys.length;
    final on = isNotif
        ? AdminAlerts.groups.keys.where((k) => !(_notifOff ?? const {}).contains(k)).length
        : g.keys.where((k) => v[k] == true).length;
    final items = g.children.where((c) => c is! _Sub).length;
    return ProCard(
      inkKey: ValueKey('control-group-$i'),
      padding: const EdgeInsets.all(16),
      onTap: () => _openGroup(g.title),
      // خاڵەکان هەمیشە لە خوارەوە، تا کارتەکانی هەمان ڕیز ڕێک بن
      child: Column(mainAxisAlignment: MainAxisAlignment.spaceBetween, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          ProIcon(g.icon, color: total > 0 && on == 0 ? AppColors.muted : AppColors.brand),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(g.title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontWeight: FontWeight.w900, height: 1.35)),
              Text(total > 0 ? '$on لە $total چالاکە' : '$items بڕگە',
                  style: TextStyle(fontSize: AppText.sm, height: 1.5, fontWeight: FontWeight.w700, color: AppColors.muted)),
            ]),
          ),
          Icon(Icons.chevron_right_rounded, size: 20, color: AppColors.muted),
        ]),
        if (total > 0) Padding(padding: const EdgeInsets.only(top: 12), child: ProDots(on, total)),
      ]),
    );
  }

  void _openGroup(String title) {
    Navigator.of(context).push(MaterialPageRoute(
      builder: (_) => Directionality(
        textDirection: TextDirection.rtl,
        child: ValueListenableBuilder<int>(
          valueListenable: _tick,
          builder: (context, _, _) {
            final g = _values == null ? null : _groups(_values!).where((g) => g.title == title).firstOrNull;
            return Scaffold(
              key: const Key('control-group-page'),
              appBar: ProBar(title: const ProBarTitle('کۆنترۆڵ')),
              floatingActionButton: _dirty
                  ? FloatingActionButton.extended(
                      heroTag: 'control-save-page',
                      onPressed: _saving ? null : _save,
                      icon: _saving
                          ? const SizedBox(
                              width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                          : const Icon(Icons.save_rounded),
                      label: const Text('پاشەکەوتکردن'),
                    )
                  : null,
              body: g == null
                  ? const Center(child: CircularProgressIndicator())
                  : ProPage(maxWidth: g.plain ? 1080 : ProWidth.form, bottom: 96, children: _groupBody(g)),
            );
          },
        ),
      ),
    ));
  }

  static const _spin = SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2));

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final v = _values;
    if (v == null) return const Center(child: CircularProgressIndicator());
    final desk = MediaQuery.sizeOf(context).width >= 900;
    final gap = SizedBox(height: desk ? 16 : 12);
    return Scaffold(
      floatingActionButton: _dirty
          ? FloatingActionButton.extended(
              heroTag: 'control-save',
              onPressed: _saving ? null : _save,
              icon: _saving
                  ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                  : const Icon(Icons.save_rounded),
              label: const Text('پاشەکەوتکردن'),
            )
          : null,
      body: RefreshIndicator(
        onRefresh: _load,
        child: ProPage(
          bottom: 96,
          children: [
            _phaseCard(v['self_attendance'] == true),
            gap,
            // ڕوونکردنەوەی گشتی + ئاگاداری کاتێک گۆڕانکاری پاشەکەوت نەکراوە
            ProCard(
              color: _dirty ? Color.alphaBlend(attOrange.withValues(alpha: .08), AppColors.surface) : null,
              border: _dirty ? attOrange.withValues(alpha: .4) : null,
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              child: _dirty
                  ? ProHint('گۆڕانکارییەکانت هێشتا پاشەکەوت نەکراون. لە خوارەوە «پاشەکەوتکردن» دابگرە.',
                      icon: Icons.edit_note_rounded, color: attOrange)
                  : const ProHint('هەر شتێک لێرە بکوژێنیتەوە بۆ هەموو کرێکار و چاودێرەکان ناچالاک دەبێت، و سێرڤەر خۆی جێبەجێی دەکات. '
                      'دوای گۆڕین «پاشەکەوتکردن» دابگرە.'),
            ),
            gap,
            // 🧩 بەشەکان وەک کارت؛ هەر یەکە پەڕەیەکی جیا دەکاتەوە. هەموو ڕیزێک پڕە
            EvenGrid(cols: (w) => (w / 270).floor().clamp(1, 4), gap: desk ? 16 : 12, children: [
              for (final (i, g) in _groups(v).indexed) _groupTile(g, i),
            ]),
          ],
        ),
      ),
    );
  }
}

/// ڕیزێکی سەر بە سویچی پێشوو (ژمارە یان تێبینی): هێڵی جیاکەرەوەی پێش نایەت
class _Sub extends StatelessWidget {
  const _Sub(this.child);

  final Widget child;

  @override
  Widget build(BuildContext context) => child;
}

/// بەشێکی ڕێکخستن: ئایکۆن، ناو، ناوەڕۆک و ئەو سویچانەی بۆ «چەند چالاکە» دەژمێردرێن
class _G {
  const _G(this.icon, this.title, this.children, {this.hint, this.intro, this.plain = false, this.keys = const []});

  final IconData icon;
  final String title;
  final List<Widget> children;
  final String? hint;

  /// ڕوونکردنەوەیەکی وێنەیی پێش ڕیزەکان
  final Widget? intro;

  /// ناوەڕۆکەکە خۆی پانێڵی هەیە
  final bool plain;
  final List<String> keys;
}
