// lib/screens/face_review_screen.dart
//
// 🧑‍⚖️ وێنەی سەرەکی:
//   • FaceReviewScreen: ئەدمین/چاودێر وێنە سەرەکییە نوێکان لە تەنیشت وێنەی
//     پرۆفایل (کە ئەدمین خۆی گرتوویەتی) دەبینێت و پەسەند/ڕەتی دەکاتەوە.
//   • showFaceCompare: هەر سێلفییەک لە تەنیشت وێنەی سەرەکی، لەگەڵ دوگمەی
//     «ئەمە ئەو نییە».
import '../theme.dart';
import 'package:flutter/material.dart';

import '../services/attendance_service.dart';
import '../services/face_match.dart';
import '../services/features.dart';
import 'attendance_widgets.dart';
import 'worker_profile_screen.dart' show showImageViewer;
import '../widgets/att_alert.dart';

/// وێنەیەکی چوارگۆشە لە Storage
class _StoredImage extends StatelessWidget {
  const _StoredImage({required this.url, required this.label, this.title = ''});

  final Future<String?>? url;
  final String label;
  final String title;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          label,
          textAlign: TextAlign.center,
          style: const TextStyle(fontWeight: FontWeight.w800, fontSize: AppText.sm),
        ),
        const SizedBox(height: 4),
        AspectRatio(
          aspectRatio: 3 / 4,
          child: ClipRRect(
            borderRadius: BorderRadius.circular(AppRadius.md),
            child: ColoredBox(
              color: Colors.grey.withValues(alpha: 0.15),
              child: url == null
                  ? Center(
                      child: Text('نییە', style: TextStyle(color: AppColors.muted)),
                    )
                  : FutureBuilder<String?>(
                      future: url,
                      builder: (context, snap) {
                        final u = snap.data;
                        if (u == null) {
                          return Center(
                            child: snap.connectionState == ConnectionState.waiting
                                ? const CircularProgressIndicator()
                                : Text('هێشتا نەگەیشتووە', style: TextStyle(color: AppColors.muted)),
                          );
                        }
                        return GestureDetector(
                          onTap: () => showImageViewer(context, u, title),
                          child: Image.network(u, fit: BoxFit.cover),
                        );
                      },
                    ),
            ),
          ),
        ),
      ],
    );
  }
}

/// سێلفییەک لە تەنیشت وێنەی سەرەکی + «ئەمە ئەو نییە»
Future<void> showFaceCompare(
  BuildContext context, {
  required int workerId,
  required String name,
  required String? selfie,
  required String? faceRef,
  bool? liveness,
  double? faceScore,
  String when = '',
}) {
  return showDialog<void>(
    context: context,
    builder: (ctx) => Directionality(
      textDirection: TextDirection.rtl,
      child: AttAlert(
        title: Text(name),
        content: SizedBox(
          width: 340,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: _StoredImage(
                        url: selfie == null ? null : AttendanceService.photoUrl(selfie),
                        label: when.isEmpty ? 'سێلفی' : 'سێلفی $when',
                        title: name,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: _StoredImage(
                        url: faceRef == null ? null : AttendanceService.docUrl(faceRef),
                        label: 'وێنەی سەرەکی',
                        title: name,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                if (liveness == false)
                  const Text(
                    '⚠️ پشکنینی زیندوویی نەکرا (کامێرای ئاسایی بەکارهات)',
                    style: TextStyle(color: attOrange, fontWeight: FontWeight.w700),
                  ),
                if (liveness == true)
                  const Text(
                    '✅ زیندوویی پشکنرا (چاوتروکاندن و سووڕاندنی سەر)',
                    style: TextStyle(color: attGreen, fontWeight: FontWeight.w700),
                  ),
                if (faceScore != null) ...[
                  const SizedBox(height: 6),
                  FaceScoreBadge(score: faceScore, large: true),
                ],
              ],
            ),
          ),
        ),
        actions: [
          TextButton.icon(
            style: TextButton.styleFrom(foregroundColor: attRed),
            onPressed: () async {
              final note = await promptText(
                ctx,
                title: 'ئەمە $name نییە؟',
                hint: 'تێبینی (ئارەزوومەندانە)',
                action: 'نیشانەکردن',
              );
              if (note == null) return;
              try {
                final r = await AttendanceService.flagFace(workerId, selfie, note: note);
                if (ctx.mounted) {
                  Navigator.pop(ctx);
                  attSnack(context, r == 'ok' ? 'ئاگادارییەک تۆمار کرا' : AttendanceService.message(r), ok: r == 'ok');
                }
              } catch (e) {
                if (ctx.mounted) attSnack(context, friendlyError(e), ok: false);
              }
            },
            icon: const Icon(Icons.person_off_rounded),
            label: const Text('ئەمە ئەو نییە'),
          ),
          FilledButton(onPressed: () => Navigator.pop(ctx), child: const Text('هەمان کەسە')),
        ],
      ),
    ),
  );
}

