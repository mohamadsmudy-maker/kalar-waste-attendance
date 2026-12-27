// 💰 دانی مووچە: پێدەر (وەک ڕزگار و نەبەرد) QR ـی باجی کارمەند دەخوێنێتەوە،
// بڕەکە دەبینێت، «دام» دەکات ← کارمەند ئاگادار دەکرێتەوە و لە ئێکسڵ ✓ دادەنرێت.

import 'package:flutter/material.dart';

import '../services/attendance_service.dart';
import '../services/digits.dart';
import '../services/payout_service.dart';
import '../theme.dart';
import '../widgets/att_alert.dart';
import 'attendance_widgets.dart';
import 'qr_scan_screen.dart';
import '../widgets/app_sheet.dart';
import '../widgets/app_window.dart';
import '../widgets/min_box.dart';

bool payQrOk(String v) => RegExp(r'^\s*KW[:\-]0*\d{1,12}\s*$', caseSensitive: false).hasMatch(v);

const _months = [
  'کانوونی دووەم',
  'شوبات',
  'ئازار',
  'نیسان',
  'ئایار',
  'حوزەیران',
  'تەممووز',
  'ئاب',
  'ئەیلوول',
  'تشرینی یەکەم',
  'تشرینی دووەم',
  'کانوونی یەکەم',
];
String payMonthName(DateTime m) => '${_months[m.month - 1]} ${m.year}';

String _hm(DateTime t) => '${t.day}/${t.month} ${attTime(t)}';

class PayoutScreen extends StatefulWidget {
  const PayoutScreen({
    super.key,
    this.month,
    this.admin = false,
    this.lookup,
    this.recorder,
    this.loader,
    this.counter,
    this.closedCheck,
  });

  final DateTime? month;

  /// سەرپەرشتیار: دەتوانێت پێدەرەکان دیاری بکات
  final bool admin;

  // بۆ تێست
  final Future<Object> Function(String code, DateTime month)? lookup;
  final Future<String> Function(int worker, DateTime month, bool scanned)? recorder;
  final Future<List<Payout>> Function(DateTime month)? loader;
  final Future<int> Function(DateTime month)? counter;
  final Future<bool> Function(DateTime month)? closedCheck;

  @override
  State<PayoutScreen> createState() => _PayoutScreenState();
}

class _PayoutScreenState extends State<PayoutScreen> {
  late DateTime _month;
  List<Payout> _list = [];
  int _expected = 0;
  bool _loading = true, _busy = false;

  /// مانگەکە داخراوە؟ (null = نەزانراو). تا دانەخرێت سکان ناچالاکە.
  bool? _closed;
  String? _err;
  String _q = '';

  @override
  void initState() {
    super.initState();
    final now = DateTime.now();
    // بە شێوەی بنەڕەت مانگی پێشوو (مووچە دوای کۆتایی مانگ دەدرێت)
    _month = widget.month ?? DateTime(now.year, now.month - 1);
    _load();
  }

  int _seq = 0;

  Future<void> _load() async {
    final seq = ++_seq;
    final m = _month;
    setState(() {
      _loading = true;
      _err = null;
    });
    try {
      final (l, n, closed) = await (
        (widget.loader ?? PayoutService.list)(m),
        (widget.counter ?? PayoutService.expected)(m),
        (widget.closedCheck ?? PayoutService.isClosed)(m),
      ).wait;
      // وەڵامی مانگێکی کۆن (دوای گۆڕینی مانگ) پشتگوێ دەخرێت
      if (!mounted || seq != _seq) return;
      setState(() {
        _list = l;
        _expected = n;
        _closed = closed;
      });
    } catch (e) {
      if (mounted && seq == _seq) setState(() => _err = 'لیست نەهات. ئینتەرنێت بپشکنە و دووبارە هەوڵ بدەرەوە.');
    } finally {
      if (mounted && seq == _seq) setState(() => _loading = false);
    }
  }

  void _shift(int d) {
    final n = DateTime(_month.year, _month.month + d);
    final now = DateTime.now();
    if (n.isAfter(DateTime(now.year, now.month))) return;
    setState(() {
      _month = n;
      _closed = null;
    });
    _load();
  }

