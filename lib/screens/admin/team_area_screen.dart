// lib/screens/admin/team_area_screen.dart
//
// 🗺 کێشانی ناوچەی کاری هەر تیمێک: لەسەر نەخشە کلیک بکە بۆ دانانی خاڵەکانی سنوور.
// کرێکارێک کە لە کاتی کاردا لە دەرەوەی ئەم سنوورە بێت، لە «شوێنی کرێکاران» و ئاگادارییەکاندا دەردەکەوێت.
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

import '../../services/attendance_service.dart';
import '../../services/team_areas.dart';
import '../../widgets/pro_map.dart';
import '../attendance_widgets.dart';
import '../tracking_screen.dart';

class TeamAreaScreen extends StatefulWidget {
  const TeamAreaScreen({super.key, required this.teams, this.loader, this.saver, this.showMap = true});

  final List<AttTeam> teams;

  /// بۆ تاقیکردنەوە: لەبری Supabase
  final Future<List<TeamArea>> Function()? loader;
  final Future<String> Function(String team, List<LatLng> points)? saver;

  /// بۆ تاقیکردنەوە: نەخشە (تایلی ئینتەرنێت) پیشان نادرێت
  final bool showMap;

  @override
  State<TeamAreaScreen> createState() => _TeamAreaScreenState();
}

class _TeamAreaScreenState extends State<TeamAreaScreen> {
  Map<String, TeamArea>? _areas;
  bool _error = false;
  bool _saving = false;
  late String? _team = widget.teams.firstOrNull?.key;

  /// خاڵەکانی تیمی هەڵبژێردراو (هێشتا پاشەکەوت نەکراون)
  List<LatLng> _points = [];
  bool _dirty = false;
  final _ctrl = MapController();

  static const _colors = [
    Color(0xFF16A34A),
    Color(0xFF2563EB),
    Color(0xFFD97706),
    Color(0xFF9333EA),
    Color(0xFFDB2777),
  ];

