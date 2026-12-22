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
import '../../services/features.dart';
import '../../services/guides_pdf.dart';
import '../../services/file_export.dart';
import '../../services/ops_service.dart';
import '../attendance_widgets.dart';
import '../attendance_points_screen.dart';
import 'app_errors_screen.dart';
import 'audit_screen.dart';
import '../../theme.dart';
import '../../widgets/att_alert.dart';

class ControlTab extends StatefulWidget {
  const ControlTab({super.key});

  @override
  State<ControlTab> createState() => _ControlTabState();
}

class _ControlTabState extends State<ControlTab> with AutomaticKeepAliveClientMixin {
  Map<String, dynamic>? _values;
  bool _saving = false;
  bool _dirty = false;
  bool _cleaning = false;
  String? _backupProgress;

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

  static IconData _notifIcon(String g) => switch (g) {
        'requests' => Icons.inbox_rounded,
        'leaves' => Icons.event_busy_rounded,
        'overtime' => Icons.more_time_rounded,
        'faces' => Icons.face_rounded,
        'complaints' => Icons.campaign_rounded,
        'repairs' => Icons.build_circle_rounded,
        'field' => Icons.gps_not_fixed_rounded,
        'expiring' => Icons.event_busy_rounded,
        'weekly' => Icons.summarize_rounded,
        'monthly' => Icons.calendar_month_rounded,
        _ => Icons.assignment_late_rounded,
      };

  /// تیمەکان بۆ پایلۆتی قۆناغی ٢
  List<AttTeam>? _teams;
  final Set<String> _teamBusy = {};

  Future<void> _loadTeams() async {
    try {
      final t = await AttendanceService.teams();
      if (mounted) setState(() => _teams = t);
    } catch (e) {
      debugPrint('⚠️ teams: $e');
    }
  }

