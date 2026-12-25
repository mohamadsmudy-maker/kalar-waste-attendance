// lib/screens/admin/announcements_screen.dart
//
// 📢 ئاگاداری بۆ کارمەندان: سەرپەرشتیار دەینووسێت (کاتی مووچە، پشوو، کەش و هەوا …)، لە سەرەوەی
// ئەپی کرێکار و چاودێر وەک شریت دەردەکەوێت و دەچێتە سەر مۆبایلەکانیان.
import 'package:flutter/material.dart';

import '../../services/announcement_service.dart';
import '../../services/attendance_service.dart';
import '../../theme.dart';
import '../../widgets/announcement_bar.dart';
import '../../widgets/app_window.dart';
import '../../widgets/pro_ui.dart';
import '../attendance_widgets.dart';

const _months = [
  'کانوونی دووەم', 'شوبات', 'ئازار', 'نیسان', 'ئایار', 'حوزەیران',
  'تەممووز', 'ئاب', 'ئەیلوول', 'تشرینی یەکەم', 'تشرینی دووەم', 'کانوونی یەکەم', //
];

/// نموونەی ئامادە: (ناو، جۆر، دەق). مووچە: دوای ٢٥ی مانگ ← ئەم مانگە، ئەگەر نا مانگی پێشوو
List<(String, AnnounceKind, String)> announcementTemplates(DateTime now) {
  final m = now.day >= 25 ? now.month : (now.month + 10) % 12 + 1;
  return [
    ('مووچە', AnnounceKind.pay, 'مووچەی مانگی ${_months[m - 1]} ئامادەیە. تکایە سبەینێ کاتژمێر 9ی بەیانی بۆ وەرگرتنی وەرن.'),
    ('پشوو', AnnounceKind.info, 'سبەینێ پشووە.'),
    ('کەش و هەوا', AnnounceKind.urgent, 'سبەینێ ئەگەری خۆڵبارین هەیە. دەمامک لەگەڵ خۆتان بهێنن و ئاگاداری خۆتان بن.'),
    ('کۆبوونەوە', AnnounceKind.info, 'سبەینێ کاتژمێر 9ی بەیانی کۆبوونەوەیە. ئامادەبوونی هەمووان پێویستە.'),
  ];
}

class AnnouncementsScreen extends StatefulWidget {
  const AnnouncementsScreen({super.key, required this.teams});

  final List<AttTeam> teams;

  @override
  State<AnnouncementsScreen> createState() => _AnnouncementsScreenState();
}

