// lib/screens/tracking_alerts.dart
//
// ⚠️ ئاگادارییەکانی «شوێنی کرێکاران»: لەسەر شاشەکە تەنها یەک کۆماند، و پەیجێکی تایبەت کە بەپێی جۆر
// ڕیزیان دەکات. ڕوونکردنەوەی هەر جۆرێک یەک جار دەنووسرێت؛ لە ژێریدا تەنها ناو و وردەکاری.
import 'package:flutter/material.dart';

import '../theme.dart';
import '../widgets/pro_ui.dart';
import 'attendance_widgets.dart';

/// جۆرەکان بەپێی گرنگی (سەرەوە گرنگترە)
enum TrackAlertKind {
  mocked('GPSی ساختە', 'GPSی ساختە', 'شوێنی مۆبایلەکەیان بە بەرنامە گۆڕدراوە؛ شوێنەکانیان جێی متمانە نین.', Icons.gps_off_rounded),
  face('ئەمە ئەو نییە', '«ئەمە ئەو نییە»', 'لەسەر سێلفییەکە نیشانە کراوە کە کەسێکی ترە.', Icons.person_off_rounded),
  together('دوو مۆبایل', 'دوو مۆبایل پێکەوە', 'لەوانەیە یەک کەس هەردوو مۆبایلەکەی هەڵگرتبێت.', Icons.phonelink_ring_rounded),
  check('پشکنین', 'پشکنین وەڵام نەدراوەتەوە', 'داوای سێلفییان لێ کرا، وەڵامیان نەدایەوە یان درەنگ وەڵامیان دایەوە.',
      Icons.no_photography_rounded),
  outside('دەرەوەی ناوچە', 'دەرەوەی ناوچەی کار', 'لە دەرەوەی ناوچەی کاری تیمەکەیان بوون.', Icons.wrong_location_rounded),
  gpsOff('لۆکەیشن کوژاوە', 'لۆکەیشن کوژاوە', 'لە کاتی کاردا لۆکەیشنیان کوژاندەوە.', Icons.location_off_rounded),
  silent('شوێن نانێرێت', 'شوێن نانێرێت', 'مۆبایل کوژاوە، ئینتەرنێتی نییە یان ئەپەکە داخراوە.',
      Icons.signal_cellular_connected_no_internet_0_bar_rounded),
  absentButStarted('نەهاتوو بەڵام هات', 'نەهاتوو نووسراوە، بەڵام دەستی پێکردووە', 'چاودێر نووسیویەتی ئامادەنەبوو، بەڵام دوگمەی کاری داگرتووە.',
      Icons.published_with_changes_rounded),
  presentNoButton('دوگمەی نەگرتووە', 'ئامادە نووسراوە، بەڵام دوگمەی دانەگرتووە', 'چاودێر نووسیویەتی ئامادە، بەڵام «دەستپێکردنی کار»ی دانەگرتووە.',
      Icons.touch_app_rounded),
  deviceTime('کاتی مۆبایل', 'کاتی مۆبایل', 'بێ ئینتەرنێت بە کاتژمێری مۆبایل تۆمار کراوە، نەک سێرڤەر؛ کاتەکە ڕەنگە ڕاست نەبێت.',
      Icons.timer_off_rounded);

  const TrackAlertKind(this.short, this.title, this.about, this.icon);

  /// بۆ فلتەر (کورت)
  final String short;
  final String title;
  final String about;
  final IconData icon;

  /// سوور: گومانی فێڵ یان نەبوون؛ پرتەقاڵی: پشکنین بەسە
  Color get color => switch (this) {
        presentNoButton || deviceTime || silent || absentButStarted => attOrange,
        _ => attRed,
      };
}

class TrackAlert {
  const TrackAlert(this.kind, this.name, {this.workerId, this.team = '', this.detail = '', this.other});

  final TrackAlertKind kind;
  final String name;
  final int? workerId;

  /// ناوی تیم (نەک کلیل)
  final String team;

  /// تەنها ئەوەی تایبەتە بەم کەسە: کات، ماوە، باتری…
  final String detail;

  /// کەسی دووەم (دوو مۆبایل پێکەوە): (ناسنامە، ناو)
  final (int, String)? other;
}

