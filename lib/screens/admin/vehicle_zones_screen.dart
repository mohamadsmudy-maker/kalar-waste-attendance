// lib/screens/admin/vehicle_zones_screen.dart
//
// 🚛🏘️ گەڕەکی ئۆتۆمبێلەکان: کام ئۆتۆمبێل لە کام گەڕەک و لە کام شەفت کار دەکات.
// لیست و نەخشە لە یەک پەڕەدان. کۆمپیوتەر: ئۆتۆمبێلێک هەڵبژێرە و لەسەر نەخشەکە دەست لە گەڕەکەکان بدە،
// یەکسەر پاشەکەوت دەبن و پەڕەکە ناگۆڕێت. مۆبایل: هەمان شت لە پەنجەرەیەکدا.
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

import '../../services/attendance_service.dart';
import '../../services/neighborhood_service.dart';
import '../../services/ops_service.dart';
import '../../services/vehicle_zones.dart';
import '../../theme.dart';
import '../../widgets/pro_frame.dart';
import '../../widgets/app_window.dart';
import '../../widgets/pro_map.dart';
import '../../widgets/pro_ui.dart';
import '../attendance_widgets.dart';
import '../tracking_screen.dart' show MapTilesNotice, kalarCenter, mapWithNotice, osmTiles, pickMapStyle, mapStyle, mapStyleIcon, MapStyle;
import 'vehicle_coverage_screen.dart';

/// گەڕەکی بێ ئۆتۆمبێل لەسەر نەخشە
const _none = Color(0xFFDDE3E0);

class VehicleZonesScreen extends StatefulWidget {
  const VehicleZonesScreen({
    super.key,
    this.isAdmin = true,
    this.focusVehicleId,
    this.vehicles,
    this.shifts,
    this.zones,
    this.hoods,
  });

  final bool isAdmin;

  /// ئۆتۆمبێلێک لە سەرەتاوە دیاری بکرێت
  final int? focusVehicleId;

  /// بۆ تاقیکردنەوە: لەبری Supabase
  final List<Vehicle>? vehicles;
  final List<AttShift>? shifts;
  final List<VehicleZone>? zones;
  final List<Neighborhood>? hoods;

  @override
  State<VehicleZonesScreen> createState() => _VehicleZonesScreenState();
}

class _VehicleZonesScreenState extends State<VehicleZonesScreen> {
  List<Vehicle> _vehicles = const [];
  List<AttShift> _shifts = const [];
  List<VehicleZone> _zones = const [];
  List<Neighborhood> _hoods = const [];
  bool _loading = true;
  bool _error = false;

  /// null = هەموو شەفتەکان
  String? _shift;
  int? _focus;

  /// ئەو گەڕەکەی زانیارییەکانی کراوەتەوە
  String? _selHood;

  /// کۆمپیوتەر: ئەو ئۆتۆمبێلەی ئێستا گەڕەکەکانی لەسەر نەخشە دیاری دەکرێن
  int? _edit;
  String _editShift = '';

  /// لیست: ئۆتۆمبێلەکان، یان ئەو گەڕەکانەی هیچ ئۆتۆمبێلێکیان نییە
  bool _free = false;
  String _q = '';
  final _ctrl = MapController();
  final _hit = LayerHitNotifier<String>(null);

  @override
  void initState() {
    super.initState();
    _focus = widget.focusVehicleId;
    _load();
  }

