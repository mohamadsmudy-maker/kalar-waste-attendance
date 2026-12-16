// lib/screens/store/store_issue_screen.dart
//
// 📤 دانی کەرەستە: ١) وەرگر (QR ـی باج/ستیکەر، یان گەڕان بە ناو) ٢) کەرەستە ٣) بڕ ← ناردن.
// دوای ناردن: «شتێکی تر بۆ هەمان کەس» یان «کەسێکی تر».
import 'dart:async';

import 'package:flutter/material.dart';

import '../../services/attendance_service.dart' show AttendanceService;
import '../../services/store_service.dart';
import '../../theme.dart';
import '../attendance_widgets.dart';
import '../qr_scan_screen.dart';
import 'store_lots_screen.dart';
import 'store_screen.dart' show storeError, storeInput;

Color get _deep => AppColors.brandDeep;
Color get _bg => AppColors.wash;
Color get _line => AppColors.line;
Color get _muted => AppColors.muted;
Color get _gold => AppColors.gold;
const _fuelC = Color(0xFFB7791F);

bool storeQrOk(String v) => RegExp(r'^\s*K[WV][:\-]0*\d{1,12}\s*$', caseSensitive: false).hasMatch(v);

class StoreIssueScreen extends StatefulWidget {
  const StoreIssueScreen({
    super.key,
    required this.items,
    this.target,
    this.item,
    this.send,
    this.lookup,
    this.lastLoader,
    this.vehicles = const [],
  });

  /// ئۆتۆمبێلەکان: بۆ هەڵبژاردنی خێرا بێ QR
  final List<StoreVehicle> vehicles;

  final List<StoreItem> items;
  final StoreTarget? target;
  final StoreItem? item;

  /// بۆ تاقیکردنەوە
  final Future<IssueResult> Function(int item, num qty, StoreTarget to, String note, int? replace, String? reason)? send;
  final Future<Object> Function(String code)? lookup;
  final Future<List<LastGiven>> Function(int item, StoreTarget to)? lastLoader;

  @override
  State<StoreIssueScreen> createState() => _StoreIssueScreenState();
}

class _StoreIssueScreenState extends State<StoreIssueScreen> {
  late StoreTarget? _to = widget.target;
  late StoreItem? _item = widget.item;
  late final Map<int, num> _onHand = {for (final i in widget.items) i.id: i.onHand};
  final _qty = TextEditingController(text: '1');
  final _note = TextEditingController();
  final _search = TextEditingController();
  List<StoreTarget>? _found;
  Timer? _debounce;
  bool _busy = false, _scanning = false;

  /// وەرگر بە QR ناسرایەوە؟ ئەگەر نا، تۆمارەکە «بێ سکان» دەبێت و ئەدمین دەیبینێت
  bool _scanned = false;

  /// گەڕان بە ناو تەنها کاتێک دەکرێتەوە کە QR نەبێت
  bool _manual = false;
  String? _err;
  bool _changed = false;

  /// دوایین جارەکانی دانی هەمان کەرەستە بە هەمان وەرگر
  List<LastGiven>? _last;
  bool _lastFailed = false;
  int _lastSeq = 0;

  /// گۆڕینەوەی کۆنەکە: null = نا (زیادە)، ئەگەر نا هۆکارەکە
  String? _reason;

  @override
  void initState() {
    super.initState();
    if (_item?.fuel == true) _qty.text = '';
    _loadLast();
  }

  LastGiven? get _openOld => _item == null || _item!.fuel ? null : _last?.where((l) => l.open).firstOrNull;

  Future<void> _loadLast() async {
    final to = _to, it = _item, seq = ++_lastSeq;
    _reason = null;
    _last = null;
    _lastFailed = false;
    if (to == null || it == null) return;
    try {
      final l = await (widget.lastLoader ?? StoreService.lastGiven)(it.id, to);
      if (mounted && seq == _lastSeq) setState(() => _last = l);
    } catch (e) {
      debugPrint('⚠️ last given: $e');
      if (mounted && seq == _lastSeq) setState(() => _lastFailed = true);
    }
  }

