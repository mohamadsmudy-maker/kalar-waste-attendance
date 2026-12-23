// lib/screens/workshop/repair_requests_screen.dart
//
// 🔧 داواکاری چاککردنەوەکان — شۆفێر دەینێرێت، وەرشە دەیبینێت و قبوڵ یان ڕەتی دەکاتەوە (بە هۆ).
// هەموو هەنگاوێک لە مێژوودا دەمێنێتەوە، بۆ ئەوەی «وتوومە»/«نەتوتووە» نەمێنێت.
import 'package:flutter/material.dart';

import '../../services/repair_request_service.dart';
import '../../services/repair_stats.dart';
import '../../theme.dart';
import '../attendance_widgets.dart';
import 'repair_stats_screen.dart';
import '../../widgets/app_window.dart';

String _two(int v) => v.toString().padLeft(2, '0');
String _when(DateTime d) => '${d.year}/${_two(d.month)}/${_two(d.day)}  ${_two(d.hour)}:${_two(d.minute)}';

Color repairStageColor(String code) => switch (code) {
  'new' => const Color(0xFFB7791F),
  'seen' => attBlue,
  'accepted' => const Color(0xFF6A5ACD),
  'rejected' => attRed,
  _ => AppColors.present,
};

IconData _eventIcon(String kind) => switch (kind) {
  'created' => Icons.send_rounded,
  'seen' => Icons.visibility_rounded,
  'accepted' => Icons.thumb_up_alt_rounded,
  'rejected' => Icons.block_rounded,
  'done' => Icons.check_circle_rounded,
  _ => Icons.history_rounded,
};

String _eventText(RepairEvent e) => switch (e.kind) {
  'created' => 'داواکاری نێردرا',
  'seen' => 'وەرشە بینی',
  'accepted' => 'وەرشە قبوڵی کرد',
  'rejected' => 'وەرشە ڕەتی کردەوە',
  'done' => 'چاککرایەوە',
  _ => 'دووبارە کرایەوە',
};

Color _eventColor(String kind) => switch (kind) {
  'created' => const Color(0xFFB7791F),
  'seen' => attBlue,
  'accepted' => const Color(0xFF6A5ACD),
  'rejected' => attRed,
  'done' => AppColors.present,
  _ => AppColors.muted,
};

/// کارتی داواکاری (بۆ شۆفێر، وەرشە و سەرپەرشتیار)
class RepairRequestCard extends StatelessWidget {
  const RepairRequestCard({super.key, required this.r, this.onTap, this.showVehicle = false, this.actions});

  final RepairRequest r;
  final VoidCallback? onTap;
  final bool showVehicle;
  final Widget? actions;

  @override
  Widget build(BuildContext context) {
    final (label, code) = r.stage;
    final col = repairStageColor(code);
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(AppRadius.lg),
        border: Border.all(color: r.pending ? col.withValues(alpha: .5) : AppColors.line),
      ),
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(AppRadius.lg),
        child: InkWell(
          borderRadius: BorderRadius.circular(AppRadius.lg),
          onTap: onTap,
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
                    if (showVehicle)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 4),
                        child: Text(
                          '${r.vehicle}${r.plate.isEmpty ? '' : '  •  ${r.plate}'}${r.driver.isEmpty ? '' : '  •  ${r.driver}'}',
                          style: TextStyle(fontSize: AppText.sm, fontWeight: FontWeight.w800, color: AppColors.muted),
                        ),
                      ),
                    Row(children: [
                      if (r.urgent)
                        Padding(
                          padding: EdgeInsetsDirectional.only(end: 6),
                          child: Icon(Icons.priority_high_rounded, color: attRed, size: 20),
                        ),
                      Expanded(
                        child: Text(
                          r.description,
                          style: const TextStyle(fontWeight: FontWeight.w800, fontSize: AppText.md),
                        ),
                      ),
                    ]),
                    const SizedBox(height: 8),
                    Wrap(spacing: 8, runSpacing: 6, crossAxisAlignment: WrapCrossAlignment.center, children: [
                      _Chip(label, col),
                      if (r.urgent && r.pending) _Chip('بەپەلە', attRed),
                      Text(_when(r.createdAt), style: TextStyle(fontSize: AppText.sm, color: AppColors.muted)),
                      if (r.by.isNotEmpty)
                        Text('• ${r.by}', style: TextStyle(fontSize: AppText.sm, color: AppColors.muted)),
                    ]),
                    if (r.seenAt != null && !r.rejected && !r.done)
                      _Line(Icons.visibility_rounded, 'بینرا: ${r.seenBy} — ${_when(r.seenAt!)}', attBlue),
                    if (r.rejected) _Line(Icons.block_rounded, r.rejectText, attRed),
                    if (r.done && r.work.isNotEmpty) _Line(Icons.build_rounded, r.work, AppColors.present),
                    if (actions != null) ...[const SizedBox(height: 8), actions!],
                  ]),
                ),
              ),
            ]),
          ),
        ),
      ),
    );
  }
}