  bool get _preview => widget.vehicles != null;

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = false;
    });
    try {
      if (_preview) {
        _vehicles = widget.vehicles!;
        _shifts = widget.shifts ?? const [];
        _zones = widget.zones ?? const [];
        _hoods = widget.hoods ?? await NeighborhoodService.load();
      } else {
        final r = await Future.wait([
          VehicleService.vehicles(activeOnly: true),
          AttendanceService.shifts(),
          VehicleZoneService.all(),
          NeighborhoodService.load(),
        ]);
        _vehicles = r[0] as List<Vehicle>;
        _shifts = r[1] as List<AttShift>;
        _zones = r[2] as List<VehicleZone>;
        _hoods = r[3] as List<Neighborhood>;
      }
    } catch (_) {
      _error = true;
    }
    if (mounted) setState(() => _loading = false);
  }

  Vehicle? _v(int id) {
    for (final v in _vehicles) {
      if (v.id == id) return v;
    }
    return null;
  }

  String _shiftName(String key) {
    for (final s in _shifts) {
      if (s.key == key) return s.name.replaceFirst('شەفتی ', '');
    }
    return key;
  }

  Iterable<VehicleZone> get _shown => _zones.where((z) => _shift == null || z.shift == _shift);

  /// ئۆتۆمبێلەکانی هەر گەڕەکێک (بەپێی فلتەری شەفت)
  Map<String, List<VehicleZone>> get _byHood {
    final m = <String, List<VehicleZone>>{};
    for (final z in _shown) {
      if (_v(z.vehicleId) == null) continue;
      (m[z.hood] ??= []).add(z);
    }
    return m;
  }

  Neighborhood? _hood(String? name) {
    for (final h in _hoods) {
      if (h.name == name) return h;
    }
    return null;
  }

  // ── گۆڕانکاری ──
  Future<void> _toggle(int vehicleId, String shift, String hood, bool on) async {
    final before = _zones;
    setState(() {
      _zones = [
        for (final z in _zones)
          if (!(z.vehicleId == vehicleId && z.shift == shift && z.hood == hood)) z,
        if (on) VehicleZone(vehicleId, shift, hood),
      ];
    });
    if (_preview) return;
    try {
      await VehicleZoneService.toggle(vehicleId, shift, hood, on);
    } catch (_) {
      if (!mounted) return;
      setState(() => _zones = before);
      attSnack(context, 'پاشەکەوت نەکرا — ئینتەرنێت بپشکنە', ok: false);
    }
  }

  Future<void> _editVehicle(Vehicle v) async {
    final res = await showVehicleZoneEditor(context,
        vehicle: v, shifts: _shifts, hoods: _hoods, zones: [for (final z in _zones) if (z.vehicleId == v.id) z]);
    if (res == null) return;
    final before = _zones;
    setState(() {
      _zones = [
        for (final z in _zones) if (z.vehicleId != v.id) z,
        for (final e in res.entries)
          for (final h in e.value) VehicleZone(v.id, e.key, h),
      ];
    });
    if (_preview) return;
    try {
      for (final e in res.entries) {
        await VehicleZoneService.setVehicleShift(v.id, e.key, e.value);
      }
      if (mounted) attSnack(context, 'گەڕەکەکانی ئۆتۆمبێلی ${v.name} پاشەکەوت کران');
    } catch (_) {
      if (!mounted) return;
      setState(() => _zones = before);
      attSnack(context, 'پاشەکەوت نەکرا — ئینتەرنێت بپشکنە', ok: false);
    }
  }

  // ── گەڕەکێک: کام ئۆتۆمبێل لە کام شەفت ──
  List<VehicleZone> _inHood(String hood) => [for (final z in _zones) if (z.hood == hood && _v(z.vehicleId) != null) z];

  String _hoodLine(Neighborhood h) {
    final n = {for (final z in _inHood(h.name)) z.vehicleId}.length;
    return n == 0 ? 'هیچ ئۆتۆمبێلێک بۆ ئەم گەڕەکە دیاری نەکراوە' : '$n ئۆتۆمبێل • ${h.areaKm2.toStringAsFixed(2)} کم چوارگۆشە';
  }

  /// بۆ هەر شەفتێک: ئۆتۆمبێلەکانی گەڕەکەکە و زیادکردن. لە پەیجی مۆبایل و پانێڵی کۆمپیوتەردا یەکە.
  List<Widget> _hoodShifts(BuildContext ctx, Neighborhood h, VoidCallback changed) {
    final mine = _inHood(h.name);
    return [
      for (final s in _shifts) ...[
        AttSheetFrame.label(s.name,
            trailing: !widget.isAdmin
                ? null
                : TextButton.icon(
                    key: Key('hood-add-${s.key}'),
                    onPressed: () async {
                      final v = await _pickVehicle(ctx, exclude: {for (final z in mine) if (z.shift == s.key) z.vehicleId});
                      if (v == null) return;
                      await _toggle(v.id, s.key, h.name, true);
                      changed();
                    },
                    icon: const Icon(Icons.add_rounded, size: 18),
                    label: const Text('ئۆتۆمبێل'),
                  )),
        if (!mine.any((z) => z.shift == s.key))
          Text('بێ ئۆتۆمبێل', style: TextStyle(color: AppColors.muted, fontSize: AppText.sm))
        else
          Wrap(spacing: 8, runSpacing: 8, children: [
            for (final z in mine)
              if (z.shift == s.key)
                _VehicleChip(
                  vehicle: _v(z.vehicleId)!,
                  onDelete: !widget.isAdmin
                      ? null
                      : () async {
                          await _toggle(z.vehicleId, z.shift, z.hood, false);
                          changed();
                        },
                ),
          ]),
      ],
    ];
  }

  Future<void> _openHood(Neighborhood h) async {
    setState(() => _selHood = h.name);
    if (ProMapSplit.wide(context)) return;
    await showAppPage(
      context,
      (ctx) => StatefulBuilder(
        builder: (ctx, setSheet) => AttSheetFrame(
          title: h.name,
          subtitle: _hoodLine(h),
          icon: Icons.location_city_rounded,
          accent: AppColors.brand,
          children: _hoodShifts(ctx, h, () => setSheet(() {})),
        ),
      ),
    );
    if (mounted) setState(() => _selHood = null);
  }

  void _startEdit(Vehicle v) {
    if (!ProMapSplit.wide(context)) {
      _editVehicle(v);
      return;
    }
    setState(() {
      _edit = _focus = v.id;
      _selHood = null;
      _q = '';
      _editShift = _shift ?? _zones.where((z) => z.vehicleId == v.id).map((z) => z.shift).firstOrNull ?? _shifts.firstOrNull?.key ?? '';
    });
    _fitVehicle(v.id);
  }

  void _endEdit() => setState(() {
        _edit = _focus = null;
        _q = '';
      });

  bool _isOn(int vehicle, String shift, String hood) =>
      _zones.any((z) => z.vehicleId == vehicle && z.shift == shift && z.hood == hood);

  Future<Vehicle?> _pickVehicle(BuildContext ctx, {Set<int> exclude = const {}}) => attPickSheet<Vehicle>(
        ctx,
        title: 'کام ئۆتۆمبێل؟',
        icon: Icons.local_shipping_rounded,
        options: [
          for (final v in _vehicles)
            if (!exclude.contains(v.id)) (v, 'ئۆتۆمبێلی ${v.name}', v.driverName),
        ],
      );

  // ── نەخشە ──
  void _tapMap() {
    final name = _hit.value?.hitValues.firstOrNull;
    final h = _hood(name);
    if (h != null) _tapHood(h);
  }

  void _tapHood(Neighborhood h) {
    final id = _edit;
    if (id == null) {
      _openHood(h);
    } else if (_editShift.isNotEmpty) {
      _toggle(id, _editShift, h.name, !_isOn(id, _editShift, h.name));
    }
  }

  Widget _map() {
    final by = _byHood;
    final edit = _edit;
    // گەڕەکە دیارەکان: هی ئەو ئۆتۆمبێلەی هەڵبژێردراوە (لە کاتی دیاریکردندا تەنها شەفتەکەی)
    bool mine(Neighborhood h) => edit != null
        ? _isOn(edit, _editShift, h.name)
        : _focus == null
            ? by.containsKey(h.name)
            : (by[h.name] ?? const []).any((z) => z.vehicleId == _focus);
    Color? color(Neighborhood h) => !mine(h)
        ? null
        : Color(vehicleZoneColor(edit ?? _focus ?? by[h.name]!.first.vehicleId));
    // ژمارەی ئۆتۆمبێلەکانی گەڕەکەکە (شەفتەکان لە لیستەکەدا نووسراون)
    String names(Neighborhood h) {
      final l = {
        for (final z in edit == null ? by[h.name] ?? const <VehicleZone>[] : _inHood(h.name).where((z) => z.shift == _editShift))
          _v(z.vehicleId)!.name,
      };
      return l.length <= 3 ? l.join('، ') : '${l.take(3).join('، ')} +${l.length - 3}';
    }

    final order = [..._hoods]..sort((a, b) {
        int rank(Neighborhood h) => h.name == _selHood ? 0 : mine(h) ? 1 : by.containsKey(h.name) ? 2 : 3;
        return rank(a).compareTo(rank(b));
      });
    return FlutterMap(
      mapController: _ctrl,
      options: MapOptions(initialCenter: kalarCenter, initialZoom: 14, backgroundColor: AppColors.wash),
      children: [
        osmTiles(),
        MouseRegion(
          hitTestBehavior: HitTestBehavior.deferToChild,
          cursor: SystemMouseCursors.click,
          child: GestureDetector(
            onTap: _tapMap,
            child: PolygonLayer<String>(hitNotifier: _hit, polygons: [
              for (final h in order.reversed)
                Polygon<String>(
                  points: h.points,
                  hitValue: h.name,
                  color: (color(h) ?? _none).withValues(alpha: h.name == _selHood ? .45 : (mine(h) ? .34 : .05)),
                  borderColor: h.name == _selHood ? Colors.white : (color(h) ?? _none).withValues(alpha: mine(h) ? 1 : .55),
                  borderStrokeWidth: h.name == _selHood ? 3.5 : (mine(h) ? 2.6 : 1.1),
                ),
            ]),
          ),
        ),
        ProLabelLayer([
          for (final h in order)
            ProLabel(h.center, h.name,
                color: color(h) ?? (h.name == _selHood ? AppColors.brand : null),
                sub: mine(h) || (edit != null && names(h).isNotEmpty) ? names(h) : null,
                strong: h.name == _selHood,
                onTap: () => _tapHood(h)),
        ]),
      ],
    );
  }

  void _fitVehicle(int id) {
    final pts = <LatLng>[
      for (final z in _shown)
        if (z.vehicleId == id) ...?_hood(z.hood)?.points,
    ];
    if (pts.length < 3) return;
    _fit(pts, 15);
  }

  void _fit(List<LatLng> pts, double maxZoom) {
    final wide = ProMapSplit.wide(context);
    _ctrl.fitCamera(CameraFit.coordinates(
        coordinates: pts, padding: wide ? const EdgeInsets.all(70) : const EdgeInsets.fromLTRB(40, 40, 40, 340), maxZoom: maxZoom));
  }

  @override
  Widget build(BuildContext context) {
    final wide = ProMapSplit.wide(context);
    return Scaffold(
      backgroundColor: AppColors.paper,
      appBar: ProBar(title: const ProBarTitle('گەڕەکی ئۆتۆمبێلەکان')),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _error
              ? attErrorView('بار نەکرا', _load)
              : ProMapSplit(
                  map: Stack(children: [
                    Positioned.fill(child: mapWithNotice(controls: false, _map())),
                    if (_edit != null)
                      const Positioned(
                        top: 12,
                        left: 12,
                        right: 12,
                        child: Center(child: _MapHint('دەست لە گەڕەکێک بدە بۆ زیادکردن یان لابردن')),
                      ),
                    const Positioned(top: 4, left: 12, right: 12, child: Center(child: MapTilesNotice())),
                    PositionedDirectional(
                      end: 12,
                      top: wide ? null : 12,
                      bottom: wide ? 26 : null,
                      child: ValueListenableBuilder<MapStyle>(
                        valueListenable: mapStyle,
                        builder: (_, st, _) => ProMapTools([
                          (const Key('zones-style'), mapStyleIcon(st), 'جۆری نەخشە', () => pickMapStyle(context)),
                          (
                            const Key('zones-fit'),
                            Icons.center_focus_strong_rounded,
                            'هەموو شارەکە',
                            () => _ctrl.move(kalarCenter, wide ? 14 : 13.2)
                          ),
                        ]),
                      ),
                    ),
                  ]),
                  panel: (ctx, sc) {
                    final v = _edit == null ? null : _v(_edit!);
                    if (wide && v != null) return _editPanel(v);
                    final h = _hood(_selHood);
                    if (wide && h != null) return _hoodPanel(ctx, h);
                    return _listPanel(sc);
                  },
                ),
    );
  }

  // ── لیست ──
  Widget _listPanel(ScrollController? sc) {
    final by = _byHood;
    final free = [for (final h in _hoods) if (!by.containsKey(h.name)) h]..sort((a, b) => a.name.compareTo(b.name));
    final covered = _hoods.length - free.length;
    final used = {for (final z in _shown) if (_v(z.vehicleId) != null) z.vehicleId};
    final q = _q.trim();
    final vehicles = [
      for (final v in _vehicles)
        if (q.isEmpty || '${v.name} ${v.driverName ?? ''}'.contains(q) || _zones.any((z) => z.vehicleId == v.id && z.hood.contains(q))) v,
    ]..sort((a, b) {
        final c = (used.contains(b.id) ? 1 : 0) - (used.contains(a.id) ? 1 : 0);
        return c != 0 ? c : a.name.compareTo(b.name);
      });
    final hoods = [for (final h in free) if (q.isEmpty || h.name.contains(q)) h];
    return ListView(controller: sc, padding: const EdgeInsets.fromLTRB(14, 0, 14, 28), children: [
      const ProSheetHandle(),
      const SizedBox(height: 14),
      SegmentedButton<String?>(
        showSelectedIcon: false,
        style: const ButtonStyle(visualDensity: VisualDensity.compact),
        segments: [
          const ButtonSegment(value: null, label: Text('هەموو شەفتەکان', key: Key('zshift-all'), maxLines: 1)),
          for (final s in _shifts) ButtonSegment(value: s.key, label: Text(_shiftName(s.key), key: Key('zshift-${s.key}'), maxLines: 1)),
        ],
        selected: {_shift},
        onSelectionChanged: (x) => setState(() => _shift = x.first),
      ),
      const SizedBox(height: 12),
      ProGrid(minWidth: 130, maxCols: 2, minCols: 2, children: [
        ProStat(
          inkKey: const Key('zones-tab-vehicles'),
          icon: Icons.local_shipping_rounded,
          label: 'گەڕەکیان هەیە',
          value: '${used.length}',
          unit: 'لە ${_vehicles.length}',
          selected: !_free,
          onTap: () => setState(() => _free = false),
        ),
        ProStat(
          inkKey: const Key('zones-tab-free'),
          icon: Icons.wrong_location_rounded,
          label: 'بێ ئۆتۆمبێل',
          value: '${free.length}',
          unit: 'لە ${_hoods.length} گەڕەک',
          color: AppColors.hiVisText,
          quiet: free.isEmpty,
          selected: _free,
          onTap: () => setState(() => _free = true),
        ),
      ]),
      const SizedBox(height: 10),
      ProMeter(_hoods.isEmpty ? 0 : covered / _hoods.length),
      const SizedBox(height: 12),
      TextField(
        key: const Key('zones-search'),
        onChanged: (v) => setState(() => _q = v),
        decoration: InputDecoration(
          prefixIcon: const Icon(Icons.search_rounded),
          hintText: _free ? 'گەڕان بۆ گەڕەک…' : 'گەڕان: ئۆتۆمبێل، شۆفێر یان گەڕەک…',
        ),
      ),
      const SizedBox(height: 12),
      if (_free) ...[
        if (hoods.isEmpty) attEmptyView(Icons.task_alt_rounded, q.isEmpty ? 'هەموو گەڕەکەکان ئۆتۆمبێلیان هەیە' : 'هیچ گەڕەکێک نەدۆزرایەوە'),
        for (final h in hoods) _hoodRow(h),
      ] else ...[
        if (vehicles.isEmpty) attEmptyView(Icons.local_shipping_outlined, q.isEmpty ? 'هیچ ئۆتۆمبێلێک نییە' : 'هیچ شتێک نەدۆزرایەوە'),
        for (final v in vehicles) _vehicleRow(v),
      ],
    ]);
  }

  Widget _hoodRow(Neighborhood h) => Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: ProCard(
          inkKey: Key('zhood-${h.name}'),
          radius: AppRadius.lg,
          padding: const EdgeInsets.fromLTRB(12, 9, 10, 9),
          onTap: () {
            _fit(h.points, 15.5);
            _openHood(h);
          },
          child: Row(children: [
            ProIcon(Icons.location_city_rounded, color: AppColors.hiVisText, size: 36),
            const SizedBox(width: 12),
            Expanded(
              child: Text(h.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w800)),
            ),
            if (widget.isAdmin)
              Text('دیاری بکە', style: TextStyle(fontSize: AppText.sm, fontWeight: FontWeight.w800, color: AppColors.fg(AppColors.brand))),
            Icon(Icons.chevron_right_rounded, size: 20, color: AppColors.muted),
          ]),
        ),
      );

  Widget _vehicleRow(Vehicle v) {
    final c = Color(vehicleZoneColor(v.id));
    final mine = [for (final z in _zones) if (z.vehicleId == v.id) z];
    final focused = _focus == v.id;
    final wide = ProMapSplit.wide(context);
    void focus() {
      setState(() => _focus = focused ? null : v.id);
      if (!focused) _fitVehicle(v.id);
    }

    final number = ProVehicleBadge.isNumber(v.name);
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: ProCard(
        inkKey: Key('zveh-${v.id}'),
        radius: AppRadius.lg,
        accent: c,
        selected: focused,
        padding: const EdgeInsets.fromLTRB(4, 8, 10, 8),
        onTap: wide && widget.isAdmin ? () => _startEdit(v) : focus,
        child: Row(children: [
          ProVehicleBadge(v.name, color: mine.isEmpty ? AppColors.muted : c, width: 52, height: 42),
          const SizedBox(width: 11),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(
                number ? v.driverName ?? 'شۆفێری بۆ دانەنراوە' : [v.name, ?v.driverName].join(' • '),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontWeight: FontWeight.w800, height: 1.4),
              ),
              if (mine.isEmpty)
                Text('هێشتا گەڕەکی بۆ دیاری نەکراوە', style: TextStyle(fontSize: AppText.sm, color: AppColors.muted))
              else
                for (final s in _shifts)
                  if (mine.any((z) => z.shift == s.key))
                    Text.rich(
                      TextSpan(children: [
                        TextSpan(
                            text: '${_shiftName(s.key)}: ',
                            style: TextStyle(color: AppColors.ink, fontWeight: FontWeight.w800)),
                        TextSpan(text: [for (final z in mine) if (z.shift == s.key) z.hood].join('، ')),
                      ]),
                      style: TextStyle(color: AppColors.muted, fontSize: AppText.sm, height: 1.45),
                    ),
            ]),
          ),
          if (mine.isNotEmpty) _routeButton(v),
          if (widget.isAdmin)
            IconButton(
              key: Key('zedit-${v.id}'),
              tooltip: 'دیاریکردنی گەڕەک',
              visualDensity: VisualDensity.compact,
              onPressed: () => _startEdit(v),
              icon: Icon(Icons.edit_location_alt_rounded, size: 21, color: AppColors.fg(AppColors.brand)),
            ),
        ]),
      ),
    );
  }

  Widget _routeButton(Vehicle v) => IconButton(
        key: Key('zroute-${v.id}'),
        tooltip: 'ڕێڕەوی کۆڵانەکان',
        visualDensity: VisualDensity.compact,
        onPressed: () => Navigator.of(context)
            .push(MaterialPageRoute(builder: (_) => VehicleCoverageScreen(vehicle: v, shift: _shift, isAdmin: widget.isAdmin))),
        icon: Icon(Icons.alt_route_rounded, size: 21, color: AppColors.muted),
      );

  // ── کۆمپیوتەر: دیاریکردنی گەڕەکەکانی ئۆتۆمبێلێک لەسەر نەخشە ──
  Widget _panelHead(VoidCallback onBack, Widget child, [Widget? trailing]) => Container(
        padding: const EdgeInsetsDirectional.fromSTEB(4, 8, 8, 8),
        decoration: BoxDecoration(color: AppColors.surface, border: Border(bottom: BorderSide(color: AppColors.line))),
        child: Row(children: [
          IconButton(key: const Key('zones-back'), tooltip: 'گەڕانەوە بۆ لیست', onPressed: onBack, icon: const Icon(Icons.arrow_back_rounded)),
          Expanded(child: child),
          ?trailing,
        ]),
      );

  Widget _editPanel(Vehicle v) {
    final c = Color(vehicleZoneColor(v.id));
    final on = [for (final z in _zones) if (z.vehicleId == v.id && z.shift == _editShift) z.hood];
    int count(String shift) => _zones.where((z) => z.vehicleId == v.id && z.shift == shift).length;
    final rest = [for (final h in _hoods) if (!on.contains(h.name) && (_q.trim().isEmpty || h.name.contains(_q.trim()))) h.name]..sort();
    return Column(key: const Key('zones-edit'), crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      _panelHead(
        _endEdit,
        Row(children: [
          ProVehicleBadge(v.name, color: c, width: 52, height: 40),
          const SizedBox(width: 10),
          Expanded(
            child: Text(v.driverName ?? (ProVehicleBadge.isNumber(v.name) ? 'شۆفێری بۆ دانەنراوە' : v.name),
                maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w900)),
          ),
        ]),
        _routeButton(v),
      ),
      Expanded(
        child: ListView(padding: const EdgeInsets.fromLTRB(14, 14, 14, 20), children: [
          if (_shifts.length > 1) ...[
            SegmentedButton<String>(
              showSelectedIcon: false,
              style: const ButtonStyle(visualDensity: VisualDensity.compact),
              segments: [
                for (final s in _shifts)
                  ButtonSegment(
                      value: s.key,
                      label: Text(count(s.key) == 0 ? _shiftName(s.key) : '${_shiftName(s.key)} (${count(s.key)})',
                          key: Key('zed-shift-${s.key}'), maxLines: 1)),
              ],
              selected: {_editShift},
              onSelectionChanged: (x) => setState(() => _editShift = x.first),
            ),
            const SizedBox(height: 14),
          ],
          if (on.isEmpty)
            const ProHint('هێشتا هیچ گەڕەکێک بۆ ئەم شەفتە نییە. لەسەر نەخشەکە یان لێرە هەڵیبژێرە.')
          else ...[
            ProHeading('گەڕەکەکانی', count: on.length, color: c),
            const SizedBox(height: 8),
            Wrap(spacing: 6, runSpacing: 6, children: [
              for (final n in on)
                InputChip(
                  key: Key('zed-on-$n'),
                  materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  label: Text(n),
                  labelStyle: TextStyle(fontWeight: FontWeight.w800, color: AppColors.onTint(c)),
                  backgroundColor: c.withValues(alpha: .11),
                  side: BorderSide(color: c.withValues(alpha: .45)),
                  deleteIconColor: AppColors.onTint(c),
                  deleteButtonTooltipMessage: 'لابردن',
                  onPressed: () {
                    final h = _hood(n);
                    if (h != null) _fit(h.points, 15.5);
                  },
                  onDeleted: () => _toggle(v.id, _editShift, n, false),
                ),
            ]),
          ],
          const SizedBox(height: 18),
          TextField(
            key: const Key('zed-search'),
            onChanged: (x) => setState(() => _q = x),
            decoration: const InputDecoration(prefixIcon: Icon(Icons.search_rounded), hintText: 'گەڕان بۆ گەڕەک…'),
          ),
          const SizedBox(height: 10),
          Wrap(spacing: 6, runSpacing: 8, children: [
            for (final n in rest)
              ActionChip(
                key: Key('zed-hood-$n'),
                materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                avatar: Icon(Icons.add_rounded, size: 16, color: AppColors.muted),
                label: Text(n),
                onPressed: () => _toggle(v.id, _editShift, n, true),
              ),
          ]),
        ]),
      ),
      Container(
        padding: const EdgeInsets.fromLTRB(14, 10, 14, 12),
        decoration: BoxDecoration(color: AppColors.surface, border: Border(top: BorderSide(color: AppColors.line))),
        child: Row(children: [
          Expanded(
            child: Text('هەر گۆڕانێک یەکسەر پاشەکەوت دەبێت', style: TextStyle(fontSize: AppText.sm, color: AppColors.muted)),
          ),
          const SizedBox(width: 10),
          FilledButton(key: const Key('zones-done'), onPressed: _endEdit, child: const Text('تەواو')),
        ]),
      ),
    ]);
  }

  Widget _hoodPanel(BuildContext ctx, Neighborhood h) => Column(
        key: const Key('zones-hood'),
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _panelHead(
            () => setState(() => _selHood = null),
            Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(h.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w900, fontSize: AppText.lg)),
              Text(_hoodLine(h), style: TextStyle(fontSize: AppText.sm, color: AppColors.muted)),
            ]),
          ),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 20),
              children: _hoodShifts(ctx, h, () => setState(() {})),
            ),
          ),
        ],
      );
}

