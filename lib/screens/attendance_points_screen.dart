// lib/screens/attendance_points_screen.dart
//
// 📍 شوێنی ناردنی ئامادەبوون
//   • AttendancePointPicker: ئەدمین لەسەر نەخشە خاڵ و تیرەی هەر کەسێک دیاری دەکات.
//   • AttendancePointsScreen: لیستی هەموو ئەو کەسانەی خاڵیان هەیە + زیادکردن.
//   • showPointBlockedSheet: کاتێک کەسێک لە دەرەوەی بازنەکەیە، نەخشەیەکی بچووک پیشان دەدات.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';

import '../services/attendance_point_service.dart';
import '../services/attendance_service.dart';
import '../services/features.dart';
import '../theme.dart';
import 'attendance_widgets.dart';
import 'tracking_screen.dart' show NeighborhoodLayer, kalarCenter, mapWithNotice, osmTiles;
import '../widgets/att_alert.dart';
import '../widgets/app_sheet.dart';

const _pointBlue = Color(0xFF1565C0);

/// ڕادیۆسی بازنە: ژمارە خێراکان (مەتر)
const _quickRadii = [50, 100, 200, 300, 500, 1000];

/// زووم بە پێی تیرە تا بازنەکە لەسەر شاشە جێی ببێتەوە
double _zoomFor(int radius) => switch (radius) {
      <= 60 => 18,
      <= 120 => 17,
      <= 250 => 16,
      <= 500 => 15,
      <= 1000 => 14,
      _ => 13,
    };

// ═══════════════════════════════════════════════════════════════════════
// 🗺 هەڵبژاردنی شوێن
// ═══════════════════════════════════════════════════════════════════════

class AttendancePointPicker extends StatefulWidget {
  const AttendancePointPicker({
    super.key,
    required this.workerId,
    required this.name,
    this.job = '',
    this.initial,
    this.others = const [],
  });

  final int workerId;
  final String name;
  final String job;
  final AttendancePoint? initial;

  /// خاڵی کەسانی تر (بە کاڵی پیشان دەدرێن؛ دەستلێدان = هەمان شوێن)
  final List<AttendancePoint> others;

  /// دەیکاتەوە؛ true = گۆڕانکاری کرا
  static Future<bool> open(BuildContext context,
      {required int workerId, required String name, String job = ''}) async {
    AttendancePoint? initial;
    var others = const <AttendancePoint>[];
    try {
      final all = await AttendancePointService.list();
      initial = all.where((p) => p.workerId == workerId).firstOrNull;
      others = all.where((p) => p.workerId != workerId).toList();
    } catch (e) {
      debugPrint('⚠️ attendance points: $e');
    }
    if (!context.mounted) return false;
    final r = await Navigator.of(context).push<bool>(MaterialPageRoute(
      builder: (_) => AttendancePointPicker(workerId: workerId, name: name, job: job, initial: initial, others: others),
    ));
    return r == true;
  }

  @override
  State<AttendancePointPicker> createState() => _AttendancePointPickerState();
}

