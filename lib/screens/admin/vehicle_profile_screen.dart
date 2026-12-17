// lib/screens/admin/vehicle_profile_screen.dart
//
// 🚛 پرۆفایلی سەیارە (ئەدمین): زانیاری، کۆد، شۆفێر و مۆڵەتەکەی، بەڵگەنامەکان
// (ساڵانە، بیمە، سەنەد…) بە کاتی بەسەرچوون، و کورتەڕێ بۆ تۆمار/ئامار.
// هەروەها «زیادکردن بە لیست»: چەند سەیارەیەک بە یەکجار لە Excel ـەوە.
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../services/attendance_service.dart';
import '../../services/ops_service.dart';
import '../../services/workshop_service.dart';
import '../../theme.dart';
import '../attendance_widgets.dart';
import '../worker_profile_screen.dart' show WorkerProfileScreen, ProfileMode, showImageViewer;
import '../workshop/vehicle_stats_screen.dart';
import 'vehicles_tab.dart' show VehicleScreen, showVehicleEditor;
import '../../widgets/att_alert.dart';
import '../../widgets/app_sheet.dart';

Color get _deep => AppColors.brandDeep;
Color get _gold => AppColors.gold;

IconData vehicleDocIcon(String kind) => switch (kind) {
      'annual' => Icons.event_available_rounded,
      'insurance' => Icons.shield_rounded,
      'ownership' => Icons.assignment_ind_rounded,
      'inspection' => Icons.fact_check_rounded,
      'permit' => Icons.verified_rounded,
      _ => Icons.description_rounded,
    };

String _day(DateTime d) => '${d.year}/${d.month}/${d.day}';

/// 🏷 نیشانەی بەسەرچوون: «12 ڕۆژ ماوە» / «بەسەرچووە» / «دانەنراوە»
Widget expiryBadge(DateTime? d, {String empty = 'دانەنراوە', bool dense = false}) {
  final n = daysUntil(d);
  final (text, color) = switch (expiryLevel(d)) {
    -1 => (empty, AppColors.muted),
    2 => ('بەسەرچووە (${-n!} ڕۆژ)', AppColors.absent),
    1 => (n == 0 ? 'ئەمڕۆ بەسەردەچێت' : '$n ڕۆژ ماوە', AppColors.hiVis),
    _ => (_day(d!), AppColors.present),
  };
  return Container(
    padding: EdgeInsets.symmetric(horizontal: dense ? 7 : 9, vertical: dense ? 2 : 3),
    decoration: BoxDecoration(color: color.withValues(alpha: .11), borderRadius: BorderRadius.circular(AppRadius.xl)),
    child: Text(text, style: TextStyle(fontSize: dense ? 11.5 : 12.5, fontWeight: FontWeight.w800, color: color)),
  );
}

class VehicleProfileScreen extends StatefulWidget {
  const VehicleProfileScreen({super.key, required this.info, this.shifts = const [], this.previewDocs});

  final VehicleInfo info;
  final List<AttShift> shifts;

  /// بۆ تاقیکردنەوە
  final List<VehicleDoc>? previewDocs;

  @override
  State<VehicleProfileScreen> createState() => _VehicleProfileScreenState();
}

class _VehicleProfileScreenState extends State<VehicleProfileScreen> {
  late VehicleInfo _v = widget.info;
  List<VehicleDoc>? _docs;
  bool _error = false;
  bool _changed = false;

  @override
  void initState() {
    super.initState();
    _docs = widget.previewDocs;
    if (_docs == null) _load();
  }

  Future<void> _load() async {
    if (widget.previewDocs != null) return;
    setState(() => _error = false);
    try {
      final r = await Future.wait<Object>([
        VehicleService.documents(_v.id),
        VehicleService.overview(),
      ]);
      if (!mounted) return;
      setState(() {
        _docs = r[0] as List<VehicleDoc>;
        _v = (r[1] as List<VehicleInfo>).where((x) => x.id == _v.id).firstOrNull ?? _v;
      });
    } catch (e) {
      debugPrint('⚠️ vehicle docs: $e');
      if (mounted) setState(() => _error = true);
    }
  }

  Future<void> _edit() async {
    if (await showVehicleEditor(context, _v.asVehicle)) {
      _changed = true;
      await _load();
    }
  }

