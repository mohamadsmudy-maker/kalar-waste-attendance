// lib/screens/admin/vehicle_sections.dart
//
// 🚛 بەشەکانی کارتی سەیارە: هەر یەکە لاپەڕەیەکی جیاوازە (سووتەمەنی، چاککردنەوە، نەخشە، ئاڵوگۆڕ، تۆمار).
part of 'vehicles_tab.dart';

/// چوارچێوەی هاوبەشی لاپەڕەی بەشەکان
class _SecPage extends StatelessWidget {
  const _SecPage({required this.title, required this.subtitle, required this.child, this.fab});

  final String title;
  final String subtitle;
  final Widget child;
  final Widget? fab;

  @override
  Widget build(BuildContext context) => Directionality(
        textDirection: TextDirection.rtl,
        child: Scaffold(
          appBar: AppBar(
            title: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(title, style: const TextStyle(fontWeight: FontWeight.w900)),
              Text(subtitle, style: const TextStyle(fontSize: AppText.xs, fontWeight: FontWeight.w500)),
            ]),
          ),
          floatingActionButton: fab,
          body: Center(child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 900), child: child)),
        ),
      );
}

/// تۆڕی دوگمە گەورەکانی بەشەکان (٢ ستوون)
class _VCmdGrid extends StatelessWidget {
  const _VCmdGrid({required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, c) {
        final w = (c.maxWidth - 10) / 2;
        return Wrap(spacing: 10, runSpacing: 10, children: [for (final x in children) SizedBox(width: w, child: x)]);
      });
}

class _VCmd extends StatelessWidget {
  const _VCmd({
    super.key,
    required this.icon,
    required this.title,
    required this.sub,
    required this.color,
    required this.onTap,
    this.badge,
  });

  final IconData icon;
  final String title;
  final String sub;
  final String? badge;
  final Color color;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Material(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(AppRadius.xl),
        child: InkWell(
          borderRadius: BorderRadius.circular(AppRadius.xl),
          onTap: onTap,
          child: Container(
            height: 132,
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(AppRadius.xl),
              border: Border.all(color: color.withValues(alpha: .35)),
            ),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(color: color.withValues(alpha: .13), borderRadius: BorderRadius.circular(AppRadius.lg)),
                  child: Icon(icon, color: color),
                ),
                const Spacer(),
                if (badge != null) _Pill(badge!, color),
              ]),
              const Spacer(),
              Text(title, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w900, fontSize: AppText.lg)),
              const SizedBox(height: 2),
              Text(sub, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: AppText.sm, color: AppColors.muted)),
            ]),
          ),
        ),
      );
}

// ═══════════════════════════════════════════════════════════════════
// ⛽ سووتەمەنی: مێژووی وەرگرتن + کیلۆمەتر
// ═══════════════════════════════════════════════════════════════════
class VehicleFuelPage extends StatefulWidget {
  const VehicleFuelPage({super.key, required this.vehicle});

  final Vehicle vehicle;

  @override
  State<VehicleFuelPage> createState() => _VehicleFuelPageState();
}

