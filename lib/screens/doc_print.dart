// lib/screens/doc_print.dart
//
// 🖨 PDF ـی بەڵگەنامەکان بە هەڵبژاردن:
//  • بۆ یەک کەس: کام جۆر (کارتی نیشتمانی، دەنگدان…) و هی کێ (خۆی، هاوسەر، منداڵەکان…)
//  • بە کۆمەڵ: کام جۆر، بۆ کێ (هەموو کارمەندان، تەنها کرێکاران، شۆفێران، چاودێران، ستاف یان تیمێک)
//    هەر کەسێک لە پەڕەیەکی نوێوە.
import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../theme.dart';
import '../services/attendance_service.dart';
import '../services/documents_pdf.dart';
import '../services/file_export.dart';
import 'attendance_widgets.dart';
import '../widgets/att_alert.dart';

const _front = ' - پێشەوە', _back = ' - پشتەوە';

/// «کارتی نیشتمانی - پێشەوە» ← «کارتی نیشتمانی»
String docBaseTitle(String title) {
  if (title.endsWith(_front)) return title.substring(0, title.length - _front.length);
  if (title.endsWith(_back)) return title.substring(0, title.length - _back.length);
  return title;
}

const docKindIcons = <String, IconData>{
  'کارتی نیشتمانی': Icons.badge_rounded,
  'کارتی زانیاری': Icons.contact_page_rounded,
  'کارتی دەنگدان': Icons.how_to_vote_rounded,
  'مۆڵەتی شۆفێری': Icons.directions_car_filled_rounded,
  'فۆرمی خۆراک': Icons.rice_bowl_rounded,
  'گرێبەستی کار': Icons.handshake_rounded,
  'بڕوانامە': Icons.school_rounded,
  'ساڵانەی ئۆتۆمبێل': Icons.local_shipping_rounded,
};

/// جۆرەکان بە ژمارەی کەس (یان بەڵگەنامە)، باوەکان لە پێشەوە
List<(String, int)> docKinds(Iterable<WorkerDocument> docs, {int Function(String kind)? count}) {
  final m = <String, Set<String>>{};
  for (final d in docs) {
    m.putIfAbsent(docBaseTitle(d.title), () => {}).add(d.ownerKey);
  }
  final order = docKindIcons.keys.toList();
  final keys = m.keys.toList()
    ..sort((a, b) {
      final ia = order.indexOf(a), ib = order.indexOf(b);
      if (ia >= 0 || ib >= 0) return (ia < 0 ? 99 : ia).compareTo(ib < 0 ? 99 : ib);
      return a.compareTo(b);
    });
  return [for (final k in keys) (k, count?.call(k) ?? m[k]!.length)];
}

/// ئەنجامی هەڵبژاردن
class DocPrintChoice {
  const DocPrintChoice({required this.kinds, this.owners = const {}, this.scope = 'all', this.team, this.family = false});

  final Set<String> kinds;

  /// بۆ یەک کەس: ownerKey ـەکان ('' = خۆی)
  final Set<String> owners;

  /// بە کۆمەڵ: all | worker | driver | supervisor | staff | team
  final String scope;
  final String? team;

  /// بە کۆمەڵ: بەڵگەنامەی خێزانیش
  final bool family;
}

/// پەنجەرەی هەڵبژاردن. [owners] بۆ یەک کەس؛ [teams] بۆ کۆمەڵ
Future<DocPrintChoice?> showDocPrintPicker(
  BuildContext context, {
  required List<(String, int)> kinds,
  List<(String, String)> owners = const [],
  List<AttTeam>? teams,
}) =>
    showDialog<DocPrintChoice>(
      context: context,
      builder: (_) => _DocPrintDialog(kinds: kinds, owners: owners, teams: teams),
    );

class _DocPrintDialog extends StatefulWidget {
  const _DocPrintDialog({required this.kinds, required this.owners, this.teams});

  final List<(String, int)> kinds;
  final List<(String, String)> owners;
  final List<AttTeam>? teams;