  Future<void> _addDoc([String? kind]) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (_) => _DocDialog(vehicleId: _v.id, kind: kind),
    );
    if (ok == true) {
      _changed = true;
      await _load();
    }
  }

  Future<void> _docMenu(VehicleDoc d) async {
    final a = await showAppSheet<String>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          ListTile(title: Text(d.title, style: const TextStyle(fontWeight: FontWeight.w900))),
          if (d.path != null)
            ListTile(
              leading: const Icon(Icons.image_rounded),
              title: const Text('بینینی وێنە'),
              onTap: () => Navigator.pop(ctx, 'view'),
            ),
          ListTile(
            leading: const Icon(Icons.event_rounded),
            title: const Text('گۆڕینی کاتی بەسەرچوون'),
            onTap: () => Navigator.pop(ctx, 'date'),
          ),
          ListTile(
            leading: const Icon(Icons.autorenew_rounded),
            title: const Text('نوێکردنەوە (بەڵگەنامەی نوێ)'),
            subtitle: const Text('کۆنەکە وەک مێژوو دەمێنێتەوە'),
            onTap: () => Navigator.pop(ctx, 'renew'),
          ),
          ListTile(
            leading: Icon(Icons.delete_outline_rounded, color: AppColors.absent),
            title: Text('سڕینەوە', style: TextStyle(color: AppColors.absent)),
            onTap: () => Navigator.pop(ctx, 'delete'),
          ),
        ]),
      ),
    );
    if (!mounted || a == null) return;
    try {
      switch (a) {
        case 'view':
          final u = await AttendanceService.docUrl(d.path!);
          if (u != null && mounted) showImageViewer(context, u, d.title);
        case 'date':
          final now = DateTime.now();
          final picked = await showDatePicker(
            context: context,
            initialDate: d.expiresOn ?? now,
            firstDate: DateTime(now.year - 10),
            lastDate: DateTime(now.year + 15),
            helpText: 'کاتی بەسەرچوون',
          );
          if (picked == null) return;
          await VehicleService.setDocExpiry(d.id, picked);
          _changed = true;
          await _load();
        case 'renew':
          await _addDoc(d.kind);
        case 'delete':
          final yes = await showDialog<bool>(
            context: context,
            builder: (ctx) => AttAlert(
              title: Text('«${d.title}» بسڕدرێتەوە؟'),
              actions: [
                TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('نەخێر')),
                FilledButton(
                  style: FilledButton.styleFrom(backgroundColor: AppColors.absent),
                  onPressed: () => Navigator.pop(ctx, true),
                  child: const Text('سڕینەوە'),
                ),
              ],
            ),
          );
          if (yes != true) return;
          await VehicleService.deleteDocument(d);
          _changed = true;
          await _load();
      }
    } catch (e) {
      if (mounted) attSnack(context, friendlyError(e), ok: false);
    }
  }

  void _openDriver() {
    final id = _v.driverId;
    if (id == null) return;
    Navigator.of(context).push(MaterialPageRoute(
      builder: (_) => WorkerProfileScreen(workerId: id, mode: ProfileMode.admin, shifts: widget.shifts, initialTab: 2),
    )).then((_) => _load());
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: true,
      onPopInvokedWithResult: (_, _) {},
      child: Directionality(
        textDirection: TextDirection.rtl,
        child: Scaffold(
          backgroundColor: AppColors.paper,
          appBar: AppBar(
            backgroundColor: _deep,
            foregroundColor: Colors.white,
            leading: BackButton(onPressed: () => Navigator.pop(context, _changed)),
            title: Text(_v.name, style: const TextStyle(fontWeight: FontWeight.w900)),
            actions: [
              IconButton(tooltip: 'گۆڕینی زانیاری', onPressed: _edit, icon: const Icon(Icons.edit_rounded)),
            ],
          ),
          floatingActionButton: FloatingActionButton.extended(
            key: const Key('vdoc-add'),
            heroTag: 'vdoc-add',
            onPressed: _addDoc,
            icon: const Icon(Icons.note_add_rounded),
            label: const Text('بەڵگەنامەی نوێ'),
          ),
          body: RefreshIndicator(
            onRefresh: _load,
            child: ListView(
              padding: const EdgeInsets.fromLTRB(14, 14, 14, 96),
              children: [
                Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 1000),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                      _hero(),
                      const SizedBox(height: 12),
                      _commands(),
                      const SizedBox(height: 16),
                      _sectionTitle(Icons.badge_rounded, 'شۆفێر و مۆڵەتی شۆفێری'),
                      _driverCard(),
                      const SizedBox(height: 16),
                      _sectionTitle(Icons.folder_copy_rounded, 'بەڵگەنامەکانی سەیارە',
                          trailing: _docs == null ? null : '${_docs!.length} بەڵگەنامە'),
                      _docsBody(),
                    ]),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _sectionTitle(IconData icon, String text, {String? trailing}) => Padding(
        padding: const EdgeInsetsDirectional.fromSTEB(4, 0, 4, 8),
        child: Row(children: [
          Icon(icon, size: 19, color: AppColors.brand),
          const SizedBox(width: 6),
          Expanded(child: Text(text, style: const TextStyle(fontSize: AppText.lg, fontWeight: FontWeight.w900))),
          if (trailing != null) Text(trailing, style: TextStyle(fontSize: AppText.sm, color: AppColors.muted)),
        ]),
      );

  Widget _hero() {
    final v = _v;
    final details = [
      vehicleKinds[v.kind] ?? v.kind,
      if (v.model != null) v.model!,
      if (v.year != null) '${v.year}',
      if (v.color != null) v.color!,
    ].join(' • ');
    Widget fact(String label, Widget value) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(label, style: const TextStyle(color: Colors.white60, fontSize: AppText.xs)),
          const SizedBox(height: 3),
          value,
        ]);
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        gradient: LinearGradient(colors: [_deep, AppColors.emblemMid], begin: Alignment.topRight, end: Alignment.bottomLeft),
        borderRadius: BorderRadius.circular(AppRadius.xl),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Container(
            width: 54,
            height: 54,
            decoration: BoxDecoration(color: Colors.white.withValues(alpha: .1), borderRadius: BorderRadius.circular(AppRadius.lg)),
            child: Icon(v.kind == 'loader' ? Icons.agriculture_rounded : Icons.local_shipping_rounded, color: _gold, size: 28),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(v.name, style: const TextStyle(color: Colors.white, fontSize: AppText.h2, fontWeight: FontWeight.w900)),
              Text(details, style: const TextStyle(color: Colors.white70, fontSize: AppText.sm)),
            ]),
          ),
          if (!v.active)
            _pill('ناچالاک', Colors.white24, Colors.white)
          else if (v.stopped)
            _pill('وەستاوە', AppColors.absent, Colors.white),
        ]),
        const SizedBox(height: 14),
        Wrap(spacing: 22, runSpacing: 12, children: [
          fact(
            'ژمارەی تابلۆ',
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
              decoration: BoxDecoration(color: AppColors.surface, borderRadius: BorderRadius.circular(6)),
              child: Text(v.plate?.isNotEmpty == true ? v.plate! : 'تۆمار نەکراوە',
                  textDirection: TextDirection.ltr,
                  style: TextStyle(fontWeight: FontWeight.w900, letterSpacing: 1.2, color: AppColors.deepText)),
            ),
          ),
          fact(
            'کۆدی سەیارە',
            InkWell(
              onTap: () {
                Clipboard.setData(ClipboardData(text: vehicleCode(v.id)));
                attSnack(context, 'کۆدەکە کۆپی کرا');
              },
              child: Text(vehicleCode(v.id),
                  textDirection: TextDirection.ltr,
                  style: TextStyle(color: _gold, fontWeight: FontWeight.w900, fontSize: AppText.lg, letterSpacing: 1)),
            ),
          ),
          fact('ساڵانە', expiryBadge(v.annualUntil, empty: 'تۆمار نەکراوە')),
          if (v.chassis != null)
            fact('ژمارەی شاسی',
                Text(v.chassis!, textDirection: TextDirection.ltr, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700))),
        ]),
        if (v.note != null) ...[
          const SizedBox(height: 10),
          Text(v.note!, style: const TextStyle(color: Colors.white70, fontSize: AppText.sm)),
        ],
      ]),
    );
  }

  Widget _pill(String t, Color bg, Color fg) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(AppRadius.xl)),
        child: Text(t, style: TextStyle(color: fg, fontWeight: FontWeight.w800, fontSize: AppText.sm)),
      );

  Widget _commands() {
    final items = [
      (Icons.receipt_long_rounded, attBlue, 'تۆماری ڕۆژانە', 'گەشت، گاز، چاککردنەوە', () {
        Navigator.of(context).push(MaterialPageRoute(
          builder: (_) => VehicleScreen(vehicle: _v.asVehicle, isAdmin: true, shifts: widget.shifts, onEdit: _edit),
        ));
      }),
      (Icons.insights_rounded, AppColors.brand, 'ئامار و بەراورد', 'خەرجی مانگ و ساڵ', () {
        Navigator.of(context).push(MaterialPageRoute(
          builder: (_) => VehicleStatsScreen(
            vehicle: WorkshopVehicle(id: _v.id, name: _v.name, plate: _v.plate, kind: _v.kind, active: _v.active, driver: _v.driverName),
          ),
        ));
      }),
      (Icons.event_available_rounded, attOrange, 'ساڵانەی نوێ', 'تۆمارکردنی ساڵانە', () => _addDoc('annual')),
      (Icons.edit_note_rounded, AppColors.muted, 'گۆڕینی زانیاری', 'ناو، تابلۆ، شۆفێر، مۆدێل', _edit),
    ];
    return LayoutBuilder(builder: (context, c) {
      final cols = c.maxWidth >= 760 ? 4 : 2;
      final w = (c.maxWidth - 10 * (cols - 1)) / cols;
      return Wrap(spacing: 10, runSpacing: 10, children: [
        for (final (icon, color, title, sub, onTap) in items)
          SizedBox(
            width: w,
            child: Material(
              color: AppColors.surface,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppRadius.lg), side: BorderSide(color: AppColors.line)),
              child: InkWell(
                borderRadius: BorderRadius.circular(AppRadius.lg),
                onTap: onTap,
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Row(children: [
                    Container(
                      width: 40,
                      height: 40,
                      decoration: BoxDecoration(color: color.withValues(alpha: .12), borderRadius: BorderRadius.circular(AppRadius.md)),
                      child: Icon(icon, color: color, size: 21),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text(title, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w900)),
                        Text(sub, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: AppText.xs, color: AppColors.muted)),
                      ]),
                    ),
                  ]),
                ),
              ),
            ),
          ),
      ]);
    });
  }

  Widget _driverCard() {
    final v = _v;
    if (v.driverId == null) {
      return Material(
        color: AppColors.surface,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppRadius.lg), side: BorderSide(color: AppColors.line)),
        child: ListTile(
          leading: const Icon(Icons.person_off_rounded, color: AppColors.hiVis),
          title: const Text('شۆفێر دیاری نەکراوە', style: TextStyle(fontWeight: FontWeight.w800)),
          subtitle: const Text('لە «گۆڕینی زانیاری» شۆفێرێک هەڵبژێرە'),
          trailing: TextButton(onPressed: _edit, child: const Text('دیاریکردن')),
        ),
      );
    }
    return Material(
      color: AppColors.surface,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppRadius.lg), side: BorderSide(color: AppColors.line)),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: _openDriver,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Row(children: [
            CircleAvatar(
              radius: 24,
              backgroundColor: AppColors.mint,
              child: Text(v.driverName?.characters.first ?? '؟',
                  style: TextStyle(fontWeight: FontWeight.w900, color: AppColors.brand, fontSize: AppText.xl)),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(v.driverName ?? '', style: const TextStyle(fontWeight: FontWeight.w900, fontSize: AppText.lg)),
                if ((v.driverPhone ?? '').isNotEmpty)
                  Text(v.driverPhone!, textDirection: TextDirection.ltr, style: TextStyle(color: AppColors.muted, fontSize: AppText.sm)),
                const SizedBox(height: 6),
                Wrap(spacing: 4, runSpacing: 4, crossAxisAlignment: WrapCrossAlignment.center, children: [
                  const Text('مۆڵەتی شۆفێری:', style: TextStyle(fontSize: AppText.sm, fontWeight: FontWeight.w700)),
                  if (v.licenseDocs == 0)
                    expiryBadge(null, empty: 'تۆمار نەکراوە', dense: true)
                  else
                    expiryBadge(v.licenseUntil, empty: 'بێ کاتی بەسەرچوون', dense: true),
                ]),
              ]),
            ),
            if ((v.driverPhone ?? '').isNotEmpty)
              IconButton(
                tooltip: 'پەیوەندی',
                onPressed: () => launchUrl(Uri.parse('tel:${v.driverPhone}')),
                icon: Icon(Icons.call_rounded, color: AppColors.present),
              ),
            Icon(Icons.chevron_right_rounded, color: AppColors.muted),
          ]),
        ),
      ),
    );
  }

  Widget _docsBody() {
    final docs = _docs;
    if (_error) return attErrorView('بەڵگەنامەکان بار نەکران', _load);
    if (docs == null) return const Padding(padding: EdgeInsets.all(30), child: Center(child: CircularProgressIndicator()));
    // جۆرە سەرەکییەکان کە هێشتا تۆمار نەکراون → کارتی «زیادکردن»
    final missing = [for (final k in const ['annual', 'insurance', 'ownership']) if (!docs.any((d) => d.kind == k)) k];
    // نوێترینی هەر جۆرێک لە سەرەوە؛ کۆنەکان وەک مێژوو لە خوارەوە
    final latest = <String, VehicleDoc>{};
    final older = <VehicleDoc>[];
    for (final d in docs) {
      final key = d.kind == 'other' ? 'other|${d.title}' : d.kind;
      final cur = latest[key];
      if (cur == null) {
        latest[key] = d;
      } else if ((d.expiresOn ?? DateTime(0)).isAfter(cur.expiresOn ?? DateTime(0))) {
        older.add(cur);
        latest[key] = d;
      } else {
        older.add(d);
      }
    }
    final main = latest.values.toList()..sort((a, b) => expiryLevel(b.expiresOn).compareTo(expiryLevel(a.expiresOn)));
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      attCardGrid([
        for (final d in main) _docCard(d),
        for (final k in missing) _missingCard(k),
      ], minWidth: 300),
      if (older.isNotEmpty) ...[
        const SizedBox(height: 6),
        ExpansionTile(
          tilePadding: const EdgeInsets.symmetric(horizontal: 6),
          title: Text('مێژوو (${older.length} بەڵگەنامەی کۆن)', style: const TextStyle(fontWeight: FontWeight.w800, fontSize: AppText.md)),
          children: [attCardGrid([for (final d in older) _docCard(d, old: true)], minWidth: 300)],
        ),
      ],
    ]);
  }

  Widget _docCard(VehicleDoc d, {bool old = false}) => Material(
        key: ValueKey('vdoc-${d.id}'),
        color: old ? AppColors.wash : AppColors.surface,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppRadius.lg), side: BorderSide(color: AppColors.line)),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () => _docMenu(d),
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Row(children: [
              _thumb(d),
              const SizedBox(width: 12),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(d.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w900)),
                  if (vehicleDocKinds[d.kind] != d.title.trim())
                    Text(vehicleDocKinds[d.kind] ?? d.kind, style: TextStyle(fontSize: AppText.xs, color: AppColors.muted)),
                  const SizedBox(height: 6),
                  expiryBadge(d.expiresOn, empty: 'بێ کاتی بەسەرچوون', dense: true),
                ]),
              ),
              Icon(Icons.more_vert_rounded, color: AppColors.muted),
            ]),
          ),
        ),
      );

  Widget _thumb(VehicleDoc d) {
    final box = BoxDecoration(color: AppColors.mint, borderRadius: BorderRadius.circular(AppRadius.md));
    final icon = Container(
      width: 54,
      height: 54,
      decoration: box,
      child: Icon(vehicleDocIcon(d.kind), color: AppColors.brand),
    );
    if (d.path == null || widget.previewDocs != null) return icon;
    return FutureBuilder<String?>(
      future: AttendanceService.docUrl(d.path!),
      builder: (context, s) => s.data == null
          ? icon
          : ClipRRect(
              borderRadius: BorderRadius.circular(AppRadius.md),
              child: Image.network(s.data!, width: 54, height: 54, fit: BoxFit.cover, errorBuilder: (_, _, _) => icon),
            ),
    );
  }

  Widget _missingCard(String kind) => Material(
        key: ValueKey('vdoc-missing-$kind'),
        color: AppColors.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.lg),
          side: BorderSide(color: AppColors.hiVis.withValues(alpha: .45)),
        ),
        child: InkWell(
          borderRadius: BorderRadius.circular(AppRadius.lg),
          onTap: () => _addDoc(kind),
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Row(children: [
              Container(
                width: 54,
                height: 54,
                decoration: BoxDecoration(color: AppColors.hiVis.withValues(alpha: .1), borderRadius: BorderRadius.circular(AppRadius.md)),
                child: Icon(vehicleDocIcon(kind), color: AppColors.hiVis),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(vehicleDocKinds[kind]!, style: const TextStyle(fontWeight: FontWeight.w900)),
                  const Text('تۆمار نەکراوە — دەست لێبدە بۆ زیادکردن',
                      style: TextStyle(fontSize: AppText.xs, color: AppColors.hiVis, fontWeight: FontWeight.w700)),
                ]),
              ),
              const Icon(Icons.add_circle_outline_rounded, color: AppColors.hiVis),
            ]),
          ),
        ),
      );
}

