// 👤 داواکاریی ئەکاونت: بەشێکی جیا بۆ ئەو کەسانەی ئەکاونتیان دروست کردووە و چاوەڕێی پەسەندکردنن.
//   • ئەگەر ژمارەی مۆبایلەکە هی کرێکارێک بێت ← پەسەندکردن بە یەک دەستلێدان
//   • ڕۆڵی تر (چاودێر/سەرپەرشتیار/کرێکارێکی تر) یان ڕەتکردنەوە
import 'package:flutter/material.dart';

import '../../services/account_requests.dart';
import '../../services/admin_tools.dart' show AdminAlerts;
import '../../services/attendance_service.dart';
import '../../services/staff_list_excel.dart' show staffPlace;
import '../../theme.dart';
import '../../widgets/pro_ui.dart';
import '../../widgets/pro_frame.dart';
import '../attendance_widgets.dart';
import '../../widgets/att_alert.dart';
import '../../widgets/refresh_bus.dart';

class AccountRequestsScreen extends StatefulWidget {
  const AccountRequestsScreen({super.key, required this.teams, this.embedded = false, this.onChanged});

  final List<AttTeam> teams;

  /// لە ناو بەشی «کارمەندان» ی پانێڵ: بێ شریتی سەرەوە
  final bool embedded;

  /// دوای هەر نوێکردنەوەیەک (بۆ ژمارەی سەر بەشەکە)
  final VoidCallback? onChanged;

  @override
  State<AccountRequestsScreen> createState() => _AccountRequestsScreenState();
}

class _AccountRequestsScreenState extends State<AccountRequestsScreen> with RefreshOn {
  @override
  void onRefreshAll() => _load();