  Future<void> _scan() async {
    final code = await Navigator.of(context).push<String>(
      MaterialPageRoute(
        builder: (_) => const QrScanScreen(
          accept: payQrOk,
          title: 'QR ـی باجی کارمەند بخوێنەوە',
          hint: 'باجەکەی کارمەند بخەرە ناو چوارچێوەکە.',
          wrongHint: 'ئەمە QR ـی باجی کارمەند نییە.',
        ),
      ),
    );
    if (code == null || !mounted) return;
    await _find(code, scanned: true);
  }

  Future<void> _manual() async {
    final c = TextEditingController();
    final v = await showDialog<String>(
      context: context,
      builder: (ctx) => Directionality(
        textDirection: TextDirection.rtl,
        child: AttAlert(
          icon: Icon(Icons.keyboard_rounded, color: attOrange, size: 32),
          title: const Text('ژمارەی باج بنووسە', textAlign: TextAlign.center),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text(
                'تەنها ئەگەر باجەکە نییە یان ناخوێنرێتەوە. لە ئێکسڵ وەک «بێ سکان» تۆمار دەکرێت.',
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 12),
              TextField(
                key: const Key('pay-manual-code'),
                controller: c,
                autofocus: true,
                keyboardType: TextInputType.number,
                textAlign: TextAlign.center,
                decoration: const InputDecoration(hintText: 'نموونە: 125', prefixText: 'KW-'),
              ),
            ],
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('پاشگەزبوونەوە')),
            FilledButton(
              key: const Key('pay-manual-go'),
              onPressed: () => Navigator.pop(ctx, c.text.trim()),
              child: const Text('بگەڕێ'),
            ),
          ],
        ),
      ),
    );
    if (v == null || v.isEmpty || !mounted) return;
    final n = int.tryParse(latinDigits(v).replaceAll(RegExp(r'\D'), ''));
    if (n == null) {
      attSnack(context, 'ژمارەکە هەڵەیە', ok: false);
      return;
    }
    await _find('KW-$n', scanned: false);
  }

  Future<void> _find(String code, {required bool scanned}) async {
    setState(() => _busy = true);
    Object r;
    try {
      r = await (widget.lookup ?? PayoutService.lookup)(code, _month);
    } catch (e) {
      if (mounted) attSnack(context, 'پەیوەندی نییە. مووچە تەنها بە ئینتەرنێت تۆمار دەکرێت.', ok: false);
      return;
    } finally {
      if (mounted) setState(() => _busy = false);
    }
    if (!mounted) return;
    if (r is! PayTarget) {
      attSnack(context, PayoutService.message('$r'), ok: false);
      return;
    }
    await _confirm(r, scanned);
  }

  Future<void> _confirm(PayTarget t, bool scanned) async {
    final go = await showAttSheet<bool>(context, (ctx) => _PayCard(target: t, month: _month, scanned: scanned));
    if (go != true || !mounted) return;
    setState(() => _busy = true);
    try {
      final st = await (widget.recorder ?? ((w, m, s) => PayoutService.record(w, m, scanned: s)))(
        t.id,
        _month,
        scanned,
      );
      if (!mounted) return;
      attSnack(context, PayoutService.message(st), ok: st == 'ok');
      if (st == 'ok') await _load();
    } catch (e) {
      if (mounted) attSnack(context, 'تۆمار نەکرا. ئینتەرنێت بپشکنە.', ok: false);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _undo(Payout p) async {
    final ok = await attConfirm(
      context,
      title: 'تۆماری مووچەی ${p.name} هەڵبوەشێنرێتەوە؟',
      message: 'تەنها ئەگەر بە هەڵە تۆمار کرابێت. ✓ لە ئێکسڵ لادەچێت.',
      action: 'هەڵوەشاندنەوە',
    );
    if (!ok || !mounted) return;
    try {
      final st = await PayoutService.undo(p.id);
      if (!mounted) return;
      attSnack(context, st == 'ok' ? 'هەڵوەشێنرایەوە' : PayoutService.message(st), ok: st == 'ok');
      if (st == 'ok') _load();
    } catch (_) {
      if (mounted) attSnack(context, 'نەکرا. ئینتەرنێت بپشکنە.', ok: false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final canNext = DateTime(_month.year, _month.month + 1).isAfter(DateTime(now.year, now.month)) == false;
    final shown = _q.isEmpty ? _list : _list.where((p) => p.name.contains(_q) || '${p.workerId}' == _q).toList();
    final total = _list.fold<num>(0, (a, p) => a + (p.amount ?? 0));
    final pct = _expected == 0 ? 0.0 : (_list.length / _expected).clamp(0.0, 1.0);

    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        backgroundColor: AppColors.paper,
        appBar: AppBar(
          title: const Text('دانی مووچە', style: TextStyle(fontWeight: FontWeight.w900)),
          actions: [
            if (widget.admin)
              IconButton(
                key: const Key('pay-payers'),
                tooltip: 'کێ مووچە دەدات',
                icon: const Icon(Icons.manage_accounts_rounded),
                onPressed: () => showAppPage<void>(context, (_) => const _PayersSheet()),
              ),
          ],
        ),
        body: WideBody(maxWidth: 980, child: RefreshIndicator(
          onRefresh: _load,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
            children: [
              // مانگ
              Row(
                children: [
                  IconButton(
                    key: const Key('pay-prev'),
                    tooltip: 'مانگی پێشوو',
                    onPressed: () => _shift(-1),
                    icon: const Icon(Icons.chevron_left_rounded),
                  ),
                  Expanded(
                    child: Text(
                      payMonthName(_month),
                      key: const Key('pay-month'),
                      textAlign: TextAlign.center,
                      style: TextStyle(fontSize: AppText.xl, fontWeight: FontWeight.w900, color: AppColors.ink),
                    ),
                  ),
                  IconButton(
                    key: const Key('pay-next'),
                    tooltip: 'مانگی دواتر',
                    onPressed: canNext ? () => _shift(1) : null,
                    icon: const Icon(Icons.chevron_right_rounded),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              if (_closed == false) _lockedNote(),
              // دوگمەی گەورەی سکان
              if (_closed == true)
                MinBox(
                  height: 92,
                  child: FilledButton(
                    key: const Key('pay-scan'),
                    style: FilledButton.styleFrom(
                      backgroundColor: const Color(0xFF0F3B2A),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppRadius.xl)),
                    ),
                    onPressed: _busy ? null : _scan,
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        _busy
                            ? const SizedBox(
                                width: 30,
                                height: 30,
                                child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2.6),
                              )
                            : const Icon(Icons.qr_code_scanner_rounded, size: 38, color: Color(0xFFF2C14E)),
                        const SizedBox(width: 14),
                        const Flexible(
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            mainAxisSize: MainAxisSize.min,
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'QR ـی کارمەند بخوێنەوە',
                                style: TextStyle(fontSize: AppText.xl, fontWeight: FontWeight.w900, color: Colors.white),
                              ),
                              Text(
                                'دوای ئیمزا، باجەکەی سکان بکە',
                                style: TextStyle(fontSize: AppText.sm, color: Color(0xCCFFFFFF)),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              if (_closed == true)
                Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: TextButton.icon(
                    key: const Key('pay-manual'),
                    onPressed: _busy ? null : _manual,
                    icon: const Icon(Icons.keyboard_rounded, size: 18),
                    label: const Text('باج نییە؟ ژمارەکەی بنووسە'),
                  ),
                ),
              const SizedBox(height: 6),
              // پێشکەوتن
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: AppColors.surface,
                  borderRadius: BorderRadius.circular(AppRadius.lg),
                  border: Border.all(color: AppColors.line),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        Text(
                          '${_list.length}',
                          key: const Key('pay-count'),
                          style: TextStyle(fontSize: AppText.h1, fontWeight: FontWeight.w900, color: AppColors.present),
                        ),
                        Flexible(
                          child: Text(
                            ' / $_expected  کەس مووچەیان وەرگرتووە',
                            style: TextStyle(fontWeight: FontWeight.w800, color: AppColors.muted),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(AppRadius.sm),
                      child: LinearProgressIndicator(
                        value: pct,
                        minHeight: 9,
                        backgroundColor: AppColors.wash,
                        color: AppColors.present,
                      ),
                    ),
                    if (total > 0) ...[
                      const SizedBox(height: 8),
                      Text(
                        'کۆی دراو: ${AttendanceService.money(total)} دینار',
                        style: TextStyle(fontWeight: FontWeight.w800, color: AppColors.ink),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: 14),
              if (_list.length > 6)
                Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: TextField(
                    key: const Key('pay-search'),
                    onChanged: (v) => setState(() => _q = v.trim()),
                    decoration: const InputDecoration(
                      prefixIcon: Icon(Icons.search_rounded),
                      hintText: 'گەڕان بە ناو یان ژمارە',
                    ),
                  ),
                ),
              if (_loading)
                const Padding(
                  padding: EdgeInsets.all(30),
                  child: Center(child: CircularProgressIndicator()),
                )
              else if (_err != null)
                attEmptyView(Icons.wifi_off_rounded, _err!)
              else if (_list.isEmpty)
                attEmptyView(
                  Icons.payments_outlined,
                  'هێشتا کەس مووچەی ${payMonthName(_month)} ی وەرنەگرتووە. باجی یەکەم کارمەند سکان بکە.',
                )
              else
                for (final p in shown) _row(p),
            ],
          ),
        )),
      ),
    );
  }

  Widget _lockedNote() => Container(
    key: const Key('pay-locked'),
    padding: const EdgeInsets.all(16),
    decoration: BoxDecoration(
      color: AppColors.surface,
      borderRadius: BorderRadius.circular(AppRadius.xl),
      border: Border.all(color: AppColors.line),
    ),
    child: Row(
      children: [
        Container(
          width: 52,
          height: 52,
          decoration: BoxDecoration(color: AppColors.wash, borderRadius: BorderRadius.circular(AppRadius.lg)),
          child: Icon(Icons.lock_clock_rounded, size: 28, color: AppColors.muted),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'دانی مووچە هێشتا کارا نییە',
                style: TextStyle(fontSize: AppText.lg, fontWeight: FontWeight.w900, color: AppColors.ink),
              ),
              const SizedBox(height: 2),
              Text(
                'مانگی ${payMonthName(_month)} هێشتا دانەخراوە. دوای ئەوەی مانگ تەواو بوو و سەرپەرشتیار لیستی مووچەکەی داخست، سکانی QR کارا دەبێت.',
                style: TextStyle(color: AppColors.muted, height: 1.4),
              ),
            ],
          ),
        ),
      ],
    ),
  );

  Widget _row(Payout p) => Container(
    key: Key('pay-row-${p.workerId}'),
    margin: const EdgeInsets.only(bottom: 8),
    padding: const EdgeInsets.fromLTRB(12, 10, 6, 10),
    decoration: BoxDecoration(
      color: AppColors.surface,
      borderRadius: BorderRadius.circular(AppRadius.lg),
      border: Border.all(color: AppColors.line),
    ),
    child: Row(
      children: [
        CircleAvatar(
          radius: 18,
          backgroundColor: AppColors.soft(const Color(0xFFDDF3E4)),
          child: Icon(Icons.check_rounded, color: AppColors.present),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                p.name,
                style: TextStyle(fontWeight: FontWeight.w900, color: AppColors.ink),
              ),
              Text(
                [
                  if (p.amount != null) '${AttendanceService.money(p.amount!)} د.',
                  _hm(p.at),
                  if (p.by.isNotEmpty) p.by,
                ].join('  •  '),
                style: TextStyle(fontSize: AppText.sm, color: AppColors.muted),
              ),
              if (!p.scanned)
                Text(
                  'بێ سکان (بە ژمارە)',
                  style: TextStyle(fontSize: AppText.sm, fontWeight: FontWeight.w800, color: AppColors.fg(attOrange)),
                ),
            ],
          ),
        ),
        if (p.mine && DateTime.now().difference(p.at).inMinutes < 60)
          IconButton(
            key: Key('pay-undo-${p.workerId}'),
            tooltip: 'هەڵوەشاندنەوە',
            onPressed: () => _undo(p),
            icon: Icon(Icons.undo_rounded, color: AppColors.muted),
          ),
      ],
    ),
  );
}