/// «15 ئامادە نووسراوە… • 2 لۆکەیشن کوژاوە»
String trackAlertsSummary(List<TrackAlert> alerts) {
  final n = <TrackAlertKind, int>{};
  for (final a in alerts) {
    n[a.kind] = (n[a.kind] ?? 0) + 1;
  }
  final kinds = TrackAlertKind.values.where(n.containsKey).toList();
  if (kinds.length == 1) return kinds.single.title;
  final shown = kinds.take(2).map((k) => '${n[k]} ${k.title}').join(' • ');
  return kinds.length > 2 ? '$shown و ${kinds.length - 2} جۆری تر' : shown;
}

/// کۆماندەکە لەسەر شاشەی «شوێنی کرێکاران»
class TrackAlertsTile extends StatelessWidget {
  const TrackAlertsTile({super.key, required this.alerts, required this.onTap});

  final List<TrackAlert> alerts;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final none = alerts.isEmpty;
    final c = none ? attGreen : (alerts.any((a) => a.kind.color == attRed) ? attRed : attOrange);
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Material(
        color: AppColors.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.xl),
          side: BorderSide(color: none ? AppColors.line : c.withValues(alpha: .45)),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          key: const Key('open-alerts'),
          onTap: none ? null : onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            child: Row(children: [
              _KindIcon(none ? Icons.verified_rounded : Icons.warning_amber_rounded, c),
              const SizedBox(width: 12),
              Expanded(
                child: none
                    ? Text('هیچ ئاگادارییەک نییە', style: TextStyle(color: AppColors.muted, fontWeight: FontWeight.w700))
                    : Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        const Text('ئاگادارییەکان', style: TextStyle(fontWeight: FontWeight.w900, fontSize: AppText.lg)),
                        Text(trackAlertsSummary(alerts),
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(color: AppColors.muted, fontSize: AppText.sm)),
                      ]),
              ),
              if (!none) ...[
                const SizedBox(width: 8),
                _Count(alerts.length, c, solid: true),
                const SizedBox(width: 4),
                Icon(Icons.chevron_right_rounded, color: AppColors.muted),
              ],
            ]),
          ),
        ),
      ),
    );
  }
}

/// پەیجی ئاگادارییەکان
class TrackAlertsScreen extends StatefulWidget {
  const TrackAlertsScreen({super.key, required this.alerts, required this.subtitle, this.changes, this.onRefresh, this.onOpen});

  /// هەر جارێک نوێ دەخوێنرێتەوە (دوای نوێکردنەوە)
  final List<TrackAlert> Function() alerts;
  final String subtitle;
  final Listenable? changes;
  final Future<void> Function()? onRefresh;

  /// کردنەوەی کارتی کەسێک (سێلفی، ڕێڕەو، «ئێستا لە کوێیە؟»)
  final void Function(BuildContext context, int workerId)? onOpen;

  @override
  State<TrackAlertsScreen> createState() => _TrackAlertsScreenState();
}

class _TrackAlertsScreenState extends State<TrackAlertsScreen> {
  TrackAlertKind? _kind;
  String _query = '';
  bool _busy = false;

  /// لە «هەموو»دا لیستی درێژ کورت دەکرێتەوە
  static const _preview = 5;

  Future<void> _refresh() async {
    setState(() => _busy = true);
    await widget.onRefresh?.call();
    if (mounted) setState(() => _busy = false);
  }

  Future<void> _open(TrackAlert a) async {
    final other = a.other;
    var id = a.workerId;
    if (other != null && id != null) {
      final names = a.name.split(' و ');
      id = await attPickSheet<int>(context,
          title: 'زانیاری کامیان؟',
          icon: Icons.people_alt_rounded,
          options: [(id, names.first, null), (other.$1, other.$2, null)]);
    }
    if (id != null && mounted) widget.onOpen?.call(context, id);
  }

  @override
  Widget build(BuildContext context) => Directionality(
        textDirection: TextDirection.rtl,
        child: Scaffold(
          backgroundColor: AppColors.paper,
          appBar: AppBar(
            title: Column(mainAxisSize: MainAxisSize.min, children: [
              const Text('ئاگادارییەکان', style: TextStyle(fontWeight: FontWeight.w900)),
              Text(widget.subtitle,
                  style: const TextStyle(fontSize: AppText.sm, color: Color(0xCCFFFFFF), fontWeight: FontWeight.w600)),
            ]),
            actions: [
              if (widget.onRefresh != null)
                IconButton(tooltip: 'نوێکردنەوە', onPressed: _busy ? null : _refresh, icon: const Icon(Icons.refresh_rounded)),
            ],
            bottom: _busy
                ? const PreferredSize(preferredSize: Size.fromHeight(3), child: LinearProgressIndicator(minHeight: 3))
                : null,
          ),
          body: ListenableBuilder(listenable: widget.changes ?? ValueNotifier(0), builder: (context, _) => _body()),
        ),
      );