  @override
  State<_DocPrintDialog> createState() => _DocPrintDialogState();
}

class _DocPrintDialogState extends State<_DocPrintDialog> {
  late final Set<String> _kinds = {for (final k in widget.kinds) k.$1};
  late final Set<String> _owners = {for (final o in widget.owners) o.$1};
  String _scope = 'all';
  String? _team;
  bool _family = false;

  bool get _bulk => widget.teams != null;

  bool get _ready =>
      _kinds.isNotEmpty && (_bulk || _owners.isNotEmpty);

  Widget _step(String n, String t, {Widget? trailing}) => Padding(
        padding: const EdgeInsets.only(bottom: 10, top: 4),
        child: Row(children: [
          Container(
            width: 24,
            height: 24,
            alignment: Alignment.center,
            decoration: BoxDecoration(color: AppColors.fill(attGreen), shape: BoxShape.circle),
            child: Text(n, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: AppText.sm)),
          ),
          const SizedBox(width: 8),
          Expanded(child: Text(t, style: const TextStyle(fontWeight: FontWeight.w900, fontSize: AppText.md))),
          ?trailing,
        ]),
      );

  Widget _pill(String label, bool sel, VoidCallback onTap, {IconData? icon, String? count, Key? key}) => Material(
        key: key,
        color: sel ? AppColors.fill(attGreen) : AppColors.wash,
        borderRadius: BorderRadius.circular(AppRadius.lg),
        child: InkWell(
          borderRadius: BorderRadius.circular(AppRadius.lg),
          onTap: onTap,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 9),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(AppRadius.lg),
              border: Border.all(color: sel ? attGreen : AppColors.line),
            ),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              Icon(sel ? Icons.check_circle_rounded : (icon ?? Icons.circle_outlined),
                  size: 18, color: sel ? Colors.white : attGreen),
              const SizedBox(width: 6),
              Flexible(
                child: Text(label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                        fontWeight: FontWeight.w800, fontSize: AppText.sm, color: sel ? Colors.white : AppColors.ink)),
              ),
              if (count != null) ...[
                const SizedBox(width: 6),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                  decoration: BoxDecoration(
                    color: sel ? const Color(0x33FFFFFF) : AppColors.surface,
                    borderRadius: BorderRadius.circular(AppRadius.md),
                  ),
                  child: Text(count,
                      style: TextStyle(
                          fontSize: AppText.xs, fontWeight: FontWeight.w800, color: sel ? Colors.white : attGreen)),
                ),
              ],
            ]),
          ),
        ),
      );

  Widget _allNone(Set<String> set, Iterable<String> all) {
    final full = set.length == all.length;
    return TextButton(
      style: TextButton.styleFrom(visualDensity: VisualDensity.compact),
      onPressed: () => setState(() => full ? set.clear() : set.addAll(all)),
      child: Text(full ? 'هیچ' : 'هەمووی'),
    );
  }

  @override
  Widget build(BuildContext context) {
    final teams = widget.teams ?? const <AttTeam>[];
    const scopes = [
      ('all', 'هەموو کارمەندان', Icons.groups_rounded),
      ('worker', 'کرێکاران', Icons.cleaning_services_rounded),
      ('driver', 'شۆفێران', Icons.local_shipping_rounded),
      ('supervisor', 'چاودێران', Icons.assignment_ind_rounded),
      ('staff', 'ستاف', Icons.work_rounded),
    ];
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Dialog(
        constraints: const BoxConstraints(maxWidth: 580),
        backgroundColor: AppColors.surface,
        insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28)),
        clipBehavior: Clip.antiAlias,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 580),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Container(
              padding: const EdgeInsets.fromLTRB(18, 18, 10, 18),
              decoration: const BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topRight,
                  end: Alignment.bottomLeft,
                  colors: [Color(0xFF1A6046), AppColors.brandDeep],
                ),
              ),
              child: Row(children: [
                Container(
                  width: 48,
                  height: 48,
                  decoration: BoxDecoration(color: const Color(0x26FFFFFF), borderRadius: BorderRadius.circular(AppRadius.lg)),
                  child: const Icon(Icons.print_rounded, color: Colors.white, size: 26),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(_bulk ? 'PDF ـی بەڵگەنامەی کارمەندان' : 'PDF ـی بەڵگەنامەکان',
                        style: const TextStyle(fontSize: AppText.xl, fontWeight: FontWeight.w900, color: Colors.white)),
                    const SizedBox(height: 2),
                    Text(_bulk ? 'هەر کەسێک لە پەڕەیەکی نوێ، A4 بۆ چاپ' : 'هەڵبژێرە چی بچێتە ناو PDF ـەکە',
                        style: const TextStyle(fontSize: AppText.sm, color: Color(0xCCFFFFFF))),
                  ]),
                ),
                IconButton(
                  tooltip: 'داخستن',
                  onPressed: () => Navigator.pop(context),
                  icon: const Icon(Icons.close_rounded, color: Colors.white),
                ),
              ]),
            ),
            Flexible(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(18, 14, 18, 8),
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  _step('1', 'کام بەڵگەنامە؟', trailing: _allNone(_kinds, [for (final k in widget.kinds) k.$1])),
                  if (widget.kinds.isEmpty)
                    Text('هیچ بەڵگەنامەیەک تۆمار نەکراوە', style: TextStyle(color: AppColors.muted))
                  else
                    Wrap(spacing: 7, runSpacing: 7, children: [
                      for (final (k, n) in widget.kinds)
                        _pill(k, _kinds.contains(k), () => setState(() => _kinds.contains(k) ? _kinds.remove(k) : _kinds.add(k)),
                            icon: docKindIcons[k] ?? Icons.description_rounded,
                            count: '$n',
                            key: ValueKey('kind-$k')),
                    ]),
                  const SizedBox(height: 16),
                  if (!_bulk && widget.owners.length > 1) ...[
                    _step('2', 'هی کێ؟', trailing: _allNone(_owners, [for (final o in widget.owners) o.$1])),
                    Wrap(spacing: 7, runSpacing: 7, children: [
                      for (final (k, label) in widget.owners)
                        _pill(label, _owners.contains(k),
                            () => setState(() => _owners.contains(k) ? _owners.remove(k) : _owners.add(k)),
                            icon: k.isEmpty ? Icons.person_rounded : Icons.family_restroom_rounded,
                            key: ValueKey('owner-$k')),
                    ]),
                    const SizedBox(height: 16),
                  ],
                  if (_bulk) ...[
                    _step('2', 'بۆ کێ؟'),
                    LayoutBuilder(builder: (context, c) {
                      // ٣ لە ڕیزی یەکەم، ئەوانی تر هەموو پانییەکە پڕ دەکەنەوە
                      final rest = scopes.length - 3;
                      double w(int i) => i < 3 ? (c.maxWidth - 14) / 3 : (c.maxWidth - 7 * (rest - 1)) / rest;
                      return Wrap(spacing: 7, runSpacing: 7, children: [
                        for (final (i, (k, label, icon)) in scopes.indexed)
                          SizedBox(
                            width: w(i),
                            child: Material(
                              key: ValueKey('scope-$k'),
                              color: _scope == k ? AppColors.fill(attGreen) : AppColors.wash,
                              borderRadius: BorderRadius.circular(AppRadius.lg),
                              child: InkWell(
                                borderRadius: BorderRadius.circular(AppRadius.lg),
                                onTap: () => setState(() {
                                  _scope = k;
                                  if (k != 'worker') _team = null;
                                }),
                                child: Padding(
                                  padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 4),
                                  child: Column(children: [
                                    Icon(icon, size: 21, color: _scope == k ? Colors.white : attGreen),
                                    const SizedBox(height: 3),
                                    Text(label,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                            fontWeight: FontWeight.w800,
                                            fontSize: AppText.sm,
                                            color: _scope == k ? Colors.white : AppColors.ink)),
                                  ]),
                                ),
                              ),
                            ),
                          ),
                      ]);
                    }),
                    // کرێکاران: هەموویان یان تەنها تیمێک (چاودێر و شۆفێر دوگمەی خۆیان هەیە)
                    if (_scope == 'worker' && teams.length > 1) ...[
                      const SizedBox(height: 10),
                      Wrap(spacing: 7, runSpacing: 7, children: [
                        _pill('هەموو تیمەکان', _team == null, () => setState(() => _team = null),
                            icon: Icons.select_all_rounded, key: const ValueKey('team-all')),
                        for (final t in teams)
                          _pill(t.name, _team == t.key, () => setState(() => _team = t.key),
                              icon: Icons.groups_rounded, key: ValueKey('team-${t.key}')),
                      ]),
                    ],
                    const SizedBox(height: 10),
                    Material(
                      color: AppColors.wash,
                      borderRadius: BorderRadius.circular(AppRadius.lg),
                      child: SwitchListTile(
                        key: const ValueKey('family-switch'),
                        value: _family,
                        onChanged: (v) => setState(() => _family = v),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppRadius.lg)),
                        secondary: Icon(Icons.family_restroom_rounded, color: attGreen),
                        title: const Text('بەڵگەنامەی خێزانیش', style: TextStyle(fontWeight: FontWeight.w800)),
                        subtitle: const Text('هاوسەر، منداڵەکان، دایک و باوک', style: TextStyle(fontSize: AppText.sm)),
                      ),
                    ),
                    const SizedBox(height: 8),
                  ],
                ]),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(18, 8, 18, 18),
              child: FilledButton.icon(
                key: const ValueKey('doc-print-go'),
                style: FilledButton.styleFrom(
                  minimumSize: const Size.fromHeight(54),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppRadius.lg)),
                ),
                onPressed: !_ready
                    ? null
                    : () => Navigator.pop(
                          context,
                          DocPrintChoice(
                              kinds: _kinds, owners: _owners, scope: _scope, team: _team, family: _family),
                        ),
                icon: const Icon(Icons.picture_as_pdf_rounded),
                label: Text(
                  _kinds.isEmpty
                      ? 'جۆرێک هەڵبژێرە'
                      : _kinds.length == widget.kinds.length
                          ? 'دروستکردنی PDF • هەموو جۆرەکان'
                          : 'دروستکردنی PDF • ${_kinds.length} جۆر',
                  style: const TextStyle(fontSize: AppText.lg, fontWeight: FontWeight.w900),
                ),
              ),
            ),
          ]),
        ),
      ),
    );
  }
}

