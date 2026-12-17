// lib/screens/workshop/workshop_screen.dart
//
// 🔧 وەرشە: لیستی ئۆتۆمبێلەکان ← سکانی QR ـی ستیکەر ← مێژووی چاکردنەوەکانی ← تۆماری نوێ.
import '../receipts_screen.dart';
import 'package:flutter/material.dart';

import '../../services/attendance_service.dart';
import '../../services/file_export.dart';
import '../../services/store_service.dart';
import '../../services/workshop_service.dart';
import '../../theme.dart';
import '../attendance_widgets.dart';
import '../qr_scan_screen.dart';
import '../store/store_screen.dart' show StoreSheet, storeError;
import 'repair_form_screen.dart';
import 'vehicle_stats_screen.dart';
import '../../widgets/att_alert.dart';
import '../../widgets/app_sheet.dart';

Color get _deep => AppColors.brandDeep;
Color get _bg => AppColors.wash;
Color get _line => AppColors.line;
Color get _muted => AppColors.muted;
Color get _gold => AppColors.gold;
const _steel = Color(0xFF2F4A5C);
Color get _amber => AppColors.warn;

String money(num v) => AttendanceService.money(v);
String wsDate(DateTime d) => '${d.year}/${d.month}/${d.day}';

IconData kindIcon(String k) => switch (k) {
  'oil' => Icons.oil_barrel_rounded,
  'service' => Icons.miscellaneous_services_rounded,
  'tires' => Icons.tire_repair_rounded,
  'battery' => Icons.battery_charging_full_rounded,
  'electric' => Icons.electrical_services_rounded,
  'body' => Icons.format_paint_rounded,
  'other' => Icons.more_horiz_rounded,
  _ => Icons.build_rounded,
};

Color kindColor(String k) => switch (k) {
  'oil' => _amber,
  'service' => AppColors.brand,
  'tires' => const Color(0xFF4A4A4A),
  'battery' => const Color(0xFF2E8B57),
  'electric' => attBlue,
  'body' => const Color(0xFF8E4B9E),
  _ => _steel,
};

class WorkshopScreen extends StatefulWidget {
  const WorkshopScreen({super.key, this.admin = false, this.preview, this.previewRepeats = const []});

  /// بۆ تاقیکردنەوە و وێنە: چاکردنەوە دووبارەکان
  final List<RepeatRepair> previewRepeats;

  final bool admin;

  /// بۆ تاقیکردنەوە و وێنە
  final (List<WorkshopVehicle>, List<Repair>)? preview;

  @override
  State<WorkshopScreen> createState() => _WorkshopScreenState();
}

