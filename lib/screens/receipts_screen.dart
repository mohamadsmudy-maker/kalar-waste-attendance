// پشتڕاستکردنەوەی وەرگرتن: ئەو شتانەی بە ناوی منەوە (یان ئۆتۆمبێلەکەم) تۆمار کراون
// بەڵێ وەرمگرت / نا، من وەرم نەگرتووە

import '../widgets/att_alert.dart';
import 'package:flutter/material.dart';

import '../services/receipt_service.dart';
import '../theme.dart';
import '../widgets/pro_frame.dart';
import 'attendance_widgets.dart';
import '../widgets/app_sheet.dart';
import '../widgets/refresh_bus.dart';

Color get _warnBg => AppColors.soft(const Color(0xFFFFF1DA));
Color get _warnFg => AppColors.fg(const Color(0xFF8A4B00));

/// شریتی سەرەوەی شاشە: تەنها کاتێک شتێک چاوەڕێی پشتڕاستکردنەوەیە دەردەکەوێت
class ReceiptsBanner extends StatefulWidget {
  const ReceiptsBanner({super.key, this.card = false});

  /// لە پەڕەی سەرەکی: کارتێکی گۆشەخڕە لە ناو کارتەکانی تر
  final bool card;

  @override
  State<ReceiptsBanner> createState() => _ReceiptsBannerState();
}

class _ReceiptsBannerState extends State<ReceiptsBanner> with RefreshOn {
  @override
  void onRefreshAll() => ReceiptService.refresh();

  @override
  void initState() {
    super.initState();
    ReceiptService.refresh();
  }

  Future<void> _open() async {
    await Navigator.of(context).push(MaterialPageRoute(builder: (_) => const ReceiptsScreen()));
    ReceiptService.refresh();
  }

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<int>(
    valueListenable: ReceiptService.pending,
    builder: (context, n, _) {
      if (n == 0) return const SizedBox.shrink();
      final bar = Material(
        color: _warnBg,
        borderRadius: widget.card ? BorderRadius.circular(AppRadius.xl) : null,
        clipBehavior: widget.card ? Clip.antiAlias : Clip.none,
        child: InkWell(
          key: const Key('receipts-banner'),
          onTap: _open,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
            child: Row(
              children: [
                Icon(Icons.inventory_2_rounded, color: _warnFg),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    '$n شت چاوەڕێی پشتڕاستکردنەوەی تۆیە. وەرتگرتووە؟',
                    style: TextStyle(fontWeight: FontWeight.w900, color: _warnFg),
                  ),
                ),
                Text('بینین', style: TextStyle(fontWeight: FontWeight.w900, color: _warnFg)),
                Icon(Icons.chevron_right_rounded, color: _warnFg),
              ],
            ),
          ),
        ),
      );
      return widget.card ? Padding(padding: const EdgeInsets.only(top: 12), child: bar) : bar;
    },
  );
}

class ReceiptsScreen extends StatefulWidget {
  const ReceiptsScreen({super.key});

  @override
  State<ReceiptsScreen> createState() => _ReceiptsScreenState();
}

class _ReceiptsScreenState extends State<ReceiptsScreen> with RefreshOn {
  @override
  void onRefreshAll() => _load();