/// ⬇ وێنەکان بە کۆمەڵ (٨ پێکەوە)؛ ئەوەی بار نەبوو دەمێنێتەوە دەرەوە
Future<Map<String, Uint8List>> fetchDocBytes(Iterable<String> paths) async {
  final out = <String, Uint8List>{};
  final list = paths.toSet().toList();
  for (var i = 0; i < list.length; i += 8) {
    await Future.wait([
      for (final p in list.skip(i).take(8))
        AttendanceService.docBytes(p).then((b) {
          if (b.isNotEmpty) out[p] = b;
        }).catchError((Object e) => debugPrint('⚠️ doc bytes: $e')),
    ]);
  }
  return out;
}

/// 🖨 بە کۆمەڵ: کارتی نیشتمانی (یان هەر جۆرێک) ی هەموو کارمەندان، کرێکاران یان تیمێک لە یەک PDF
Future<void> runBulkDocsPdf(BuildContext context, List<AttTeam> teams) async {
  final List<(int, WorkerDocument)> all;
  final List<AttWorker> workers;
  try {
    final r = await Future.wait([AttendanceService.allDocuments(), AttendanceService.workers()]);
    all = r[0] as List<(int, WorkerDocument)>;
    workers = r[1] as List<AttWorker>;
  } catch (e) {
    if (context.mounted) attSnack(context, friendlyError(e), ok: false);
    return;
  }
  if (!context.mounted) return;
  final active = {for (final w in workers) w.id: w};
  final mine = all.where((x) => active.containsKey(x.$1)).toList();
  // ژمارەی کارمەندان کە ئەو جۆرەیان هەیە
  final kinds = docKinds([for (final x in mine) x.$2],
      count: (k) => mine.where((x) => docBaseTitle(x.$2.title) == k).map((x) => x.$1).toSet().length);
  // تەنها ئەو تیمانەی کرێکاریان تێدایە (تیمی چاودێران/شۆفێران دووبارە نابنەوە)
  final workerTeams = [
    for (final t in teams)
      if (workers.any((w) => w.team == t.key && w.job == 'worker')) t,
  ];
  final choice = await showDocPrintPicker(context, kinds: kinds, teams: workerTeams);
  if (choice == null || !context.mounted) return;

  bool inScope(AttWorker w) => switch (choice.scope) {
        'all' => true,
        'worker' => w.job == 'worker' && (choice.team == null || w.team == choice.team),
        _ => w.job == choice.scope,
      };
  final byWorker = <int, List<WorkerDocument>>{};
  for (final (id, d) in mine) {
    final w = active[id]!;
    if (!inScope(w)) continue;
    if (!choice.kinds.contains(docBaseTitle(d.title))) continue;
    if (!choice.family && d.relation.isNotEmpty) continue;
    byWorker.putIfAbsent(id, () => []).add(d);
  }
  final people = [for (final id in byWorker.keys) active[id]!]..sort((a, b) => a.name.compareTo(b.name));
  if (people.isEmpty) {
    attSnack(context, 'هیچ کەسێک ئەم بەڵگەنامانەی نییە', ok: false);
    return;
  }

  final progress = ValueNotifier<String>('ئامادەکردنی ${people.length} کەس…');
  showDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (_) => Directionality(
      textDirection: TextDirection.rtl,
      child: AttAlert(
        content: Row(children: [
          const SizedBox(width: 26, height: 26, child: CircularProgressIndicator(strokeWidth: 3)),
          const SizedBox(width: 16),
          Expanded(
            child: ValueListenableBuilder<String>(
              valueListenable: progress,
              builder: (_, t, _) => Text(t, style: const TextStyle(fontWeight: FontWeight.w700)),
            ),
          ),
        ]),
      ),
    ),
  );
  var missing = 0;
  try {
    final paths = [for (final l in byWorker.values) for (final d in l) d.path];
    progress.value = 'دابەزاندنی ${paths.length} وێنە…';
    final bytes = await fetchDocBytes(paths);
    missing = paths.toSet().length - bytes.length;
    progress.value = 'وێنەی کارمەندان…';
    final photos = await fetchDocBytes([for (final w in people) ?w.photo]);
    progress.value = 'دروستکردنی PDF…';
    String teamName(String k) => teams.where((t) => t.key == k).map((t) => t.name).firstOrNull ?? k;
    final pdf = await DocumentsPdf.buildMany([
      for (final w in people)
        PrintPerson(
          name: w.name,
          subtitle: [w.jobName, teamName(w.team)].where((x) => x.isNotEmpty).join(' • '),
          photo: w.photo == null ? null : photos[w.photo!],
          owners: DocumentsPdf.group(byWorker[w.id]!, bytes),
        ),
    ], title: 'بەڵگەنامەی کارمەندان');
    if (context.mounted) Navigator.of(context, rootNavigator: true).pop();
    final label = choice.kinds.length == 1 ? choice.kinds.first : 'بەڵگەنامەکان';
    await exportFile(pdf, '${label}_${people.length}_کەس.pdf', mime: 'application/pdf', subject: label);
    if (context.mounted) {
      attSnack(context,
          '${people.length} کەس لە PDF ـەکەدان${missing > 0 ? ' • $missing وێنە بار نەکرا' : ''}',
          ok: missing == 0);
    }
  } catch (e) {
    if (context.mounted) {
      Navigator.of(context, rootNavigator: true).maybePop();
      attSnack(context, friendlyError(e, 'PDF دروست نەکرا'), ok: false);
    }
  } finally {
    progress.dispose();
  }
}
