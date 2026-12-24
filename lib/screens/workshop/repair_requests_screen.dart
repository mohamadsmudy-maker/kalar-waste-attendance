// lib/screens/workshop/repair_requests_screen.dart
//
// 🔧 داواکاری چاککردنەوەکان — شۆفێر دەینێرێت، وەرشە دەیبینێت و قبوڵ یان ڕەتی دەکاتەوە (بە هۆ).
// هەموو هەنگاوێک لە مێژوودا دەمێنێتەوە، بۆ ئەوەی «وتوومە»/«نەتوتووە» نەمێنێت.
import 'package:flutter/material.dart';

import '../../services/attendance_service.dart';
import '../../services/repair_request_service.dart';
import '../../services/repair_stats.dart';
import '../../theme.dart';
import '../attendance_widgets.dart';
import 'repair_stats_screen.dart';
import '../../widgets/app_window.dart';
import '../../widgets/pro_ui.dart';

String _when(DateTime d) => '${d.day}/${d.month}/${d.year} • ${attTime(d)}';
String _short(DateTime d) => '${d.day}/${d.month} • ${attTime(d)}';

/// ئایکۆنی جۆری کێشە (بەپێی یەکەم جۆری ناو دەقەکە)
IconData repairIssueIcon(String description) => switch (repairIssueOf(description).firstOrNull) {
  'تایە' => Icons.tire_repair_rounded,
  'بریک' => Icons.do_not_disturb_on_rounded,
  'ماتۆڕ' => Icons.settings_rounded,
  'کارەبا' => Icons.electrical_services_rounded,
  'پاتری' => Icons.battery_charging_full_rounded,
  'هایدرۆلیک' => Icons.water_rounded,
  'زەیت' => Icons.oil_barrel_rounded,
  _ => Icons.build_rounded,
};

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
  const RepairRequestCard({super.key, required this.r, this.onTap, this.showVehicle = false, this.actions, this.gap = 10});

  final RepairRequest r;
  final VoidCallback? onTap;
  final bool showVehicle;
  final Widget? actions;

  /// بۆشایی خوارەوە (لە تۆڕدا سفر)
  final double gap;

  @override
  Widget build(BuildContext context) {
    final (label, code) = r.stage;
    final col = repairStageColor(code);
    // شاشەی پان: دۆخەکە لە بەرامبەر ناونیشانەکەدایە، مۆبایل: لە ژێرییەوە
    final wide = MediaQuery.sizeOf(context).width >= 900;
    final tags = Wrap(spacing: 6, runSpacing: 6, children: [
      if (r.urgent && r.pending) ProTag('بەپەلە', color: attRed, icon: Icons.priority_high_rounded, solid: true),
      ProTag(label, color: col),
    ]);
    final number = ProVehicleBadge.isNumber(r.vehicle);
    final who = {if (showVehicle && r.driver.isNotEmpty) r.driver, if (r.by.isNotEmpty) r.by}.join('، ');
    final sub = [
      if (showVehicle && !number) r.vehicle,
      if (showVehicle && r.plate.isNotEmpty) r.plate,
      if (who.isNotEmpty) who,
    ].join('  •  ');
    return Padding(
      padding: EdgeInsets.only(bottom: gap),
      child: ProCard(
        onTap: onTap,
        padding: const EdgeInsets.all(14),
        border: r.urgent && r.pending ? attRed.withValues(alpha: .45) : null,
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            if (showVehicle) ProVehicleBadge(r.vehicle) else ProIcon(repairIssueIcon(r.description), color: col, size: 44),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(r.description,
                    maxLines: 4,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontWeight: FontWeight.w900, height: 1.45)),
                if (sub.isNotEmpty) Text(sub, style: TextStyle(fontSize: AppText.sm, height: 1.5, color: AppColors.muted)),
              ]),
            ),
            if (r.photo != null) ...[
              const SizedBox(width: 8),
              Icon(Icons.photo_camera_rounded, size: 18, color: AppColors.muted, semanticLabel: 'وێنەی هەیە'),
            ],
            if (wide) ...[const SizedBox(width: 10), tags],
          ]),
          if (!wide) ...[const SizedBox(height: 10), tags],
          const SizedBox(height: 14),
          RepairSteps(r),
          if (r.rejected) _Line(Icons.block_rounded, r.rejectText, attRed),
          if (r.done && r.work.isNotEmpty) _Line(Icons.build_rounded, r.work, AppColors.present),
          if (actions != null) ...[const SizedBox(height: 12), actions!],
        ]),
      ),
    );
  }
}