class _AttendancePointPickerState extends State<AttendancePointPicker> {
  final _map = MapController();
  late final TextEditingController _label = TextEditingController(text: widget.initial?.label ?? '');
  LatLng? _center;
  late int _radius = widget.initial?.radius ?? 150;
  Position? _me;
  bool _locating = false;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _center = widget.initial?.center;
  }

  @override
  void dispose() {
    _label.dispose();
    super.dispose();
  }

  bool get _dirty =>
      _center != null &&
      (widget.initial == null ||
          widget.initial!.lat != _center!.latitude ||
          widget.initial!.lng != _center!.longitude ||
          widget.initial!.radius != _radius ||
          widget.initial!.label != _label.text.trim());

  void _place(LatLng p, {bool move = false}) {
    setState(() => _center = p);
    if (move) _map.move(p, _zoomFor(_radius));
  }

  Future<void> _myLocation() async {
    setState(() => _locating = true);
    final pos = await AttendancePointService.here();
    if (!mounted) return;
    setState(() {
      _locating = false;
      _me = pos;
    });
    if (pos == null) {
      attSnack(context, 'شوێنەکەت نەدۆزرایەوە — GPS و مۆڵەتی شوێن بپشکنە', ok: false);
      return;
    }
    _place(LatLng(pos.latitude, pos.longitude), move: true);
  }

  Future<void> _save() async {
    final c = _center;
    if (c == null) return;
    setState(() => _saving = true);
    try {
      final r = await AttendancePointService.save(widget.workerId, c.latitude, c.longitude, _radius, _label.text);
      if (!mounted) return;
      if (r == 'ok') {
        attSnack(context, 'شوێنی ناردنی ${widget.name} پاشەکەوت کرا ✅');
        Navigator.pop(context, true);
      } else {
        attSnack(context, AttendanceService.message(r), ok: false);
      }
    } catch (e) {
      if (mounted) attSnack(context, friendlyError(e, 'پاشەکەوت نەکرا'), ok: false);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _clear() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AttAlert(
        title: const Text('لابردنی شوێن'),
        content: Text('${widget.name} لە هەر شوێنێکەوە دەتوانێت ئامادەبوون بنێرێت. دڵنیایت؟'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('نەخێر')),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: AppColors.absent),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('لابردن'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    setState(() => _saving = true);
    try {
      final r = await AttendancePointService.clear(widget.workerId);
      if (!mounted) return;
      attSnack(context, r == 'ok' ? 'شوێنەکە لابرا' : AttendanceService.message(r), ok: r == 'ok');
      if (r == 'ok') Navigator.pop(context, true);
    } catch (e) {
      if (mounted) attSnack(context, friendlyError(e, 'لانەبرا'), ok: false);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = _center;
    final on = FeatureService.current.value.attendancePoint;
    return Scaffold(
      body: Stack(children: [
        Positioned.fill(
          child: mapWithNotice(FlutterMap(
            mapController: _map,
            options: MapOptions(
              initialCenter: c ?? kalarCenter,
              initialZoom: c == null ? 14 : _zoomFor(_radius),
              onTap: (_, p) => _place(p),
            ),
            children: [
              osmTiles(),
              const NeighborhoodLayer(tappable: false),
              CircleLayer(circles: [
                for (final o in widget.others)
                  CircleMarker(
                    point: o.center,
                    radius: o.radius.toDouble(),
                    useRadiusInMeter: true,
                    color: Colors.blueGrey.withValues(alpha: .10),
                    borderColor: Colors.blueGrey.withValues(alpha: .45),
                    borderStrokeWidth: 1,
                  ),
                if (c != null)
                  CircleMarker(
                    point: c,
                    radius: _radius.toDouble(),
                    useRadiusInMeter: true,
                    color: _pointBlue.withValues(alpha: .16),
                    borderColor: _pointBlue,
                    borderStrokeWidth: 2.5,
                  ),
              ]),
              MarkerLayer(markers: [
                for (final o in widget.others)
                  Marker(
                    point: o.center,
                    width: 120,
                    height: 26,
                    child: GestureDetector(
                      onTap: () => _place(o.center),
                      child: _Tag(o.label.isEmpty ? o.name : o.label, faded: true),
                    ),
                  ),
                if (_me != null)
                  Marker(
                    point: LatLng(_me!.latitude, _me!.longitude),
                    width: 22,
                    height: 22,
                    child: Container(
                      decoration: BoxDecoration(
                        color: AppColors.surface,
                        shape: BoxShape.circle,
                        boxShadow: const [BoxShadow(color: Colors.black26, blurRadius: 4)],
                        border: Border.all(color: Colors.white, width: 2),
                      ),
                      child: const DecoratedBox(
                          decoration: BoxDecoration(color: Color(0xFF2E7DF6), shape: BoxShape.circle)),
                    ),
                  ),
                if (c != null)
                  Marker(
                    point: c,
                    width: 44,
                    height: 52,
                    alignment: Alignment.topCenter,
                    child: const Icon(Icons.location_on_rounded, size: 48, color: _pointBlue,
                        shadows: [Shadow(color: Colors.black38, blurRadius: 6)]),
                  ),
              ]),
            ],
          )),
        ),
        // ── سەرەوە ──
        Positioned(
          top: 0,
          left: 0,
          right: 0,
          child: SafeArea(
            bottom: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(10, 8, 10, 0),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Material(
                  color: AppColors.surface,
                  elevation: 3,
                  shadowColor: Colors.black26,
                  borderRadius: BorderRadius.circular(AppRadius.lg),
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(4, 6, 14, 6),
                    child: Row(children: [
                      IconButton(
                        tooltip: 'گەڕانەوە',
                        icon: const Icon(Icons.arrow_back_rounded),
                        onPressed: () => Navigator.pop(context, false),
                      ),
                      Expanded(
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                          Text(widget.name,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(fontWeight: FontWeight.w900, fontSize: AppText.lg)),
                          Text(
                            [if (jobNames[widget.job] != null) jobNames[widget.job]!, 'شوێنی ناردنی ئامادەبوون'].join(' • '),
                            style: TextStyle(fontSize: AppText.sm, color: AppColors.muted),
                          ),
                        ]),
                      ),
                      const Icon(Icons.share_location_rounded, color: _pointBlue),
                    ]),
                  ),
                ),
                if (!on) ...[
                  const SizedBox(height: 8),
                  const _Banner(
                    icon: Icons.toggle_off_rounded,
                    color: Colors.deepOrange,
                    text: 'سویچی «شوێنی ناردنی ئامادەبوون» لە کۆنترۆڵ کوژاوەیە؛ شوێنەکە پاشەکەوت دەکرێت '
                        'بەڵام تا هەڵی نەکەیت کار ناکات.',
                  ),
                ] else if (c == null) ...[
                  const SizedBox(height: 8),
                  const _Banner(
                    icon: Icons.touch_app_rounded,
                    color: _pointBlue,
                    text: 'دەست لە نەخشە بدە بۆ دانانی شوێن، یان «شوێنی ئێستام» دابگرە.',
                  ),
                ],
              ]),
            ),
          ),
        ),
        // ── دوگمەکانی نەخشە ──
        PositionedDirectional(
          end: 12,
          bottom: 300,
          child: Column(children: [
            _MapBtn(
              icon: _locating ? null : Icons.my_location_rounded,
              tooltip: 'شوێنی ئێستام',
              onTap: _locating ? null : _myLocation,
            ),
            if (c != null) ...[
              const SizedBox(height: 8),
              _MapBtn(
                icon: Icons.center_focus_strong_rounded,
                tooltip: 'نیشاندانی بازنەکە',
                onTap: () => _map.move(c, _zoomFor(_radius)),
              ),
            ],
          ]),
        ),
        // ── پانێڵی خوارەوە ──
        Positioned(
          left: 0,
          right: 0,
          bottom: 0,
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 640),
              child: _panel(c),
            ),
          ),
        ),
      ]),
    );
  }

  Widget _panel(LatLng? c) => Material(
        color: AppColors.surface,
        elevation: 12,
        shadowColor: Colors.black38,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(AppRadius.xl)),
        child: SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Center(
                child: Container(
                    width: 38, height: 4, decoration: BoxDecoration(color: AppColors.line, borderRadius: BorderRadius.circular(4))),
              ),
              const SizedBox(height: 10),
              Row(children: [
                const Icon(Icons.radio_button_checked_rounded, color: _pointBlue, size: 20),
                const SizedBox(width: 8),
                const Text('تیرەی بازنە', style: TextStyle(fontWeight: FontWeight.w900, fontSize: AppText.lg)),
                const Spacer(),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                  decoration: BoxDecoration(color: _pointBlue.withValues(alpha: .1), borderRadius: BorderRadius.circular(AppRadius.xl)),
                  child: Text('$_radius مەتر',
                      key: const Key('point-radius'),
                      style: const TextStyle(fontWeight: FontWeight.w900, color: _pointBlue)),
                ),
              ]),
              Slider(
                value: _radius.toDouble().clamp(20, 1000),
                min: 20,
                max: 1000,
                divisions: 98,
                activeColor: _pointBlue,
                onChanged: (v) => setState(() => _radius = (v / 10).round() * 10),
              ),
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(children: [
                  for (final r in _quickRadii)
                    Padding(
                      padding: const EdgeInsetsDirectional.only(end: 6),
                      child: ChoiceChip(
                        label: Text(r >= 1000 ? '${r ~/ 1000} کم' : '$r م'),
                        selected: _radius == r,
                        selectedColor: _pointBlue.withValues(alpha: .16),
                        onSelected: (_) {
                          setState(() => _radius = r);
                          if (_center != null) _map.move(_center!, _zoomFor(r));
                        },
                      ),
                    ),
                ]),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: _label,
                maxLength: 80,
                onChanged: (_) => setState(() {}),
                decoration: const InputDecoration(
                  labelText: 'ناوی شوێن (ئارەزوومەندانە)',
                  hintText: 'بۆ نموونە: بنکەی جادە، بازاڕی سەرەکی',
                  prefixIcon: Icon(Icons.label_outline_rounded),
                  isDense: true,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                c == null
                    ? 'هێشتا شوێن دانەنراوە'
                    : 'ئەم کەسە تەنها لە ناو ئەم بازنەیەوە دەتوانێت ئامادەبوون بنێرێت '
                        '(وردی GPS تا ٥٠ مەتر لێخۆشبوونی هەیە).',
                style: TextStyle(fontSize: AppText.sm, color: AppColors.muted),
              ),
              const SizedBox(height: 12),
              Row(children: [
                if (widget.initial != null) ...[
                  OutlinedButton.icon(
                    key: const Key('point-clear'),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: AppColors.absent,
                      side: BorderSide(color: AppColors.absent),
                      minimumSize: const Size(0, 52),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppRadius.lg)),
                    ),
                    onPressed: _saving ? null : _clear,
                    icon: const Icon(Icons.location_off_rounded),
                    label: const Text('لابردن'),
                  ),
                  const SizedBox(width: 10),
                ],
                Expanded(
                  child: FilledButton.icon(
                    key: const Key('point-save'),
                    style: FilledButton.styleFrom(
                      backgroundColor: _pointBlue,
                      minimumSize: const Size(0, 52),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppRadius.lg)),
                    ),
                    onPressed: _saving || !_dirty ? null : _save,
                    icon: _saving
                        ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                        : const Icon(Icons.check_rounded),
                    label: Text(widget.initial == null ? 'دانانی شوێن' : 'پاشەکەوتکردن',
                        style: const TextStyle(fontWeight: FontWeight.w900)),
                  ),
                ),
              ]),
            ]),
          ),
        ),
      );
}