class _WorkshopScreenState extends State<WorkshopScreen> {
  List<WorkshopVehicle>? _vehicles;
  List<RepeatRepair> _repeats = const [];
  bool _error = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    if (widget.preview != null) {
      setState(() {
        _vehicles = widget.preview!.$1;
        _repeats = widget.previewRepeats;
      });
      return;
    }
    try {
      final v = await WorkshopService.vehicles();
      if (mounted) {
        setState(() {
          _vehicles = v;
          _error = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _error = true);
    }
    try {
      final r = await WorkshopService.repeats(days: 30);
      if (mounted) setState(() => _repeats = r);
    } catch (e) {
      debugPrint('⚠️ repeats: $e');
    }
  }

  Widget _repeatCard(List<WorkshopVehicle> list) => Container(
    key: const Key('ws-repeats'),
    padding: const EdgeInsets.fromLTRB(14, 12, 14, 8),
    decoration: BoxDecoration(
      color: AppColors.soft(Color(0xFFFFF8EE)),
      borderRadius: BorderRadius.circular(AppRadius.xl),
      border: Border.all(color: const Color(0xFFF0C48A)),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Icon(Icons.replay_circle_filled_rounded, color: _amber),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                'چاکردنەوەی دووبارە • ${_repeats.length}',
                style: TextStyle(fontWeight: FontWeight.w900, fontSize: AppText.lg, color: _amber),
              ),
            ),
            Text('٣٠ ڕۆژی ڕابردوو', style: TextStyle(color: _muted, fontSize: AppText.sm)),
          ],
        ),
        Padding(
          padding: EdgeInsets.only(top: 4, bottom: 6),
          child: Text(
            'هەمان جۆری کار بۆ هەمان ئۆتۆمبێل لە ماوەی ٣٠ ڕۆژدا. یان چاکردنەوەکە باش نەبووە، یان پارچەکە خراپ بووە.',
            style: TextStyle(color: _muted, fontSize: AppText.sm, height: 1.5),
          ),
        ),
        for (final r in _repeats.take(5))
          InkWell(
            borderRadius: BorderRadius.circular(AppRadius.md),
            onTap: () {
              final v = list.where((x) => x.id == r.vehicleId).firstOrNull;
              if (v != null) _open(v);
            },
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('${r.vehicle}: ${r.title}', style: const TextStyle(fontWeight: FontWeight.w800)),
                        Text(
                          'جاری پێشوو ${wsDate(r.prevDate)}: ${r.prevTitle}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(color: _muted, fontSize: AppText.sm),
                        ),
                      ],
                    ),
                  ),
                  Text('${r.gap} ڕۆژ', style: TextStyle(color: _amber, fontWeight: FontWeight.w900)),
                ],
              ),
            ),
          ),
      ],
    ),
  );

  Future<void> _open(WorkshopVehicle v, {bool scanned = false}) async {
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => VehicleRepairsScreen(
          vehicle: v,
          scanned: scanned,
          admin: widget.admin,
          preview: widget.preview?.$2.where((r) => r.vehicleId == v.id).toList(),
          previewRepeats: widget.previewRepeats,
        ),
      ),
    );
    _load();
  }

  Future<void> _scan() async {
    final code = await Navigator.of(context).push<String>(
      MaterialPageRoute(
        builder: (_) => QrScanScreen(
          accept: (s) => vehicleIdFromQr(s) != null,
          title: 'سکانی ئۆتۆمبێل',
          hint: 'کامێرا بەرەو ستیکەری QR ـی ئۆتۆمبێلەکە بگرە',
          wrongHint: 'ئەمە ستیکەری ئۆتۆمبێل نییە',
        ),
      ),
    );
    if (code == null || !mounted) return;
    final id = vehicleIdFromQr(code);
    final v = _vehicles?.where((x) => x.id == id).firstOrNull;
    if (v == null) {
      attSnack(context, 'ئەم ئۆتۆمبێلە لە سیستەمەکەدا نییە', ok: false);
      return;
    }
    _open(v, scanned: true);
  }

  Future<void> _stickers() async {
    final list = [
      for (final v in _vehicles ?? const <WorkshopVehicle>[])
        if (v.active) StoreVehicle(id: v.id, name: v.name, plate: v.plate),
    ];
    if (list.isEmpty) return;
    try {
      final bytes = await VehicleStickerPdf.build(list);
      final saved = await exportFile(bytes, 'vehicle_qr.pdf', mime: 'application/pdf', subject: 'ستیکەری ئۆتۆمبێل');
      if (saved != null && mounted) attSnack(context, 'پاشەکەوت کرا: $saved');
    } catch (e) {
      if (mounted) attSnack(context, friendlyError(e, 'PDF دروست نەکرا'), ok: false);
    }
  }

  void _staff() => showAppSheet<void>(
    context: context,
    useSafeArea: true,
    backgroundColor: Colors.transparent,
    builder: (_) => const _StaffSheet(),
  );

  void _report() => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const WorkshopReportScreen()));

  @override
  Widget build(BuildContext context) {
    final list = _vehicles;
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        backgroundColor: _bg,
        appBar: AppBar(
          backgroundColor: _deep,
          foregroundColor: Colors.white,
          surfaceTintColor: Colors.transparent,
          title: const Text('وەرشە', style: TextStyle(fontWeight: FontWeight.w900)),
          actions: [
            if (widget.admin)
              IconButton(
                tooltip: 'بەرپرسانی وەرشە',
                onPressed: _staff,
                icon: const Icon(Icons.manage_accounts_rounded),
              ),
            PopupMenuButton<String>(
              onSelected: (v) => switch (v) {
                'report' => _report(),
                'stickers' => _stickers(),
                _ => _load(),
              },
              itemBuilder: (_) => const [
                PopupMenuItem(value: 'report', child: Text('ڕاپۆرتی تێچوو')),
                PopupMenuItem(value: 'stickers', child: Text('ستیکەری QR بۆ ئۆتۆمبێلەکان (PDF)')),
                PopupMenuItem(value: 'reload', child: Text('نوێکردنەوە')),
              ],
            ),
          ],
        ),
        body: _error
            ? attErrorView('نەتوانرا بار بکرێت', _load)
            : list == null
            ? const Center(child: CircularProgressIndicator())
            : RefreshIndicator(
                onRefresh: _load,
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(14, 14, 14, 24),
                  children: [
                    Center(
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 760),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            if (widget.admin) const DenialsBanner(src: 'repair'),
                            _Hero(list: list),
                            const SizedBox(height: 16),
                            if (_repeats.isNotEmpty) ...[_repeatCard(list), const SizedBox(height: 16)],
                            if (list.isEmpty)
                              Padding(
                                padding: EdgeInsets.all(30),
                                child: Text(
                                  'هیچ ئۆتۆمبێلێک نییە. ئەدمین لە بەشی ئۆتۆمبێلەکان زیادی دەکات.',
                                  textAlign: TextAlign.center,
                                  style: TextStyle(color: _muted),
                                ),
                              ),
                            for (final v in list) ...[
                              _VehicleTile(v: v, onTap: () => _open(v)),
                              const SizedBox(height: 10),
                            ],
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
        bottomNavigationBar: list == null
            ? null
            : SafeArea(
                child: Container(
                  padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
                  decoration: BoxDecoration(
                    color: AppColors.surface,
                    border: Border(top: BorderSide(color: _line)),
                  ),
                  child: Align(
                   heightFactor: 1,
                   child: SizedBox(
                    height: 54,
                    width: 520,
                    child: FilledButton.icon(
                      key: const Key('ws-scan'),
                      style: FilledButton.styleFrom(
                        backgroundColor: _deep,
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppRadius.lg)),
                      ),
                      onPressed: _scan,
                      icon: Icon(Icons.qr_code_scanner_rounded, color: _gold),
                      label: const Text('سکانی ئۆتۆمبێل', style: TextStyle(fontSize: AppText.xl, fontWeight: FontWeight.w900)),
                    ),
                   ),
                  ),
                ),
              ),
      ),
    );
  }
}

class _Hero extends StatelessWidget {
  const _Hero({required this.list});
  final List<WorkshopVehicle> list;

