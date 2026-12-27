// lib/screens/places/work_places_screen.dart
//
// 📍 شوێنی کارکردن (سەرپەرشتیار): شوێنی هەر چاودێر، کرێکار و شۆفێرێک لەسەر نەخشە —
// چاودێرەکان لە سەرەوە: لەم شوێنەوە ئامادەبوونی خۆیان و لیستی تیمەکەیان دەنێرن.
// بازنە یان هێڵ. دانانی کۆمەڵ، فلتەر، و سویچی «تەنها لە شوێنی خۆیەوە ئامادەبوون».
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';

import '../../services/attendance_point_service.dart';
import '../../services/attendance_service.dart';
import '../../services/features.dart';
import '../../theme.dart';
import '../../widgets/pro_ui.dart';
import '../admin/quick_search.dart' show quickMatches;
import '../attendance_widgets.dart';
import '../tracking_screen.dart' show NeighborhoodLayer, kalarCenter, mapWithNotice, osmTiles;
import 'place_editor.dart';
import 'place_layers.dart';

class WorkPlacesData {
  const WorkPlacesData(
      {required this.people, required this.places, this.teams = const [], this.shifts = const [], this.supervises = const {}});

  final List<AttWorker> people;
  final List<AttendancePoint> places;
  final List<AttTeam> teams;
  final List<AttShift> shifts;

  /// چاودێر ← ئەو تیمانەی لیستەکەیان دەنێرێت
  final Map<int, List<String>> supervises;
}

/// چاودێر ← کرێکار ← شۆفێر ← ستاف
const _jobOrder = {'supervisor': 0, 'worker': 1, 'driver': 2, 'staff': 3};

class WorkPlacesScreen extends StatefulWidget {
  const WorkPlacesScreen({super.key, this.loader});

  /// بۆ تاقیکردنەوە: لەبری Supabase
  final Future<WorkPlacesData> Function()? loader;

  @override
  State<WorkPlacesScreen> createState() => _WorkPlacesScreenState();
}

class _WorkPlacesScreenState extends State<WorkPlacesScreen> {
  final _map = MapController();
  final _search = TextEditingController();
  WorkPlacesData? _data;
  String? _error;
  String _q = '';
  String? _job;
  String? _team;
  bool? _placed; // null = هەموو، true = دانراوە، false = دانەنراوە
  final _selected = <int>{};
  bool _selecting = false;
  bool _busy = false;
  int? _focus; // کۆمپیوتەر: کەسی دیارکراو لەسەر نەخشە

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

  void _clearFilters() => setState(() {
        _search.clear();
        _q = '';
        _job = null;
        _team = null;
        _placed = null;
      });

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

  static Future<WorkPlacesData> _fetch() async {
    final r = await Future.wait<Object>([
      AttendanceService.workers(),
      AttendancePointService.list(),
      AttendanceService.teams(),
      AttendanceService.shifts(),
      // تەنها بۆ نیشاندانی ناوی تیمەکە؛ ئەگەر نەهات، شاشەکە هەر کار دەکات
      AttendanceService.users().catchError((Object e) {
        debugPrint('⚠️ places users: $e');
        return const <AppUser>[];
      }),
    ]);
    return WorkPlacesData(
      people: r[0] as List<AttWorker>,
      places: r[1] as List<AttendancePoint>,
      teams: r[2] as List<AttTeam>,
      shifts: r[3] as List<AttShift>,
      supervises: {
        for (final u in r[4] as List<AppUser>)
          if (u.isSupervisor && u.workerId != null) u.workerId!: u.teams,
      },
    );
  }