  List<AccountRequest>? _items;
  List<DeviceRequest> _devices = const [];
  String? _error;
  final _busy = <String>{};

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final (l, d) = await (AccountRequest.load(), DeviceRequest.load()).wait;
      if (!mounted) return;
      setState(() {
        _items = l;
        _devices = d;
        _error = null;
      });
      widget.onChanged?.call();
    } catch (e) {
      if (mounted) setState(() => _error = friendlyError(e, 'لیستەکە نەهات'));
    }
  }

  static String _ago(DateTime t) {
    final d = DateTime.now().difference(t);
    if (d.inMinutes < 1) return 'ئێستا';
    if (d.inMinutes < 60) return '${d.inMinutes} خولەک لەمەوبەر';
    if (d.inHours < 24) return '${d.inHours} کاتژمێر لەمەوبەر';
    if (d.inDays < 30) return '${d.inDays} ڕۆژ لەمەوبەر';
    return AttendanceService.dmy(t);
  }

  Future<void> _run(AccountRequest r, Future<String> Function() action, String done) async {
    setState(() => _busy.add(r.id));
    try {
      final res = await action();
      AdminAlerts.recount();
      if (!mounted) return;
      if (res == 'ok') {
        attSnack(context, done);
        setState(() => _items = _items?.where((x) => x.id != r.id).toList());
      } else {
        attSnack(
          context,
          res == 'not_found' ? 'ئەم داواکارییە پێشتر یەکلایی کراوەتەوە' : AttendanceService.message(res),
          ok: false,
        );
        _load();
      }
    } catch (e) {
      if (mounted) attSnack(context, friendlyError(e), ok: false);
    } finally {
      if (mounted) setState(() => _busy.remove(r.id));
    }
  }

  Future<void> _approveWorker(AccountRequest r) => _run(
    r,
    () => AttendanceService.setUserRole(r.id, 'worker', const [], workerId: r.workerId),
    '${r.name.isEmpty ? 'ئەکاونتەکە' : r.name} وەک کرێکار پەسەند کرا ✅',
  );

  Future<void> _reject(AccountRequest r) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => Directionality(
        textDirection: TextDirection.rtl,
        child: AttAlert(
          icon: Icon(Icons.person_remove_rounded, color: attRed, size: 32),
          title: const Text('ڕەتکردنەوەی داواکاری'),
          content: Text(
            'ئەکاونتی «${r.name.isEmpty ? r.phone : r.name}» دەسڕێتەوە و ناتوانێت بچێتە ژوورەوە.\n'
            'ئەگەر هەڵە بوو، دەتوانێت دووبارە ئەکاونت دروست بکاتەوە.',
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('پاشگەزبوونەوە')),
            FilledButton(
              style: FilledButton.styleFrom(backgroundColor: AppColors.fill(attRed)),
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('ڕەتکردنەوە'),
            ),
          ],
        ),
      ),
    );
    if (ok == true) await _run(r, () => AccountRequest.reject(r.id), 'داواکارییەکە ڕەتکرایەوە');
  }

  /// دیاریکردنی ڕۆڵ بە دەست: کرێکار (هەڵبژاردن لە لیست)، چاودێر (تیمەکان) یان سەرپەرشتیار
  Future<void> _chooseRole(AccountRequest r) async {
    List<AttWorker> workers = const [];
    try {
      workers = (await AttendanceService.workers()).where((w) => w.active).toList();
    } catch (_) {}
    if (!mounted) return;
    var role = 'worker';
    int? workerId = r.workerId;
    final teams = <String>{};
    var query = '';
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => Directionality(
        textDirection: TextDirection.rtl,
        child: StatefulBuilder(
          builder: (ctx, set) => AttAlert(
            title: Text(r.name.isEmpty ? r.phone : r.name),
            content: SizedBox(
              width: 360,
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SegmentedButton<String>(
                      showSelectedIcon: false,
                      segments: const [
                        ButtonSegment(value: 'worker', label: Text('کرێکار'), icon: Icon(Icons.engineering_rounded)),
                        ButtonSegment(value: 'supervisor', label: Text('چاودێر'), icon: Icon(Icons.badge_rounded)),
                        ButtonSegment(
                          value: 'admin',
                          label: Text('سەرپەرشتیار'),
                          icon: Icon(Icons.admin_panel_settings_rounded),
                        ),
                      ],
                      selected: {role},
                      onSelectionChanged: (s) => set(() {
                        role = s.first;
                        workerId = role == 'worker' ? r.workerId : null;
                      }),
                    ),
                    const SizedBox(height: 12),
                    if (role == 'admin')
                      Container(
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: attRed.withValues(alpha: 0.08),
                          borderRadius: BorderRadius.circular(AppRadius.md),
                        ),
                        child: Text(
                          '⚠️ سەرپەرشتیار دەسەڵاتی تەواوی هەیە: مووچە، کرێکاران و هەموو ڕێکخستنەکان.',
                          style: TextStyle(color: AppColors.onTint(attRed), fontWeight: FontWeight.w700),
                        ),
                      ),
                    if (role == 'supervisor') ...[
                      const Text('چاودێری کام تیمە؟', style: TextStyle(fontWeight: FontWeight.w800)),
                      for (final t in widget.teams)
                        CheckboxListTile(
                          contentPadding: EdgeInsets.zero,
                          dense: true,
                          value: teams.contains(t.key),
                          title: Text(t.name),
                          onChanged: (v) => set(() => v == true ? teams.add(t.key) : teams.remove(t.key)),
                        ),
                    ],
                    if (role == 'worker') ...[
                      const Text('کام کرێکارە؟', style: TextStyle(fontWeight: FontWeight.w800)),
                      TextField(
                        decoration: const InputDecoration(
                          isDense: true,
                          prefixIcon: Icon(Icons.search_rounded),
                          hintText: 'گەڕان بە ناو',
                        ),
                        onChanged: (v) => set(() => query = v.trim()),
                      ),
                      SizedBox(
                        height: 240,
                        child: ListView(
                          children: [
                            for (final w in workers.where(
                              (w) => !w.isSupervisor && (query.isEmpty || w.name.contains(query) || w.id == workerId),
                            ))
                              ListTile(
                                dense: true,
                                contentPadding: EdgeInsets.zero,
                                selected: w.id == workerId,
                                leading: Icon(
                                  w.id == workerId ? Icons.check_circle_rounded : Icons.person_outline_rounded,
                                ),
                                title: Text(w.name),
                                subtitle: Text('${w.jobName} • ${staffPlace(w, _teamName)}'),
                                onTap: () => set(() => workerId = w.id),
                              ),
                          ],
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
            actions: [
              TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('پاشگەزبوونەوە')),
              FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('پەسەندکردن')),
            ],
          ),
        ),
      ),
    );
    if (ok != true || !mounted) return;
    if (role == 'supervisor' && teams.isEmpty) {
      attSnack(context, 'لانیکەم یەک تیم هەڵبژێرە', ok: false);
      return;
    }
    if (role == 'worker' && workerId == null) {
      attSnack(context, 'کرێکارەکە هەڵبژێرە', ok: false);
      return;
    }
    final label = switch (role) {
      'admin' => 'سەرپەرشتیار',
      'supervisor' => 'چاودێر',
      _ => 'کرێکار',
    };
    await _run(
      r,
      () => AttendanceService.setUserRole(r.id, role, teams.toList(), workerId: role == 'worker' ? workerId : null),
      'وەک $label پەسەند کرا ✅',
    );
  }

  String _teamName(String key) => widget.teams
      .firstWhere(
        (t) => t.key == key,
        orElse: () => AttTeam(key: key, name: key),
      )
      .name;

  @override
  Widget build(BuildContext context) {
    final items = _items;
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        backgroundColor: widget.embedded ? Colors.transparent : AppColors.paper,
        appBar: widget.embedded ? null : ProBar(
          title: const ProBarTitle('داواکاریی ئەکاونت', subtitle: 'ئەو کەسانەی ئەکاونتیان دروست کردووە و چاوەڕێی تۆن'),
          actions: [IconButton(onPressed: _load, icon: const Icon(Icons.refresh_rounded), tooltip: 'نوێکردنەوە')],
        ),
        body: RefreshIndicator(
          onRefresh: _load,
          child: LayoutBuilder(
            builder: (context, c) {
              final wide = c.maxWidth >= 900;
              if (_error != null && items == null) {
                return ProPage(children: [attErrorView(_error!, _load, card: true)]);
              }
              if (items == null) return const Center(child: CircularProgressIndicator());
              if (items.isEmpty && _devices.isEmpty) {
                return ProPage(children: [
                  attEmptyView(Icons.how_to_reg_rounded, 'هیچ داواکارییەک نییە',
                      hint: 'کاتێک کرێکارێک ئەکاونت دروست دەکات یان داوای ڕێگەپێدانی مۆبایلی نوێ دەکات، لێرە دەردەکەوێت و ئاگادار دەکرێیتەوە.',
                      card: true),
                ]);
              }
              final matched = items.where((r) => r.matched && !r.workerTaken).length;
              final gap = SizedBox(height: wide ? 16 : 12);
              return ProPage(children: [
                if (_devices.isNotEmpty) ...[
                  ProHeading('مۆبایلی نوێ', icon: Icons.phonelink_setup_rounded, color: attBlue, count: _devices.length),
                  const SizedBox(height: 10),
                  attCardGrid([for (final d in _devices) _deviceCard(d)], gap: wide ? 16 : 12, minWidth: 420),
                  gap,
                ],
                if (items.isNotEmpty) ...[
                  _header(items.length, matched),
                  gap,
                  attCardGrid([for (final r in items) _card(r)], gap: wide ? 16 : 12, minWidth: 420),
                ],
              ]);
            },
          ),
        ),
      ),
    );
  }

  Future<void> _runDevice(DeviceRequest d, Future<String> Function() action, String done) async {
    setState(() => _busy.add(d.id));
    try {
      final res = await action();
      AdminAlerts.recount();
      if (!mounted) return;
      if (res == 'ok') {
        attSnack(context, done);
        setState(() => _devices = _devices.where((x) => x.id != d.id).toList());
      } else {
        attSnack(context, AttendanceService.message(res), ok: false);
        _load();
      }
    } catch (e) {
      if (mounted) attSnack(context, friendlyError(e), ok: false);
    } finally {
      if (mounted) setState(() => _busy.remove(d.id));
    }
  }

  Future<void> _denyDevice(DeviceRequest d) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => Directionality(
        textDirection: TextDirection.rtl,
        child: AttAlert(
          title: const Text('ڕەتکردنەوەی مۆبایلی نوێ'),
          content: Text('«${d.workerName ?? d.name}» هەر لەسەر مۆبایلە کۆنەکەی دەتوانێت ئەپەکە بەکاربهێنێت.'),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('پاشگەزبوونەوە')),
            FilledButton(
              style: FilledButton.styleFrom(backgroundColor: AppColors.fill(attRed)),
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('ڕەتکردنەوە'),
            ),
          ],
        ),
      ),
    );
    if (ok == true) await _runDevice(d, () => DeviceRequest.deny(d.id), 'داواکارییەکە ڕەتکرایەوە');
  }

  Widget _deviceCard(DeviceRequest d) {
    final busy = _busy.contains(d.id);
    final title = (d.workerName ?? '').isNotEmpty ? d.workerName! : (d.name.isEmpty ? d.phone : d.name);
    return ProCard(
      key: ValueKey('dev-${d.id}'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              ProIcon(Icons.phonelink_setup_rounded, color: attBlue, size: 44),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title, style: const TextStyle(fontSize: AppText.lg, fontWeight: FontWeight.w800)),
                    const SizedBox(height: 2),
                    Wrap(spacing: 10, children: [
                      if ((d.workerTeam ?? '').isNotEmpty) Text(d.workerTeam!, style: TextStyle(color: AppColors.muted)),
                      if (d.phone.isNotEmpty)
                        Text(d.phone, textDirection: TextDirection.ltr, style: TextStyle(color: AppColors.muted)),
                    ]),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Text(_ago(d.requestedAt), style: TextStyle(fontSize: AppText.sm, color: AppColors.muted)),
            ],
          ),
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(color: attBlue.withValues(alpha: 0.07), borderRadius: BorderRadius.circular(AppRadius.md)),
            child: Text(
              'داوای کردووە لەسەر مۆبایلێکی نوێ بچێتە ژوورەوە'
              '${d.boundAt == null ? '' : '. مۆبایلی پێشووی لە ${AttendanceService.dmy(d.boundAt!)} بەسترابوو'}.',
              style: TextStyle(color: AppColors.muted, fontSize: AppText.sm),
            ),
          ),
          const SizedBox(height: 12),
          if (busy)
            const Center(
              child: Padding(padding: EdgeInsets.all(8), child: CircularProgressIndicator(strokeWidth: 2)),
            )
          else
            Wrap(
              spacing: 8,
              runSpacing: 8,
              alignment: WrapAlignment.end,
              children: [
                FilledButton.icon(
                  key: ValueKey('allow-${d.id}'),
                  style: FilledButton.styleFrom(backgroundColor: AppColors.fill(attGreen)),
                  onPressed: () => _runDevice(
                    d,
                    () => AttendanceService.resetDevice(d.id),
                    'ڕێگە درا ✅ ئێستا دەتوانێت لە مۆبایلە نوێیەکەی بچێتە ژوورەوە',
                  ),
                  icon: const Icon(Icons.check_rounded),
                  label: const Text('ڕێگە بدە بە مۆبایلی نوێ'),
                ),
                TextButton.icon(
                  key: ValueKey('deny-${d.id}'),
                  style: TextButton.styleFrom(foregroundColor: attRed),
                  onPressed: () => _denyDevice(d),
                  icon: const Icon(Icons.close_rounded),
                  label: const Text('ڕەتکردنەوە'),
                ),
              ],
            ),
        ],
      ),
    );
  }

  Widget _header(int total, int matched) => ProHero(
    mark: true,
    padding: const EdgeInsets.all(16),
    child: Row(
      children: [
        Container(
          width: 54,
          height: 54,
          alignment: Alignment.center,
          decoration: BoxDecoration(color: const Color(0x26FFFFFF), borderRadius: BorderRadius.circular(AppRadius.lg)),
          child: Text(
            '$total',
            style: const TextStyle(color: Colors.white, fontSize: AppText.h2, fontWeight: FontWeight.w900),
          ),
        ),
        const SizedBox(width: 14),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'داواکاری چاوەڕێی پەسەندکردنە',
                style: TextStyle(color: Colors.white, fontSize: AppText.lg, fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 3),
              Text(
                matched > 0
                    ? '$matched داواکاری ژمارەکەی هی کرێکارێکی تۆمارکراوە، بە یەک دەستلێدان پەسەند دەکرێت'
                    : 'ژمارەی مۆبایلەکان لەگەڵ هیچ کرێکارێک یەک ناگرنەوە',
                style: const TextStyle(color: Color(0xCCFFFFFF), fontSize: AppText.sm),
              ),
            ],
          ),
        ),
      ],
    ),
  );

  Widget _card(AccountRequest r) {
    final busy = _busy.contains(r.id);
    final canQuick = r.matched && !r.workerTaken;
    final initial = r.name.isEmpty ? '؟' : r.name.characters.first;
    return ProCard(
      key: ValueKey('req-${r.id}'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              CircleAvatar(
                radius: 22,
                backgroundColor: attOrange.withValues(alpha: 0.13),
                child: Text(
                  initial,
                  style: TextStyle(color: AppColors.onTint(attOrange), fontSize: AppText.xl, fontWeight: FontWeight.w900),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      r.name.isEmpty ? 'بێ ناو' : r.name,
                      style: const TextStyle(fontSize: AppText.lg, fontWeight: FontWeight.w800),
                    ),
                    const SizedBox(height: 2),
                    Row(
                      children: [
                        Icon(Icons.phone_rounded, size: 14, color: AppColors.muted),
                        const SizedBox(width: 4),
                        Flexible(
                          child: Text(
                            r.phone,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            textDirection: TextDirection.ltr,
                            style: TextStyle(color: AppColors.muted),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Text(_ago(r.createdAt), style: TextStyle(fontSize: AppText.sm, color: AppColors.muted)),
            ],
          ),
          const SizedBox(height: 12),
          _matchBox(r),
          const SizedBox(height: 12),
          if (busy)
            const Center(
              child: Padding(padding: EdgeInsets.all(8), child: CircularProgressIndicator(strokeWidth: 2)),
            )
          else
            Wrap(
              spacing: 8,
              runSpacing: 8,
              alignment: WrapAlignment.end,
              children: [
                if (canQuick)
                  FilledButton.icon(
                    key: ValueKey('approve-${r.id}'),
                    style: FilledButton.styleFrom(backgroundColor: AppColors.fill(attGreen)),
                    onPressed: () => _approveWorker(r),
                    icon: const Icon(Icons.check_rounded),
                    label: const Text('پەسەندکردن وەک کرێکار'),
                  ),
                (canQuick ? OutlinedButton.icon : FilledButton.icon)(
                  key: ValueKey('role-${r.id}'),
                  onPressed: () => _chooseRole(r),
                  icon: const Icon(Icons.manage_accounts_rounded),
                  label: Text(canQuick ? 'ڕۆڵی تر' : 'دیاریکردنی ڕۆڵ'),
                ),
                TextButton.icon(
                  key: ValueKey('reject-${r.id}'),
                  style: TextButton.styleFrom(foregroundColor: attRed),
                  onPressed: () => _reject(r),
                  icon: const Icon(Icons.close_rounded),
                  label: const Text('ڕەتکردنەوە'),
                ),
              ],
            ),
        ],
      ),
    );
  }

  Widget _matchBox(AccountRequest r) {
    final (Color c, IconData icon, String title, String sub) = !r.matched
        ? (
            AppColors.muted,
            Icons.help_outline_rounded,
            'هیچ کرێکارێک بەم ژمارە مۆبایلە نییە',
            'خۆت ڕۆڵەکەی دیاری بکە، یان ئەگەر نایناسیت ڕەتی بکەرەوە.',
          )
        : r.workerTaken
        ? (
            attOrange,
            Icons.warning_amber_rounded,
            'ژمارەکە هی «${r.workerName}» ـە، بەڵام ئەو پێشتر ئەکاونتی هەیە',
            'ئاگادار بە: لەوانەیە کەسێکی تر بێت. پێش پەسەندکردن پەیوەندی پێوە بکە.',
          )
        : (
            attGreen,
            Icons.verified_rounded,
            'ژمارەکە هی ئەم کرێکارەیە',
            '${r.workerName} • ${jobNames[r.workerJob] ?? 'کرێکار'}${r.workerTeam == null ? '' : ' • ${r.workerTeam}'}',
          );
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(color: c.withValues(alpha: 0.08), borderRadius: BorderRadius.circular(AppRadius.md)),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, color: AppColors.onTint(c, min: 3), size: 20),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: TextStyle(color: AppColors.onTint(c), fontWeight: FontWeight.w800),
                ),
                const SizedBox(height: 2),
                Text(sub, style: TextStyle(color: AppColors.muted, fontSize: AppText.sm)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
