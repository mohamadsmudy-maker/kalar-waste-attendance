// lib/screens/admin/quick_search.dart
//
// 🔎 گەڕانی خێرا لە پانێڵی سەرپەرشتیار: کارمەند (ناو/مۆبایل)، ئۆتۆمبێل (ناو/تابلۆ/شۆفێر) و بەشەکان.
// لە مۆبایل پەڕەیەکی تەواوە؛ لە کۆمپیوتەر پەنجەرەیەکە (Ctrl+K).

import 'package:flutter/material.dart';

import '../../services/attendance_service.dart';
import '../../services/ops_service.dart';
import '../../services/staff_list_excel.dart' show staffPlace;
import '../../theme.dart';
import '../attendance_widgets.dart';
import '../worker_profile_screen.dart';
import 'vehicle_profile_screen.dart';

/// بەشێکی پانێڵ کە لە گەڕانەوە دەکرێتەوە
typedef QuickSection = ({IconData icon, String label, VoidCallback open});

/// ئەنجامێکی هەڵبژێردراو: دوای داخستنی گەڕان لەسەر شاشەی پانێڵ جێبەجێ دەبێت
typedef _Pick = void Function(BuildContext context);

/// بۆ بەراوردکردن: جیاوازی پیتە نزیکەکان (ێ/ی، ڕ/ر، ڵ/ل، ۆ/و، ک/ك، ئا/آ/أ...) و ژمارە کوردییەکان لادەبات
String quickSearchKey(String s) {
  const same = {
    'ي': 'ی', 'ى': 'ی', 'ێ': 'ی', 'ك': 'ک', 'ڕ': 'ر', 'ڵ': 'ل', 'ۆ': 'و', 'ؤ': 'و',
    'ة': 'ه', 'ە': 'ه', 'ھ': 'ه', 'ـ': '', '\u200c': '',
    'أ': 'ا', 'إ': 'ا', 'آ': 'ا', 'ئ': 'ا',
  };
  const digits = '٠١٢٣٤٥٦٧٨٩۰۱۲۳۴۵۶۷۸۹';
  final b = StringBuffer();
  for (final r in s.toLowerCase().runes) {
    final ch = String.fromCharCode(r);
    final d = digits.indexOf(ch);
    b.write(d >= 0 ? '${d % 10}' : (same[ch] ?? ch));
  }
  return b.toString().replaceAll(RegExp('ا+'), 'ا').replaceAll(RegExp(r'\s+'), ' ').trim();
}

/// هەموو وشەکانی گەڕان دەبێت لە دەقەکەدا بن (بە هەر ڕیزێک)
bool quickMatches(String query, String haystack) {
  final h = quickSearchKey(haystack);
  return quickSearchKey(query).split(' ').every(h.contains);
}

class QuickSearch {
  QuickSearch._();

  /// بۆ تاقیکردنەوە
  static Future<List<AttWorker>> Function()? workersLoader;
  static Future<List<VehicleInfo>> Function()? vehiclesLoader;

  /// لە مۆبایل پەڕە، لە کۆمپیوتەر پەنجەرەی ناوەڕاست
  static Future<void> show(
    BuildContext context, {
    required List<QuickSection> sections,
    List<AttTeam> teams = const [],
    List<AttShift> shifts = const [],
  }) async {
    final wide = MediaQuery.sizeOf(context).width >= 720;
    Widget view(BuildContext _) => _QuickSearchView(sections: sections, teams: teams, shifts: shifts, dialog: wide);
    final pick = wide
        ? await showDialog<_Pick>(
            context: context,
            builder: (c) => Dialog(
              clipBehavior: Clip.antiAlias,
              child: SizedBox(width: 620, height: MediaQuery.sizeOf(c).height * .72, child: view(c)),
            ),
          )
        : await Navigator.of(context).push<_Pick>(MaterialPageRoute(fullscreenDialog: true, builder: view));
    if (pick != null && context.mounted) pick(context);
  }
}

class _QuickSearchView extends StatefulWidget {
  const _QuickSearchView({required this.sections, required this.teams, required this.shifts, required this.dialog});

  final List<QuickSection> sections;
  final List<AttTeam> teams;
  final List<AttShift> shifts;
  final bool dialog;

  @override
  State<_QuickSearchView> createState() => _QuickSearchViewState();
}