class _Chip extends StatelessWidget {
  const _Chip(this.text, this.color);

  final String text;
  final Color color;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
    decoration: BoxDecoration(color: color.withValues(alpha: .12), borderRadius: BorderRadius.circular(AppRadius.xl)),
    child: Text(text, style: TextStyle(fontSize: AppText.sm, fontWeight: FontWeight.w800, color: color)),
  );
}

class _Line extends StatelessWidget {
  const _Line(this.icon, this.text, this.color);

  final IconData icon;
  final String text;
  final Color color;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 6),
    child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Icon(icon, size: 15, color: color),
      const SizedBox(width: 5),
      Expanded(child: Text(text, style: TextStyle(fontSize: AppText.sm, color: color, fontWeight: FontWeight.w700))),
    ]),
  );
}

/// هێڵی کاتی هەنگاوەکان: کێ، کەی، چی کرد
class RepairTimeline extends StatelessWidget {
  const RepairTimeline(this.events, {super.key});

  final List<RepairEvent> events;

  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
    if (events.isEmpty) AttSheetFrame.info('هیچ هەنگاوێک تۆمار نەکراوە.'),
    for (final e in events)
      Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Container(
            width: 34,
            height: 34,
            decoration: BoxDecoration(color: _eventColor(e.kind).withValues(alpha: .12), shape: BoxShape.circle),
            child: Icon(_eventIcon(e.kind), size: 18, color: _eventColor(e.kind)),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(_eventText(e), style: const TextStyle(fontWeight: FontWeight.w800)),
              Text(
                '${e.by.isEmpty ? '' : '${e.by} • '}${_when(e.at)}',
                style: TextStyle(fontSize: AppText.sm, color: AppColors.muted),
              ),
              if (e.note.isNotEmpty && e.kind != 'created')
                Text(e.note, style: TextStyle(fontSize: AppText.sm, color: _eventColor(e.kind))),
            ]),
          ),
        ]),
      ),
  ]);
}

/// 🕘 مێژووی هەنگاوەکانی داواکارییەک: کێ، کەی، چی کرد
Future<void> showRepairTimeline(BuildContext context, RepairRequest r) => showAppPage<void>(
  context,
  (ctx) => AttSheetFrame(
    title: 'مێژووی داواکاری',
    subtitle: '${r.vehicle} • ${r.description}',
    accent: repairStageColor(r.stage.$2),
    icon: Icons.history_rounded,
    button: attSheetButton(
      key: const Key('rtl-close'),
      label: 'داخستن',
      icon: Icons.close_rounded,
      color: AppColors.muted,
      onPressed: () => Navigator.pop(ctx),
    ),
    children: [
      RepairTimeline(r.events),
    ],
  ),
);

/// 📷 وێنەی کێشە (لینکی واژۆکراو) — بە دانان گەورە دەبێتەوە
class _ProblemPhoto extends StatelessWidget {
  const _ProblemPhoto(this.path);

  final String path;