/// هەنگاوەکانی داواکاری: نێردرا ← بینرا ← قبوڵکرا یان ڕەتکرایەوە ← چاککرایەوە، لەگەڵ کاتی هەریەکە
class RepairSteps extends StatelessWidget {
  const RepairSteps(this.r, {super.key});

  final RepairRequest r;

  @override
  Widget build(BuildContext context) {
    final steps = <(IconData, String, DateTime?)>[
      (Icons.send_rounded, 'نێردرا', r.createdAt),
      (Icons.visibility_rounded, 'بینرا', r.seenAt),
      if (r.rejected)
        (Icons.block_rounded, 'ڕەتکرایەوە', r.decidedAt)
      else ...[
        (Icons.thumb_up_alt_rounded, 'قبوڵکرا', r.decidedAt),
        (Icons.check_rounded, 'چاککرایەوە', r.doneAt),
      ],
    ];
    final at = switch (r.stage.$2) { 'new' => 0, 'seen' => 1, 'done' => 3, _ => 2 };
    final c = r.rejected ? AppColors.fill(attRed) : AppColors.brand;
    Widget line(bool on, bool hide) =>
        Expanded(child: Container(height: 2, color: hide ? Colors.transparent : (on ? c : AppColors.line)));
    return Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
      for (final (i, (icon, label, time)) in steps.indexed)
        Expanded(
          child: Column(children: [
            Row(children: [
              line(i <= at, i == 0),
              Container(
                width: 28,
                height: 28,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: i <= at ? c : AppColors.surface,
                  border: i <= at ? null : Border.all(color: AppColors.line, width: 1.5),
                ),
                child: Icon(icon, size: 15, color: i <= at ? Colors.white : AppColors.muted),
              ),
              line(i < at, i == steps.length - 1),
            ]),
            const SizedBox(height: 4),
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(label,
                  maxLines: 1,
                  style: TextStyle(
                      fontSize: AppText.sm,
                      height: 1.4,
                      fontWeight: i == at ? FontWeight.w900 : FontWeight.w600,
                      color: i <= at ? AppColors.ink : AppColors.muted)),
            ),
            if (time != null)
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(_short(time), maxLines: 1, style: TextStyle(fontSize: AppText.xs, height: 1.4, color: AppColors.muted)),
              ),
          ]),
        ),
    ]);
  }
}

class _Line extends StatelessWidget {
  const _Line(this.icon, this.text, this.color);