  List<Receipt>? _list;
  bool _error = false;
  final _busy = <String>{};

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _error = false);
    try {
      final l = await ReceiptService.mine();
      if (mounted) setState(() => _list = l);
    } catch (e) {
      debugPrint('⚠️ receipts: $e');
      if (mounted) setState(() => _error = true);
    }
  }

  Future<void> _answer(Receipt r, bool ok) async {
    var note = '';
    if (!ok) {
      final t = await _askWhy(r);
      if (t == null || !mounted) return;
      note = t;
    }
    final key = '${r.src}${r.id}';
    setState(() => _busy.add(key));
    try {
      final res = await ReceiptService.confirm(r, ok, note: note);
      if (!mounted) return;
      attSnack(context, ReceiptService.message(res), ok: res == 'ok' || res == 'queued');
      if (res == 'ok' || res == 'queued') {
        setState(() {
          _list = [for (final x in _list ?? <Receipt>[]) x.id == r.id && x.src == r.src ? x.copyWith(status: ok ? 'yes' : 'no', note: note) : x];
          ReceiptService.pending.value = _list!.where((x) => x.pending).length;
        });
      }
    } catch (e) {
      if (mounted) attSnack(context, friendlyError(e), ok: false);
    } finally {
      if (mounted) setState(() => _busy.remove(key));
    }
  }

  Future<String?> _askWhy(Receipt r) {
    final c = TextEditingController();
    return showDialog<String>(
      context: context,
      builder: (ctx) => Directionality(
        textDirection: TextDirection.rtl,
        child: AttAlert(
          icon: Icon(Icons.report_gmailerrorred_rounded, color: attRed),
          title: const Text('وەرت نەگرتووە؟'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                '«${r.title}» بە ناوی ${r.mine ? 'تۆوە' : r.forName} تۆمار کراوە. سەرپەرشتیار ئاگادار دەکرێتەوە و لێی دەپرسێتەوە.',
                style: TextStyle(color: AppColors.muted),
              ),
              const SizedBox(height: 12),
              TextField(
                key: const Key('receipt-why'),
                controller: c,
                maxLength: 300,
                maxLines: 2,
                decoration: const InputDecoration(labelText: 'تێبینی (ئارەزوومەندانە)', hintText: 'بۆ نموونە: هیچم وەرنەگرتووە'),
              ),
            ],
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('پاشگەزبوونەوە')),
            FilledButton(
              key: const Key('receipt-why-send'),
              style: FilledButton.styleFrom(backgroundColor: AppColors.fill(attRed)),
              onPressed: () => Navigator.pop(ctx, c.text),
              child: const Text('نا، وەرم نەگرتووە'),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l = _list;
    final pending = l?.where((x) => x.pending).toList() ?? const <Receipt>[];
    final done = l?.where((x) => !x.pending).toList() ?? const <Receipt>[];
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        backgroundColor: AppColors.paper,
        appBar: ProBar(title: const ProBarTitle('وەرگرتنەکانم')),
        body: WideBody(maxWidth: 980, child: RefreshIndicator(
          onRefresh: _load,
          child: l == null
              ? ListView(children: [
                  const SizedBox(height: 120),
                  Center(
                    child: _error
                        ? Column(children: [
                            const Text('بار نەبوو'),
                            TextButton(onPressed: _load, child: const Text('دووبارە')),
                          ])
                        : const CircularProgressIndicator(),
                  ),
                ])
              : ListView(
                  padding: const EdgeInsets.fromLTRB(14, 14, 14, 30),
                  children: [
                    Center(
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 680),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Container(
                              padding: const EdgeInsets.all(12),
                              decoration: BoxDecoration(color: AppColors.wash, borderRadius: BorderRadius.circular(AppRadius.lg)),
                              child: Text(
                                'هەر کەرەستە، گاز یان چاککردنەوەیەک بە ناوی تۆ یان ئۆتۆمبێلەکەتەوە تۆمار بکرێت لێرە دەردەکەوێت. '
                                'ئەگەر وەرت نەگرتووە «نا» دابگرە. ئەگەر 48 کاتژمێر وەڵام نەدەیتەوە، بە وەرگیراو دادەنرێت.',
                                style: TextStyle(fontSize: AppText.sm, color: AppColors.muted),
                              ),
                            ),
                            const SizedBox(height: 14),
                            if (pending.isEmpty)
                              Padding(
                                padding: const EdgeInsets.symmetric(vertical: 24),
                                child: Column(children: [
                                  Icon(Icons.task_alt_rounded, size: 48, color: AppColors.present),
                                  const SizedBox(height: 8),
                                  const Text('هیچ شتێک چاوەڕێی وەڵامی تۆ نییە', style: TextStyle(fontWeight: FontWeight.w800)),
                                ]),
                              ),
                            for (final r in pending) _PendingCard(r: r, busy: _busy.contains('${r.src}${r.id}'), onAnswer: _answer),
                            if (done.isNotEmpty) ...[
                              const SizedBox(height: 18),
                              Text('پێشتر', style: TextStyle(fontWeight: FontWeight.w900, color: AppColors.muted)),
                              const SizedBox(height: 8),
                              for (final r in done) _DoneRow(r: r),
                            ],
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
        )),
      ),
    );
  }
}

IconData _icon(Receipt r) => r.repair
    ? Icons.build_rounded
    : r.title.contains('لیتر')
        ? Icons.local_gas_station_rounded
        : Icons.inventory_2_rounded;

class _PendingCard extends StatelessWidget {
  const _PendingCard({required this.r, required this.busy, required this.onAnswer});
  final Receipt r;
  final bool busy;
  final void Function(Receipt, bool) onAnswer;

  @override
  Widget build(BuildContext context) => Container(
    key: Key('receipt-${r.src}-${r.id}'),
    margin: const EdgeInsets.only(bottom: 12),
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
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            CircleAvatar(
              radius: 22,
              backgroundColor: _warnBg,
              child: Icon(_icon(r), color: _warnFg),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (!r.mine)
                    Text('بۆ: ${r.forName} (مۆبایلی نییە)',
                        style: TextStyle(fontSize: AppText.sm, fontWeight: FontWeight.w800, color: AppColors.brand)),
                  Text(r.title, style: const TextStyle(fontWeight: FontWeight.w900, fontSize: AppText.lg)),
                  if (r.detail.isNotEmpty) Text(r.detail, style: TextStyle(fontSize: AppText.sm, color: AppColors.muted)),
                  const SizedBox(height: 2),
                  Text(
                    [attAgo(r.at, time: true), if (r.by.isNotEmpty) '${r.repair ? 'وەرشە' : 'مەخزەن'}: ${r.by}'].join(' • '),
                    style: TextStyle(fontSize: AppText.sm, color: AppColors.muted),
                  ),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(
              child: FilledButton.icon(
                key: Key('receipt-yes-${r.src}-${r.id}'),
                style: FilledButton.styleFrom(
                  backgroundColor: AppColors.present,
                  minimumSize: const Size.fromHeight(48),
                ),
                onPressed: busy ? null : () => onAnswer(r, true),
                icon: const Icon(Icons.check_rounded),
                label: Text(r.repair ? 'بەڵێ، کرا' : 'بەڵێ، وەرمگرت', style: const TextStyle(fontWeight: FontWeight.w900)),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: OutlinedButton.icon(
                key: Key('receipt-no-${r.src}-${r.id}'),
                style: OutlinedButton.styleFrom(
                  foregroundColor: attRed,
                  side: BorderSide(color: attRed),
                  minimumSize: const Size.fromHeight(48),
                ),
                onPressed: busy ? null : () => onAnswer(r, false),
                icon: const Icon(Icons.close_rounded),
                label: Text(r.repair ? 'نا، نەکراوە' : 'نا، وەرم نەگرتووە', style: const TextStyle(fontWeight: FontWeight.w900)),
              ),
            ),
          ],
        ),
      ],
    ),
  );
}