/// 👥 پشکنینی هاوکات: هەردوو کەسەکە لە تەنیشت یەک — سێلفی و وێنەی سەرەکیی هەر یەکێکیان.
/// ئەگەر هەمان ڕووخسار لە هەردوو سێلفییەکەدا بێت، یەک کەس هەردوو مۆبایلەکەی هەڵگرتووە.
Future<void> showPairCompare(BuildContext context, List<PairCheck> pair) {
  String statusText(PairCheck p) => switch (p.status) {
    'answered' => '✅ لە کاتی خۆیدا وەڵامی دایەوە',
    'late' => '⏰ درەنگ وەڵامی دایەوە',
    'missed' => '❌ وەڵامی نەدایەوە',
    'no_response' => '❌ مۆبایلەکە پشکنینەکەی وەرنەگرت',
    _ => '⏳ چاوەڕوان',
  };
  return showDialog<void>(
    context: context,
    builder: (ctx) => Directionality(
      textDirection: TextDirection.rtl,
      child: AttAlert(
        icon: const Icon(Icons.groups_rounded),
        title: Text('${pair.first.minutes} خولەک پێکەوە بوون'),
        content: SizedBox(
          width: 420,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Text(
                  'ئەگەر هەمان ڕووخسار لە هەردوو سێلفییەکەدا بێت، یەک کەس هەردوو مۆبایلەکەی هەڵگرتووە.',
                  style: TextStyle(fontSize: AppText.sm),
                ),
                for (final p in pair) ...[
                  const Divider(),
                  Text(p.name, style: const TextStyle(fontWeight: FontWeight.w900, fontSize: AppText.lg)),
                  Text(statusText(p), style: const TextStyle(fontSize: AppText.sm)),
                  const SizedBox(height: 6),
                  Row(
                    children: [
                      Expanded(
                        child: _StoredImage(
                          url: p.photo == null ? null : AttendanceService.photoUrl(p.photo!),
                          label: p.answeredAt == null ? 'سێلفی' : 'سێلفی ${attTime(p.answeredAt!)}',
                          title: p.name,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: _StoredImage(
                          url: p.faceRef == null ? null : AttendanceService.docUrl(p.faceRef!),
                          label: 'وێنەی سەرەکی',
                          title: p.name,
                        ),
                      ),
                    ],
                  ),
                  if (p.photo != null)
                    Align(
                      alignment: AlignmentDirectional.centerStart,
                      child: TextButton.icon(
                        style: TextButton.styleFrom(foregroundColor: attRed),
                        onPressed: () async {
                          try {
                            final r = await AttendanceService.flagFace(
                              p.workerId,
                              p.photo,
                              note: 'پشکنینی هاوکات — ${pair.map((x) => x.name).join(' و ')}',
                            );
                            if (ctx.mounted) {
                              attSnack(
                                context,
                                r == 'ok' ? 'ئاگادارییەک تۆمار کرا' : AttendanceService.message(r),
                                ok: r == 'ok',
                              );
                            }
                          } catch (e) {
                            if (ctx.mounted) attSnack(context, friendlyError(e), ok: false);
                          }
                        },
                        icon: const Icon(Icons.person_off_rounded),
                        label: Text('ئەمە ${p.name} نییە'),
                      ),
                    ),
                ],
              ],
            ),
          ),
        ),
        actions: [FilledButton(onPressed: () => Navigator.pop(ctx), child: const Text('داخستن'))],
      ),
    ),
  );
}

class FaceReviewScreen extends StatefulWidget {
  const FaceReviewScreen({super.key, this.teams = const [], this.isAdmin = false, this.loader, this.embedded = false});

