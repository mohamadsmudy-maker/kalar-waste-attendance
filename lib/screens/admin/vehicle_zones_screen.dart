// lib/screens/admin/vehicle_zones_screen.dart
//
// 🚛🏘️ گەڕەکی ئۆتۆمبێلەکان: کام ئۆتۆمبێل لە کام گەڕەک و لە کام شەفت کار دەکات.
// نەخشەی تاریک بە گەڕەکەکان؛ هەر گەڕەکێک ژمارەی ئۆتۆمبێلەکانی لەسەرە،
// گەڕەکی بێ ئۆتۆمبێل بە خۆڵەمێشی دەردەکەوێت. سەرپەرشتیار لە نەخشە یان لە لیستەوە دەیگۆڕێت.
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

import '../../services/attendance_service.dart';
import '../../services/neighborhood_service.dart';
import '../../services/ops_service.dart';
import '../../services/vehicle_zones.dart';
import '../../theme.dart';
import '../attendance_widgets.dart';
import 'vehicle_coverage_screen.dart';
import '../tracking_screen.dart' show MapTilesNotice, kalarCenter, mapWithNotice, osmTiles, pickMapStyle, mapStyle, mapStyleIcon, MapStyle;
import '../../widgets/app_window.dart';

Color get _ink => AppColors.fg(Color(0xFF1B2030));
const _panel = Color(0xFF232838);
const _soft = Color(0xFFB9C0D4);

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
  String? _selHood;
  final _ctrl = MapController();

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

  Color _hoodColor(String hood, Map<String, List<VehicleZone>> by) {
    final zs = by[hood];
    if (zs == null || zs.isEmpty) return const Color(0xFF6B7285);
    if (_focus != null) {
      return zs.any((z) => z.vehicleId == _focus) ? Color(vehicleZoneColor(_focus!)) : const Color(0xFF6B7285);
    }
    return Color(vehicleZoneColor(zs.first.vehicleId));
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

  // ── دەستلێدان لە گەڕەک ──
  Future<void> _hoodSheet(Neighborhood h) async {
    setState(() => _selHood = h.name);
    final c = Color(neighborhoodColor(h.name));
    await showAppPage(
      context,
      (ctx) => StatefulBuilder(builder: (ctx, setSheet) {
        final mine = [for (final z in _zones) if (z.hood == h.name && _v(z.vehicleId) != null) z];
        return AttSheetFrame(
          title: h.name,
          subtitle: mine.isEmpty ? 'هیچ ئۆتۆمبێلێک بۆ ئەم گەڕەکە دیاری نەکراوە' : '${{for (final z in mine) z.vehicleId}.length} ئۆتۆمبێل • ${h.areaKm2.toStringAsFixed(2)} کم چوارگۆشە',
          icon: Icons.location_city_rounded,
          accent: c,
          button: attSheetButton(
              label: 'داخستن', icon: Icons.check_rounded, color: c, onPressed: () => Navigator.pop(ctx)),
          children: [
            for (final s in _shifts) ...[
              AttSheetFrame.label(s.name,
                  trailing: !widget.isAdmin
                      ? null
                      : TextButton.icon(
                          key: Key('hood-add-${s.key}'),
                          onPressed: () async {
                            final v = await _pickVehicle(ctx,
                                exclude: {for (final z in mine) if (z.shift == s.key) z.vehicleId});
                            if (v == null) return;
                            await _toggle(v.id, s.key, h.name, true);
                            setSheet(() {});
                          },
                          icon: const Icon(Icons.add_rounded, size: 18),
                          label: const Text('ئۆتۆمبێل'),
                        )),
              Builder(builder: (_) {
                final list = [for (final z in mine) if (z.shift == s.key) z];
                if (list.isEmpty) {
                  return Padding(
                    padding: EdgeInsets.only(bottom: 4),
                    child: Text('— بێ ئۆتۆمبێل', style: TextStyle(color: AppColors.muted)),
                  );
                }
                return Wrap(spacing: 8, runSpacing: 8, children: [
                  for (final z in list)
                    _VehicleChip(
                      vehicle: _v(z.vehicleId)!,
                      onDelete: !widget.isAdmin
                          ? null
                          : () async {
                              await _toggle(z.vehicleId, z.shift, z.hood, false);
                              setSheet(() {});
                            },
                    ),
                ]);
              }),
            ],
          ],
        );
      }),
    );
    if (mounted) setState(() => _selHood = null);
  }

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
  Widget _map(Map<String, List<VehicleZone>> by) {
    final focusHoods = _focus == null ? const <String>{} : {for (final z in _shown) if (z.vehicleId == _focus) z.hood};
    return FlutterMap(
      mapController: _ctrl,
      options: MapOptions(initialCenter: kalarCenter, initialZoom: 14, backgroundColor: _ink),
      children: [
        osmTiles(),
        PolygonLayer(polygons: [
          for (final h in _hoods) _polygon(h, by, focusHoods),
        ]),
        MarkerLayer(markers: [
          for (final h in _hoods)
            Marker(
              point: h.center,
              width: 150,
              height: 52,
              child: _ZoneLabel(
                hood: h.name,
                color: _hoodColor(h.name, by),
                vehicles: [
                  for (final z in by[h.name] ?? const <VehicleZone>[])
                    if (_v(z.vehicleId) != null) (_v(z.vehicleId)!.name, Color(vehicleZoneColor(z.vehicleId)), _shift == null ? _shiftName(z.shift) : null),
                ],
                dim: _focus != null && !focusHoods.contains(h.name),
                onTap: () => _hoodSheet(h),
              ),
            ),
        ]),
      ],
    );
  }

  Polygon _polygon(Neighborhood h, Map<String, List<VehicleZone>> by, Set<String> focusHoods) {
    final c = _hoodColor(h.name, by);
    final covered = by.containsKey(h.name);
    final hi = h.name == _selHood || focusHoods.contains(h.name);
    return Polygon(
      points: h.points,
      color: c.withValues(alpha: hi ? .42 : (covered ? .16 : .05)),
      borderColor: c.withValues(alpha: covered ? .95 : .45),
      borderStrokeWidth: hi ? 4 : (covered ? 2.2 : 1.2),
    );
  }

  void _fitVehicle(int id) {
    final pts = <LatLng>[
      for (final z in _shown)
        if (z.vehicleId == id)
          for (final h in _hoods)
            if (h.name == z.hood) ...h.points,
    ];
    if (pts.length < 3) return;
    _ctrl.fitCamera(CameraFit.coordinates(coordinates: pts, padding: const EdgeInsets.fromLTRB(40, 150, 40, 260), maxZoom: 16));
  }

  @override
  Widget build(BuildContext context) {
    final by = _byHood;
    final covered = _hoods.where((h) => by.containsKey(h.name)).length;
    final used = {for (final z in _shown) z.vehicleId}.where((id) => _v(id) != null).length;
    return Scaffold(
      backgroundColor: _ink,
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _error
              ? attErrorView('بار نەکرا', _load)
              : Stack(children: [
                  Positioned.fill(child: mapWithNotice(controls: false, _map(by))),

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
                          Container(
                            height: 54,
                            decoration: BoxDecoration(
                              color: _panel,
                              borderRadius: BorderRadius.circular(AppRadius.lg),
                              boxShadow: const [BoxShadow(color: Color(0x66000000), blurRadius: 12, offset: Offset(0, 4))],
                            ),
                            child: Row(children: [
                              IconButton(tooltip: 'گەڕانەوە', 
                                onPressed: () => Navigator.maybePop(context),
                                icon: const Icon(Icons.arrow_back_rounded, color: Colors.white),
                              ),
                              const Icon(Icons.local_shipping_rounded, color: Color(0xFF7FD8B0)),
                              const SizedBox(width: 8),
                              const Expanded(
                                child: Text('گەڕەکی ئۆتۆمبێلەکان',
                                    style: TextStyle(color: Colors.white, fontSize: AppText.xl, fontWeight: FontWeight.w900)),
                              ),
                              ValueListenableBuilder<MapStyle>(
                                valueListenable: mapStyle,
                                builder: (_, st, _) => IconButton(
                                  tooltip: 'جۆری نەخشە',
                                  onPressed: () => pickMapStyle(context),
                                  icon: Icon(mapStyleIcon(st), color: _soft),
                                ),
                              ),
                            ]),
                          ),
                          const SizedBox(height: 8),
                          SizedBox(
                            height: 36,
                            child: ListView(scrollDirection: Axis.horizontal, children: [
                              if (_focus != null && _v(_focus!) != null)
                                _chip('ئۆتۆمبێلی ${_v(_focus!)!.name}  ✕', true, () => setState(() => _focus = null),
                                    color: Color(vehicleZoneColor(_focus!)), key: 'zfocus-clear'),
                              _chip('هەموو شەفتەکان', _shift == null, () => setState(() => _shift = null), key: 'zshift-all'),
                              for (final s in _shifts)
                                _chip(s.name, _shift == s.key, () => setState(() => _shift = s.key), key: 'zshift-${s.key}'),
                            ]),
                          ),
                          const MapTilesNotice(),
                        ]),
                      ),
                    ),
                  ),

                  // ── لیستی ئۆتۆمبێلەکان ──
                  DraggableScrollableSheet(
                    initialChildSize: .3,
                    minChildSize: .12,
                    maxChildSize: .85,
                    snap: true,
                    snapSizes: const [.3, .6],
                    builder: (ctx, sc) => Container(
                      decoration: const BoxDecoration(
                        color: _panel,
                        borderRadius: BorderRadius.vertical(top: Radius.circular(26)),
                        boxShadow: [BoxShadow(color: Color(0x80000000), blurRadius: 16)],
                      ),
                      child: ListView(controller: sc, padding: const EdgeInsets.fromLTRB(14, 8, 14, 30), children: [
                        Center(
                          child: Container(
                            width: 42,
                            height: 5,
                            margin: const EdgeInsets.only(bottom: 12),
                            decoration: BoxDecoration(color: const Color(0xFF4A5068), borderRadius: BorderRadius.circular(4)),
                          ),
                        ),
                        Row(children: [
                          Expanded(child: _stat(Icons.location_city_rounded, '$covered / ${_hoods.length}', 'گەڕەکی داپۆشراو', const Color(0xFF7FD8B0))),
                          const SizedBox(width: 8),
                          Expanded(
                              child: _stat(Icons.report_rounded, '${_hoods.length - covered}', 'گەڕەکی بێ ئۆتۆمبێل',
                                  _hoods.length - covered > 0 ? const Color(0xFFFF8A80) : const Color(0xFF7FD8B0))),
                          const SizedBox(width: 8),
                          Expanded(child: _stat(Icons.local_shipping_rounded, '$used', 'ئۆتۆمبێلی دیاریکراو', const Color(0xFF9DB4FF))),
                        ]),
                        const SizedBox(height: 14),
                        if (_vehicles.isEmpty)
                          const Padding(
                            padding: EdgeInsets.all(20),
                            child: Text('هیچ ئۆتۆمبێلێک نییە', textAlign: TextAlign.center, style: TextStyle(color: _soft)),
                          ),
                        for (final v in _vehicles) _vehicleRow(v),
                      ]),
                    ),
                  ),
                ]),
    );
  }

  Widget _chip(String label, bool sel, VoidCallback onTap, {Color color = const Color(0xFF2E9E6B), String? key}) => Padding(
        padding: const EdgeInsetsDirectional.only(end: 7),
        child: Material(
          color: sel ? color : _panel,
          borderRadius: BorderRadius.circular(AppRadius.xl),
          child: InkWell(
            key: key == null ? null : Key(key),
            borderRadius: BorderRadius.circular(AppRadius.xl),
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
              child: Text(label,
                  style: TextStyle(color: sel ? Colors.white : _soft, fontWeight: FontWeight.w800, fontSize: AppText.sm)),
            ),
          ),
        ),
      );

  Widget _stat(IconData icon, String value, String label, Color c) => Container(
        padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 6),
        decoration: BoxDecoration(
          color: c.withValues(alpha: .10),
          borderRadius: BorderRadius.circular(AppRadius.lg),
          border: Border.all(color: c.withValues(alpha: .35)),
        ),
        child: Column(children: [
          Icon(icon, color: c, size: 22),
          const SizedBox(height: 4),
          Text(value, style: const TextStyle(color: Colors.white, fontSize: AppText.xl, fontWeight: FontWeight.w900)),
          Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: _soft, fontSize: AppText.xs)),
        ]),
      );

  Widget _vehicleRow(Vehicle v) {
    final c = Color(vehicleZoneColor(v.id));
    final mine = [for (final z in _zones) if (z.vehicleId == v.id) z];
    final focused = _focus == v.id;
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Material(
        color: focused ? c.withValues(alpha: .18) : const Color(0xFF2A3042),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.lg),
          side: BorderSide(color: focused ? c : Colors.transparent, width: 1.6),
        ),
        child: InkWell(
          key: Key('zveh-${v.id}'),
          borderRadius: BorderRadius.circular(AppRadius.lg),
          onTap: () {
            setState(() => _focus = focused ? null : v.id);
            if (!focused) _fitVehicle(v.id);
          },
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 10, 6, 10),
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Container(
                width: 46,
                height: 46,
                alignment: Alignment.center,
                decoration: BoxDecoration(color: c, borderRadius: BorderRadius.circular(AppRadius.lg)),
                child: Text(v.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: AppText.md)),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(
                    v.driverName == null ? 'ئۆتۆمبێلی ${v.name}' : 'ئۆتۆمبێلی ${v.name} • ${v.driverName}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800),
                  ),
                  const SizedBox(height: 4),
                  if (mine.isEmpty)
                    const Text('هێشتا گەڕەکی بۆ دیاری نەکراوە', style: TextStyle(color: Color(0xFFFFB74D), fontSize: AppText.sm))
                  else
                    for (final s in _shifts)
                      if (mine.any((z) => z.shift == s.key))
                        Padding(
                          padding: const EdgeInsets.only(top: 2),
                          child: Text.rich(
                            TextSpan(children: [
                              TextSpan(
                                  text: '${_shiftName(s.key)}: ',
                                  style: TextStyle(color: c, fontWeight: FontWeight.w900)),
                              TextSpan(text: [for (final z in mine) if (z.shift == s.key) z.hood].join('، ')),
                            ]),
                            style: const TextStyle(color: _soft, fontSize: AppText.sm, height: 1.4),
                          ),
                        ),
                ]),
              ),
              IconButton(
                key: Key('zroute-${v.id}'),
                tooltip: 'ڕێڕەوی کۆڵانەکان',
                onPressed: () => Navigator.of(context).push(MaterialPageRoute(
                    builder: (_) => VehicleCoverageScreen(vehicle: v, shift: _shift))),
                icon: const Icon(Icons.alt_route_rounded, color: Color(0xFF9DB4FF)),
              ),
              if (widget.isAdmin)
                IconButton(
                  key: Key('zedit-${v.id}'),
                  tooltip: 'دیاریکردنی گەڕەک',
                  onPressed: () => _editVehicle(v),
                  icon: const Icon(Icons.edit_location_alt_rounded, color: Color(0xFF7FD8B0)),
                ),
            ]),
          ),
        ),
      ),
    );
  }
}