  @override
  Widget build(BuildContext context) {
    final month = list.fold<num>(0, (a, v) => a + v.costMonth);
    final year = list.fold<num>(0, (a, v) => a + v.costYear);
    final open = list.fold<int>(0, (a, v) => a + v.openCount);
    final oil = list.where((v) => v.oilLeft != null && v.oilLeft! <= 500).length;
    final fuel = list.fold<num>(0, (a, v) => a + v.fuelCostMonth);
    Widget chip(IconData i, String t, Color c) => Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(color: c.withValues(alpha: .18), borderRadius: BorderRadius.circular(AppRadius.xl)),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(i, size: 16, color: c),
          const SizedBox(width: 6),
          Flexible(
            child: Text(
              t,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(color: c, fontWeight: FontWeight.w800, fontSize: AppText.sm),
            ),
          ),
        ],
      ),
    );
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(AppRadius.xl),
        gradient: LinearGradient(
          colors: [AppColors.ink, _deep],
          begin: Alignment.topRight,
          end: Alignment.bottomLeft,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('تێچووی چاکردنەوە — ئەم مانگە', style: TextStyle(color: Colors.white70, fontSize: AppText.sm)),
          const SizedBox(height: 4),
          Text.rich(
            TextSpan(
              children: [
                TextSpan(
                  text: money(month),
                  style: TextStyle(
                    color: Colors.white,
                    fontFamily: AppTheme.display,
                    fontSize: 32,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const TextSpan(
                  text: '  دینار',
                  style: TextStyle(color: Colors.white70),
                ),
              ],
            ),
          ),
          const SizedBox(height: 4),
          Text(
            'ئەمساڵ: ${money(year)} دینار',
            style: TextStyle(color: _gold, fontWeight: FontWeight.w700),
          ),
          if (fuel > 0) ...[
            const SizedBox(height: 4),
            Text(
              'گازی ئەم مانگە: ${money(fuel)} دینار  •  کۆ: ${money(month + fuel)}',
              style: const TextStyle(color: Colors.white70, fontSize: AppText.sm),
            ),
          ],
          if (open > 0 || oil > 0) ...[
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                if (open > 0) chip(Icons.report_problem_rounded, '$open کێشەی ڕاپۆرتکراو', const Color(0xFFFFB86B)),
                if (oil > 0) chip(Icons.oil_barrel_rounded, '$oil پێویستی بە زەیتە', const Color(0xFFFFD27A)),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

class _VehicleTile extends StatelessWidget {
  const _VehicleTile({required this.v, required this.onTap});
  final WorkshopVehicle v;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final left = v.oilLeft;
    return Material(
      color: AppColors.surface,
      borderRadius: BorderRadius.circular(AppRadius.xl),
      child: InkWell(
        borderRadius: BorderRadius.circular(AppRadius.xl),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(AppRadius.xl),
            border: Border.all(
              color: v.inShop
                  ? attRed.withValues(alpha: .45)
                  : v.openCount > 0
                  ? const Color(0xFFF0C48A)
                  : _line,
              width: v.inShop ? 1.4 : 1,
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Container(
                    width: 46,
                    height: 46,
                    decoration: BoxDecoration(color: AppColors.mint, borderRadius: BorderRadius.circular(AppRadius.lg)),
                    child: Icon(Icons.local_shipping_rounded, color: AppColors.brand),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          v.label,
                          style: TextStyle(
                            fontWeight: FontWeight.w900,
                            fontSize: AppText.lg,
                            color: v.active ? AppColors.ink : _muted,
                          ),
                        ),
                        Text(
                          '${vehicleCode(v.id)}  •  ${v.odometer == null ? 'کیلۆمەتر دانەنراوە' : '${storeQty(v.odometer!)} کم'}',
                          style: TextStyle(fontSize: AppText.sm, color: _muted),
                        ),
                      ],
                    ),
                  ),
                  if (v.inShop)
                    Container(
                      margin: const EdgeInsetsDirectional.only(end: 6),
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                      decoration: BoxDecoration(
                        color: attRed.withValues(alpha: .1),
                        borderRadius: BorderRadius.circular(AppRadius.xl),
                      ),
                      child: Text(
                        'وەستاوە • ${v.shopDays} ڕۆژ',
                        style: const TextStyle(color: attRed, fontWeight: FontWeight.w800, fontSize: AppText.sm),
                      ),
                    ),
                  if (v.openCount > 0)
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                      decoration: BoxDecoration(
                        color: AppColors.soft(Color(0xFFFFF1DE)),
                        borderRadius: BorderRadius.circular(AppRadius.xl),
                      ),
                      child: Text(
                        '${v.openCount} کێشە',
                        style: TextStyle(color: _amber, fontWeight: FontWeight.w800, fontSize: AppText.sm),
                      ),
                    ),
                  Icon(Icons.chevron_right_rounded, color: _muted),
                ],
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  _stat('ئەم مانگە', '${money(v.costMonth)} د'),
                  _stat('ئەمساڵ', '${money(v.costYear)} د'),
                  _stat('چاکردنەوە', '${v.countYear}'),
                ],
              ),
              if (v.lastDate != null) ...[
                const SizedBox(height: 8),
                Text(
                  'دوایین: ${v.lastTitle ?? ''} — ${wsDate(v.lastDate!)}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: AppText.sm, color: _muted),
                ),
              ],
              if (left != null) ...[const SizedBox(height: 8), OilBar(left: left)],
            ],
          ),
        ),
      ),
    );
  }

  Widget _stat(String label, String value) => Expanded(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: TextStyle(fontSize: AppText.xs, color: _muted)),
        const SizedBox(height: 2),
        Text(value, style: const TextStyle(fontWeight: FontWeight.w900, fontSize: AppText.md)),
      ],
    ),
  );
}

/// گۆڕینی داهاتووی زەیت
class OilBar extends StatelessWidget {
  const OilBar({super.key, required this.left});
  final int left;

  @override
  Widget build(BuildContext context) {
    final due = left <= 0;
    final soon = left <= 500;
    final c = due ? attRed : (soon ? _amber : AppColors.brand);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(color: c.withValues(alpha: .09), borderRadius: BorderRadius.circular(AppRadius.md)),
      child: Row(
        children: [
          Icon(Icons.oil_barrel_rounded, size: 18, color: c),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              due ? 'کاتی گۆڕینی زەیت تێپەڕیوە (${storeQty(-left)} کم)' : 'گۆڕینی زەیت: ${storeQty(left)} کم ماوە',
              style: TextStyle(color: c, fontWeight: FontWeight.w800, fontSize: AppText.sm),
            ),
          ),
        ],
      ),
    );
  }
}

// ═══════════════════════════════════════════════════════════════════
// 🚚 مێژووی ئۆتۆمبێلێک
// ═══════════════════════════════════════════════════════════════════
class VehicleRepairsScreen extends StatefulWidget {
  const VehicleRepairsScreen({
    super.key,
    required this.vehicle,
    this.admin = false,
    this.preview,
    this.previewRepeats = const [],
    this.scanned = false,
  });

  /// لە ستیکەری QR ـەوە کرایەوە (نەک لە لیستەکەوە)
  final bool scanned;
  final List<RepeatRepair> previewRepeats;

  final WorkshopVehicle vehicle;
  final bool admin;
  final List<Repair>? preview;

  @override
  State<VehicleRepairsScreen> createState() => _VehicleRepairsScreenState();
}

class _VehicleRepairsScreenState extends State<VehicleRepairsScreen> {
  List<Repair>? _list;
  late WorkshopVehicle _v = widget.vehicle;
  bool _error = false;
  bool _busy = false;