class _VehicleFuelPageState extends State<VehicleFuelPage> {
  List<VehicleFuelFill>? _fills;
  List<VehicleLog> _logs = const [];
  bool _error = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _error = false);
    try {
      final f = await VehicleService.fuelLoader(widget.vehicle.id);
      final l = await VehicleService.logs(widget.vehicle.id).catchError((Object _) => <VehicleLog>[]);
      if (mounted) {
        setState(() {
          _fills = f;
          _logs = l;
        });
      }
    } catch (e) {
      debugPrint('⚠️ vehicle fuel: $e');
      if (mounted) setState(() => _error = true);
    }
  }

  /// کیلۆمەتری ئەم مانگە: نوێترین عەداد − کۆنترین عەداد (لە سووتەمەنی و تۆماری ڕۆژانە)
  int _monthKm(DateTime now) {
    final odo = <int>[
      for (final f in _fills ?? const <VehicleFuelFill>[])
        if (f.odometer != null && f.date.year == now.year && f.date.month == now.month) f.odometer!,
      for (final l in _logs)
        if (l.odometer != null && l.date.year == now.year && l.date.month == now.month) l.odometer!,
    ];
    if (odo.length < 2) return 0;
    odo.sort();
    return odo.last - odo.first;
  }

  @override
  Widget build(BuildContext context) {
    final fills = _fills;
    final now = DateTime.now();
    final list = fills ?? const <VehicleFuelFill>[];
    final mFills = list.where((f) => f.date.year == now.year && f.date.month == now.month).toList();
    final mLiters = mFills.fold<num>(0, (a, f) => a + f.liters);
    final km = _monthKm(now);
    return _SecPage(
      title: 'سووتەمەنی',
      subtitle: widget.vehicle.name,
      child: RefreshIndicator(
        onRefresh: _load,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(14, 12, 14, 40),
          children: [
            Row(children: [
              _sum(Icons.local_gas_station_rounded, '${_num(mLiters)} ل', 'ئەم مانگە', AppColors.fuel),
              const SizedBox(width: 8),
              _sum(Icons.speed_rounded, '$km کم', 'کیلۆمەتری مانگ', attBlue),
              const SizedBox(width: 8),
              _sum(Icons.opacity_rounded, km > 0 && mLiters > 0 ? _num((mLiters * 100 / km).round()) : '—', 'ل / ١٠٠ کم', AppColors.brand),
            ]),
            const SizedBox(height: 16),
            _VTitle(Icons.history_rounded, 'مێژووی وەرگرتن', fills == null ? null : '${fills.length}'),
            if (_error)
              attErrorView('بار نەکرا', _load)
            else if (fills == null)
              const Padding(padding: EdgeInsets.all(30), child: Center(child: CircularProgressIndicator()))
            else if (fills.isEmpty)
              const _EmptyCard(
                icon: Icons.local_gas_station_rounded,
                text: 'هێشتا سووتەمەنی وەرنەگیراوە',
                sub: 'کاتێک لە مەخزەن سووتەمەنی بدرێت بە سەیارەکە، لێرە دەردەکەوێت.',
              )
            else
              for (var i = 0; i < fills.length; i++) _fillCard(fills, i),
          ],
        ),
      ),
    );
  }

  Widget _sum(IconData icon, String v, String label, Color c) => Expanded(
        child: Container(
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(
            color: c.withValues(alpha: .08),
            borderRadius: BorderRadius.circular(AppRadius.lg),
            border: Border.all(color: c.withValues(alpha: .25)),
          ),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Icon(icon, color: c, size: 20),
            const SizedBox(height: 4),
            Text(v, style: TextStyle(fontSize: AppText.xl, fontWeight: FontWeight.w900, color: c)),
            Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: AppText.xs, color: AppColors.muted)),
          ]),
        ),
      );

  Widget _fillCard(List<VehicleFuelFill> all, int i) {
    final f = all[i];
    // کیلۆمەتر لە دواییین وەرگرتنەوە: عەدادی ئێستا − عەدادی پێشووی نووسراو
    int? since;
    if (f.odometer != null) {
      for (var k = i + 1; k < all.length; k++) {
        final o = all[k].odometer;
        if (o != null) {
          if (f.odometer! > o) since = f.odometer! - o;
          break;
        }
      }
    }
    const days = ['دووشەممە', 'سێشەممە', 'چوارشەممە', 'پێنجشەممە', 'هەینی', 'شەممە', 'یەکشەممە'];
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(AppRadius.lg),
        border: Border.all(color: AppColors.line),
      ),
      child: Row(children: [
        Container(
          width: 52,
          padding: const EdgeInsets.symmetric(vertical: 6),
          decoration: BoxDecoration(color: AppColors.fuel.withValues(alpha: .1), borderRadius: BorderRadius.circular(AppRadius.md)),
          child: Column(children: [
            Text('${f.date.day}', style: TextStyle(fontSize: AppText.xl, fontWeight: FontWeight.w900, color: AppColors.fuel, height: 1.1)),
            Text('${f.date.month}/${f.date.year % 100}', style: TextStyle(fontSize: AppText.xs, color: AppColors.muted)),
          ]),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(days[f.date.weekday - 1], style: TextStyle(fontSize: AppText.sm, color: AppColors.muted)),
            const SizedBox(height: 4),
            Wrap(spacing: 6, runSpacing: 6, children: [
              _Stat(Icons.local_gas_station_rounded, '${_num(f.liters)} لیتر', AppColors.fuel),
              if (f.odometer != null) _Stat(Icons.speed_rounded, '${f.odometer} کم', attBlue),
              if (since != null) _Stat(Icons.route_rounded, '+$since کم', AppColors.brand),
            ]),
            if (f.worker.isNotEmpty || f.by.isNotEmpty || f.note.isNotEmpty) ...[
              const SizedBox(height: 6),
              Text(
                [if (f.worker.isNotEmpty) f.worker, if (f.by.isNotEmpty && f.by != f.worker) 'لەلایەن ${f.by}', if (f.note.isNotEmpty) f.note]
                    .join(' • '),
                style: TextStyle(fontSize: AppText.sm, color: AppColors.muted),
              ),
            ],
          ]),
        ),
      ]),
    );
  }
}