/// ناوی گەڕەک + ژمارەی ئۆتۆمبێلەکان لە ژێریدا
class _ZoneLabel extends StatelessWidget {
  const _ZoneLabel({required this.hood, required this.color, required this.vehicles, required this.onTap, this.dim = false});

  final String hood;
  final Color color;
  final List<(String, Color, String?)> vehicles;
  final VoidCallback onTap;
  final bool dim;

  @override
  Widget build(BuildContext context) => Opacity(
        // گەڕەکی بێ ئۆتۆمبێل کاڵترە بۆ ئەوەی نەخشەکە قەرەباڵغ نەبێت
        opacity: dim ? .45 : (vehicles.isEmpty ? .7 : 1),
        child: Center(
          child: GestureDetector(
            onTap: onTap,
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 3),
                decoration: BoxDecoration(
                  color: color,
                  borderRadius: BorderRadius.circular(AppRadius.xl),
                  border: Border.all(color: Colors.white, width: 1.8),
                  boxShadow: const [BoxShadow(color: Color(0x55000000), blurRadius: 6, offset: Offset(0, 2))],
                ),
                child: Text(hood,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(color: Colors.white, fontSize: AppText.xs, fontWeight: FontWeight.w800)),
              ),
              if (vehicles.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 3),
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Row(mainAxisSize: MainAxisSize.min, children: [
                    for (final (name, c, shift) in vehicles.take(3))
                      Container(
                        margin: const EdgeInsets.symmetric(horizontal: 1.5),
                        padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                        decoration: BoxDecoration(
                          color: _ink,
                          borderRadius: BorderRadius.circular(AppRadius.sm),
                          border: Border.all(color: c, width: 1.4),
                        ),
                        child: Row(mainAxisSize: MainAxisSize.min, children: [
                          Icon(Icons.local_shipping_rounded, size: 10, color: c),
                          const SizedBox(width: 2),
                          Text(shift == null || shift.isEmpty ? name : '$name ${shift.substring(0, 1)}',
                              style: const TextStyle(color: Colors.white, fontSize: AppText.tiny, fontWeight: FontWeight.w900)),
                        ]),
                      ),
                    if (vehicles.length > 3)
                      Text(' +${vehicles.length - 3}',
                          style: const TextStyle(color: Colors.white, fontSize: AppText.tiny, fontWeight: FontWeight.w900)),
                  ]),
                  ),
                ),
            ]),
          ),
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