  /// چاکردنەوە دووبارەکان: id ← چەند ڕۆژ دوای جاری پێشوو
  Map<int, int> _repeat = const {};

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    if (widget.preview != null) {
      setState(() {
        _list = widget.preview;
        _repeat = {
          for (final x in widget.previewRepeats)
            if (x.vehicleId == _v.id) x.repairId: x.gap,
        };
      });
      return;
    }
    try {
      final r = await Future.wait([
        WorkshopService.history(vehicle: _v.id),
        WorkshopService.vehicles(),
        WorkshopService.repeats(days: 3650),
      ]);
      final vs = r[1] as List<WorkshopVehicle>;
      if (mounted) {
        setState(() {
          _list = r[0] as List<Repair>;
          _v = vs.where((x) => x.id == _v.id).firstOrNull ?? _v;
          _repeat = {
            for (final x in r[2] as List<RepeatRepair>)
              if (x.vehicleId == _v.id) x.repairId: x.gap,
          };
          _error = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _error = true);
    }
  }

  /// ئۆتۆمبێل دەچێتە وەرشە (وەستاو) یان دەگەڕێتەوە سەر کار
  Future<void> _shop(bool inShop) async {
    String note = '';
    if (inShop) {
      final c = TextEditingController();
      final ok = await showDialog<bool>(
        context: context,
        builder: (ctx) => Directionality(
          textDirection: TextDirection.rtl,
          child: AttAlert(
            title: Text('${_v.label} دەچێتە وەرشە؟'),
            content: TextField(
              controller: c,
              maxLength: 200,
              decoration: const InputDecoration(labelText: 'هۆکار (بۆ نموونە: بزوێنەر)', border: OutlineInputBorder()),
            ),
            actions: [
              TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('نەخێر')),
              FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('بەڵێ، وەستاوە')),
            ],
          ),
        ),
      );
      note = c.text.trim();
      c.dispose();
      if (ok != true || !mounted) return;
    }
    setState(() => _busy = true);
    try {
      final r = await WorkshopService.setInShop(_v.id, inShop, note: note);
      if (!mounted) return;
      attSnack(
        context,
        r == 'ok' || r == 'same' ? (inShop ? 'وەک وەستاو لە وەرشە تۆمار کرا' : 'گەڕایەوە سەر کار ✅') : WorkshopService.message(r),
        ok: r == 'ok' || r == 'same',
      );
      await _load();
    } catch (e) {
      if (mounted) attSnack(context, friendlyError(e), ok: false);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Widget _shopCard() {
    final v = _v;
    if (!v.inShop) {
      return Padding(
        padding: const EdgeInsets.only(top: 12),
        child: Row(
          children: [
            Expanded(
              child: OutlinedButton.icon(
                key: const Key('ws-shop-in'),
                style: OutlinedButton.styleFrom(
                  foregroundColor: attRed,
                  side: BorderSide(color: attRed.withValues(alpha: .5)),
                  minimumSize: const Size.fromHeight(46),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppRadius.lg)),
                ),
                onPressed: _busy || widget.preview != null ? null : () => _shop(true),
                icon: const Icon(Icons.car_repair_rounded),
                label: const Text('وەستاوە، لە وەرشەیە', style: TextStyle(fontWeight: FontWeight.w800)),
              ),
            ),
            if (v.downMonth > 0) ...[
              const SizedBox(width: 10),
              Text('ئەم مانگە ${v.downMonth} ڕۆژ وەستاوە', style: TextStyle(color: _muted, fontSize: AppText.sm)),
            ],
          ],
        ),
      );
    }
    final s = v.shopSince!;
    return Container(
      margin: const EdgeInsets.only(top: 12),
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
      decoration: BoxDecoration(
        color: AppColors.soft(Color(0xFFFFF4F2)),
        borderRadius: BorderRadius.circular(AppRadius.lg),
        border: Border.all(color: attRed.withValues(alpha: .4), width: 1.3),
      ),
      child: Row(
        children: [
          const Icon(Icons.car_repair_rounded, color: attRed, size: 28),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'لە وەرشەدایە • ${v.shopDays} ڕۆژ',
                  style: const TextStyle(color: attRed, fontWeight: FontWeight.w900, fontSize: AppText.lg),
                ),
                Text(
                  [
                    'لە ${wsDate(s)}',
                    if (v.shopNote.isNotEmpty) v.shopNote,
                    if (v.downMonth > 0) 'ئەم مانگە ${v.downMonth} ڕۆژ',
                  ].join('  •  '),
                  style: TextStyle(color: _muted, fontSize: AppText.sm),
                ),
              ],
            ),
          ),
          FilledButton(
            key: const Key('ws-shop-out'),
            style: FilledButton.styleFrom(backgroundColor: AppColors.present),
            onPressed: _busy || widget.preview != null ? null : () => _shop(false),
            child: const Text('گەڕایەوە سەر کار'),
          ),
        ],
      ),
    );
  }

  void _stats() => Navigator.of(context).push(
        MaterialPageRoute(builder: (_) => VehicleStatsScreen(vehicle: _v)),
      );

  Widget _statsButton() => Material(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(AppRadius.lg),
        child: InkWell(
          key: const Key('ws-stats'),
          borderRadius: BorderRadius.circular(AppRadius.lg),
          onTap: widget.preview != null ? null : _stats,
          child: Container(
            padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(AppRadius.lg),
              border: Border.all(color: _gold.withValues(alpha: .6), width: 1.3),
            ),
            child: Row(
              children: [
                Container(
                  width: 42,
                  height: 42,
                  decoration: BoxDecoration(color: _gold.withValues(alpha: .16), borderRadius: BorderRadius.circular(AppRadius.md)),
                  child: Icon(Icons.insights_rounded, color: _amber),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('ئامار و بەراورد', style: TextStyle(fontWeight: FontWeight.w900, fontSize: AppText.lg)),
                      Text('خەرجی چاکردنەوە و گاز، مانگ بە مانگ، بەراورد لەگەڵ ئۆتۆمبێلەکانی تر',
                          style: TextStyle(color: _muted, fontSize: AppText.sm)),
                    ],
                  ),
                ),
                Icon(Icons.chevron_right_rounded, color: _muted),
              ],
            ),
          ),
        ),
      );

  Future<void> _new([Repair? open]) async {
    final ok = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => RepairFormScreen(vehicle: _v, openRepair: open, scanned: widget.scanned),
      ),
    );
    if (ok == true) _load();
  }

  Future<void> _delete(Repair r) async {
    final yes = await showDialog<bool>(
      context: context,
      builder: (ctx) => Directionality(
        textDirection: TextDirection.rtl,
        child: AttAlert(
          title: const Text('سڕینەوە؟'),
          content: Text('«${r.title}» و پارچەکانی دەسڕدرێنەوە.'),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('نەخێر')),
            FilledButton(
              style: FilledButton.styleFrom(backgroundColor: attRed),
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('بیسڕەوە'),
            ),
          ],
        ),
      ),
    );
    if (yes != true || !mounted) return;
    try {
      final s = await WorkshopService.delete(r.id);
      if (!mounted) return;
      attSnack(context, s == 'ok' ? 'سڕایەوە' : WorkshopService.message(s), ok: s == 'ok');
      if (s == 'ok') _load();
    } catch (e) {
      if (mounted) attSnack(context, friendlyError(e), ok: false);
    }
  }

  Future<void> _photo(String path) async {
    final url = await WorkshopService.photoUrl(path);
    if (!mounted) return;
    if (url == null) {
      attSnack(context, 'وێنەکە نەکرایەوە', ok: false);
      return;
    }
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => Scaffold(
          backgroundColor: Colors.black,
          appBar: AppBar(backgroundColor: Colors.black, foregroundColor: Colors.white, title: const Text('وەسڵ')),
          body: InteractiveViewer(maxScale: 5, child: Center(child: Image.network(url))),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final list = _list;
    final open = list?.where((r) => r.open).toList() ?? const <Repair>[];
    final done = list?.where((r) => !r.open).toList() ?? const <Repair>[];
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        backgroundColor: _bg,
        appBar: AppBar(
          backgroundColor: _deep,
          foregroundColor: Colors.white,
          surfaceTintColor: Colors.transparent,
          title: Text(_v.label, style: const TextStyle(fontWeight: FontWeight.w900)),
          actions: [
            IconButton(tooltip: 'ئامار و بەراورد', onPressed: _stats, icon: const Icon(Icons.insights_rounded)),
          ],
        ),
        body: _error
            ? attErrorView('نەتوانرا بار بکرێت', _load)
            : list == null
            ? const Center(child: CircularProgressIndicator())
            : RefreshIndicator(
                onRefresh: _load,
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(14, 14, 14, 100),
                  children: [
                    Center(
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 760),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            _VehicleHead(v: _v),
                            _shopCard(),
                            const SizedBox(height: 12),
                            _statsButton(),
                            if (open.isNotEmpty) ...[
                              const SizedBox(height: 18),
                              _Title('کێشە ڕاپۆرتکراوەکان', Icons.report_problem_rounded, _amber),
                              for (final r in open) _OpenCard(r: r, onFix: () => _new(r)),
                            ],
                            const SizedBox(height: 18),
                            _Title('مێژووی چاکردنەوە (${done.length})', Icons.history_rounded, _deep),
                            if (done.isEmpty)
                              Padding(
                                padding: EdgeInsets.all(24),
                                child: Text(
                                  'هێشتا هیچ چاکردنەوەیەک تۆمار نەکراوە',
                                  textAlign: TextAlign.center,
                                  style: TextStyle(color: _muted),
                                ),
                              ),
                            for (final r in done)
                              RepairCard(
                                r: r,
                                repeatGap: _repeat[r.id],
                                onPhoto: r.photo == null ? null : () => _photo(r.photo!),
                                onDelete: widget.admin || r.mine ? () => _delete(r) : null,
                              ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
        floatingActionButton: list == null
            ? null
            : FloatingActionButton.extended(
                key: const Key('ws-new'),
                backgroundColor: _deep,
                foregroundColor: Colors.white,
                onPressed: () => _new(),
                icon: Icon(Icons.add_rounded, color: _gold),
                label: const Text('چاکردنەوەی نوێ', style: TextStyle(fontWeight: FontWeight.w900)),
              ),
      ),
    );
  }
}

class _Title extends StatelessWidget {
  const _Title(this.text, this.icon, this.color);
  final String text;
  final IconData icon;
  final Color color;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 8, right: 4),
    child: Row(
      children: [
        Icon(icon, size: 18, color: color),
        const SizedBox(width: 6),
        Text(
          text,
          style: TextStyle(fontWeight: FontWeight.w900, fontSize: AppText.lg, color: color),
        ),
      ],
    ),
  );
}