class _AnnouncementsScreenState extends State<AnnouncementsScreen> {
  List<Announcement>? _items;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final r = await AnnouncementService.list();
      if (mounted) {
        setState(() {
          _items = r;
          _error = null;
        });
      }
    } catch (e) {
      debugPrint('⚠️ announcements: $e');
      if (mounted) setState(() => _error = friendlyError(e, 'بار نەبوو'));
    }
  }

  Future<void> _edit([Announcement? a]) async {
    final done = await showAppWindow<String>(context, (_) => _Editor(teams: widget.teams, initial: a), maxWidth: 720);
    if (done == null || !mounted) return;
    attSnack(context, done);
    await _load();
  }

  Future<void> _run(Future<String> Function() action, String done) async {
    try {
      final r = await action();
      if (!mounted) return;
      attSnack(
          context,
          r == 'ok'
              ? done
              : r == 'ended'
                  ? 'کاتەکەی تەواو بووە؛ بە «گۆڕین» ماوەیەکی نوێی بۆ دابنێ'
                  : AttendanceService.message(r),
          ok: r == 'ok');
      await _load();
    } catch (e) {
      if (mounted) attSnack(context, friendlyError(e), ok: false);
    }
  }

  Future<void> _delete(Announcement a) async {
    if (!await attConfirm(context,
        title: 'سڕینەوەی ئاگاداری', message: '«${a.body}»\nلە ئەپی هەمووان نامێنێت.', action: 'سڕینەوە')) {
      return;
    }
    if (mounted) await _run(() => AnnouncementService.delete(a.id), 'سڕایەوە');
  }

  String _audience(Announcement a) => a.teams.isEmpty
      ? 'هەموو کارمەندان'
      : [for (final t in a.teams) widget.teams.where((x) => x.key == t).firstOrNull?.name ?? t].join('، ');

  @override
  Widget build(BuildContext context) {
    final items = _items;
    final live = [for (final a in items ?? const <Announcement>[]) if (a.live) a];
    final rest = [for (final a in items ?? const <Announcement>[]) if (!a.live) a];
    final wide = MediaQuery.sizeOf(context).width >= 900;
    return Scaffold(
      appBar: AppBar(
        title: const Text('ئاگاداری بۆ کارمەندان'),
        actions: [IconButton(tooltip: 'نوێکردنەوە', icon: const Icon(Icons.refresh_rounded), onPressed: _load)],
      ),
      floatingActionButton: wide
          ? null
          : FloatingActionButton.extended(
              key: const Key('ann-new'),
              onPressed: _edit,
              icon: const Icon(Icons.add_rounded),
              label: const Text('ئاگاداریی نوێ', style: TextStyle(fontWeight: FontWeight.w900)),
            ),
      body: _error != null
          ? attErrorView(_error!, _load)
          : items == null
              ? const Center(child: CircularProgressIndicator())
              : ProPage(maxWidth: ProWidth.form, bottom: wide ? 28 : 96, children: [
                  if (live.isNotEmpty) ...[
                    const ProHeading('ئێستا کارمەندان ئەمە دەبینن', icon: Icons.phone_android_rounded),
                    const SizedBox(height: 10),
                    AnnouncementTicker(items: live, onTap: () => showAnnouncements(context, live)),
                    const SizedBox(height: 18),
                  ],
                  ProHeading('چالاک',
                      icon: Icons.campaign_rounded,
                      count: live.length,
                      trailing: wide
                          ? FilledButton.icon(
                              key: const Key('ann-new'),
                              onPressed: _edit,
                              icon: const Icon(Icons.add_rounded),
                              label: const Text('ئاگاداریی نوێ', style: TextStyle(fontWeight: FontWeight.w900)),
                            )
                          : null),
                  const SizedBox(height: 10),
                  if (live.isEmpty)
                    const ProHint('هیچ ئاگادارییەکی چالاک نییە. کاتی مووچە، پشوو یان هەر شتێکی تر لێرە بنووسە؛ '
                        'لە سەرەوەی ئەپی کرێکار و چاودێرەکان دەردەکەوێت.'),
                  for (final a in live) ...[_card(a), const SizedBox(height: 10)],
                  if (rest.isNotEmpty) ...[
                    const SizedBox(height: 14),
                    ProHeading('کوژاوە و تەواوبوو', icon: Icons.history_rounded, count: rest.length, color: AppColors.muted),
                    const SizedBox(height: 10),
                    for (final a in rest) ...[_card(a), const SizedBox(height: 10)],
                  ],
                ]),
    );
  }

  Widget _card(Announcement a) {
    final ended = a.endedAt(DateTime.now());
    return ProCard(
      key: ValueKey('ann-card-${a.id}'),
      padding: const EdgeInsets.fromLTRB(8, 12, 16, 8),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Expanded(
            child: Text(a.body,
                style: TextStyle(fontWeight: FontWeight.w800, fontSize: AppText.lg, height: 1.6, color: a.live ? null : AppColors.muted)),
          ),
          const SizedBox(width: 8),
          if (!ended)
            Switch(
              key: ValueKey('ann-on-${a.id}'),
              value: a.active,
              onChanged: (v) => _run(() => AnnouncementService.setActive(a.id, v), v ? 'هەڵکرا' : 'کوژایەوە'),
            ),
        ]),
        const SizedBox(height: 6),
        Row(children: [
          Expanded(
            child: Wrap(spacing: 6, runSpacing: 6, children: [
              ProTag(a.kind.label, icon: a.kind.icon, color: a.kind.color),
              ProTag(_audience(a), icon: Icons.groups_rounded, color: AppColors.muted),
              ProTag(ended ? 'تەواو بووە' : a.remaining, icon: Icons.timer_outlined, color: AppColors.muted),
              if (a.pushedAt != null) ProTag('بۆ مۆبایل نێردرا', icon: Icons.notifications_active_rounded, color: AppColors.muted),
            ]),
          ),
          IconButton(tooltip: 'گۆڕین', icon: Icon(Icons.edit_rounded, color: AppColors.fg(AppColors.brand)), onPressed: () => _edit(a)),
          IconButton(tooltip: 'سڕینەوە', icon: Icon(Icons.delete_outline_rounded, color: AppColors.absent), onPressed: () => _delete(a)),
        ]),
      ]),
    );
  }
}