/// ➕ بەڵگەنامەی نوێی سەیارە: جۆر، ناو، کاتی بەسەرچوون، وێنە (ئارەزوومەندانە)
class _DocDialog extends StatefulWidget {
  const _DocDialog({required this.vehicleId, this.kind});

  final int vehicleId;
  final String? kind;

  @override
  State<_DocDialog> createState() => _DocDialogState();
}

class _DocDialogState extends State<_DocDialog> {
  late String _kind = widget.kind ?? 'annual';
  late final _title = TextEditingController(text: vehicleDocKinds[_kind]);
  DateTime? _expires;
  Uint8List? _photo;
  bool _saving = false;

  Future<void> _pick(ImageSource src) async {
    try {
      final x = await ImagePicker().pickImage(source: src, maxWidth: 1800, imageQuality: 85);
      if (x == null) return;
      final b = await x.readAsBytes();
      if (mounted) setState(() => _photo = b);
    } catch (e) {
      if (mounted) attSnack(context, 'وێنە هەڵنەبژێردرا', ok: false);
    }
  }

  Future<void> _date() async {
    final now = DateTime.now();
    final d = await showDatePicker(
      context: context,
      initialDate: _expires ?? DateTime(now.year + 1, now.month, now.day),
      firstDate: DateTime(now.year - 10),
      lastDate: DateTime(now.year + 15),
      helpText: 'کاتی بەسەرچوون',
    );
    if (d != null) setState(() => _expires = d);
  }

