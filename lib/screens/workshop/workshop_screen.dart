// lib/screens/workshop/workshop_screen.dart
//
// 🔧 وەرشە: لیستی ئۆتۆمبێلەکان ← سکانی QR ـی ستیکەر ← مێژووی چاکردنەوەکانی ← تۆماری نوێ.
import '../receipts_screen.dart';
import 'package:flutter/material.dart';

import '../../services/attendance_service.dart';
import '../../services/file_export.dart';
import '../../services/hub_pdf.dart';
import '../../services/ops_reports.dart';
import '../../services/store_report.dart' show ReportRange, ReportSpan;
import '../reports/report_kit.dart';
import '../../services/store_service.dart';
import '../../services/workshop_service.dart';
import '../../theme.dart';
import '../attendance_widgets.dart';
import '../qr_scan_screen.dart';
import '../store/store_screen.dart' show StoreSheet, storeError;
import '../../services/repair_request_service.dart';
import 'repair_form_screen.dart';
import 'repair_requests_screen.dart';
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

enum _WsFilter { all, shop, open, oil }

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
  int _pendingReq = 0;
  List<RepeatRepair> _repeats = const [];
  bool _error = false;
  final _search = TextEditingController();
  _WsFilter _filter = _WsFilter.all;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  static bool _oilDue(WorkshopVehicle v) => v.oilLeft != null && v.oilLeft! <= 500;

  bool _match(WorkshopVehicle v, _WsFilter f) => switch (f) {
    _WsFilter.all => true,
    _WsFilter.shop => v.inShop,
    _WsFilter.open => v.openCount > 0,
    _WsFilter.oil => _oilDue(v),
  };

  /// ئەوانەی گرنگترن لە سەرەوە: وەستاو ← کێشە ← زەیت ← ناو
  List<WorkshopVehicle> _visible(List<WorkshopVehicle> all) {
    final q = _search.text.trim().toLowerCase();
    int rank(WorkshopVehicle v) => v.inShop ? 0 : v.openCount > 0 ? 1 : _oilDue(v) ? 2 : 3;
    return [
      for (final v in all)
        if (_match(v, _filter) &&
            (q.isEmpty || '${v.name} ${v.plate ?? ''} ${v.driver ?? ''} ${vehicleCode(v.id)}'.toLowerCase().contains(q)))
          v,
    ]..sort((a, b) => rank(a).compareTo(rank(b)));
  }

  /// دوگمەی خێرا: لە مۆبایل ئایکۆن لە سەرەوە، لە شاشەی پان ئایکۆن لە تەنیشت
  Widget _quick(IconData icon, String label, Color c, VoidCallback onTap, {Key? key, required bool wide}) {
    final ic = Container(
      width: 40,
      height: 40,
      decoration: BoxDecoration(color: c.withValues(alpha: .12), borderRadius: BorderRadius.circular(AppRadius.md)),
      child: Icon(icon, color: c, size: 22),
    );
    final tx = Text(
      label,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: TextStyle(fontWeight: FontWeight.w800, fontSize: wide ? AppText.md : AppText.sm),
    );
    return Expanded(
      child: Material(
        key: key,
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(AppRadius.lg),
        child: InkWell(
          borderRadius: BorderRadius.circular(AppRadius.lg),
          onTap: onTap,
          child: Container(
            padding: EdgeInsets.symmetric(vertical: 12, horizontal: wide ? 14 : 6),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(AppRadius.lg),
              border: Border.all(color: _line),
            ),
            child: wide
                ? Row(children: [ic, const SizedBox(width: 12), Expanded(child: tx), Icon(Icons.chevron_right_rounded, color: _muted)])
                : Column(children: [ic, const SizedBox(height: 6), tx]),
          ),
        ),
      ),
    );
  }

  Widget _kpi(IconData icon, String label, int n, Color c, _WsFilter f) {
    final on = _filter == f;
    return Expanded(
      child: Material(
        color: on ? Color.alphaBlend(c.withValues(alpha: .1), AppColors.surface) : AppColors.surface,
        borderRadius: BorderRadius.circular(AppRadius.xl),
        child: InkWell(
          key: Key('ws-kpi-${f.name}'),
          borderRadius: BorderRadius.circular(AppRadius.xl),
          onTap: () => setState(() => _filter = on ? _WsFilter.all : f),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 12),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(AppRadius.xl),
              border: Border.all(color: on ? c : _line, width: on ? 1.6 : 1),
            ),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(icon, color: n > 0 ? c : _muted, size: 24),
                const SizedBox(height: 6),
                Text('$n',
                    style: TextStyle(fontSize: AppText.h2, height: 1.2, fontWeight: FontWeight.w900, color: n > 0 ? c : _muted)),
                const SizedBox(height: 2),
                Text(label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: AppText.sm, fontWeight: FontWeight.w700, color: _muted)),
              ],
            ),
          ),
        ),
      ),
    );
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
      final q = await RepairRequestService.list();
      if (mounted) setState(() => _pendingReq = q.where((r) => r.pending).length);
    } catch (e) {
      debugPrint('⚠️ repair requests count: $e');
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

  Future<void> _requests() async {
    await Navigator.of(context).push(MaterialPageRoute(builder: (_) => const RepairRequestsScreen()));
    if (mounted) await _load();
  }

  void _report() => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const WorkshopReportScreen()));

  Widget _searchField() => TextField(
        key: const Key('ws-search'),
        controller: _search,
        onChanged: (_) => setState(() {}),
        decoration: InputDecoration(
          hintText: 'گەڕان: ناو، ژمارە، تابلۆ یان شۆفێر',
          prefixIcon: const Icon(Icons.search_rounded),
          suffixIcon: _search.text.isEmpty
              ? null
              : IconButton(
                  tooltip: 'سڕینەوەی گەڕان',
                  icon: const Icon(Icons.close_rounded),
                  onPressed: () => setState(_search.clear),
                ),
          filled: true,
          fillColor: AppColors.surface,
          border: OutlineInputBorder(borderRadius: BorderRadius.circular(AppRadius.lg), borderSide: BorderSide(color: _line)),
          enabledBorder:
              OutlineInputBorder(borderRadius: BorderRadius.circular(AppRadius.lg), borderSide: BorderSide(color: _line)),
        ),
      );

  /// ناوەڕۆک: لە شاشەی پان خەرجی و ژمارەکان لە یەک ڕیزدا و ئۆتۆمبێلەکان ٢ یان ٣ ستوون
  Widget _content(List<WorkshopVehicle> list, List<WorkshopVehicle> shown, double width) {
    final wide = width >= 900;
    final cols = width >= 1180 ? 3 : (width >= 720 ? 2 : 1);
    const gap = 10.0;
    List<Widget> spaced(List<Widget> l) => [
          for (var i = 0; i < l.length; i++) ...[if (i > 0) const SizedBox(width: gap), l[i]],
        ];
    final kpis = spaced([
      _kpi(Icons.local_shipping_rounded, 'هەموو', list.length, AppColors.brand, _WsFilter.all),
      _kpi(Icons.car_repair_rounded, 'وەستاو', list.where((v) => v.inShop).length, attRed, _WsFilter.shop),
      _kpi(Icons.report_problem_rounded, 'کێشە', list.fold<int>(0, (a, v) => a + v.openCount), _amber, _WsFilter.open),
      _kpi(Icons.oil_barrel_rounded, 'زەیت', list.where(_oilDue).length, const Color(0xFFB8860B), _WsFilter.oil),
    ]);
    final quick = spaced([
      _quick(
        Icons.move_to_inbox_rounded,
        _pendingReq > 0 ? 'داواکاری ($_pendingReq)' : 'داواکاری',
        _pendingReq > 0 ? attRed : const Color(0xFF6A5ACD),
        _requests,
        key: const Key('ws-q-requests'),
        wide: wide,
      ),
      _quick(Icons.insights_rounded, wide ? 'ڕاپۆرتی تێچوو' : 'ڕاپۆرت', AppColors.brand, _report,
          key: const Key('ws-q-report'), wide: wide),
      _quick(Icons.qr_code_2_rounded, wide ? 'ستیکەری QR' : 'ستیکەر', const Color(0xFF6A4FB3), _stickers,
          key: const Key('ws-q-stickers'), wide: wide),
      if (widget.admin)
        _quick(Icons.manage_accounts_rounded, 'بەرپرسان', _amber, _staff, key: const Key('ws-q-staff'), wide: wide),
    ]);
    final title = Row(
      mainAxisSize: wide ? MainAxisSize.min : MainAxisSize.max,
      children: [
        const Text('ئۆتۆمبێلەکان', style: TextStyle(fontWeight: FontWeight.w900, fontSize: AppText.xl)),
        const SizedBox(width: 8),
        Text(
          shown.length == list.length ? '${list.length}' : '${shown.length} لە ${list.length}',
          style: TextStyle(color: _muted, fontSize: AppText.sm),
        ),
        if (!wide) const Spacer(),
        if (_filter != _WsFilter.all)
          TextButton.icon(
            key: const Key('ws-clear-filter'),
            onPressed: () => setState(() => _filter = _WsFilter.all),
            icon: const Icon(Icons.filter_alt_off_rounded, size: 18),
            label: const Text('لابردنی فلتەر'),
          ),
      ],
    );
    return ListView(
      padding: EdgeInsets.fromLTRB(wide ? 24 : 14, 14, wide ? 24 : 14, 24),
      children: [
        Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 1240),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (widget.admin) const DenialsBanner(src: 'repair'),
                if (wide)
                  IntrinsicHeight(
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Expanded(child: _Hero(list: list)),
                        const SizedBox(width: gap),
                        Expanded(child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: kpis)),
                      ],
                    ),
                  )
                else ...[
                  _Hero(list: list),
                  const SizedBox(height: gap),
                  Row(children: kpis),
                ],
                const SizedBox(height: gap),
                Row(children: quick),
                const SizedBox(height: 18),
                if (_repeats.isNotEmpty) ...[_repeatCard(list), const SizedBox(height: 18)],
                if (wide)
                  Row(children: [title, const SizedBox(width: 24), Expanded(child: _searchField())])
                else ...[
                  _searchField(),
                  const SizedBox(height: 12),
                  title,
                ],
                const SizedBox(height: 12),
                if (shown.isEmpty)
                  Padding(
                    padding: const EdgeInsets.all(40),
                    child: Column(children: [
                      Icon(list.isEmpty ? Icons.local_shipping_outlined : Icons.search_off_rounded, size: 44, color: _muted),
                      const SizedBox(height: 10),
                      Text(
                        list.isEmpty
                            ? 'هیچ ئۆتۆمبێلێک نییە. ئەدمین لە بەشی ئۆتۆمبێلەکان زیادی دەکات.'
                            : 'هیچ ئۆتۆمبێلێک لەگەڵ ئەم گەڕان و فلتەرە ناگونجێت.',
                        textAlign: TextAlign.center,
                        style: TextStyle(color: _muted),
                      ),
                    ]),
                  ),
                for (var i = 0; i < shown.length; i += cols)
                  Padding(
                    padding: const EdgeInsets.only(bottom: gap),
                    child: IntrinsicHeight(
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: spaced([
                          for (var j = i; j < i + cols; j++)
                            Expanded(
                              child: j < shown.length
                                  ? _VehicleTile(v: shown[j], onTap: () => _open(shown[j]))
                                  : const SizedBox.shrink(),
                            ),
                        ]),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final list = _vehicles;
    final shown = list == null ? const <WorkshopVehicle>[] : _visible(list);
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        backgroundColor: _bg,
        appBar: AppBar(
          backgroundColor: _deep,
          foregroundColor: Colors.white,
          surfaceTintColor: Colors.transparent,
          centerTitle: false,
          title: const Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('وەرشە', style: TextStyle(fontWeight: FontWeight.w900)),
              Text('چاککردنەوە و زەیتی ئۆتۆمبێلەکان',
                  style: TextStyle(fontSize: AppText.sm, color: Colors.white70, fontWeight: FontWeight.w500)),
            ],
          ),
          actions: [
            IconButton(
              key: const Key('ws-q-reload'),
              tooltip: 'نوێکردنەوە',
              onPressed: _load,
              icon: const Icon(Icons.refresh_rounded),
            ),
            const SizedBox(width: 6),
          ],
        ),
        body: _error
            ? attErrorView('نەتوانرا بار بکرێت', _load)
            : list == null
            ? const Center(child: CircularProgressIndicator())
            : RefreshIndicator(
                onRefresh: _load,
                child: LayoutBuilder(builder: (context, box) => _content(list, shown, box.maxWidth)),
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
    final fuel = list.fold<num>(0, (a, v) => a + v.fuelCostMonth);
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
        mainAxisAlignment: MainAxisAlignment.center,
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
    final c = v.inShop
        ? attRed
        : v.openCount > 0
            ? _amber
            : AppColors.brand;
    final calm = !v.inShop && v.openCount == 0;
    Widget tag(String t, Color c) => Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
          decoration: BoxDecoration(color: c.withValues(alpha: .1), borderRadius: BorderRadius.circular(AppRadius.xl)),
          child: Text(t, style: TextStyle(color: c, fontWeight: FontWeight.w800, fontSize: AppText.sm)),
        );
    return Material(
      color: AppColors.surface,
      borderRadius: BorderRadius.circular(AppRadius.xl),
      child: InkWell(
        borderRadius: BorderRadius.circular(AppRadius.xl),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(AppRadius.xl),
            border: Border.all(color: calm ? _line : c.withValues(alpha: .45), width: calm ? 1 : 1.4),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Container(
                    width: 48,
                    height: 48,
                    decoration: BoxDecoration(
                      color: calm ? AppColors.mint : c.withValues(alpha: .12),
                      borderRadius: BorderRadius.circular(AppRadius.lg),
                    ),
                    child: Icon(v.inShop ? Icons.car_repair_rounded : Icons.local_shipping_rounded, color: c),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          v.label,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontWeight: FontWeight.w900,
                            fontSize: AppText.xl,
                            color: v.active ? AppColors.ink : _muted,
                          ),
                        ),
                        Text(
                          // \u200f: بێ ئەمە «KV-0002 • 45,000 کم» بە پێچەوانە ڕیز دەبێت
                          [
                            vehicleCode(v.id),
                            if (v.odometer != null) '${storeQty(v.odometer!)} کم',
                            if (v.driver != null) v.driver!,
                          ].join('\u200f  •  \u200f'),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(fontSize: AppText.sm, color: _muted),
                        ),
                      ],
                    ),
                  ),
                  Icon(Icons.chevron_right_rounded, color: _muted),
                ],
              ),
              if (!calm) ...[
                const SizedBox(height: 10),
                Wrap(spacing: 6, runSpacing: 6, children: [
                  if (v.inShop) tag('وەستاوە • ${v.shopDays} ڕۆژ', attRed),
                  if (v.openCount > 0) tag('${v.openCount} کێشە', _amber),
                ]),
              ],
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                decoration: BoxDecoration(color: AppColors.wash, borderRadius: BorderRadius.circular(AppRadius.md)),
                child: v.countYear == 0 && v.costYear == 0
                    ? Row(children: [
                        Icon(Icons.task_alt_rounded, size: 18, color: _muted),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text('ئەمساڵ هیچ چاکردنەوەیەکی نییە',
                              style: TextStyle(fontSize: AppText.sm, color: _muted, fontWeight: FontWeight.w600)),
                        ),
                      ])
                    : Row(
                        children: [
                          _stat('ئەم مانگە', '${money(v.costMonth)} د'),
                          _stat('ئەمساڵ', '${money(v.costYear)} د'),
                          _stat('چاکردنەوە', '${v.countYear}'),
                        ],
                      ),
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
        FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(value, maxLines: 1, style: const TextStyle(fontWeight: FontWeight.w900, fontSize: AppText.md)),
        ),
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

  /// داواکاری شۆفێر بۆ ئەم ئۆتۆمبێلە: id ← داواکاری (دۆخ، بینین، ڕەتکردنەوە)
  Map<int, RepairRequest> _reqs = const {};
  bool _seenSent = false;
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
      await _loadRequests();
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
    await _loadRequests();
  }

  Future<void> _loadRequests() async {
    try {
      var q = await RepairRequestService.list(vehicle: _v.id);
      // کردنەوەی پەڕەکە = وەرشە داواکارییە نوێکانی بینی (یەک جار تۆمار دەکرێت)
      if (!_seenSent && widget.preview == null && q.any((r) => r.isNew)) {
        _seenSent = true;
        for (final r in q.where((r) => r.isNew)) {
          try {
            await RepairRequestService.markSeen(r.id);
          } catch (e) {
            debugPrint('⚠️ mark seen: $e');
          }
        }
        q = await RepairRequestService.list(vehicle: _v.id);
      }
      if (mounted) setState(() => _reqs = {for (final r in q) r.id: r});
    } catch (e) {
      debugPrint('⚠️ vehicle requests: $e');
    }
  }

  Future<void> _decide(Future<void> Function() f, String ok) async {
    try {
      await f();
      if (mounted) attSnack(context, ok);
      await _loadRequests();
    } catch (e) {
      if (mounted) attSnack(context, friendlyError(e, 'نەکرا'), ok: false);
    }
  }

  Future<void> _rejectReq(RepairRequest r) async {
    final res = await askRepairRejectReason(context, r);
    if (res == null) return;
    await _decide(
      () => RepairRequestService.reject(r.id, reason: res.$1, note: res.$2.isEmpty ? null : res.$2),
      'ڕەتکرایەوە و شۆفێر ئاگادار کرایەوە',
    );
  }

  /// کردنەوەی داواکاری وەک پەڕەی تەواو؛ لەوێ قبوڵ / ڕەت / چاکی بکە
  Future<void> _openReq(Repair r, RepairRequest q) async {
    final res = await openRepairRequest(context, q, canDecide: q.pending, canFix: r.open);
    if (!mounted) return;
    if (res == 'fix') {
      await _new(r);
    } else if (res == 'changed') {
      await _loadRequests();
    }
  }

  /// کارتی کێشەی ڕاپۆرتکراو: دۆخ + قبوڵ / ڕەتکردنەوە / چاکی بکە (لە شاشەی پان هەر سێکیان لە یەک ڕیزدا)
  Widget _requestCard(Repair r, RepairRequest q) {
    const h = Size.fromHeight(46);
    final fix = FilledButton.icon(
      key: Key('ws-req-fix-${r.id}'),
      style: FilledButton.styleFrom(backgroundColor: _amber, minimumSize: h),
      onPressed: () => _new(r),
      icon: const Icon(Icons.build_rounded, size: 18),
      label: const Text('چاکی بکە', style: TextStyle(fontWeight: FontWeight.w900)),
    );
    final decide = [
      Expanded(
        child: OutlinedButton.icon(
          key: Key('ws-req-accept-${r.id}'),
          style: OutlinedButton.styleFrom(
              minimumSize: h, foregroundColor: AppColors.present, side: BorderSide(color: AppColors.present)),
          onPressed: () => _decide(() => RepairRequestService.accept(r.id), 'قبوڵکرا و شۆفێر ئاگادار کرایەوە'),
          icon: const Icon(Icons.thumb_up_alt_rounded, size: 18),
          label: const Text('قبوڵ', style: TextStyle(fontWeight: FontWeight.w800)),
        ),
      ),
      const SizedBox(width: 8),
      Expanded(
        child: OutlinedButton.icon(
          key: Key('ws-req-reject-${r.id}'),
          style: OutlinedButton.styleFrom(minimumSize: h, foregroundColor: attRed, side: const BorderSide(color: attRed)),
          onPressed: () => _rejectReq(q),
          icon: const Icon(Icons.block_rounded, size: 18),
          label: const Text('ڕەتکردنەوە', style: TextStyle(fontWeight: FontWeight.w800)),
        ),
      ),
    ];
    return RepairRequestCard(
      key: Key('ws-req-${r.id}'),
      r: q,
      onTap: () => _openReq(r, q),
      actions: !q.pending
          ? fix
          : _wide
              ? Row(children: [Expanded(flex: 2, child: fix), const SizedBox(width: 8), ...decide])
              : Column(children: [Row(children: decide), const SizedBox(height: 8), fix]),
    );
  }

  bool get _wide => MediaQuery.sizeOf(context).width >= 1000;

  Widget _newButton() => SizedBox(
        height: 54,
        width: double.infinity,
        child: FilledButton.icon(
          key: const Key('ws-new'),
          style: FilledButton.styleFrom(
            backgroundColor: _deep,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppRadius.lg)),
          ),
          onPressed: () => _new(),
          icon: Icon(Icons.add_rounded, color: _gold),
          label: const Text('چاکردنەوەی نوێ', style: TextStyle(fontSize: AppText.lg, fontWeight: FontWeight.w900)),
        ),
      );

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
    final rejected = [for (final q in _reqs.values) if (q.rejected) q]..sort((a, b) => b.createdAt.compareTo(a.createdAt));
    final waiting = open.where((r) => _reqs[r.id]?.pending ?? false).length;
    final wide = _wide;
    final side = [_VehicleHead(v: _v), _shopCard(), const SizedBox(height: 12), _statsButton()];
    final main = [
      if (open.isNotEmpty) ...[
        _Title(
          waiting > 0 ? 'کێشە ڕاپۆرتکراوەکان ($waiting چاوەڕێی بڕیارە)' : 'کێشە ڕاپۆرتکراوەکان',
          Icons.report_problem_rounded,
          _amber,
        ),
        for (final r in open)
          _reqs[r.id] == null ? _OpenCard(r: r, onFix: () => _new(r)) : _requestCard(r, _reqs[r.id]!),
        const SizedBox(height: 18),
      ],
      if (rejected.isNotEmpty) ...[
        _Title('داواکاری ڕەتکراوە (${rejected.length})', Icons.block_rounded, attRed),
        for (final q in rejected)
          RepairRequestCard(key: Key('ws-rej-${q.id}'), r: q, onTap: () => openRepairRequest(context, q)),
        const SizedBox(height: 18),
      ],
      _Title('مێژووی چاکردنەوە (${done.length})', Icons.history_rounded, AppColors.deepText),
      if (done.isEmpty)
        Container(
          padding: const EdgeInsets.symmetric(vertical: 36, horizontal: 20),
          decoration: BoxDecoration(
            color: AppColors.surface,
            borderRadius: BorderRadius.circular(AppRadius.xl),
            border: Border.all(color: _line),
          ),
          child: Column(children: [
            Icon(Icons.handyman_outlined, size: 40, color: _muted),
            const SizedBox(height: 10),
            const Text('هێشتا هیچ چاکردنەوەیەک تۆمار نەکراوە',
                textAlign: TextAlign.center, style: TextStyle(fontWeight: FontWeight.w800)),
            const SizedBox(height: 4),
            Text('هەر چاکردنەوەیەک تۆماری بکەیت لێرە دەمێنێتەوە.',
                textAlign: TextAlign.center, style: TextStyle(color: _muted, fontSize: AppText.sm)),
          ]),
        ),
      for (final r in done)
        RepairCard(
          r: r,
          repeatGap: _repeat[r.id],
          onPhoto: r.photo == null ? null : () => _photo(r.photo!),
          onDelete: widget.admin || r.mine ? () => _delete(r) : null,
        ),
    ];
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        backgroundColor: _bg,
        appBar: AppBar(
          backgroundColor: _deep,
          foregroundColor: Colors.white,
          surfaceTintColor: Colors.transparent,
          centerTitle: false,
          title: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(_v.label, style: const TextStyle(fontWeight: FontWeight.w900)),
              Text(vehicleCode(_v.id), style: const TextStyle(fontSize: AppText.sm, color: Colors.white70)),
            ],
          ),
        ),
        body: _error
            ? attErrorView('نەتوانرا بار بکرێت', _load)
            : list == null
            ? const Center(child: CircularProgressIndicator())
            : RefreshIndicator(
                onRefresh: _load,
                child: ListView(
                  padding: EdgeInsets.fromLTRB(wide ? 24 : 14, 14, wide ? 24 : 14, 28),
                  children: [
                    Center(
                      child: ConstrainedBox(
                        constraints: BoxConstraints(maxWidth: wide ? 1240 : 760),
                        child: wide
                            ? Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  SizedBox(
                                    width: 400,
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.stretch,
                                      children: [...side, const SizedBox(height: 12), _newButton()],
                                    ),
                                  ),
                                  const SizedBox(width: 20),
                                  Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: main)),
                                ],
                              )
                            : Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [...side, const SizedBox(height: 18), ...main],
                              ),
                      ),
                    ),
                  ],
                ),
              ),
        bottomNavigationBar: list == null || wide
            ? null
            : SafeArea(
                child: Container(
                  padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
                  decoration: BoxDecoration(color: AppColors.surface, border: Border(top: BorderSide(color: _line))),
                  child: Align(
                    heightFactor: 1,
                    child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 520), child: _newButton()),
                  ),
                ),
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
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(AppRadius.xl),
        gradient: LinearGradient(colors: [AppColors.ink, _deep], begin: Alignment.topRight, end: Alignment.bottomLeft),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (v.driver != null) ...[
            Row(children: [
              const Icon(Icons.person_rounded, color: Colors.white70, size: 20),
              const SizedBox(width: 10),
              Expanded(
                child: Text(v.driver!,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700)),
              ),
            ]),
            const SizedBox(height: 10),
          ],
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
            ],
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              stat('ئەم مانگە', '${money(v.costMonth)} د'),
              stat('ئەمساڵ', '${money(v.costYear)} د'),
              stat('چاکردنەوە', '${v.countYear}'),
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
  const WorkshopReportScreen({super.key, this.initial, this.preview});
  final ReportRange? initial;

  /// بۆ تاقیکردنەوە: تێچووی ئۆتۆمبێلەکان و چاکردنەوەکان بەبێ سێرڤەر
  final (List<VehicleCost>, List<Repair>)? preview;

  @override
  State<WorkshopReportScreen> createState() => _WorkshopReportScreenState();
}