// ═══════════════════════════════════════════════════════════════════
// 🔧 چاککردنەوە
// ═══════════════════════════════════════════════════════════════════
class _VehicleRepairsPage extends StatefulWidget {
  const _VehicleRepairsPage({required this.vehicle, required this.isAdmin});

  final Vehicle vehicle;
  final bool isAdmin;

  @override
  State<_VehicleRepairsPage> createState() => _VehicleRepairsPageState();
}

class _VehicleRepairsPageState extends State<_VehicleRepairsPage> {
  List<VehicleRepair>? _repairs;
  bool _error = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _error = false);
    try {
      final r = await VehicleService.repairs(vehicleId: widget.vehicle.id);
      if (mounted) setState(() => _repairs = r);
    } catch (e) {
      debugPrint('⚠️ vehicle repairs: $e');
      if (mounted) setState(() => _error = true);
    }
  }

  Future<void> _addRepair() async {
    final r = await showAttSheet<(String, num?)>(context, (_) => _RepairSheet(vehicle: widget.vehicle));
    if (r == null) return;
    await _run(
      () => VehicleService.addRepair(vehicleId: widget.vehicle.id, description: r.$1, cost: r.$2),
      'تۆمار کرا ✅',
    );
  }

  Future<void> _closeRepair(VehicleRepair r) async {
    final cost = await showAttSheet<num?>(context, (_) => _CloseRepairSheet(repair: r));
    if (cost == null) return;
    await _run(() => VehicleService.closeRepair(r.id, cost: cost < 0 ? null : cost), 'تەواو ✅');
  }

  Future<void> _run(Future<void> Function() f, String done) async {
    try {
      await f();
      if (mounted) attSnack(context, done);
      await _load();
    } catch (e) {
      debugPrint('⚠️ vehicle action: $e');
      if (mounted) attSnack(context, friendlyError(e, 'تۆمار نەکرا'), ok: false);
    }
  }

  Widget _repairCard(VehicleRepair r) {
    final col = r.done ? AppColors.present : AppColors.hiVis;
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(AppRadius.lg),
        border: Border.all(color: r.done ? AppColors.line : col.withValues(alpha: .45)),
      ),
      child: IntrinsicHeight(
        child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Container(
            width: 5,
            decoration: BoxDecoration(
              color: col,
              borderRadius: const BorderRadiusDirectional.horizontal(start: Radius.circular(AppRadius.lg)),
            ),
          ),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [
                  Expanded(
                    child: Text(r.description, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: AppText.md)),
                  ),
                  _Pill(r.done ? 'چاککراوە' : 'کراوە', col),
                ]),
                const SizedBox(height: 6),
                Wrap(spacing: 12, runSpacing: 4, children: [
                  _Meta(Icons.event_rounded, '${r.date.day}/${r.date.month}/${r.date.year}'),
                  if (r.by.isNotEmpty) _Meta(Icons.person_outline_rounded, r.by),
                  if (r.cost != null) _Meta(Icons.payments_outlined, '${_money(r.cost!)} د.'),
                ]),
                if (!r.done && widget.isAdmin) ...[
                  const SizedBox(height: 8),
                  Align(
                    alignment: AlignmentDirectional.centerEnd,
                    child: FilledButton.tonalIcon(
                      style: FilledButton.styleFrom(
                        backgroundColor: AppColors.present.withValues(alpha: .12),
                        foregroundColor: AppColors.present,
                        visualDensity: VisualDensity.compact,
                      ),
                      onPressed: () => _closeRepair(r),
                      icon: const Icon(Icons.check_rounded, size: 18),
                      label: const Text('چاککرایەوە', style: TextStyle(fontWeight: FontWeight.w800)),
                    ),
                  ),
                ],
              ]),
            ),
          ),
        ]),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final list = _repairs;
    return _SecPage(
      title: 'چاککردنەوە',
      subtitle: widget.vehicle.name,
      fab: FloatingActionButton.extended(
        key: const Key('vrepair-add'),
        backgroundColor: AppColors.hiVis,
        foregroundColor: Colors.white,
        onPressed: _addRepair,
        icon: const Icon(Icons.add_rounded),
        label: const Text('کێشەی نوێ', style: TextStyle(fontWeight: FontWeight.w900)),
      ),
      child: RefreshIndicator(
        onRefresh: _load,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(14, 12, 14, 90),
          children: [
            if (_error)
              attErrorView('بار نەکرا', _load)
            else if (list == null)
              const Padding(padding: EdgeInsets.all(30), child: Center(child: CircularProgressIndicator()))
            else if (list.isEmpty)
              const _EmptyCard(icon: Icons.build_circle_rounded, text: 'هیچ چاککردنەوەیەک نییە', sub: 'کێشەی نوێ لەگەڵ تێچوو لێرە تۆمار دەکرێت.')
            else ...[
              _VTitle(Icons.build_circle_rounded, 'چاککردنەوەکان', '${list.length}'),
              for (final r in list) _repairCard(r),
            ],
          ],
        ),
      ),
    );
  }
}

