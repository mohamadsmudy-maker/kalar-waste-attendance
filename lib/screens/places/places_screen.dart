// lib/screens/places/places_screen.dart
//
// 📍 دوو شوێنی جیا (سەرپەرشتیار)، هەر یەکەیان لە تابێکدا:
//   • ناردنی ئامادەبوون: یەک جار بۆ هەر تیم و شەفتێک؛ چاودێرەکەی و هەموو کارمەندەکانی لێرەوە دەنێرن.
//     کەسێک دەتوانێت شوێنی تایبەتی خۆی هەبێت. سویچی «تەنها لە شوێنی خۆیەوە» هی ئەمەیە.
//   • شوێنی کارکردن: بۆ هەر کەسێک، بۆ نەخشە و پێداچوونەوە؛ ڕێگری لە ناردن ناکات.
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';

import '../../services/attendance_point_service.dart';
import '../../services/attendance_service.dart';
import '../../services/features.dart';
import '../../theme.dart';
import '../../widgets/pro_frame.dart';
import '../../widgets/pro_ui.dart';
import '../admin/quick_search.dart' show quickMatches;
import '../admin/team_area_screen.dart';
import '../attendance_widgets.dart';
import '../tracking_screen.dart' show NeighborhoodLayer, kalarCenter, mapWithNotice, osmTiles;
import 'place_editor.dart';
import 'place_layers.dart';

class PlacesData {
  const PlacesData({
    required this.people,
    this.send = const [],
    this.end = const [],
    this.work = const [],
    this.teams = const [],
    this.shifts = const [],
    this.supervises = const {},
  });

  final List<AttWorker> people;

  /// شوێنی ناردنی ئامادەبوون: هی تیم و شەفتێک، یان تایبەت بە کەسێک
  final List<AttendancePoint> send;

  /// شوێنی کۆتایی کاری هەر کەسێک (نەبوو: سیستەم خۆی کۆتایی پێدەهێنێت)
  final List<AttendancePoint> end;

  /// شوێنی کارکردنی هەر کەسێک
  final List<AttendancePoint> work;
  final List<AttTeam> teams;
  final List<AttShift> shifts;

  /// چاودێر ← ئەو تیمانەی لیستەکەیان دەنێرێت
  final Map<int, List<String>> supervises;

  List<AttendancePoint> of(PlaceKind k) => switch (k) {
        PlaceKind.send => send,
        PlaceKind.end => end,
        PlaceKind.work => work,
      };
}

/// تیمێک لە شەفتێکدا، چاودێرەکەی و ژمارەی کارمەندەکانی
typedef _Group = ({PlaceTarget who, List<String> supervisors, int people});

/// چاودێر ← کرێکار ← شۆفێر ← ستاف
const _jobOrder = {'supervisor': 0, 'worker': 1, 'driver': 2, 'staff': 3};

class PlacesScreen extends StatefulWidget {
  const PlacesScreen({super.key, this.loader, this.initial = PlaceKind.send});

  /// بۆ تاقیکردنەوە: لەبری Supabase
  final Future<PlacesData> Function()? loader;

  /// کام تاب سەرەتا کراوە بێت
  final PlaceKind initial;

  @override
  State<PlacesScreen> createState() => _PlacesScreenState();
}

class _PlacesScreenState extends State<PlacesScreen> {
  final _map = MapController();
  final _search = TextEditingController();
  late PlaceKind _kind = widget.initial;
  PlacesData? _data;
  String? _error;
  String _q = '';
  String? _job;
  String? _team;
  bool? _placed; // null = هەموو، true = دانراوە، false = دانەنراوە

  /// کلیلی [PlaceTarget.key]
  final _selected = <String>{};
  bool _selecting = false;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  bool get _filtered => _q.trim().isNotEmpty || _job != null || _team != null || _placed != null;

  void _noFilters() {
    _search.clear();
    _q = '';
    _job = null;
    _team = null;
    _placed = null;
  }

  void _clearFilters() => setState(_noFilters);

  void _setKind(PlaceKind k) {
    if (k == _kind) return;
    setState(() {
      _kind = k;
      _editing = null;
      _endSelection();
      _noFilters();
    });
  }

  Future<void> _load() async {
    try {
      final d = widget.loader != null ? await widget.loader!() : await _fetch();
      if (!mounted) return;
      setState(() {
        _data = d;
        _error = null;
      });
    } catch (e) {
      if (mounted) setState(() => _error = friendlyError(e, 'بار نەبوو'));
    }
  }

  static Future<PlacesData> _fetch() async {
    final r = await Future.wait<Object>([
      AttendanceService.workers(),
      AttendancePointService.list(PlaceKind.send),
      AttendancePointService.list(PlaceKind.work),
      AttendancePointService.list(PlaceKind.end),
      AttendanceService.teams(),
      AttendanceService.shifts(),
      // تەنها بۆ نیشاندانی ناوی تیمەکە؛ ئەگەر نەهات، شاشەکە هەر کار دەکات
      AttendanceService.users().catchError((Object e) {
        debugPrint('⚠️ places users: $e');
        return const <AppUser>[];
      }),
    ]);
    return PlacesData(
      people: r[0] as List<AttWorker>,
      send: r[1] as List<AttendancePoint>,
      work: r[2] as List<AttendancePoint>,
      end: r[3] as List<AttendancePoint>,
      teams: r[4] as List<AttTeam>,
      shifts: r[5] as List<AttShift>,
      supervises: {
        for (final u in r[6] as List<AppUser>)
          if (u.isSupervisor && u.workerId != null) u.workerId!: u.teams,
      },
    );
  }