class _QuickSearchViewState extends State<_QuickSearchView> {
  final _q = TextEditingController();
  List<AttWorker>? _workers;
  List<VehicleInfo>? _vehicles;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _q.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() => _failed = false);
    try {
      final r = await Future.wait<Object>([
        (QuickSearch.workersLoader ?? () => AttendanceService.workers())(),
        (QuickSearch.vehiclesLoader ?? VehicleService.overview)().catchError((Object _) => <VehicleInfo>[]),
      ]);
      if (!mounted) return;
      setState(() {
        _workers = r[0] as List<AttWorker>;
        _vehicles = r[1] as List<VehicleInfo>;
      });
    } catch (e) {
      debugPrint('⚠️ quick search: $e');
      if (mounted) setState(() => _failed = true);
    }
  }

  String _teamName(String key) => widget.teams.where((t) => t.key == key).firstOrNull?.name ?? '';

  List<_Hit> _hits() {
    final q = _q.text.trim();
    final sections = [
      for (final s in widget.sections)
        if (q.isEmpty || quickMatches(q, s.label))
          _Hit('بەشەکان', Icon(s.icon, color: AppColors.brand), s.label, '', (_) => s.open()),
    ];
    if (q.isEmpty) return sections;
    final people = [
      for (final w in _workers ?? const <AttWorker>[])
        if (quickMatches(q, '${w.name} ${w.phone} ${w.phone.replaceAll(RegExp(r'\s'), '')} ${w.jobName}'))
          _Hit(
            'کارمەندان',
            DocImage(path: w.photo, radius: 20, title: w.name),
            w.name,
            [w.jobName, staffPlace(w, _teamName), w.phone].where((x) => x.isNotEmpty).join(' • '),
            (c) => Navigator.of(c).push(MaterialPageRoute(
                builder: (_) => WorkerProfileScreen(
                    workerId: w.id, mode: ProfileMode.admin, teams: widget.teams, shifts: widget.shifts))),
          ),
    ];
    final cars = [
      for (final v in _vehicles ?? const <VehicleInfo>[])
        if (quickMatches(q, '${v.name} ${v.plate ?? ''} ${v.driverName ?? ''} ${v.driverPhone ?? ''}'))
          _Hit(
            'ئۆتۆمبێلەکان',
            Icon(Icons.local_shipping_rounded, color: v.active ? AppColors.brand : AppColors.muted),
            v.name,
            [v.plate ?? '', v.driverName ?? '', if (!v.active) 'ناچالاک'].where((x) => x.isNotEmpty).join(' • '),
            (c) => Navigator.of(c).push(MaterialPageRoute(builder: (_) => VehicleProfileScreen(info: v, shifts: widget.shifts))),
          ),
    ];
    // زۆرترین ٣٠ لە هەر جۆرێک: لیستی درێژ بۆ گەڕان بەسوود نییە
    return [...people.take(30), ...cars.take(30), ...sections];
  }

  void _choose(_Hit h) => Navigator.of(context).pop<_Pick>(h.open);

  @override
  Widget build(BuildContext context) {
    final hits = _hits();
    final loading = _workers == null && !_failed;
    final body = <Widget>[];
    String? group;
    for (final h in hits) {
      if (h.group != group) {
        group = h.group;
        body.add(Padding(
          padding: const EdgeInsets.fromLTRB(20, 14, 20, 4),
          child: Text(h.group, style: TextStyle(color: AppColors.muted, fontWeight: FontWeight.w800, fontSize: AppText.sm)),
        ));
      }
      body.add(ListTile(
        key: Key('qs-${h.group}-${h.title}'),
        contentPadding: const EdgeInsets.symmetric(horizontal: 20),
        leading: SizedBox(width: 40, child: Center(child: h.leading)),
        title: Text(h.title, style: const TextStyle(fontWeight: FontWeight.w800)),
        subtitle: h.sub.isEmpty ? null : Text(h.sub, maxLines: 2, overflow: TextOverflow.ellipsis),
        onTap: () => _choose(h),
      ));
    }
    final field = TextField(
      key: const Key('qs-field'),
      controller: _q,
      autofocus: true,
      textInputAction: TextInputAction.search,
      onChanged: (_) => setState(() {}),
      onSubmitted: (_) {
        final first = _hits().firstOrNull;
        if (_q.text.trim().isNotEmpty && first != null) _choose(first);
      },
      decoration: InputDecoration(
        hintText: 'ناو، مۆبایل، تابلۆ، بەش…',
        prefixIcon: const Icon(Icons.search_rounded),
        suffixIcon: _q.text.isEmpty
            ? null
            : IconButton(
                tooltip: 'سڕینەوە',
                icon: const Icon(Icons.close_rounded),
                onPressed: () => setState(_q.clear),
              ),
      ),
    );
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        backgroundColor: AppColors.surface,
        body: SafeArea(
          child: Column(children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(8, 10, 8, 4),
              child: Row(children: [
                IconButton(
                  tooltip: 'داخستن',
                  icon: Icon(widget.dialog ? Icons.close_rounded : Icons.arrow_back_rounded),
                  onPressed: () => Navigator.of(context).pop(),
                ),
                const SizedBox(width: 4),
                Expanded(child: field),
              ]),
            ),
            if (loading) const LinearProgressIndicator(minHeight: 2),
            Expanded(
              child: _failed && _q.text.isNotEmpty
                  ? attErrorView('نەتوانرا بار بکرێت', _load)
                  : ListView(children: [
                      if (_q.text.trim().isNotEmpty && hits.isEmpty && !loading)
                        Padding(
                          padding: const EdgeInsets.all(32),
                          child: Center(child: Text('هیچ نەدۆزرایەوە', style: TextStyle(color: AppColors.muted))),
                        ),
                      ...body,
                      const SizedBox(height: 12),
                    ]),
            ),
          ]),
        ),
      ),
    );
  }
}

class _Hit {
  const _Hit(this.group, this.leading, this.title, this.sub, this.open);
  final String group;
  final Widget leading;
  final String title;
  final String sub;
  final _Pick open;
}