  /// لە ناو بەشی «داواکاری» ی پانێڵ: بێ شریتی سەرەوە
  final bool embedded;

  /// بۆ تاقیکردنەوە
  final Future<List<PendingFace>> Function()? loader;

  final List<AttTeam> teams;

  /// ئەدمین دەتوانێت داوای وێنەی نوێ بکات (تەنانەت بۆ پەسەندکراویش)
  final bool isAdmin;

  @override
  State<FaceReviewScreen> createState() => _FaceReviewScreenState();
}

/// فلتەری سەرەوە: null = هەموو
enum _FaceFilter { all, pending, approved, other }

class _FaceReviewScreenState extends State<FaceReviewScreen> {
  List<PendingFace>? _items;
  bool _error = false;
  _FaceFilter? _filter; // null تا یەکەمجار بار دەبێت
  String _q = '';
  String? _group; // null = هەموو گرووپەکان

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _error = false);
    try {
      final items = await (widget.loader ?? AttendanceService.allFaces)();
      if (!mounted) return;
      setState(() {
        _items = items;
        // یەکەمجار: ئەگەر چاوەڕێ هەبێت ئەوە نیشان بدە، دەنا هەمووی
        _filter ??= items.any((f) => f.status == 'pending') ? _FaceFilter.pending : _FaceFilter.all;
      });
    } catch (e) {
      debugPrint('⚠️ faces: $e');
      if (mounted) setState(() => _error = true);
    }
  }

  String _team(String key) => widget.teams.where((t) => t.key == key).map((t) => t.name).firstOrNull ?? key;

  /// 👥 گرووپی هەر کەسێک: چاودێران، کرێکارانی هەر تیمێک، شۆفێران، ئیدارە
  String _groupKey(PendingFace f) => switch (f.job) {
    'supervisor' => 'supervisor',
    'driver' => 'driver',
    'staff' => 'staff',
    _ => 'team:${f.team}',
  };

  String _groupTitle(String key) => switch (key) {
    'supervisor' => 'چاودێرەکان',
    'driver' => 'شۆفێران',
    'staff' => 'ئیدارە',
    'team:market' => 'کرێکارانی بازاڕ',
    'team:street' => 'کرێکارانی جادە',
    'team:compactor' => 'کرێکارانی کابیسە',
    _ => 'کرێکارانی ${_team(key.substring(5))}',
  };

  IconData _groupIcon(String key) => switch (key) {
    'supervisor' => Icons.shield_rounded,
    'driver' => Icons.local_shipping_rounded,
    'staff' => Icons.badge_rounded,
    'team:market' => Icons.storefront_rounded,
    'team:compactor' => Icons.delete_sweep_rounded,
    _ => Icons.cleaning_services_rounded,
  };

  /// ڕیزی گرووپەکان: چاودێران، بازاڕ، جادە، کابیسە، تیمەکانی تر، شۆفێران، ئیدارە
  int _groupOrder(String key) => switch (key) {
    'supervisor' => 0,
    'team:market' => 1,
    'team:street' => 2,
    'team:compactor' => 3,
    'driver' => 8,
    'staff' => 9,
    _ => 5,
  };

  List<String> _groupsOf(Iterable<PendingFace> list) {
    final keys = {for (final f in list) _groupKey(f)}.toList()
      ..sort((a, b) {
        final c = _groupOrder(a).compareTo(_groupOrder(b));
        return c != 0 ? c : _groupTitle(a).compareTo(_groupTitle(b));
      });
    return keys;
  }

  bool _match(PendingFace f, _FaceFilter flt) => switch (flt) {
    _FaceFilter.all => true,
    _FaceFilter.pending => f.status == 'pending',
    _FaceFilter.approved => f.status == 'approved',
    _FaceFilter.other => f.status == 'rejected' || f.status == 'none',
  };

  Future<void> _decide(PendingFace f, bool approve) async {
    try {
      final r = await AttendanceService.reviewFaceRef(f.workerId, approve);
      if (!mounted) return;
      attSnack(
        context,
        r == 'ok' ? (approve ? 'پەسەندکرا ✅' : 'ڕەتکرایەوە؛ دووبارە وێنە دەگرێت') : AttendanceService.message(r),
        ok: r == 'ok',
      );
      _load();
    } catch (e) {
      if (mounted) attSnack(context, friendlyError(e), ok: false);
    }
  }

  Future<void> _reset(PendingFace f) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => Directionality(
        textDirection: TextDirection.rtl,
        child: AttAlert(
          title: const Text('داوای وێنەی نوێ'),
          content: Text('${f.name} دەبێت جارێکی تر سێلفی بگرێت. دڵنیایت؟'),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('نەخێر')),
            FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('داوای وێنەی نوێ')),
          ],
        ),
      ),
    );
    if (ok != true) return;
    try {
      final r = await AttendanceService.resetFaceRef(f.workerId);
      if (!mounted) return;
      attSnack(context, r == 'ok' ? 'داواکرا' : AttendanceService.message(r), ok: r == 'ok');
      _load();
    } catch (e) {
      if (mounted) attSnack(context, friendlyError(e), ok: false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final items = _items;
    final flt = _filter ?? _FaceFilter.all;
    final visible = items == null
        ? const <PendingFace>[]
        : [
            for (final f in items)
              if (_match(f, flt) && (_q.isEmpty || f.name.contains(_q))) f,
          ];
    final groups = _groupsOf(visible);
    final group = groups.contains(_group) ? _group : null;
    final shown = [for (final f in visible) if (group == null || _groupKey(f) == group) f];
    int n(_FaceFilter x) => items == null ? 0 : items.where((f) => _match(f, x)).length;

    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        backgroundColor: widget.embedded ? Colors.transparent : AppColors.paper,
        body: RefreshIndicator(
          onRefresh: _load,
          child: CustomScrollView(
            slivers: [
              if (!widget.embedded)
              SliverAppBar(
                pinned: true,
                backgroundColor: const Color(0xFF0B3326),
                foregroundColor: Colors.white,
                centerTitle: true,
                title: const Text('خۆناساندن', style: TextStyle(fontWeight: FontWeight.w900)),
                actions: [IconButton(onPressed: _load, tooltip: 'نوێکردنەوە', icon: const Icon(Icons.refresh_rounded))],
              ),
              SliverToBoxAdapter(
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 1200),
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(14, 14, 14, 4),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          _FaceHero(
                            total: n(_FaceFilter.all),
                            pending: n(_FaceFilter.pending),
                            approved: n(_FaceFilter.approved),
                            other: n(_FaceFilter.other),
                            selected: flt,
                            onSelect: (x) => setState(() => _filter = x),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
              // 📌 گەڕان و گرووپەکان لە کاتی سکڕۆڵدا لە سەرەوە دەمێننەوە
              PinnedHeaderSliver(
                child: Container(
                  key: const Key('sticky-bar'),
                  color: AppColors.wash,
                  child: Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 1200),
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(14, 8, 14, 8),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                          TextField(
                            key: const Key('face-search'),
                            onChanged: (v) => setState(() => _q = v.trim()),
                            decoration: InputDecoration(
                              hintText: 'گەڕان بە ناو…',
                              prefixIcon: const Icon(Icons.search_rounded),
                              filled: true,
                              fillColor: AppColors.surface,
                              isDense: true,
                              border: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(AppRadius.lg),
                                borderSide: BorderSide.none,
                              ),
                            ),
                          ),
                          // 👥 گرووپەکان
                          if (groups.length > 1) ...[
                            const SizedBox(height: 10),
                            SizedBox(
                              height: 40,
                              child: ListView(
                                key: const Key('face-groups'),
                                scrollDirection: Axis.horizontal,
                                children: [
                                  _groupChip('هەموو', visible.length, Icons.apps_rounded, group == null,
                                      () => setState(() => _group = null)),
                                  for (final g in groups)
                                    _groupChip(_groupTitle(g), visible.where((f) => _groupKey(f) == g).length,
                                        _groupIcon(g), group == g, () => setState(() => _group = g)),
                                ],
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                ),
                ),
              ),
              if (_error)
                SliverToBoxAdapter(child: attErrorView('نەتوانرا بار بکرێت', _load))
              else if (items == null)
                const SliverToBoxAdapter(
                  child: Padding(
                    padding: EdgeInsets.all(60),
                    child: Center(child: CircularProgressIndicator()),
                  ),
                )
              else if (shown.isEmpty)
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.only(top: 30),
                    child: attEmptyView(
                      Icons.face_retouching_natural_rounded,
                      items.isEmpty
                          ? 'هێشتا هیچ کەسێک سێلفی خۆناساندنی نەناردووە'
                          : (flt == _FaceFilter.pending ? 'هیچ وێنەیەک چاوەڕێی بڕیار نییە ✨' : 'هیچ کەسێک لێرە نییە'),
                    ),
                  ),
                )
              else
                SliverLayoutBuilder(
                  builder: (context, c) {
                    // ناوەڕۆک لە ١٢٠٠ پیکسڵ پانتر نابێت (لەسەر PC لە ناوەڕاستە)
                    final side = ((c.crossAxisExtent - 1200) / 2).clamp(14, double.infinity).toDouble();
                    final w = c.crossAxisExtent - side * 2;
                    final cols = (w / 215).floor().clamp(2, 6);
                    final cell = (w - 12 * (cols - 1)) / cols;
                    // هەر گرووپێک ناونیشانی خۆی و خانەکانی خۆی
                    final parts = group == null ? groups : [group];
                    return SliverPadding(
                      padding: EdgeInsets.fromLTRB(side, 0, side, 24),
                      sliver: SliverMainAxisGroup(
                        slivers: [
                          for (final g in parts) ...[
                            SliverToBoxAdapter(
                              child: _GroupHeader(
                                title: _groupTitle(g),
                                icon: _groupIcon(g),
                                count: shown.where((f) => _groupKey(f) == g).length,
                                pending: shown.where((f) => _groupKey(f) == g && f.status == 'pending').length,
                              ),
                            ),
                            SliverGrid(
                              gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                                crossAxisCount: cols,
                                mainAxisSpacing: 12,
                                crossAxisSpacing: 12,
                                mainAxisExtent: cell * 4 / 3 + 104,
                              ),
                              delegate: SliverChildListDelegate([
                                for (final f in shown)
                                  if (_groupKey(f) == g)
                                    _FaceCard(
                                      face: f,
                                      team: f.job == 'worker' ? '' : _team(f.team),
                                      onApprove: f.status == 'approved' ? null : () => _decide(f, true),
                                      onReject: f.status == 'pending' ? () => _decide(f, false) : null,
                                      onReset: widget.isAdmin && f.status != 'none' ? () => _reset(f) : null,
                                    ),
                              ]),
                            ),
                          ],
                        ],
                      ),
                    );
                  },
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// دوگمەیەکی گرووپ لە ڕیزی سەرەوە
Widget _groupChip(String label, int n, IconData icon, bool on, VoidCallback onTap) => Padding(
  padding: const EdgeInsetsDirectional.only(end: 8),
  child: Material(
    color: on ? const Color(0xFF0B3326) : AppColors.surface,
    borderRadius: BorderRadius.circular(AppRadius.xl),
    child: InkWell(
      borderRadius: BorderRadius.circular(AppRadius.xl),
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Icon(icon, size: 16, color: on ? const Color(0xFFE9D9A6) : AppColors.fg(Color(0xFF0B3326))),
          const SizedBox(width: 6),
          Text(label, style: TextStyle(fontWeight: FontWeight.w800, fontSize: AppText.sm, color: on ? Colors.white : AppColors.ink)),
          const SizedBox(width: 6),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 1),
            decoration: BoxDecoration(
              color: on ? Colors.white24 : AppColors.line,
              borderRadius: BorderRadius.circular(AppRadius.md),
            ),
            child: Text('$n',
                style: TextStyle(fontSize: AppText.xs, fontWeight: FontWeight.w800, color: on ? Colors.white : AppColors.muted)),
          ),
        ]),
      ),
    ),
  ),
);