class _DoneRow extends StatelessWidget {
  const _DoneRow({required this.r});
  final Receipt r;

  @override
  Widget build(BuildContext context) {
    final (label, color, icon) = switch (r.status) {
      'yes' => ('وەرگیرا', AppColors.present, Icons.check_circle_rounded),
      'no' => ('ڕەتکرایەوە', attRed, Icons.cancel_rounded),
      _ => ('خۆکار وەرگیرا', AppColors.muted, Icons.schedule_rounded),
    };
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        children: [
          Icon(icon, color: color, size: 20),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              [r.title, if (!r.mine) r.forName, attAgo(r.at, time: true)].join(' • '),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: AppText.sm),
            ),
          ),
          Text(label, style: TextStyle(fontSize: AppText.sm, fontWeight: FontWeight.w800, color: color)),
        ],
      ),
    );
  }
}

/// سەرپەرشتیار: ئەو وەرگرتنانەی کرێکار یان شۆفێر ڕەتی کردوونەتەوە (بۆ کەسانی تر بەتاڵە)
class DenialsBanner extends StatefulWidget {
  const DenialsBanner({super.key, this.src, this.loader});

  /// store یان repair؛ null = هەردووکیان
  final String? src;

  @visibleForTesting
  final Future<List<ReceiptDenial>> Function()? loader;