class _MapBtn extends StatelessWidget {
  const _MapBtn({required this.icon, required this.tooltip, this.onTap});

  final IconData? icon;
  final String tooltip;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => Material(
        color: AppColors.surface,
        elevation: 4,
        shadowColor: Colors.black26,
        shape: const CircleBorder(),
        child: IconButton(
          tooltip: tooltip,
          onPressed: onTap,
          icon: icon == null
              ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2))
              : Icon(icon, color: _pointBlue),
        ),
      );
}

class _Tag extends StatelessWidget {
  const _Tag(this.text, {this.faded = false});

  final String text;
  final bool faded;

  @override
  Widget build(BuildContext context) => Center(
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
          decoration: BoxDecoration(
            color: Colors.white.withValues(alpha: faded ? .85 : 1),
            borderRadius: BorderRadius.circular(AppRadius.md),
            border: Border.all(color: faded ? Colors.blueGrey.shade200 : _pointBlue),
          ),
          child: Text(text,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: AppText.xs, fontWeight: FontWeight.w700, color: faded ? Colors.blueGrey : _pointBlue)),
        ),
      );
}

class _Banner extends StatelessWidget {
  const _Banner({required this.icon, required this.color, required this.text});

  final IconData icon;
  final Color color;
  final String text;

  @override
  Widget build(BuildContext context) => Material(
        color: AppColors.surface,
        elevation: 2,
        shadowColor: Colors.black12,
        borderRadius: BorderRadius.circular(AppRadius.lg),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
          child: Row(children: [
            Icon(icon, color: color),
            const SizedBox(width: 10),
            Expanded(child: Text(text, style: TextStyle(fontSize: AppText.sm, fontWeight: FontWeight.w700, color: color))),
          ]),
        ),
      );
}