/// ڕێنماییەکی کورت لەسەر نەخشەکە
class _MapHint extends StatelessWidget {
  const _MapHint(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => IgnorePointer(
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 9),
          decoration: BoxDecoration(color: const Color(0xE60B3326), borderRadius: BorderRadius.circular(AppRadius.xl)),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            const Icon(Icons.touch_app_rounded, size: 18, color: AppColors.gold),
            const SizedBox(width: 8),
            Flexible(child: Text(text, style: const TextStyle(color: Colors.white, fontSize: AppText.sm, fontWeight: FontWeight.w800))),
          ]),
        ),
      );
}

class _VehicleChip extends StatelessWidget {
  const _VehicleChip({required this.vehicle, this.onDelete});

  final Vehicle vehicle;
  final VoidCallback? onDelete;

  @override
  Widget build(BuildContext context) {
    final c = Color(vehicleZoneColor(vehicle.id));
    return InputChip(
      avatar: CircleAvatar(backgroundColor: c, child: const Icon(Icons.local_shipping_rounded, size: 14, color: Colors.white)),
      label: Text(vehicle.driverName == null ? vehicle.name : '${vehicle.name} • ${vehicle.driverName}',
          style: const TextStyle(fontWeight: FontWeight.w800)),
      side: BorderSide(color: c.withValues(alpha: .5)),
      backgroundColor: c.withValues(alpha: .08),
      onDeleted: onDelete,
      deleteIcon: const Icon(Icons.close_rounded, size: 18),
    );
  }
}