// ═══════════════════════════════════════════════════════════════════
// 🧾 تۆماری ڕۆژانە (گەشت و عەداد)
// ═══════════════════════════════════════════════════════════════════
class _VehicleLogsPage extends StatefulWidget {
  const _VehicleLogsPage({required this.vehicle});

  final Vehicle vehicle;

  @override
  State<_VehicleLogsPage> createState() => _VehicleLogsPageState();
}

class _VehicleLogsPageState extends State<_VehicleLogsPage> {
  List<VehicleLog>? _logs;
  bool _error = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _error = false);
    try {
      final l = await VehicleService.logs(widget.vehicle.id);
      if (mounted) setState(() => _logs = l);
    } catch (e) {
      debugPrint('⚠️ vehicle logs: $e');
      if (mounted) setState(() => _error = true);
    }
  }

  Future<void> _run(Future<void> Function() f, String done) async {
    try {
      await f();
      if (mounted) attSnack(context, done);
      await _load();
    } catch (e) {
      debugPrint('⚠️ vehicle action: $e');
      if (mounted) attSnack(context, friendlyError(e, 'تۆمار نەکرا'), ok: false);
    }
  }

  Widget _logCard(VehicleLog l) {
    const days = ['دووشەممە', 'سێشەممە', 'چوارشەممە', 'پێنجشەممە', 'هەینی', 'شەممە', 'یەکشەممە'];
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.fromLTRB(12, 10, 6, 10),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(AppRadius.lg),
        border: Border.all(color: AppColors.line),
      ),
      child: Row(children: [
        Container(
          width: 52,
          padding: const EdgeInsets.symmetric(vertical: 6),
          decoration: BoxDecoration(color: AppColors.mint, borderRadius: BorderRadius.circular(AppRadius.md)),
          child: Column(children: [
            Text('${l.date.day}',
                style: TextStyle(fontSize: AppText.xl, fontWeight: FontWeight.w900, color: AppColors.brand, height: 1.1)),
            Text('${l.date.month}/${l.date.year % 100}', style: TextStyle(fontSize: AppText.xs, color: AppColors.muted)),
          ]),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(days[l.date.weekday - 1], style: TextStyle(fontSize: AppText.sm, color: AppColors.muted)),
            const SizedBox(height: 4),
            Wrap(spacing: 6, runSpacing: 6, children: [
              _Stat(Icons.alt_route_rounded, '${l.trips} گەشت', AppColors.brand),
              if (l.fuelLiters > 0) _Stat(Icons.local_gas_station_rounded, '${_num(l.fuelLiters)} لیتر', AppColors.fuel),
              if (l.fuelCost > 0) _Stat(Icons.payments_outlined, '${_money(l.fuelCost)} د.', const Color(0xFF6A5ACD)),
              if (l.odometer != null) _Stat(Icons.speed_rounded, '${l.odometer} کم', attBlue),
            ]),
            if (l.note.isNotEmpty || l.by.isNotEmpty) ...[
              const SizedBox(height: 6),
              Text([if (l.by.isNotEmpty) l.by, if (l.note.isNotEmpty) l.note].join(' • '),
                  style: TextStyle(fontSize: AppText.sm, color: AppColors.muted)),
            ],
          ]),
        ),
        IconButton(
          tooltip: 'سڕینەوە',
          icon: Icon(Icons.delete_outline_rounded, color: AppColors.muted),
          onPressed: () async {
            final yes = await showDialog<bool>(
              context: context,
              builder: (c) => AttAlert(
                title: const Text('سڕینەوەی تۆمار'),
                content: Text('تۆماری ${l.date.day}/${l.date.month} بسڕدرێتەوە؟'),
                actions: [
                  TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('نەخێر')),
                  FilledButton(
                    style: FilledButton.styleFrom(backgroundColor: AppColors.absent),
                    onPressed: () => Navigator.pop(c, true),
                    child: const Text('سڕینەوە'),
                  ),
                ],
              ),
            );
            if (yes == true) await _run(() => VehicleService.deleteLog(l.id), 'سڕایەوە');
          },
        ),
      ]),
    );
  }

  @override
  Widget build(BuildContext context) {
    final logs = _logs;
    return _SecPage(
      title: 'تۆماری ڕۆژانە',
      subtitle: widget.vehicle.name,
      child: RefreshIndicator(
        onRefresh: _load,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(14, 12, 14, 40),
          children: [
            if (_error)
              attErrorView('بار نەکرا', _load)
            else if (logs == null)
              const Padding(padding: EdgeInsets.all(30), child: Center(child: CircularProgressIndicator()))
            else if (logs.isEmpty)
              const _EmptyCard(icon: Icons.alt_route_rounded, text: 'هێشتا هیچ تۆمارێک نییە', sub: 'گەشت و عەداد لێرە دەردەکەون.')
            else ...[
              _VTitle(Icons.receipt_long_rounded, 'تۆمارەکان', '${logs.length}'),
              for (final l in logs) _logCard(l),
            ],
          ],
        ),
      ),
    );
  }
}

