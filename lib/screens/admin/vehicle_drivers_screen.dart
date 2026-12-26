// lib/screens/admin/vehicle_drivers_screen.dart
//
// 👥 لیستی شۆفێر و کۆدی ئۆتۆمبێلەکەی: ناو، کۆد (KV-0030)، تابلۆ، مۆبایل. گەڕان، فلتەر، ڕیزکردن، کۆپی و PDF.
// دەستلێدان لە کارتێک ← ستیکەری QR؛ دەستلێدان لە کۆدەکە ← کۆپی.
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../services/file_export.dart';
import '../../services/hub_pdf.dart';
import '../../services/ops_service.dart';
import '../../theme.dart';
import '../../widgets/pro_ui.dart';
import '../attendance_widgets.dart';
import '../workshop/vehicle_stats_screen.dart' show vehicleCode;
import 'vehicles_tab.dart' show showVehicleQr;

enum _DFilter { all, withDriver, noDriver }

class VehicleDriversScreen extends StatefulWidget {
  const VehicleDriversScreen({super.key});

  /// بۆ تاقیکردنەوە دەگۆڕدرێت
  static Future<List<VehicleInfo>> Function() loader = VehicleService.overview;

  @override
  State<VehicleDriversScreen> createState() => _VehicleDriversScreenState();
}

class _VehicleDriversScreenState extends State<VehicleDriversScreen> {
  List<VehicleInfo>? _all;
  bool _error = false;
  bool _busy = false;
  String _q = '';
  _DFilter _filter = _DFilter.all;