  Widget _body() => LayoutBuilder(builder: (context, box) {
        final all = widget.alerts();
        if (all.isEmpty) return ListView(children: [attEmptyView(Icons.verified_rounded, 'هیچ ئاگادارییەک نییە')]);
        final wide = box.maxWidth >= 1000;
        final q = _query.trim();
        final found = [for (final a in all) if (q.isEmpty || a.name.contains(q) || a.team.contains(q)) a];
        final groups = {
          for (final k in TrackAlertKind.values)
            if (found.any((a) => a.kind == k)) k: [for (final a in found) if (a.kind == k) a]..sort(_order),
        };
        final kind = groups.containsKey(_kind) ? _kind : null;
        final search = TextField(
          key: const Key('alerts-search'),
          onChanged: (v) => setState(() => _query = v),
          decoration: InputDecoration(
            hintText: 'گەڕان بە ناو یان تیم',
            prefixIcon: const Icon(Icons.search_rounded),
            filled: true,
            fillColor: AppColors.surface,
          ),
        );
        final chips = Wrap(spacing: 8, runSpacing: 8, children: [
          _chip('هەموو', found.length, attGreen, kind == null, () => setState(() => _kind = null)),
          for (final MapEntry(:key, :value) in groups.entries)
            _chip(key.short, value.length, key.color, kind == key, () => setState(() => _kind = key)),
        ]);
        final many = all.length > 8;
        return ProPage(
          maxWidth: wide ? ProWidth.page : 760,
          children: [
            if (wide && many)
              Padding(
                padding: const EdgeInsets.only(bottom: 16),
                child: Row(children: [
                  Expanded(child: groups.length > 1 ? chips : const SizedBox.shrink()),
                  const SizedBox(width: 16),
                  SizedBox(width: 360, child: search),
                ]),
              )
            else ...[
              if (many) Padding(padding: const EdgeInsets.only(bottom: 10), child: search),
              if (groups.length > 1) Padding(padding: const EdgeInsets.only(bottom: 14), child: chips),
            ],
            if (groups.isEmpty) attEmptyView(Icons.search_off_rounded, 'هیچ کەسێک نەدۆزرایەوە'),
            for (final MapEntry(:key, :value) in groups.entries)
              if (kind == null || kind == key) _group(key, value, short: kind == null && groups.length > 1, wide: wide),
          ],
        );
      });

  static int _order(TrackAlert a, TrackAlert b) {
    final t = a.team.compareTo(b.team);
    return t != 0 ? t : a.name.compareTo(b.name);
  }