class _VehicleHead extends StatelessWidget {
  const _VehicleHead({required this.v});
  final WorkshopVehicle v;

  @override
  Widget build(BuildContext context) {
    Widget stat(String label, String value) => Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: const TextStyle(color: Colors.white60, fontSize: AppText.xs)),
          const SizedBox(height: 2),
          Text(
            value,
            style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: AppText.lg),
          ),
        ],
      ),
    );
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(color: AppColors.ink, borderRadius: BorderRadius.circular(AppRadius.xl)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(Icons.speed_rounded, color: _gold),
              const SizedBox(width: 10),
              Text(
                v.odometer == null ? 'کیلۆمەتر دانەنراوە' : storeQty(v.odometer!),
                style: TextStyle(
                  color: Colors.white,
                  fontFamily: AppTheme.display,
                  fontSize: v.odometer == null ? 16 : 28,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 1.2,
                ),
              ),
              if (v.odometer != null) const Text('  کم', style: TextStyle(color: Colors.white70)),
              const Spacer(),
              if (v.driver != null)
                Flexible(
                  child: Text(
                    v.driver!,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(color: Colors.white60, fontSize: AppText.sm),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              stat('ئەم مانگە', '${money(v.costMonth)} د'),
              stat('ئەمساڵ', '${money(v.costYear)} د'),
              stat('چاکردنەوەی ئەمساڵ', '${v.countYear}'),
            ],
          ),
          if (v.fuelMonth > 0 || v.kmMonth > 0) ...[
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: .07),
                borderRadius: BorderRadius.circular(AppRadius.lg),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('تێچووی تەواوی ئەم مانگە', style: TextStyle(color: Colors.white60, fontSize: AppText.xs)),
                  const SizedBox(height: 4),
                  Text(
                    '${money(v.totalMonth)} د',
                    style: TextStyle(color: _gold, fontWeight: FontWeight.w900, fontSize: AppText.xl),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    [
                      'چاکردنەوە ${money(v.costMonth)}',
                      'گاز ${storeQty(v.fuelMonth)} لیتر = ${money(v.fuelCostMonth)}',
                      '${storeQty(v.kmMonth.round())} کم',
                      if (v.perKm != null) '${money(v.perKm!)} د بۆ هەر کم',
                    ].join('  •  '),
                    style: const TextStyle(color: Colors.white70, fontSize: AppText.sm, height: 1.5),
                  ),
                ],
              ),
            ),
          ],
          if (v.oilLeft != null) ...[
            const SizedBox(height: 12),
            Container(
              decoration: BoxDecoration(color: AppColors.surface, borderRadius: BorderRadius.circular(AppRadius.md)),
              child: OilBar(left: v.oilLeft!),
            ),
          ],
        ],
      ),
    );
  }
}

