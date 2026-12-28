// lib/screens/admin/announcements_screen.dart
//
// 📢 ئاگاداری بۆ کارمەندان: سەرپەرشتیار دەینووسێت (کاتی مووچە، پشوو، کەش و هەوا …)، لە سەرەوەی
// ئەپی کرێکار و چاودێر وەک شریت دەردەکەوێت و دەچێتە سەر مۆبایلەکانیان.
// چاودێریش دەتوانێت بۆ تیمەکانی خۆی بنووسێت؛ سەرپەرشتیار ئاگادار دەکرێتەوە و لیستەکە بەپێی نووسەر پاڵاوتن دەکات.
import 'package:flutter/material.dart';

import '../../services/announcement_service.dart';
import '../../services/attendance_service.dart';
import '../../theme.dart';
import '../../widgets/pro_frame.dart';
import '../../widgets/announcement_bar.dart';
import '../../widgets/app_window.dart';
import '../../widgets/pro_ui.dart';
import '../attendance_widgets.dart';
import 'announce_people_screen.dart';
import 'auto_notices_view.dart';

const _months = [
  'کانوونی دووەم', 'شوبات', 'ئازار', 'نیسان', 'ئایار', 'حوزەیران',
  'تەممووز', 'ئاب', 'ئەیلوول', 'تشرینی یەکەم', 'تشرینی دووەم', 'کانوونی یەکەم', //
];

/// نموونەی ئامادە: (ناو، ڕەنگ، دەق). مووچە: دوای ٢٥ی مانگ ← ئەم مانگە، ئەگەر نا مانگی پێشوو
List<(String, AnnounceKind, String)> announcementTemplates(DateTime now) {
  final m = now.day >= 25 ? now.month : (now.month + 10) % 12 + 1;
  return [
    ('مووچە', AnnounceKind.info, 'مووچەی مانگی ${_months[m - 1]} ئامادەیە. تکایە سبەینێ کاتژمێر 9ی بەیانی بۆ وەرگرتنی وەرن.'),
    ('پشوو', AnnounceKind.info, 'سبەینێ پشووە.'),
    ('کەش و هەوا', AnnounceKind.urgent, 'سبەینێ ئەگەری خۆڵبارین هەیە. دەمامک لەگەڵ خۆتان بهێنن و ئاگاداری خۆتان بن.'),
    ('کۆبوونەوە', AnnounceKind.info, 'سبەینێ کاتژمێر 9ی بەیانی کۆبوونەوەیە. ئامادەبوونی هەمووان پێویستە.'),
    ('غیاب', AnnounceKind.info, absentTemplate),
    ('وەستان', AnnounceKind.info, stillTemplate),
  ];
}

/// بۆ ئەوانەی زۆر غیابن / زۆر لە یەک شوێن دەوەستن
const absentTemplate =
    'لەم ماوەیەدا زۆر ئامادە نەبوویت. تکایە پابەندی کاتی کارەکەت بە؛ ڕۆژی ئامادەنەبوون لە مووچە دەبڕدرێت. ئەگەر کێشەیەکت هەیە بە چاودێرەکەت بڵێ.';
const stillTemplate = 'لە کاتی کاردا چەند جارێک ماوەیەکی زۆر لە یەک شوێن وەستاویت. تکایە بەردەوام بە لە کارەکەت.';

/// نووسینی ئاگادارییەک (لە لیستەوە، یان لە پەڕەی کارمەندێکەوە بە [people]) → دەقی سەرکەوتن، null = پاشگەزبوونەوە
Future<String?> showAnnouncementEditor(BuildContext context, List<AttTeam> teams,
        {Announcement? initial, List<AnnounceStaff> people = const [], bool supervisor = false}) =>
    showAppWindow<String>(context, (_) => _Editor(teams: teams, initial: initial, people: people, supervisor: supervisor),
        maxWidth: 720);

/// پاڵاوتنی لیست بەپێی نووسەر
enum AnnounceBy { all, admin, supervisor }

class AnnouncementsScreen extends StatefulWidget {
  const AnnouncementsScreen({super.key, required this.teams, this.supervisor = false});

  /// سەرپەرشتیار: هەموو تیمەکان • چاودێر: تەنها تیمەکانی خۆی
  final List<AttTeam> teams;

  /// چاودێر: تەنها بۆ تیمەکانی خۆی دەنووسێت و تەنها هی خۆی دەبینێت
  final bool supervisor;

  @override
  State<AnnouncementsScreen> createState() => _AnnouncementsScreenState();
}