/// ناونیشانی گرووپ لە سەرەوەی خانەکانی
class _GroupHeader extends StatelessWidget {
  const _GroupHeader({required this.title, required this.icon, required this.count, required this.pending});

  final String title;
  final IconData icon;
  final int count, pending;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(2, 18, 2, 10),
    child: Row(children: [
      Container(
        width: 34,
        height: 34,
        decoration: BoxDecoration(color: const Color(0xFF0B3326), borderRadius: BorderRadius.circular(AppRadius.md)),
        child: Icon(icon, size: 18, color: const Color(0xFFE9D9A6)),
      ),
      const SizedBox(width: 10),
      Expanded(
        child: Text(title, style: const TextStyle(fontSize: AppText.xl, fontWeight: FontWeight.w900)),
      ),
      if (pending > 0) ...[
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
          decoration: BoxDecoration(color: attOrange.withValues(alpha: .14), borderRadius: BorderRadius.circular(AppRadius.md)),
          child: Text('$pending چاوەڕێ',
              style: const TextStyle(fontSize: AppText.sm, fontWeight: FontWeight.w800, color: attOrange)),
        ),
        const SizedBox(width: 8),
      ],
      Text('$count کەس', style: TextStyle(fontSize: AppText.sm, color: AppColors.muted, fontWeight: FontWeight.w700)),
    ]),
  );
}