class _Editor extends StatefulWidget {
  const _Editor({required this.teams, this.initial});

  final List<AttTeam> teams;
  final Announcement? initial;

  @override
  State<_Editor> createState() => _EditorState();
}

class _EditorState extends State<_Editor> {
  static const _hours = <(int?, String)>[(6, '6 کاتژمێر'), (24, '1 ڕۆژ'), (72, '3 ڕۆژ'), (168, '7 ڕۆژ'), (null, 'بێ کۆتایی')];

  late final TextEditingController _text = TextEditingController(text: widget.initial?.body ?? '');
  late AnnounceKind _kind = widget.initial?.kind ?? AnnounceKind.pay;
  late final Set<String> _teams = {...?widget.initial?.teams};
  // گۆڕین: ماوەکە وەک خۆی دەمێنێتەوە تا هەڵنەبژێردرێت
  late int? _for = widget.initial == null || widget.initial!.endedAt(DateTime.now()) ? 72 : -1;
  late bool _push = widget.initial == null;
  (int, int)? _reach;
  bool _busy = false;
  String? _error;

  bool get _new => widget.initial == null;

  @override
  void initState() {
    super.initState();
    _text.addListener(() => setState(() => _error = null));
    _loadReach();
  }

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  Future<void> _loadReach() async {
    final teams = _teams.toList();
    try {
      final r = await AnnouncementService.reach(teams);
      if (mounted && teams.length == _teams.length && teams.every(_teams.contains)) setState(() => _reach = r);
    } catch (e) {
      debugPrint('⚠️ announcement reach: $e');
    }
  }

  void _team(String? key) {
    setState(() {
      _reach = null;
      if (key == null) {
        _teams.clear();
      } else if (!_teams.remove(key)) {
        _teams.add(key);
      }
    });
    _loadReach();
  }