  Future<void> _save() async {
    if (_title.text.trim().isEmpty) {
      attSnack(context, 'ناوی بەڵگەنامە بنووسە', ok: false);
      return;
    }
    setState(() => _saving = true);
    try {
      await VehicleService.addDocument(
        vehicleId: widget.vehicleId,
        kind: _kind,
        title: _title.text,
        expiresOn: _expires,
        photo: _photo,
      );
      if (mounted) {
        attSnack(context, 'بەڵگەنامەکە پاشەکەوت کرا ✅');
        Navigator.pop(context, true);
      }
    } catch (e) {
      if (mounted) attSnack(context, friendlyError(e, 'پاشەکەوت نەکرا'), ok: false);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) => AttAlert(
        title: const Text('بەڵگەنامەی سەیارە'),
        content: SizedBox(
          width: 420,
          child: SingleChildScrollView(
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Wrap(spacing: 6, runSpacing: 6, children: [
                for (final e in vehicleDocKinds.entries)
                  ChoiceChip(
                    avatar: Icon(vehicleDocIcon(e.key), size: 17),
                    label: Text(e.value),
                    selected: _kind == e.key,
                    onSelected: (_) => setState(() {
                      if (_title.text.trim().isEmpty || vehicleDocKinds.values.contains(_title.text.trim())) {
                        _title.text = e.key == 'other' ? '' : e.value;
                      }
                      _kind = e.key;
                    }),
                  ),
              ]),
              const SizedBox(height: 12),
              TextField(
                controller: _title,
                maxLength: 120,
                decoration: const InputDecoration(labelText: 'ناوی بەڵگەنامە *'),
              ),
              const SizedBox(height: 8),
              OutlinedButton.icon(
                key: const Key('vdoc-date'),
                onPressed: _date,
                icon: const Icon(Icons.event_rounded),
                label: Text(_expires == null ? 'کاتی بەسەرچوون (ئارەزوومەندانە)' : 'بەسەردەچێت: ${_day(_expires!)}'),
              ),
              const SizedBox(height: 8),
              if (_photo != null)
                Stack(children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(AppRadius.md),
                    child: Image.memory(_photo!, height: 150, width: double.infinity, fit: BoxFit.cover),
                  ),
                  PositionedDirectional(
                    top: 6,
                    end: 6,
                    child: IconButton.filled(tooltip: 'داخستن', 
                      onPressed: () => setState(() => _photo = null),
                      icon: const Icon(Icons.close_rounded),
                    ),
                  ),
                ])
              else
                Row(children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: () => _pick(ImageSource.camera),
                      icon: const Icon(Icons.photo_camera_rounded),
                      label: const Text('کامێرا'),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: () => _pick(ImageSource.gallery),
                      icon: const Icon(Icons.photo_library_rounded),
                      label: const Text('گەلەری'),
                    ),
                  ),
                ]),
              const SizedBox(height: 6),
              Text('وێنە ئارەزوومەندانەیە؛ دەتوانیت تەنها کاتی بەسەرچوون تۆمار بکەیت.',
                  style: TextStyle(fontSize: AppText.xs, color: AppColors.muted)),
            ]),
          ),
        ),
        actions: [
          TextButton(onPressed: _saving ? null : () => Navigator.pop(context, false), child: const Text('پاشگەزبوونەوە')),
          FilledButton(
            onPressed: _saving ? null : _save,
            child: _saving
                ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                : const Text('پاشەکەوتکردن'),
          ),
        ],
      );
}