  /// شوێنەکانی ئەم تابە
  Map<String, AttendancePoint> get _placeOf => {for (final p in _data?.of(_kind) ?? const <AttendancePoint>[]) p.key: p};

  /// هەر تیمێک لە هەر شەفتێکدا کە کارمەندی تێدایە (یان شوێنی بۆ دانراوە)
  List<_Group> _groups(PlacesData d) => [
        for (final t in d.teams)
          if (t.key != 'supervisors')
            for (final s in d.shifts)
              if ((
                who: PlaceTarget.group(team: t.key, shift: s.key, name: '${t.name} • ${s.name}'),
                supervisors: [
                  for (final w in d.people)
                    if ((d.supervises[w.id]?.contains(t.key) ?? false) && w.shifts.any((x) => x.shift == s.key)) w.name,
                ],
                people: d.people.where((w) => _worksIn(w, t.key, s.key)).length,
              )
                  case final g when g.people > 0 || d.send.any((p) => p.key == g.who.key))
                g,
      ];

  /// کرێکار یان شۆفێرێک کە لەم شەفتەدا لەم تیمەدایە (هەندێک کەس لە هەر شەفتێک لە تیمێکی ترن)
  static bool _worksIn(AttWorker w, String team, String shift) =>
      (w.job == 'worker' || w.job == 'driver') && w.shifts.any((s) => s.shift == shift && (s.team ?? w.team) == team);

  /// تیمەکەی شوێنی ناردنی هەیە (بۆ ئەوەی شوێنی تایبەتی خۆی نییە)
  bool _teamPlaced(AttWorker w, Map<String, AttendancePoint> places) => w.shifts.any((s) => w.isSupervisor
      ? (_data?.supervises[w.id] ?? const []).any((t) => places.containsKey(placeKey(0, t, s.shift)))
      : places.containsKey(placeKey(0, s.team ?? w.team, s.shift)));

  /// تابی ناردن: تیمەکان؛ کەسەکان تەنها ئەوانەی شوێنی تایبەتیان هەیە، یان بە ناو بگەڕێیت (ستاف ئامادەبوون نانێرێت)
  (List<_Group>, List<AttWorker>) _sendShown(PlacesData d) {
    final q = _q.trim(), places = _placeOf;
    return (
      [
        for (final g in _groups(d))
          if (q.isEmpty || quickMatches(q, '${g.who.name} ${g.supervisors.join(' ')}')) g,
      ],
      [
        for (final w in d.people)
          if (w.job != 'staff' && (q.isEmpty ? places.containsKey('${w.id}') : quickMatches(q, '${w.name} ${w.phone}'))) w,
      ]..sort((a, b) => a.name.compareTo(b.name)),
    );
  }

  /// ئەوانەی «هەموو» هەڵیاندەبژێرێت: لە تابی ناردن تیمەکان، و کەسەکان تەنها لە کاتی گەڕاندا
  List<PlaceTarget> _visible(PlacesData d) {
    if (_kind != PlaceKind.send) return [for (final w in _shown) PlaceTarget.of(w)];
    final (groups, people) = _sendShown(d);
    return [for (final g in groups) g.who, if (_q.trim().isNotEmpty) for (final w in people) PlaceTarget.of(w)];
  }

  List<PlaceTarget> _picked(PlacesData d) => [
        for (final g in _groups(d))
          if (_selected.contains(g.who.key)) g.who,
        for (final w in d.people)
          if (_selected.contains('${w.id}')) PlaceTarget.of(w),
      ];

  String _teamName(String key) => _data?.teams.where((t) => t.key == key).firstOrNull?.name ?? '';

  /// «تیمی ناوبازاڕ • بەیانیان»: چاودێر بەو تیمەی لیستەکەی دەنێرێت دەناسرێتەوە
  String _supervisorLine(AttWorker w) {
    final d = _data;
    if (d == null) return '';
    final teams = [for (final k in d.supervises[w.id] ?? const <String>[]) if (_teamName(k).isNotEmpty) _teamName(k)];
    final shifts = [for (final s in w.shifts) ...d.shifts.where((x) => x.key == s.shift).map((x) => x.name)];
    return [
      teams.isEmpty ? 'هیچ تیمێکی بۆ دیاری نەکراوە' : 'تیمی ${teams.join('، ')}',
      if (shifts.isNotEmpty) shifts.join(' و '),
    ].join(' • ');
  }

  Color _color(String team) => teamMapColor(_data?.teams ?? const [], team);

