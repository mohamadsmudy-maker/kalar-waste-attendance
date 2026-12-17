// lib/screens/workshop/repair_form_screen.dart
//
// 🔧 تۆماری چاکردنەوەیەک: جۆر، چی کرا، پارچەکان (ناو × ژمارە × نرخ)، کرێی وەستا،
// وەرشە/دووکان، ژمارەی وەسڵ، وێنەی وەسڵ، ڕێکەوت، کیلۆمەتر و گۆڕینی داهاتووی زەیت.
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../../services/attendance_service.dart';
import '../../services/store_service.dart' show storeQty;
import '../../services/workshop_service.dart';
import '../../theme.dart';
import '../attendance_widgets.dart';
import '../store/store_screen.dart' show storeInput, storeError;
import 'workshop_screen.dart' show kindIcon, kindColor, wsDate;
import '../../widgets/app_sheet.dart';

Color get _deep => AppColors.brandDeep;
Color get _bg => AppColors.wash;
Color get _line => AppColors.line;
Color get _muted => AppColors.muted;
Color get _gold => AppColors.gold;

String _money(num v) => AttendanceService.money(v);
num? _num(String s) => num.tryParse(s.replaceAll(',', '').replaceAll('٬', '').trim());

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
  num get total => ((_num(qty.text) ?? 0) * (_num(price.text) ?? 0)).round();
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

  int? get _odometer => _num(_odo.text)?.toInt() ?? widget.vehicle.odometer;

  num get _total => _rows.fold<num>(0, (a, r) => a + r.total) + (_num(_labor.text) ?? 0);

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
      builder: (ctx) => Directionality(
        textDirection: TextDirection.rtl,
        child: SafeArea(
          child: ConstrainedBox(
            constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(ctx).height * .7),
            child: ListView(
              shrinkWrap: true,
              children: [
                const ListTile(
                  title: Text('پارچە لە مەخزەن', style: TextStyle(fontWeight: FontWeight.w900, fontSize: AppText.xl)),
                  subtitle: Text('دوای تۆمارکردن لە مەخزەن کەم دەبێتەوە'),
                ),
                if (items.isEmpty)
                  const Padding(
                    padding: EdgeInsets.all(24),
                    child: Text('مەخزەن هیچ کەرەستەیەکی تێدا نییە', textAlign: TextAlign.center),
                  ),
                for (final x in items)
                  ListTile(
                    key: Key('store-item-${x.id}'),
                    enabled: x.onHand > 0,
                    leading: const Icon(Icons.inventory_2_rounded),
                    title: Text(x.name, style: const TextStyle(fontWeight: FontWeight.w800)),
                    subtitle: Text(
                      'ماوە: ${storeQty(x.onHand)} ${x.unit}'
                      '${x.avgPrice == null ? '' : '  •  نرخ: ${_money(x.avgPrice!)} د'}',
                    ),
                    onTap: () => Navigator.pop(ctx, x),
                  ),
              ],
            ),
          ),
        ),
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
      final q = _num(r.qty.text);
      final p = _num(r.price.text) ?? 0;
      if (r.name.text.trim().isEmpty) {
        _err = 'ناوی پارچەکە بنووسە';
        return null;
      }
      if (q == null || q <= 0) {
        _err = 'ژمارەی «${r.name.text.trim()}» دروست نییە';
        return null;
      }
      if (p < 0) {
        _err = 'نرخی «${r.name.text.trim()}» دروست نییە';
        return null;
      }
      final st = r.store;
      if (st != null) {
        final want = _rows.where((x) => x.store?.id == st.id).fold<num>(0, (a, x) => a + (_num(x.qty.text) ?? 0));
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
    final labor = _num(_labor.text) ?? 0;
    if (labor < 0) {
      _err = 'کرێی وەستا دروست نییە';
      return null;
    }
    final odo = _odo.text.trim().isEmpty ? null : _num(_odo.text)?.toInt();
    if (_odo.text.trim().isNotEmpty && (odo == null || odo < 0)) {
      _err = 'کیلۆمەتر دروست نییە';
      return null;
    }
    final next = _kind == 'oil' && _next.text.trim().isNotEmpty ? _num(_next.text)?.toInt() : null;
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
    final v = widget.vehicle;
    final open = widget.openRepair;
    return Directionality(
      textDirection: TextDirection.rtl,
      child: PopScope(
        canPop: !_busy,
        child: Scaffold(
          backgroundColor: _bg,
          appBar: AppBar(
            backgroundColor: _deep,
            foregroundColor: Colors.white,
            surfaceTintColor: Colors.transparent,
            title: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  open == null ? 'چاکردنەوەی نوێ' : 'چاکردنی کێشە',
                  style: const TextStyle(fontWeight: FontWeight.w900, fontSize: AppText.xl),
                ),
                Text(v.label, style: const TextStyle(fontSize: AppText.sm, color: Colors.white70)),
              ],
            ),
          ),
          body: ListView(
            padding: const EdgeInsets.fromLTRB(14, 14, 14, 30),
            children: [
              Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 680),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (!widget.scanned)
                        Container(
                          key: const Key('ws-not-scanned'),
                          margin: const EdgeInsets.only(bottom: 12),
                          padding: const EdgeInsets.all(10),
                          decoration: BoxDecoration(
                            color: AppColors.soft(const Color(0xFFFFF3DC)),
                            borderRadius: BorderRadius.circular(AppRadius.md),
                          ),
                          child: Row(children: [
                            Icon(Icons.qr_code_2_rounded, size: 20, color: AppColors.warn),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                'ئۆتۆمبێلەکە لە لیستەوە کرایەوە، بۆیە ئەم تۆمارە بە «بێ سکان» دەچێت و ئەدمین دەیبینێت. '
                                'باشترە لە پەڕەی وەرشە «سکانی ئۆتۆمبێل» بکەیت.',
                                style: TextStyle(fontSize: AppText.sm, color: AppColors.warn),
                              ),
                            ),
                          ]),
                        ),
                      if (open != null)
                        Container(
                          margin: const EdgeInsets.only(bottom: 12),
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: AppColors.soft(Color(0xFFFFF8EE)),
                            borderRadius: BorderRadius.circular(AppRadius.lg),
                            border: Border.all(color: const Color(0xFFF0C48A)),
                          ),
                          child: Text(
                            'کێشەی ڕاپۆرتکراو: ${open.problem}',
                            style: const TextStyle(fontWeight: FontWeight.w700),
                          ),
                        ),
                      _section('جۆری کار', [
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: [
                            for (final e in repairKinds.entries)
                              ChoiceChip(
                                key: Key('kind-${e.key}'),
                                avatar: Icon(
                                  kindIcon(e.key),
                                  size: 18,
                                  color: _kind == e.key ? Colors.white : kindColor(e.key),
                                ),
                                label: Text(e.value),
                                selected: _kind == e.key,
                                showCheckmark: false,
                                selectedColor: kindColor(e.key),
                                labelStyle: TextStyle(
                                  color: _kind == e.key ? Colors.white : AppColors.ink,
                                  fontWeight: FontWeight.w800,
                                ),
                                onSelected: _busy ? null : (_) => setState(() => _kind = e.key),
                              ),
                          ],
                        ),
                        const SizedBox(height: 12),
                        TextField(
                          key: const Key('repair-work'),
                          controller: _work,
                          maxLength: 500,
                          minLines: 1,
                          maxLines: 3,
                          decoration: storeInput(
                            _kind == 'repair' || _kind == 'other'
                                ? 'چی کرا؟'
                                : 'چی کرا؟ (بەتاڵ = ${repairKinds[_kind]})',
                          ),
                        ),
                      ]),
                      _section('پارچەکان', [
                        for (var i = 0; i < _rows.length; i++) _partRow(i),
                        Align(
                          alignment: AlignmentDirectional.centerStart,
                          child: TextButton.icon(
                            key: const Key('part-add'),
                            onPressed: _busy || _rows.length >= 40 ? null : _addRow,
                            icon: const Icon(Icons.add_circle_outline_rounded),
                            label: const Text('پارچەیەکی تر', style: TextStyle(fontWeight: FontWeight.w800)),
                          ),
                        ),
                        if (_store.any((x) => !x.fuel))
                          Align(
                            alignment: AlignmentDirectional.centerStart,
                            child: TextButton.icon(
                              key: const Key('part-store'),
                              onPressed: _busy || _rows.length >= 40 ? null : _fromStore,
                              icon: const Icon(Icons.inventory_2_rounded),
                              label: const Text('لە مەخزەن', style: TextStyle(fontWeight: FontWeight.w800)),
                            ),
                          ),
                        TextField(
                          key: const Key('repair-labor'),
                          controller: _labor,
                          keyboardType: TextInputType.number,
                          decoration: storeInput('کرێی وەستا', suffix: 'دینار'),
                        ),
                      ]),
                      _section('وەسڵ', [
                        Row(
                          children: [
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
                              child: TextField(
                                controller: _shop,
                                maxLength: 80,
                                decoration: storeInput('وەرشە / دووکان'),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 4),
                        _photoBox(),
                      ]),
                      _section('کات و کیلۆمەتر', [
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
                                      Text(wsDate(_date), style: const TextStyle(fontWeight: FontWeight.w700)),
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
                      if (_err != null) storeError(_err!),
                    ],
                  ),
                ),
              ),
            ],
          ),
          bottomNavigationBar: SafeArea(
            child: Container(
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
              decoration: BoxDecoration(
                color: AppColors.surface,
                border: Border(top: BorderSide(color: _line)),
              ),
              child: Align(
               heightFactor: 1,
               child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 680),
                child: Row(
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
                      ],
                    ),
                  ),
                  SizedBox(
                    height: 52,
                    child: FilledButton.icon(
                      key: const Key('repair-save'),
                      style: FilledButton.styleFrom(
                        backgroundColor: _deep,
                        padding: const EdgeInsets.symmetric(horizontal: 26),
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
               ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _section(String title, List<Widget> children) => Container(
    margin: const EdgeInsets.only(bottom: 12),
    padding: const EdgeInsets.all(14),
    decoration: BoxDecoration(
      color: AppColors.surface,
      borderRadius: BorderRadius.circular(AppRadius.xl),
      border: Border.all(color: _line),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(title, style: const TextStyle(fontWeight: FontWeight.w900, fontSize: AppText.lg)),
        const SizedBox(height: 12),
        ...children,
      ],
    ),
  );

  Widget _partRow(int i) {
    final r = _rows[i];
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.fromLTRB(10, 10, 4, 6),
      decoration: BoxDecoration(color: AppColors.wash, borderRadius: BorderRadius.circular(AppRadius.lg)),
      child: Column(
        children: [
          Row(
            children: [
              if (r.store != null)
                Expanded(
                  child: InputDecorator(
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
                  ),
                )
              else
                Expanded(
                  child: RawAutocomplete<String>(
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
                                  trailing: (_names[o] ?? 0) > 0 ? Text('${_money(_names[o]!)} د') : null,
                                  onTap: () => onSel(o),
                                ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              IconButton(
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
              ),
            ],
          ),
          Row(
            children: [
              SizedBox(
                width: 92,
                child: TextField(
                  key: Key('part-qty-$i'),
                  controller: r.qty,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  decoration: storeInput('ژمارە'),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: TextField(
                  key: Key('part-price-$i'),
                  controller: r.price,
                  keyboardType: TextInputType.number,
                  decoration: storeInput('نرخی دانە', suffix: 'د'),
                ),
              ),
              const SizedBox(width: 8),
              SizedBox(
                width: 92,
                child: Text(
                  _money(r.total),
                  textAlign: TextAlign.center,
                  style: TextStyle(fontWeight: FontWeight.w900, color: AppColors.deepText),
                ),
              ),
            ],
          ),
        ],
      ),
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