/// بانەری سەرەوە: ژمارەکان، هەر یەکێکیان فلتەرێکە
class _FaceHero extends StatelessWidget {
  const _FaceHero({
    required this.total,
    required this.pending,
    required this.approved,
    required this.other,
    required this.selected,
    required this.onSelect,
  });

  final int total, pending, approved, other;
  final _FaceFilter selected;
  final ValueChanged<_FaceFilter> onSelect;

  @override
  Widget build(BuildContext context) {
    final pct = total == 0 ? 0.0 : approved / total;
    Widget tile(_FaceFilter f, String label, int v, IconData icon, Color accent) {
      final on = selected == f;
      return Expanded(
        child: Material(
          color: on ? AppColors.surface : Colors.white.withValues(alpha: .10),
          borderRadius: BorderRadius.circular(AppRadius.lg),
          child: InkWell(
            borderRadius: BorderRadius.circular(AppRadius.lg),
            onTap: () => onSelect(f),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(icon, size: 18, color: on ? accent : Colors.white70),
                  const SizedBox(height: 4),
                  Text(
                    '$v',
                    style: TextStyle(
                      fontSize: AppText.h2,
                      fontWeight: FontWeight.w900,
                      height: 1.1,
                      color: on ? accent : Colors.white,
                    ),
                  ),
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: AlignmentDirectional.centerStart,
                    child: Text(
                      label,
                      maxLines: 1,
                      style: TextStyle(fontSize: AppText.xs, color: on ? AppColors.muted : Colors.white70),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(AppRadius.xl),
        gradient: const LinearGradient(
          begin: AlignmentDirectional.topStart,
          end: AlignmentDirectional.bottomEnd,
          colors: [Color(0xFF06221A), Color(0xFF0B3326), Color(0xFF1A6046)],
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'سێلفی خۆناساندن',
                      style: TextStyle(color: Colors.white, fontSize: AppText.h2, fontWeight: FontWeight.w900),
                    ),
                    SizedBox(height: 2),
                    Text(
                      'سێلفییەکە لەگەڵ وێنەی پرۆفایل بەراورد بکە، پاشان بڕیار بدە',
                      style: TextStyle(color: Colors.white70, fontSize: AppText.sm),
                    ),
                  ],
                ),
              ),
              SizedBox(
                width: 64,
                height: 64,
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    SizedBox.expand(
                      child: CircularProgressIndicator(
                      value: pct,
                      strokeWidth: 6,
                      backgroundColor: Colors.white24,
                      valueColor: const AlwaysStoppedAnimation(Colors.white),
                    ),
                    ),
                    const SizedBox.expand(),
                    Padding(
                      padding: const EdgeInsets.all(11),
                      child: FittedBox(
                        child: Text(
                          '${(pct * 100).round()}٪',
                          style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: AppText.md),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              tile(_FaceFilter.pending, 'چاوەڕێ', pending, Icons.hourglass_top_rounded, attOrange),
              const SizedBox(width: 8),
              tile(_FaceFilter.approved, 'پەسەندکراو', approved, Icons.verified_rounded, attGreen),
              const SizedBox(width: 8),
              tile(_FaceFilter.other, 'ڕەتکراو', other, Icons.replay_rounded, attRed),
              const SizedBox(width: 8),
              tile(_FaceFilter.all, 'هەموو', total, Icons.people_alt_rounded, attBlue),
            ],
          ),
        ],
      ),
    );
  }
}

