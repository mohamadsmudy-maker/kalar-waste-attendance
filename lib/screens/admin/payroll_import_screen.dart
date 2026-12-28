import 'package:file_selector/file_selector.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../services/attendance_service.dart';
import '../../services/digits.dart';
import '../../services/file_export.dart';
import '../../services/payroll_import.dart';
import '../../services/xlsx_reader.dart';
import '../../theme.dart';
import '../../widgets/pro_frame.dart';
import '../attendance_widgets.dart';
import '../../widgets/att_alert.dart';
import '../../widgets/app_sheet.dart';

/// 📥 هاوردەکردنی لیستی مووچەی مانگێک لە Excel ـی کۆمپانیا.
/// فایلەکە دەخوێندرێتەوە، هەر ناوێک بە کرێکارێکی سیستەم دەبەسترێتەوە، و دوای پەسەندکردن
/// مانگەکە بە هەمان لیستەوە دادەخرێت (ڕاپۆرت، Excel و پسوولەکان هەمان ژمارە دەدەن).
class PayrollImportScreen extends StatefulWidget {
  const PayrollImportScreen({super.key, this.debugBytes, this.compareOnly = false});

  /// 🔍 تەنها بەراورد: هیچ شتێک هەڵناگیرێت و مانگ دانادرێت (بۆ تاقیکردنەوەی سیستەم)
  final bool compareOnly;

  /// بۆ تاقیکردنەوە: فایل بەبێ هەڵبژاردن
  final Uint8List? debugBytes;

  @override
  State<PayrollImportScreen> createState() => _PayrollImportScreenState();
}