// ═══════════════════════════════════════════════════════════════════
// 🗺️ نەخشە و گەڕەک
// ═══════════════════════════════════════════════════════════════════
class _VehicleMapPage extends StatefulWidget {
  const _VehicleMapPage({required this.vehicle, required this.isAdmin, required this.shifts});

  final Vehicle vehicle;
  final bool isAdmin;
  final List<AttShift> shifts;

  @override
  State<_VehicleMapPage> createState() => _VehicleMapPageState();
}

class _VehicleMapPageState extends State<_VehicleMapPage> {
  List<VehicleZone> _zones = const [];
  List<AttShift> _zShifts = const [];

  Future<void> _loadZones() async {
    try {
      final shifts = widget.shifts.isNotEmpty ? widget.shifts : await AttendanceService.shifts();
      final all = await VehicleZoneService.all();
      if (mounted) {
        setState(() {
          _zShifts = shifts;
          _zones = [for (final z in all) if (z.vehicleId == widget.vehicle.id) z];
        });
      }
    } catch (_) {}
  }

  Future<void> _editZones() async {
    final hoods = await NeighborhoodService.load();
    if (!mounted) return;
    final res = await showVehicleZoneEditor(context, vehicle: widget.vehicle, shifts: _zShifts, hoods: hoods, zones: _zones);
    if (res == null) return;
    try {
      for (final e in res.entries) {
        await VehicleZoneService.setVehicleShift(widget.vehicle.id, e.key, e.value);
      }
      if (mounted) attSnack(context, 'گەڕەکەکان پاشەکەوت کران');
    } catch (_) {
      if (mounted) attSnack(context, 'پاشەکەوت نەکرا — ئینتەرنێت بپشکنە', ok: false);
    }
    await _loadZones();
  }