  @override
  Widget build(BuildContext context) => FutureBuilder<String?>(
    future: RepairRequestService.photoUrl(path),
    builder: (ctx, snap) {
      final url = snap.data;
      if (snap.connectionState != ConnectionState.done) {
        return const SizedBox(height: 180, child: Center(child: CircularProgressIndicator()));
      }
      if (url == null) return AttSheetFrame.info('وێنەکە نەکرایەوە.', color: attRed);
      return GestureDetector(
        key: const Key('rq-photo'),
        onTap: () => Navigator.of(ctx).push(
          MaterialPageRoute(
            builder: (_) => Scaffold(
              backgroundColor: Colors.black,
              appBar: AppBar(backgroundColor: Colors.black, foregroundColor: Colors.white, title: const Text('وێنەی کێشە')),
              body: InteractiveViewer(maxScale: 5, child: Center(child: Image.network(url))),
            ),
          ),
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(AppRadius.lg),
          child: Image.network(url, height: 220, fit: BoxFit.cover, errorBuilder: (_, _, _) => const SizedBox(height: 60)),
        ),
      );
    },
  );
}

/// 📄 پەڕەی تەواوی داواکارییەک: کێشە، وێنە، وردەکاری، مێژوو و (بۆ وەرشە) بڕیار
/// دەگەڕێتەوە: 'changed' (قبوڵ/ڕەت کرا) · 'fix' (چاکی بکە) · null
class RepairRequestPage extends StatefulWidget {
  const RepairRequestPage({super.key, required this.r, this.canDecide = false, this.canFix = false});

  final RepairRequest r;
  final bool canDecide, canFix;

  @override
  State<RepairRequestPage> createState() => _RepairRequestPageState();
}

class _RepairRequestPageState extends State<RepairRequestPage> {
  bool _busy = false;

  Future<void> _accept() async {
    setState(() => _busy = true);
    try {
      await RepairRequestService.accept(widget.r.id);
      if (!mounted) return;
      attSnack(context, 'قبوڵکرا و شۆفێر ئاگادار کرایەوە');
      Navigator.pop(context, 'changed');
    } catch (e) {
      if (mounted) {
        setState(() => _busy = false);
        attSnack(context, friendlyError(e, 'نەکرا'), ok: false);
      }
    }
  }

  Future<void> _reject() async {
    final res = await askRepairRejectReason(context, widget.r);
    if (res == null || !mounted) return;
    setState(() => _busy = true);
    try {
      await RepairRequestService.reject(widget.r.id, reason: res.$1, note: res.$2.isEmpty ? null : res.$2);
      if (!mounted) return;
      attSnack(context, 'ڕەتکرایەوە و شۆفێر ئاگادار کرایەوە');
      Navigator.pop(context, 'changed');
    } catch (e) {
      if (mounted) {
        setState(() => _busy = false);
        attSnack(context, friendlyError(e, 'نەکرا'), ok: false);
      }
    }
  }