  Future<void> _setTeamPhase(AttTeam t, bool on) async {
    setState(() => _teamBusy.add(t.key));
    try {
      await AttendanceService.setTeamPhase2(t.key, on);
      await _loadTeams();
      if (mounted) attSnack(context, on ? '«${t.name}» چووە قۆناغی ٢ ✅' : '«${t.name}» گەڕایەوە قۆناغی ١ ✅');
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
      attSnack(context, r == 'ok' ? 'پاشەکەوت کرا ✅ — بۆ هەمووان جێبەجێ دەبێت' : 'تەنها ئەدمین دەتوانێت', ok: r == 'ok');
      if (r == 'ok') setState(() => _dirty = false);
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

  /// ئەدمین: APK ـی نوێ بار دەکات؛ هەموو مۆبایلەکان لە کاتی کردنەوەدا ئاگادار دەبن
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
    final build = int.tryParse(buildCtl.text.trim());
    if (ok != true || build == null || !mounted) return;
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
            ? 'فایلەکە زۆر گەورەیە (Supabase تا ٥٠ MB وەردەگرێت)'
            : friendlyError(e, 'بار نەکرا'), ok: false);
      }
    } finally {
      if (mounted) setState(() => _publishing = false);
    }
  }

  Future<void> _backup() async {
    setState(() => _backupProgress = 'ئامادەکردن…');
    try {
      final bytes = await Backup.build(onProgress: (t, n) {
        if (mounted) setState(() => _backupProgress = '$t: $n ڕیز');
      });
      final now = DateTime.now();
      final name = 'backup_${now.year}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}.zip';
      final path = await exportFile(bytes, name, mime: 'application/zip', subject: 'Backup', open: false);
      if (mounted) attSnack(context, path == null ? 'پشتگیری ئامادەیە ✅' : 'پاشەکەوت کرا ✅ $path');
    } catch (e) {
      debugPrint('⚠️ backup: $e');
      if (mounted) attSnack(context, friendlyError(e), ok: false);
    } finally {
      if (mounted) setState(() => _backupProgress = null);
    }
  }

  void _set(String key, Object value) => setState(() {
        _values![key] = value;
        _dirty = true;
      });

  /// ئایکۆن لەناو چوارگۆشەیەکی خڕی سەوزی کاڵ (وەک ڕێکخستنەکانی ڕێبەری کەلار)
  static Widget iconBox(IconData icon, {bool on = true}) => Container(
        width: 42,
        height: 42,
        decoration: BoxDecoration(
          color: on ? AppColors.mint : AppColors.wash,
          borderRadius: BorderRadius.circular(AppRadius.md),
        ),
        child: Icon(icon, size: 22, color: on ? AppColors.brand : AppColors.muted),
      );

  Widget _switch(String key, String title, String subtitle, IconData icon) => SwitchListTile(
        secondary: iconBox(icon, on: _values![key] == true),
        title: Text(title, style: const TextStyle(fontWeight: FontWeight.w800)),
        subtitle: Text(subtitle, style: const TextStyle(fontSize: AppText.sm)),
        value: _values![key] == true,
        onChanged: (v) => _set(key, v),
      );

  Widget _number(String key, String title, String unit, int min, int max, {bool enabled = true, int step = 1}) {
    final v = (_values![key] as num?)?.toInt() ?? min;
    return ListTile(
      enabled: enabled,
      contentPadding: const EdgeInsetsDirectional.only(start: 72, end: 4),
      title: Text(title, style: const TextStyle(fontSize: AppText.md)),
      trailing: Row(mainAxisSize: MainAxisSize.min, children: [
        IconButton(tooltip: 'کەمکردنەوە', 
          onPressed: !enabled || v <= min ? null : () => _set(key, (v - step).clamp(min, max)),
          icon: const Icon(Icons.remove_circle_outline_rounded),
        ),
        SizedBox(
          width: 64,
          child: Text('$v $unit', textAlign: TextAlign.center, style: const TextStyle(fontWeight: FontWeight.w900)),
        ),
        IconButton(tooltip: 'زیادکردن', 
          onPressed: !enabled || v >= max ? null : () => _set(key, (v + step).clamp(min, max)),
          icon: const Icon(Icons.add_circle_outline_rounded),
        ),
      ]),
    );
  }

  /// 🚦 قۆناغی کار: ١ = تەنها چاودێر ئامادەنەبوون دەنێرێت، ٢ = کرێکاران خۆیان دوگمەی کار دادەگرن.
  /// یەکسەر پاشەکەوت دەکرێت (دوای پرسیار)، جیا لە سویچەکانی تر.
  bool _phaseSaving = false;

  Future<void> _setPhase(bool phase2) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AttAlert(
        title: Text(phase2 ? 'چوونە قۆناغی دووەم؟' : 'گەڕانەوە بۆ قۆناغی یەکەم؟'),
        content: Text(phase2
            ? 'کرێکار و شۆفێرەکان لە ئەپەکەی خۆیانەوە دوگمەی «دەستپێکردنی کار» دادەگرن '
                '(سێلفی، شوێن، پشکنین). چاودێر هێشتا ئامادەنەبوون دەنێرێت و ڕەنگی «هاتوو/نەهاتوو» دەبینێت.\n\n'
                'پێش ئەمە دڵنیابە هەمووان ئەپەکەیان دامەزراندووە و ئەکاونتیان هەیە.'
            : 'دوگمەی کار لە ئەپی کرێکاران لادەبرێت. تەنها چاودێر ئەوانەی نەهاتوون نیشانە دەکات و دەینێرێت.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('نا')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: Text(phase2 ? 'چوونە قۆناغی دووەم' : 'گەڕانەوە بۆ قۆناغی یەکەم')),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    setState(() => _phaseSaving = true);
    try {
      final r = await FeatureService.save({'self_attendance': phase2});
      if (!mounted) return;
      if (r == 'ok') {
        setState(() => _values = {..._values!, 'self_attendance': phase2});
        attSnack(context, phase2 ? 'قۆناغی دووەم چالاک کرا ✅' : 'قۆناغی یەکەم چالاک کرا ✅');
      } else {
        attSnack(context, 'تەنها ئەدمین دەتوانێت', ok: false);
      }
    } catch (e) {
      if (mounted) attSnack(context, friendlyError(e, 'پاشەکەوت نەکرا'), ok: false);
    } finally {
      if (mounted) setState(() => _phaseSaving = false);
    }
  }

  /// 📱 قۆناغی ٢: ئامادەبوونی خۆکاری خاوەن مۆبایل
  bool _autoSaving = false;

  Future<void> _setPhoneAuto(bool on) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AttAlert(
        title: Text(on ? 'ئامادەبوونی خۆکاری خاوەن مۆبایل؟' : 'گەڕانەوە بۆ ناردنی چاودێر؟'),
        content: Text(on
            ? 'کرێکار و شۆفێری خاوەن مۆبایل کاتێک گەیشتنە لای چاودێر و دوگمەی «دەستپێکردنی کار»یان داگرت، ئامادە تۆمار دەکرێن. '
                'ئەوەی تا کۆتایی شەفت دوگمەکەی دانەگرێت، خۆکار ئامادەنەبوو دەبێت.\n\n'
                'چاودێر تەنها بێ مۆبایلەکان و خۆی دەنێرێت. ئەمە لە شەفتی داهاتووەوە دەست پێدەکات.\n\n'
                '⚠️ پێش ئەمە دڵنیابە هەموو خاوەن مۆبایلەکان ئەپەکەیان هەیە و دەزانن دوگمەکە دابگرن، '
                'و ئەوانەی مۆبایلیان نییە لە پرۆفایلەکەیان «مۆبایلی زیرەک» ناچالاک کراوە.'
            : 'چاودێر دووبارە ئامادەبوونی هەمووان دەنێرێت، و ئامادەنەبوونی خۆکار ناوەستێت.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('نا')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: Text(on ? 'هەڵکردن' : 'گەڕانەوە')),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    setState(() => _autoSaving = true);
    try {
      final r = await FeatureService.setPhoneAuto(on);
      if (!mounted) return;
      if (r == 'ok') {
        setState(() => _values = {..._values!, 'phone_auto_attendance': on});
        attSnack(context, on ? 'ئامادەبوونی خۆکار چالاک کرا ✅' : 'چاودێر دووبارە هەمووان دەنێرێت ✅');
      } else {
        attSnack(context, 'تەنها ئەدمین دەتوانێت', ok: false);
      }
    } catch (e) {
      if (mounted) attSnack(context, friendlyError(e, 'پاشەکەوت نەکرا'), ok: false);
    } finally {
      if (mounted) setState(() => _autoSaving = false);
    }
  }

  Widget _phaseCard(bool phase2) => Card(
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Row(children: [
              iconBox(Icons.flag_rounded, on: true),
              const SizedBox(width: 12),
              const Expanded(
                child: Text('قۆناغی کار', style: TextStyle(fontWeight: FontWeight.w900, fontSize: AppText.lg)),
              ),
              if (_phaseSaving) const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2)),
            ]),
            const SizedBox(height: 12),
            SegmentedButton<bool>(
              segments: const [
                ButtonSegment(value: false, label: Text('قۆناغی ١: چاودێر'), icon: Icon(Icons.fact_check_rounded)),
                ButtonSegment(value: true, label: Text('قۆناغی ٢: کرێکار خۆی'), icon: Icon(Icons.touch_app_rounded)),
              ],
              selected: {phase2},
              onSelectionChanged: _phaseSaving ? null : (s) => _setPhase(s.first),
            ),
            if (phase2) ...[
              const SizedBox(height: 8),
              SwitchListTile(
                key: const Key('phone-auto-switch'),
                contentPadding: EdgeInsets.zero,
                secondary: _autoSaving
                    ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2))
                    : const Icon(Icons.phone_android_rounded),
                title: const Text('خاوەن مۆبایل خۆی ئامادە دەبێت',
                    style: TextStyle(fontWeight: FontWeight.w800)),
                subtitle: const Text(
                    'بە دوگمەی «دەستپێکردنی کار». چاودێر تەنها بێ مۆبایلەکان و خۆی دەنێرێت.',
                    style: TextStyle(fontSize: AppText.sm)),
                value: _values?['phone_auto_attendance'] == true,
                onChanged: _autoSaving ? null : _setPhoneAuto,
              ),
            ],
            if (!phase2 && _teams != null && _teams!.isNotEmpty) ...[
              const SizedBox(height: 12),
              const Text('پایلۆت: ئەم تیمانە پێشتر بچنە قۆناغی ٢',
                  style: TextStyle(fontWeight: FontWeight.w800, fontSize: AppText.md)),
              for (final t in _teams!)
                SwitchListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  title: Text(t.name, style: const TextStyle(fontWeight: FontWeight.w700)),
                  subtitle: Text(t.selfAttendance ? 'قۆناغی ٢ — کرێکار خۆی' : 'قۆناغی ١ — چاودێر',
                      style: TextStyle(fontSize: AppText.sm, color: t.selfAttendance ? attGreen : AppColors.muted)),
                  value: t.selfAttendance,
                  onChanged: _teamBusy.contains(t.key) ? null : (v) => _setTeamPhase(t, v),
                ),
            ],
            const SizedBox(height: 10),
            Text(
              phase2
                  ? 'ئێستا: کرێکار و شۆفێرەکان خۆیان دوگمەی «دەستپێکردنی کار» دادەگرن؛ چاودێر دەبینێت کێ هاتووە و ئامادەنەبوون دەنێرێت.'
                  : 'ئێستا: تەنها چاودێر ئەو کرێکار و شۆفێرانە نیشانە دەکات کە نەهاتوون و دەینێرێت. ئەپی کرێکار دوگمەی کاری تێدا نییە.',
              style: const TextStyle(fontSize: AppText.sm, height: 1.6),
            ),
          ]),
        ),
      );

  /// بەش: ناونیشان (ئایکۆن + ناو + ڕوونکردنەوە) لە دەرەوە، ناوەڕۆک لەناو کارتێکی سپی خڕ، هێڵ لە نێوانیان
  Widget _group(IconData icon, String title, List<Widget> children, {String? hint}) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(8, 20, 8, 8),
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Icon(icon, size: 20, color: AppColors.brand),
              const SizedBox(width: 8),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(title, style: const TextStyle(fontWeight: FontWeight.w900, fontSize: AppText.lg)),
                  if (hint != null) Text(hint, style: TextStyle(fontSize: AppText.sm, color: AppColors.muted)),
                ]),
              ),
            ]),
          ),
          Card(
            margin: EdgeInsets.zero,
            clipBehavior: Clip.antiAlias,
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Column(children: [
                for (final (i, c) in children.indexed) ...[
                  // هێڵ تەنها پێش سویچ/دوگمەیەکی نوێ، نەک پێش ژمارە و تێبینییەکانی هەمان سویچ
                  if (i > 0 && c is! _Sub) const Divider(height: 1, indent: 72),
                  c is _Sub ? c.child : c,
                ],
              ]),
            ),
          ),
        ],
      );

  Widget _hint(String text) => Padding(
        padding: const EdgeInsetsDirectional.fromSTEB(72, 0, 16, 8),
        child: Text(text, style: TextStyle(fontSize: AppText.sm, color: Theme.of(context).hintColor)),
      );

  Widget _tool(IconData icon, String title, String subtitle, Widget trailing, VoidCallback? onTap) => ListTile(
        leading: iconBox(icon),
        title: Text(title, style: const TextStyle(fontWeight: FontWeight.w800)),
        subtitle: Text(subtitle, style: const TextStyle(fontSize: AppText.sm)),
        trailing: trailing,
        onTap: onTap,
      );

  /// بەشەکانی ڕێکخستن (هەر یەکە کارتێکە و پەڕەی خۆی هەیە)
  List<_G> _groups(Map<String, dynamic> v) => [
        _G(Icons.build_rounded, 'ئامرازەکان', [
                  _tool(Icons.bug_report_rounded, 'هەڵەکانی ئەپ',
                      'ئەو هەڵانەی لەسەر مۆبایلی کرێکار و چاودێران ڕوویانداوە', const Icon(Icons.chevron_right_rounded),
                      () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const AppErrorsScreen()))),
                  _tool(Icons.history_rounded, 'تۆماری گۆڕانکارییەکان',
                      'کێ، کەی، چی گۆڕی: ئامادەنەبوون، پارە، کرێکاران، ڕێکخستن', const Icon(Icons.chevron_right_rounded),
                      () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const AuditScreen()))),
                  _tool(
                      Icons.backup_rounded,
                      'پشتگیری (Backup)',
                      _backupProgress ??
                          'هەموو داتاکان دەکاتە فایلێکی zip. هەفتانە جارێک بیکە و لە شوێنێکی پارێزراو هەڵیبگرە.',
                      _backupProgress != null ? _spin : const Icon(Icons.download_rounded),
                      _backupProgress != null ? null : _backup),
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
                      if (path != null && mounted) attSnack(context, 'پاشەکەوت کرا لە Downloads: $path');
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
        if (_notifOff != null) _G(Icons.notifications_rounded, 'ئاگادارکردنەوەکانی ئەم مۆبایلە',
                      hint: 'کاتێک شتێکی نوێ دێت لەسەر مۆبایلەکەت دەردەکەوێت؛ دەستی لێ بدە، بەشەکەی دەکرێتەوە. '
                          'ئەم ڕێکخستنە یەکسەر پاشەکەوت دەبێت و تەنها بۆ ئەم مۆبایلەیە.',
                      [
                        for (final MapEntry(key: g, value: (title, sub)) in AdminAlerts.groups.entries)
                          SwitchListTile(
                            secondary: iconBox(_notifIcon(g), on: !_notifOff!.contains(g)),
                            title: Text(title, style: const TextStyle(fontWeight: FontWeight.w800)),
                            subtitle: Text(sub, style: const TextStyle(fontSize: AppText.sm)),
                            value: !_notifOff!.contains(g),
                            onChanged: (v) {
                              setState(() => v ? _notifOff!.remove(g) : _notifOff!.add(g));
                              AdminAlerts.setGroup(g, v).then((_) => PushService.syncSettings());
                            },
                          ),
                      ], keys: const []),
        _G(Icons.face_rounded, 'ناسینەوەی کرێکار', hint: 'سێلفی، ڕووخسار و GPS لە کاتی دەستپێکردنی کار', [
                  _switch('checkin_selfie', 'سێلفی لە کاتی دەستپێکردن', 'کرێکار پێش دەستپێکردنی کار وێنەی خۆی دەگرێت',
                      Icons.camera_front_rounded),
                  _switch('face_reference', 'وێنەی سەرەکی',
                      'دوای دامەزراندن کرێکار وێنەیەکی ڕوون دەگرێت؛ تا پەسەند نەکرێت دەست بە کار ناکات',
                      Icons.face_retouching_natural_rounded),
                  _switch('liveness', 'پشکنینی زیندوویی',
                      'لە کاتی سێلفی دەبێت چاو بتروکێنێت و سەری بسووڕێنێت (وێنەی چاپکراو قبوڵ ناکرێت)',
                      Icons.visibility_rounded),
                  _switch('face_match', 'بەراوردی خۆکاری ڕووخسار',
                      'مۆبایلی کرێکار سێلفییەکە بە وێنەی سەرەکی بەراورد دەکات. لە خوار سنوورەکە، '
                          '«لەوانەیە کەسێکی تر بێت» بۆ ئێوە دەردەکەوێت؛ هیچ سزایەک خۆکار نییە. (تەنها ئەندرۆید و ئایفۆن)',
                      Icons.face_unlock_rounded),
                  _Sub(_number('face_match_min', 'سنووری لێکچوون', '٪', 20, 95,
                      enabled: v['face_match'] == true, step: 5)),
                  _switch('block_mock_location', 'ڕێگری لە GPSی ساختە',
                      'ئەگەر بەرنامەی Fake GPS لە مۆبایلەکەدا بێت کرێکار ناتوانێت دەست بە کار بکات؛ هەر هەوڵێک بۆ ئەدمین دەردەکەوێت',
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
                  _Sub(_number('track_keep_days', 'چەند ڕۆژ هەڵبگیرێت', 'ڕۆژ', 7, 90,
                      enabled: v['detailed_tracking'] == true, step: 7)),
                  _Sub(_number('stop_radius', 'وەستان: لە ناو چەند مەتردا', 'م', 3, 100,
                      enabled: v['detailed_tracking'] == true)),
                  _Sub(_hint('GPSی مۆبایل کاتێک کەسەکە وەستاوە ±٥–٢٠ مەتر دەلەرزێت. ژمارەی بچووک (وەک ٤) واتە زۆربەی '
                      'وەستانەکان وەک جووڵە دەژمێردرێن. بۆ ئەنجامی ڕاست ١٥–٢٥ م باشترە.')),
                  _switch('attendance_point', 'شوێنی ناردنی ئامادەبوون',
                      'بۆ هەر کەسێک بەجیا لەسەر نەخشە شوێن و تیرەیەک دیاری دەکەیت. ئەو کەسە تەنها لە ناو ئەو بازنەیەوە '
                          'دەتوانێت ئامادەبوون بنێرێت: چاودێر (لیست و ئامادەبوونی خۆی) و کرێکار (دەستپێکردنی کار). '
                          'ئەوانەی شوێنیان بۆ دانەنراوە سنووردار نین.',
                      Icons.share_location_rounded),
                  _Sub(ListTile(
                    key: const Key('open-attendance-points'),
                    contentPadding: const EdgeInsetsDirectional.only(start: 72, end: 8),
                    leading: Icon(Icons.map_rounded, color: AppColors.fg(Color(0xFF1565C0))),
                    title: const Text('شوێنەکان لەسەر نەخشە', style: TextStyle(fontWeight: FontWeight.w800)),
                    subtitle: const Text('دانان و گۆڕینی شوێنی هەر کەسێک', style: TextStyle(fontSize: AppText.sm)),
                    trailing: const Icon(Icons.chevron_right_rounded),
                    onTap: () => Navigator.of(context)
                        .push(MaterialPageRoute(builder: (_) => const AttendancePointsScreen())),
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
                      'ئەگەر مۆبایل ماوەیەک لە یەک شوێن (٦٠ مەتر) نەجووڵا، داوای سێلفی دەکرێت. '
                          'ئەگەر مۆبایلەکەی جێهێشتبێت، وەڵام نادرێتەوە و بۆ ئەدمین دەردەکەوێت.',
                      Icons.phone_android_rounded),
                  _Sub(_number('stationary_minutes', 'دوای چەند خولەک وەستان', 'خولەک', 10, 120,
                      enabled: v['stationary_check'] == true, step: 5)),
                ], keys: const ['random_checks', 'stationary_check']),
        _G(Icons.person_rounded, 'ئەپی کرێکار: مۆڵەت و پارە', [
                  _switch('leave_requests', 'داوای مۆڵەت لە ئەپی کرێکار',
                      'کرێکار خۆی داوای مۆڵەت دەکات؛ ئەدمین پەسەندی دەکات', Icons.event_busy_rounded),
                  _switch('leave_password', 'پاسۆرد بۆ جێهێشتنی کار',
                      'کاتێک کرێکار پێش کات کار جێدەهێڵێت دەبێت پاسۆردەکەی بنووسێت', Icons.password_rounded),
                  _switch('worker_sees_money', 'کرێکار مووچەی خۆی دەبینێت',
                      'مووچە، لێبڕینی ئامادەنەبوون و کۆی پارە لە «ئەکاونتەکەم»', Icons.payments_rounded),
                  _switch('worker_sees_fines', 'کرێکار لێبڕین و ئیزافی دەبینێت', 'لیستی لێبڕین و ئیزافییەکان لەگەڵ هۆکار',
                      Icons.receipt_long_rounded),
                ], keys: const ['leave_requests', 'leave_password', 'worker_sees_money', 'worker_sees_fines']),
        _G(Icons.badge_rounded, 'چاودێرەکان', [
                  _switch('absence_deadline', 'کۆتا کاتی ئامادەنەبوون',
                      'ئەگەر کوژایەوە چاودێر هەر کاتێک دەتوانێت ئامادەنەبوون بنێرێت', Icons.lock_clock_rounded),
                  _switch('supervisor_requests', 'داوای زیادکردن و لابردنی کرێکار', 'چاودێر دەتوانێت داواکاری بنێرێت',
                      Icons.person_add_alt_1_rounded),
                  _switch('supervisor_adjustments', 'چاودێر ئیزافی و لێبڕین تۆمار دەکات', 'ئەگەر کوژایەوە تەنها ئەدمین',
                      Icons.edit_note_rounded),
                  _switch('supervisor_tracking', 'ڕێڕەوی چاودێران',
                      'دوای ناردنی لیستی غیابات، شوێن و ڕێڕەوی چاودێر تا کۆتایی شەفت تۆمار دەکرێت. '
                          'لە نەخشە، تیمی «چاودێران» هەڵبژێرە (لە قۆناغی یەکیشدا).',
                      Icons.route_rounded),
                ], keys: const ['absence_deadline', 'supervisor_requests', 'supervisor_adjustments', 'supervisor_tracking']),
        _G(Icons.calculate_rounded, 'ژماردنی مووچە', [
                  _switch('pay_by_days', 'ڕۆژی کار لە لیستی ئامادەبوونەوە',
                      'مووچە = ڕۆژی کار × مووچەی ڕۆژانە. ڕۆژی کار = ڕۆژانی ئامادە + هەینی و پشووەکان + مۆڵەت. '
                          'ڕۆژێک کە هیچ تۆمارێکی نییە پارەی بۆ نادرێت. ئەگەر کوژاوە بێت: ٣٠ ڕۆژ − ئامادەنەبوون',
                      Icons.calendar_month_rounded),
                  _switch('rest_day_overtime', 'کارکردن لە هەینی و پشوو = ئیزافی',
                      'ئەگەر کوژاوە بێت (بنەڕەت): هەینی بەشێکە لە ٣٠ ڕۆژەکە. ئەگەر هەڵبکرێت: هەر کەسێک لە هەینی یان پشوو '
                          'کار بکات ڕۆژێکی ئیزافی وەردەگرێت',
                      Icons.weekend_rounded),
                ], keys: const ['pay_by_days', 'rest_day_overtime']),
        _G(Icons.campaign_rounded, 'ئاگادارییەکان', [
                  _switch('together_alerts', 'دوو مۆبایل پێکەوە', 'کاتێک دوو مۆبایل هەموو ڕۆژەکە پێکەوە بوون',
                      Icons.phonelink_ring_rounded),
                  _switch('mismatch_alerts', 'چاودێر و ئەپ یەک ناڵێن',
                      'ئامادەنەبوون بەڵام دوگمەی داگرتووە، یان بە پێچەوانەوە', Icons.compare_arrows_rounded),
                ], keys: const ['together_alerts', 'mismatch_alerts']),
        _G(Icons.photo_library_rounded, 'وێنەکان', [
                  _number('selfie_keep_days', 'سێلفی دوای چەند ڕۆژ بسڕدرێتەوە', 'ڕۆژ', 14, 365, step: 7),
                  _Sub(_hint('Supabaseی بێبەرامبەر تەنها ١ گیگابایت شوێنی وێنەی هەیە. ئەپی ئەدمین ڕۆژانە سێلفییە کۆنەکان '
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
    final on = g.keys.where((k) => v[k] == true).length;
    final isNotif = g.keys.isEmpty && g.title.startsWith('ئاگادارکردنەوەکانی');
    final notifOn = isNotif ? AdminAlerts.groups.keys.where((k) => !(_notifOff ?? const {}).contains(k)).length : 0;
    final items = g.children.where((c) => c is! _Sub).length;
    final (String sum, Color col) = g.keys.isNotEmpty
        ? ('$on لە ${g.keys.length} چالاکە', on == 0 ? AppColors.muted : on == g.keys.length ? attGreen : attOrange)
        : isNotif
            ? ('$notifOn لە ${AdminAlerts.groups.length} چالاکە', notifOn == 0 ? AppColors.muted : attGreen)
            : ('$items بڕگە', AppColors.brand);
    return Material(
      color: AppColors.surface,
      borderRadius: BorderRadius.circular(AppRadius.xl),
      child: InkWell(
        key: ValueKey('control-group-$i'),
        borderRadius: BorderRadius.circular(AppRadius.xl),
        onTap: () => _openGroup(g.title),
        child: Container(
          constraints: const BoxConstraints(minHeight: 128),
          padding: const EdgeInsets.fromLTRB(13, 12, 13, 11),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(AppRadius.xl),
            border: Border.all(color: AppColors.line),
          ),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                    color: AppColors.brand.withValues(alpha: .10), borderRadius: BorderRadius.circular(AppRadius.md)),
                child: Icon(g.icon, size: 21, color: AppColors.brand),
              ),
              const Spacer(),
              if (g.keys.isNotEmpty || isNotif)
                Container(
                  width: 9,
                  height: 9,
                  decoration: BoxDecoration(color: col, shape: BoxShape.circle),
                ),
              const SizedBox(width: 4),
              Icon(Icons.chevron_right_rounded, size: 20, color: AppColors.muted),
            ]),
            const SizedBox(height: 16),
            Text(g.title,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontWeight: FontWeight.w900, fontSize: AppText.md, height: 1.3)),
            const SizedBox(height: 3),
            Text(sum, style: TextStyle(fontSize: AppText.sm, fontWeight: FontWeight.w800, color: col)),
          ]),
        ),
      ),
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
              appBar: AppBar(title: Text(title, style: const TextStyle(fontWeight: FontWeight.w900))),
              floatingActionButton: _dirty
                  ? FloatingActionButton.extended(
                      heroTag: 'control-save-page',
                      backgroundColor: AppColors.fill(attGreen),
                      foregroundColor: Colors.white,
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
                  : Align(
                      alignment: Alignment.topCenter,
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 760),
                        child: ListView(
                          padding: const EdgeInsets.fromLTRB(12, 0, 12, 96),
                          children: [_group(g.icon, g.title, g.children, hint: g.hint)],
                        ),
                      ),
                    ),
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
    return Scaffold(
      floatingActionButton: _dirty
          ? FloatingActionButton.extended(
              heroTag: 'control-save',
              backgroundColor: AppColors.fill(attGreen),
              foregroundColor: Colors.white,
              onPressed: _saving ? null : _save,
              icon: _saving
                  ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                  : const Icon(Icons.save_rounded),
              label: const Text('پاشەکەوتکردن'),
            )
          : null,
      body: RefreshIndicator(
        onRefresh: _load,
        child: Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 880),
            child: ListView(
              padding: const EdgeInsets.fromLTRB(12, 10, 12, 96),
              children: [
                _phaseCard(v['self_attendance'] == true),
                const SizedBox(height: 4),
                // ڕوونکردنەوەی گشتی + ئاگاداری کاتێک گۆڕانکاری پاشەکەوت نەکراوە
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: _dirty ? attOrange.withValues(alpha: 0.10) : AppColors.brand.withValues(alpha: 0.06),
                    borderRadius: BorderRadius.circular(AppRadius.lg),
                  ),
                  child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Icon(_dirty ? Icons.edit_note_rounded : Icons.info_outline_rounded,
                        size: 20, color: _dirty ? attOrange : AppColors.brand),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        _dirty
                            ? 'گۆڕانکارییەکانت هێشتا پاشەکەوت نەکراون. لە خوارەوە «پاشەکەوتکردن» دابگرە.'
                            : 'هەر شتێک لێرە بکوژێنیتەوە بۆ هەموو کرێکار و چاودێرەکان ناچالاک دەبێت، و سێرڤەر خۆی جێبەجێی دەکات. '
                                'دوای گۆڕین «پاشەکەوتکردن» دابگرە.',
                        style: TextStyle(
                            fontSize: AppText.sm,
                            color: _dirty ? attOrange : null,
                            fontWeight: _dirty ? FontWeight.w700 : null),
                      ),
                    ),
                  ]),
                ),

                const SizedBox(height: 12),
                // 🧩 بەشەکان وەک کارت؛ هەر یەکە پەڕەیەکی جیا دەکاتەوە
                LayoutBuilder(builder: (context, c) {
                  final gs = _groups(v);
                  final cols = c.maxWidth >= 760 ? 3 : 2;
                  final w = (c.maxWidth - (cols - 1) * 10) / cols;
                  return Wrap(spacing: 10, runSpacing: 10, children: [
                    for (final (i, g) in gs.indexed) SizedBox(width: w, child: _groupTile(g, i)),
                  ]);
                }),
              ],
            ),
          ),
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
  const _G(this.icon, this.title, this.children, {this.hint, this.keys = const []});

  final IconData icon;
  final String title;
  final List<Widget> children;
  final String? hint;
  final List<String> keys;
}