  List<AttWorker> get _shown {
    final d = _data;
    if (d == null) return const [];
    final places = _placeOf;
    final q = _q.trim();
    int teamIndex(String k) => d.teams.indexWhere((t) => t.key == k);
    return d.people
        .where((w) =>
            (_job == null || w.job == _job) &&
            (_team == null || w.team == _team) &&
            (_placed == null || places.containsKey('${w.id}') == _placed) &&
            (q.isEmpty || quickMatches(q, '${w.name} ${w.phone} ${places['${w.id}']?.label ?? ''}')))
        .toList()
      ..sort((a, b) {
        var c = (_jobOrder[a.job] ?? 9).compareTo(_jobOrder[b.job] ?? 9);
        if (c != 0) return c;
        c = teamIndex(a.team).compareTo(teamIndex(b.team));
        return c != 0 ? c : a.name.compareTo(b.name);
      });
  }

  // ── کارەکان ──

  /// کۆمپیوتەر: دەستکاری لە هەمان پەڕەدا، لە جیاتی نەخشەی گشتی (بێ کردنەوەی پەڕەی نوێ)
  List<PlaceTarget>? _editing;

  Future<void> _edit(List<PlaceTarget> who) async {
    if (MediaQuery.sizeOf(context).width >= 1000 && _data != null) {
      setState(() => _editing = who);
      return;
    }
    final changed = await PlaceEditorScreen.open(context, _kind, who, places: _data?.of(_kind));
    if (!changed || !mounted) return;
    setState(_endSelection);
    await _load();
  }

  void _endSelection() {
    _selecting = false;
    _selected.clear();
  }

  void _toggle(String key) => setState(() {
        _selecting = true;
        if (!_selected.remove(key)) _selected.add(key);
      });

  Future<void> _removeSelected() async {
    final places = _placeOf;
    final who = [for (final t in _picked(_data!)) if (places.containsKey(t.key)) t];
    if (who.isEmpty) {
      attSnack(context, 'هیچ کام لەوانەی هەڵبژێردراون شوێنیان نییە', ok: false);
      return;
    }
    if (!await attConfirm(context, title: 'لابردنی شوێن', message: placeClearNote(_kind, who), action: 'لابردن')) return;
    if (!mounted) return;
    await _run(() => AttendancePointService.clearPlace(_kind, who), 'شوێنەکان لابران');
  }

  Future<void> _setEnforce(bool on) async {
    if (on &&
        !await attConfirm(context,
            title: 'چالاککردنی سنووردارکردن؟',
            message: 'چاودێر و کارمەندەکان تەنها لە شوێنی ناردنی تیمەکەیانەوە دەتوانن ئامادەبوون بنێرن '
                'یان دەست بە کار بکەن.${_missing(_data!)}',
            action: 'چالاککردن',
            danger: false)) {
      return;
    }
    if (!mounted) return;
    await _run(() => FeatureService.save({'attendance_point': on}), on ? 'سنووردارکردن چالاک کرا' : 'سنووردارکردن کوژایەوە',
        reload: false);
  }

  /// ئەو تیمانەی هێشتا شوێنی ناردنیان نییە
  String _missing(PlacesData d) {
    final names = [
      for (final g in _groups(d))
        if (!d.send.any((p) => p.key == g.who.key)) g.who.name,
    ];
    return names.isEmpty ? '' : '\n\nئەمانە شوێنیان بۆ دانەنراوە و سنووردار نابن: ${names.join('، ')}.';
  }