/// کارتی پشتڕاستکردنەوە پێش تۆمارکردن
class _PayCard extends StatelessWidget {
  const _PayCard({required this.target, required this.month, required this.scanned});

  final PayTarget target;
  final DateTime month;
  final bool scanned;

  @override
  Widget build(BuildContext context) {
    final t = target;
    return AttSheetFrame(
          title: t.name,
          subtitle: [t.title, t.team, 'KW-${t.id.toString().padLeft(5, '0')}'].where((x) => x.isNotEmpty).join('  •  '),
          accent: t.paid ? attRed : attGreen,
          children: [
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(color: AppColors.wash, borderRadius: BorderRadius.circular(AppRadius.lg)),
              child: Column(
                children: [
                  Text('مووچەی ${payMonthName(month)}', style: TextStyle(color: AppColors.muted)),
                  const SizedBox(height: 4),
                  Text(
                    t.amount != null ? '${AttendanceService.money(t.amount!)} دینار' : '—',
                    key: const Key('pay-amount'),
                    style: TextStyle(fontSize: AppText.h1, fontWeight: FontWeight.w900, color: AppColors.ink),
                  ),
                  if (t.parts.length > 1) _parts(t),
                  if (!t.closed)
                    Padding(
                      padding: const EdgeInsets.only(top: 4),
                      child: Text(
                        'مانگەکە هێشتا دانەخراوە، بۆیە بڕەکە دیار نییە',
                        textAlign: TextAlign.center,
                        style: TextStyle(fontSize: AppText.sm, color: AppColors.fg(attOrange), fontWeight: FontWeight.w700),
                      ),
                    ),
                ],
              ),
            ),
            if (!t.active) _warn('ئەم کەسە ناچالاکە. دڵنیابە پێش دان.'),
            if (!scanned) _warn('باجەکە سکان نەکرا. لە ئێکسڵ «بێ سکان» دەردەکەوێت.'),
            const SizedBox(height: 16),
            if (t.paid) ...[
              Container(
                key: const Key('pay-already'),
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: AppColors.soft(const Color(0xFFFDE2E2)),
                  borderRadius: BorderRadius.circular(AppRadius.lg),
                ),
                child: Text(
                  [
                    'پێشتر مووچەی ئەم مانگەی وەرگرتووە',
                    '${_hm(t.paidAt!)}${t.paidBy != null ? '  •  ${t.paidBy}' : ''}',
                    // بڕی دراو جیاوازە لە لیستەکە (بۆ نموونە لیستەکە دوای دان گۆڕا)
                    if (t.paidAmount != null && t.amount != null && t.paidAmount != t.amount)
                      'ئەوەی پێی درا: ${AttendanceService.money(t.paidAmount!)} دینار',
                  ].join('\n'),
                  textAlign: TextAlign.center,
                  style: TextStyle(fontWeight: FontWeight.w900, color: AppColors.fg(attRed)),
                ),
              ),
              const SizedBox(height: 10),
              OutlinedButton(onPressed: () => Navigator.pop(context, false), child: const Text('داخستن')),
            ] else ...[
              MinBox(
                height: 56,
                child: FilledButton.icon(
                  key: const Key('pay-confirm'),
                  style: FilledButton.styleFrom(backgroundColor: AppColors.fill(attGreen)),
                  onPressed: () => Navigator.pop(context, true),
                  icon: const Icon(Icons.check_circle_rounded),
                  label: const Text('مووچەکەی وەرگرت', style: TextStyle(fontSize: AppText.xl, fontWeight: FontWeight.w900)),
                ),
              ),
              const SizedBox(height: 6),
              TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('پاشگەزبوونەوە')),
            ],
          ],
    );
  }

  /// دوو مووچە: هەر بەشێک (کار، شەفت، ڕۆژ، بڕ). پێکەوە بە یەک جار دەدرێن
  Widget _parts(PayTarget t) => Padding(
    key: const Key('pay-parts'),
    padding: const EdgeInsets.only(top: 12),
    child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Text('${t.parts.length} بەشە، پێکەوە دەدرێن:',
          style: TextStyle(fontSize: AppText.sm, fontWeight: FontWeight.w800, color: AppColors.muted)),
      for (final p in t.parts)
        Container(
          margin: const EdgeInsets.only(top: 8),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
          decoration: BoxDecoration(
            color: AppColors.surface,
            borderRadius: BorderRadius.circular(AppRadius.md),
            border: Border.all(color: AppColors.line),
          ),
          child: Row(children: [
            Icon(p.shift == 'evening' ? Icons.nights_stay_rounded : Icons.wb_sunny_rounded,
                size: 20, color: p.shift == 'evening' ? attBlue : attOrange),
            const SizedBox(width: 10),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(p.title.isEmpty ? p.team : p.title, style: const TextStyle(fontWeight: FontWeight.w800)),
                Text(
                  [p.shift == 'evening' ? 'ئێواران' : 'بەیانیان', if (p.days > 0) '${p.days} ڕۆژ'].join(' • '),
                  style: TextStyle(fontSize: AppText.sm, color: AppColors.muted),
                ),
              ]),
            ),
            const SizedBox(width: 8),
            Text('${AttendanceService.money(p.amount)} د.',
                style: TextStyle(fontWeight: FontWeight.w900, color: AppColors.ink)),
          ]),
        ),
    ]),
  );

  Widget _warn(String s) => Padding(
    padding: const EdgeInsets.only(top: 10),
    child: Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: AppColors.soft(const Color(0xFFFFF1DA)),
        borderRadius: BorderRadius.circular(AppRadius.md),
      ),
      child: Row(
        children: [
          Icon(Icons.warning_amber_rounded, color: AppColors.fg(const Color(0xFF8A4B00))),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              s,
              style: TextStyle(fontWeight: FontWeight.w800, color: AppColors.fg(const Color(0xFF8A4B00))),
            ),
          ),
        ],
      ),
    ),
  );
}