/// کارتی کەسێک: سێلفی گەورە، وێنەی پرۆفایل وەک بازنەیەکی بچووک، ناو لەسەر وێنەکە
class _FaceCard extends StatelessWidget {
  const _FaceCard({required this.face, required this.team, this.onApprove, this.onReject, this.onReset});

  final PendingFace face;
  final String team;
  final VoidCallback? onApprove, onReject, onReset;

  @override
  Widget build(BuildContext context) {
    final f = face;
    final when = f.submittedAt == null ? '' : '${AttendanceService.dmy(f.submittedAt!)} • ${attClock(f.submittedAt!)}';
    return Material(
      color: AppColors.surface,
      elevation: 0,
      borderRadius: BorderRadius.circular(AppRadius.lg),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          AspectRatio(
            aspectRatio: 3 / 4,
            child: Stack(
              fit: StackFit.expand,
              children: [
                _NetImage(future: AttendanceService.docUrl(f.faceRef), title: f.name, icon: Icons.face_rounded),
                // سایەی خوارەوە بۆ خوێندنەوەی ناو
                const DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      stops: [.55, 1],
                      colors: [Colors.transparent, Color(0xCC000000)],
                    ),
                  ),
                ),
                PositionedDirectional(top: 10, start: 10, child: _statusChip(f.status, solid: true)),
                // وێنەی پرۆفایل بۆ بەراورد
                PositionedDirectional(
                  bottom: 12,
                  end: 10,
                  child: Container(
                    width: 58,
                    height: 58,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      border: Border.all(color: Colors.white, width: 3),
                      boxShadow: const [BoxShadow(color: Color(0x55000000), blurRadius: 8)],
                    ),
                    child: ClipOval(
                      child: f.photo == null
                          ? Container(
                              color: AppColors.line,
                              child: Icon(Icons.person_rounded, color: AppColors.muted),
                            )
                          : _NetImage(
                              future: AttendanceService.docUrl(f.photo!),
                              title: '${f.name} — پرۆفایل',
                              small: true,
                            ),
                    ),
                  ),
                ),
                PositionedDirectional(
                  bottom: 12,
                  start: 12,
                  end: 78,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        f.name,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.w900,
                          fontSize: AppText.lg,
                          height: 1.25,
                        ),
                      ),
                      if (team.isNotEmpty)
                        Text(team, maxLines: 1, overflow: TextOverflow.ellipsis,
                            style: const TextStyle(color: Colors.white70, fontSize: AppText.sm)),
                    ],
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(10, 6, 10, 8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Icon(Icons.schedule_rounded, size: 14, color: AppColors.muted),
                      const SizedBox(width: 4),
                      Expanded(
                        child: Text(
                          when,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(fontSize: AppText.xs, color: AppColors.muted),
                        ),
                      ),
                    ],
                  ),
                  if (f.status != 'pending' && (f.reviewedBy ?? '').isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(top: 2),
                      child: Row(children: [
                        Icon(Icons.how_to_reg_rounded, size: 14, color: AppColors.muted),
                        const SizedBox(width: 4),
                        Expanded(
                          child: Text(f.reviewedBy!, maxLines: 1, overflow: TextOverflow.ellipsis,
                              style: TextStyle(fontSize: AppText.xs, color: AppColors.muted)),
                        ),
                      ]),
                    ),
                  const Spacer(),
                  Row(
                    children: [
                      if (onReject != null)
                        Expanded(
                          child: OutlinedButton(
                            style: OutlinedButton.styleFrom(
                              foregroundColor: attRed,
                              side: BorderSide(color: attRed.withValues(alpha: .4)),
                              visualDensity: VisualDensity.compact,
                              padding: const EdgeInsets.symmetric(horizontal: 6),
                            ),
                            onPressed: onReject,
                            child: const Text('ڕەت', maxLines: 1, softWrap: false),
                          ),
                        ),
                      if (onReject != null && onApprove != null) const SizedBox(width: 6),
                      if (onApprove != null)
                        Expanded(
                          child: FilledButton(
                            style: FilledButton.styleFrom(
                              backgroundColor: attGreen,
                              visualDensity: VisualDensity.compact,
                              padding: const EdgeInsets.symmetric(horizontal: 6),
                            ),
                            onPressed: onApprove,
                            child: const Text('پەسەند', maxLines: 1, softWrap: false),
                          ),
                        ),
                      if (onApprove == null && onReset != null)
                        Expanded(
                          child: TextButton.icon(
                            style: TextButton.styleFrom(
                              foregroundColor: AppColors.muted,
                              visualDensity: VisualDensity.compact,
                            ),
                            onPressed: onReset,
                            icon: const Icon(Icons.replay_rounded, size: 18),
                            label: const FittedBox(fit: BoxFit.scaleDown, child: Text('وێنەی نوێ', maxLines: 1)),
                          ),
                        ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// وێنەیەک لە Storage (کرتە = گەورەکردنەوە)
class _NetImage extends StatelessWidget {
  const _NetImage({required this.future, required this.title, this.small = false, this.icon = Icons.person_rounded});

  final Future<String?> future;
  final String title;
  final bool small;
  final IconData icon;

  @override
  Widget build(BuildContext context) => FutureBuilder<String?>(
    future: future,
    builder: (context, snap) {
      final u = snap.data;
      if (u == null) {
        return ColoredBox(
          color: AppColors.line,
          child: Center(
            child: snap.connectionState == ConnectionState.waiting
                ? SizedBox(
                    width: small ? 16 : 26,
                    height: small ? 16 : 26,
                    child: const CircularProgressIndicator(strokeWidth: 2.5),
                  )
                : Icon(icon, size: small ? 26 : 64, color: AppColors.muted),
          ),
        );
      }
      return GestureDetector(
        onTap: () => showImageViewer(context, u, title),
        child: Image.network(
          u,
          fit: BoxFit.cover,
          errorBuilder: (_, _, _) => ColoredBox(
            color: AppColors.line,
            child: Icon(icon, size: small ? 26 : 64, color: AppColors.muted),
          ),
        ),
      );
    },
  );
}

/// دۆخی وێنەی سەرەکی بە ڕەنگ (solid: لەسەر وێنە)
Widget _statusChip(String status, {bool solid = false}) {
  final (label, color, icon) = switch (status) {
    'approved' => ('پەسەندکراو', attGreen, Icons.verified_rounded),
    'rejected' => ('ڕەتکراوە', attRed, Icons.block_rounded),
    'none' => ('وێنەی نوێ داواکراوە', attOrange, Icons.replay_rounded),
    _ => ('چاوەڕێی بڕیار', AppColors.warn, Icons.hourglass_top_rounded),
  };
  return Container(
    padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
    decoration: BoxDecoration(
      color: solid ? Colors.white.withValues(alpha: .94) : color.withValues(alpha: .12),
      borderRadius: BorderRadius.circular(AppRadius.xl),
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 14, color: color),
        const SizedBox(width: 4),
        Text(
          label,
          style: TextStyle(color: color, fontWeight: FontWeight.w800, fontSize: AppText.xs),
        ),
      ],
    ),
  );
}

/// 🤖 نمرەی بەراوردی خۆکار (لەسەر مۆبایلی کرێکار): سەوز = هاوشێوە، سوور = لەوانەیە کەسێکی تر بێت
class FaceScoreBadge extends StatelessWidget {
  const FaceScoreBadge({super.key, required this.score, this.large = false});

  final double score;
  final bool large;

  @override
  Widget build(BuildContext context) {
    final low = FaceMatch.suspicious(score, FeatureService.current.value.faceMatchMin);
    final color = low ? attRed : attGreen;
    final pct = score.round();
    final text = large
        ? (low
            ? '⚠️ لەوانەیە کەسێکی تر بێت — لێکچوون $pct٪\nبە چاوی خۆت بەراوردیان بکە.'
            : '🤖 لێکچوونی ڕووخسار: $pct٪')
        : (low ? '⚠️ $pct٪ — لەوانەیە کەسێکی تر بێت' : '🤖 $pct٪');
    return Container(
      padding: EdgeInsets.symmetric(horizontal: large ? 10 : 6, vertical: large ? 6 : 1),
      decoration: BoxDecoration(color: color.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(AppRadius.sm)),
      child: Text(text,
          style: TextStyle(color: color, fontWeight: FontWeight.w800, fontSize: large ? 13 : 11)),
    );
  }
}