  Future<void> _run(Future<String> Function() action, String done, {bool reload = true}) async {
    setState(() => _busy = true);
    try {
      final r = await action();
      if (!mounted) return;
      attSnack(context, r == 'ok' ? done : AttendanceService.message(r), ok: r == 'ok');
      if (r == 'ok' && reload) {
        _endSelection();
        await _load();
      }
    } catch (e) {
      if (mounted) attSnack(context, friendlyError(e), ok: false);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  // ═════════════════════════════════════════════════════════════════════
  // UI
  // ═════════════════════════════════════════════════════════════════════

  static const _tabs = [
    (Icons.share_location_rounded, 'ناردنی ئامادەبوون', 0),
    (Icons.sports_score_rounded, 'کۆتایی کار', 0),
    (Icons.work_outline_rounded, 'شوێنی کارکردن', 0),
  ];

  @override
  Widget build(BuildContext context) {
    final d = _data;
    final desk = ProDesk.of(context);
    final send = _kind == PlaceKind.send;
    return Scaffold(
      appBar: ProBar(
        leading: _selecting
            ? IconButton(
                tooltip: 'داخستنی هەڵبژاردن',
                icon: const Icon(Icons.close_rounded),
                onPressed: () => setState(_endSelection))
            : null,
        title: ProBarTitle(_selecting ? '${_selected.length} هەڵبژێردراو' : 'شوێنی ناردن و کار',
            subtitle: d == null || _selecting ? null : _progress(d)),
        actions: [
          if (_selecting)
            TextButton(
              key: const Key('places-all'),
              onPressed: () => setState(() => _selected.addAll(_visible(d!).map((t) => t.key))),
              child: Text('هەموو',
                  style: TextStyle(color: Theme.of(context).appBarTheme.foregroundColor, fontWeight: FontWeight.w900)),
            )
          else ...[
            IconButton(
                key: const Key('places-select'),
                tooltip: send ? 'هەڵبژاردنی چەند تیم' : 'هەڵبژاردنی چەند کەس',
                icon: const Icon(Icons.checklist_rounded),
                onPressed: d == null ? null : () => setState(() => _selecting = true)),
            IconButton(tooltip: 'نوێکردنەوە', icon: const Icon(Icons.refresh_rounded), onPressed: _load),
          ],
        ],
        // کۆمپیوتەر: هەمان تابی بەشەکانی تر
        bottom: desk
            ? ProTabStrip(
                items: _tabs,
                at: _kind.index,
                onTap: (i) => _setKind(PlaceKind.values[i]),
                keys: (i) => Key('places-tab-${PlaceKind.values[i].name}'),
              )
            : null,
      ),
      bottomNavigationBar: _selecting && _selected.isNotEmpty ? _selectionBar() : null,
      body: Column(children: [
        if (_busy) const LinearProgressIndicator(minHeight: 3),
        if (!desk)
          Container(
            width: double.infinity,
            color: AppColors.surface,
            padding: const EdgeInsets.fromLTRB(14, 12, 14, 0),
            child: SegmentedButton<PlaceKind>(
              key: const Key('places-tabs'),
              showSelectedIcon: false,
              segments: [
                // مۆبایل: سێ تاب، بە ناوی کورت و بێ وێنۆچکە
                for (final (i, label) in const ['ئامادەبوون', 'کۆتایی کار', 'شوێنی کار'].indexed)
                  ButtonSegment(value: PlaceKind.values[i], label: Text(label, maxLines: 1)),
              ],
              selected: {_kind},
              onSelectionChanged: (s) => _setKind(s.first),
            ),
          ),
        Expanded(child: _body(d)),
      ]),
    );
  }

  /// «4 لە 6 تیم شوێنیان بۆ دانراوە»
  String _progress(PlacesData d) {
    final places = _placeOf;
    if (_kind != PlaceKind.send) {
      return '${d.people.where((w) => places.containsKey('${w.id}')).length} لە ${d.people.length} کەس شوێنیان بۆ دانراوە';
    }
    final groups = _groups(d);
    return '${groups.where((g) => places.containsKey(g.who.key)).length} لە ${groups.length} تیم شوێنیان بۆ دانراوە';
  }

  Widget _body(PlacesData? d) {
    if (d == null) {
      return _error == null
          ? const Center(child: CircularProgressIndicator())
          : ProPage(children: [attErrorView(_error!, _load, card: true)]);
    }
    return LayoutBuilder(builder: (context, cs) {
      if (cs.maxWidth < 1000) return _list(d, wide: false);
      final side = ProPage.side(cs.maxWidth), editing = _editing;
      return Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        SizedBox(width: _paneW + side + 16, child: _list(d, wide: true)),
        Expanded(
          child: Padding(
            padding: EdgeInsetsDirectional.fromSTEB(0, 20, side, 24),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(AppRadius.xl),
              child: editing == null
                  ? _overview(d, controller: _map)
                  : PlaceEditorScreen.forTargets(
                      _kind,
                      editing,
                      d.of(_kind),
                      key: ValueKey('edit-${editing.map((t) => t.key).join(',')}'),
                      onDone: (changed) async {
                        setState(() {
                          _editing = null;
                          if (changed) _endSelection();
                        });
                        if (changed) await _load();
                      },
                    ),
            ),
          ),
        ),
      ]);
    });
  }

  Widget _selectionBar() => Material(
        color: AppColors.surface,
        elevation: 10,
        child: SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
            child: Row(children: [
              Expanded(
                child: FilledButton.icon(
                  key: const Key('places-assign'),
                  style: FilledButton.styleFrom(backgroundColor: placeBlue, minimumSize: const Size(0, 50)),
                  onPressed: _busy ? null : () => _edit(_picked(_data!)),
                  icon: const Icon(Icons.add_location_alt_rounded),
                  label: Text('دانانی شوێن بۆ ${placeCount(_picked(_data!))}', style: const TextStyle(fontWeight: FontWeight.w900)),
                ),
              ),
              const SizedBox(width: 8),
              IconButton.outlined(
                key: const Key('places-remove'),
                tooltip: 'لابردنی شوێنەکانیان',
                onPressed: _busy ? null : _removeSelected,
                icon: Icon(Icons.location_off_rounded, color: AppColors.absent),
              ),
            ]),
          ),
        ),
      );

  /// کۆمپیوتەر: پانیی ستوونی ناوەکان لە تەنیشت نەخشەکە
  static const double _paneW = 392;

  Widget _list(PlacesData d, {required bool wide}) {
    // کۆمپیوتەر: هەمان بۆشایی لای پەڕەکانی تر، و 16 لە نێوان لیست و نەخشەکە
    final pane = wide
        ? const EdgeInsetsDirectional.only(start: ProDesk.side, end: 16)
        : const EdgeInsetsDirectional.symmetric(horizontal: 14);
    // 🔎 گەڕان و فلتەر لە سەرەوە دەمێننەوە، لیستەکە لە ژێریان دەجووڵێت
    return Column(children: [
      _searchBar(d, wide: wide),
      Expanded(
        child: RefreshIndicator(
          onRefresh: _load,
          child: CustomScrollView(
            key: ValueKey(_kind),
            physics: const AlwaysScrollableScrollPhysics(),
            slivers: _kind == PlaceKind.send ? _sendList(d, pane, wide: wide) : _workList(d, pane, wide: wide),
          ),
        ),
      ),
    ]);
  }

  /// 📍 تابی ناردن: سویچەکە، هەر تیم و شەفتێک، و ئەوانەی شوێنی تایبەتیان هەیە
  List<Widget> _sendList(PlacesData d, EdgeInsetsDirectional pane, {required bool wide}) {
    final places = _placeOf;
    final searching = _q.trim().isNotEmpty;
    final (groups, people) = _sendShown(d);
    return [
      SliverPadding(
        padding: pane.copyWith(top: wide ? 0 : 12, bottom: 24),
        sliver: SliverList.list(children: [
          if (!searching) ...[_enforceCard(), const SizedBox(height: 16)],
          if (groups.isNotEmpty) ...[
            ProHeading('تیمەکان',
                icon: Icons.groups_rounded,
                color: placeBlue,
                hint: 'چاودێر و هەموو کارمەندەکانی تیمەکە لەم شوێنەوە ئامادەبوون دەنێرن.'),
            const SizedBox(height: 10),
            for (final g in groups) Padding(padding: const EdgeInsets.only(bottom: 8), child: _groupRow(g, places[g.who.key])),
          ],
          if (!wide && !searching) ...[const SizedBox(height: 6), _mapCard(d)],
          if (people.isNotEmpty) ...[
            const SizedBox(height: 14),
            ProHeading(searching ? 'کەسەکان' : 'شوێنی تایبەت',
                icon: Icons.person_pin_circle_rounded,
                color: placeBlue,
                hint: searching
                    ? 'دەست لە ناوێک بدە تا شوێنێکی تایبەتی بۆ دابنێیت، لەبری شوێنی تیمەکەی.'
                    : 'ئەمانە لەبری شوێنی تیمەکەیان، لە شوێنی خۆیانەوە دەنێرن.'),
            const SizedBox(height: 10),
            for (final w in people)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: _personRow(w, places['${w.id}'], byTeam: _teamPlaced(w, places)),
              ),
          ],
          if (searching && groups.isEmpty && people.isEmpty)
            attEmptyView(Icons.person_search_rounded, 'هیچ تیم یان کەسێک نەدۆزرایەوە', hint: 'ناوێکی تر بنووسە.', card: true),
          if (!searching) ...[
            const SizedBox(height: 14),
            const ProHint('کەسێک لە شوێنێکی ترەوە ئامادەبوون دەنێرێت؟ لە سەرەوە بە ناوەکەی بگەڕێ و شوێنی تایبەتی خۆی بۆ دابنێ.'),
          ],
        ]),
      ),
    ];
  }

  /// 🛠 تابی کارکردن: هەموو کەسەکان بە فلتەرەوە
  List<Widget> _workList(PlacesData d, EdgeInsetsDirectional pane, {required bool wide}) {
    final places = _placeOf, shown = _shown;
    final placedCount = d.people.where((w) => places.containsKey('${w.id}')).length;
    return [
      SliverPadding(
        padding: pane.copyWith(top: wide ? 0 : 12, bottom: wide ? 12 : 10),
        sliver: SliverList.list(children: [
          if (_kind == PlaceKind.end)
            const ProHint('شوێنی بۆ دانەنراوە: سیستەم خۆی لە کۆتایی شەفتدا کارەکەی کۆتایی پێدەهێنێت. '
                'دانراوە: تەنها لەو شوێنەوە دەتوانێت «کۆتایی کار» دابگرێت. '
                'شوێنی دەستپێکردنی کەسێک لە تابی «ناردنی ئامادەبوون» بە گەڕان بە ناوەکەی دادەنرێت.')
          else
            const ProHint('لە کوێ کار دەکەن. بۆ نەخشە و پێداچوونەوەیە، و ڕێگری لە ناردنی ئامادەبوون ناکات.'),
          const SizedBox(height: 10),
          if (_kind == PlaceKind.work) Material(
            color: AppColors.surface,
            shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(AppRadius.lg), side: BorderSide(color: AppColors.line)),
            child: ProLinkTile(
              key: const Key('places-team-areas'),
              icon: Icons.pentagon_outlined,
              color: placeBlue,
              title: 'ناوچەی کاری هەموو تیمەکە',
              subtitle: 'سنوورێک بۆ تیمێک، لەبری یەک بە یەک',
              onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => TeamAreaScreen(teams: d.teams))),
            ),
          ),
          if (!wide) ...[
            const SizedBox(height: 10),
            // کۆمپیوتەر: هەمان ژمارەکان لەسەر دوگمەکانی فلتەرن
            Row(children: [
              Expanded(
                  child: _statTile(true, placedCount, 'شوێنیان دانراوە', Icons.where_to_vote_rounded, AppColors.present)),
              const SizedBox(width: 10),
              Expanded(
                  child: _statTile(false, d.people.length - placedCount, 'دانەنراوە', Icons.wrong_location_rounded,
                      AppColors.warn)),
            ]),
            const SizedBox(height: 10),
            _mapCard(d),
          ],
        ]),
      ),
      if (shown.isEmpty)
        SliverPadding(
          padding: pane,
          sliver: SliverToBoxAdapter(
            child: attEmptyView(Icons.person_search_rounded, 'هیچ کەسێک نەدۆزرایەوە',
                hint: 'فلتەرەکان لاببە یان ناوێکی تر بنووسە.', card: true),
          ),
        )
      else
        SliverPadding(
          padding: pane.copyWith(bottom: 24),
          sliver: SliverList.separated(
            itemCount: shown.length,
            separatorBuilder: (_, _) => const SizedBox(height: 8),
            itemBuilder: (_, i) => _personRow(shown[i], places['${shown[i].id}']),
          ),
        ),
    ];
  }

  /// 🔎 گەڕان؛ تابی کارکردن: لەگەڵ فلتەری پیشە، شوێن و تیم
  Widget _searchBar(PlacesData d, {required bool wide}) {
    final work = _kind != PlaceKind.send;
    // کۆمپیوتەر: ماوس ناتوانێت بە لادا بیجووڵێنێت، بۆیە دوگمەکان دەچنە ڕیزی تر
    Widget chips(List<Widget> c) => wide ? Wrap(spacing: 8, runSpacing: 8, children: c) : _filterRow(c);
    final places = _placeOf;
    int jobCount(String j) => d.people.where((w) => w.job == j).length;
    final noPlace = d.people.where((w) => !places.containsKey('${w.id}')).length;
    return Material(
      color: wide ? Colors.transparent : AppColors.surface,
      child: Container(
        decoration: wide ? null : BoxDecoration(border: Border(bottom: BorderSide(color: AppColors.line))),
        padding: wide
            ? const EdgeInsetsDirectional.fromSTEB(ProDesk.side, 20, 16, 12)
            : const EdgeInsets.fromLTRB(14, 10, 14, 10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            ProSearch(
              fieldKey: const Key('places-search'),
              controller: _search,
              hint: work ? 'گەڕان بە ناو، مۆبایل یان شوێن…' : 'گەڕان بە ناوی تیم یان کەس…',
              onChanged: (v) => setState(() => _q = v),
              onClear: _q.isEmpty
                  ? null
                  : () => setState(() {
                        _search.clear();
                        _q = '';
                      }),
            ),
            if (work) ...[
              SizedBox(height: wide ? 12 : 8),
              chips([
                ProPill(
                  key: const Key('places-f-all'),
                  dense: true,
                  label: 'هەموو',
                  selected: _job == null && _placed == null,
                  onTap: () => setState(() {
                    _job = null;
                    _placed = null;
                  }),
                ),
                ProPill(
                  key: const Key('places-f-none'),
                  dense: true,
                  dot: AppColors.warn,
                  label: 'بێ شوێن',
                  count: noPlace,
                  selected: _placed == false,
                  onTap: () => setState(() => _placed = _placed == false ? null : false),
                ),
                ProPill(
                  key: const Key('places-f-placed'),
                  dense: true,
                  dot: AppColors.present,
                  label: 'دانراوە',
                  count: d.people.length - noPlace,
                  selected: _placed == true,
                  onTap: () => setState(() => _placed = _placed == true ? null : true),
                ),
                for (final j in const ['supervisor', 'worker', 'driver', 'staff'])
                  if (jobCount(j) > 0)
                    ProPill(
                      key: Key('places-f-$j'),
                      dense: true,
                      label: jobNames[j]!,
                      count: jobCount(j),
                      selected: _job == j,
                      onTap: () => setState(() => _job = _job == j ? null : j),
                    ),
              ]),
              if (d.teams.length > 1) ...[
                SizedBox(height: wide ? 12 : 8),
                if (wide)
                  // کۆمپیوتەر: تیمەکان لە یەک لیستی کورتدا
                  DropdownButtonFormField<String?>(
                    key: ValueKey('places-team-$_team'),
                    initialValue: _team,
                    isDense: true,
                    isExpanded: true,
                    decoration: const InputDecoration(isDense: true, prefixIcon: Icon(Icons.groups_rounded, size: 20)),
                    items: [
                      const DropdownMenuItem<String?>(value: null, child: Text('هەموو تیمەکان')),
                      for (final t in d.teams.where((t) => d.people.any((w) => w.team == t.key)))
                        DropdownMenuItem<String?>(
                          value: t.key,
                          child: Row(children: [
                            CircleAvatar(radius: 5, backgroundColor: _color(t.key)),
                            const SizedBox(width: 8),
                            Expanded(child: Text(t.name, overflow: TextOverflow.ellipsis)),
                          ]),
                        ),
                    ],
                    onChanged: (v) => setState(() => _team = v),
                  )
                else
                  chips([
                    for (final t in [null, ...d.teams.where((t) => d.people.any((w) => w.team == t.key))])
                      ProPill(
                        dense: true,
                        dot: t == null ? null : _color(t.key),
                        label: t == null ? 'هەموو تیمەکان' : t.name,
                        selected: _team == t?.key,
                        onTap: () => setState(() => _team = t?.key),
                      ),
                  ]),
              ],
              if (_filtered)
                Row(
                  children: [
                    Text(
                      '${_shown.length} کەس',
                      key: const Key('places-count'),
                      style: const TextStyle(fontWeight: FontWeight.w800),
                    ),
                    const Spacer(),
                    TextButton.icon(
                      key: const Key('places-clear'),
                      onPressed: _clearFilters,
                      icon: const Icon(Icons.filter_alt_off_rounded, size: 18),
                      label: const Text('لابردنی فلتەر'),
                    ),
                  ],
                ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _filterRow(List<Widget> chips) => SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(children: [
          for (final c in chips) Padding(padding: const EdgeInsetsDirectional.only(end: 8), child: c),
        ]),
      );

  Widget _enforceCard() => ValueListenableBuilder<Features>(
        valueListenable: FeatureService.current,
        builder: (context, f, _) {
          final on = f.attendancePoint;
          final color = on ? AppColors.present : AppColors.warn;
          return Container(
            padding: const EdgeInsets.fromLTRB(12, 10, 8, 10),
            decoration: BoxDecoration(
              color: color.withValues(alpha: .08),
              borderRadius: BorderRadius.circular(AppRadius.lg),
              border: Border.all(color: color.withValues(alpha: .4)),
            ),
            child: Row(children: [
              Icon(on ? Icons.verified_user_rounded : Icons.shield_outlined, color: color),
              const SizedBox(width: 10),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  const Text('تەنها لە شوێنی خۆیەوە', style: TextStyle(fontWeight: FontWeight.w900)),
                  Text(
                    on
                        ? 'چالاکە: لە دەرەوەی شوێنی ناردن ناتوانن ئامادەبوون بنێرن.'
                        : 'کوژاوەیە: شوێنەکان پاشەکەوت دەبن، بەڵام لە هەر شوێنێکەوە دەتوانن بنێرن.',
                    style: TextStyle(fontSize: AppText.sm, color: AppColors.muted, height: 1.5),
                  ),
                ]),
              ),
              Switch(key: const Key('places-enforce'), value: on, onChanged: _busy ? null : _setEnforce),
            ]),
          );
        },
      );

  Widget _statTile(bool value, int n, String label, IconData icon, Color color) {
    final sel = _placed == value;
    return Material(
      color: sel ? color.withValues(alpha: .14) : AppColors.surface,
      borderRadius: BorderRadius.circular(AppRadius.lg),
      child: InkWell(
        borderRadius: BorderRadius.circular(AppRadius.lg),
        onTap: () => setState(() => _placed = sel ? null : value),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(AppRadius.lg),
            border: Border.all(color: sel ? color : AppColors.line, width: sel ? 1.6 : 1),
          ),
          child: Row(children: [
            Icon(icon, color: color),
            const SizedBox(width: 10),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('$n', style: const TextStyle(fontSize: AppText.xl, fontWeight: FontWeight.w900, height: 1.1)),
                Text(label,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: AppText.sm, color: AppColors.muted, height: 1.25)),
              ]),
            ),
          ]),
        ),
      ),
    );
  }

  Widget _mapCard(PlacesData d) => ClipRRect(
        borderRadius: BorderRadius.circular(AppRadius.xl),
        child: SizedBox(
          height: 220,
          child: Stack(children: [
            // دوگمەی جۆری نەخشە لە ژێر «نەخشەی تەواو»، نەک لە پشتی
            Positioned.fill(child: _overview(d, top: 56)),
            PositionedDirectional(
              top: 8,
              end: 8,
              child: FilledButton.icon(
                key: const Key('places-full-map'),
                style: FilledButton.styleFrom(
                    backgroundColor: placeBlue, padding: const EdgeInsets.symmetric(horizontal: 14)),
                onPressed: () => Navigator.of(context).push(MaterialPageRoute(
                  builder: (ctx) => Scaffold(
                    appBar: ProBar(title: ProBarTitle(_kind.title)),
                    // داخستنی نەخشە پێش دەستکاری، بۆ ئەوەی دوای پاشەکەوت نوێ بێت
                    body: _overview(d, onTap: (who) {
                      Navigator.pop(ctx);
                      _edit(who);
                    }),
                  ),
                )),
                icon: const Icon(Icons.fullscreen_rounded, size: 18),
                label: const Text('نەخشەی تەواو', style: TextStyle(fontWeight: FontWeight.w800)),
              ),
            ),
          ]),
        ),
      );

  /// نەخشەی شوێنەکانی ئەم تابە؛ دەستلێدان لە ناو = دەستکاری (هەمان شوێنی چەند کەسێک: هەموویان پێکەوە)
  Widget _overview(PlacesData d, {MapController? controller, void Function(List<PlaceTarget> who)? onTap, double top = 0}) {
    final known = {
      for (final g in _groups(d)) g.who.key: g.who,
      for (final w in d.people) '${w.id}': PlaceTarget.of(w),
    };
    final places = [for (final p in d.of(_kind)) if (known.containsKey(p.key)) p];
    final merged = mergePlaces(places);
    final pts = [for (final p in merged) ...p.first.outline];
    return mapWithNotice(FlutterMap(
      key: ValueKey(Object.hashAll([_kind, for (final p in places) '${p.key}-${p.updatedAt}'])),
      mapController: controller,
      options: MapOptions(
        initialCameraFit: pts.length < 2
            ? null
            : CameraFit.coordinates(coordinates: pts, padding: const EdgeInsets.all(40), maxZoom: 16.5),
        initialCenter: kalarCenter,
        initialZoom: 13.5,
      ),
      children: [
        osmTiles(),
        const NeighborhoodLayer(tappable: false),
        ...placeLayers([for (final p in merged) PlaceDraw(p.first, _color(known[p.first.key]!.team))]),
        MarkerLayer(markers: [
          for (final p in merged)
            Marker(
              point: placeLabelPoint(p.first),
              width: 170,
              height: 28,
              child: GestureDetector(
                onTap: () => (onTap ?? _edit)([for (final x in p) known[x.key]!]),
                child: PlaceTag(placesTitle(p), _color(known[p.first.key]!.team)),
              ),
            ),
        ]),
      ],
    ), top: top);
  }

  Widget _groupRow(_Group g, AttendancePoint? p) => _row(
        g.who,
        lines: 2,
        subtitle: [
          if (p != null && p.label.isNotEmpty) p.label,
          g.supervisors.isEmpty ? 'چاودێری نییە' : 'چاودێر: ${g.supervisors.join('، ')}',
          '${g.people} کەس',
        ].join(' • '),
        pill: _pill(p, none: 'دیاری بکە', icon: Icons.add_location_alt_outlined, needed: true),
      );

  /// [byTeam]: شوێنی خۆی نییە، بەڵام شوێنی تیمەکەی بەکاردێنێت
  Widget _personRow(AttWorker w, AttendancePoint? p, {bool byTeam = false}) => _row(
        PlaceTarget.of(w),
        lines: w.isSupervisor ? 2 : 1,
        subtitle: [
          if (w.isSupervisor)
            _supervisorLine(w)
          else ...[
            ?jobNames[w.job],
            if (_teamName(w.team).isNotEmpty && !_teamName(w.team).startsWith(jobNames[w.job] ?? '—')) _teamName(w.team),
          ],
          if (p != null && p.label.isNotEmpty) p.label,
        ].join(' • '),
        pill: byTeam
            ? _pill(p, none: 'هی تیمەکەی', icon: Icons.groups_rounded)
            : _kind == PlaceKind.end
                ? _pill(p, none: 'خۆکار', icon: Icons.autorenew_rounded)
                : _pill(p, none: 'نییە'),
      );

  Widget _row(PlaceTarget t, {required String subtitle, required Widget pill, required int lines}) {
    final color = _color(t.team);
    // هەڵبژێردراو، یان ئەوەی ئێستا لە لای چەپ دەستکاری دەکرێت
    final checked = _selected.contains(t.key) || (_editing?.any((e) => e.key == t.key) ?? false);
    return Material(
      color: checked ? Color.alphaBlend(placeBlue.withValues(alpha: .08), AppColors.surface) : AppColors.surface,
      borderRadius: BorderRadius.circular(AppRadius.lg),
      child: InkWell(
        key: ValueKey('place-row-${t.key}'),
        borderRadius: BorderRadius.circular(AppRadius.lg),
        onTap: _selecting ? () => _toggle(t.key) : () => _edit([t]),
        onLongPress: () => _toggle(t.key),
        child: Container(
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(AppRadius.lg),
            border: Border.all(color: checked ? placeBlue : AppColors.line),
          ),
          child: Row(children: [
            if (_selecting)
              Checkbox(value: checked, onChanged: (_) => _toggle(t.key))
            else
              CircleAvatar(
                backgroundColor: color.withValues(alpha: .14),
                child: t.isGroup
                    ? Icon(Icons.groups_rounded, size: 22, color: AppColors.onTint(color, min: 5.2))
                    : Text(t.name.isEmpty ? '?' : t.name.characters.first,
                        style: TextStyle(fontWeight: FontWeight.w900, color: AppColors.onTint(color, min: 5.2))),
              ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(t.name,
                    maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w900)),
                const SizedBox(height: 2),
                Text(subtitle,
                    maxLines: lines,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: AppText.sm, color: AppColors.muted)),
              ]),
            ),
            const SizedBox(width: 8),
            pill,
          ]),
        ),
      ),
    );
  }

  /// قەبارەی شوێنەکە؛ [none] و [icon] ئەگەر نەبوو ([needed]: دەبێت دیاری بکرێت، بە ڕەنگی ئاگاداری)
  Widget _pill(AttendancePoint? p, {required String none, IconData icon = Icons.location_off_outlined, bool needed = false}) {
    final color = p != null
        ? AppColors.onTint(placeBlue, min: 5.2)
        : needed
            ? AppColors.fg(AppColors.hiVisText)
            : AppColors.muted;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
      decoration: BoxDecoration(
        color: p != null
            ? placeBlue.withValues(alpha: .1)
            : needed
                ? AppColors.hiVisText.withValues(alpha: .1)
                : AppColors.paper,
        borderRadius: BorderRadius.circular(AppRadius.xl),
      ),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        Icon(
            p == null
                ? icon
                : p.isLine
                    ? Icons.timeline_rounded
                    : Icons.radio_button_checked_rounded,
            size: 14,
            color: color),
        const SizedBox(width: 4),
        Text(
          p == null ? none : AttendancePointService.formatMeters(p.isLine ? p.lineLength : p.radius.toDouble()),
          style: TextStyle(fontSize: AppText.sm, fontWeight: FontWeight.w800, color: color),
        ),
      ]),
    );
  }
}