  /// ڕیزکردن بەپێی ناوی شۆفێر (دەنا ژمارەی ئۆتۆمبێل)
  bool _byDriver = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _error = false);
    try {
      final l = await VehicleDriversScreen.loader();
      if (mounted) setState(() => _all = l);
    } catch (e) {
      debugPrint('⚠️ vehicle drivers: $e');
      if (mounted) setState(() => _error = true);
    }
  }

  bool _has(VehicleInfo v) => (v.driverName ?? '').trim().isNotEmpty;

  List<VehicleInfo> get _shown {
    final q = _q.toLowerCase();
    final l = [
      for (final v in _all ?? const <VehicleInfo>[])
        if (v.active &&
            switch (_filter) {
              _DFilter.all => true,
              _DFilter.withDriver => _has(v),
              _DFilter.noDriver => !_has(v),
            } &&
            (q.isEmpty || '${v.name} ${v.plate ?? ''} ${v.driverName ?? ''} ${v.driverPhone ?? ''} ${vehicleCode(v.id)}'.toLowerCase().contains(q)))
          v,
    ];
    int byName(VehicleInfo a, VehicleInfo b) {
      final x = int.tryParse(a.name.trim()), y = int.tryParse(b.name.trim());
      return x != null && y != null ? x.compareTo(y) : a.name.compareTo(b.name);
    }

    l.sort((a, b) {
      final c = _byDriver ? (a.driverName ?? '\uffff').compareTo(b.driverName ?? '\uffff') : 0;
      return c != 0 ? c : byName(a, b);
    });
    return l;
  }

  Future<void> _pdf() async {
    final list = _shown;
    if (list.isEmpty) return;
    setState(() => _busy = true);
    try {
      final now = DateTime.now();
      final bytes = await HubPdf.build(
        heading: 'لیستی شۆفێر و کۆدی ئۆتۆمبێل',
        period: '${now.day}/${now.month}/${now.year}',
        kpis: [
          HubPdfKpi('ئۆتۆمبێل', '${list.length}'),
          HubPdfKpi('بە شۆفێر', '${list.where(_has).length}'),
          HubPdfKpi('بێ شۆفێر', '${list.where((v) => !_has(v)).length}'),
        ],
        tables: [
          HubPdfTable('شۆفێر و ئۆتۆمبێلەکەی', ['ژ', 'شۆفێر', 'مۆبایل', 'ئۆتۆمبێل', 'تابلۆ', 'کۆد'], [
            for (var i = 0; i < list.length; i++)
              [
                '${i + 1}',
                list[i].driverName ?? '—',
                list[i].driverPhone ?? '',
                list[i].name,
                list[i].plate ?? '',
                vehicleCode(list[i].id),
              ],
          ]),
        ],
      );
      await exportFile(bytes, 'shofer_w_kodi_sayara.pdf', mime: 'application/pdf');
    } catch (e) {
      debugPrint('⚠️ drivers pdf: $e');
      if (mounted) attSnack(context, 'PDF دروست نەکرا', ok: false);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final all = (_all ?? const <VehicleInfo>[]).where((v) => v.active).toList();
    final withD = all.where(_has).length;
    final shown = _shown;
    Widget stat(String key, IconData icon, String label, int n, Color c, _DFilter f) => ProStat(
          inkKey: Key('vd-$key'),
          icon: icon,
          label: label,
          value: '$n',
          color: c,
          quiet: n == 0,
          selected: _filter == f,
          onTap: () => setState(() => _filter = _filter == f ? _DFilter.all : f),
        );
    final search = TextField(
      key: const Key('vd-search'),
      onChanged: (v) => setState(() => _q = v.trim()),
      decoration: const InputDecoration(prefixIcon: Icon(Icons.search_rounded), hintText: 'گەڕان: شۆفێر، کۆد، مۆبایل، تابلۆ…'),
    );
    final sort = SegmentedButton<bool>(
      key: const Key('vd-sort'),
      showSelectedIcon: false,
      segments: const [
        ButtonSegment(value: false, icon: Icon(Icons.tag_rounded), label: Text('ژمارە', maxLines: 1)),
        ButtonSegment(value: true, icon: Icon(Icons.sort_by_alpha_rounded), label: Text('شۆفێر', maxLines: 1)),
      ],
      selected: {_byDriver},
      onSelectionChanged: (x) => setState(() => _byDriver = x.first),
    );
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        backgroundColor: AppColors.paper,
        appBar: AppBar(
          title: const Text('شۆفێر و کۆدی ئۆتۆمبێل'),
          actions: [
            IconButton(
              key: const Key('vd-pdf'),
              tooltip: 'PDF',
              onPressed: _busy || shown.isEmpty ? null : _pdf,
              icon: _busy
                  ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                  : const Icon(Icons.picture_as_pdf_rounded),
            ),
          ],
        ),
        body: _error
            ? attErrorView('بار نەکرا', _load)
            : _all == null
                ? const Center(child: CircularProgressIndicator())
                : RefreshIndicator(
                    onRefresh: _load,
                    child: ProPage(children: [
                      ProGrid(minWidth: 110, maxCols: 3, minCols: MediaQuery.textScalerOf(context).scale(1) > 1.4 ? 1 : 3, children: [
                        stat('all', Icons.local_shipping_rounded, 'ئۆتۆمبێل', all.length, AppColors.brand, _DFilter.all),
                        stat('with', Icons.badge_rounded, 'بە شۆفێر', withD, AppColors.present, _DFilter.withDriver),
                        stat('no', Icons.person_off_rounded, 'بێ شۆفێر', all.length - withD, AppColors.hiVisText, _DFilter.noDriver),
                      ]),
                      const SizedBox(height: 12),
                      LayoutBuilder(
                        builder: (_, c) => c.maxWidth >= 700
                            ? Row(children: [Expanded(child: search), const SizedBox(width: 12), sort])
                            : Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [search, const SizedBox(height: 10), sort]),
                      ),
                      const SizedBox(height: 14),
                      if (shown.isEmpty)
                        attEmptyView(Icons.search_off_rounded, 'هیچ ئەنجامێک نییە')
                      else
                        ProGrid(minWidth: 320, maxCols: 3, children: [for (final v in shown) _card(v)]),
                    ]),
                  ),
      ),
    );
  }

  Widget _card(VehicleInfo v) {
    final has = _has(v);
    final code = vehicleCode(v.id);
    final number = ProVehicleBadge.isNumber(v.name);
    final bigText = MediaQuery.textScalerOf(context).scale(1) > 1.4;
    final sub = [if (!number) v.name, if ((v.driverPhone ?? '').isNotEmpty) v.driverPhone!];
    final chip = Tooltip(
      message: 'کۆپی کۆد',
      child: Material(
        color: AppColors.mint,
        borderRadius: BorderRadius.circular(AppRadius.md),
        child: InkWell(
          key: Key('vd-copy-${v.id}'),
          borderRadius: BorderRadius.circular(AppRadius.md),
          onTap: () async {
            await Clipboard.setData(ClipboardData(text: code));
            if (mounted) attSnack(context, '$code کۆپی کرا');
          },
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              Text(code,
                  textDirection: TextDirection.ltr,
                  style: TextStyle(fontWeight: FontWeight.w900, letterSpacing: .4, fontSize: AppText.md, color: AppColors.deepText)),
              const SizedBox(width: 7),
              Icon(Icons.copy_rounded, size: 15, color: AppColors.deepText),
            ]),
          ),
        ),
      ),
    );
    return ProCard(
      key: Key('vd-row-${v.id}'),
      radius: AppRadius.lg,
      border: has ? null : AppColors.hiVisText.withValues(alpha: .35),
      padding: const EdgeInsets.fromLTRB(10, 10, 12, 10),
      onTap: () => showVehicleQr(context, Vehicle(id: v.id, name: v.name, plate: v.plate)),
      child: Row(children: [
        ProVehicleBadge(v.name),
        const SizedBox(width: 12),
        Expanded(
          child: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(has ? v.driverName! : 'شۆفێر دیاری نەکراوە',
                maxLines: bigText ? 2 : 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontWeight: FontWeight.w900, height: 1.4, color: has ? AppColors.ink : AppColors.fg(AppColors.hiVisText))),
            if (sub.isNotEmpty || (v.plate?.isNotEmpty ?? false))
              // شوێنی تەسک: تابلۆکە دەچێتە دێڕی خوارەوە، ژمارەی مۆبایل نابڕدرێت
              Wrap(spacing: 8, runSpacing: 2, crossAxisAlignment: WrapCrossAlignment.center, children: [
                if (sub.isNotEmpty)
                  Text(sub.join(' • '),
                      maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: AppText.sm, color: AppColors.muted)),
                if (v.plate?.isNotEmpty ?? false) ProPlate(v.plate!),
              ]),
            // دەقی گەورە: کۆدەکە لە ژێر ناو، بۆ ئەوەی زانیارییەکان جێیان ببێتەوە
            if (bigText) Padding(padding: const EdgeInsets.only(top: 6), child: chip),
          ]),
        ),
        if (!bigText) ...[const SizedBox(width: 8), chip],
      ]),
    );
  }
}
