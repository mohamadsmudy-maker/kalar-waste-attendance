// lib/screens/admin/vehicle_drivers_screen.dart
//
// 👥 لیستی شۆفێر و کۆدی ئۆتۆمبێلەکەی: ناو، کۆد (KV-0030)، تابلۆ، مۆبایل. گەڕان، فلتەر، کۆپی و PDF.
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../services/file_export.dart';
import '../../services/hub_pdf.dart';
import '../../services/ops_service.dart';
import '../../theme.dart';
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
    l.sort((a, b) => (a.driverName ?? '\uffff').compareTo(b.driverName ?? '\uffff'));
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
        period: '${now.year}/${now.month}/${now.day}',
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
    Widget kpi(String key, IconData icon, String label, int n, Color c, _DFilter f) => Expanded(
          child: Material(
            color: _filter == f ? c.withValues(alpha: .12) : AppColors.surface,
            borderRadius: BorderRadius.circular(AppRadius.lg),
            child: InkWell(
              key: Key('vd-$key'),
              borderRadius: BorderRadius.circular(AppRadius.lg),
              onTap: () => setState(() => _filter = _filter == f ? _DFilter.all : f),
              child: Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(AppRadius.lg),
                  border: Border.all(color: _filter == f ? c : AppColors.line, width: _filter == f ? 1.4 : 1),
                ),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Icon(icon, color: c, size: 20),
                  const SizedBox(height: 4),
                  Text('$n', style: TextStyle(fontSize: AppText.xl, fontWeight: FontWeight.w900, color: c)),
                  Text(label, style: TextStyle(fontSize: AppText.xs, color: AppColors.muted)),
                ]),
              ),
            ),
          ),
        );
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('شۆفێر و کۆدی ئۆتۆمبێل', style: TextStyle(fontWeight: FontWeight.w900)),
          actions: [
            IconButton(
              key: const Key('vd-pdf'),
              tooltip: 'PDF',
              onPressed: _busy || shown.isEmpty ? null : _pdf,
              icon: _busy
                  ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2))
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
                    child: ListView(
                      padding: const EdgeInsets.fromLTRB(14, 12, 14, 40),
                      children: [
                        Center(
                          child: ConstrainedBox(
                            constraints: const BoxConstraints(maxWidth: 900),
                            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                              Row(children: [
                                kpi('all', Icons.local_shipping_rounded, 'ئۆتۆمبێل', all.length, AppColors.brand, _DFilter.all),
                                const SizedBox(width: 8),
                                kpi('with', Icons.badge_rounded, 'بە شۆفێر', withD, attBlue, _DFilter.withDriver),
                                const SizedBox(width: 8),
                                kpi('no', Icons.person_off_rounded, 'بێ شۆفێر', all.length - withD, AppColors.hiVis, _DFilter.noDriver),
                              ]),
                              const SizedBox(height: 10),
                              TextField(
                                key: const Key('vd-search'),
                                onChanged: (v) => setState(() => _q = v.trim()),
                                decoration: InputDecoration(
                                  isDense: true,
                                  filled: true,
                                  fillColor: AppColors.surface,
                                  prefixIcon: const Icon(Icons.search_rounded),
                                  hintText: 'گەڕان: شۆفێر، کۆد، مۆبایل، تابلۆ…',
                                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(AppRadius.lg), borderSide: BorderSide.none),
                                ),
                              ),
                              const SizedBox(height: 10),
                              if (shown.isEmpty)
                                attEmptyView(Icons.search_off_rounded, 'هیچ ئەنجامێک نییە')
                              else
                                for (final v in shown) _row(v),
                            ]),
                          ),
                        ),
                      ],
                    ),
                  ),
      ),
    );
  }

  Widget _row(VehicleInfo v) {
    final has = _has(v);
    final code = vehicleCode(v.id);
    final bigText = MediaQuery.textScalerOf(context).scale(1) > 1.4;
    final chip = Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(color: AppColors.mint, borderRadius: BorderRadius.circular(AppRadius.xl)),
      child: Text(code,
          textDirection: TextDirection.ltr, style: TextStyle(fontWeight: FontWeight.w900, letterSpacing: .5, color: AppColors.brand)),
    );
    return Container(
      key: Key('vd-row-${v.id}'),
      margin: const EdgeInsets.only(bottom: 8),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(AppRadius.lg),
        border: Border.all(color: has ? AppColors.line : AppColors.hiVis.withValues(alpha: .5)),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(AppRadius.lg),
        onTap: () => showVehicleQr(context, Vehicle(id: v.id, name: v.name, plate: v.plate)),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 10, 6, 10),
          child: Row(children: [
            Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(
                color: has ? AppColors.mint : AppColors.hiVis.withValues(alpha: .12),
                borderRadius: BorderRadius.circular(AppRadius.md),
              ),
              child: Icon(has ? Icons.person_rounded : Icons.person_off_rounded, color: has ? AppColors.brand : AppColors.hiVisText),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(has ? v.driverName! : 'شۆفێر دیاری نەکراوە',
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontWeight: FontWeight.w900, fontSize: AppText.lg, color: has ? AppColors.ink : AppColors.muted)),
                const SizedBox(height: 2),
                Text([v.name, if (v.plate?.isNotEmpty ?? false) v.plate!].join(' • '),
                    maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: AppText.sm, color: AppColors.muted)),
                if ((v.driverPhone ?? '').isNotEmpty)
                  Text(v.driverPhone!, textDirection: TextDirection.ltr, style: TextStyle(fontSize: AppText.sm, color: AppColors.muted)),
                // دەقی گەورە: کۆدەکە لە ژێر ناو، بۆ ئەوەی زانیارییەکان جێیان ببێتەوە
                if (bigText) Padding(padding: const EdgeInsets.only(top: 6), child: chip),
              ]),
            ),
            if (!bigText) chip,
            IconButton(
              tooltip: 'کۆپی کۆد',
              icon: Icon(Icons.copy_rounded, size: 20, color: AppColors.muted),
              onPressed: () async {
                await Clipboard.setData(ClipboardData(text: code));
                if (mounted) attSnack(context, '$code کۆپی کرا');
              },
            ),
          ]),
        ),
      ),
    );
  }
}