// ═══════════════════════════════════════════════════════════════════════
// 📋 لیستی هەموو شوێنەکان (ئەدمین)
// ═══════════════════════════════════════════════════════════════════════

class AttendancePointsScreen extends StatefulWidget {
  const AttendancePointsScreen({super.key});

  @override
  State<AttendancePointsScreen> createState() => _AttendancePointsScreenState();
}

class _AttendancePointsScreenState extends State<AttendancePointsScreen> {
  List<AttendancePoint>? _points;
  String? _error;
  String _q = '';

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final r = await AttendancePointService.list();
      if (!mounted) return;
      setState(() {
        _points = r;
        _error = null;
      });
    } catch (e) {
      if (mounted) setState(() => _error = friendlyError(e, 'بار نەبوو'));
    }
  }

  Future<void> _open(int id, String name, String job) async {
    if (await AttendancePointPicker.open(context, workerId: id, name: name, job: job)) await _load();
  }

  Future<void> _add() async {
    final w = await showAppSheet<AttWorker>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => _StaffPicker(taken: {for (final p in _points ?? const <AttendancePoint>[]) p.workerId}),
    );
    if (w != null && mounted) await _open(w.id, w.name, w.job);
  }

  @override
  Widget build(BuildContext context) {
    final pts = _points;
    final q = _q.trim();
    final shown = pts == null
        ? const <AttendancePoint>[]
        : q.isEmpty
            ? pts
            : pts.where((p) => p.name.contains(q) || p.label.contains(q)).toList();
    final on = FeatureService.current.value.attendancePoint;
    return Scaffold(
      appBar: AppBar(title: const Text('شوێنی ناردنی ئامادەبوون')),
      floatingActionButton: FloatingActionButton.extended(
        key: const Key('points-add'),
        backgroundColor: _pointBlue,
        foregroundColor: Colors.white,
        onPressed: _add,
        icon: const Icon(Icons.add_location_alt_rounded),
        label: const Text('زیادکردن', style: TextStyle(fontWeight: FontWeight.w900)),
      ),
      body: RefreshIndicator(
        onRefresh: _load,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(14, 10, 14, 96),
          children: [
            _Banner(
              icon: on ? Icons.toggle_on_rounded : Icons.toggle_off_rounded,
              color: on ? AppColors.present : Colors.deepOrange,
              text: on
                  ? 'چالاکە: هەر کەسێک لێرە شوێنی هەبێت، تەنها لە ناو بازنەکەیەوە ئامادەبوون دەنێرێت.'
                  : 'کوژاوەیە: شوێنەکان پاشەکەوتن بەڵام کار ناکەن. لە کۆنترۆڵ ← شوێن و ڕێڕەو هەڵیبکە.',
            ),
            const SizedBox(height: 10),
            TextField(
              onChanged: (v) => setState(() => _q = v),
              decoration: const InputDecoration(
                hintText: 'گەڕان بە ناو یان ناوی شوێن…',
                prefixIcon: Icon(Icons.search_rounded),
                isDense: true,
              ),
            ),
            const SizedBox(height: 10),
            if (_error != null)
              Padding(padding: const EdgeInsets.all(24), child: Text(_error!, textAlign: TextAlign.center))
            else if (pts == null)
              const Padding(padding: EdgeInsets.all(40), child: Center(child: CircularProgressIndicator()))
            else if (shown.isEmpty)
              Padding(
                padding: const EdgeInsets.all(32),
                child: Column(children: [
                  Icon(Icons.wrong_location_rounded, size: 56, color: Colors.blueGrey.shade200),
                  const SizedBox(height: 10),
                  Text(pts.isEmpty ? 'هێشتا بۆ هیچ کەسێک شوێن دانەنراوە' : 'هیچ ئەنجامێک نییە',
                      style: const TextStyle(fontWeight: FontWeight.w800)),
                  if (pts.isEmpty)
                    Text('«زیادکردن» دابگرە و کەسێک هەڵبژێرە.',
                        style: TextStyle(fontSize: AppText.sm, color: AppColors.muted)),
                ]),
              )
            else
              LayoutBuilder(builder: (context, cs) {
                final cols = cs.maxWidth >= 900 ? 3 : (cs.maxWidth >= 560 ? 2 : 1);
                final w = (cs.maxWidth - (cols - 1) * 10) / cols;
                return Wrap(spacing: 10, runSpacing: 10, children: [
                  for (final p in shown)
                    SizedBox(
                      width: w,
                      child: _PointCard(p, onTap: () => _open(p.workerId, p.name, p.job)),
                    ),
                ]);
              }),
          ],
        ),
      ),
    );
  }
}