  Color _color(String key) {
    final i = widget.teams.indexWhere((t) => t.key == key);
    return _colors[(i < 0 ? 0 : i) % _colors.length];
  }

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _error = false;
      _areas = null;
    });
    try {
      final l = await (widget.loader ?? TeamAreas.list)();
      if (!mounted) return;
      setState(() {
        _areas = {for (final a in l) a.team: a};
        _pickTeam(_team);
      });
    } catch (e) {
      debugPrint('⚠️ team areas: $e');
      if (mounted) setState(() => _error = true);
    }
  }

  void _pickTeam(String? key) {
    _team = key;
    _points = [...?_areas?[key]?.points];
    _dirty = false;
  }

  Future<bool> _confirmDiscard() async {
    if (!_dirty) return true;
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => Directionality(
        textDirection: TextDirection.rtl,
        child: AlertDialog(
          title: const Text('گۆڕانکارییەکان پاشەکەوت نەکراون'),
          content: const Text('ئەگەر بڕۆیت، ئەو خاڵانەی دانراون ون دەبن.'),
          actions: [
            TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('مانەوە')),
            TextButton(onPressed: () => Navigator.pop(c, true), child: const Text('ڕۆیشتن بەبێ پاشەکەوت')),
          ],
        ),
      ),
    );
    return ok == true;
  }

  Future<void> _save({bool delete = false}) async {
    final team = _team;
    if (team == null) return;
    if (!delete && _points.length < 3) {
      attSnack(context, 'لانیکەم ٣ خاڵ دابنێ بۆ ئەوەی ناوچەکە دروست بێت', ok: false);
      return;
    }
    setState(() => _saving = true);
    try {
      final r = await (widget.saver ?? TeamAreas.save)(team, delete ? const [] : _points);
      if (!mounted) return;
      if (r == 'ok') {
        attSnack(context, delete ? 'ناوچەکە سڕایەوە' : 'ناوچەکە پاشەکەوت کرا');
        final areas = {...?_areas};
        if (delete) {
          areas.remove(team);
        } else {
          areas[team] = TeamArea(team, [..._points], updatedAt: DateTime.now());
        }
        setState(() {
          _areas = areas;
          _pickTeam(team);
        });
      } else {
        attSnack(context, r == 'forbidden' ? 'تەنها ئەدمین دەتوانێت ناوچە دابنێت' : 'خاڵەکان دروست نین', ok: false);
      }
    } catch (e) {
      if (mounted) attSnack(context, 'پاشەکەوت نەکرا — ئینتەرنێت بپشکنە', ok: false);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _delete() async {
    final name = widget.teams.where((t) => t.key == _team).firstOrNull?.name ?? '';
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => Directionality(
        textDirection: TextDirection.rtl,
        child: AlertDialog(
          title: Text('سڕینەوەی ناوچەی $name؟'),
          content: const Text('دوای سڕینەوە ئیتر ئەم تیمە بۆ دەرچوون لە ناوچە ناپشکنرێت.'),
          actions: [
            TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('نەخێر')),
            TextButton(
              onPressed: () => Navigator.pop(c, true),
              style: TextButton.styleFrom(foregroundColor: attRed),
              child: const Text('سڕینەوە'),
            ),
          ],
        ),
      ),
    );
    if (ok == true) await _save(delete: true);
  }

  @override
  Widget build(BuildContext context) {
    final areas = _areas;
    final saved = areas?[_team];
    return ValueListenableBuilder<bool>(
      valueListenable: mapDarkMode,
      builder: (context, dark, _) => _page(context, areas, saved, dark),
    );
  }

  Widget _page(BuildContext context, Map<String, TeamArea>? areas, TeamArea? saved, bool dark) {
    final base = Theme.of(context);
    final theme = !dark
        ? base
        : ThemeData(
            brightness: Brightness.dark,
            colorScheme: ColorScheme.fromSeed(
              seedColor: MapPalette.blue,
              brightness: Brightness.dark,
              surface: MapPalette.surface,
            ),
            scaffoldBackgroundColor: MapPalette.bg,
            fontFamily: base.textTheme.bodyMedium?.fontFamily,
          );
    return Theme(
      data: theme,
      child: Directionality(
        textDirection: TextDirection.rtl,
        child: PopScope(
          canPop: !_dirty,
          onPopInvokedWithResult: (did, _) async {
            if (did) return;
            final nav = Navigator.of(context);
            if (await _confirmDiscard()) {
              _dirty = false;
              nav.pop();
            }
          },
          child: Scaffold(
            appBar: AppBar(
              backgroundColor: dark ? MapPalette.surface : attGreen,
              foregroundColor: Colors.white,
              centerTitle: true,
              title: const Text('ناوچەی کاری تیمەکان', style: TextStyle(fontWeight: FontWeight.w900)),
              actions: [
                IconButton(
                  tooltip: dark ? 'نەخشەی ڕووناک' : 'نەخشەی تاریک',
                  onPressed: () => mapDarkMode.value = !dark,
                  icon: Icon(dark ? Icons.light_mode_rounded : Icons.dark_mode_rounded),
                ),
              ],
            ),
            body: _error
                ? attErrorView('نەتوانرا بار بکرێت', _load)
                : areas == null
                ? const Center(child: CircularProgressIndicator())
                : Column(
                    children: [
                      Padding(
                        padding: const EdgeInsets.fromLTRB(12, 10, 12, 4),
                        child: Wrap(
                          spacing: 8,
                          runSpacing: 6,
                          children: [
                            for (final t in widget.teams)
                              ChoiceChip(
                                avatar: Icon(
                                  areas.containsKey(t.key) ? Icons.check_circle_rounded : Icons.radio_button_unchecked,
                                  size: 18,
                                  color: _color(t.key),
                                ),
                                label: Text(t.name),
                                selected: _team == t.key,
                                onSelected: (_) async {
                                  if (_team == t.key || !await _confirmDiscard()) return;
                                  setState(() => _pickTeam(t.key));
                                },
                              ),
                          ],
                        ),
                      ),
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
                        child: Row(
                          children: [
                            Icon(Icons.touch_app_rounded, size: 18, color: theme.hintColor),
                            const SizedBox(width: 6),
                            Expanded(
                              child: Text(
                                _points.isEmpty
                                    ? 'لەسەر نەخشەکە کلیک بکە بۆ دانانی خاڵەکانی سنوور، بە ڕیز بە دەوری ناوچەکەدا'
                                    : '${_points.length} خاڵ${_points.length < 3 ? ' — لانیکەم ٣ خاڵ پێویستە' : ' • ${formatKm2(areaKm2(_points))}'}'
                                          '${_dirty
                                              ? ' • پاشەکەوت نەکراوە'
                                              : saved?.updatedBy.isNotEmpty == true
                                              ? ' • دانرا لەلایەن ${saved!.updatedBy}'
                                              : ''}',
                                style: TextStyle(fontSize: 12.5, color: theme.hintColor),
                              ),
                            ),
                          ],
                        ),
                      ),
                      Expanded(
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 12),
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(22),
                            child: widget.showMap ? _map(areas, dark) : const ColoredBox(color: Color(0xFFE5E7EB)),
                          ),
                        ),
                      ),
                      SafeArea(
                        top: false,
                        child: Padding(
                          padding: const EdgeInsets.fromLTRB(12, 8, 12, 10),
                          child: Row(
                            children: [
                              IconButton.outlined(
                                tooltip: 'لابردنی دوایین خاڵ',
                                onPressed: _points.isEmpty || _saving
                                    ? null
                                    : () => setState(() {
                                        _points.removeLast();
                                        _dirty = true;
                                      }),
                                icon: const Icon(Icons.undo_rounded),
                              ),
                              const SizedBox(width: 6),
                              IconButton.outlined(
                                tooltip: 'پاککردنەوەی هەموو خاڵەکان',
                                onPressed: _points.isEmpty || _saving
                                    ? null
                                    : () => setState(() {
                                        _points = [];
                                        _dirty = true;
                                      }),
                                icon: const Icon(Icons.layers_clear_rounded),
                              ),
                              if (saved != null) ...[
                                const SizedBox(width: 6),
                                IconButton.outlined(
                                  tooltip: 'سڕینەوەی ناوچەکە',
                                  color: attRed,
                                  onPressed: _saving ? null : _delete,
                                  icon: const Icon(Icons.delete_outline_rounded),
                                ),
                              ],
                              const SizedBox(width: 10),
                              Expanded(
                                child: FilledButton.icon(
                                  style: FilledButton.styleFrom(
                                    backgroundColor: attGreen,
                                    minimumSize: const Size.fromHeight(46),
                                  ),
                                  onPressed: !_dirty || _saving || _points.length < 3 ? null : _save,
                                  icon: _saving
                                      ? const SizedBox(
                                          width: 18,
                                          height: 18,
                                          child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                                        )
                                      : const Icon(Icons.save_rounded),
                                  label: const Text('پاشەکەوتکردن', style: TextStyle(fontWeight: FontWeight.w800)),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
          ),
        ),
      ),
    );
  }

  Widget _map(Map<String, TeamArea> areas, bool dark) {
    final team = _team;
    final c = team == null ? attGreen : _color(team);
    final fit = _points.length > 1 ? _points : [for (final a in areas.values) ...a.points];
    final others = [
      for (final a in areas.values)
        if (a.team != team && a.points.length >= 3) a,
    ];
    String name(String k) => widget.teams.where((t) => t.key == k).firstOrNull?.name ?? k;
    return Stack(
      children: [
        Positioned.fill(
          child: mapWithNotice(
            FlutterMap(
              key: ValueKey(team),
              mapController: _ctrl,
              options: MapOptions(
                backgroundColor: mapBackground(dark),
                initialCameraFit: fit.length > 1
                    ? CameraFit.coordinates(coordinates: fit, padding: const EdgeInsets.all(40), maxZoom: 17)
                    : null,
                initialCenter: kalarCenter,
                initialZoom: 14,
                onTap: team == null || _saving
                    ? null
                    : (_, p) => setState(() {
                        _points.add(p);
                        _dirty = true;
                      }),
              ),
              children: [
                osmTiles(dark: dark),
                PolygonLayer(
                  polygons: [
                    // ناوچەی تیمەکانی تر بە کاڵی
                    for (final a in others) areaPolygon(a.points, _color(a.team), dimmed: true),
                    if (_points.length >= 3) areaPolygon(_points, c, selected: true),
                  ],
                ),
                if (_points.length == 2)
                  PolylineLayer(
                    polylines: [Polyline(points: _points, color: c, strokeWidth: 3)],
                  ),
                // ناوی ناوچەکان وەک حەب (وەک نەخشەی گەڕەکەکان)
                MarkerLayer(
                  markers: [
                    for (final a in others)
                      Marker(
                        point: areaLabelPoint(a.points),
                        width: 160,
                        height: 40,
                        child: IgnorePointer(child: AreaLabel(name(a.team), _color(a.team), dimmed: true)),
                      ),
                    if (team != null && _points.length >= 3)
                      Marker(
                        point: areaLabelPoint(_points),
                        width: 160,
                        height: 40,
                        child: IgnorePointer(child: AreaLabel(name(team), c, selected: true)),
                      ),
                  ],
                ),
                MarkerLayer(
                  markers: [
                    for (var i = 0; i < _points.length; i++)
                      Marker(
                        point: _points[i],
                        width: 22,
                        height: 22,
                        child: Container(
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            color: i == _points.length - 1 ? c : Colors.white,
                            shape: BoxShape.circle,
                            border: Border.all(color: c, width: 2.5),
                          ),
                          child: Text(
                            '${i + 1}',
                            style: TextStyle(
                              fontSize: 10,
                              fontWeight: FontWeight.w900,
                              color: i == _points.length - 1 ? Colors.white : c,
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ],
            ),
          ),
        ),
        Positioned(
          left: 12,
          bottom: 12,
          child: MapZoomButtons(controller: _ctrl, dark: dark),
        ),
        if (fit.length > 1)
          Positioned(
            right: 12,
            bottom: 12,
            child: MapRoundButton(
              icon: Icons.zoom_out_map_rounded,
              tooltip: 'هەموو ناوچەکان',
              color: MapPalette.pink,
              dark: dark,
              onTap: () {
                try {
                  _ctrl.fitCamera(
                    CameraFit.coordinates(coordinates: fit, padding: const EdgeInsets.all(40), maxZoom: 17),
                  );
                } catch (_) {}
              },
            ),
          ),
      ],
    );
  }
}
