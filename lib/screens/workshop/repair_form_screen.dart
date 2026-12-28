// lib/screens/workshop/repair_form_screen.dart
//
// 🔧 تۆماری چاککردنەوەیەک: جۆر، چی کرا، پارچەکان (ناو × ژمارە × نرخ)، کرێی وەستا،
// وەرشە/دووکان، ژمارەی وەسڵ، وێنەی وەسڵ، ڕێکەوت، کیلۆمەتر و گۆڕینی داهاتووی زەیت.
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../../services/attendance_service.dart';
import '../../services/digits.dart';
import '../../services/store_service.dart' show storeQty;
import '../../services/workshop_service.dart';
import '../../theme.dart';
import '../../widgets/pro_frame.dart';
import '../attendance_widgets.dart';
import '../store/store_screen.dart' show StoreSheet, storeInput, storeError;
import '../store/store_widgets.dart' show StoreStep;
import 'vehicle_stats_screen.dart' show vehicleCode;
import 'workshop_screen.dart' show OilBar, kindIcon, kindColor, wsDate;
import '../../widgets/app_sheet.dart';
import '../../widgets/min_box.dart';
import '../../widgets/pro_ui.dart';

Color get _bg => AppColors.paper;
Color get _line => AppColors.line;
Color get _muted => AppColors.muted;
Color get _gold => AppColors.goldOnBrand;

String _money(num v) => AttendanceService.money(v);

/// ئەوەی فۆرمەکە دەینێرێت
class RepairDraft {
  const RepairDraft({
    required this.kind,
    required this.work,
    required this.parts,
    required this.labor,
    required this.shop,
    required this.receipt,
    required this.date,
    this.photo,
    this.odometer,
    this.nextKm,
    this.repair,
  });

  final String kind, work, shop, receipt;
  final List<RepairPart> parts;
  final num labor;
  final DateTime date;
  final Uint8List? photo;
  final int? odometer, nextKm, repair;

  num get total => parts.fold<num>(0, (a, p) => a + p.total) + labor;
}

class _Row {
  _Row({String name = '', String qty = '1', String price = ''})
    : name = TextEditingController(text: name),
      qty = TextEditingController(text: qty),
      price = TextEditingController(text: price);
  final TextEditingController name, qty, price;
  final FocusNode focus = FocusNode();

  /// پارچەی مەخزەن
  WsStoreItem? store;

  void dispose() {
    name.dispose();
    qty.dispose();
    price.dispose();
    focus.dispose();
  }

  bool get blank => name.text.trim().isEmpty && price.text.trim().isEmpty;
  num get total => ((parseNum(qty.text) ?? 0) * (parseDinar(price.text) ?? 0)).round();
}

class RepairFormScreen extends StatefulWidget {
  const RepairFormScreen({
    super.key,
    required this.vehicle,
    this.openRepair,
    this.partNames,
    this.storeItems,
    this.onSave,
    this.scanned = false,
  });

  final WorkshopVehicle vehicle;

  /// ئۆتۆمبێلەکە بە ستیکەری QR کرایەوە؟ ئەگەر نا، تۆمارەکە «بێ سکان» دەبێت
  final bool scanned;

  /// کێشەیەکی ڕاپۆرتکراو کە بەم تۆمارە دادەخرێت
  final Repair? openRepair;

  /// بۆ تاقیکردنەوە
  final Map<String, num>? partNames;
  final List<WsStoreItem>? storeItems;
  final Future<SaveResult> Function(RepairDraft)? onSave;

  @override
  State<RepairFormScreen> createState() => _RepairFormScreenState();
}

class _RepairFormScreenState extends State<RepairFormScreen> {
  String _kind = 'repair';
  final _work = TextEditingController();
  final _labor = TextEditingController();
  final _shop = TextEditingController();
  final _receipt = TextEditingController();
  final _odo = TextEditingController();
  final _next = TextEditingController();
  final List<_Row> _rows = [_Row()];
  DateTime _date = DateTime.now();
  Uint8List? _photo;
  Map<String, num> _names = const {};
  List<WsStoreItem> _store = const [];
  bool _busy = false;
  String? _err;