  @override
  void dispose() {
    _qty.dispose();
    _note.dispose();
    _search.dispose();
    _debounce?.cancel();
    super.dispose();
  }

  List<StoreItem> get _choices {
    final l = widget.items.where((i) => i.active).toList();
    // ئۆتۆمبێل: گاز سەرەتا؛ کرێکار: کەرەستە سەرەتا
    l.sort((a, b) => (a.fuel == (_to?.vehicle ?? false) ? 0 : 1).compareTo(b.fuel == (_to?.vehicle ?? false) ? 0 : 1));
    return l;
  }

  Future<void> _scan() async {
    setState(() {
      _scanning = true;
      _err = null;
    });
    try {
      final code = await Navigator.of(context).push<String>(
        MaterialPageRoute(
          builder: (_) => const QrScanScreen(
            accept: storeQrOk,
            title: 'QR ـی وەرگر بخوێنەوە',
            hint: 'QR ـی باجی کرێکار یان ستیکەری ئۆتۆمبێل بخەرە ناو چوارچێوەکە.',
            wrongHint: 'ئەمە QR ـی باج یان ستیکەری ئۆتۆمبێل نییە.',
          ),
        ),
      );
      if (code == null || !mounted) return;
      final r = await (widget.lookup ?? StoreService.lookup)(code);
      if (!mounted) return;
      if (r is StoreTarget) {
        setState(() {
          _to = r;
          _scanned = true;
          _manual = false;
        });
        _loadLast();
      } else {
        setState(() => _err = '$r');
      }
    } catch (e) {
      if (mounted) setState(() => _err = friendlyError(e));
    } finally {
      if (mounted) setState(() => _scanning = false);
    }
  }

  void _onSearch(String q) {
    _debounce?.cancel();
    setState(() {}); // ئۆتۆمبێلەکان یەکسەر لە ناو لیستی ناوخۆییدا دەگەڕێن
    if (q.trim().length < 2) return setState(() => _found = null);
    _debounce = Timer(const Duration(milliseconds: 350), () async {
      try {
        final r = await StoreService.people(q);
        if (mounted && _search.text == q) setState(() => _found = r);
      } catch (e) {
        if (mounted) setState(() => _err = friendlyError(e));
      }
    });
  }

  /// ئۆتۆمبێلەکان تەنها لە ئەنجامی گەڕاندا (ناو، ژمارە، تابلۆ یان شۆفێر)
  List<StoreVehicle> get _vehicleHits {
    final q = _search.text.trim().toLowerCase();
    if (q.length < 2) return const [];
    return [
      for (final v in widget.vehicles)
        if ('${v.name} ${v.plate ?? ''} ${v.driver ?? ''}'.toLowerCase().contains(q)) v,
    ].take(12).toList();
  }

  num? get _q => num.tryParse(_qty.text.trim());

  bool get _ready {
    final q = _q;
    return _to != null && _item != null && q != null && q > 0 && !_busy;
  }