class _PointCard extends StatelessWidget {
  const _PointCard(this.p, {required this.onTap});

  final AttendancePoint p;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Material(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(AppRadius.lg),
        child: InkWell(
          borderRadius: BorderRadius.circular(AppRadius.lg),
          onTap: onTap,
          child: Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(borderRadius: BorderRadius.circular(AppRadius.lg), border: Border.all(color: AppColors.line)),
            child: Row(children: [
              Container(
                width: 46,
                height: 46,
                decoration: BoxDecoration(color: _pointBlue.withValues(alpha: .1), borderRadius: BorderRadius.circular(AppRadius.lg)),
                child: const Icon(Icons.share_location_rounded, color: _pointBlue),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(p.name,
                      maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w900)),
                  const SizedBox(height: 2),
                  Text(
                    [
                      if (jobNames[p.job] != null) jobNames[p.job]!,
                      if (p.label.isNotEmpty) p.label,
                    ].join(' • '),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: AppText.sm, color: AppColors.muted),
                  ),
                ]),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(color: AppColors.paper, borderRadius: BorderRadius.circular(AppRadius.xl)),
                child: Text(AttendancePointService.formatMeters(p.radius.toDouble()),
                    style: const TextStyle(fontWeight: FontWeight.w800, fontSize: AppText.sm)),
              ),
            ]),
          ),
        ),
      );
}