/// 📋 زیادکردنی چەند سەیارەیەک بە یەکجار (کۆپی لە Excel)
class VehicleBulkAddScreen extends StatefulWidget {
  const VehicleBulkAddScreen({super.key, this.workers, this.existingPlates});

  /// بۆ تاقیکردنەوە
  final List<AttWorker>? workers;
  final List<String>? existingPlates;

  @override
  State<VehicleBulkAddScreen> createState() => _VehicleBulkAddScreenState();
}

class _VehicleBulkAddScreenState extends State<VehicleBulkAddScreen> {
  final _text = TextEditingController();
  List<AttWorker> _workers = const [];
  List<String> _plates = const [];
  List<VehicleDraft>? _drafts;
  bool _saving = false;

  static const _example = 'کابیسە ١\t12345 کەلار\tکابیسە\tمحمد محمود محمد\tMercedes\t2015\t2027-03-15\n'
      'لۆری ٢\t67890\tلۆری\t07501234567\tVolvo\t2018\t\n'
      'شۆفڵ ١\t\tشۆفڵ\t\t\t\t';

  @override
  void initState() {
    super.initState();
    _workers = widget.workers ?? const [];
    _plates = widget.existingPlates ?? const [];
    if (widget.workers == null) {
      AttendanceService.workers().then((w) {
        if (mounted) setState(() => _workers = w);
      }).catchError((Object e) => debugPrint('⚠️ workers: $e'));
      VehicleService.vehicles().then((v) {
        if (mounted) setState(() => _plates = [for (final x in v) if ((x.plate ?? '').isNotEmpty) x.plate!]);
      }).catchError((Object e) => debugPrint('⚠️ plates: $e'));
    }
  }

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  void _check() {
    FocusScope.of(context).unfocus();
    setState(() => _drafts = parseVehicleLines(_text.text, workers: _workers, existingPlates: _plates));
  }

