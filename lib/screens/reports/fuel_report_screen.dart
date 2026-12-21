// lib/screens/reports/fuel_report_screen.dart
//
// ⛽ ڕاپۆرتی گاز: هەفتە/مانگ/ساڵ، بەراورد بە ماوەی پێشوو، پێویستی مانگانە،
// ڕۆژ بە ڕۆژ، هەر ئۆتۆمبێلێک و هەر شۆفێرێک، ئەوانەی زیاتریان بردووە و ئەوانەی هیچیان نەبردووە، و PDF.
import 'package:flutter/material.dart';

import '../../services/file_export.dart';
import '../../services/hub_pdf.dart';
import '../../services/ops_reports.dart';
import '../../services/store_report.dart' show ReportRange, ReportSpan;
import '../../services/store_service.dart';
import '../../theme.dart';
import '../attendance_widgets.dart';
import '../store/store_screen.dart' show StoreHistoryPage;
import 'report_kit.dart';

enum _Tab { vehicles, drivers, over, idle }

class FuelReportScreen extends StatefulWidget {
  const FuelReportScreen({super.key, this.initial});
  final ReportRange? initial;

  @override
  State<FuelReportScreen> createState() => _FuelReportScreenState();
}

class _FuelReportScreenState extends State<FuelReportScreen> {
  late ReportRange _range =
      widget.initial ?? ReportRange.of(ReportSpan.month, DateTime.now());
  FuelReport? _r;
  Object? _error;
  _Tab _tab = _Tab.vehicles;
  final _q = TextEditingController();
  int _seq = 0;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _q.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final my = ++_seq;
    setState(() => _error = null);
    try {
      final r = await FuelReport.loader(_range);
      if (!mounted || my != _seq) return;
      setState(() => _r = r);
    } catch (e) {
      if (mounted && my == _seq) setState(() => _error = e);
    }
  }

  void _go(ReportRange r) {
    setState(() {
      _range = r;
      _r = null;
    });
    _load();
  }

  String _l(num v) => '${storeQty(v)} لیتر';

  Future<void> _pdf() async {
    final r = _r;
    if (r == null) return;
    try {
      final p100 = r.per100;
      final bytes = await HubPdf.build(
        heading: 'ڕاپۆرتی گاز',
        period: _range.label,
        kpis: [
          HubPdfKpi(
            'کۆی گاز',
            _l(r.liters),
            reportDelta(r.liters, r.prevLiters, _range.prevLabel).text,
          ),
          HubPdfKpi('جار', '${r.fills}', '${r.vehicleCount} ئۆتۆمبێل'),
          if (r.cost > 0) HubPdfKpi('تێچوو', '${storeQty(r.cost)} د.'),
          if (r.km > 0)
            HubPdfKpi(
              'کیلۆمەتر',
              storeQty(r.km.round()),
              p100 == null ? '' : '${p100.toStringAsFixed(1)} لیتر / 100 کم',
            ),
          if (r.withQuota > 0)
            HubPdfKpi(
              'پێویستی ماوەکە',
              _l(r.need.round()),
              '${r.withQuota} ئۆتۆمبێل',
            ),
        ],
        attention: [
          for (final v in r.over)
            '${v.name}: ${_l(v.liters)} بردووە، پێویستی ${_l(r.needOf(v)!.round())}ە (${_l((v.liters - r.needOf(v)!).round())} زیاتر)',
          if (r.idle.isNotEmpty)
            '${r.idle.length} ئۆتۆمبێل لەم ماوەیەدا هیچ گازێکیان نەبردووە: ${r.idle.map((v) => v.name).join('، ')}',
        ],
        tables: [
          HubPdfTable(
            'گاز بەپێی ئۆتۆمبێل',
            const [
              'ئۆتۆمبێل',
              'شۆفێر',
              'لیتر',
              'جار',
              'کم',
              'لیتر/100کم',
              'پێویست',
              'جیاوازی',
            ],
            [
              for (final v in r.vehicles)
                if (v.liters > 0 || v.quota != null)
                  [
                    v.label,
                    v.driver ?? '—',
                    storeQty(v.liters),
                    '${v.fills}',
                    v.km > 0 ? storeQty(v.km.round()) : '—',
                    v.per100 == null ? '—' : v.per100!.toStringAsFixed(1),
                    r.needOf(v) == null ? '—' : storeQty(r.needOf(v)!.round()),
                    r.needOf(v) == null
                        ? '—'
                        : (v.liters > r.needOf(v)!
                              ? '${storeQty((v.liters - r.needOf(v)!).round())} زیاتر'
                              : 'ماوە ${storeQty((r.needOf(v)! - v.liters).round())}'),
                  ],
            ],
          ),
          HubPdfTable(
            'گاز بەپێی شۆفێر',
            const ['شۆفێر', 'ئۆتۆمبێل', 'لیتر', 'جار'],
            [
              for (final d in r.drivers)
                [
                  d.name,
                  d.vehicles.join('، '),
                  storeQty(d.liters),
                  '${d.fills}',
                ],
            ],
          ),
        ],
      );
      await exportFile(
        bytes,
        'ڕاپۆرتی-گاز-${ReportRange.iso(_range.from)}.pdf',
        mime: 'application/pdf',
        subject: 'ڕاپۆرتی گاز',
      );
    } catch (e) {
      if (mounted) {
        attSnack(context, friendlyError(e, 'PDF دروست نەکرا'), ok: false);
      }
    }
  }

  @override
  Widget build(BuildContext context) => Directionality(
    textDirection: TextDirection.rtl,
    child: Scaffold(
      backgroundColor: AppColors.wash,
      appBar: AppBar(
        backgroundColor: AppColors.brandDeep,
        foregroundColor: Colors.white,
        surfaceTintColor: Colors.transparent,
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'ڕاپۆرتی گاز',
              style: TextStyle(fontWeight: FontWeight.w900),
            ),
            Text(
              'هەر ئۆتۆمبێل و شۆفێرێک چەندی بردووە',
              style: TextStyle(
                color: Colors.white.withValues(alpha: .65),
                fontSize: AppText.sm,
              ),
            ),
          ],
        ),
        actions: [
          IconButton(
            key: const Key('fuel-pdf'),
            tooltip: 'PDF',
            onPressed: _r == null ? null : _pdf,
            icon: const Icon(Icons.picture_as_pdf_rounded),
          ),
          IconButton(
            tooltip: 'نوێکردنەوە',
            onPressed: _load,
            icon: const Icon(Icons.refresh_rounded),
          ),
        ],
      ),
      body: Column(
        children: [
          ReportPeriodBar(range: _range, onChange: _go),
          Expanded(child: _body()),
        ],
      ),
    ),
  );

  Widget _body() {
    final r = _r;
    if (r == null && _error != null) {
      return attErrorView(friendlyError(_error!, 'نەتوانرا بار بکرێت'), _load);
    }
    if (r == null) return const Center(child: CircularProgressIndicator());
    return ReportLayout(
      onRefresh: _load,
      left: [
        _hero(r),
        if (r.withQuota > 0) _quota(r),
        ReportCard(
          key: const Key('fuel-chart'),
          title: _range.span == ReportSpan.year
              ? 'گاز مانگ بە مانگ'
              : 'گاز ڕۆژ بە ڕۆژ',
          icon: Icons.bar_chart_rounded,
          child: ReportBars(
            range: _range,
            unit: 'لیتر',
            color: AppColors.fuel,
            points: [for (final s in r.series) ReportPoint(s.d, s.liters)],
          ),
        ),
      ],
      right: [_lists(r)],
    );
  }

  Widget _hero(FuelReport r) {
    final p100 = r.per100;
    return ReportHero(
      key: const Key('fuel-hero'),
      label: 'گازی دراو بە ئۆتۆمبێلەکان',
      value: storeQty(r.liters),
      unit: 'لیتر',
      delta: reportDelta(r.liters, r.prevLiters, _range.prevLabel),
      minis: [
        (Icons.local_gas_station_rounded, '${r.fills}', 'جار'),
        (Icons.local_shipping_rounded, '${r.vehicleCount}', 'ئۆتۆمبێل'),
        (
          Icons.speed_rounded,
          r.km > 0 ? storeQty(r.km.round()) : '—',
          'کیلۆمەتر',
        ),
        (
          Icons.eco_rounded,
          p100 == null ? '—' : p100.toStringAsFixed(1),
          'لیتر/١٠٠کم',
        ),
      ],
      note: r.cost > 0
          ? 'تێچوو: ${storeQty(r.cost)} دینار • ${reportDelta(r.cost, r.prevCost, _range.prevLabel).text}'
          : null,
    );
  }

  Widget _quota(FuelReport r) {
    final need = r.need;
    final given = r.vehicles
        .where((v) => v.quota != null)
        .fold<num>(0, (a, v) => a + v.liters);
    final over = r.over;
    final c = given > need ? attRed : AppColors.present;
    return ReportCard(
      key: const Key('fuel-quota-card'),
      title: 'بەراورد بە گازی پێویست',
      icon: Icons.tune_rounded,
      trailing: Text(
        '${r.withQuota} ئۆتۆمبێل',
        style: TextStyle(color: AppColors.muted, fontSize: AppText.sm),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  'دراو ${_l(given)} لە ${_l(need.round())}',
                  style: const TextStyle(fontWeight: FontWeight.w800),
                ),
              ),
              Text(
                given > need
                    ? '${_l((given - need).round())} زیاتر'
                    : 'ماوە ${_l((need - given).round())}',
                style: TextStyle(fontWeight: FontWeight.w900, color: c),
              ),
            ],
          ),
          const SizedBox(height: 8),
          ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: LinearProgressIndicator(
              minHeight: 8,
              value: need <= 0 ? 1 : (given / need).clamp(0, 1).toDouble(),
              backgroundColor: AppColors.wash,
              color: c,
            ),
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              _pill(
                over.isEmpty
                    ? 'هیچ ئۆتۆمبێلێک زیاتری نەبردووە'
                    : '${over.length} ئۆتۆمبێل زیاتری بردووە',
                over.isEmpty ? AppColors.present : attRed,
                onTap: over.isEmpty
                    ? null
                    : () => setState(() => _tab = _Tab.over),
              ),
              if (r.idle.isNotEmpty)
                _pill(
                  '${r.idle.length} ئۆتۆمبێل هیچی نەبردووە',
                  AppColors.muted,
                  onTap: () => setState(() => _tab = _Tab.idle),
                ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _pill(String t, Color c, {VoidCallback? onTap}) => Material(
    color: c.withValues(alpha: .1),
    borderRadius: BorderRadius.circular(AppRadius.sm),
    child: InkWell(
      borderRadius: BorderRadius.circular(AppRadius.sm),
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        child: Text(
          t,
          style: TextStyle(
            fontWeight: FontWeight.w800,
            fontSize: AppText.sm,
            color: c,
          ),
        ),
      ),
    ),
  );

  bool _hit(String s) {
    final q = _q.text.trim().toLowerCase();
    return q.isEmpty || s.toLowerCase().contains(q);
  }

  Widget _lists(FuelReport r) {
    final used = [
      for (final v in r.vehicles)
        if (v.liters > 0) v,
    ];
    final tabs = [
      (_Tab.vehicles, 'ئۆتۆمبێل', Icons.local_shipping_rounded, used.length),
      (_Tab.drivers, 'شۆفێر', Icons.badge_rounded, r.drivers.length),
      (
        _Tab.over,
        'زیاتر لە پێویست',
        Icons.warning_amber_rounded,
        r.over.length,
      ),
      (
        _Tab.idle,
        'گازی نەبردووە',
        Icons.do_not_disturb_on_outlined,
        r.idle.length,
      ),
    ];
    final maxL = r.vehicles.fold<num>(0, (a, v) => v.liters > a ? v.liters : a);
    Widget vehicle(int i, FuelVehicleRow v) {
      final need = r.needOf(v);
      final p100 = v.per100;
      return ReportRank(
        key: Key('fuel-vehicle-${v.id}'),
        rank: i + 1,
        title: v.label,
        sub: [
          v.driver ?? 'شۆفێر نییە',
          if (v.fills > 0) '${v.fills} جار',
          if (v.km > 0) '${storeQty(v.km.round())} کم',
          if (p100 != null) '${p100.toStringAsFixed(1)} لیتر/١٠٠کم',
        ].join(' • '),
        value: _l(v.liters),
        share: maxL <= 0 ? 0 : (v.liters / maxL).toDouble(),
        color: need != null && v.liters > need ? attRed : AppColors.fuel,
        chips: [
          if (need != null)
            ('پێویست ${storeQty(need.round())}', AppColors.brand),
          if (need != null && v.liters > need)
            ('${storeQty((v.liters - need).round())} زیاتر', attRed),
          if (need != null && v.liters <= need)
            ('ماوە ${storeQty((need - v.liters).round())}', AppColors.present),
        ],
        onTap: () => Navigator.of(context).push(
          MaterialPageRoute(
            builder: (_) => StoreHistoryPage(
              title: v.label,
              loader: () => StoreService.history(vehicle: v.id),
            ),
          ),
        ),
      );
    }

    final Widget list = switch (_tab) {
      _Tab.vehicles => _rows(
        [
          for (final v in used)
            if (_hit('${v.label} ${v.driver ?? ''}')) v,
        ],
        vehicle,
        'لەم ماوەیەدا هیچ گازێک نەدراوە',
      ),
      _Tab.over => _rows(
        [
          for (final v in r.over)
            if (_hit('${v.label} ${v.driver ?? ''}')) v,
        ],
        vehicle,
        r.withQuota == 0
            ? 'هێشتا گازی پێویستی مانگانە دیاری نەکراوە'
            : 'هیچ ئۆتۆمبێلێک زیاتری نەبردووە 👍',
      ),
      _Tab.idle => _rows(
        [
          for (final v in r.idle)
            if (_hit('${v.label} ${v.driver ?? ''}')) v,
        ],
        vehicle,
        'هەموو ئۆتۆمبێلەکان گازیان بردووە',
      ),
      _Tab.drivers => _rows(
        [
          for (final d in r.drivers)
            if (_hit('${d.name} ${d.vehicles.join(' ')}')) d,
        ],
        (i, FuelDriverRow d) => ReportRank(
          key: Key('fuel-driver-${d.id}'),
          rank: i + 1,
          title: d.name,
          sub: [
            if (d.vehicles.isNotEmpty) d.vehicles.join('، '),
            '${d.fills} جار',
          ].join(' • '),
          value: _l(d.liters),
          share: r.drivers.isEmpty || r.drivers.first.liters <= 0
              ? 0
              : (d.liters / r.drivers.first.liters).toDouble(),
          color: AppColors.fuel,
        ),
        'هیچ شۆفێرێک گازی وەرنەگرتووە',
      ),
    };
    return ReportCard(
      key: const Key('fuel-lists'),
      title: 'وردەکاری',
      icon: Icons.list_alt_rounded,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ReportTabs<_Tab>(
            tabs: tabs,
            value: _tab,
            onChanged: (t) => setState(() => _tab = t),
          ),
          const SizedBox(height: 10),
          TextField(
            key: const Key('fuel-search'),
            controller: _q,
            onChanged: (_) => setState(() {}),
            decoration: InputDecoration(
              isDense: true,
              hintText: 'گەڕان: کۆدی ئۆتۆمبێل یان ناوی شۆفێر',
              prefixIcon: const Icon(Icons.search_rounded),
              filled: true,
              fillColor: AppColors.wash,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(AppRadius.lg),
                borderSide: BorderSide.none,
              ),
            ),
          ),
          const SizedBox(height: 10),
          list,
        ],
      ),
    );
  }

  Widget _rows<T>(List<T> items, Widget Function(int, T) row, String empty) =>
      items.isEmpty
      ? ReportEmpty(empty)
      : Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [for (var i = 0; i < items.length; i++) row(i, items[i])],
        );
}