class _AnnouncementsScreenState extends State<AnnouncementsScreen> {
  List<Announcement>? _items;
  String? _error;

  /// true = بەشی «خۆکار»
  bool _auto = false;

  /// پاڵاوتن: کێ نووسیویەتی، و کام چاودێر (null = هەموو چاودێران)
  AnnounceBy _by = AnnounceBy.all;
  String? _writer;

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
    final done = await showAnnouncementEditor(context, widget.teams, initial: a, supervisor: widget.supervisor);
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

  String _audience(Announcement a) => a.people.isNotEmpty
      ? (a.names.length > 3 ? '${a.names.take(2).join('، ')} و ${a.names.length - 2} کەسی تر' : a.names.join('، '))
      : a.teams.isEmpty
      ? 'هەموو کارمەندان'
      : [for (final t in a.teams) widget.teams.where((x) => x.key == t).firstOrNull?.name ?? t].join('، ');

  bool _shown(Announcement a) => switch (_by) {
        AnnounceBy.all => true,
        AnnounceBy.admin => !a.bySupervisor,
        AnnounceBy.supervisor => a.bySupervisor && (_writer == null || a.by == _writer),
      };

  @override
  Widget build(BuildContext context) {
    final items = [for (final a in _items ?? const <Announcement>[]) if (widget.supervisor || _shown(a)) a];
    final live = [for (final a in items) if (a.live) a];
    final rest = [for (final a in items) if (!a.live) a];
    final wide = MediaQuery.sizeOf(context).width >= 900;
    final desk = ProDesk.of(context);
    return Scaffold(
      appBar: ProBar(
        title: ProBarTitle(widget.supervisor ? 'ئاگاداری بۆ تیمەکەم' : 'ئاگاداری بۆ کارمەندان',
            subtitle: desk ? 'لە سەرەوەی ئەپی کارمەندان دەردەکەوێت' : null),
        actions: [
          IconButton(tooltip: 'نوێکردنەوە', icon: const Icon(Icons.refresh_rounded), onPressed: _load),
          if (desk && !_auto) ...[const SizedBox(width: 6), _newButton(), const SizedBox(width: 4)],
        ],
        // کۆمپیوتەر: هەمان تابی بەشەکانی تر
        bottom: desk && !widget.supervisor
            ? ProTabStrip(
                items: const [(Icons.edit_note_rounded, 'نووسراو', 0), (Icons.auto_awesome_rounded, 'خۆکار', 0)],
                at: _auto ? 1 : 0,
                onTap: (i) => setState(() => _auto = i == 1),
                keys: (i) => Key('ann-tab-$i'),
              )
            : null,
      ),
      floatingActionButton: wide || _auto
          ? null
          : FloatingActionButton.extended(
              key: const Key('ann-new'),
              onPressed: _edit,
              icon: const Icon(Icons.add_rounded),
              label: const Text('ئاگاداریی نوێ', style: TextStyle(fontWeight: FontWeight.w900)),
            ),
      body: Column(children: [
        if (!widget.supervisor && !desk) Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 520),
            child: SizedBox(
              width: double.infinity,
              child: SegmentedButton<bool>(
                key: const Key('ann-mode'),
                showSelectedIcon: false,
                segments: const [
                  ButtonSegment(value: false, icon: Icon(Icons.edit_note_rounded), label: Text('نووسراو')),
                  ButtonSegment(value: true, icon: Icon(Icons.auto_awesome_rounded), label: Text('خۆکار')),
                ],
                selected: {_auto},
                onSelectionChanged: (s) => setState(() => _auto = s.first),
              ),
            ),
          ),
        ),
        Expanded(
            child: _auto && !widget.supervisor
                ? const AutoNoticesView()
                : _written(_items == null ? null : items, live, rest, wide, desk)),
      ]),
    );
  }

  Widget _newButton() => FilledButton.icon(
        key: const Key('ann-new'),
        onPressed: _edit,
        icon: const Icon(Icons.add_rounded, size: 20),
        label: const Text('ئاگاداریی نوێ', style: TextStyle(fontWeight: FontWeight.w900)),
      );

  Widget _written(List<Announcement>? items, List<Announcement> live, List<Announcement> rest, bool wide, bool desk) {
    if (_error != null) return ProPage(children: [attErrorView(_error!, _load, card: true)]);
    if (items == null) return const Center(child: CircularProgressIndicator());
    // شاشەی پان: دوو کارت لە ڕیزێکدا
    Widget cards(List<Announcement> l) =>
        attCardGrid([for (final a in l) _card(a)], gap: wide ? 16 : 10, minWidth: 420, even: true);
    return ProPage(bottom: wide ? 28 : 96, children: [
      if (!widget.supervisor) ..._filters(),
      if (live.isNotEmpty) ...[
        const ProHeading('ئێستا کارمەندان ئەمە دەبینن', icon: Icons.phone_android_rounded),
        const SizedBox(height: 10),
        AnnouncementTicker(items: live, onTap: () => showAnnouncements(context, live)),
        const SizedBox(height: 24),
      ],
      ProHeading('چالاک', icon: Icons.campaign_rounded, count: live.length, trailing: wide && !desk ? _newButton() : null),
      const SizedBox(height: 10),
      if (live.isEmpty)
        attEmptyView(Icons.campaign_outlined, 'هیچ ئاگادارییەکی چالاک نییە',
            hint: widget.supervisor
                ? 'ئەوەی لێرە دەینووسیت، کرێکارانی تیمەکەت لە سەرەوەی ئەپەکەیان دەیبینن و سەرپەرشتیاریش ئاگادار دەکرێتەوە.'
                : 'کاتی مووچە، پشوو یان هەر شتێکی تر بنووسە؛ لە سەرەوەی ئەپی کرێکار و چاودێرەکان دەردەکەوێت.',
            card: true)
      else
        cards(live),
      if (rest.isNotEmpty) ...[
        const SizedBox(height: 14),
        ProHeading('کوژاوە و تەواوبوو', icon: Icons.history_rounded, count: rest.length, color: AppColors.muted),
        const SizedBox(height: 10),
        cards(rest),
      ],
    ]);
  }

  /// کێ نووسیویەتی: هەمووی / سەرپەرشتیار / چاودێر، و لە ژێر «چاودێر» ناوی هەر چاودێرێک
  List<Widget> _filters() {
    final all = _items ?? const <Announcement>[];
    final writers = <String, int>{};
    for (final a in all.where((a) => a.bySupervisor)) {
      writers[a.by] = (writers[a.by] ?? 0) + 1;
    }
    int n(AnnounceBy by) => switch (by) {
          AnnounceBy.all => all.length,
          AnnounceBy.admin => all.where((a) => !a.bySupervisor).length,
          AnnounceBy.supervisor => all.where((a) => a.bySupervisor).length,
        };
    // مۆبایل: بێ ئایکۆن، تا هەر سێ فلتەرەکە بێ ڕاکێشان دیار بن
    final icons = MediaQuery.sizeOf(context).width >= 600;
    return [
      ProFilterRow(filters: [
        for (final (by, label, icon) in const [
          (AnnounceBy.all, 'هەمووی', Icons.campaign_rounded),
          (AnnounceBy.admin, 'سەرپەرشتیار', Icons.admin_panel_settings_rounded),
          (AnnounceBy.supervisor, 'چاودێر', Icons.badge_rounded),
        ])
          ProPill(
              inkKey: ValueKey('ann-by-${by.name}'),
              icon: icons ? icon : null,
              label: label,
              count: n(by),
              selected: _by == by,
              onTap: () => setState(() {
                    _by = by;
                    _writer = null;
                  })),
      ]),
      if (_by == AnnounceBy.supervisor && writers.isNotEmpty) ...[
        const SizedBox(height: 8),
        ProFilterRow(filters: [
          ProPill(
              inkKey: const Key('ann-writer-all'),
              dense: true,
              label: 'هەموو چاودێران',
              selected: _writer == null,
              onTap: () => setState(() => _writer = null)),
          for (final w in (writers.keys.toList()..sort()))
            ProPill(
                inkKey: ValueKey('ann-writer-$w'),
                dense: true,
                label: w.isEmpty ? 'بێ ناو' : w,
                count: writers[w],
                selected: _writer == w,
                onTap: () => setState(() => _writer = w)),
        ]),
      ],
      const SizedBox(height: 20),
    ];
  }

  Widget _card(Announcement a) {
    final ended = a.endedAt(DateTime.now());
    return ProCard(
      key: ValueKey('ann-card-${a.id}'),
      padding: const EdgeInsets.fromLTRB(8, 12, 16, 8),
      child: Column(mainAxisAlignment: MainAxisAlignment.spaceBetween, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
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
        Padding(padding: const EdgeInsets.only(top: 6), child: Row(children: [
          Expanded(
            child: Wrap(spacing: 6, runSpacing: 6, children: [
              ProTag(a.kind.label, icon: a.kind.icon, color: a.kind.color),
              if (!widget.supervisor)
                ProTag(a.bySupervisor ? 'چاودێر: ${a.by}' : 'سەرپەرشتیار',
                    icon: a.bySupervisor ? Icons.badge_rounded : Icons.admin_panel_settings_rounded,
                    color: a.bySupervisor ? AppColors.hiVisText : AppColors.brand),
              ProTag(_audience(a), icon: a.people.isEmpty ? Icons.groups_rounded : Icons.person_rounded, color: AppColors.muted),
              ProTag(ended ? 'تەواو بووە' : a.remaining, icon: Icons.timer_outlined, color: AppColors.muted),
              if (a.pushedAt != null) ProTag('بۆ مۆبایل نێردرا', icon: Icons.notifications_active_rounded, color: AppColors.muted),
            ]),
          ),
          IconButton(tooltip: 'گۆڕین', icon: Icon(Icons.edit_rounded, color: AppColors.fg(AppColors.brand)), onPressed: () => _edit(a)),
          IconButton(tooltip: 'سڕینەوە', icon: Icon(Icons.delete_outline_rounded, color: AppColors.absent), onPressed: () => _delete(a)),
        ])),
      ]),
    );
  }
}