class _PayrollImportScreenState extends State<PayrollImportScreen> {
  String? _fileName;
  ParsedPayroll? _parsed;
  DateTime? _month;
  final _rate = TextEditingController();
  ImportResult? _check;
  bool _busy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    final b = widget.debugBytes;
    if (b != null) WidgetsBinding.instance.addPostFrameCallback((_) => _read('test.xlsx', b));
  }

  @override
  void dispose() {
    _rate.dispose();
    super.dispose();
  }

  num get _rateValue => parseDinar(_rate.text) ?? 0;

  Future<void> _pick() async {
    final f = await openFile(acceptedTypeGroups: const [
      XTypeGroup(
        label: 'Excel',
        extensions: ['xlsx'],
        uniformTypeIdentifiers: ['org.openxmlformats.spreadsheetml.sheet'],
        mimeTypes: ['application/vnd.openxmlformats-officedocument.spreadsheetml.sheet'],
      ),
    ]);
    if (f == null) return;
    await _read(f.name, await f.readAsBytes());
  }

  Future<void> _read(String name, Uint8List bytes) async {
    setState(() {
      _busy = true;
      _error = null;
      _parsed = null;
      _check = null;
      _fileName = name;
    });
    try {
      final p = parsePayrollXlsx(bytes);
      if (p.rows.isEmpty) throw const XlsxFormatException('هیچ ناوێک لەم فایلەدا نەدۆزرایەوە');
      final now = DateTime.now();
      final cur = DateTime(now.year, now.month);
      var m = p.month ?? DateTime(now.year, now.month - 1);
      if (m.isAfter(cur)) m = cur;
      setState(() {
        _parsed = p;
        _month = m;
        _rate.text = p.suggestedRate == null ? '' : _num(p.suggestedRate!);
      });
    } on XlsxFormatException catch (e) {
      setState(() => _error = e.message);
    } catch (e) {
      debugPrint('⚠️ payroll import read: $e');
      setState(() => _error = 'فایلەکە نەخوێندرایەوە. دڵنیابە کە فایلی Excel (.xlsx) ـە.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  bool get _rateOk => !(_parsed?.hasUsd ?? false) || _rateValue > 0;

  Future<void> _runCheck() async {
    final p = _parsed, m = _month;
    if (p == null || m == null || !_rateOk) return;
    setState(() {
      _busy = true;
      _check = null;
    });
    try {
      final r = await PayrollImport.send(m, p.rows, _rateValue);
      if (!mounted) return;
      if (r.status != 'checked') {
        attSnack(context, _statusText(r.status), ok: false);
      } else {
        setState(() => _check = r);
      }
    } catch (e) {
      debugPrint('⚠️ payroll import check: $e');
      if (mounted) attSnack(context, friendlyError(e, 'پشکنین نەکرا'), ok: false);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _apply() async {
    final p = _parsed, m = _month, c = _check;
    if (p == null || m == null || c == null) return;
    final ym = '${m.month}/${m.year}';
    final ok = await showDialog<bool>(
      context: context,
      builder: (d) => AttAlert(
        icon: const Icon(Icons.lock_rounded, size: 36),
        title: Text('زیادکردنی لیستی مانگی $ym'),
        content: Text([
          '${p.rows.length} ناو، کۆی ${AttendanceService.money(_total(p))} دینار.',
          if (c.unmatched > 0) '${c.unmatched} ناو بە هیچ کرێکارێکەوە نەبەسترایەوە؛ لە لیستەکەدا دەمێنن بەڵام پسوولەیان نییە.',
          if (c.closed) '⚠️ ئەم مانگە پێشتر داخراوە. لیستی ئێستای دەسڕدرێتەوە و ئەم لیستە جێی دەگرێتەوە.',
          'مانگەکە دادەخرێت و ڕاپۆرت، Excel و پسوولەکانی ئەم مانگە لەم لیستەوە دەبن.',
        ].join('\n\n')),
        actions: [
          TextButton(onPressed: () => Navigator.pop(d, false), child: const Text('نەخێر')),
          FilledButton(onPressed: () => Navigator.pop(d, true), child: const Text('زیادی بکە')),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    setState(() => _busy = true);
    try {
      final r = await PayrollImport.send(m, p.rows, _rateValue, apply: true, replace: c.closed);
      if (!mounted) return;
      if (r.status == 'ok') {
        attSnack(context, 'لیستی مانگی $ym زیاد کرا ✅');
        Navigator.pop(context, m);
      } else {
        attSnack(context, _statusText(r.status), ok: false);
      }
    } catch (e) {
      debugPrint('⚠️ payroll import apply: $e');
      if (mounted) attSnack(context, friendlyError(e, 'زیاد نەکرا'), ok: false);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  static String _statusText(String s) => switch (s) {
        'future' => 'مانگی داهاتوو زیاد ناکرێت',
        'not_ended' => 'مانگ هێشتا تەواو نەبووە. دوای کۆتایی مانگ زیادی بکە (بەراورد ئێستاش دەکرێت)',
        'empty' => 'هیچ ناوێک نییە',
        'already' => 'ئەم مانگە پێشتر داخراوە',
        'forbidden' => 'تەنها سەرپەرشتیار دەتوانێت',
        _ => 'هەڵەیەک ڕوویدا ($s)',
      };

  static String _num(num v) =>
      v == v.roundToDouble() ? AttendanceService.money(v) : v.toStringAsFixed(2).replaceAll(RegExp(r'0$'), '');

  num _total(ParsedPayroll p) => p.sheets.fold<num>(0, (a, s) => a + s.total(_rateValue));

  void _shiftMonth(int d) {
    final m = _month;
    if (m == null) return;
    final n = DateTime(m.year, m.month + d);
    final now = DateTime.now();
    if (n.isAfter(DateTime(now.year, now.month))) return;
    setState(() {
      _month = n;
      _check = null;
    });
  }

  @override
  Widget build(BuildContext context) {
    final p = _parsed;
    return Scaffold(
      appBar: ProBar(title: ProBarTitle(widget.compareOnly ? 'بەراوردی مووچە لەگەڵ سیستەم' : 'زیادکردنی لیستی مووچە لە Excel')),
      body: WideBody(maxWidth: 980, child: AbsorbPointer(
        absorbing: _busy,
        child: ListView(
          padding: const EdgeInsets.all(14),
          children: [
            if (widget.compareOnly) ...[
              _note(Icons.verified_user_rounded, AppColors.brand,
                  'Excel ـی مووچەی مانگێک کە خۆتان بە دەست ئامادەتان کردووە هەڵبژێرە. سیستەم کەس بە کەس '
                  'لەگەڵ ژماردنی خۆی بەراوردی دەکات و جیاوازییەکان نیشان دەدات. هیچ شتێک ناگۆڕێت و مانگ دانادرێت.'),
              const SizedBox(height: 12),
            ],
            _fileCard(),
            if (_error != null) ...[
              const SizedBox(height: 10),
              _note(Icons.error_outline_rounded, attRed, _error!),
            ],
            if (p != null) ...[
              const SizedBox(height: 12),
              _settingsCard(p),
              const SizedBox(height: 12),
              _sheetsCard(p),
              const SizedBox(height: 12),
              if (_check == null)
                FilledButton.icon(
                  onPressed: _busy || !_rateOk ? null : _runCheck,
                  icon: _busy ? _spinner() : const Icon(Icons.manage_search_rounded),
                  key: const Key('payroll-check'),
                  label: Text(widget.compareOnly ? 'بەراورد لەگەڵ سیستەم' : 'پشکنینی ناوەکان'),
                  style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(50)),
                )
              else if (widget.compareOnly)
                _checkCard(p, _check!)
              else ...[
                _checkCard(p, _check!),
                const SizedBox(height: 12),
                FilledButton.icon(
                  onPressed: _busy ? null : _apply,
                  icon: _busy ? _spinner() : const Icon(Icons.lock_rounded),
                  label: Text('زیادکردن و داخستنی مانگی ${_month!.month}/${_month!.year}'),
                  style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(50)),
                ),
              ],
            ],
            const SizedBox(height: 24),
          ],
        ),
      )),
    );
  }

  Widget _spinner() =>
      const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white));

  Widget _note(IconData icon, Color color, String text) => Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(color: color.withValues(alpha: 0.08), borderRadius: BorderRadius.circular(AppRadius.lg)),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Icon(icon, color: color, size: 20),
          const SizedBox(width: 8),
          Expanded(child: Text(text, style: const TextStyle(fontSize: AppText.md, height: 1.5))),
        ]),
      );

  Widget _fileCard() => Card(
        margin: EdgeInsets.zero,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            if (_fileName == null)
              Text(
                'فایلی Excel ـی لیستی مووچەی مانگێک هەڵبژێرە، هەمان شێوەی لیستی کۆمپانیا '
                '(پەڕەکانی ئیدارە، شۆفێران، بەیانیان، ئێواران، بیانی…).\n'
                'هیچ کرێکارێک زیاد یان نەگۆڕدرێت؛ تەنها لیستی مووچەی ئەو مانگە هەڵدەگیرێت.',
                style: TextStyle(fontSize: AppText.md, height: 1.6, color: AppColors.muted),
              )
            else
              Row(children: [
                Icon(Icons.description_rounded, color: AppColors.fg(Color(0xFF1D6F42))),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(_fileName!,
                      maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w700)),
                ),
              ]),
            const SizedBox(height: 12),
            OutlinedButton.icon(
              onPressed: _busy ? null : _pick,
              icon: const Icon(Icons.upload_file_rounded),
              label: Text(_fileName == null ? 'هەڵبژاردنی فایل' : 'فایلێکی تر'),
              style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(46)),
            ),
          ]),
        ),
      );

  Widget _settingsCard(ParsedPayroll p) {
    final m = _month!;
    final now = DateTime.now();
    final canNext = DateTime(m.year, m.month + 1).isAfter(DateTime(now.year, now.month)) == false;
    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text('مانگ', style: TextStyle(fontWeight: FontWeight.w800, color: AppColors.muted)),
          const SizedBox(height: 6),
          Container(
            height: 48,
            decoration: BoxDecoration(borderRadius: BorderRadius.circular(AppRadius.lg), border: Border.all(color: AppColors.line)),
            child: Row(children: [
              IconButton(tooltip: 'پێشوو', onPressed: () => _shiftMonth(-1), icon: const Icon(Icons.chevron_left_rounded)),
              Expanded(
                child: Text('مانگی ${m.month} / ${m.year}',
                    textAlign: TextAlign.center, style: const TextStyle(fontWeight: FontWeight.w900, fontSize: AppText.lg)),
              ),
              IconButton(tooltip: 'دواتر', 
                  onPressed: canNext ? () => _shiftMonth(1) : null, icon: const Icon(Icons.chevron_right_rounded)),
            ]),
          ),
          if (p.month == null)
            Padding(
              padding: EdgeInsets.only(top: 6),
              child: Text('مانگ لە فایلەکەدا نەدۆزرایەوە؛ دڵنیابە کە ئەمە مانگی ڕاستە.',
                  style: TextStyle(fontSize: AppText.sm, color: AppColors.warn)),
            ),
          if (p.hasUsd) ...[
            const SizedBox(height: 14),
            TextField(
              controller: _rate,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              inputFormatters: [const LatinDigitsFormatter(), FilteringTextInputFormatter.allow(RegExp(r'[\d.,]'))],
              onChanged: (_) => setState(() => _check = null),
              decoration: InputDecoration(
                labelText: 'نرخی دۆلار (دینار بۆ 1\$)',
                helperText: p.suggestedRate == null
                    ? 'کرێکارە بیانییەکان بە دۆلارن؛ نرخی ئەو مانگە بنووسە'
                    : 'لە پەڕەی پووختەی فایلەکەوە وەرگیرا',
                border: const OutlineInputBorder(),
              ),
            ),
          ],
        ]),
      ),
    );
  }

  Widget _sheetsCard(ParsedPayroll p) {
    final rate = _rateValue;
    return Card(
      margin: EdgeInsets.zero,
      clipBehavior: Clip.antiAlias,
      child: Column(children: [
        for (final s in p.sheets)
          ListTile(
            dense: true,
            title: Text(s.name, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: AppText.md)),
            subtitle: Text('${s.rows.length} ناو'),
            trailing: Row(mainAxisSize: MainAxisSize.min, children: [
              Text(
                s.usd
                    ? '${_num(s.rawTotal)}\$ = ${AttendanceService.money(s.total(rate))}'
                    : AttendanceService.money(s.total(rate)),
                style: const TextStyle(fontWeight: FontWeight.w800),
              ),
              const SizedBox(width: 6),
              if (s.fileTotal != null)
                Tooltip(
                  message: s.fileTotal == s.rawTotal ? 'وەک کۆی ناو فایلەکەیە' : 'کۆی فایلەکە: ${_num(s.fileTotal!)}',
                  child: Icon(s.fileTotal == s.rawTotal ? Icons.check_circle_rounded : Icons.warning_amber_rounded,
                      size: 18, color: s.fileTotal == s.rawTotal ? attGreen : AppColors.warn),
                ),
            ]),
          ),
        const Divider(height: 1),
        ListTile(
          title: Text('کۆی گشتی • ${p.rows.length} ناو', style: const TextStyle(fontWeight: FontWeight.w900)),
          trailing: Text('${AttendanceService.money(_total(p))} د.',
              style: TextStyle(fontWeight: FontWeight.w900, fontSize: AppText.lg, color: AppColors.deepText)),
        ),
      ]),
    );
  }

  static String _shiftLabel(String k) => switch (k) {
        'morning' => 'بەیانیان',
        'evening' => 'ئێواران',
        _ => k,
      };

  Future<void> _exportCompare(ParsedPayroll p, PayrollCompare c) async {
    final m = _month!;
    try {
      final bytes = buildCompareXlsx(c, m, _total(p), shiftName: _shiftLabel);
      final saved = await exportFile(bytes, 'berawrdi_mucha_${m.year}_${m.month.toString().padLeft(2, '0')}.xlsx',
          subject: 'بەراوردی مووچەی مانگی ${m.month}/${m.year}');
      if (saved != null && mounted) attSnack(context, 'پاشەکەوت کرا: $saved');
    } catch (e) {
      debugPrint('⚠️ compare excel: $e');
      if (mounted) attSnack(context, 'Excel دروست نەکرا', ok: false);
    }
  }

  /// 🔍 بەراورد لەگەڵ ژمێردنی سیستەم
  Widget _compareCard(ParsedPayroll p, PayrollCompare c) {
    if (c.error != null) {
      return _note(Icons.error_outline_rounded, attRed, 'بەراورد لەگەڵ سیستەم نەکرا: ${c.error}');
    }
    final fileTotal = _total(p);
    final diff = fileTotal - c.systemTotal;
    String money(num? v) => v == null ? '—' : AttendanceService.money(v);
    String signed(num v) => '${v > 0 ? '+' : (v < 0 ? '−' : '')}${AttendanceService.money(v.abs())}';
    Widget totalBox(String label, String value, Color color) => Expanded(
          child: Container(
            padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 8),
            decoration: BoxDecoration(color: color.withValues(alpha: 0.08), borderRadius: BorderRadius.circular(AppRadius.lg)),
            child: Column(children: [
              Text(label, style: TextStyle(fontSize: AppText.sm, color: AppColors.muted, fontWeight: FontWeight.w700)),
              const SizedBox(height: 2),
              FittedBox(
                child: Text(value, style: TextStyle(fontWeight: FontWeight.w900, fontSize: AppText.lg, color: color)),
              ),
            ]),
          ),
        );
    Widget group(String title, String sub, Color color, List<CompareRow> rows) => rows.isEmpty
        ? const SizedBox.shrink()
        : Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Container(
              decoration: BoxDecoration(
                border: Border.all(color: AppColors.line),
                borderRadius: BorderRadius.circular(AppRadius.lg),
              ),
              clipBehavior: Clip.antiAlias,
              child: Material(
                type: MaterialType.transparency,
                child: ExpansionTile(
                  title: Text('$title (${rows.length})',
                      style: TextStyle(fontWeight: FontWeight.w800, fontSize: AppText.md, color: color)),
                  subtitle: Text(sub, style: const TextStyle(fontSize: AppText.sm)),
                  children: [
                    for (final r in rows.take(300))
                      ListTile(
                        dense: true,
                        title: Text('${r.name} • ${_shiftLabel(r.shift)}',
                            style: const TextStyle(fontWeight: FontWeight.w700)),
                        subtitle: Text([
                          'فایل: ${money(r.fileNet)}${r.fileDays == null ? '' : ' (${r.fileDays} ڕۆژ)'}',
                          'سیستەم: ${money(r.systemNet)}${r.systemDays == null ? '' : ' (${r.systemDays} ڕۆژ)'}',
                        ].join('   •   ')),
                        trailing: r.diff == 0
                            ? null
                            : Text(signed(r.diff),
                                style: TextStyle(
                                    fontWeight: FontWeight.w900, color: r.diff > 0 ? attRed : attGreen)),
                      ),
                    if (rows.length > 300)
                      const Padding(
                        padding: EdgeInsets.all(10),
                        child: Text('ئەوانی تر لە فایلی Excel ـی بەراوردەکەدا هەن'),
                      ),
                  ],
                ),
              ),
            ),
          );
    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [
            Icon(Icons.compare_arrows_rounded, color: AppColors.brand),
            SizedBox(width: 8),
            Expanded(
              child: Text('بەراورد لەگەڵ ژمێردنی سیستەم',
                  style: TextStyle(fontWeight: FontWeight.w900, fontSize: AppText.lg)),
            ),
          ]),
          Padding(
            padding: EdgeInsets.only(top: 4, bottom: 10),
            child: Text(
              'سیستەم مووچەی هەر کەسێک لە ئامادەبوون، مۆڵەت، لێبڕین و ئیزافیی ئەو مانگە دەژمێرێت. '
              'ئەگەر ئامادەبوون بۆ هەموو ڕۆژەکان تۆمار نەکرابێت، جیاوازی زۆر دەبێت.',
              style: TextStyle(fontSize: AppText.sm, color: AppColors.muted, height: 1.5),
            ),
          ),
          Row(children: [
            totalBox('فایل', money(fileTotal), AppColors.brandDeep),
            const SizedBox(width: 8),
            totalBox('سیستەم', money(c.systemTotal), attBlue),
            const SizedBox(width: 8),
            totalBox('جیاوازی', diff == 0 ? '0' : signed(diff), diff == 0 ? attGreen : (diff > 0 ? attRed : attGreen)),
          ]),
          const SizedBox(height: 10),
          Text(
            c.rows.isEmpty
                ? '✓ هەموو کەسەکان لە فایل و سیستەمدا وەک یەکن'
                : '${c.same} کەس وەک یەکن • ${c.differ.length} جیاوازن'
                    '${c.onlyFile.isEmpty ? '' : ' • ${c.onlyFile.length} تەنها لە فایل'}'
                    '${c.onlySystem.isEmpty ? '' : ' • ${c.onlySystem.length} تەنها لە سیستەم'}',
            style: const TextStyle(fontWeight: FontWeight.w700, fontSize: AppText.sm),
          ),
          group('مووچە یان ڕۆژیان جیاوازە', '+ واتە فایلەکە زیاترە لە سیستەم', AppColors.warn, c.differ),
          group('تەنها لە فایلدا', 'لە سیستەمدا مووچەیان بۆ ئەم شەفتە نییە', attRed, c.onlyFile),
          group('تەنها لە سیستەمدا', 'لە فایلەکەدا نین', attBlue, c.onlySystem),
          if (c.rows.isNotEmpty) ...[
            const SizedBox(height: 10),
            OutlinedButton.icon(
              onPressed: () => _exportCompare(p, c),
              icon: const Icon(Icons.table_view_rounded),
              label: const Text('بەراوردەکە وەک Excel'),
            ),
          ],
        ]),
      ),
    );
  }

  Widget _checkCard(ParsedPayroll p, ImportResult c) {
    final unmatched = p.rows.where((r) => r.workerId == null).toList();
    final review = p.rows.where((r) => r.workerId != null && r.matchedBy != 'name').toList();
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      _note(Icons.check_circle_rounded, attGreen,
          '${c.matched} لە ${p.rows.length} ناو بە کرێکارەکانی سیستەم بەسترانەوە.'),
      if (c.compare != null) ...[
        const SizedBox(height: 12),
        _compareCard(p, c.compare!),
      ],
      if (c.closed) ...[
        const SizedBox(height: 8),
        _note(Icons.lock_rounded, AppColors.warn,
            'ئەم مانگە پێشتر داخراوە. ئەگەر بەردەوام بیت، لیستە کۆنەکەی ئەم لیستە جێی دەگرێتەوە.'),
      ] else if (c.attendanceRows > 0) ...[
        const SizedBox(height: 8),
        _note(Icons.info_outline_rounded, attBlue,
            'ئەم مانگە ${c.attendanceRows} تۆماری ئامادەبوونی تێدایە. ئەوانە دەمێنن، بەڵام مووچەی ئەم مانگە لەم لیستەوە دەبێت.'),
      ],
      if (unmatched.isNotEmpty) ...[
        const SizedBox(height: 12),
        _listCard('نەبەسترانەوە (${unmatched.length})',
            'لە لیستەکەدا دەمێنن، بەڵام لە سیستەمدا نین یان ناویان زۆر جیاوازە', attRed, [
          for (final r in unmatched) (r.name, r.sheet),
        ]),
      ],
      if (review.isNotEmpty) ...[
        const SizedBox(height: 12),
        _listCard('بە ناوی نزیک یان مۆبایل بەسترانەوە (${review.length})', 'تکایە بپشکنە', AppColors.warn, [
          for (final r in review) (r.name, '← ${r.matchedName} • ${r.sheet}'),
        ]),
      ],
    ]);
  }

  Widget _listCard(String title, String sub, Color color, List<(String, String)> items) => Card(
        margin: EdgeInsets.zero,
        clipBehavior: Clip.antiAlias,
        child: ExpansionTile(
          initiallyExpanded: items.length <= 12,
          leading: Icon(Icons.person_search_rounded, color: color),
          title: Text(title, style: TextStyle(fontWeight: FontWeight.w800, color: color, fontSize: AppText.md)),
          subtitle: Text(sub, style: const TextStyle(fontSize: AppText.sm)),
          children: [
            for (final (a, b) in items)
              ListTile(
                dense: true,
                title: Text(a, style: const TextStyle(fontWeight: FontWeight.w700)),
                subtitle: Text(b),
              ),
          ],
        ),
      );
}