  Future<void> _submit() async {
    final to = _to, it = _item, q = _q;
    if (to == null || it == null || q == null) return;
    if (q > (_onHand[it.id] ?? 0)) {
      return setState(() => _err = 'تەنها ${storeQty(_onHand[it.id] ?? 0)} ${it.unit} لە مەخزەن ماوە');
    }
    FocusScope.of(context).unfocus();
    setState(() {
      _busy = true;
      _err = null;
    });
    try {
      final old = _reason == null ? null : _openOld;
      final r = await (widget.send ??
          (i, q, t, n, rep, why) =>
              StoreService.issue(i, q, t, note: n, replace: rep, reason: why, scanned: _scanned))(
        it.id,
        q,
        to,
        _note.text,
        old?.id,
        old == null ? null : _reason,
      );
      if (!mounted) return;
      if (r.queued) {
        // 📴 بێ ئینتەرنێت: هەڵگیرا؛ فۆرمەکە بۆ دانی داهاتوو ئامادە دەکرێتەوە
        attSnack(context, AttendanceService.message('queued'));
        setState(() {
          _busy = false;
          _changed = true;
          _item = null;
          _qty.text = '1';
          _note.clear();
          _last = null;
          _reason = null;
        });
        return;
      }
      if (!r.ok) {
        setState(() {
          _err = StoreService.message(r.status);
          if (r.onHand != null) _onHand[it.id] = r.onHand!;
        });
        return;
      }
      _changed = true;
      setState(() {
        _busy = false;
        if (r.onHand != null) _onHand[it.id] = r.onHand!;
      });
      final next = await _done(it, q, to, r, r.replaced ? _reason : null);
      if (!mounted) return;
      switch (next) {
        case 'same':
          setState(() {
            _item = null;
            _qty.text = '1';
            _note.clear();
            _last = null;
            _reason = null;
          });
        case 'other':
          setState(() {
            _to = null;
            _search.clear();
            _found = null;
            _note.clear();
            _last = null;
            _reason = null;
          });
        default:
          Navigator.of(context).pop(true);
      }
    } catch (e) {
      if (mounted) setState(() => _err = friendlyError(e, 'نەنێردرا، ئینتەرنێت بپشکنە و دووبارە هەوڵ بدەرەوە'));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<String?> _done(StoreItem it, num q, StoreTarget to, IssueResult r, String? swapped) => showModalBottomSheet<String>(
    context: context,
    isDismissible: false,
    enableDrag: false,
    isScrollControlled: true,
    backgroundColor: AppColors.surface,
    shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(26))),
    builder: (ctx) => Directionality(
      textDirection: TextDirection.rtl,
      child: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 22, 20, 14),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              CircleAvatar(
                radius: 30,
                backgroundColor: AppColors.mint,
                child: Icon(Icons.check_rounded, color: AppColors.brand, size: 36),
              ),
              const SizedBox(height: 12),
              Text(
                swapped == null
                    ? '${storeQty(q)} ${it.unit} ${it.name} درا بە ${to.name}'
                    : '${it.name} ـی ${to.name} گۆڕدرایەوە',
                textAlign: TextAlign.center,
                style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 17),
              ),
              if (swapped != null)
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Text(
                    swapped == 'lost'
                        ? 'کۆنەکە وەک «ون بووە» تۆمار کرا و تازەکە درا'
                        : 'کۆنەکە (${storeReasons[swapped]}) وەرگیرا و تازەکە درا • کۆنەکە ناگەڕێتەوە ناو مەخزەن',
                    textAlign: TextAlign.center,
                    style: const TextStyle(color: attBlue, fontWeight: FontWeight.w700, height: 1.5),
                  ),
                ),
              const SizedBox(height: 4),
              Text(
                [
                  if (r.onHand != null) 'ماوە لە مەخزەن: ${storeQty(r.onHand!)} ${it.unit}',
                  if (r.odometer != null) 'کیلۆمەتر: ${storeQty(r.odometer!)}',
                  if (!to.vehicle && !it.fuel) 'خرایە سەر لیستی جل و ئامێری کرێکارەکە',
                ].join('  •  '),
                textAlign: TextAlign.center,
                style: TextStyle(color: _muted, height: 1.5),
              ),
              const SizedBox(height: 18),
              FilledButton(
                style: FilledButton.styleFrom(
                  minimumSize: const Size.fromHeight(50),
                  backgroundColor: _deep,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                ),
                onPressed: () => Navigator.pop(ctx, 'same'),
                child: Text('شتێکی تر بۆ ${to.name}'),
              ),
              const SizedBox(height: 8),
              OutlinedButton(
                style: OutlinedButton.styleFrom(
                  minimumSize: const Size.fromHeight(50),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                ),
                onPressed: () => Navigator.pop(ctx, 'other'),
                child: const Text('کەسێکی تر (QR)'),
              ),
              TextButton(onPressed: () => Navigator.pop(ctx, 'close'), child: const Text('تەواو')),
            ],
          ),
        ),
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: !_busy,
      onPopInvokedWithResult: (did, _) {},
      child: Directionality(
        textDirection: TextDirection.rtl,
        child: Scaffold(
          backgroundColor: _bg,
          appBar: AppBar(
            backgroundColor: _deep,
            foregroundColor: Colors.white,
            title: const Text('دانی کەرەستە', style: TextStyle(fontWeight: FontWeight.w900)),
            leading: BackButton(onPressed: _busy ? null : () => Navigator.of(context).pop(_changed)),
          ),
          body: LayoutBuilder(
            builder: (context, c) {
              final side = c.maxWidth > 700 ? (c.maxWidth - 660) / 2 : 14.0;
              return ListView(
                padding: EdgeInsets.fromLTRB(side, 14, side, 24),
                children: [
                  _step(1, 'وەرگر', _to == null ? _pickTarget() : _targetCard(_to!)),
                  if (_to != null) ...[const SizedBox(height: 14), _step(2, 'کەرەستە', _itemGrid())],
                  if (_to != null && _item != null) ...[const SizedBox(height: 14), _lastBox(_to!, _item!)],
                  if (_to != null && _item != null) ...[const SizedBox(height: 14), _step(3, 'بڕ', _qtyBox(_item!))],
                  if (_err != null) storeError(_err!),
                ],
              );
            },
          ),
          bottomNavigationBar: _to == null || _item == null
              ? null
              : SafeArea(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(14, 8, 14, 10),
                    child: Align(
                     heightFactor: 1,
                     child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 640),
                      child: SizedBox(
                      height: 56,
                      width: double.infinity,
                      child: FilledButton(
                        key: const Key('issue-send'),
                        style: FilledButton.styleFrom(
                          backgroundColor: _deep,
                          disabledBackgroundColor: _deep.withValues(alpha: .35),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                        ),
                        onPressed: _ready ? _submit : null,
                        child: _busy
                            ? const SizedBox(
                                width: 24,
                                height: 24,
                                child: CircularProgressIndicator(strokeWidth: 2.6, color: Colors.white),
                              )
                            : Text(
                                '${_reason != null && _openOld != null ? 'گۆڕینەوە' : 'دان'}: '
                                '${_q == null ? '' : storeQty(_q!)} ${_item!.unit} ${_item!.name}',
                                style: const TextStyle(
                                  fontSize: 16.5,
                                  fontWeight: FontWeight.w900,
                                  color: Colors.white,
                                ),
                              ),
                      ),
                    ),
                     ),
                    ),
                  ),
                ),
        ),
      ),
    );
  }

  Widget _step(int n, String title, Widget child) => Container(
    padding: const EdgeInsets.all(16),
    decoration: BoxDecoration(
      color: AppColors.surface,
      borderRadius: BorderRadius.circular(22),
      border: Border.all(color: _line),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            CircleAvatar(
              radius: 12,
              backgroundColor: _deep,
              child: Text(
                '$n',
                style: TextStyle(color: _gold, fontSize: 12.5, fontWeight: FontWeight.w900),
              ),
            ),
            const SizedBox(width: 8),
            Text(title, style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 15.5)),
          ],
        ),
        const SizedBox(height: 12),
        child,
      ],
    ),
  );

  Widget _targetGrid(List<Widget> tiles) => LayoutBuilder(builder: (context, c) {
        final cols = c.maxWidth >= 520 ? 3 : 2;
        final w = (c.maxWidth - 8 * (cols - 1)) / cols;
        return Wrap(spacing: 8, runSpacing: 8, children: [for (final t in tiles) SizedBox(width: w, child: t)]);
      });

  Widget _targetTile(StoreTarget p, IconData icon, Color color) => Material(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(14),
        child: InkWell(
          key: Key('target-${p.vehicle ? 'v' : 'w'}${p.id}'),
          borderRadius: BorderRadius.circular(14),
          onTap: () {
            setState(() {
              _to = p;
              _scanned = false;
            });
            _loadLast();
          },
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
            decoration: BoxDecoration(borderRadius: BorderRadius.circular(14), border: Border.all(color: _line)),
            child: Row(children: [
              Container(
                width: 34,
                height: 34,
                decoration: BoxDecoration(color: color.withValues(alpha: .1), borderRadius: BorderRadius.circular(10)),
                child: Icon(icon, size: 19, color: color),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(p.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13)),
                  if (p.sub.isNotEmpty)
                    Text(p.sub,
                        maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 11, color: _muted)),
                ]),
              ),
            ]),
          ),
        ),
      );

  Widget _pickTarget() => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      SizedBox(
        height: 92,
        child: FilledButton(
          key: const Key('issue-scan'),
          style: FilledButton.styleFrom(
            backgroundColor: _deep,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
          ),
          onPressed: _scanning ? null : _scan,
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              _scanning
                  ? const SizedBox(
                      width: 30,
                      height: 30,
                      child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2.6),
                    )
                  : Icon(Icons.qr_code_scanner_rounded, size: 38, color: _gold),
              const SizedBox(width: 14),
              const Flexible(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'خوێندنەوەی QR',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 18, fontWeight: FontWeight.w900, color: Colors.white),
                    ),
                    Text('باجی کرێکار یان ستیکەری ئۆتۆمبێل',
                        maxLines: 2, style: TextStyle(fontSize: 12.5, color: Colors.white70)),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
      const SizedBox(height: 10),
      if (!_manual)
        Align(
          child: TextButton.icon(
            key: const Key('issue-manual'),
            onPressed: () => setState(() => _manual = true),
            icon: const Icon(Icons.help_outline_rounded, size: 18),
            label: const Text('QR نییە؟ بە ناو بگەڕێ'),
            style: TextButton.styleFrom(foregroundColor: _muted),
          ),
        ),
      if (!_manual)
        Align(
          child: TextButton.icon(
            key: const Key('issue-lots'),
            onPressed: () => Navigator.of(context).pushReplacement(MaterialPageRoute(
              builder: (_) => StoreLotsScreen(keeper: true, items: widget.items),
            )),
            icon: const Icon(Icons.groups_rounded, size: 18),
            label: const Text('زۆر دانە بۆ چاودێر؟ بە کۆمەڵ بیدە'),
          ),
        )
      else ...[
        Container(
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(
            color: AppColors.soft(const Color(0xFFFFF3DC)),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Row(children: [
            Icon(Icons.info_outline_rounded, size: 18, color: AppColors.fg(const Color(0xFF8A5A00))),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                'تەنها بۆ کەسێک کە مۆبایل و باجی نییە. ئەم دانە بە «بێ سکان» تۆمار دەکرێت و ئەدمین دەیبینێت.',
                style: TextStyle(fontSize: 12.5, color: AppColors.fg(const Color(0xFF8A5A00))),
              ),
            ),
          ]),
        ),
        const SizedBox(height: 10),
        TextField(
          key: const Key('issue-search'),
          controller: _search,
          onChanged: _onSearch,
          autofocus: true,
          decoration: storeInput('ناوی کرێکار، ژمارەکەی یان ئۆتۆمبێل')
              .copyWith(prefixIcon: const Icon(Icons.search_rounded)),
        ),
        if (_found != null && _found!.isEmpty && _vehicleHits.isEmpty)
          Padding(
            padding: const EdgeInsets.all(12),
            child: Text('کەس نەدۆزرایەوە', textAlign: TextAlign.center, style: TextStyle(color: _muted)),
          ),
        if (_found != null && _found!.isNotEmpty) ...[
          const SizedBox(height: 10),
          _targetGrid([for (final p in _found!) _targetTile(p, Icons.person_rounded, AppColors.brand)]),
        ],
        if (_vehicleHits.isNotEmpty) ...[
          const SizedBox(height: 10),
          _targetGrid([
            for (final v in _vehicleHits)
              _targetTile(
                  StoreTarget.vehicle(v.id, v.name,
                      sub: [if (v.plate != null) v.plate!, if (v.driver != null) v.driver!].join(' • ')),
                  Icons.local_shipping_rounded,
                  _deep),
          ]),
        ],
      ],
    ],
  );

  /// دوایین جار کەی ئەم کەرەستەیەی پێدراوە + گۆڕینەوەی کۆنەکە
  Widget _lastBox(StoreTarget to, StoreItem it) {
    final l = _last;
    final old = _openOld;
    final life = it.lifeDays;
    final newest = l == null || l.isEmpty ? null : l.first;
    // پێش تەواوبوونی ماوەی ئاسایی (ئەگەر دیاری کرابێت)، ئەگەر نا لە ٣٠ ڕۆژدا
    final early = newest != null && !it.fuel && newest.days < (life ?? 30);
    final soon = early;
    final recent = l == null ? 0 : l.where((x) => x.days <= 60).length;
    Widget shell(List<Widget> children, {Color? border, Color? bg}) => Container(
      key: const Key('issue-last'),
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
      decoration: BoxDecoration(
        color: bg ?? AppColors.surface,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: border ?? _line, width: 1.3),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: children),
    );
    final head = Row(
      children: [
        Icon(Icons.history_rounded, size: 20, color: soon ? attOrange : AppColors.brand),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            'دوایین جار ${it.name}',
            style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 15),
          ),
        ),
      ],
    );
    if (_lastFailed) {
      return shell([head, const SizedBox(height: 6), Text('نەتوانرا مێژووەکە بار بکرێت', style: TextStyle(color: _muted))]);
    }
    if (l == null) {
      return shell([
        head,
        const SizedBox(height: 10),
        const LinearProgressIndicator(minHeight: 3),
      ]);
    }
    if (l.isEmpty) {
      return shell([
        head,
        const SizedBox(height: 6),
        Text(
          'یەکەم جارە ${it.name} بە ${to.name} دەدرێت',
          style: TextStyle(color: AppColors.present, fontWeight: FontWeight.w700),
        ),
      ]);
    }
    final first = l.first;
    return shell(
      border: soon ? attOrange.withValues(alpha: .6) : _line,
      bg: soon ? AppColors.soft(const Color(0xFFFFF8F0)) : AppColors.surface,
      [
        head,
        const SizedBox(height: 8),
        Text(
          '${first.ago} (${first.at.day}/${first.at.month}) ${storeQty(first.qty)} ${it.unit} پێدراوە',
          key: const Key('issue-last-when'),
          style: TextStyle(fontWeight: FontWeight.w900, fontSize: 15.5, color: soon ? attOrange : AppColors.ink),
        ),
        Text(
          [first.stateLabel, if (first.by.isNotEmpty) 'دەری کرد: ${first.by}'].join('  •  '),
          style: TextStyle(color: _muted, fontSize: 12.5),
        ),
        if (early && life != null)
          _warn('پێش تەواوبوونی ماوەی ئاسایی: ${it.name} بۆ $life ڕۆژە، بەڵام تەنها ${newest.days} ڕۆژ تێپەڕیوە'),
        if (recent >= 2) _warn('ئەمە ${recent + 1}ـەمین جارە لە ٢ مانگدا'),
        if (l.length > 1) ...[
          const SizedBox(height: 8),
          for (final x in l.skip(1).take(3))
            Padding(
              padding: const EdgeInsets.only(bottom: 3),
              child: Row(
                children: [
                  Icon(Icons.circle, size: 6, color: _muted),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      '${x.at.day}/${x.at.month}/${x.at.year} • ${storeQty(x.qty)} ${it.unit} • ${x.stateLabel}',
                      style: TextStyle(color: _muted, fontSize: 12),
                    ),
                  ),
                ],
              ),
            ),
          Text('کۆی ئەم دواییە: ${l.length} جار', style: TextStyle(color: _muted, fontSize: 11.5)),
        ],
        if (old != null) ...[
          const Divider(height: 22),
          const Text('کۆنەکەی چی لێهات؟', style: TextStyle(fontWeight: FontWeight.w900)),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final (k, t, ic) in const [
                (null, 'هیچ، ئەمە زیادەیە', Icons.add_rounded),
                ('broken', 'شکاوە', Icons.heart_broken_rounded),
                ('lost', 'ون بووە', Icons.search_off_rounded),
                ('worn', 'بەکەڵک نەماوە', Icons.hourglass_bottom_rounded),
                ('other', 'هۆکاری تر', Icons.more_horiz_rounded),
              ])
                ChoiceChip(
                  key: Key('reason-${k ?? 'none'}'),
                  selected: _reason == k,
                  showCheckmark: false,
                  avatar: Icon(ic, size: 17, color: _reason == k ? Colors.white : (k == null ? AppColors.brand : attRed)),
                  label: Text(t),
                  labelStyle: TextStyle(fontWeight: FontWeight.w800, color: _reason == k ? Colors.white : AppColors.ink),
                  selectedColor: k == null ? AppColors.brand : attRed,
                  backgroundColor: AppColors.surface,
                  side: BorderSide(color: _reason == k ? Colors.transparent : _line),
                  onSelected: _busy ? null : (_) => setState(() => _reason = k),
                ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            switch (_reason) {
              null => 'کۆنەکەی هێشتا لای خۆی دەمێنێت و ئەمەش دەدرێت.',
              'lost' => 'کۆنەکە وەک «ون بووە» دادەخرێت و ئەمە لە جیاتی دەدرێت.',
              _ => 'کۆنەکە وەربگرە. دادەخرێت و ناگەڕێتەوە ناو مەخزەن، تازەکە لە جیاتی دەدرێت.',
            },
            style: TextStyle(color: _reason == null ? _muted : attRed, fontSize: 12.5, height: 1.5),
          ),
        ],
      ],
    );
  }

  Widget _warn(String t) => Padding(
    padding: const EdgeInsets.only(top: 6),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Icon(Icons.warning_amber_rounded, size: 18, color: attOrange),
        const SizedBox(width: 6),
        Expanded(
          child: Text(t, style: const TextStyle(color: attOrange, fontWeight: FontWeight.w800, fontSize: 13)),
        ),
      ],
    ),
  );

  Widget _targetCard(StoreTarget t) => Row(
    children: [
      CircleAvatar(
        radius: 26,
        backgroundColor: t.vehicle ? AppColors.soft(Color(0xFFFFF3DC)) : AppColors.mint,
        child: Icon(
          t.vehicle ? Icons.local_shipping_rounded : Icons.person_rounded,
          color: t.vehicle ? _fuelC : AppColors.brand,
          size: 28,
        ),
      ),
      const SizedBox(width: 12),
      Expanded(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(t.name, style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 17)),
            if (t.sub.isNotEmpty) Text(t.sub, style: TextStyle(color: _muted, fontSize: 12.5)),
            const SizedBox(height: 4),
            Row(children: [
              Icon(_scanned ? Icons.verified_rounded : Icons.qr_code_2_rounded,
                  size: 15, color: _scanned ? AppColors.present : AppColors.fg(const Color(0xFFB26A00))),
              const SizedBox(width: 4),
              Flexible(
                child: Text(
                  _scanned ? 'بە QR ناسرایەوە' : 'بێ سکان',
                  key: const Key('issue-scan-state'),
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w800,
                    color: _scanned ? AppColors.present : AppColors.fg(const Color(0xFFB26A00)),
                  ),
                ),
              ),
            ]),
          ],
        ),
      ),
      if (!_scanned)
        IconButton(
          key: const Key('issue-rescan'),
          tooltip: 'سکانی QR',
          onPressed: _busy || _scanning ? null : _scan,
          icon: Icon(Icons.qr_code_scanner_rounded, color: AppColors.brand),
        ),
      if (widget.target == null)
        TextButton(
          onPressed: _busy
              ? null
              : () => setState(() {
                  _to = null;
                  _last = null;
                  _reason = null;
                }),
          child: const Text('گۆڕین'),
        ),
    ],
  );

  Widget _itemGrid() => Wrap(
    spacing: 8,
    runSpacing: 8,
    children: [
      for (final it in _choices)
        Builder(
          builder: (_) {
            final on = _item?.id == it.id;
            final have = _onHand[it.id] ?? 0;
            return InkWell(
              borderRadius: BorderRadius.circular(16),
              onTap: _busy || have <= 0
                  ? null
                  : () => setState(() {
                      _item = it;
                      _err = null;
                      if (it.fuel && _qty.text == '1') _qty.text = '';
                      if (!it.fuel && _qty.text.isEmpty) _qty.text = '1';
                      _loadLast();
                    }),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 160),
                width: 150,
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                decoration: BoxDecoration(
                  color: on ? _deep : (have <= 0 ? AppColors.wash : AppColors.surface),
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: on ? _deep : _line, width: 1.4),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Icon(
                          it.fuel ? Icons.local_gas_station_rounded : Icons.inventory_2_rounded,
                          size: 17,
                          color: on ? _gold : (it.fuel ? _fuelC : AppColors.brand),
                        ),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text(
                            it.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(fontWeight: FontWeight.w800, color: on ? Colors.white : AppColors.ink),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(
                      have <= 0 ? 'نەماوە' : 'ماوە: ${storeQty(have)} ${it.unit}',
                      style: TextStyle(fontSize: 12, color: on ? Colors.white70 : (have <= 0 ? attRed : _muted)),
                    ),
                  ],
                ),
              ),
            );
          },
        ),
    ],
  );

  Widget _qtyBox(StoreItem it) {
    void bump(num d) {
      final v = (_q ?? 0) + d;
      if (v < 1) return;
      setState(() => _qty.text = storeQty(v).replaceAll(',', ''));
    }

    final quick = it.fuel ? const [20, 40, 60, 80, 100] : const <int>[];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            if (!it.fuel)
              IconButton.filledTonal(onPressed: _busy ? null : () => bump(-1), icon: const Icon(Icons.remove_rounded)),
            const SizedBox(width: 8),
            Expanded(
              child: TextField(
                key: const Key('issue-qty'),
                controller: _qty,
                enabled: !_busy,
                textAlign: TextAlign.center,
                keyboardType: TextInputType.numberWithOptions(decimal: it.fuel),
                onChanged: (_) => setState(() => _err = null),
                style: TextStyle(fontFamily: AppTheme.display, fontSize: 26, fontWeight: FontWeight.w800),
                decoration: storeInput(
                  '',
                  suffix: it.unit,
                ).copyWith(labelText: null, hintText: it.fuel ? 'چەند لیتر؟' : null),
              ),
            ),
            const SizedBox(width: 8),
            if (!it.fuel)
              IconButton.filledTonal(onPressed: _busy ? null : () => bump(1), icon: const Icon(Icons.add_rounded)),
          ],
        ),
        if (quick.isNotEmpty) ...[
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            children: [
              for (final q in quick)
                ActionChip(label: Text('$q'), onPressed: _busy ? null : () => setState(() => _qty.text = '$q')),
            ],
          ),
        ],
        const SizedBox(height: 10),
        TextField(
          controller: _note,
          enabled: !_busy,
          maxLength: 200,
          decoration: storeInput('تێبینی (ئارەزوومەندانە)'),
        ),
      ],
    );
  }
}