  Future<void> _save() async {
    setState(() => _busy = true);
    try {
      final a = Announcement(id: widget.initial?.id ?? 0, body: _text.text.trim(), kind: _kind, teams: _teams.toList());
      final (r, n) = await AnnouncementService.save(a, hours: _for, push: _push);
      if (!mounted) return;
      if (r == 'ok') {
        Navigator.pop(
            context,
            !_push
                ? 'بڵاوکرایەوە ✅'
                : n == 0
                    ? 'بڵاوکرایەوە ✅ هێشتا هیچ مۆبایلێک ئاگادارکردنەوە وەرناگرێت'
                    : 'بڵاوکرایەوە ✅ ئاگادارکردنەوە بۆ $n کەس دەچێت');
        return;
      }
      setState(() => _error = AttendanceService.message(r));
    } catch (e) {
      if (mounted) setState(() => _error = friendlyError(e, 'پاشەکەوت نەکرا'));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Widget _label(String t) => Padding(
        padding: const EdgeInsets.only(top: 16, bottom: 8),
        child: Text(t, style: const TextStyle(fontWeight: FontWeight.w900, fontSize: AppText.md)),
      );

  Widget _chip(String label, bool on, VoidCallback f, {Key? key, IconData? icon, Color? color}) => ChoiceChip(
        key: key,
        avatar: icon == null ? null : Icon(icon, size: 18, color: on ? Colors.white : AppColors.fg(color ?? AppColors.brand)),
        label: Text(label),
        selected: on,
        showCheckmark: false,
        selectedColor: AppColors.fill(color ?? AppColors.brand),
        labelStyle: TextStyle(fontWeight: FontWeight.w800, color: on ? Colors.white : AppColors.ink),
        onSelected: _busy ? null : (_) => f(),
      );

  @override
  Widget build(BuildContext context) {
    final body = _text.text.trim();
    final reach = _reach;
    return AppWindow(
      title: _new ? 'ئاگاداریی نوێ' : 'گۆڕینی ئاگاداری',
      subtitle: 'لە سەرەوەی ئەپی کرێکار و چاودێرەکان دەردەکەوێت',
      icon: Icons.campaign_rounded,
      busy: _busy,
      footer: appWindowButton(
        key: const Key('ann-save'),
        label: _busy
            ? 'چاوەڕێ بکە…'
            : _new
                ? (_push ? 'بڵاوکردنەوە و ناردن بۆ مۆبایل' : 'بڵاوکردنەوە')
                : (_push ? 'پاشەکەوت و ناردن بۆ مۆبایل' : 'پاشەکەوتکردن'),
        icon: Icons.send_rounded,
        onPressed: _busy || body.isEmpty ? null : _save,
      ),
      children: [
        // پێشبینین: ڕێک ئەوەی کارمەندەکە دەیبینێت
        AnnouncementTicker(items: [Announcement(id: 0, body: body.isEmpty ? 'دەقەکە لێرە دەردەکەوێت' : body, kind: _kind)]),
        if (_new) ...[
          _label('نموونەی ئامادە'),
          Wrap(spacing: 8, runSpacing: 8, children: [
            for (final (name, kind, text) in announcementTemplates(DateTime.now()))
              ActionChip(
                key: ValueKey('ann-tpl-$name'),
                avatar: Icon(kind.icon, size: 18, color: AppColors.fg(kind.color)),
                label: Text(name, style: const TextStyle(fontWeight: FontWeight.w700)),
                onPressed: () => setState(() {
                  _kind = kind;
                  _text.text = text;
                }),
              ),
          ]),
        ],
        const SizedBox(height: 14),
        TextField(
          key: const Key('ann-text'),
          controller: _text,
          enabled: !_busy,
          maxLength: 300,
          minLines: 2,
          maxLines: 4,
          decoration: const InputDecoration(
            labelText: 'دەقی ئاگاداری',
            hintText: 'بۆ نموونە: مووچە سبەینێ کاتژمێر 9 دەدرێت',
            alignLabelWithHint: true,
          ),
        ),
        _label('جۆر'),
        Wrap(spacing: 8, runSpacing: 8, children: [
          for (final k in AnnounceKind.values)
            _chip(k.label, _kind == k, () => setState(() => _kind = k), key: ValueKey('ann-kind-${k.name}'), icon: k.icon, color: k.color),
        ]),
        _label('بۆ کێ؟'),
        Wrap(spacing: 8, runSpacing: 8, children: [
          _chip('هەموو کارمەندان', _teams.isEmpty, () => _team(null), key: const Key('ann-all')),
          for (final t in widget.teams) _chip(t.name, _teams.contains(t.key), () => _team(t.key), key: ValueKey('ann-team-${t.key}')),
        ]),
        _label('ماوەی پیشاندان'),
        Wrap(spacing: 8, runSpacing: 8, children: [
          if (!_new && !widget.initial!.endedAt(DateTime.now()))
            _chip('وەک خۆی (${widget.initial!.remaining})', _for == -1, () => setState(() => _for = -1)),
          for (final (h, label) in _hours) _chip(label, _for == h, () => setState(() => _for = h), key: ValueKey('ann-for-$h')),
        ]),
        const SizedBox(height: 14),
        ProSwitchTile(
          key: const Key('ann-push'),
          icon: Icons.notifications_active_rounded,
          title: _new ? 'ئاگادارکردنەوەی مۆبایل' : 'دووبارە مۆبایلەکانیان ئاگادار بکەرەوە',
          subtitle: reach == null
              ? 'تەنانەت کاتێک ئەپەکە داخراوە'
              : '${reach.$1} کەس لە ئەپەکەدا دەیبینن • ${reach.$2} کەس ئاگادارکردنەوەی مۆبایل وەردەگرن',
          value: _push,
          onChanged: (v) => setState(() => _push = v),
        ),
        if (_error != null) ...[
          const SizedBox(height: 10),
          Text(_error!, style: TextStyle(color: AppColors.absent, fontWeight: FontWeight.w800)),
        ],
      ],
    );
  }
}