  Widget _chip(String label, int n, Color c, bool on, VoidCallback tap) => Material(
        color: on ? AppColors.fill(c) : AppColors.surface,
        shape: StadiumBorder(side: BorderSide(color: on ? Colors.transparent : AppColors.line)),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: tap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            child: Text('$label  $n',
                style: TextStyle(
                    fontSize: AppText.sm, fontWeight: FontWeight.w800, color: on ? Colors.white : AppColors.ink)),
          ),
        ),
      );

  /// جۆرێک: ڕوونکردنەوەکە یەک جار لە سەرەوە، پاشان کەسەکان.
  /// شاشەی پان: کەسەکان بە تیم جیا دەکرێنەوە و لە سێ ستووندا ڕیز دەبن
  Widget _group(TrackAlertKind k, List<TrackAlert> list, {required bool short, required bool wide}) {
    final keep = wide ? 9 : _preview;
    final cut = short && list.length > keep + 1;
    final shown = cut ? list.take(keep).toList() : list;
    final teams = {for (final a in shown) a.team}.toList();
    final byTeam = wide && teams.length > 1 && shown.length > 3;
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: ProCard(
        padding: EdgeInsets.zero,
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Container(
            color: k.color.withValues(alpha: .07),
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
            child: Row(children: [
              ProIcon(k.icon, color: k.color, solid: true),
              const SizedBox(width: 12),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(k.title, style: const TextStyle(fontWeight: FontWeight.w900, fontSize: AppText.md)),
                  Text(k.about, style: TextStyle(color: AppColors.muted, fontSize: AppText.sm)),
                ]),
              ),
              const SizedBox(width: 8),
              _Count(list.length, k.color),
            ]),
          ),
          if (!wide)
            for (final (i, a) in shown.indexed) ...[
              if (i > 0) Divider(height: 1, indent: 14, endIndent: 14, color: AppColors.line),
              _row(a),
            ]
          else
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                for (final t in byTeam ? teams : [null]) ...[
                  if (t != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 12, bottom: 8),
                      child: Row(children: [
                        Icon(Icons.groups_rounded, size: 18, color: AppColors.muted),
                        const SizedBox(width: 6),
                        Text(t.isEmpty ? 'بێ تیم' : t, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: AppText.sm)),
                        const SizedBox(width: 6),
                        Text('${list.where((a) => a.team == t).length}',
                            style: TextStyle(fontWeight: FontWeight.w800, fontSize: AppText.sm, color: AppColors.muted)),
                      ]),
                    )
                  else
                    const SizedBox(height: 12),
                  ProGrid(minWidth: 300, maxCols: 3, gap: 8, children: [
                    for (final a in shown)
                      if (t == null || a.team == t) _tile(a, team: t == null),
                  ]),
                ],
              ]),
            ),
          if (cut) ...[
            Divider(height: 1, color: AppColors.line),
            TextButton.icon(
              key: ValueKey('alerts-more-${k.name}'),
              style: TextButton.styleFrom(minimumSize: const Size.fromHeight(46), shape: const RoundedRectangleBorder()),
              onPressed: () => setState(() => _kind = k),
              icon: const Icon(Icons.expand_more_rounded),
              label: Text('پیشاندانی هەموو (${list.length})', style: const TextStyle(fontWeight: FontWeight.w800)),
            ),
          ],
        ]),
      ),
    );
  }

  String _sub(TrackAlert a, {bool team = true}) =>
      [if (team && a.team.isNotEmpty) a.team, if (a.detail.isNotEmpty) a.detail].join(' • ');

  /// کەسێک لە شاشەی پان: کارتێکی بچووک
  Widget _tile(TrackAlert a, {required bool team}) {
    final can = widget.onOpen != null && a.workerId != null;
    final sub = _sub(a, team: team);
    return ProCard(
      onTap: can ? () => _open(a) : null,
      radius: AppRadius.md,
      padding: const EdgeInsetsDirectional.fromSTEB(12, 9, 8, 9),
      child: Row(children: [
        Expanded(
          child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(a.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontWeight: FontWeight.w800, fontSize: AppText.md, height: 1.4)),
                if (sub.isNotEmpty)
                  Text(sub, style: TextStyle(color: AppColors.muted, fontSize: AppText.sm, height: 1.45)),
              ]),
        ),
        if (can) Icon(Icons.chevron_right_rounded, size: 20, color: AppColors.muted),
      ]),
    );
  }

  Widget _row(TrackAlert a) {
    final can = widget.onOpen != null && a.workerId != null;
    final sub = _sub(a);
    return InkWell(
      onTap: can ? () => _open(a) : null,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
        child: Row(children: [
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(a.name, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: AppText.md)),
              if (sub.isNotEmpty) Text(sub, style: TextStyle(color: AppColors.muted, fontSize: AppText.sm)),
            ]),
          ),
          if (can) Icon(Icons.chevron_right_rounded, color: AppColors.muted),
        ]),
      ),
    );
  }
}

class _KindIcon extends StatelessWidget {
  const _KindIcon(this.icon, this.color);
  final IconData icon;
  final Color color;

  @override
  Widget build(BuildContext context) => Container(
        width: 40,
        height: 40,
        decoration: BoxDecoration(color: color.withValues(alpha: .13), borderRadius: BorderRadius.circular(AppRadius.md)),
        child: Icon(icon, size: 22, color: AppColors.fg(color)),
      );
}

class _Count extends StatelessWidget {
  const _Count(this.n, this.color, {this.solid = false});
  final int n;
  final Color color;
  final bool solid;

  @override
  Widget build(BuildContext context) => Container(
        constraints: const BoxConstraints(minWidth: 30),
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
        alignment: Alignment.center,
        decoration: ShapeDecoration(
          color: solid ? AppColors.fill(color) : color.withValues(alpha: .14),
          shape: const StadiumBorder(),
        ),
        child: Text('$n',
            style: TextStyle(
                fontWeight: FontWeight.w900, fontSize: AppText.md, color: solid ? Colors.white : AppColors.fg(color))),
      );
}