/// دیاریکردنی گەڕەکەکانی ئۆتۆمبێلێک بۆ هەر شەفتێک
/// ئەنجام: shift → گەڕەکەکان (null = پاشگەزبوونەوە)
Future<Map<String, Set<String>>?> showVehicleZoneEditor(
  BuildContext context, {
  required Vehicle vehicle,
  required List<AttShift> shifts,
  required List<Neighborhood> hoods,
  required List<VehicleZone> zones,
}) =>
    showAttSheet<Map<String, Set<String>>>(
      context,
      (_) => _ZoneEditor(vehicle: vehicle, shifts: shifts, hoods: hoods, zones: zones),
    );

class _ZoneEditor extends StatefulWidget {
  const _ZoneEditor({required this.vehicle, required this.shifts, required this.hoods, required this.zones});

  final Vehicle vehicle;
  final List<AttShift> shifts;
  final List<Neighborhood> hoods;
  final List<VehicleZone> zones;

  @override
  State<_ZoneEditor> createState() => _ZoneEditorState();
}

class _ZoneEditorState extends State<_ZoneEditor> {
  late final Map<String, Set<String>> _sel = {
    for (final s in widget.shifts) s.key: {for (final z in widget.zones) if (z.shift == s.key) z.hood},
  };
  late String _shift = widget.shifts.isEmpty ? '' : widget.shifts.first.key;
  String _q = '';