  Future<void> _save() async {
    final ok = _drafts?.where((d) => d.ok).toList() ?? const [];
    if (ok.isEmpty) return;
    setState(() => _saving = true);
    final (added, errors) = await VehicleService.bulkAdd(ok);
    if (!mounted) return;
    setState(() => _saving = false);
    if (errors.isEmpty) {
      attSnack(context, '$added سەیارە زیاد کرا ✅');
      Navigator.pop(context, true);
    } else {
      await showDialog<void>(
        context: context,
        builder: (ctx) => AttAlert(
          title: Text('$added زیاد کرا • ${errors.length} نەکرا'),
          content: SingleChildScrollView(child: Text(errors.join('\n'))),
          actions: [FilledButton(onPressed: () => Navigator.pop(ctx), child: const Text('باشە'))],
        ),
      );
      if (mounted && added > 0) Navigator.pop(context, true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final drafts = _drafts;
    final good = drafts?.where((d) => d.ok).length ?? 0;
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        backgroundColor: AppColors.paper,
        appBar: AppBar(
          backgroundColor: _deep,
          foregroundColor: Colors.white,
          title: const Text('زیادکردنی سەیارە بە لیست', style: TextStyle(fontWeight: FontWeight.w900)),
        ),
        bottomNavigationBar: drafts == null || good == 0
            ? null
            : SafeArea(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(14, 8, 14, 10),
                  child: Center(
                    heightFactor: 1,
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 520),
                      child: FilledButton.icon(
                        key: const Key('bulk-save'),
                        style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(52)),
                        onPressed: _saving ? null : _save,
                        icon: _saving
                            ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                            : const Icon(Icons.playlist_add_check_rounded),
                        label: Text('زیادکردنی $good سەیارە'),
                      ),
                    ),
                  ),
                ),
              ),
        body: ListView(
          padding: const EdgeInsets.all(14),
          children: [
            Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 900),
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(color: AppColors.mint, borderRadius: BorderRadius.circular(AppRadius.lg)),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      const Text('چۆن؟', style: TextStyle(fontWeight: FontWeight.w900, fontSize: AppText.lg)),
                      const SizedBox(height: 6),
                      const Text(
                        'لە Excel ستوونەکان بەم ڕیزە دابنێ، ڕیزەکان هەڵبژێرە و کۆپی بکە، پاشان لێرە دایبنێ (Paste):\n'
                        'ناو • تابلۆ • جۆر • شۆفێر (ناو یان مۆبایل) • مۆدێل • ساڵ • کۆتایی ساڵانە\n'
                        'تەنها «ناو» پێویستە؛ ئەوانی تر دەکرێت بەتاڵ بن. دەتوانیت بە کۆما (,) یان | ـیش جیایان بکەیتەوە.',
                        style: TextStyle(fontSize: AppText.sm, height: 1.6),
                      ),
                      const SizedBox(height: 8),
                      Wrap(spacing: 8, children: [
                        OutlinedButton.icon(
                          onPressed: () => setState(() => _text.text = _example),
                          icon: const Icon(Icons.lightbulb_outline_rounded),
                          label: const Text('نموونە'),
                        ),
                        OutlinedButton.icon(
                          onPressed: () async {
                            final d = await Clipboard.getData(Clipboard.kTextPlain);
                            if (d?.text != null) setState(() => _text.text = d!.text!);
                          },
                          icon: const Icon(Icons.content_paste_rounded),
                          label: const Text('دانانی کۆپیکراو'),
                        ),
                      ]),
                    ]),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    key: const Key('bulk-text'),
                    controller: _text,
                    minLines: 6,
                    maxLines: 14,
                    textDirection: TextDirection.rtl,
                    style: const TextStyle(fontSize: AppText.md),
                    decoration: InputDecoration(
                      hintText: 'هەر ڕیزێک یەک سەیارە…',
                      filled: true,
                      fillColor: AppColors.surface,
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(AppRadius.lg)),
                    ),
                    onChanged: (_) {
                      if (_drafts != null) setState(() => _drafts = null);
                    },
                  ),
                  const SizedBox(height: 10),
                  FilledButton.tonalIcon(
                    key: const Key('bulk-check'),
                    onPressed: _check,
                    icon: const Icon(Icons.fact_check_rounded),
                    label: const Text('پشکنین'),
                  ),
                  if (drafts != null) ...[
                    const SizedBox(height: 14),
                    Text(
                      drafts.isEmpty
                          ? 'هیچ ڕیزێک نەدۆزرایەوە'
                          : '$good لە ${drafts.length} ئامادەن${drafts.length > good ? ' • ${drafts.length - good} هەڵەیان تێدایە و زیاد ناکرێن' : ''}',
                      style: const TextStyle(fontWeight: FontWeight.w900),
                    ),
                    const SizedBox(height: 8),
                    attCardGrid([for (final d in drafts) _draftCard(d)], minWidth: 300),
                  ],
                ]),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _draftCard(VehicleDraft d) {
    final color = !d.ok ? AppColors.absent : (d.warning != null ? AppColors.hiVis : AppColors.present);
    final info = [
      vehicleKinds[d.kind] ?? d.kind,
      if (d.plate != null) d.plate!,
      if (d.model != null) d.model!,
      if (d.year != null) '${d.year}',
    ].join(' • ');
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(AppRadius.lg),
        border: Border.all(color: color.withValues(alpha: .5)),
      ),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Icon(!d.ok ? Icons.cancel_rounded : (d.warning != null ? Icons.warning_amber_rounded : Icons.check_circle_rounded),
            color: color),
        const SizedBox(width: 10),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('${d.line}. ${d.name}', style: const TextStyle(fontWeight: FontWeight.w900)),
            Text(info, style: TextStyle(fontSize: AppText.sm, color: AppColors.muted)),
            if (d.driverName != null) Text('شۆفێر: ${d.driverName}', style: const TextStyle(fontSize: AppText.sm)),
            if (d.annual != null) Text('ساڵانە: ${_day(d.annual!)}', style: const TextStyle(fontSize: AppText.sm)),
            if (d.error != null || d.warning != null)
              Text(d.error ?? d.warning!, style: TextStyle(fontSize: AppText.sm, color: color, fontWeight: FontWeight.w700)),
          ]),
        ),
      ]),
    );
  }
}