  @override
  State<DenialsBanner> createState() => _DenialsBannerState();
}

class _DenialsBannerState extends State<DenialsBanner> {
  List<ReceiptDenial> _list = const [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final l = await (widget.loader ?? ReceiptService.denials)();
      if (mounted) setState(() => _list = [for (final d in l) if (widget.src == null || d.src == widget.src) d]);
    } catch (e) {
      debugPrint('⚠️ denials: $e');
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_list.isEmpty) return const SizedBox.shrink();
    return Material(
      color: AppColors.soft(const Color(0xFFFDE4E1)),
      child: InkWell(
        key: const Key('denials-banner'),
        onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => DenialsScreen(list: _list))),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
          child: Row(children: [
            Icon(Icons.report_rounded, color: attRed),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                '${_list.length} تۆمار ڕەتکراوەتەوە: وەرگر دەڵێت وەری نەگرتووە (30 ڕۆژی ڕابردوو)',
                style: TextStyle(fontWeight: FontWeight.w900, color: AppColors.fg(const Color(0xFF8E1F17))),
              ),
            ),
            Icon(Icons.chevron_right_rounded, color: AppColors.fg(const Color(0xFF8E1F17))),
          ]),
        ),
      ),
    );
  }
}

class DenialsScreen extends StatelessWidget {
  const DenialsScreen({super.key, required this.list});
  final List<ReceiptDenial> list;

  @override
  Widget build(BuildContext context) => Directionality(
    textDirection: TextDirection.rtl,
    child: Scaffold(
      backgroundColor: AppColors.paper,
      appBar: ProBar(title: const ProBarTitle('وەرگرتنە ڕەتکراوەکان')),
      body: WideBody(maxWidth: 980, child: ListView(
        padding: const EdgeInsets.fromLTRB(14, 14, 14, 30),
        children: [
          Text(
            'ئەمانە تۆمار کراون بەڵام کرێکار یان شۆفێرەکە دەڵێت وەری نەگرتووە یان نەکراوە. '
            'لەگەڵ تۆمارکەر و وەرگر قسە بکە.',
            style: TextStyle(fontSize: AppText.sm, color: AppColors.muted),
          ),
          const SizedBox(height: 12),
          for (final d in list)
            Container(
              margin: const EdgeInsets.only(bottom: 10),
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: AppColors.surface,
                borderRadius: BorderRadius.circular(AppRadius.lg),
                border: Border.all(color: attRed.withValues(alpha: 0.35)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(children: [
                    Icon(d.src == 'repair' ? Icons.build_rounded : Icons.inventory_2_rounded, size: 18, color: attRed),
                    const SizedBox(width: 6),
                    Expanded(child: Text(d.title, style: const TextStyle(fontWeight: FontWeight.w900))),
                  ]),
                  if (d.detail.isNotEmpty) Text(d.detail, style: TextStyle(fontSize: AppText.sm, color: AppColors.muted)),
                  const SizedBox(height: 4),
                  Text('وەرگر: ${d.forName}  •  تۆمارکەر: ${d.by.isEmpty ? '—' : d.by}  •  ${attAgo(d.at, time: true)}',
                      style: const TextStyle(fontSize: AppText.sm)),
                  if ((d.note ?? '').isNotEmpty)
                    Text('«${d.note}»', style: TextStyle(fontSize: AppText.sm, color: attRed, fontWeight: FontWeight.w700)),
                ],
              ),
            ),
        ],
      )),
    ),
  );
}