  @override
  void initState() {
    super.initState();
    if (widget.partNames != null) {
      _names = widget.partNames!;
    } else {
      WorkshopService.partNames().then((m) {
        if (mounted) setState(() => _names = m);
      });
    }
    if (widget.storeItems != null) {
      _store = widget.storeItems!;
    } else {
      WorkshopService.storeItems().then((l) {
        if (mounted) setState(() => _store = l);
      });
    }
    for (final c in [_labor, _odo, _rows.first.qty, _rows.first.price]) {
      c.addListener(_redraw);
    }
  }

  void _redraw() => setState(() {});

  /// شتێک نووسراوە یان هەڵبژێردراوە کە بە دەرچوون ون دەبێت؟
  bool get _touched =>
      _kind != 'repair' ||
      [_work, _labor, _shop, _receipt, _odo, _next].any((c) => c.text.trim().isNotEmpty) ||
      _photo != null ||
      _rows.any((r) => !r.blank || r.store != null);

  Future<void> _leave(Object? result) async {
    if (_busy) return;
    final nav = Navigator.of(context);
    if (_touched &&
        !await attConfirm(context,
            title: 'تۆمار نەکراوە',
            message: 'ئەوەی نووسیوتە هێشتا تۆمار نەکراوە و ون دەبێت.',
            action: 'دەرچوون')) {
      return;
    }
    nav.pop(result);
  }

  @override
  void dispose() {
    for (final c in [_work, _labor, _shop, _receipt, _odo, _next]) {
      c.dispose();
    }
    for (final r in _rows) {
      r.dispose();
    }
    super.dispose();
  }

  int? get _odometer => parseWhole(_odo.text) ?? widget.vehicle.odometer;

  num get _partsTotal => _rows.fold<num>(0, (a, r) => a + r.total);
  num get _laborTotal => parseDinar(_labor.text) ?? 0;
  num get _total => _partsTotal + _laborTotal;

  void _addRow() => setState(_addRowRaw);