  Widget _zonesCard() {
    final c = Color(vehicleZoneColor(widget.vehicle.id));
    String sn(AttShift s) => s.name.replaceFirst('شەفتی ', '');
    return Container(
      margin: const EdgeInsets.only(bottom: 16),
      decoration: BoxDecoration(
        color: const Color(0xFF232838),
        borderRadius: BorderRadius.circular(AppRadius.xl),
        boxShadow: const [BoxShadow(color: Color(0x22000000), blurRadius: 10, offset: Offset(0, 4))],
      ),
      child: InkWell(
        key: const Key('vzones-open'),
        borderRadius: BorderRadius.circular(AppRadius.xl),
        onTap: () => Navigator.of(context).push(MaterialPageRoute(
            builder: (_) => VehicleZonesScreen(isAdmin: widget.isAdmin, focusVehicleId: widget.vehicle.id))),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 12, 8, 12),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(color: c, borderRadius: BorderRadius.circular(AppRadius.lg)),
              child: const Icon(Icons.map_rounded, color: Colors.white),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                const Text('گەڕەکی کار', style: TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: AppText.lg)),
                const SizedBox(height: 4),
                if (_zones.isEmpty)
                  Text(widget.isAdmin ? 'دیاری نەکراوە — ✎ دابگرە بۆ دیاریکردن' : 'دیاری نەکراوە',
                      style: const TextStyle(color: Color(0xFFFFB74D), fontSize: AppText.sm))
                else
                  for (final s in _zShifts)
                    if (_zones.any((z) => z.shift == s.key))
                      Padding(
                        padding: const EdgeInsets.only(top: 2),
                        child: Text.rich(
                          TextSpan(children: [
                            TextSpan(text: '${sn(s)}: ', style: TextStyle(color: c, fontWeight: FontWeight.w900)),
                            TextSpan(text: [for (final z in _zones) if (z.shift == s.key) z.hood].join('، ')),
                          ]),
                          style: const TextStyle(color: Color(0xFFB9C0D4), fontSize: AppText.sm, height: 1.4),
                        ),
                      ),
              ]),
            ),
            IconButton(
              key: const Key('vzones-route'),
              tooltip: 'ڕێڕەوی کۆڵانەکان',
              onPressed: () => Navigator.of(context)
                  .push(MaterialPageRoute(builder: (_) => VehicleCoverageScreen(vehicle: widget.vehicle))),
              icon: const Icon(Icons.alt_route_rounded, color: Color(0xFF9DB4FF)),
            ),
            if (widget.isAdmin)
              IconButton(
                key: const Key('vzones-edit'),
                tooltip: 'دیاریکردنی گەڕەک',
                onPressed: _editZones,
                icon: const Icon(Icons.edit_location_alt_rounded, color: Color(0xFF7FD8B0)),
              ),
            const Padding(
              padding: EdgeInsets.only(top: 10),
              child: Icon(Icons.chevron_right_rounded, color: Color(0xFFB9C0D4)),
            ),
          ]),
        ),
      ),
    );
  }

  @override
  void initState() {
    super.initState();
    _loadZones();
  }

  @override
  Widget build(BuildContext context) => _SecPage(
        title: 'نەخشە و گەڕەک',
        subtitle: widget.vehicle.name,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(14, 12, 14, 40),
          children: [
            _zonesCard(),
            if (_zones.isNotEmpty)
              FilledButton.icon(
                key: const Key('vzones-mine'),
                style: FilledButton.styleFrom(
                  backgroundColor: const Color(0xFFD64550),
                  minimumSize: const Size.fromHeight(56),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppRadius.lg)),
                ),
                onPressed: () => Navigator.of(context).push(MaterialPageRoute(
                    builder: (_) => VehicleCoverageScreen(vehicle: widget.vehicle, isAdmin: widget.isAdmin))),
                icon: const Icon(Icons.wrong_location_rounded),
                label: const Text('کۆڵانە ماوەکانی ئەمڕۆ', style: TextStyle(fontSize: AppText.lg, fontWeight: FontWeight.w900)),
              ),
          ],
        ),
      );
}