enum _WsTab { vehicles, kinds, shops, repairs }

class _WorkshopReportScreenState extends State<WorkshopReportScreen> {
  late ReportRange _range = widget.initial ?? ReportRange.of(ReportSpan.month, DateTime.now());
  WorkshopReport? _r;
  List<VehicleCost>? _rows;
  List<Repair>? _all;
  Object? _error;
  _WsTab _tab = _WsTab.vehicles;
  int _seq = 0;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final my = ++_seq;
    setState(() => _error = null);
    try {
      final a = _range.from, b = _range.to;
      final r = await Future.wait([
        WorkshopReport.loader(_range),
        if (widget.preview case final p?) Future.value(p.$1) else WorkshopService.summary(a, b),
        if (widget.preview case final p?) Future.value(p.$2) else WorkshopService.history(limit: 1000),
      ]);
      if (!mounted || my != _seq) return;
      setState(() {
        _r = r[0] as WorkshopReport;
        _rows = r[1] as List<VehicleCost>;
        _all = [
          for (final x in r[2] as List<Repair>)
            if (!x.open && !x.date.isBefore(a) && !x.date.isAfter(b)) x,
        ];
      });
    } catch (e) {
      if (mounted && my == _seq) setState(() => _error = e);
    }
  }

  void _go(ReportRange r) {
    setState(() {
      _range = r;
      _r = null;
    });
    _load();
  }

  num get _fuelCost => (_rows ?? const <VehicleCost>[]).fold<num>(0, (a, r) => a + r.fuelCost);

  Future<void> _pdf() async {
    final r = _r;
    final rows = _rows ?? const <VehicleCost>[];
    if (r == null) return;
    try {
      final bytes = await HubPdf.build(
        heading: 'ڕاپۆرتی وەرشە',
        period: _range.label,
        kpis: [
          HubPdfKpi('تێچووی چاکردنەوە', '${money(r.cost)} د.', reportDelta(r.cost, r.prevCost, _range.prevLabel).text),
          HubPdfKpi('چاکردنەوە', '${r.repairs}', '${r.vehicleCount} ئۆتۆمبێل'),
          HubPdfKpi('پارچە', '${money(r.parts)} د.'),
          HubPdfKpi('کرێی وەستا', '${money(r.labor)} د.'),
          if (_fuelCost > 0) HubPdfKpi('تێچووی گاز', '${money(_fuelCost)} د.'),
          HubPdfKpi('کراوە', '${r.open}', r.openOld > 0 ? '${r.openOld} زیاتر لە ٧ ڕۆژ' : ''),
        ],
        attention: [
          if (r.openOld > 0) '${r.openOld} چاکردنەوە زیاتر لە ٧ ڕۆژە کراوەیە و تەواو نەکراوە',
          for (final v in rows)
            if (v.repeats > 0) '${v.vehicle}: ${v.repeats} چاکردنەوەی دووبارە لەم ماوەیەدا',
          for (final v in rows)
            if (v.downDays >= 3) '${v.vehicle}: ${v.downDays} ڕۆژ وەستاو بووە',
        ],
        tables: [
          HubPdfTable(
            'تێچوو بەپێی ئۆتۆمبێل',
            const ['ئۆتۆمبێل', 'چاکردنەوە', 'پارچە', 'وەستا', 'گاز', 'کۆ', 'ڕۆژی وەستاو'],
            [
              for (final v in rows)
                [
                  v.vehicle,
                  '${v.repairs}',
                  money(v.parts),
                  money(v.labor),
                  v.fuelLiters > 0 ? '${storeQty(v.fuelLiters)} ل = ${money(v.fuelCost)}' : '—',
                  money(v.all),
                  v.downDays > 0 ? '${v.downDays}' : '—',
                ],
            ],
          ),
          HubPdfTable(
            'بەپێی جۆری کار',
            const ['جۆر', 'ژمارە', 'تێچوو'],
            [for (final k in r.kinds) [repairKinds[k.kind] ?? k.kind, '${k.n}', money(k.cost)]],
          ),
          HubPdfTable(
            'بەپێی شوێنی چاکردنەوە',
            const ['شوێن', 'ژمارە', 'تێچوو'],
            [for (final s in r.shops) [s.shop, '${s.n}', money(s.cost)]],
          ),
          HubPdfTable(
            'هەموو چاکردنەوەکان',
            const ['ڕێکەوت', 'ئۆتۆمبێل', 'جۆر', 'کار', 'تێچوو'],
            [
              for (final x in _all ?? const <Repair>[])
                [wsDate(x.date), x.vehicle, repairKinds[x.kind] ?? x.kind, x.work.isEmpty ? x.problem : x.work, money(x.cost)],
            ],
          ),
        ],
      );
      await exportFile(bytes, 'ڕاپۆرتی-وەرشە-${ReportRange.iso(_range.from)}.pdf',
          mime: 'application/pdf', subject: 'ڕاپۆرتی وەرشە');
    } catch (e) {
      if (mounted) {
        attSnack(context, friendlyError(e, 'PDF دروست نەکرا'), ok: false);
      }
    }
  }

  @override
  Widget build(BuildContext context) => Directionality(
        textDirection: TextDirection.rtl,
        child: Scaffold(
          backgroundColor: _bg,
          appBar: AppBar(
            backgroundColor: _deep,
            foregroundColor: Colors.white,
            surfaceTintColor: Colors.transparent,
            title: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('ڕاپۆرتی وەرشە', style: TextStyle(fontWeight: FontWeight.w900)),
                Text(
                  'تێچووی چاکردنەوە و گازی هەر ئۆتۆمبێلێک',
                  style: TextStyle(color: Colors.white.withValues(alpha: .65), fontSize: AppText.sm),
                ),
              ],
            ),
            actions: [
              IconButton(
                key: const Key('ws-pdf'),
                tooltip: 'PDF',
                onPressed: _r == null ? null : _pdf,
                icon: const Icon(Icons.picture_as_pdf_rounded),
              ),
              IconButton(tooltip: 'نوێکردنەوە', onPressed: _load, icon: const Icon(Icons.refresh_rounded)),
            ],
          ),
          body: Column(
            children: [
              ReportPeriodBar(range: _range, onChange: _go),
              Expanded(child: _body()),
            ],
          ),
        ),
      );

  Widget _body() {
    final r = _r;
    if (r == null && _error != null) return attErrorView(friendlyError(_error!, 'نەتوانرا بار بکرێت'), _load);
    if (r == null) return const Center(child: CircularProgressIndicator());
    return ReportLayout(
      onRefresh: _load,
      left: [
        _hero(r),
        _split(r),
        if (r.open > 0) _openCard(r),
        ReportCard(
          key: const Key('ws-chart'),
          title: _range.span == ReportSpan.year ? 'تێچوو مانگ بە مانگ' : 'تێچوو ڕۆژ بە ڕۆژ',
          icon: Icons.bar_chart_rounded,
          child: ReportBars(
            range: _range,
            unit: 'دینار',
            color: _steel,
            points: [for (final s in r.series) ReportPoint(s.d, s.cost)],
          ),
        ),
      ],
      right: [_lists(r)],
    );
  }

  Widget _hero(WorkshopReport r) => ReportHero(
        key: const Key('ws-hero'),
        label: 'تێچووی چاکردنەوەی ئۆتۆمبێلەکان',
        value: money(r.cost),
        unit: 'دینار',
        delta: reportDelta(r.cost, r.prevCost, _range.prevLabel),
        minis: [
          (Icons.build_rounded, '${r.repairs}', 'چاکردنەوە'),
          (Icons.local_shipping_rounded, '${r.vehicleCount}', 'ئۆتۆمبێل'),
          (Icons.pending_actions_rounded, '${r.open}', 'کراوە'),
          (Icons.local_gas_station_rounded, _fuelCost > 0 ? money(_fuelCost) : '—', 'گاز (د.)'),
        ],
        note: r.prevRepairs > 0 || r.repairs > 0
            ? '${_range.prevLabel}: ${r.prevRepairs} چاکردنەوە بە ${money(r.prevCost)} دینار'
            : null,
      );

  /// پارچە / وەستا / تر وەک شریتێکی دابەشکراو
  Widget _split(WorkshopReport r) {
    final parts = [
      ('پارچە', r.parts, _steel),
      ('کرێی وەستا', r.labor, _gold),
      ('تر', r.other, _muted),
    ].where((x) => x.$2 > 0).toList();
    final total = parts.fold<num>(0, (a, x) => a + x.$2);
    return ReportCard(
      key: const Key('ws-split'),
      title: 'تێچوو بۆ چی ڕۆیشتووە',
      icon: Icons.pie_chart_outline_rounded,
      child: total <= 0
          ? const ReportEmpty('لەم ماوەیەدا هیچ چاکردنەوەیەک تەواو نەکراوە')
          : Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(6),
                  child: SizedBox(
                    height: 14,
                    child: Row(
                      children: [
                        for (final x in parts)
                          Expanded(flex: (x.$2 / total * 1000).round().clamp(1, 1000), child: Container(color: x.$3)),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                for (final x in parts)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 4),
                    child: Row(
                      children: [
                        Container(
                          width: 10,
                          height: 10,
                          decoration: BoxDecoration(color: x.$3, borderRadius: BorderRadius.circular(3)),
                        ),
                        const SizedBox(width: 8),
                        Expanded(child: Text(x.$1, style: const TextStyle(fontWeight: FontWeight.w700))),
                        Text('${money(x.$2)} د', style: const TextStyle(fontWeight: FontWeight.w900)),
                        const SizedBox(width: 8),
                        SizedBox(
                          width: 44,
                          child: Text(
                            '${(x.$2 / total * 100).round()}٪',
                            textAlign: TextAlign.end,
                            style: TextStyle(color: _muted, fontSize: AppText.sm),
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
    );
  }

  Widget _openCard(WorkshopReport r) => Container(
        key: const Key('ws-open'),
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: (r.openOld > 0 ? attRed : _amber).withValues(alpha: .08),
          borderRadius: BorderRadius.circular(AppRadius.lg),
          border: Border.all(color: (r.openOld > 0 ? attRed : _amber).withValues(alpha: .35)),
        ),
        child: Row(
          children: [
            Icon(Icons.pending_actions_rounded, color: r.openOld > 0 ? attRed : _amber),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                r.openOld > 0
                    ? '${r.open} چاکردنەوە کراوەیە؛ ${r.openOld} یان زیاتر لە ٧ ڕۆژە تەواو نەکراون'
                    : '${r.open} چاکردنەوە ئێستا کراوەیە و چاوەڕێی تەواوبوونە',
                style: const TextStyle(fontWeight: FontWeight.w800),
              ),
            ),
          ],
        ),
      );

  Widget _lists(WorkshopReport r) {
    final rows = _rows ?? const <VehicleCost>[];
    final all = _all ?? const <Repair>[];
    final tabs = [
      (_WsTab.vehicles, 'ئۆتۆمبێل', Icons.local_shipping_rounded, rows.length),
      (_WsTab.kinds, 'جۆری کار', Icons.category_rounded, r.kinds.length),
      (_WsTab.shops, 'شوێن', Icons.store_mall_directory_rounded, r.shops.length),
      (_WsTab.repairs, 'هەمووی', Icons.list_alt_rounded, all.length),
    ];
    final top = rows.fold<num>(0, (a, v) => v.all > a ? v.all : a);
    final kTop = r.kinds.fold<num>(0, (a, k) => k.cost > a ? k.cost : a);
    final sTop = r.shops.fold<num>(0, (a, k) => k.cost > a ? k.cost : a);
    final Widget body = switch (_tab) {
      _WsTab.vehicles => rows.isEmpty
          ? const ReportEmpty('لەم ماوەیەدا هیچ چاکردنەوە و گازێک نییە')
          : Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (var i = 0; i < rows.length; i++)
                  ReportRank(
                    key: Key('ws-vehicle-${rows[i].vehicleId}'),
                    rank: i + 1,
                    title: rows[i].vehicle,
                    sub: [
                      '${rows[i].repairs} چاکردنەوە',
                      if (rows[i].fuelLiters > 0) 'گاز ${storeQty(rows[i].fuelLiters)} لیتر',
                      if (rows[i].perKm != null) '${money(rows[i].perKm!)} د/کم',
                    ].join(' • '),
                    value: '${money(rows[i].all)} د',
                    share: top <= 0 ? 0 : (rows[i].all / top).toDouble(),
                    color: _steel,
                    chips: [
                      if (rows[i].parts > 0) ('پارچە ${money(rows[i].parts)}', _steel),
                      if (rows[i].labor > 0) ('وەستا ${money(rows[i].labor)}', AppColors.warn),
                      if (rows[i].downDays > 0) ('${rows[i].downDays} ڕۆژ وەستاو', attRed),
                      if (rows[i].repeats > 0) ('${rows[i].repeats} دووبارە', attRed),
                    ],
                    onTap: () => Navigator.of(context).push(
                      MaterialPageRoute(
                        builder: (_) => VehicleRepairsScreen(
                          vehicle: WorkshopVehicle(id: rows[i].vehicleId, name: rows[i].vehicle),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
      _WsTab.kinds => r.kinds.isEmpty
          ? const ReportEmpty('هیچ چاکردنەوەیەک نییە')
          : Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (var i = 0; i < r.kinds.length; i++)
                  ReportRank(
                    rank: i + 1,
                    title: repairKinds[r.kinds[i].kind] ?? r.kinds[i].kind,
                    sub: '${r.kinds[i].n} جار',
                    value: '${money(r.kinds[i].cost)} د',
                    share: kTop <= 0 ? 0 : (r.kinds[i].cost / kTop).toDouble(),
                    color: _steel,
                  ),
              ],
            ),
      _WsTab.shops => r.shops.isEmpty
          ? const ReportEmpty('شوێنی چاکردنەوە تۆمار نەکراوە')
          : Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (var i = 0; i < r.shops.length; i++)
                  ReportRank(
                    rank: i + 1,
                    title: r.shops[i].shop,
                    sub: '${r.shops[i].n} چاکردنەوە',
                    value: '${money(r.shops[i].cost)} د',
                    share: sTop <= 0 ? 0 : (r.shops[i].cost / sTop).toDouble(),
                    color: _gold,
                  ),
              ],
            ),
      _WsTab.repairs => all.isEmpty
          ? const ReportEmpty('هیچ چاکردنەوەیەک نییە')
          : Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [for (final x in all) RepairCard(r: x, showVehicle: true)],
            ),
    };
    return ReportCard(
      key: const Key('ws-lists'),
      title: 'وردەکاری',
      icon: Icons.list_alt_rounded,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ReportTabs<_WsTab>(tabs: tabs, value: _tab, onChanged: (t) => setState(() => _tab = t)),
          const SizedBox(height: 10),
          body,
        ],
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
  List<WorkshopStaff>? _list;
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
    subtitle: 'ستافی ئیدارە: کێ دەتوانێت چاکردنەوە تۆمار بکات',
    icon: Icons.engineering_rounded,
    children: [
      Text(
        'ئەو کەسانەی لە ستافی ئیدارە لێرە هەڵیاندەبژێریت، لە ئەپەکەیان دوگمەی «وەرشە» دەبینن: داواکاری شۆفێر دەبینن، قبوڵ یان ڕەتی دەکەنەوە، چاکردنەوە تۆمار دەکەن و مێژووەکە دەبینن.',
        style: TextStyle(color: _muted, height: 1.5),
      ),
      const SizedBox(height: 8),
      if (_err != null) storeError(_err!),
      if (_list == null && _err == null)
        const Padding(
          padding: EdgeInsets.all(20),
          child: Center(child: CircularProgressIndicator()),
        ),
      for (final s in _list ?? const <WorkshopStaff>[])
        SwitchListTile(
          key: Key('ws-staff-${s.profileId ?? s.workerId}'),
          contentPadding: EdgeInsets.zero,
          title: Text(s.name, style: const TextStyle(fontWeight: FontWeight.w700)),
          subtitle: Text(
            !s.hasAccount
                ? 'ئەکاونتی ئەپی نییە — سەرەتا ئەکاونتی بۆ دروست بکە'
                : [if (s.title.isNotEmpty) s.title, if (!s.staff) 'دەرەوەی ئیدارە'].join(' • '),
            style: TextStyle(color: s.hasAccount ? _muted : attRed, fontSize: AppText.sm),
          ),
          value: s.on,
          onChanged: s.hasAccount
              ? (v) async {
                  final r = await WorkshopService.setStaff(s.profileId!, v);
                  if (r == 'ok') {
                    _load();
                  } else if (mounted) {
                    setState(() => _err = WorkshopService.message(r));
                  }
                }
              : null,
        ),
      if (_list != null && _list!.isEmpty) Text('هیچ کەسێک لە ستافی ئیدارە نییە', style: TextStyle(color: _muted)),
    ],
  );
}