class _OpenCard extends StatelessWidget {
  const _OpenCard({required this.r, required this.onFix});
  final Repair r;
  final VoidCallback onFix;

  @override
  Widget build(BuildContext context) => Container(
    margin: const EdgeInsets.only(bottom: 10),
    padding: const EdgeInsets.all(14),
    decoration: BoxDecoration(
      color: AppColors.soft(Color(0xFFFFF8EE)),
      borderRadius: BorderRadius.circular(AppRadius.lg),
      border: Border.all(color: const Color(0xFFF0C48A)),
    ),
    child: Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(r.problem, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: AppText.lg)),
              const SizedBox(height: 4),
              Text(
                '${wsDate(r.date)}${r.reportedBy.isEmpty ? '' : ' — ${r.reportedBy}'}',
                style: TextStyle(fontSize: AppText.sm, color: _muted),
              ),
            ],
          ),
        ),
        const SizedBox(width: 8),
        FilledButton(
          style: FilledButton.styleFrom(backgroundColor: _amber),
          onPressed: onFix,
          child: const Text('چاکی بکە', style: TextStyle(fontWeight: FontWeight.w800)),
        ),
      ],
    ),
  );
}

/// کارتی چاکردنەوەیەک: کلیک ← پارچەکان
class RepairCard extends StatefulWidget {
  const RepairCard({
    super.key,
    required this.r,
    this.onPhoto,
    this.onDelete,
    this.showVehicle = false,
    this.repeatGap,
  });
  final Repair r;

  /// ئەگەر هەمان کار لە ٣٠ ڕۆژدا دووبارە بووبێتەوە: چەند ڕۆژ دوای جاری پێشوو
  final int? repeatGap;
  final VoidCallback? onPhoto, onDelete;
  final bool showVehicle;

  @override
  State<RepairCard> createState() => _RepairCardState();
}

class _RepairCardState extends State<RepairCard> {
  bool _open = false;

