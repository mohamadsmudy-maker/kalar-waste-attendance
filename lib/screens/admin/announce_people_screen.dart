// lib/screens/admin/announce_people_screen.dart
//
// 👥 هەڵبژاردنی کەسەکان بۆ ئاگاداری: بە گەڕان، یان لیستی خۆکاری ئەوانەی زۆر غیابن
// یان لە کاتی کاردا زۆر لە یەک شوێن دەوەستن (٣٠ ڕۆژی ڕابردوو).
import 'package:flutter/material.dart';

import '../../services/announcement_service.dart';
import '../../services/attendance_service.dart';
import '../../theme.dart';
import '../../widgets/pro_frame.dart';
import '../../widgets/app_window.dart';
import '../../widgets/pro_ui.dart';
import '../attendance_widgets.dart';
import 'quick_search.dart' show quickMatches;

enum AnnouncePick { all, absent, still }

class AnnouncePeopleScreen extends StatefulWidget {
  const AnnouncePeopleScreen({super.key, required this.teams, this.initial = AnnouncePick.all, this.selected = const {}});

  final List<AttTeam> teams;
  final AnnouncePick initial;
  final Set<int> selected;

  @override
  State<AnnouncePeopleScreen> createState() => _AnnouncePeopleScreenState();
}

class _AnnouncePeopleScreenState extends State<AnnouncePeopleScreen> {
  static const _steps = {AnnouncePick.absent: [2, 3, 5, 7, 10], AnnouncePick.still: [1, 2, 3, 5, 10]};