  Map<int, AttendancePoint> get _placeOf => {for (final p in _data?.places ?? const <AttendancePoint>[]) p.workerId: p};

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
            (_placed == null || places.containsKey(w.id) == _placed) &&
            (q.isEmpty || quickMatches(q, '${w.name} ${w.phone} ${places[w.id]?.label ?? ''}')))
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
  List<AttWorker>? _editing;

  Future<void> _edit(List<AttWorker> people) async {
    if (MediaQuery.sizeOf(context).width >= 1000 && _data != null) {
      setState(() => _editing = people);
      return;
    }
    final changed = await PlaceEditorScreen.open(context, [for (final w in people) PlacePerson.of(w)],
        places: _data?.places);
    if (!changed || !mounted) return;
    setState(_endSelection);
    await _load();
  }

  void _endSelection() {
    _selecting = false;
    _selected.clear();
  }

  void _toggle(int id) => setState(() {
        _selecting = true;
        if (!_selected.remove(id)) _selected.add(id);
      });

  Future<void> _removeSelected() async {
    final ids = _selected.where(_placeOf.containsKey).toList();
    if (ids.isEmpty) {
      attSnack(context, 'هیچ کام لەوانەی هەڵبژێردراون شوێنیان نییە', ok: false);
      return;
    }
    if (!await attConfirm(context,
        title: 'لابردنی شوێن',
        message: 'شوێنی ${ids.length} کەس لادەبرێت و لە هەر شوێنێکەوە دەتوانن ئامادەبوون بنێرن.',
        action: 'لابردن')) {
      return;
    }
    if (!mounted) return;
    await _run(() => AttendancePointService.clearMany(ids), 'شوێنەکان لابران');
  }

  Future<void> _setEnforce(bool on) async {
    if (on &&
        !await attConfirm(context,
            title: 'چالاککردنی سنووردارکردن؟',
            message: 'ئەوانەی شوێنیان بۆ دانراوە تەنها لە شوێنی خۆیانەوە دەتوانن ئامادەبوون بنێرن '
                'یان دەست بە کار بکەن. ئەوانەی شوێنیان نییە سنووردار نین.',
            action: 'چالاککردن',
            danger: false)) {
      return;
    }
    if (!mounted) return;
    await _run(() => FeatureService.save({'attendance_point': on}), on ? 'سنووردارکردن چالاک کرا' : 'سنووردارکردن کوژایەوە',
        reload: false);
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

  @override
  Widget build(BuildContext context) {
    final d = _data;
    final shown = _shown;
    return Scaffold(
      appBar: AppBar(
        leading: _selecting
            ? IconButton(
                tooltip: 'داخستنی هەڵبژاردن',
                icon: const Icon(Icons.close_rounded),
                onPressed: () => setState(_endSelection))
            : null,
        title: Text(_selecting ? '${_selected.length} هەڵبژێردراو' : 'شوێنی کارکردن'),
        actions: [
          if (_selecting)
            TextButton(
              key: const Key('places-all'),
              onPressed: () => setState(() => _selected.addAll(shown.map((w) => w.id))),
              child: const Text('هەموو', style: TextStyle(color: Colors.white, fontWeight: FontWeight.w900)),
            )
          else ...[
            IconButton(
                key: const Key('places-select'),
                tooltip: 'هەڵبژاردنی چەند کەس',
                icon: const Icon(Icons.checklist_rounded),
                onPressed: d == null ? null : () => setState(() => _selecting = true)),
            IconButton(tooltip: 'نوێکردنەوە', icon: const Icon(Icons.refresh_rounded), onPressed: _load),
          ],
        ],
        bottom: _busy
            ? const PreferredSize(preferredSize: Size.fromHeight(3), child: LinearProgressIndicator(minHeight: 3))
            : null,
      ),
      bottomNavigationBar: _selecting && _selected.isNotEmpty ? _selectionBar() : null,
      body: d == null
          ? Center(
              child: _error == null
                  ? const CircularProgressIndicator()
                  : Padding(
                      padding: const EdgeInsets.all(24),
                      child: Column(mainAxisSize: MainAxisSize.min, children: [
                        Text(_error!, textAlign: TextAlign.center),
                        const SizedBox(height: 12),
                        FilledButton.tonal(onPressed: _load, child: const Text('دووبارە')),
                      ]),
                    ),
            )
          : LayoutBuilder(builder: (context, cs) {
              if (cs.maxWidth >= 1000) {
                return Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  SizedBox(width: 300, child: _list(d, shown, wide: true)),
                  Expanded(
                    child: _editing == null
                        ? _overview(d, controller: _map)
                        : PlaceEditorScreen.forPeople(
                            [for (final w in _editing!) PlacePerson.of(w)],
                            d.places,
                            key: ValueKey('edit-${_editing!.map((w) => w.id).join(',')}'),
                            onDone: (changed) async {
                              setState(() {
                                _editing = null;
                                if (changed) _endSelection();
                              });
                              if (changed) await _load();
                            },
                          ),
                  ),
                ]);
              }
              return _list(d, shown, wide: false);
            }),
    );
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
                  onPressed: _busy
                      ? null
                      : () => _edit(_data!.people.where((w) => _selected.contains(w.id)).toList()),
                  icon: const Icon(Icons.add_location_alt_rounded),
                  label: Text('دانانی شوێن بۆ ${_selected.length} کەس', style: const TextStyle(fontWeight: FontWeight.w900)),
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

  Widget _list(WorkPlacesData d, List<AttWorker> shown, {required bool wide}) {
    final places = _placeOf;
    final placedCount = d.people.where((w) => places.containsKey(w.id)).length;
    // بێ فلتەر: چاودێرەکان لە سەرەوەن، بۆیە لە لیستی خوارەوە دووبارە نابنەوە
    final plain = !_filtered;
    final supervisors = plain ? shown.where((w) => w.isSupervisor).toList() : const <AttWorker>[];
    if (supervisors.isNotEmpty) shown = shown.where((w) => !w.isSupervisor).toList();
    // 🔎 گەڕان و فلتەر لە سەرەوە دەمێننەوە، لیستەکە لە ژێریان دەجووڵێت
    return Column(children: [
      _searchBar(d, shown.length + supervisors.length, wide: wide),
      Expanded(
        child: RefreshIndicator(
          onRefresh: _load,
          child: CustomScrollView(slivers: [
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(14, 12, 14, 8),
          sliver: SliverList.list(children: [
            _enforceCard(compact: wide),
            const SizedBox(height: 10),
            if (supervisors.isNotEmpty) ...[
              _supervisorsCard(supervisors, places, wide: wide),
              const SizedBox(height: 14),
              const ProHeading('هەموو کارمەندەکان', icon: Icons.groups_rounded),
              const SizedBox(height: 10),
            ],
            Row(children: [
              Expanded(
                  child: _statTile(true, placedCount, wide ? 'دانراوە' : 'شوێنیان دانراوە', Icons.where_to_vote_rounded,
                      AppColors.present,
                      compact: wide)),
              SizedBox(width: wide ? 8 : 10),
              Expanded(
                  child: _statTile(false, d.people.length - placedCount, 'دانەنراوە', Icons.wrong_location_rounded,
                      AppColors.fg(const Color(0xFFD97706)),
                      compact: wide)),
            ]),
            if (!wide) ...[
              const SizedBox(height: 10),
              _mapCard(d),
            ],
          ]),
        ),
        if (shown.isEmpty)
          const SliverToBoxAdapter(
            child: Padding(
              padding: EdgeInsets.all(32),
              child: Center(child: Text('هیچ کەسێک نەدۆزرایەوە', style: TextStyle(fontWeight: FontWeight.w800))),
            ),
          )
        else
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(14, 0, 14, 24),
            sliver: SliverList.separated(
              itemCount: shown.length,
              separatorBuilder: (_, _) => const SizedBox(height: 8),
              itemBuilder: (_, i) => _row(shown[i], places[shown[i].id], wide: wide),
            ),
          ),
          ]),
        ),
      ),
    ]);
  }

  /// 🔎 گەڕان + فلتەری پیشە، شوێن و تیم
  Widget _searchBar(WorkPlacesData d, int count, {required bool wide}) {
    // کۆمپیوتەر: پانێڵەکە باریکە و ماوس ناتوانێت بە لادا بیجووڵێنێت، بۆیە دوگمەکان دەچنە ڕیزی تر
    Widget chips(List<Widget> c) => wide
        ? Theme(
            data: Theme.of(context).copyWith(visualDensity: VisualDensity.compact),
            child: Wrap(spacing: 6, runSpacing: 6, children: c),
          )
        : _filterRow(c);
    final places = _placeOf;
    int jobCount(String j) => d.people.where((w) => w.job == j).length;
    final noPlace = d.people.where((w) => !places.containsKey(w.id)).length;
    return Material(
      color: AppColors.surface,
      child: Container(
        decoration: BoxDecoration(
          border: Border(bottom: BorderSide(color: AppColors.line)),
        ),
        padding: const EdgeInsets.fromLTRB(12, 10, 12, 6),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            TextField(
              key: const Key('places-search'),
              controller: _search,
              onChanged: (v) => setState(() => _q = v),
              decoration: InputDecoration(
                hintText: 'گەڕان بە ناو، مۆبایل یان شوێن…',
                prefixIcon: const Icon(Icons.search_rounded),
                suffixIcon: _q.isEmpty
                    ? null
                    : IconButton(
                        tooltip: 'سڕینەوە',
                        icon: const Icon(Icons.close_rounded),
                        onPressed: () => setState(() {
                          _search.clear();
                          _q = '';
                        }),
                      ),
                isDense: true,
              ),
            ),
            const SizedBox(height: 8),
            chips([
              ChoiceChip(
                key: const Key('places-f-all'),
                label: const Text('هەموو'),
                selected: _job == null && _placed == null,
                onSelected: (_) => setState(() {
                  _job = null;
                  _placed = null;
                }),
              ),
              ChoiceChip(
                key: const Key('places-f-none'),
                avatar: Icon(Icons.wrong_location_rounded, size: 16, color: AppColors.fg(const Color(0xFFD97706))),
                label: Text('بێ شوێن $noPlace'),
                selected: _placed == false,
                onSelected: (_) => setState(() => _placed = _placed == false ? null : false),
              ),
              ChoiceChip(
                key: const Key('places-f-placed'),
                avatar: Icon(Icons.where_to_vote_rounded, size: 16, color: AppColors.present),
                label: Text('دانراوە ${d.people.length - noPlace}'),
                selected: _placed == true,
                onSelected: (_) => setState(() => _placed = _placed == true ? null : true),
              ),
              for (final j in const ['supervisor', 'worker', 'driver', 'staff'])
                if (jobCount(j) > 0)
                  ChoiceChip(
                    key: Key('places-f-$j'),
                    label: Text('${jobNames[j]!} ${jobCount(j)}'),
                    selected: _job == j,
                    onSelected: (_) => setState(() => _job = _job == j ? null : j),
                  ),
            ]),
            if (d.teams.length > 1) ...[
              const SizedBox(height: 6),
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
                    ChoiceChip(
                      avatar: t == null ? null : CircleAvatar(radius: 5, backgroundColor: _color(t.key)),
                      label: Text(t == null ? 'هەموو تیمەکان' : t.name),
                      selected: _team == t?.key,
                      onSelected: (_) => setState(() => _team = t?.key),
                    ),
                ]),
            ],
            if (_filtered)
              Row(
                children: [
                  Text(
                    '$count کەس',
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
        ),
      ),
    );
  }


  /// 📍 هەر چاودێرێک و شوێنی ناردنی خۆی
  Widget _supervisorsCard(List<AttWorker> list, Map<int, AttendancePoint> places, {required bool wide}) => Column(
        key: const Key('places-supervisors'),
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ProHeading('شوێنی ناردنی ئامادەبوون', icon: Icons.share_location_rounded, count: list.length, color: AppColors.fg(placeBlue)),
          const SizedBox(height: 4),
          Text('هەر چاودێرێک لەم شوێنەوە ئامادەبوونی خۆی و لیستی تیمەکەی دەنێرێت. دەست لە ناوەکە بدە بۆ دانان یان گۆڕین.',
              style: TextStyle(fontSize: AppText.sm, color: AppColors.muted, height: 1.5)),
          const SizedBox(height: 8),
          for (final (i, w) in list.indexed) ...[
            if (i > 0) const SizedBox(height: 8),
            _row(w, places[w.id], wide: wide),
          ],
        ],
      );

  Widget _filterRow(List<Widget> chips) => SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(children: [
          for (final c in chips) Padding(padding: const EdgeInsetsDirectional.only(end: 6), child: c),
        ]),
      );

  /// [compact]: کۆمپیوتەر، تەنها ناونیشان و سویچ (ڕوونکردنەوە لە تێبینیی سەر ماوسدایە)
  Widget _enforceCard({bool compact = false}) => ValueListenableBuilder<Features>(
        valueListenable: FeatureService.current,
        builder: (context, f, _) {
          final on = f.attendancePoint;
          final color = on ? AppColors.present : AppColors.fg(const Color(0xFFD97706));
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
                  if (compact)
                    Text(on ? 'چالاکە' : 'کوژاوەیە', style: TextStyle(fontSize: AppText.sm, color: AppColors.muted))
                  else
                  Text(
                    on
                        ? 'چالاکە: خاوەن شوێنەکان لە دەرەوەی شوێنەکەیان ناتوانن ئامادەبوون بنێرن.'
                        : 'کوژاوەیە: شوێنەکان پاشەکەوت دەبن بەڵام هیچ کەسێک سنووردار ناکرێت.',
                    style: TextStyle(fontSize: AppText.sm, color: AppColors.muted),
                  ),
                ]),
              ),
              Switch(key: const Key('places-enforce'), value: on, onChanged: _busy ? null : _setEnforce),
            ]),
          );
        },
      );

  Widget _statTile(bool value, int n, String label, IconData icon, Color color, {bool compact = false}) {
    final sel = _placed == value;
    return Material(
      color: sel ? color.withValues(alpha: .14) : AppColors.surface,
      borderRadius: BorderRadius.circular(AppRadius.lg),
      child: InkWell(
        borderRadius: BorderRadius.circular(AppRadius.lg),
        onTap: () => setState(() => _placed = sel ? null : value),
        child: Container(
          padding: EdgeInsets.symmetric(horizontal: compact ? 10 : 12, vertical: compact ? 7 : 10),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(AppRadius.lg),
            border: Border.all(color: sel ? color : AppColors.line, width: sel ? 1.6 : 1),
          ),
          child: compact
              ? Row(children: [
                  Icon(icon, color: color, size: 18),
                  const SizedBox(width: 6),
                  Text('$n', style: const TextStyle(fontWeight: FontWeight.w900)),
                  const SizedBox(width: 5),
                  Expanded(
                    child: Text(label,
                        maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: AppText.sm, color: AppColors.muted)),
                  ),
                ])
              : Row(children: [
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

  Widget _mapCard(WorkPlacesData d) => ClipRRect(
        borderRadius: BorderRadius.circular(AppRadius.xl),
        child: SizedBox(
          height: 220,
          child: Stack(children: [
            Positioned.fill(child: _overview(d)),
            PositionedDirectional(
              top: 8,
              end: 8,
              child: FilledButton.icon(
                key: const Key('places-full-map'),
                style: FilledButton.styleFrom(
                    backgroundColor: placeBlue, padding: const EdgeInsets.symmetric(horizontal: 14)),
                onPressed: () => Navigator.of(context).push(MaterialPageRoute(
                  builder: (ctx) => Scaffold(
                    appBar: AppBar(title: const Text('هەموو شوێنەکان')),
                    // داخستنی نەخشە پێش دەستکاری، بۆ ئەوەی دوای پاشەکەوت نوێ بێت
                    body: _overview(d, onTap: (w) {
                      Navigator.pop(ctx);
                      _edit([w]);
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

  /// نەخشەی هەموو شوێنەکان؛ دەستلێدان لە ناو = دەستکاری
  Widget _overview(WorkPlacesData d, {MapController? controller, void Function(AttWorker w)? onTap}) {
    final byId = {for (final w in d.people) w.id: w};
    final places = [for (final p in d.places) if (byId.containsKey(p.workerId)) p];
    final pts = [for (final p in places) ...p.outline];
    return mapWithNotice(FlutterMap(
      key: ValueKey(Object.hashAll([for (final p in places) '${p.workerId}-${p.updatedAt}'])),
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
        ...placeLayers([
          for (final p in places)
            PlaceDraw(p, _color(byId[p.workerId]!.team), strong: p.workerId == _focus),
        ]),
        MarkerLayer(markers: [
          for (final p in places)
            Marker(
              point: placeLabelPoint(p),
              width: 130,
              height: 28,
              child: GestureDetector(
                onTap: () => onTap != null ? onTap(byId[p.workerId]!) : _edit([byId[p.workerId]!]),
                child: PlaceTag(byId[p.workerId]!.name, _color(byId[p.workerId]!.team)),
              ),
            ),
        ]),
      ],
    ));
  }

  Widget _row(AttWorker w, AttendancePoint? p, {required bool wide}) {
    final color = _color(w.team);
    // هەڵبژێردراو، یان ئەوەی ئێستا لە لای چەپ دەستکاری دەکرێت
    final checked = _selected.contains(w.id) || (_editing?.any((e) => e.id == w.id) ?? false);
    return Material(
      color: checked ? placeBlue.withValues(alpha: .08) : AppColors.surface,
      borderRadius: BorderRadius.circular(AppRadius.lg),
      child: InkWell(
        key: ValueKey('place-row-${w.id}'),
        borderRadius: BorderRadius.circular(AppRadius.lg),
        onTap: _selecting ? () => _toggle(w.id) : () => _edit([w]),
        onLongPress: () => _toggle(w.id),
        child: Container(
          padding: const EdgeInsets.fromLTRB(10, 10, 10, 10),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(AppRadius.lg),
            border: Border.all(color: checked ? placeBlue : AppColors.line),
          ),
          child: Row(children: [
            if (_selecting)
              Checkbox(value: checked, onChanged: (_) => _toggle(w.id))
            else
              CircleAvatar(
                backgroundColor: color.withValues(alpha: .14),
                child: Text(w.name.isEmpty ? '?' : w.name.characters.first,
                    style: TextStyle(fontWeight: FontWeight.w900, color: AppColors.fg(color))),
              ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(w.name,
                    maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w900)),
                const SizedBox(height: 2),
                Text(
                  w.isSupervisor
                      ? [_supervisorLine(w), if (p != null && p.label.isNotEmpty) p.label].join(' • ')
                      : [
                    if (jobNames[w.job] != null) jobNames[w.job]!,
                    if (_teamName(w.team).isNotEmpty && !_teamName(w.team).startsWith(jobNames[w.job] ?? '—'))
                      _teamName(w.team),
                    if (p != null && p.label.isNotEmpty) p.label,
                  ].join(' • '),
                  maxLines: w.isSupervisor ? 2 : 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: AppText.sm, color: AppColors.muted),
                ),
                // لیستی تەسکی کۆمپیوتەر: نیشانەکە لە خوارەوە، تا ناوەکان تەواو دیار بن
                if (wide) ...[
                  const SizedBox(height: 6),
                  _pill(p, needed: w.isSupervisor),
                ],
              ]),
            ),
            if (!wide) ...[
              const SizedBox(width: 8),
              _pill(p, needed: w.isSupervisor),
            ],
          ]),
        ),
      ),
    );
  }

  /// [needed]: چاودێر، کە شوێنی ناردنی بۆ دیاری نەکراوە ← «دیاری بکە»
  Widget _pill(AttendancePoint? p, {bool needed = false}) {
    final color = p == null ? (needed ? AppColors.fg(AppColors.hiVisText) : AppColors.muted) : AppColors.fg(placeBlue);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
      decoration: BoxDecoration(
        color: p == null
            ? (needed ? AppColors.hiVisText.withValues(alpha: .1) : AppColors.paper)
            : placeBlue.withValues(alpha: .1),
        borderRadius: BorderRadius.circular(AppRadius.xl),
      ),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        Icon(
            p == null
                ? (needed ? Icons.add_location_alt_outlined : Icons.location_off_outlined)
                : p.isLine
                    ? Icons.timeline_rounded
                    : Icons.radio_button_checked_rounded,
            size: 14,
            color: color),
        const SizedBox(width: 4),
        Text(
          p == null
              ? (needed ? 'دیاری بکە' : 'نییە')
              : AttendancePointService.formatMeters(p.isLine ? p.lineLength : p.radius.toDouble()),
          style: TextStyle(fontSize: AppText.sm, fontWeight: FontWeight.w800, color: color),
        ),
      ]),
    );
  }
}