/// سەرپەرشتیار: کێ دەتوانێت مووچە بدات (ستافی ئیدارە)
class _PayersSheet extends StatefulWidget {
  const _PayersSheet();

  @override
  State<_PayersSheet> createState() => _PayersSheetState();
}

class _PayersSheetState extends State<_PayersSheet> {
  List<Map>? _l;
  String? _err;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final l = await PayoutService.payers();
      if (mounted) setState(() => _l = l);
    } catch (_) {
      if (mounted) setState(() => _err = 'لیست نەهات. ئینتەرنێت بپشکنە.');
    }
  }

  Future<void> _toggle(Map m, bool on) async {
    final id = m['id'] as String?;
    if (id == null) {
      attSnack(context, 'ئەم کەسە ئەکاونتی نییە. سەرەتا ئەکاونتی بۆ دروست بکە.', ok: false);
      return;
    }
    try {
      final st = await PayoutService.setPayer(id, on);
      if (!mounted) return;
      if (st == 'ok') {
        setState(() => m['payer'] = on);
      } else {
        attSnack(context, PayoutService.message(st), ok: false);
      }
    } catch (_) {
      if (mounted) attSnack(context, 'نەکرا. ئینتەرنێت بپشکنە.', ok: false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = _l;
    return AppWindow(
      title: 'کێ مووچە دەدات؟',
      subtitle: l == null ? null : '${l.where((m) => m['payer'] == true).length} کەس ڕێگەی پێدراوە',
      icon: Icons.manage_accounts_rounded,
      accent: attGreen,
      children: [
        const AppWindowNote('ئەم کەسانە لە ئەپەکەیان دوگمەی «دانی مووچە» دەبینن و دەتوانن باج سکان بکەن.'),
        const SizedBox(height: 12),
        if (_err != null)
          attEmptyView(Icons.wifi_off_rounded, _err!)
        else if (l == null)
          const Padding(padding: EdgeInsets.all(24), child: Center(child: CircularProgressIndicator()))
        else
          for (final m in l) _row(m),
      ],
    );
  }

  Widget _row(Map m) {
    final on = m['payer'] == true;
    final name = '${m['name'] ?? ''}'.trim();
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Material(
        color: on ? Color.alphaBlend(attGreen.withValues(alpha: .08), AppColors.surface) : AppColors.surface,
        clipBehavior: Clip.antiAlias,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(18),
          side: BorderSide(color: on ? attGreen : AppColors.line, width: on ? 1.6 : 1.2),
        ),
        child: SwitchListTile(
          key: Key('payer-${m['worker_id'] ?? m['id']}'),
          value: on,
          activeTrackColor: AppColors.fill(attGreen),
          onChanged: (v) => _toggle(m, v),
          secondary: CircleAvatar(
            backgroundColor: AppColors.mint,
            child: Text(name.isEmpty ? '?' : name.characters.first,
                style: TextStyle(fontWeight: FontWeight.w900, color: AppColors.deepText)),
          ),
          title: Text(name, style: const TextStyle(fontWeight: FontWeight.w800)),
          subtitle: Text(m['id'] == null ? 'ئەکاونتی نییە' : '${m['title'] ?? ''}'),
        ),
      ),
    );
  }
}
