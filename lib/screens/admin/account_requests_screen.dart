// 👤 داواکاریی ئەکاونت: بەشێکی جیا بۆ ئەو کەسانەی ئەکاونتیان دروست کردووە و چاوەڕێی پەسەندکردنن.
//   • ئەگەر ژمارەی مۆبایلەکە هی کرێکارێک بێت ← پەسەندکردن بە یەک دەستلێدان
//   • ڕۆڵی تر (چاودێر/ئەدمین/کرێکارێکی تر) یان ڕەتکردنەوە
import 'package:flutter/material.dart';

import '../../services/account_requests.dart';
import '../../services/attendance_service.dart';
import '../../theme.dart';
import '../attendance_widgets.dart';

class AccountRequestsScreen extends StatefulWidget {
  const AccountRequestsScreen({super.key, required this.teams});

  final List<AttTeam> teams;

  @override
  State<AccountRequestsScreen> createState() => _AccountRequestsScreenState();
}

class _AccountRequestsScreenState extends State<AccountRequestsScreen> {
  List<AccountRequest>? _items;
  String? _error;
  final _busy = <String>{};

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final l = await AccountRequest.load();
      if (!mounted) return;
      setState(() {
        _items = l;
        _error = null;
      });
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
      if (mounted) attSnack(context, friendlyError(e, 'هەڵەیەک ڕوویدا'), ok: false);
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
        child: AlertDialog(
          icon: const Icon(Icons.person_remove_rounded, color: attRed, size: 32),
          title: const Text('ڕەتکردنەوەی داواکاری'),
          content: Text(
            'ئەکاونتی «${r.name.isEmpty ? r.phone : r.name}» دەسڕێتەوە و ناتوانێت بچێتە ژوورەوە.\n'
            'ئەگەر هەڵە بوو، دەتوانێت دووبارە ئەکاونت دروست بکاتەوە.',
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('پاشگەزبوونەوە')),
            FilledButton(
              style: FilledButton.styleFrom(backgroundColor: attRed),
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('ڕەتکردنەوە'),
            ),
          ],
        ),
      ),
    );
    if (ok == true) await _run(r, () => AccountRequest.reject(r.id), 'داواکارییەکە ڕەتکرایەوە');
  }

  /// دیاریکردنی ڕۆڵ بە دەست: کرێکار (هەڵبژاردن لە لیست)، چاودێر (تیمەکان) یان ئەدمین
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
          builder: (ctx, set) => AlertDialog(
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
                          label: Text('ئەدمین'),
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
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: const Text(
                          '⚠️ ئەدمین دەسەڵاتی تەواوی هەیە: مووچە، کرێکاران و هەموو ڕێکخستنەکان.',
                          style: TextStyle(color: attRed, fontWeight: FontWeight.w700),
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
                                subtitle: Text('${w.jobName} • ${_teamName(w.team)}'),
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
      'admin' => 'ئەدمین',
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
        backgroundColor: const Color(0xFFF2F4F1),
        appBar: AppBar(
          backgroundColor: const Color(0xFF0B3A24),
          foregroundColor: Colors.white,
          title: const Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('داواکاریی ئەکاونت', style: TextStyle(fontWeight: FontWeight.w800)),
              Text(
                'ئەو کەسانەی ئەکاونتیان دروست کردووە و چاوەڕێی تۆن',
                style: TextStyle(fontSize: 12, color: Color(0xCCFFFFFF)),
              ),
            ],
          ),
          actions: [IconButton(onPressed: _load, icon: const Icon(Icons.refresh_rounded), tooltip: 'نوێکردنەوە')],
        ),
        body: RefreshIndicator(
          onRefresh: _load,
          child: LayoutBuilder(
            builder: (context, c) {
              final side = c.maxWidth > 760 ? (c.maxWidth - 720) / 2 : 14.0;
              if (_error != null && items == null) {
                return ListView(
                  padding: EdgeInsets.fromLTRB(side, 40, side, 40),
                  children: [
                    Icon(Icons.cloud_off_rounded, size: 48, color: Colors.grey.shade500),
                    const SizedBox(height: 10),
                    Text(_error!, textAlign: TextAlign.center),
                    const SizedBox(height: 10),
                    Center(
                      child: FilledButton(onPressed: _load, child: const Text('دووبارە هەوڵ بدەرەوە')),
                    ),
                  ],
                );
              }
              if (items == null) return const Center(child: CircularProgressIndicator());
              if (items.isEmpty) {
                return ListView(
                  padding: EdgeInsets.fromLTRB(side, 60, side, 40),
                  children: [
                    Container(
                      width: 84,
                      height: 84,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(color: attGreen.withValues(alpha: 0.1), shape: BoxShape.circle),
                      child: const Icon(Icons.how_to_reg_rounded, size: 42, color: attGreen),
                    ),
                    const SizedBox(height: 16),
                    const Text(
                      'هیچ داواکارییەک نییە',
                      textAlign: TextAlign.center,
                      style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      'کاتێک کرێکارێک لە ئەپەکە ئەکاونت دروست دەکات، لێرە دەردەکەوێت و ئاگادار دەکرێیتەوە.',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: Colors.grey.shade700),
                    ),
                  ],
                );
              }
              final matched = items.where((r) => r.matched && !r.workerTaken).length;
              return ListView(
                padding: EdgeInsets.fromLTRB(side, 14, side, 30),
                children: [
                  _header(items.length, matched),
                  const SizedBox(height: 14),
                  for (final r in items) ...[_card(r), const SizedBox(height: 12)],
                ],
              );
            },
          ),
        ),
      ),
    );
  }

  Widget _header(int total, int matched) => Container(
    padding: const EdgeInsets.all(16),
    decoration: BoxDecoration(gradient: AppColors.gradient, borderRadius: BorderRadius.circular(20)),
    child: Row(
      children: [
        Container(
          width: 54,
          height: 54,
          alignment: Alignment.center,
          decoration: BoxDecoration(color: const Color(0x26FFFFFF), borderRadius: BorderRadius.circular(16)),
          child: Text(
            '$total',
            style: const TextStyle(color: Colors.white, fontSize: 24, fontWeight: FontWeight.w900),
          ),
        ),
        const SizedBox(width: 14),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'داواکاری چاوەڕێی پەسەندکردنە',
                style: TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 3),
              Text(
                matched > 0
                    ? '$matched داواکاری ژمارەکەی هی کرێکارێکی تۆمارکراوە، بە یەک دەستلێدان پەسەند دەکرێت'
                    : 'ژمارەی مۆبایلەکان لەگەڵ هیچ کرێکارێک یەک ناگرنەوە',
                style: const TextStyle(color: Color(0xCCFFFFFF), fontSize: 12.5),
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
    return Container(
      key: ValueKey('req-${r.id}'),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: canQuick ? attGreen.withValues(alpha: 0.35) : const Color(0xFFE3E6E1)),
      ),
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              CircleAvatar(
                radius: 24,
                backgroundColor: attOrange.withValues(alpha: 0.14),
                child: Text(
                  initial,
                  style: const TextStyle(color: attOrange, fontSize: 20, fontWeight: FontWeight.w900),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      r.name.isEmpty ? 'بێ ناو' : r.name,
                      style: const TextStyle(fontSize: 16.5, fontWeight: FontWeight.w800),
                    ),
                    const SizedBox(height: 2),
                    Row(
                      children: [
                        Icon(Icons.phone_rounded, size: 14, color: Colors.grey.shade600),
                        const SizedBox(width: 4),
                        Text(
                          r.phone,
                          textDirection: TextDirection.ltr,
                          style: TextStyle(color: Colors.grey.shade700),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                decoration: BoxDecoration(color: const Color(0xFFF1F3F0), borderRadius: BorderRadius.circular(20)),
                child: Text(_ago(r.createdAt), style: TextStyle(fontSize: 11.5, color: Colors.grey.shade700)),
              ),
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
                    style: FilledButton.styleFrom(backgroundColor: attGreen),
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
            Colors.grey.shade700,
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
      decoration: BoxDecoration(color: c.withValues(alpha: 0.08), borderRadius: BorderRadius.circular(12)),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, color: c, size: 20),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: TextStyle(color: c, fontWeight: FontWeight.w800),
                ),
                const SizedBox(height: 2),
                Text(sub, style: TextStyle(color: Colors.grey.shade800, fontSize: 13)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