  Widget _card(String title, IconData icon, List<Widget> children, {Color? color}) => Container(
    margin: const EdgeInsets.only(bottom: 12),
    padding: const EdgeInsets.all(14),
    decoration: BoxDecoration(
      color: AppColors.surface,
      borderRadius: BorderRadius.circular(AppRadius.xl),
      border: Border.all(color: AppColors.line),
    ),
    child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Row(children: [
        Icon(icon, size: 18, color: color ?? AppColors.brand),
        const SizedBox(width: 6),
        Text(title, style: TextStyle(fontWeight: FontWeight.w900, fontSize: AppText.lg, color: color ?? AppColors.brand)),
      ]),
      const SizedBox(height: 10),
      ...children,
    ]),
  );

  Widget _row(String k, String v) => Padding(
    padding: const EdgeInsets.only(bottom: 8),
    child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
      SizedBox(width: 110, child: Text(k, style: TextStyle(color: AppColors.muted, fontSize: AppText.sm))),
      Expanded(child: Text(v, style: const TextStyle(fontWeight: FontWeight.w700))),
    ]),
  );

  @override
  Widget build(BuildContext context) {
    final r = widget.r;
    final (label, code) = r.stage;
    final col = repairStageColor(code);
    final canDecide = widget.canDecide && r.pending;
    final canFix = widget.canFix && !r.done && !r.rejected;
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        appBar: AppBar(
          title: Column(children: [
            const Text('داواکاری چاککردنەوە', style: TextStyle(fontWeight: FontWeight.w900)),
            Text(r.vehicle, style: const TextStyle(fontSize: AppText.xs, fontWeight: FontWeight.w500)),
          ]),
        ),
        body: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 760),
            child: ListView(padding: const EdgeInsets.fromLTRB(14, 12, 14, 24), children: [
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: col.withValues(alpha: .1),
                  borderRadius: BorderRadius.circular(AppRadius.xl),
                  border: Border.all(color: col.withValues(alpha: .4)),
                ),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Row(children: [
                    Icon(Icons.flag_rounded, color: col),
                    const SizedBox(width: 6),
                    Expanded(child: Text(label, style: TextStyle(fontWeight: FontWeight.w900, fontSize: AppText.lg, color: col))),
                    if (r.urgent && r.pending) _Chip('بەپەلە', attRed),
                  ]),
                  if (r.rejected) _Line(Icons.block_rounded, r.rejectText, attRed),
                ]),
              ),
              const SizedBox(height: 12),
              _card('کێشەکە', Icons.report_problem_rounded, [
                SelectableText(r.description, style: TextStyle(fontSize: AppText.lg, fontWeight: FontWeight.w700)),
                if (r.photo != null) ...[const SizedBox(height: 12), _ProblemPhoto(r.photo!)],
              ], color: const Color(0xFFB7791F)),
              _card('وردەکاری', Icons.info_outline_rounded, [
                _row('ئۆتۆمبێل', '${r.vehicle}${r.plate.isEmpty ? '' : ' • ${r.plate}'}'),
                if (r.driver.isNotEmpty) _row('شۆفێر', r.driver),
                _row('نێردراوە لەلایەن', r.by.isEmpty ? '—' : r.by),
                _row('کاتی ناردن', _when(r.createdAt)),
                if (r.seenAt != null) _row('بینرا', '${r.seenBy} — ${_when(r.seenAt!)}'),
                if (r.decidedAt != null)
                  _row(r.rejected ? 'ڕەتکرایەوە' : 'قبوڵکرا', '${r.decidedBy} — ${_when(r.decidedAt!)}'),
                if (r.done) ...[
                  if (r.work.isNotEmpty) _row('چی کرا', r.work),
                  if (r.doneAt != null) _row('چاککرایەوە', '${r.doneBy.isEmpty ? '' : '${r.doneBy} — '}${_when(r.doneAt!)}'),
                  if (r.cost != null) _row('تێچوو', '${r.cost!.toInt()} دینار'),
                ],
              ]),
              _card('مێژوو', Icons.history_rounded, [RepairTimeline(r.events)]),
            ]),
          ),
        ),
        bottomNavigationBar: canDecide || canFix
            ? SafeArea(
                child: Container(
                  padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
                  decoration: BoxDecoration(color: AppColors.surface, border: Border(top: BorderSide(color: AppColors.line))),
                  child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                    if (canDecide)
                      Padding(
                        padding: EdgeInsets.only(bottom: canFix ? 8 : 0),
                        child: Row(children: [
                          Expanded(
                            child: FilledButton.icon(
                              key: const Key('rqp-accept'),
                              style: FilledButton.styleFrom(backgroundColor: AppColors.present, minimumSize: const Size.fromHeight(46)),
                              onPressed: _busy ? null : _accept,
                              icon: const Icon(Icons.thumb_up_alt_rounded, size: 18),
                              label: const _OneLine('قبوڵ', weight: FontWeight.w900),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: OutlinedButton.icon(
                              key: const Key('rqp-reject'),
                              style: OutlinedButton.styleFrom(
                                foregroundColor: attRed,
                                side: BorderSide(color: attRed),
                                minimumSize: const Size.fromHeight(46),
                              ),
                              onPressed: _busy ? null : _reject,
                              icon: const Icon(Icons.block_rounded, size: 18),
                              label: const _OneLine('ڕەتکردنەوە', weight: FontWeight.w900),
                            ),
                          ),
                        ]),
                      ),
                    if (canFix)
                      FilledButton.icon(
                        key: const Key('rqp-fix'),
                        style: FilledButton.styleFrom(backgroundColor: const Color(0xFFB7791F), minimumSize: const Size.fromHeight(46)),
                        onPressed: _busy ? null : () => Navigator.pop(context, 'fix'),
                        icon: const Icon(Icons.build_rounded, size: 18),
                        label: const Text('چاکی بکە', style: TextStyle(fontWeight: FontWeight.w900)),
                      ),
                  ]),
                ),
              )
            : null,
      ),
    );
  }
}