// ═══════════════════════════════════════════════════════════════════
// 🔄 ئاڵوگۆڕی سەیارە
// ═══════════════════════════════════════════════════════════════════
class _VehicleSwapPage extends StatelessWidget {
  const _VehicleSwapPage({required this.vehicle, required this.isAdmin});

  final Vehicle vehicle;
  final bool isAdmin;

  @override
  Widget build(BuildContext context) {
    if (isAdmin) return const VehicleSwapsScreen();
    return _SecPage(
      title: 'ئاڵوگۆڕی سەیارە',
      subtitle: vehicle.name,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(14, 12, 14, 40),
        children: [MySwapCard(vehicleId: vehicle.id)],
      ),
    );
  }
}

// ═══════════════════════════════════════════════════════════════════
// 🔳 QRی سەیارە: مەخزەندار (گاز) و وەرشە (چاکردنەوە) سکانی دەکەن
// ═══════════════════════════════════════════════════════════════════
/// هەمان کۆدی ستیکەری چاپکراوی سەیارە: «KV:5»
String vehicleQrData(int id) => 'KV:$id';

Future<void> showVehicleQr(BuildContext context, Vehicle v) => showAppSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      backgroundColor: AppColors.surface,
      builder: (c) => Directionality(
        textDirection: TextDirection.rtl,
        child: SafeArea(
          child: SingleChildScrollView(
            key: const Key('vehicle-qr-sheet'),
            padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              Text(v.name,
                  textAlign: TextAlign.center,
                  style: TextStyle(fontFamily: AppTheme.display, fontSize: AppText.h2, fontWeight: FontWeight.w800)),
              if (v.plate?.isNotEmpty ?? false)
                Text(v.plate!, style: TextStyle(color: AppColors.muted)),
              const SizedBox(height: 16),
              LayoutBuilder(builder: (context, b) {
                final s = (b.maxWidth - 40).clamp(160.0, 300.0);
                return Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(AppRadius.xl),
                    border: Border.all(color: AppColors.gold, width: 2),
                  ),
                  child: QrImage(vehicleQrData(v.id), size: s),
                );
              }),
              const SizedBox(height: 12),
              Text(vehicleCode(v.id),
                  textDirection: TextDirection.ltr,
                  style: TextStyle(fontSize: AppText.h2, fontWeight: FontWeight.w900, letterSpacing: 1.5, color: AppColors.brand)),
              const SizedBox(height: 10),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(color: AppColors.mint, borderRadius: BorderRadius.circular(AppRadius.lg)),
                child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Icon(Icons.mark_email_read_rounded, color: AppColors.brand, size: 20),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'ئەم QR ـە نیشانی مەخزەندار بدە بۆ وەرگرتنی گاز، یان وەرشە بۆ چاکردنەوە. '
                      'دوای هەر تۆمارکردنێک نامەیەک بۆ تۆ دێت و دەبێت بە «بەڵێ وەرمگرت» یان «نا» وەڵامی بدەیتەوە.',
                      style: TextStyle(fontSize: AppText.sm, height: 1.5),
                    ),
                  ),
                ]),
              ),
            ]),
          ),
        ),
      ),
    );