/// هەڵبژاردنی کەسێک بۆ دانانی شوێن
class _StaffPicker extends StatefulWidget {
  const _StaffPicker({required this.taken});

  final Set<int> taken;

  @override
  State<_StaffPicker> createState() => _StaffPickerState();
}

class _StaffPickerState extends State<_StaffPicker> {
  List<AttWorker>? _all;
  String _q = '';
  String? _job;

  @override
  void initState() {
    super.initState();
    unawaited(AttendanceService.workers().then((r) {
      if (mounted) setState(() => _all = r..sort((a, b) => a.name.compareTo(b.name)));
    }).catchError((Object e) {
      if (mounted) setState(() => _all = const []);
    }));
  }

  @override
  Widget build(BuildContext context) {
    final all = _all;
    final q = _q.trim();
    final shown = (all ?? const <AttWorker>[])
        .where((w) => (_job == null || w.job == _job) && (q.isEmpty || w.name.contains(q) || w.phone.contains(q)))
        .toList();
    return SizedBox(
      height: MediaQuery.sizeOf(context).height * .8,
      child: Column(children: [
        const Padding(
          padding: EdgeInsets.fromLTRB(16, 0, 16, 8),
          child: Text('کێ؟', style: TextStyle(fontWeight: FontWeight.w900, fontSize: AppText.xl)),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: TextField(
            autofocus: true,
            onChanged: (v) => setState(() => _q = v),
            decoration: const InputDecoration(
                hintText: 'گەڕان بە ناو یان ژمارە…', prefixIcon: Icon(Icons.search_rounded), isDense: true),
          ),
        ),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
          child: Row(children: [
            for (final j in const [null, 'supervisor', 'worker', 'driver', 'staff'])
              Padding(
                padding: const EdgeInsetsDirectional.only(end: 6),
                child: ChoiceChip(
                  label: Text(j == null ? 'هەموو' : jobNames[j]!),
                  selected: _job == j,
                  onSelected: (_) => setState(() => _job = j),
                ),
              ),
          ]),
        ),
        Expanded(
          child: all == null
              ? const Center(child: CircularProgressIndicator())
              : ListView.builder(
                  itemCount: shown.length,
                  itemBuilder: (_, i) {
                    final w = shown[i];
                    final has = widget.taken.contains(w.id);
                    return ListTile(
                      leading: CircleAvatar(
                        backgroundColor: AppColors.mint,
                        child: Text(w.name.isEmpty ? '?' : w.name.characters.first,
                            style: TextStyle(fontWeight: FontWeight.w900, color: AppColors.brand)),
                      ),
                      title: Text(w.name, style: const TextStyle(fontWeight: FontWeight.w800)),
                      subtitle: Text(jobNames[w.job] ?? w.job),
                      trailing: has ? const Icon(Icons.share_location_rounded, color: _pointBlue) : null,
                      onTap: () => Navigator.pop(context, w),
                    );
                  },
                ),
        ),
      ]),
    );
  }
}

// ═══════════════════════════════════════════════════════════════════════
// 🚫 لە دەرەوەی بازنە
// ═══════════════════════════════════════════════════════════════════════