/// کردنەوەی داواکاری وەک پەڕەی تەواو
Future<String?> openRepairRequest(BuildContext context, RepairRequest r, {bool canDecide = false, bool canFix = false}) =>
    Navigator.of(context).push<String>(
      MaterialPageRoute(builder: (_) => RepairRequestPage(r: r, canDecide: canDecide, canFix: canFix)),
    );

/// ⛔ هۆی ڕەتکردنەوە → (کۆد، تێبینی)
class _RejectSheet extends StatefulWidget {
  const _RejectSheet({required this.r});

  final RepairRequest r;

  @override
  State<_RejectSheet> createState() => _RejectSheetState();
}

class _RejectSheetState extends State<_RejectSheet> {
  String? _reason;
  final _note = TextEditingController();

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  bool get _ok => _reason != null && (_reason != 'other' || _note.text.trim().length >= 2);

  @override
  Widget build(BuildContext context) => AttSheetFrame(
    title: 'ڕەتکردنەوەی داواکاری',
    subtitle: '${widget.r.vehicle} • ${widget.r.description}',
    accent: attRed,
    icon: Icons.block_rounded,
    button: attSheetButton(
      key: const Key('rq-reject-go'),
      label: _ok ? 'ڕەتبکەوە و بنێرە بۆ شۆفێر' : 'هۆکە هەڵبژێرە',
      icon: Icons.send_rounded,
      color: attRed,
      onPressed: _ok ? () => Navigator.pop(context, (_reason!, _note.text.trim())) : null,
    ),
    children: [
      AttSheetFrame.label('بۆچی ناکرێت؟'),
      Wrap(spacing: 8, runSpacing: 8, children: [
        for (final e in repairRejectReasons.entries)
          ChoiceChip(
            key: Key('rq-reason-${e.key}'),
            label: Text(e.value, style: const TextStyle(fontWeight: FontWeight.w800)),
            selected: _reason == e.key,
            onSelected: (_) => setState(() => _reason = e.key),
          ),
      ]),
      AttSheetFrame.label(_reason == 'other' ? 'هۆکە بنووسە' : 'تێبینی (ئارەزوومەندانە)'),
      TextField(
        key: const Key('rq-reject-note'),
        controller: _note,
        maxLength: 300,
        minLines: 2,
        maxLines: 4,
        onChanged: (_) => setState(() {}),
        decoration: InputDecoration(
          hintText: 'بۆ نموونە: پێویستە بچێتە وەرشەی دەرەوە',
          filled: true,
          fillColor: AttSheetFrame.soft,
          border: OutlineInputBorder(borderRadius: BorderRadius.circular(AppRadius.lg), borderSide: BorderSide.none),
        ),
      ),
      AttSheetFrame.info('شۆفێر و سەرپەرشتیار ئاگادار دەکرێنەوە و هۆکە لە مێژوودا دەمێنێتەوە.', color: attRed),
    ],
  );
}

/// ⛔ هۆی ڕەتکردنەوە بپرسە → (کۆد، تێبینی)
Future<(String, String)?> askRepairRejectReason(BuildContext context, RepairRequest r) =>
    showAttSheet<(String, String)>(context, (_) => _RejectSheet(r: r));

/// 📥 سندوقی داواکاری — وەرشە و سەرپەرشتیار
class RepairRequestsScreen extends StatefulWidget {
  const RepairRequestsScreen({super.key, this.vehicle});

  /// تەنها ئەم ئۆتۆمبێلە (ئارەزوومەندانە)
  final int? vehicle;

  @override
  State<RepairRequestsScreen> createState() => _RepairRequestsScreenState();
}

enum _Rq { pending, accepted, rejected, done, all }

class _RepairRequestsScreenState extends State<RepairRequestsScreen> {
  List<RepairRequest>? _all;
  bool _error = false;
  _Rq _f = _Rq.pending;