class _Editor extends StatefulWidget {
  const _Editor({required this.teams, this.initial, this.people = const [], this.supervisor = false});

  final List<AttTeam> teams;
  final Announcement? initial;
  final List<AnnounceStaff> people;

  /// چاودێر: تەنها تیمەکانی خۆی، بێ «هەموو کارمەندان» و بێ کەسانی دیاریکراو
  final bool supervisor;

  @override
  State<_Editor> createState() => _EditorState();
}

class _EditorState extends State<_Editor> {
  static const _hours = <(int?, String)>[(6, '6 کاتژمێر'), (24, '1 ڕۆژ'), (72, '3 ڕۆژ'), (168, '7 ڕۆژ'), (null, 'بێ کۆتایی')];

  late final TextEditingController _text = TextEditingController(text: widget.initial?.body ?? '');
  late AnnounceKind _kind = widget.initial?.kind ?? AnnounceKind.info;

  /// کەسانی دیاریکراو: ژمارە ← ناو (بەتاڵ = بەپێی تیم)
  late Map<int, String> _people = {
    for (final p in widget.people) p.id: p.name,
    if (widget.initial case final a?)
      for (final (i, id) in a.people.indexed) id: i < a.names.length ? a.names[i] : '',
  };
  late final Set<String> _teams = {
    ...?widget.initial?.teams,
    // چاودێرێکی یەک تیم: تیمەکەی خۆی هەڵبژێردراوە
    if (widget.initial == null && widget.supervisor && widget.teams.length == 1) widget.teams.first.key,
  };
  // گۆڕین: ماوەکە وەک خۆی دەمێنێتەوە تا هەڵنەبژێردرێت
  late int? _for = widget.initial == null || widget.initial!.endedAt(DateTime.now()) ? 72 : -1;
  late bool _push = widget.initial == null;
  (int, int)? _reach;
  int _asked = 0;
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
    final ask = ++_asked;
    try {
      final r = await AnnouncementService.reach(_teams.toList(), _people.keys.toList());
      if (mounted && ask == _asked) setState(() => _reach = r);
    } catch (e) {
      debugPrint('⚠️ announcement reach: $e');
    }
  }

  void _team(String? key) {
    setState(() {
      _reach = null;
      _people = {};
      if (key == null) {
        _teams.clear();
      } else if (widget.supervisor && _teams.length == 1 && _teams.contains(key)) {
        // چاودێر هەمیشە لانیکەم یەک تیمی هەیە
      } else if (!_teams.remove(key)) {
        _teams.add(key);
      }
    });
    _loadReach();
  }

  /// هەڵبژاردنی کەسەکان؛ لیستی «زۆر غیاب» و «زۆر وەستان» دەقی گونجاوی خۆی دادەنێت ئەگەر هێشتا نەنووسرابێت
  Future<void> _pickPeople([AnnouncePick pick = AnnouncePick.all]) async {
    final r = await Navigator.of(context).push<(List<AnnounceStaff>, AnnouncePick)>(MaterialPageRoute(
        builder: (_) => AnnouncePeopleScreen(teams: widget.teams, initial: pick, selected: _people.keys.toSet())));
    if (r == null || !mounted) return;
    final (list, how) = r;
    final untouched = _text.text.trim().isEmpty || announcementTemplates(DateTime.now()).any((t) => t.$3 == _text.text.trim());
    setState(() {
      _reach = null;
      _teams.clear();
      _people = {for (final p in list) p.id: p.name};
      if (list.isNotEmpty && untouched && how != AnnouncePick.all) {
        _kind = AnnounceKind.info;
        _text.text = how == AnnouncePick.absent ? absentTemplate : stillTemplate;
      }
    });
    _loadReach();
  }

  Future<void> _save() async {
    setState(() => _busy = true);
    try {
      final a = Announcement(id: widget.initial?.id ?? 0, body: _text.text.trim(), kind: _kind, teams: _teams.toList(), people: _people.keys.toList());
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
      subtitle: widget.supervisor ? 'لە سەرەوەی ئەپی کرێکارانی تیمەکەت دەردەکەوێت' : 'لە سەرەوەی ئەپی کرێکار و چاودێرەکان دەردەکەوێت',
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
        onPressed: _busy || body.isEmpty || (_people.isNotEmpty && reach?.$1 == 0) || (widget.supervisor && _teams.isEmpty)
            ? null
            : _save,
      ),
      children: [
        // پێشبینین: ڕێک ئەوەی کارمەندەکە دەیبینێت
        AnnouncementTicker(items: [Announcement(id: 0, body: body.isEmpty ? 'دەقەکە لێرە دەردەکەوێت' : body, kind: _kind)]),
        if (_new) ...[
          _label('نموونەی ئامادە'),
          Wrap(spacing: 8, runSpacing: 8, children: [
            for (final (name, kind, text) in announcementTemplates(DateTime.now()))
              if (!widget.supervisor || (text != absentTemplate && text != stillTemplate))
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
        _label('ڕەنگ'),
        Wrap(spacing: 8, runSpacing: 8, children: [
          for (final k in AnnounceKind.values)
            _chip(k.label, _kind == k, () => setState(() => _kind = k), key: ValueKey('ann-kind-${k.name}'), icon: k.icon, color: k.color),
        ]),
        _label(widget.supervisor ? 'بۆ کام تیم؟' : 'بۆ کێ؟'),
        Wrap(spacing: 8, runSpacing: 8, children: [
          if (!widget.supervisor)
            _chip('هەموو کارمەندان', _teams.isEmpty && _people.isEmpty, () => _team(null), key: const Key('ann-all')),
          for (final t in widget.teams) _chip(t.name, _teams.contains(t.key), () => _team(t.key), key: ValueKey('ann-team-${t.key}')),
          if (!widget.supervisor)
            _chip(_people.isEmpty ? 'کەسانی دیاریکراو' : 'کەسانی دیاریکراو (${_people.length})', _people.isNotEmpty, _pickPeople,
                key: const Key('ann-people'), icon: Icons.person_add_alt_1_rounded),
        ]),
        if (widget.supervisor)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text('سەرپەرشتیار ئاگادار دەکرێتەوە کە ئەم ئاگادارییەت بڵاو کردەوە.',
                style: TextStyle(fontSize: AppText.sm, color: AppColors.muted, fontWeight: FontWeight.w700)),
          ),
        if (!widget.supervisor) const SizedBox(height: 8),
        if (!widget.supervisor) Wrap(spacing: 8, runSpacing: 8, children: [
          for (final (pick, icon, label) in const [
            (AnnouncePick.absent, Icons.event_busy_rounded, 'ئەوانەی زۆر غیابن'),
            (AnnouncePick.still, Icons.chair_alt_rounded, 'ئەوانەی زۆر دەوەستن'),
          ])
            ActionChip(
              key: ValueKey('ann-list-${pick.name}'),
              avatar: Icon(icon, size: 18, color: AppColors.fg(AppColors.hiVisText)),
              label: Text(label, style: const TextStyle(fontWeight: FontWeight.w700)),
              onPressed: _busy ? null : () => _pickPeople(pick),
            ),
        ]),
        if (_people.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text(
              reach?.$1 == 0
                  ? '${_people.values.join('، ')}: هێشتا ئەکاونتی ئەپی نییە، بۆیە ئاگادارییەکەی پێ ناگات.'
                  : 'تەنها ئەمانە دەیبینن: ${_people.values.take(8).join('، ')}${_people.length > 8 ? ' و ${_people.length - 8} کەسی تر' : ''}',
              key: const Key('ann-names'),
              style: TextStyle(
                  fontSize: AppText.sm, height: 1.6, color: reach?.$1 == 0 ? AppColors.absent : AppColors.muted, fontWeight: FontWeight.w700),
            ),
          ),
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
