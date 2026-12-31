// lib/screens/worker/team_starts.dart
//
// 🚚 شۆفێر: هاوکارێک کە ئەپەکەی ئەمڕۆ کار ناکات بە مۆبایلی ئەم دەست بە کار دەکات.
// (ئەوەی مۆبایلی نییە لێرە نییە: چاودێرەکەی لە لیستی ئامادەبوون نیشانەی دەکات)
// تەنها ئەوانەی هەمان تیم و شەفت کە هێشتا دەستیان پێ نەکردووە و کاتیان ماوە (سێرڤەر: start_people).
// کە کەس نەما، کارتەکە دیار نامێنێت.
import 'dart:async';

import 'package:flutter/material.dart';

import '../../services/server_clock.dart';
import '../../services/start_for.dart';
import '../../theme.dart';
import '../../widgets/pro_ui.dart';
import '../../widgets/refresh_bus.dart';
import '../attendance_widgets.dart';
import '../start_flow.dart';

class TeamStartsCard extends StatefulWidget {
  const TeamStartsCard({super.key, this.margin = const EdgeInsets.only(bottom: 14)});

  final EdgeInsetsGeometry margin;

  @override
  State<TeamStartsCard> createState() => _TeamStartsCardState();
}

class _TeamStartsCardState extends State<TeamStartsCard> with RefreshOn {
  List<StartPerson> _all = const [];
  Timer? _tick;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
    // کاتەکان دەگۆڕێن و هاوکارەکان خۆیان دەست پێ دەکەن
    _tick = Timer.periodic(const Duration(minutes: 2), (_) => _load());
  }

  @override
  void dispose() {
    _tick?.cancel();
    super.dispose();
  }

  @override
  void onRefreshAll() => _load();

  Future<void> _load() async {
    try {
      final r = await StartFor.people();
      if (mounted) setState(() => _all = r);
    } catch (e) {
      debugPrint('⚠️ start people: $e');
    }
  }

  Future<void> _open(List<StartPerson> people) async {
    final p = await showAttSheet<StartPerson>(context, (_) => _PeopleSheet(people));
    if (p == null || !mounted) return;
    final r = await startForPerson(context, p);
    if (r == null || !mounted) return;
    // یەکسەر لە لیستەکە دەردەچێت، تەنانەت پێش ئەوەی سێرڤەر وەڵام بداتەوە
    if (const {'ok', 'queued', 'started', 'late', 'leave'}.contains(r.code)) {
      setState(() => _all = [for (final x in _all) if (x.workerId != p.workerId || x.shift != p.shift) x]);
    }
    unawaited(_load());
  }

  @override
  Widget build(BuildContext context) {
    final now = ServerClock.now();
    final people = [for (final p in _all) if (!p.closed(now)) p];
    if (people.isEmpty) return const SizedBox.shrink();
    final noPhone = people.where((p) => p.phoneState != 'ready').length;
    final until = [for (final p in people) ?p.until]..sort();
    return Padding(
      padding: widget.margin,
      child: ProCard(
        key: const Key('team-starts'),
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
        child: ProLinkTile(
          icon: Icons.group_add_rounded,
          title: 'ئەپی هاوکارەکەت کار ناکات؟',
          subtitle: [
            'بە مۆبایلی خۆت دەستپێکردنی کاری بۆ تۆمار بکە',
            if (noPhone > 0) '$noPhone کەس ئەپیان ئامادە نییە',
            if (until.isNotEmpty) 'تا ${attClock(until.last)}',
          ].join(' • '),
          onTap: () => _open(people),
        ),
      ),
    );
  }
}

class _PeopleSheet extends StatefulWidget {
  const _PeopleSheet(this.people);

  final List<StartPerson> people;

  @override
  State<_PeopleSheet> createState() => _PeopleSheetState();
}

class _PeopleSheetState extends State<_PeopleSheet> {
  String _q = '';

  @override
  Widget build(BuildContext context) {
    final q = _q.trim();
    final shown = [for (final p in widget.people) if (q.isEmpty || p.name.contains(q)) p];
    return attSheetBox(
      context,
      header: AttSheetHeader(
        title: 'کێ دەست بە کار دەکات؟',
        subtitle: 'ناوەکە هەڵبژێرە، پاشان وێنەی ڕووخساری بگرە',
        accent: attGreen,
        icon: Icons.group_add_rounded,
      ),
      child: Column(children: [
        if (widget.people.length > 6)
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 0, 18, 10),
            child: TextField(
              key: const Key('start-search'),
              decoration: const InputDecoration(hintText: 'گەڕان بە ناو', prefixIcon: Icon(Icons.search_rounded)),
              onChanged: (v) => setState(() => _q = v),
            ),
          ),
        Expanded(
          child: shown.isEmpty
              ? Center(child: Text('ئەم ناوە لە لیستەکەدا نییە', style: TextStyle(color: AppColors.muted)))
              : ListView.builder(
                  padding: const EdgeInsets.fromLTRB(18, 0, 18, 18),
                  itemCount: shown.length,
                  itemBuilder: (_, i) {
                    final p = shown[i], ready = p.phoneState == 'ready';
                    final (why, icon) = ready ? ('مۆبایلی هەیە', Icons.phone_android_rounded) : noAppLabel(p.phoneState);
                    return attSheetRow(
                      key: ValueKey('start-${p.workerId}'),
                      icon: icon,
                      color: ready ? attBlue : attGreen,
                      title: p.name,
                      sub: [
                        why,
                        if (p.job == 'driver') 'شۆفێر',
                        if (p.until != null) 'تا ${attClock(p.until!)}',
                      ].join(' • '),
                      onTap: () => Navigator.pop(context, p),
                    );
                  },
                ),
        ),
      ]),
    );
  }
}