  /// فلتەری جۆری کێشە (null = هەموو)
  String? _tag;
  final _search = TextEditingController();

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

  Future<void> _load() async {
    setState(() => _error = false);
    try {
      final r = await RepairRequestService.list(vehicle: widget.vehicle);
      if (mounted) setState(() => _all = r);
    } catch (e) {
      debugPrint('⚠️ repair requests: $e');
      if (mounted) setState(() => _error = true);
    }
  }

  bool _match(RepairRequest r, _Rq f) => switch (f) {
    _Rq.pending => r.pending,
    _Rq.accepted => !r.done && !r.rejected && r.reqState == 'accepted',
    _Rq.rejected => r.rejected,
    _Rq.done => r.done,
    _Rq.all => true,
  };

  Future<void> _run(Future<void> Function() f, String ok) async {
    try {
      await f();
      if (mounted) attSnack(context, ok);
      await _load();
    } catch (e) {
      debugPrint('⚠️ repair decide: $e');
      if (mounted) attSnack(context, friendlyError(e, 'نەکرا'), ok: false);
    }
  }

  /// کردنەوەی داواکاری = «بینرا» تۆمار دەکرێت، پاشان پەڕەی تەواو دەکرێتەوە
  Future<void> _open(RepairRequest r) async {
    if (r.isNew) {
      try {
        await RepairRequestService.markSeen(r.id);
        await _load();
      } catch (e) {
        debugPrint('⚠️ mark seen: $e');
      }
    }
    if (!mounted) return;
    final fresh = _all?.where((x) => x.id == r.id).firstOrNull ?? r;
    final res = await openRepairRequest(context, fresh, canDecide: true);
    if (res == 'changed') await _load();
  }

  Future<void> _reject(RepairRequest r) async {
    final res = await showAttSheet<(String, String)>(context, (_) => _RejectSheet(r: r));
    if (res == null) return;
    await _run(() => RepairRequestService.reject(r.id, reason: res.$1, note: res.$2.isEmpty ? null : res.$2), 'ڕەتکرایەوە و شۆفێر ئاگادار کرایەوە');
  }