  /// پارچەیەک لە مەخزەن: لە لیستەکە هەڵدەبژێردرێت و لە مەخزەن کەم دەبێتەوە
  Future<void> _fromStore() async {
    final items = [
      for (final it in _store)
        if (!it.fuel) it,
    ];
    final it = await showAppSheet<WsStoreItem>(
      context: context,
      useSafeArea: true,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => StoreSheet(
        title: 'پارچە لە مەخزەن',
        subtitle: 'دوای تۆمارکردن لە مەخزەن کەم دەبێتەوە',
        icon: Icons.inventory_2_rounded,
        children: [
          for (final x in items)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Material(
                color: AppColors.surface,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(AppRadius.lg),
                  side: BorderSide(color: _line),
                ),
                clipBehavior: Clip.antiAlias,
                child: ListTile(
                  key: Key('store-item-${x.id}'),
                  enabled: x.onHand > 0,
                  leading: Icon(Icons.inventory_2_rounded, color: x.onHand > 0 ? AppColors.brand : _muted),
                  title: Text(x.name, style: const TextStyle(fontWeight: FontWeight.w800)),
                  subtitle: Text(
                    x.onHand > 0 ? 'ماوە: ${storeQty(x.onHand)} ${x.unit}' : 'نەماوە',
                    style: TextStyle(color: x.onHand > 0 ? _muted : AppColors.danger),
                  ),
                  trailing: x.avgPrice == null
                      ? null
                      : Text('${_money(x.avgPrice!)} د.',
                          style: TextStyle(fontWeight: FontWeight.w900, fontSize: AppText.md, color: AppColors.deepText)),
                  onTap: () => Navigator.pop(ctx, x),
                ),
              ),
            ),
        ],
      ),
    );
    if (it == null || !mounted) return;
    setState(() {
      // ڕیزی یەکەمی بەتاڵ بەکاردەهێنرێتەوە
      final r = _rows.length == 1 && _rows.first.blank ? _rows.first : _addRowRaw();
      r.store = it;
      r.name.text = it.name;
      r.qty.text = '1';
      r.price.text = it.avgPrice == null ? '' : '${it.avgPrice!.round()}';
    });
  }

  _Row _addRowRaw() {
    final r = _Row(qty: '1');
    r.qty.addListener(_redraw);
    r.price.addListener(_redraw);
    _rows.add(r);
    return r;
  }

  Future<void> _pick(ImageSource src) async {
    try {
      final x = await ImagePicker().pickImage(source: src, maxWidth: 1600, imageQuality: 72);
      if (x == null) return;
      final b = await x.readAsBytes();
      if (mounted) setState(() => _photo = b);
    } catch (e) {
      if (mounted) attSnack(context, 'وێنە نەگیرا', ok: false);
    }
  }

  Future<void> _pickDate() async {
    final now = DateTime.now();
    final d = await showDatePicker(
      context: context,
      initialDate: _date,
      firstDate: now.subtract(const Duration(days: 60)),
      lastDate: now,
    );
    if (d != null) setState(() => _date = d);
  }

  RepairDraft? _draft() {
    final parts = <RepairPart>[];
    for (final r in _rows) {
      if (r.blank) continue;
      final q = parseNum(r.qty.text);
      final p = r.price.text.trim().isEmpty ? 0 : parseDinar(r.price.text);
      if (r.name.text.trim().isEmpty) {
        _err = 'ناوی پارچەکە بنووسە';
        return null;
      }
      if (q == null || q <= 0) {
        _err = 'ژمارەی «${r.name.text.trim()}» دروست نییە';
        return null;
      }
      if (p == null || p < 0) {
        _err = 'نرخی «${r.name.text.trim()}» دروست نییە';
        return null;
      }
      final st = r.store;
      if (st != null) {
        final want = _rows.where((x) => x.store?.id == st.id).fold<num>(0, (a, x) => a + (parseNum(x.qty.text) ?? 0));
        if (want > st.onHand) {
          _err = 'لە مەخزەن تەنها ${storeQty(st.onHand)} ${st.unit} ${st.name} ماوە';
          return null;
        }
      }
      parts.add(RepairPart(r.name.text.trim(), q, p, itemId: st?.id, fromStore: st != null));
    }
    var work = _work.text.trim();
    if (work.isEmpty && _kind != 'repair' && _kind != 'other') work = repairKinds[_kind]!;
    if (work.length < 2) {
      _err = 'بنووسە چی کرا (بۆ نموونە: گۆڕینی پاتی برێک)';
      return null;
    }
    final labor = _labor.text.trim().isEmpty ? 0 : parseDinar(_labor.text);
    if (labor == null || labor < 0) {
      _err = 'کرێی وەستا دروست نییە';
      return null;
    }
    final odo = parseWhole(_odo.text);
    if (_odo.text.trim().isNotEmpty && (odo == null || odo < 0)) {
      _err = 'کیلۆمەتر دروست نییە';
      return null;
    }
    final next = _kind == 'oil' && _next.text.trim().isNotEmpty ? parseWhole(_next.text) : null;
    if (_kind == 'oil' && _next.text.trim().isNotEmpty && next == null) {
      _err = 'کیلۆمەتری گۆڕینی داهاتوو دروست نییە';
      return null;
    }
    return RepairDraft(
      kind: _kind,
      work: work,
      parts: parts,
      labor: labor,
      shop: _shop.text.trim(),
      receipt: _receipt.text.trim(),
      date: _date,
      photo: _photo,
      odometer: odo,
      nextKm: next,
      repair: widget.openRepair?.id,
    );
  }

  Future<SaveResult> _send(RepairDraft d) async {
    // وێنەکە لە ناو save بار دەکرێت تا بێ ئینتەرنێتیش هەڵبگیرێت
    return WorkshopService.save(
      photoBytes: d.photo,
      label: widget.vehicle.name,
      vehicle: widget.vehicle.id,
      kind: d.kind,
      work: d.work,
      parts: d.parts,
      labor: d.labor,
      shop: d.shop,
      receipt: d.receipt,
      odometer: d.odometer,
      nextKm: d.nextKm,
      date: d.date,
      repair: d.repair,
      scanned: widget.scanned,
    );
  }

  Future<void> _save() async {
    FocusScope.of(context).unfocus();
    setState(() => _err = null);
    final d = _draft();
    if (d == null) {
      setState(() {});
      return;
    }
    setState(() => _busy = true);
    try {
      final r = await (widget.onSave ?? _send)(d);
      if (!mounted) return;
      if (r.queued) {
        attSnack(context, AttendanceService.message('queued'));
        Navigator.of(context).pop(true);
        return;
      }
      if (r.ok) {
        attSnack(context, 'تۆمار کرا: ${_money(r.cost ?? d.total)} دینار ✅');
        Navigator.of(context).pop(true);
        return;
      }
      setState(() {
        _busy = false;
        _err = r.status == 'short' && r.item != null
            ? 'لە مەخزەن تەنها ${storeQty(r.onHand ?? 0)} ${r.item} ماوە'
            : WorkshopService.message(r.status);
      });
    } catch (e) {
      if (mounted) {
        setState(() {
          _busy = false;
          _err = friendlyError(e);
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final open = widget.openRepair;
    final v = widget.vehicle;
    return Directionality(
      textDirection: TextDirection.rtl,
      child: PopScope(
        canPop: false,
        onPopInvokedWithResult: (did, result) {
          if (!did) _leave(result);
        },
        child: Scaffold(
          backgroundColor: _bg,
          appBar: ProBar(title: ProBarTitle(open == null ? 'چاککردنەوەی نوێ' : 'چاککردنی کێشە', subtitle: [v.label, ?v.driver].join(' • '))),
          body: LayoutBuilder(builder: (context, box) {
            final wide = box.maxWidth >= 1000;
            final gap = wide ? 16.0 : 12.0;
            final below = EdgeInsets.only(bottom: gap);
            final first = [_kindStep(below), _partsStep(wide, below)];
            // شاشەی پان: زانیاری ئۆتۆمبێلەکە لە ژێر ستوونە کورتەکەدایە
            final second = [_costStep(below), _whenStep(below), if (wide) _vehicleCard()];
            final side = ProPage.side(box.maxWidth);
            return ListView(
              padding: EdgeInsets.fromLTRB(side, wide ? 20 : 14, side, 20),
              children: [
                Center(
                  child: ConstrainedBox(
                    constraints: BoxConstraints(maxWidth: wide ? ProWidth.page : 720),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                      if (!widget.scanned)
                        Container(
                          key: const Key('ws-not-scanned'),
                          margin: below,
                          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                          decoration: BoxDecoration(
                            color: AppColors.soft(const Color(0xFFFFF3DC)),
                            borderRadius: BorderRadius.circular(AppRadius.md),
                          ),
                          child: Row(children: [
                            Icon(Icons.qr_code_2_rounded, size: 20, color: AppColors.warn),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                'ئۆتۆمبێلەکە لە لیستەوە کرایەوە، بۆیە ئەم تۆمارە بە «بێ سکان» دەچێت و سەرپەرشتیار دەیبینێت. '
                                'باشترە لە پەڕەی وەرشە «سکانی ئۆتۆمبێل» بکەیت.',
                                style: TextStyle(fontSize: AppText.sm, color: AppColors.warn),
                              ),
                            ),
                          ]),
                        ),
                        if (open != null) _problem(open, below),
                        if (wide)
                          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            Expanded(
                                flex: 6, child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: first)),
                            SizedBox(width: gap),
                            Expanded(
                                flex: 5, child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: second)),
                          ])
                        else ...[...first, ...second],
                      ],
                    ),
                  ),
                ),
              ],
            );
          }),
          bottomNavigationBar: SafeArea(
            child: Container(
              padding: EdgeInsets.symmetric(horizontal: ProPage.side(MediaQuery.sizeOf(context).width), vertical: 10),
              decoration: BoxDecoration(
                color: AppColors.surface,
                border: Border(top: BorderSide(color: _line)),
              ),
              child: Align(
               heightFactor: 1,
               child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: ProWidth.page),
                child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                if (_err != null) ...[storeError(_err!), const SizedBox(height: 10)],
                Row(
                children: [
                  Expanded(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('کۆی گشتی', style: TextStyle(color: _muted, fontSize: AppText.sm)),
                        Text(
                          '${_money(_total)} دینار',
                          key: const Key('repair-total'),
                          style: TextStyle(fontWeight: FontWeight.w900, fontSize: AppText.xl, color: AppColors.deepText),
                        ),
                        if (_partsTotal > 0 && _laborTotal > 0)
                          Text(
                            'پارچە ${_money(_partsTotal)}  •  کرێ ${_money(_laborTotal)}',
                            style: TextStyle(color: _muted, fontSize: AppText.sm),
                          ),
                      ],
                    ),
                  ),
                  MinBox(
                    height: 52,
                    child: FilledButton.icon(
                      key: const Key('repair-save'),
                      style: FilledButton.styleFrom(
                        backgroundColor: AppColors.fill(AppColors.brand),
                        padding: const EdgeInsets.symmetric(horizontal: 40),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppRadius.lg)),
                      ),
                      onPressed: _busy ? null : _save,
                      icon: _busy
                          ? const SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(strokeWidth: 2.4, color: Colors.white),
                            )
                          : Icon(Icons.check_rounded, color: _gold),
                      label: const Text('تۆمارکردن', style: TextStyle(fontSize: AppText.lg, fontWeight: FontWeight.w900)),
                    ),
                  ),
                ],
              ),
                ]),
               ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// کێشەی شۆفێر؛ هەر بەشێکی دەتوانرێت بە دانان بخرێتە «چی کرا؟»
  Widget _problem(Repair open, EdgeInsets below) => Padding(
        padding: below,
        child: ProCard(
          border: AppColors.warn.withValues(alpha: .4),
          padding: const EdgeInsets.all(14),
          child: Row(children: [
            ProIcon(Icons.report_problem_rounded, color: AppColors.warn),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(
                  ['کێشەی ڕاپۆرتکراو', wsDate(open.date), if (open.reportedBy.isNotEmpty) open.reportedBy].join('  •  '),
                  style: TextStyle(color: _muted, fontSize: AppText.sm),
                ),
                Text(open.problem, style: const TextStyle(fontWeight: FontWeight.w900, fontSize: AppText.lg)),
              ]),
            ),
          ]),
        ),
      );

  /// ئۆتۆمبێلەکە بە کورتی: تۆمارکەر پێش نووسین دەبینێت دوایین جار چی بۆ کراوە
  Widget _vehicleCard() {
    final v = widget.vehicle;
    final number = ProVehicleBadge.isNumber(v.name);
    Widget line(IconData icon, String label, String value) => Padding(
          padding: const EdgeInsets.symmetric(vertical: 9),
          child: Row(children: [
            Icon(icon, size: 18, color: _muted),
            const SizedBox(width: 10),
            Text(label, style: TextStyle(fontSize: AppText.sm, color: _muted)),
            const SizedBox(width: 12),
            Expanded(
              child: Text(value,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.end,
                  style: const TextStyle(fontSize: AppText.sm, fontWeight: FontWeight.w800)),
            ),
          ]),
        );
    final lines = [
      if (v.lastDate != null)
        line(Icons.history_rounded, 'دوایین چاککردنەوە', [?v.lastTitle, wsDate(v.lastDate!)].join('، ')),
      if (v.countYear > 0) line(Icons.payments_rounded, 'ئەمساڵ', '${_money(v.costYear)} دینار بۆ ${v.countYear} چاککردنەوە'),
      if (v.odometer != null) line(Icons.speed_rounded, 'دوایین کیلۆمەتر', '${storeQty(v.odometer!)} کم'),
    ];
    return ProCard(
      key: const Key('repair-vehicle'),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          ProVehicleBadge(v.name),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(number ? v.driver ?? 'بێ شۆفێر' : v.label,
                  maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w900, height: 1.4)),
              Text([vehicleCode(v.id), if (!number) ?v.driver].join('\u200f  •  \u200f'),
                  maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: AppText.sm, color: _muted)),
            ]),
          ),
          if (v.plate?.isNotEmpty ?? false) ProPlate(v.plate!),
        ]),
        const SizedBox(height: 10),
        Divider(height: 1, color: _line),
        if (lines.isEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 12),
            child: Text('یەکەم تۆماری چاککردنەوەی ئەم ئۆتۆمبێلەیە.', style: TextStyle(fontSize: AppText.sm, color: _muted)),
          )
        else
          for (final (i, w) in lines.indexed) ...[if (i > 0) Divider(height: 1, color: _line), w],
        if (v.oilLeft case final left?) ...[SizedBox(height: lines.isEmpty ? 12 : 4), OilBar(left: left)],
      ]),
    );
  }

  void _addWork(String t) {
    final now = _work.text.trim();
    if (now.contains(t)) return;
    setState(() => _work.text = now.isEmpty ? t : '$now، $t');
  }

  Widget _kindStep(EdgeInsets below) {
    final hints = [
      for (final p in (widget.openRepair?.problem ?? '').split('،'))
        if (p.trim().isNotEmpty && p.trim().length <= 30) p.trim(),
    ];
    return StoreStep(
      1,
      'جۆری کار',
      margin: below,
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        for (final row in [repairKinds.entries.take(4), repairKinds.entries.skip(4)])
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Row(children: [
              for (final (i, e) in row.indexed) ...[
                if (i > 0) const SizedBox(width: 8),
                Expanded(child: _kindTile(e.key, e.value)),
              ],
            ]),
          ),
        const SizedBox(height: 6),
        TextField(
          key: const Key('repair-work'),
          controller: _work,
          maxLength: 500,
          minLines: 1,
          maxLines: 3,
          decoration: storeInput(
            _kind == 'repair' || _kind == 'other' ? 'چی کرا؟' : 'چی کرا؟ (بەتاڵ = ${repairKinds[_kind]})',
          ),
        ),
        if (hints.isNotEmpty) ...[
          const SizedBox(height: 10),
          Wrap(spacing: 8, runSpacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
            Text('لە کێشەکەوە:', style: TextStyle(color: _muted, fontSize: AppText.sm)),
            for (final h in hints)
              ActionChip(
                key: Key('work-hint-$h'),
                avatar: Icon(Icons.add_rounded, size: 18, color: AppColors.brand),
                label: Text(h, style: const TextStyle(fontWeight: FontWeight.w700)),
                onPressed: _busy ? null : () => _addWork(h),
              ),
          ]),
        ],
      ]),
    );
  }

  Widget _kindTile(String k, String label) {
    final on = _kind == k;
    final c = kindColor(k);
    return Semantics(
      button: true,
      selected: on,
      child: Material(
        color: on ? AppColors.fill(AppColors.brand) : AppColors.surface,
        borderRadius: BorderRadius.circular(AppRadius.lg),
        child: InkWell(
          key: Key('kind-$k'),
          borderRadius: BorderRadius.circular(AppRadius.lg),
          onTap: _busy ? null : () => setState(() => _kind = k),
          child: Container(
            padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 4),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(AppRadius.lg),
              border: Border.all(color: on ? AppColors.fill(AppColors.brand) : _line),
            ),
            child: Column(children: [
              Icon(kindIcon(k), size: 24, color: on ? _gold : AppColors.fg(c)),
              const SizedBox(height: 6),
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(label,
                    maxLines: 1,
                    style: TextStyle(
                        color: on ? Colors.white : AppColors.ink, fontWeight: FontWeight.w800, fontSize: AppText.sm)),
              ),
            ]),
          ),
        ),
      ),
    );
  }

  Widget _partsStep(bool wide, EdgeInsets below) {
    final full = _busy || _rows.length >= 40;
    Widget add(Key k, IconData i, String t, VoidCallback f) => Expanded(
          child: OutlinedButton.icon(
            key: k,
            style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(48)),
            onPressed: full ? null : f,
            icon: Icon(i, size: 20),
            label: Text(t, style: const TextStyle(fontWeight: FontWeight.w800)),
          ),
        );
    return StoreStep(
      2,
      'پارچەکان',
      margin: below,
      trailing: _partsTotal > 0 ? 'کۆ: ${_money(_partsTotal)} دینار' : 'ئارەزوومەندانە',
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        for (var i = 0; i < _rows.length; i++) _partRow(i, wide),
        Row(children: [
          add(const Key('part-add'), Icons.add_rounded, 'پارچەیەکی تر', _addRow),
          if (_store.any((x) => !x.fuel)) ...[
            const SizedBox(width: 10),
            add(const Key('part-store'), Icons.inventory_2_rounded, 'لە مەخزەن', _fromStore),
          ],
        ]),
      ]),
    );
  }

  Widget _costStep(EdgeInsets below) => StoreStep(
        3,
        'کرێی وەستا و وەسڵ',
        margin: below,
        trailing: 'ئارەزوومەندانە',
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          TextField(
            key: const Key('repair-labor'),
            controller: _labor,
            keyboardType: TextInputType.number,
            inputFormatters: wholeInput,
            decoration: storeInput('کرێی وەستا', suffix: 'دینار').copyWith(prefixIcon: const Icon(Icons.engineering_rounded)),
          ),
          const SizedBox(height: 12),
          Row(children: [
            Expanded(
              child: TextField(
                key: const Key('repair-receipt'),
                controller: _receipt,
                maxLength: 40,
                decoration: storeInput('ژمارەی وەسڵ'),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: TextField(controller: _shop, maxLength: 80, decoration: storeInput('وەرشە / دووکان')),
            ),
          ]),
          const SizedBox(height: 12),
          _photoBox(),
        ]),
      );

  Widget _whenStep(EdgeInsets below) {
    final v = widget.vehicle;
    return StoreStep(
      4,
      'کات و کیلۆمەتر',
      margin: below,
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                        Row(
                          children: [
                            Expanded(
                              child: InkWell(
                                borderRadius: BorderRadius.circular(AppRadius.lg),
                                onTap: _busy ? null : _pickDate,
                                child: InputDecorator(
                                  decoration: storeInput('ڕێکەوت'),
                                  child: Row(
                                    children: [
                                      Icon(Icons.event_rounded, size: 18, color: _muted),
                                      const SizedBox(width: 6),
                                      Expanded(
                                        child: Text(wsDate(_date),
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: const TextStyle(fontWeight: FontWeight.w700)),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: TextField(
                                controller: _odo,
                                keyboardType: TextInputType.number,
                                inputFormatters: wholeInput,
                                decoration: storeInput(
                                  'کیلۆمەتر',
                                  suffix: 'کم',
                                ).copyWith(hintText: v.odometer == null ? null : 'خۆکار: ${storeQty(v.odometer!)}'),
                              ),
                            ),
                          ],
                        ),
                        if (_kind == 'oil') ...[
                          const SizedBox(height: 12),
                          TextField(
                            key: const Key('repair-next'),
                            controller: _next,
                            keyboardType: TextInputType.number,
                            inputFormatters: wholeInput,
                            decoration: storeInput('گۆڕینی داهاتووی زەیت لە کیلۆمەتری', suffix: 'کم'),
                          ),
                          if (_odometer != null)
                            Padding(
                              padding: const EdgeInsets.only(top: 8),
                              child: Wrap(
                                spacing: 8,
                                children: [
                                  for (final add in const [5000, 7500, 10000])
                                    ActionChip(
                                      label: Text('+${storeQty(add)}'),
                                      onPressed: () => setState(() => _next.text = '${_odometer! + add}'),
                                    ),
                                ],
                              ),
                            ),
                        ],
      ]),
    );
  }

  /// پارچەیەک: لە شاشەی پان ناو، ژمارە، نرخ و کۆ لە یەک ڕیزدان
  Widget _partRow(int i, bool wide) {
    final r = _rows[i];
    final name = r.store != null
        ? InputDecorator(
          decoration: storeInput('لە مەخزەن'),
          child: Text.rich(
            TextSpan(
              children: [
                TextSpan(
                  text: r.store!.name,
                  style: const TextStyle(fontWeight: FontWeight.w800),
                ),
                TextSpan(
                  text: '   ماوە ${storeQty(r.store!.onHand)} ${r.store!.unit}',
                  style: TextStyle(color: AppColors.brand, fontSize: AppText.sm),
                ),
              ],
            ),
          ),
        )
        : RawAutocomplete<String>(
          textEditingController: r.name,
          focusNode: r.focus,
          optionsBuilder: (t) {
            final q = t.text.trim().toLowerCase();
            if (q.isEmpty) return const Iterable<String>.empty();
            return _names.keys.where((n) => n.toLowerCase().contains(q)).take(8);
          },
          onSelected: (n) {
            final p = _names[n];
            if (p != null && p > 0 && r.price.text.trim().isEmpty) r.price.text = '${p.round()}';
            setState(() {});
          },
          fieldViewBuilder: (ctx, c, f, submit) => TextField(
            key: Key('part-name-$i'),
            controller: c,
            focusNode: f,
            maxLength: 80,
            decoration: storeInput('ناوی پارچە'),
          ),
          optionsViewBuilder: (ctx, onSel, opts) => Align(
            alignment: AlignmentDirectional.topStart,
            child: Material(
              elevation: 6,
              borderRadius: BorderRadius.circular(AppRadius.lg),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxHeight: 240, maxWidth: 320),
                child: ListView(
                  padding: EdgeInsets.zero,
                  shrinkWrap: true,
                  children: [
                    for (final o in opts)
                      ListTile(
                        dense: true,
                        title: Text(o, style: const TextStyle(fontWeight: FontWeight.w700)),
                        trailing: (_names[o] ?? 0) > 0 ? Text('${_money(_names[o]!)} د.') : null,
                        onTap: () => onSel(o),
                      ),
                  ],
                ),
              ),
            ),
          ),
        );
    final remove = IconButton(
      tooltip: 'لابردن',
      onPressed: _busy || (_rows.length == 1 && r.blank)
          ? null
          : () => setState(() {
              if (_rows.length == 1) {
                r.store = null;
                r.name.clear();
                r.price.clear();
                r.qty.text = '1';
              } else {
                _rows.removeAt(i).dispose();
              }
            }),
      icon: Icon(Icons.close_rounded, color: _muted),
    );
    final qty = SizedBox(
      width: 92,
      child: TextField(
        key: Key('part-qty-$i'),
        controller: r.qty,
        keyboardType: const TextInputType.numberWithOptions(decimal: true),
        inputFormatters: decimalInput,
        decoration: storeInput('ژمارە'),
      ),
    );
    final price = TextField(
      key: Key('part-price-$i'),
      controller: r.price,
      keyboardType: TextInputType.number,
      inputFormatters: wholeInput,
      decoration: storeInput('نرخی دانە', suffix: 'د'),
    );
    final total = SizedBox(
      width: wide ? 84 : 92,
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: Text(_money(r.total), style: TextStyle(fontWeight: FontWeight.w900, color: r.total > 0 ? AppColors.deepText : _muted)),
      ),
    );
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: EdgeInsetsDirectional.fromSTEB(wide ? 10 : 12, wide ? 10 : 12, 4, wide ? 10 : 12),
      decoration: BoxDecoration(color: AppColors.wash, borderRadius: BorderRadius.circular(AppRadius.lg)),
      child: wide
          ? Row(children: [
              Expanded(flex: 5, child: name),
              const SizedBox(width: 8),
              qty,
              const SizedBox(width: 8),
              Expanded(flex: 4, child: price),
              const SizedBox(width: 8),
              total,
              remove,
            ])
          : Column(children: [
              Row(children: [Expanded(child: name), remove]),
              const SizedBox(height: 10),
              Row(children: [qty, const SizedBox(width: 8), Expanded(child: price), const SizedBox(width: 8), total]),
            ]),
    );
  }

  Widget _photoBox() {
    if (_photo != null) {
      return Stack(
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(AppRadius.lg),
            child: Image.memory(_photo!, height: 160, width: double.infinity, fit: BoxFit.cover),
          ),
          PositionedDirectional(
            top: 6,
            end: 6,
            child: IconButton.filled(tooltip: 'داخستن', 
              style: IconButton.styleFrom(backgroundColor: AppColors.muted),
              onPressed: _busy ? null : () => setState(() => _photo = null),
              icon: const Icon(Icons.close_rounded, color: Colors.white),
            ),
          ),
        ],
      );
    }
    return Row(
      children: [
        Expanded(
          child: OutlinedButton.icon(
            style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(48)),
            onPressed: _busy ? null : () => _pick(ImageSource.camera),
            icon: const Icon(Icons.photo_camera_rounded),
            label: const Text('وێنەی وەسڵ'),
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: OutlinedButton.icon(
            style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(48)),
            onPressed: _busy ? null : () => _pick(ImageSource.gallery),
            icon: const Icon(Icons.photo_library_rounded),
            label: const Text('لە گەلەری'),
          ),
        ),
      ],
    );
  }
}