  final IconData icon;
  final String text;
  final Color color;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 12),
    child: Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(color: color.withValues(alpha: .08), borderRadius: BorderRadius.circular(AppRadius.md)),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Padding(padding: const EdgeInsets.only(top: 3), child: Icon(icon, size: 16, color: AppColors.onTint(color))),
        const SizedBox(width: 8),
        Expanded(
            child: Text(text, style: TextStyle(fontSize: AppText.sm, height: 1.5, color: AppColors.onTint(color), fontWeight: FontWeight.w700))),
      ]),
    ),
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
          ProIcon(_eventIcon(e.kind), color: _eventColor(e.kind), size: 36),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(_eventText(e), style: const TextStyle(fontWeight: FontWeight.w800)),
              Text(
                '${e.by.isEmpty ? '' : '${e.by} • '}${_when(e.at)}',
                style: TextStyle(fontSize: AppText.sm, color: AppColors.muted),
              ),
              if (e.note.isNotEmpty && e.kind != 'created')
                Text(e.note, style: TextStyle(fontSize: AppText.sm, color: AppColors.fg(_eventColor(e.kind)))),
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

  Widget _card(String title, IconData icon, List<Widget> children, {Color? color}) => Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: ProCard(
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            ProHeading(title, icon: icon, color: color, boxed: false),
            const SizedBox(height: 10),
            ...children,
          ]),
        ),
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
        body: LayoutBuilder(builder: (context, box) {
          final wide = box.maxWidth >= 1000;
          final status = Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: ProCard(
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Row(children: [
                  ProVehicleBadge(r.vehicle),
                  const SizedBox(width: 12),
                  Expanded(child: Text(label, style: TextStyle(fontWeight: FontWeight.w900, fontSize: AppText.lg, color: AppColors.fg(col)))),
                  if (r.urgent && r.pending) ProTag('بەپەلە', color: attRed, icon: Icons.priority_high_rounded, solid: true),
                ]),
                const SizedBox(height: 16),
                RepairSteps(r),
                if (r.rejected) _Line(Icons.block_rounded, r.rejectText, attRed),
              ]),
            ),
          );
          final problem = _card('کێشەکە', Icons.report_problem_rounded, [
            SelectableText(r.description, style: TextStyle(fontSize: AppText.lg, fontWeight: FontWeight.w700)),
            if (r.photo != null) ...[const SizedBox(height: 12), _ProblemPhoto(r.photo!)],
          ], color: AppColors.warn);
          final details = _card('وردەکاری', Icons.info_outline_rounded, [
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
              if (r.cost != null) _row('تێچوو', '${AttendanceService.money(r.cost!)} دینار'),
            ],
          ]);
          final history = _card('مێژوو', Icons.history_rounded, [RepairTimeline(r.events)]);
          return ProPage(maxWidth: wide ? 1100 : 760, children: [
            if (wide)
              Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Expanded(flex: 3, child: Column(children: [status, problem, details])),
                const SizedBox(width: 16),
                Expanded(flex: 2, child: history),
              ])
            else ...[status, problem, details, history],
          ]);
        }),
        bottomNavigationBar: canDecide || canFix
            ? SafeArea(
                child: Container(
                  padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
                  decoration: BoxDecoration(color: AppColors.surface, border: Border(top: BorderSide(color: AppColors.line))),
                  child: Align(
                    heightFactor: 1,
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 620),
                      child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                    if (canDecide)
                      Padding(
                        padding: EdgeInsets.only(bottom: canFix ? 8 : 0),
                        child: Row(children: [
                          Expanded(
                            child: FilledButton.icon(
                              key: const Key('rqp-accept'),
                              style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(46)),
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
                                foregroundColor: AppColors.onTint(attRed),
                                side: BorderSide(color: attRed.withValues(alpha: .45)),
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
                        style: FilledButton.styleFrom(backgroundColor: AppColors.fill(AppColors.brand), minimumSize: const Size.fromHeight(46)),
                        onPressed: _busy ? null : () => Navigator.pop(context, 'fix'),
                        icon: const Icon(Icons.build_rounded, size: 18),
                        label: const Text('چاکی بکە', style: TextStyle(fontWeight: FontWeight.w900)),
                      ),
                      ]),
                    ),
                  ),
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
        body: all == null && !_error
            ? const Center(child: CircularProgressIndicator())
            : _error
                ? attErrorView('داواکارییەکان نەهێنران', _load)
                : RefreshIndicator(
                    onRefresh: _load,
                    child: LayoutBuilder(builder: (context, box) => ProPage(children: [..._filters(n, box.maxWidth >= 900), _grid(list)])),
                  ),
      ),
    );
  }

  /// دۆخ، جۆری کێشە و گەڕان. لە شاشەی پاندا دۆخەکان کارتن و جۆر و گەڕان لە یەک ڕیزدان
  List<Widget> _filters(int Function(_Rq) n, bool wide) {
    final states = [
      (_Rq.pending, 'چاوەڕێ', Icons.hourglass_top_rounded, const Color(0xFFB7791F)),
      (_Rq.accepted, 'قبوڵکراو', Icons.thumb_up_alt_rounded, const Color(0xFF6A5ACD)),
      (_Rq.done, 'چاککراو', Icons.check_circle_rounded, AppColors.present),
      (_Rq.rejected, 'ڕەتکراو', Icons.block_rounded, attRed),
      (_Rq.all, 'هەموو', Icons.inbox_rounded, AppColors.brand),
    ];
    final search = TextField(
      key: const Key('rq-search'),
      controller: _search,
      onChanged: (_) => setState(() {}),
      decoration: InputDecoration(
        isDense: true,
        hintText: 'گەڕان: ئۆتۆمبێل، شۆفێر، کێشە…',
        prefixIcon: const Icon(Icons.search_rounded),
        filled: true,
        fillColor: AppColors.surface,
        enabledBorder:
            OutlineInputBorder(borderRadius: BorderRadius.circular(AppRadius.lg), borderSide: BorderSide(color: AppColors.line)),
      ),
    );
    final tags = SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(children: [
        for (final t in [null, ...repairIssueTags, repairIssueOther])
          Padding(
            padding: const EdgeInsetsDirectional.only(end: 6),
            child: ChoiceChip(
              key: Key('rq-t-${t ?? 'all'}'),
              visualDensity: VisualDensity.compact,
              selected: _tag == t,
              label: Text(t ?? 'هەموو جۆرەکان', style: const TextStyle(fontWeight: FontWeight.w700)),
              onSelected: (_) => setState(() => _tag = t),
            ),
          ),
      ]),
    );
    if (wide) {
      return [
        ProGrid(minWidth: 170, maxCols: 5, children: [
          for (final (f, label, icon, c) in states)
            ProStat(
              inkKey: Key('rq-f-${f.name}'),
              icon: icon,
              label: label,
              value: '${n(f)}',
              color: c,
              quiet: n(f) == 0,
              selected: _f == f,
              onTap: () => setState(() => _f = f),
            ),
        ]),
        const SizedBox(height: 14),
        Row(children: [Expanded(child: tags), const SizedBox(width: 16), SizedBox(width: 360, child: search)]),
        const SizedBox(height: 14),
      ];
    }
    return [
      search,
      const SizedBox(height: 10),
      SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(children: [for (final (f, label, _, c) in states) _tab(f, label, n(f), c)]),
      ),
      const SizedBox(height: 6),
      tags,
      const SizedBox(height: 12),
    ];
  }

  Widget _grid(List<RepairRequest> list) {
    if (list.isEmpty) {
      return attEmptyView(Icons.inbox_rounded, _f == _Rq.pending ? 'هیچ داواکارییەک چاوەڕێی بڕیار نییە' : 'هیچ داواکارییەک نییە');
    }
    return ProGrid(minWidth: 460, maxCols: 2, gap: 12, children: [for (final r in list) _item(r)]);
  }

  Widget _item(RepairRequest r) => RepairRequestCard(
        key: Key('rq-card-${r.id}'),
        r: r,
        showVehicle: true,
        gap: 0,
        onTap: () => _open(r),
        actions: r.pending ? _decision(r) : null,
      );

  Widget _decision(RepairRequest r) {
    final wide = MediaQuery.sizeOf(context).width >= 900;
    const size = Size(0, 44), pad = EdgeInsets.symmetric(horizontal: 20);
    final accept = FilledButton.icon(
      key: Key('rq-accept-${r.id}'),
      style: FilledButton.styleFrom(minimumSize: size, padding: pad),
      onPressed: () => _run(() => RepairRequestService.accept(r.id), 'قبوڵکرا و شۆفێر ئاگادار کرایەوە'),
      icon: const Icon(Icons.check_rounded, size: 18),
      label: const _OneLine('قبوڵ'),
    );
    final reject = OutlinedButton.icon(
      key: Key('rq-reject-${r.id}'),
      style: OutlinedButton.styleFrom(
          minimumSize: size, padding: pad, foregroundColor: AppColors.onTint(attRed), side: BorderSide(color: attRed.withValues(alpha: .45))),
      onPressed: () => _reject(r),
      icon: const Icon(Icons.block_rounded, size: 18),
      label: const _OneLine('ڕەتکردنەوە'),
    );
    return Row(children: [
      if (wide) accept else Expanded(child: accept),
      const SizedBox(width: 8),
      if (wide) reject else Expanded(child: reject),
    ]);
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