  @override
  Widget build(BuildContext context) {
    final c = Color(vehicleZoneColor(widget.vehicle.id));
    final names = [for (final h in widget.hoods) h.name]..sort();
    final shown = names.where((n) => _q.isEmpty || n.contains(_q)).toList();
    final cur = _sel[_shift] ?? <String>{};
    return AttSheetFrame(
      title: 'گەڕەکەکانی ئۆتۆمبێلی ${widget.vehicle.name}',
      subtitle: widget.vehicle.driverName == null ? 'لە هەر شەفتێک کام گەڕەک؟' : 'شۆفێر: ${widget.vehicle.driverName}',
      icon: Icons.edit_location_alt_rounded,
      accent: c,
      button: attSheetButton(
        key: const Key('zone-save'),
        label: 'پاشەکەوتکردن',
        icon: Icons.check_rounded,
        color: c,
        onPressed: () => Navigator.pop(context, _sel),
      ),
      children: [
        // شەفت
        Wrap(spacing: 8, children: [
          for (final s in widget.shifts)
            ChoiceChip(
              key: Key('zed-shift-${s.key}'),
              label: Text('${s.name} (${_sel[s.key]?.length ?? 0})'),
              selected: _shift == s.key,
              selectedColor: c.withValues(alpha: .18),
              labelStyle: TextStyle(fontWeight: FontWeight.w700, color: AppColors.ink),
              checkmarkColor: AppColors.ink,
              onSelected: (_) => setState(() => _shift = s.key),
            ),
        ]),
        if (cur.isNotEmpty) ...[
          AttSheetFrame.label('هەڵبژێردراو (${cur.length})',
              trailing: TextButton(onPressed: () => setState(cur.clear), child: const Text('لابردنی هەموو'))),
          Wrap(spacing: 6, runSpacing: 6, children: [
            for (final n in cur)
              InputChip(
                label: Text(n, style: const TextStyle(fontWeight: FontWeight.w800)),
                backgroundColor: c.withValues(alpha: .1),
                side: BorderSide(color: c.withValues(alpha: .5)),
                onDeleted: () => setState(() => cur.remove(n)),
              ),
          ]),
        ],
        AttSheetFrame.label('گەڕەکەکان'),
        TextField(
          key: const Key('zed-search'),
          onChanged: (v) => setState(() => _q = v.trim()),
          decoration: const InputDecoration(isDense: true, prefixIcon: Icon(Icons.search_rounded), hintText: 'گەڕان بۆ گەڕەک…'),
        ),
        const SizedBox(height: 8),
        Wrap(spacing: 6, runSpacing: 6, children: [
          for (final n in shown)
            FilterChip(
              key: Key('zed-hood-$n'),
              label: Text(n),
              selected: cur.contains(n),
              selectedColor: c.withValues(alpha: .2),
              labelStyle: TextStyle(fontWeight: FontWeight.w600, color: AppColors.ink),
              checkmarkColor: AppColors.ink,
              onSelected: (on) => setState(() {
                _sel[_shift] ??= <String>{};
                on ? _sel[_shift]!.add(n) : _sel[_shift]!.remove(n);
              }),
            ),
        ]),
      ],
    );
  }
}