  List<AnnounceStaff>? _all;
  String? _error;
  String _q = '';
  late AnnouncePick _pick = widget.initial;
  final _least = {AnnouncePick.absent: 3, AnnouncePick.still: 2};
  late final Set<int> _on = {...widget.selected};

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final r = await AnnouncementService.staff();
      if (!mounted) return;
      setState(() {
        _all = r;
        _error = null;
        if (_pick != AnnouncePick.all) _selectList();
      });
    } catch (e) {
      debugPrint('⚠️ announce staff: $e');
      if (mounted) setState(() => _error = friendlyError(e, 'بار نەبوو'));
    }
  }

  int _count(AnnounceStaff s) => _pick == AnnouncePick.still ? s.still : s.absent;

  List<AnnounceStaff> get _shown {
    final q = _q.trim();
    final list = [
      for (final s in _all ?? const <AnnounceStaff>[])
        if ((_pick == AnnouncePick.all || _count(s) >= _least[_pick]!) && (q.isEmpty || quickMatches(q, s.name))) s,
    ];
    if (_pick != AnnouncePick.all) {
      list.sort((a, b) {
        final c = _count(b).compareTo(_count(a));
        return c != 0 ? c : b.stillMinutes.compareTo(a.stillMinutes);
      });
    }
    return list;
  }

  /// لیستی خۆکار: هەموویان هەڵبژێردراون، دواتر دەتوانرێت لاببرێن
  void _selectList() {
    _on
      ..clear()
      ..addAll([for (final s in _shown) if (s.account) s.id]);
  }

  void _setPick(AnnouncePick p) => setState(() {
        _pick = p;
        if (p != AnnouncePick.all) _selectList();
      });

  String _team(String k) => widget.teams.where((t) => t.key == k).firstOrNull?.name ?? '';

  @override
  Widget build(BuildContext context) {
    final shown = _shown;
    final usable = [for (final s in shown) if (s.account) s.id];
    final allOn = usable.isNotEmpty && usable.every(_on.contains);
    return Scaffold(
      appBar: ProBar(title: const ProBarTitle('ئاگاداری بۆ کێ؟')),
      bottomNavigationBar: _all == null
          ? null
          : Material(
              color: AppColors.surface,
              elevation: 10,
              child: SafeArea(
                top: false,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
                  child: Align(
                    heightFactor: 1,
                    child: SizedBox(
                      width: 560,
                      child: appWindowButton(
                        key: const Key('pick-done'),
                        label: _on.isEmpty ? 'هیچ کەسێک هەڵنەبژێردراوە' : 'تەواو • ${_on.length} کەس',
                        icon: Icons.check_rounded,
                        onPressed: _on.isEmpty
                            ? null
                            : () => Navigator.pop(context, ([for (final s in _all!) if (_on.contains(s.id)) s], _pick)),
                      ),
                    ),
                  ),
                ),
              ),
            ),
      body: _error != null
          ? attErrorView(_error!, _load)
          : _all == null
              ? const Center(child: CircularProgressIndicator())
              : Align(
                  alignment: Alignment.topCenter,
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: ProWidth.form),
                    child: CustomScrollView(slivers: [
                      SliverPadding(
                        padding: const EdgeInsets.fromLTRB(16, 14, 16, 8),
                        sliver: SliverList.list(children: [
                          SegmentedButton<AnnouncePick>(
                            key: const Key('pick-mode'),
                            showSelectedIcon: false,
                            segments: const [
                              ButtonSegment(value: AnnouncePick.all, label: Text('هەموو')),
                              ButtonSegment(value: AnnouncePick.absent, label: Text('زۆر غیاب')),
                              ButtonSegment(value: AnnouncePick.still, label: Text('زۆر وەستان')),
                            ],
                            selected: {_pick},
                            onSelectionChanged: (s) => _setPick(s.first),
                          ),
                          if (_pick != AnnouncePick.all) ...[
                            const SizedBox(height: 12),
                            Text(
                              _pick == AnnouncePick.absent
                                  ? 'لە 30 ڕۆژی ڕابردوودا لانی کەم چەند ڕۆژ ئامادە نەبووە؟ (مۆڵەت و هەینی ناژمێردرێن)'
                                  : 'لە 30 ڕۆژی ڕابردوودا لانی کەم چەند جار لە کاتی کاردا ماوەیەکی زۆر لە یەک شوێن وەستاوە؟',
                              style: TextStyle(fontSize: AppText.sm, color: AppColors.muted, height: 1.5),
                            ),
                            const SizedBox(height: 8),
                            Wrap(spacing: 8, runSpacing: 8, children: [
                              for (final n in _steps[_pick]!)
                                ChoiceChip(
                                  key: ValueKey('pick-least-$n'),
                                  label: Text(_pick == AnnouncePick.absent ? '$n+ ڕۆژ' : '$n+ جار'),
                                  selected: _least[_pick] == n,
                                  showCheckmark: false,
                                  selectedColor: AppColors.fill(AppColors.brand),
                                  labelStyle: TextStyle(
                                      fontWeight: FontWeight.w800, color: _least[_pick] == n ? Colors.white : AppColors.ink),
                                  onSelected: (_) => setState(() {
                                    _least[_pick] = n;
                                    _selectList();
                                  }),
                                ),
                            ]),
                          ],
                          const SizedBox(height: 12),
                          TextField(
                            key: const Key('pick-search'),
                            onChanged: (v) => setState(() => _q = v),
                            decoration: const InputDecoration(
                                hintText: 'گەڕان بە ناو…', prefixIcon: Icon(Icons.search_rounded), isDense: true),
                          ),
                          const SizedBox(height: 6),
                          Row(children: [
                            Expanded(
                                child: Text('${shown.length} کەس',
                                    style: TextStyle(color: AppColors.muted, fontWeight: FontWeight.w700))),
                            TextButton(
                              key: const Key('pick-all'),
                              onPressed: usable.isEmpty
                                  ? null
                                  : () => setState(() => allOn ? _on.removeAll(usable) : _on.addAll(usable)),
                              child: Text(allOn ? 'لابردنی هەموو' : 'هەڵبژاردنی هەموو', style: const TextStyle(fontWeight: FontWeight.w800)),
                            ),
                          ]),
                        ]),
                      ),
                      if (shown.isEmpty)
                        SliverToBoxAdapter(
                          child: attEmptyView(
                              Icons.sentiment_satisfied_alt_rounded, _pick == AnnouncePick.all ? 'هیچ کەسێک نەدۆزرایەوە' : 'هیچ کەسێک بەو ژمارەیە نییە'),
                        )
                      else
                        SliverPadding(
                          padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
                          sliver: SliverList.separated(
                            itemCount: shown.length,
                            separatorBuilder: (_, _) => const SizedBox(height: 8),
                            itemBuilder: (_, i) => _row(shown[i]),
                          ),
                        ),
                    ]),
                  ),
                ),
    );
  }

  Widget _row(AnnounceStaff s) {
    final on = _on.contains(s.id);
    void toggle() => setState(() => on ? _on.remove(s.id) : _on.add(s.id));
    return Opacity(
      opacity: s.account ? 1 : .6,
      child: ProCard(
        key: ValueKey('pick-${s.id}'),
        radius: AppRadius.lg,
        padding: const EdgeInsetsDirectional.fromSTEB(4, 6, 12, 6),
        onTap: s.account ? toggle : null,
        child: Row(children: [
          Checkbox(value: on, onChanged: s.account ? (_) => toggle() : null),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(s.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w900)),
              Text(
                s.account
                    ? [if (jobNames[s.job] != null) jobNames[s.job]!, if (s.job != 'supervisor' && _team(s.team).isNotEmpty) _team(s.team)].join(' • ')
                    : 'ئەکاونتی ئەپی نییە؛ ئاگادارییەکەی پێ ناگات',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: AppText.sm, color: AppColors.muted),
              ),
            ]),
          ),
          const SizedBox(width: 8),
          Wrap(spacing: 6, children: [
            if (s.absent > 0 && _pick != AnnouncePick.still) ProTag('${s.absent} غیاب', color: AppColors.absent),
            if (s.still > 0 && _pick != AnnouncePick.absent) ProTag('${s.still} جار • ${s.stillMinutes} خولەک', color: AppColors.hiVisText),
          ]),
        ]),
      ),
    );
  }
}