  @override
  Widget build(BuildContext context) {
    final r = widget.r;
    final c = kindColor(r.kind);
    Widget meta(IconData i, String t) => Padding(
      padding: const EdgeInsets.only(top: 6),
      child: Row(
        children: [
          Icon(i, size: 16, color: _muted),
          const SizedBox(width: 6),
          Expanded(
            child: Text(t, style: TextStyle(fontSize: AppText.sm, color: AppColors.ink)),
          ),
        ],
      ),
    );
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(AppRadius.lg),
        border: Border.all(color: _line),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(AppRadius.lg),
        onTap: () => setState(() => _open = !_open),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(color: c.withValues(alpha: .12), borderRadius: BorderRadius.circular(AppRadius.md)),
                    child: Icon(kindIcon(r.kind), color: c, size: 21),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(r.title, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: AppText.lg)),
                        if (widget.repeatGap != null)
                          Container(
                            margin: const EdgeInsets.only(top: 3, bottom: 2),
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                            decoration: BoxDecoration(
                              color: AppColors.soft(Color(0xFFFFF1DE)),
                              borderRadius: BorderRadius.circular(AppRadius.md),
                            ),
                            child: Text(
                              'دووبارە • ${widget.repeatGap} ڕۆژ دوای جاری پێشوو',
                              style: TextStyle(color: _amber, fontWeight: FontWeight.w800, fontSize: AppText.xs),
                            ),
                          ),
                        const SizedBox(height: 2),
                        Text(
                          [
                            if (widget.showVehicle) r.vehicle,
                            r.kindName,
                            wsDate(r.date),
                            if (r.odometer != null) '${storeQty(r.odometer!)} کم',
                          ].join('  •  '),
                          style: TextStyle(fontSize: AppText.sm, color: _muted),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Text(
                        money(r.cost),
                        style: TextStyle(fontWeight: FontWeight.w900, fontSize: AppText.lg, color: AppColors.deepText),
                      ),
                      Text('دینار', style: TextStyle(fontSize: AppText.xs, color: _muted)),
                    ],
                  ),
                ],
              ),
              if (_open) ...[
                const SizedBox(height: 10),
                Divider(height: 1, color: _line),
                if (r.reported != null) meta(Icons.report_problem_outlined, 'کێشە: ${r.reported}'),
                if (r.parts.isNotEmpty) ...[
                  const SizedBox(height: 10),
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(color: AppColors.wash, borderRadius: BorderRadius.circular(AppRadius.md)),
                    child: Column(
                      children: [
                        for (final p in r.parts)
                          Padding(
                            padding: const EdgeInsets.symmetric(vertical: 3),
                            child: Row(
                              children: [
                                Expanded(
                                  child: Text.rich(
                                    TextSpan(
                                      children: [
                                        TextSpan(
                                          text: p.name,
                                          style: const TextStyle(fontWeight: FontWeight.w700),
                                        ),
                                        if (p.fromStore)
                                          TextSpan(
                                            text: '  مەخزەن',
                                            style: TextStyle(fontSize: AppText.xs, color: AppColors.brand),
                                          ),
                                      ],
                                    ),
                                  ),
                                ),
                                Text(
                                  '${storeQty(p.qty)} × ${money(p.price)}',
                                  style: TextStyle(fontSize: AppText.sm, color: _muted),
                                ),
                                const SizedBox(width: 10),
                                SizedBox(
                                  width: 86,
                                  child: Text(
                                    money(p.total),
                                    textAlign: TextAlign.left,
                                    style: const TextStyle(fontWeight: FontWeight.w800),
                                  ),
                                ),
                              ],
                            ),
                          ),
                      ],
                    ),
                  ),
                ],
                meta(Icons.handyman_rounded, 'پارچە: ${money(r.partsCost)}   •   کرێی وەستا: ${money(r.labor)}'),
                if (r.shop.isNotEmpty) meta(Icons.store_rounded, 'وەرشە/دووکان: ${r.shop}'),
                if (r.receiptNo.isNotEmpty) meta(Icons.receipt_long_rounded, 'ژمارەی وەسڵ: ${r.receiptNo}'),
                if (r.nextKm != null) meta(Icons.oil_barrel_rounded, 'گۆڕینی داهاتووی زەیت: ${storeQty(r.nextKm!)} کم'),
                if (r.doneBy.isNotEmpty) meta(Icons.person_rounded, 'تۆمارکەر: ${r.doneBy}'),
                if (r.scanned == true) meta(Icons.verified_rounded, 'ستیکەری ئۆتۆمبێل سکان کرا'),
                if (r.confirm == 'pending') meta(Icons.hourglass_top_rounded, 'چاوەڕێی پشتڕاستکردنەوەی شۆفێر'),
                if (r.confirm == 'yes') meta(Icons.task_alt_rounded, 'شۆفێر پشتڕاستی کردەوە'),
                if (r.confirm == 'no')
                  Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: Row(children: [
                      const Icon(Icons.cancel_rounded, size: 16, color: attRed),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          'شۆفێر دەڵێت ئەمە نەکراوە${(r.confirmNote ?? '').isEmpty ? '' : ': ${r.confirmNote}'}',
                          style: const TextStyle(fontSize: AppText.sm, fontWeight: FontWeight.w800, color: attRed),
                        ),
                      ),
                    ]),
                  ),
                if (r.scanned == false)
                  Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: Row(children: [
                      Icon(Icons.qr_code_2_rounded, size: 16, color: AppColors.warn),
                      const SizedBox(width: 6),
                      Text('بێ سکان (لە لیستەوە تۆمار کرا)',
                          style: TextStyle(
                              fontSize: AppText.sm, fontWeight: FontWeight.w800, color: AppColors.warn)),
                    ]),
                  ),
                if (widget.onPhoto != null || widget.onDelete != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Row(
                      children: [
                        if (widget.onPhoto != null)
                          TextButton.icon(
                            onPressed: widget.onPhoto,
                            icon: const Icon(Icons.image_rounded),
                            label: const Text('وێنەی وەسڵ'),
                          ),
                        const Spacer(),
                        if (widget.onDelete != null)
                          TextButton.icon(
                            style: TextButton.styleFrom(foregroundColor: attRed),
                            onPressed: widget.onDelete,
                            icon: const Icon(Icons.delete_outline_rounded),
                            label: const Text('سڕینەوە'),
                          ),
                      ],
                    ),
                  ),
              ] else if (r.photo != null || r.parts.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Text(
                    [
                      if (r.parts.isNotEmpty) '${r.parts.length} پارچە',
                      if (r.receiptNo.isNotEmpty) 'وەسڵ ${r.receiptNo}',
                      if (r.photo != null) 'وێنەی وەسڵ',
                    ].join('  •  '),
                    style: TextStyle(fontSize: AppText.sm, color: AppColors.brand, fontWeight: FontWeight.w700),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

// ═══════════════════════════════════════════════════════════════════
// 📊 ڕاپۆرتی تێچوو
// ═══════════════════════════════════════════════════════════════════
class WorkshopReportScreen extends StatefulWidget {
  const WorkshopReportScreen({super.key});

  @override
  State<WorkshopReportScreen> createState() => _WorkshopReportScreenState();
}

class _WorkshopReportScreenState extends State<WorkshopReportScreen> {
  int _range = 0; // 0 ئەم مانگە، 1 مانگی پێشوو، 2 ئەمساڵ
  List<VehicleCost>? _rows;
  List<Repair>? _all;
  bool _error = false;

  (DateTime, DateTime) get _span {
    final n = DateTime.now();
    return switch (_range) {
      1 => (DateTime(n.year, n.month - 1), DateTime(n.year, n.month, 0)),
      2 => (DateTime(n.year), DateTime(n.year, 12, 31)),
      _ => (DateTime(n.year, n.month), DateTime(n.year, n.month + 1, 0)),
    };
  }

  @override
  void initState() {
    super.initState();
    _load();
  }

  /// [keep]: دوای گەڕانەوە لە پەڕەیەک لیستەکە نامێنێتە بەتاڵ (شوێنی سکڕۆڵ دەمێنێت)
  Future<void> _load({bool keep = false}) async {
    if (!keep) setState(() => _rows = null);
    try {
      final (a, b) = _span;
      final r = await Future.wait([WorkshopService.summary(a, b), WorkshopService.history(limit: 1000)]);
      if (!mounted) return;
      setState(() {
        _rows = r[0] as List<VehicleCost>;
        _all = [
          for (final x in r[1] as List<Repair>)
            if (!x.open && !x.date.isBefore(a) && !x.date.isAfter(b)) x,
        ];
        _error = false;
      });
    } catch (_) {
      if (mounted) setState(() => _error = true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final rows = _rows;
    final total = rows?.fold<num>(0, (a, r) => a + r.total) ?? 0;
    final parts = rows?.fold<num>(0, (a, r) => a + r.parts) ?? 0;
    final labor = rows?.fold<num>(0, (a, r) => a + r.labor) ?? 0;
    final fuel = rows?.fold<num>(0, (a, r) => a + r.fuelCost) ?? 0;
    final top = rows == null || rows.isEmpty ? 1 : rows.map((r) => r.all).reduce((a, b) => a > b ? a : b);
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        backgroundColor: _bg,
        appBar: AppBar(
          backgroundColor: _deep,
          foregroundColor: Colors.white,
          title: const Text('ڕاپۆرتی تێچووی وەرشە', style: TextStyle(fontWeight: FontWeight.w900)),
        ),
        body: _error
            ? attErrorView('نەتوانرا بار بکرێت', _load)
            : ListView(
                padding: const EdgeInsets.all(14),
                children: [
                  Center(
                    child: SegmentedButton<int>(
                      segments: const [
                        ButtonSegment(value: 0, label: Text('ئەم مانگە')),
                        ButtonSegment(value: 1, label: Text('مانگی پێشوو')),
                        ButtonSegment(value: 2, label: Text('ئەمساڵ')),
                      ],
                      selected: {_range},
                      onSelectionChanged: (s) {
                        _range = s.first;
                        _load();
                      },
                    ),
                  ),
                  const SizedBox(height: 14),
                  if (rows == null)
                    const Padding(
                      padding: EdgeInsets.all(40),
                      child: Center(child: CircularProgressIndicator()),
                    )
                  else ...[
                    Container(
                      padding: const EdgeInsets.all(18),
                      decoration: BoxDecoration(color: _deep, borderRadius: BorderRadius.circular(AppRadius.xl)),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text('کۆی تێچوو (چاکردنەوە + گاز)', style: TextStyle(color: Colors.white70)),
                          Text(
                            '${money(total + fuel)} دینار',
                            style: TextStyle(
                              color: Colors.white,
                              fontFamily: AppTheme.display,
                              fontSize: AppText.h1,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          const SizedBox(height: 6),
                          Text(
                            'پارچە: ${money(parts)}   •   کرێی وەستا: ${money(labor)}   •   گاز: ${money(fuel)}',
                            style: TextStyle(color: _gold, fontWeight: FontWeight.w700),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 14),
                    if (rows.isEmpty)
                      const Padding(
                        padding: EdgeInsets.all(30),
                        child: Text('لەم ماوەیەدا هیچ چاکردنەوە و گازێک نییە', textAlign: TextAlign.center),
                      ),
                    for (final r in rows)
                      Container(
                        margin: const EdgeInsets.only(bottom: 8),
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: AppColors.surface,
                          borderRadius: BorderRadius.circular(AppRadius.lg),
                          border: Border.all(color: _line),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Row(
                              children: [
                                Expanded(
                                  child: Text(r.vehicle, style: const TextStyle(fontWeight: FontWeight.w900)),
                                ),
                                Text('${money(r.all)} د', style: const TextStyle(fontWeight: FontWeight.w900)),
                              ],
                            ),
                            const SizedBox(height: 8),
                            ClipRRect(
                              borderRadius: BorderRadius.circular(6),
                              child: LinearProgressIndicator(
                                value: top <= 0 ? 0 : (r.all / top).toDouble(),
                                minHeight: 8,
                                backgroundColor: AppColors.wash,
                                color: AppColors.brand,
                              ),
                            ),
                            const SizedBox(height: 6),
                            Text(
                              [
                                '${r.repairs} چاکردنەوە',
                                'پارچە ${money(r.parts)}',
                                'وەستا ${money(r.labor)}',
                                if (r.fuelLiters > 0) 'گاز ${storeQty(r.fuelLiters)} لیتر = ${money(r.fuelCost)}',
                                if (r.perKm != null) '${money(r.perKm!)} د بۆ هەر کم',
                                if (r.downDays > 0) '${r.downDays} ڕۆژ وەستاو',
                                if (r.repeats > 0) '${r.repeats} چاکردنەوەی دووبارە',
                              ].join('  •  '),
                              style: TextStyle(fontSize: AppText.sm, color: _muted),
                            ),
                          ],
                        ),
                      ),
                    if ((_all ?? const []).isNotEmpty) ...[
                      const SizedBox(height: 10),
                      _Title('هەموو چاکردنەوەکان', Icons.list_alt_rounded, _deep),
                      for (final r in _all!) RepairCard(r: r, showVehicle: true),
                    ],
                  ],
                ],
              ),
      ),
    );
  }
}

// ── بەرپرسانی وەرشە (ئەدمین) ──
class _StaffSheet extends StatefulWidget {
  const _StaffSheet();

  @override
  State<_StaffSheet> createState() => _StaffSheetState();
}

class _StaffSheetState extends State<_StaffSheet> {
  List<(String, String, bool)>? _list;
  String? _err;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final l = await WorkshopService.staff();
      if (mounted) setState(() => _list = l);
    } catch (e) {
      if (mounted) setState(() => _err = friendlyError(e));
    }
  }

  @override
  Widget build(BuildContext context) => StoreSheet(
    title: 'بەرپرسانی وەرشە',
    subtitle: 'کێ دەتوانێت چاکردنەوەی ئۆتۆمبێل تۆمار بکات',
    icon: Icons.engineering_rounded,
    children: [
      Text(
        'ئەو چاودێرانەی لێرە هەڵیاندەبژێریت دەتوانن چاکردنەوەی ئۆتۆمبێل تۆمار بکەن و مێژووەکەی ببینن.',
        style: TextStyle(color: _muted, height: 1.5),
      ),
      const SizedBox(height: 8),
      if (_err != null) storeError(_err!),
      if (_list == null && _err == null)
        const Padding(
          padding: EdgeInsets.all(20),
          child: Center(child: CircularProgressIndicator()),
        ),
      for (final (id, name, on) in _list ?? const <(String, String, bool)>[])
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: Text(name, style: const TextStyle(fontWeight: FontWeight.w700)),
          value: on,
          onChanged: (v) async {
            final r = await WorkshopService.setStaff(id, v);
            if (r == 'ok') {
              _load();
            } else if (mounted) {
              setState(() => _err = WorkshopService.message(r));
            }
          },
        ),
      if (_list != null && _list!.isEmpty) Text('هیچ چاودێرێک نییە', style: TextStyle(color: _muted)),
    ],
  );
}