/// پێشپشکنین و پیشاندانی نەخشە ئەگەر لە دەرەوەیە. true = ڕێگەپێدراوە.
Future<bool> ensureInsideAttendancePoint(BuildContext context, Position? pos) async {
  AttendancePoint? p;
  try {
    p = await AttendancePointService.mine();
  } catch (e) {
    debugPrint('⚠️ attendance point: $e');
    return true; // بێ ئینتەرنێت: سێرڤەر بڕیار دەدات
  }
  if (p == null || !p.on) return true;
  final msg = pos == null
      ? 'شوێنەکەت نەدۆزرایەوە — GPS هەڵبکە و دووبارە هەوڵ بدەرەوە'
      : AttendancePointService.outsideMessage(p, pos.latitude, pos.longitude, accuracy: pos.accuracy);
  if (msg == null) return true;
  if (context.mounted) await showPointBlockedSheet(context, p, pos, msg);
  return false;
}

Future<void> showPointBlockedSheet(BuildContext context, AttendancePoint p, Position? pos, String message) =>
    showAppSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.surface,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(AppRadius.xl))),
      constraints: const BoxConstraints(maxWidth: 600),
      builder: (ctx) {
        final me = pos == null ? null : LatLng(pos.latitude, pos.longitude);
        return SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Row(children: [
                Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(color: AppColors.absent.withValues(alpha: .1), borderRadius: BorderRadius.circular(AppRadius.lg)),
                  child: Icon(Icons.wrong_location_rounded, color: AppColors.absent),
                ),
                const SizedBox(width: 12),
                const Expanded(
                  child: Text('لە شوێنی ناردن نیت',
                      key: Key('point-blocked'), style: TextStyle(fontWeight: FontWeight.w900, fontSize: AppText.xl)),
                ),
                IconButton(tooltip: 'داخستن', onPressed: () => Navigator.pop(ctx), icon: const Icon(Icons.close_rounded)),
              ]),
              const SizedBox(height: 10),
              Text(message, style: const TextStyle(fontSize: AppText.md, height: 1.5)),
              const SizedBox(height: 12),
              ClipRRect(
                borderRadius: BorderRadius.circular(AppRadius.lg),
                child: SizedBox(
                  height: 220,
                  child: mapWithNotice(FlutterMap(
                    options: MapOptions(
                      initialCameraFit: me == null
                          ? null
                          : CameraFit.coordinates(coordinates: [p.center, me], padding: const EdgeInsets.all(48), maxZoom: 17),
                      initialCenter: p.center,
                      initialZoom: _zoomFor(p.radius),
                    ),
                    children: [
                      osmTiles(),
              const NeighborhoodLayer(tappable: false),
                      CircleLayer(circles: [
                        CircleMarker(
                          point: p.center,
                          radius: p.radius.toDouble(),
                          useRadiusInMeter: true,
                          color: _pointBlue.withValues(alpha: .16),
                          borderColor: _pointBlue,
                          borderStrokeWidth: 2,
                        ),
                      ]),
                      if (me != null)
                        PolylineLayer(polylines: [
                          Polyline(points: [me, p.center], color: AppColors.absent, strokeWidth: 2.5, pattern: StrokePattern.dashed(segments: const [8, 6])),
                        ]),
                      MarkerLayer(markers: [
                        Marker(
                          point: p.center,
                          width: 40,
                          height: 46,
                          alignment: Alignment.topCenter,
                          child: const Icon(Icons.location_on_rounded, size: 42, color: _pointBlue),
                        ),
                        if (me != null)
                          Marker(
                            point: me,
                            width: 20,
                            height: 20,
                            child: Container(
                              decoration: BoxDecoration(
                                color: AppColors.absent,
                                shape: BoxShape.circle,
                                border: Border.all(color: Colors.white, width: 3),
                                boxShadow: const [BoxShadow(color: Colors.black26, blurRadius: 4)],
                              ),
                            ),
                          ),
                      ]),
                    ],
                  )),
                ),
              ),
              const SizedBox(height: 8),
              Row(children: [
                Icon(Icons.circle, size: 10, color: _pointBlue),
                SizedBox(width: 4),
                Text('شوێنی ناردن', style: TextStyle(fontSize: AppText.sm)),
                SizedBox(width: 14),
                Icon(Icons.circle, size: 10, color: AppColors.absent),
                SizedBox(width: 4),
                Text('تۆ', style: TextStyle(fontSize: AppText.sm)),
              ]),
              const SizedBox(height: 12),
              FilledButton(
                style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(50)),
                onPressed: () => Navigator.pop(ctx),
                child: const Text('تێگەیشتم'),
              ),
            ]),
          ),
        );
      },
    );