  Widget _tab(_Rq f, String label, int n, Color c) {
    final on = _f == f;
    // لەسەر پاشبنەمای کاڵ: تۆخ لە ڕووناکدا، کاڵ لە تاریکدا
    final fg = AppColors.dark ? AppColors.fg(c) : AppColors.fill(c);
    return Padding(
      padding: const EdgeInsetsDirectional.only(end: 8),
      child: ChoiceChip(
        key: Key('rq-f-${f.name}'),
        selected: on,
        selectedColor: c.withValues(alpha: .18),
        checkmarkColor: fg,
        label: Text('$label  $n', style: TextStyle(fontWeight: FontWeight.w800, color: on ? fg : AppColors.ink)),
        onSelected: (_) => setState(() => _f = f),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final all = _all;
    final q = _search.text.trim().toLowerCase();
    final list = all == null
        ? const <RepairRequest>[]
        : [
            for (final r in all)
              if (_match(r, _f) &&
                  (_tag == null || repairIssueOf(r.description).contains(_tag)) &&
                  (q.isEmpty || '${r.vehicle} ${r.plate} ${r.driver} ${r.description}'.toLowerCase().contains(q)))
                r,
          ];
    int n(_Rq f) => all?.where((r) => _match(r, f)).length ?? 0;
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('داواکاری چاککردنەوە', style: TextStyle(fontWeight: FontWeight.w900)),
          actions: [
            IconButton(
              key: const Key('rq-stats'),
              tooltip: 'ئامار و چارت',
              onPressed: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const RepairStatsScreen())),
              icon: const Icon(Icons.insights_rounded),
            ),
            IconButton(onPressed: _load, icon: const Icon(Icons.refresh_rounded)),
          ],
        ),
        body: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 900),
            child: Column(children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(14, 12, 14, 6),
                child: TextField(
                  key: const Key('rq-search'),
                  controller: _search,
                  onChanged: (_) => setState(() {}),
                  decoration: InputDecoration(
                    hintText: 'گەڕان: ئۆتۆمبێل، شۆفێر، کێشە…',
                    prefixIcon: const Icon(Icons.search_rounded),
                    filled: true,
                    fillColor: AppColors.surface,
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(AppRadius.lg), borderSide: BorderSide.none),
                  ),
                ),
              ),
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 14),
                child: Row(children: [
                  _tab(_Rq.pending, 'چاوەڕێ', n(_Rq.pending), const Color(0xFFB7791F)),
                  _tab(_Rq.accepted, 'قبوڵکراو', n(_Rq.accepted), const Color(0xFF6A5ACD)),
                  _tab(_Rq.done, 'چاککراو', n(_Rq.done), AppColors.present),
                  _tab(_Rq.rejected, 'ڕەتکراو', n(_Rq.rejected), attRed),
                  _tab(_Rq.all, 'هەموو', n(_Rq.all), AppColors.brand),
                ]),
              ),
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.fromLTRB(14, 6, 14, 0),
                child: Row(children: [
                  for (final t in [null, ...repairIssueTags, repairIssueOther])
                    Padding(
                      padding: const EdgeInsetsDirectional.only(end: 6),
                      child: FilterChip(
                        key: Key('rq-t-${t ?? 'all'}'),
                        visualDensity: VisualDensity.compact,
                        selected: _tag == t,
                        label: Text(t ?? 'هەموو جۆر', style: const TextStyle(fontWeight: FontWeight.w700)),
                        onSelected: (_) => setState(() => _tag = t),
                      ),
                    ),
                ]),
              ),
              Expanded(
                child: all == null && !_error
                    ? const Center(child: CircularProgressIndicator())
                    : _error
                        ? attErrorView('داواکارییەکان نەهێنران', _load)
                        : RefreshIndicator(
                            onRefresh: _load,
                            child: list.isEmpty
                                ? ListView(children: [attEmptyView(Icons.inbox_rounded, 'هیچ داواکارییەک نییە')])
                                : ListView.builder(
                                    padding: const EdgeInsets.fromLTRB(14, 10, 14, 24),
                                    itemCount: list.length,
                                    itemBuilder: (_, i) {
                                      final r = list[i];
                                      return RepairRequestCard(
                                        key: Key('rq-card-${r.id}'),
                                        r: r,
                                        showVehicle: true,
                                        onTap: () => _open(r),
                                        actions: r.pending
                                            ? Row(children: [
                                                Expanded(
                                                  child: FilledButton.icon(
                                                    key: Key('rq-accept-${r.id}'),
                                                    style: FilledButton.styleFrom(backgroundColor: AppColors.present),
                                                    onPressed: () => _run(() => RepairRequestService.accept(r.id), 'قبوڵکرا و شۆفێر ئاگادار کرایەوە'),
                                                    icon: const Icon(Icons.check_rounded, size: 18),
                                                    label: const _OneLine('قبوڵ'),
                                                  ),
                                                ),
                                                const SizedBox(width: 8),
                                                Expanded(
                                                  child: OutlinedButton.icon(
                                                    key: Key('rq-reject-${r.id}'),
                                                    style: OutlinedButton.styleFrom(foregroundColor: attRed, side: BorderSide(color: attRed)),
                                                    onPressed: () => _reject(r),
                                                    icon: const Icon(Icons.block_rounded, size: 18),
                                                    label: const _OneLine('ڕەتکردنەوە'),
                                                  ),
                                                ),
                                              ])
                                            : null,
                                      );
                                    },
                                  ),
                          ),
              ),
            ]),
          ),
        ),
      ),
    );
  }
}

/// نووسینی دوگمە لە یەک دێڕ: لە دەقی گەورەدا بچووک دەبێتەوە، ناشکێت
class _OneLine extends StatelessWidget {
  const _OneLine(this.text, {this.weight = FontWeight.w800});
  final String text;
  final FontWeight weight;

  @override
  Widget build(BuildContext context) => FittedBox(
        fit: BoxFit.scaleDown,
        child: Text(text, maxLines: 1, softWrap: false, style: TextStyle(fontWeight: weight)),
      );
}
