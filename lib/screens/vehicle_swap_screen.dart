// lib/screens/vehicle_swap_screen.dart
//
// 🔄 گۆڕینی ئۆتۆمبێل
//   • شۆفێر: «ئۆتۆمبێلەکەم لەکار کەوتووە» ← ئۆتۆمبێلێکی تر هەڵدەبژێرێت (ناو، کۆد یان QR) و کاتی دەرچوون
//   • چاودێری تیمەکەی / سەرپەرشتیار: پەسەند یان ڕەت دەکاتەوە، یان خۆی بۆ شۆفێرێک تۆماری دەکات
import '../widgets/att_alert.dart';
import 'package:flutter/material.dart';

import '../services/vehicle_swap_service.dart';
import '../services/workshop_service.dart' show vehicleIdFromQr;
import '../theme.dart';
import '../widgets/pro_frame.dart';
import 'attendance_widgets.dart';
import 'qr_scan_screen.dart';
import '../widgets/app_sheet.dart';
import '../widgets/refresh_bus.dart';

const _swapPurple = Color(0xFF4B3F8F);
const _swapAmber = Color(0xFFC98A0B);

/// بۆ تاقیکردنەوە و وێنە دەگۆڕدرێن
class SwapApi {
  SwapApi._();

  static Future<List<VehicleSwap>> Function({DateTime? date, int days}) list = VehicleSwapService.list;
  static Future<List<SwapVehicleOption>> Function() options = VehicleSwapService.options;
  static Future<void> Function({required int toVehicle, String? startAt, String reason, String? note}) request =
      VehicleSwapService.request;
  static Future<void> Function({required int driverId, required int toVehicle, String? startAt, String reason, String? note})
      record = VehicleSwapService.record;
  static Future<String> Function(int id, bool ok, {String? note}) decide = VehicleSwapService.decide;
  static Future<String> Function(int id) cancel = VehicleSwapService.cancel;

  /// «ئەمڕۆ» (بۆ تاقیکردنەوە دەگۆڕدرێت)
  static DateTime Function() today = () {
    final n = DateTime.now().toUtc().add(const Duration(hours: 3));
    return DateTime(n.year, n.month, n.day);
  };
}

Color swapStatusColor(String s) => switch (s) {
      'approved' => AppColors.present,
      'rejected' => AppColors.absent,
      'cancelled' => AppColors.muted,
      _ => _swapAmber,
    };

IconData swapStatusIcon(String s) => switch (s) {
      'approved' => Icons.check_circle_rounded,
      'rejected' => Icons.cancel_rounded,
      'cancelled' => Icons.remove_circle_outline_rounded,
      _ => Icons.hourglass_top_rounded,
    };

/// هەڵوەشاندنەوە بە یەک دەست‌لێدان نەبێت
Future<bool> _confirmCancel(BuildContext context) =>
    attConfirm(context, title: 'داوای گۆڕینی ئۆتۆمبێل هەڵبوەشێنرێتەوە؟', action: 'هەڵوەشاندنەوە');

String _swapError(Object e) {
  final m = '$e';
  if (m.contains('same vehicle')) return 'ئەمە ئۆتۆمبێلی خۆتە — ئۆتۆمبێلێکی تر هەڵبژێرە';
  if (m.contains('no vehicle')) return 'هیچ ئۆتۆمبێلێک بە ناوی تۆوە نییە — پەیوەندی بە سەرپەرشتیار بکە';
  if (m.contains('vehicle not found')) return 'ئەو ئۆتۆمبێلە نەدۆزرایەوە یان ناچالاکە';
  if (m.contains('forbidden')) return 'ڕێگەت پێنەدراوە';
  return friendlyError(e, 'نەنێردرا — ئینتەرنێت بپشکنە');
}

/// ڕیزی «لە ئۆتۆمبێلی A بۆ ئۆتۆمبێلی B»
class SwapRoute extends StatelessWidget {
  const SwapRoute({super.key, this.from, required this.to, this.dark = false});

  final String? from;
  final String to;
  final bool dark;

  @override
  Widget build(BuildContext context) {
    Widget pill(String label, String text, Color bg, Color fg, IconData icon) => Expanded(
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
            decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(AppRadius.lg)),
            child: Row(children: [
              Icon(icon, size: 18, color: fg),
              const SizedBox(width: 6),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(label, style: TextStyle(fontSize: AppText.xs, color: fg.withValues(alpha: .75), fontWeight: FontWeight.w700)),
                  Text(text,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: AppText.md, color: fg, fontWeight: FontWeight.w900)),
                ]),
              ),
            ]),
          ),
        );
    return Row(children: [
      pill('ئۆتۆمبێلی خۆی', from ?? 'ئۆتۆمبێلەکەی', dark ? Colors.white.withValues(alpha: .10) : const Color(0xFFFBEDEA),
          dark ? Colors.white : AppColors.absent, Icons.car_crash_rounded),
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: 6),
        child: Icon(Icons.arrow_forward_rounded, size: 20, color: dark ? AppColors.gold : AppColors.muted),
      ),
      pill('بەکاری دێنێت', to, dark ? AppColors.gold.withValues(alpha: .18) : const Color(0xFFE7F4EC),
          dark ? AppColors.goldSoft : AppColors.present, Icons.local_shipping_rounded),
    ]);
  }
}

// ═══════════════════════════════════════════════════════════════════
// 🚛 شۆفێر: کارتی ناو «ئۆتۆمبێلەکەم»
// ═══════════════════════════════════════════════════════════════════
class MySwapCard extends StatefulWidget {
  const MySwapCard({super.key, required this.vehicleId});

  final int vehicleId;

  @override
  State<MySwapCard> createState() => _MySwapCardState();
}

class _MySwapCardState extends State<MySwapCard> {
  VehicleSwap? _swap;
  bool _ready = false;
  bool _failed = false;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final l = await SwapApi.list();
      VehicleSwap? s;
      for (final x in l) {
        if (x.mine && x.status != 'cancelled') {
          s = x;
          break;
        }
      }
      if (mounted) {
        setState(() {
          _swap = s;
          _ready = true;
          _failed = false;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _ready = true;
          _failed = true;
        });
      }
    }
  }

  Future<void> _ask() async {
    final ok = await showSwapRequestSheet(context, excludeVehicle: widget.vehicleId);
    if (ok == true) {
      if (mounted) attSnack(context, 'نێردرا بۆ چاودێرەکەت ✅');
      await _load();
    }
  }

  Future<void> _cancel(VehicleSwap s) async {
    if (!await _confirmCancel(context) || !mounted) return;
    setState(() => _busy = true);
    try {
      final r = await SwapApi.cancel(s.id);
      if (mounted) attSnack(context, r == 'ok' ? 'هەڵوەشێنرایەوە' : 'هەڵنەوەشێنرایەوە. دووبارە هەوڵ بدە.', ok: r == 'ok');
    } catch (e) {
      if (mounted) attSnack(context, _swapError(e), ok: false);
    }
    if (mounted) setState(() => _busy = false);
    await _load();
  }

  @override
  Widget build(BuildContext context) {
    if (!_ready || _failed) return const SizedBox.shrink();
    final s = _swap;
    if (s == null || s.rejected) return _askCard(rejected: s);
    return _statusCard(s);
  }

  Widget _askCard({VehicleSwap? rejected}) => Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          if (rejected != null)
            Container(
              key: const Key('swap-mine-rejected'),
              margin: const EdgeInsets.only(bottom: 8),
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: AppColors.soft(Color(0xFFFBEDEA)),
                borderRadius: BorderRadius.circular(AppRadius.lg),
                border: Border.all(color: AppColors.absent.withValues(alpha: .25)),
              ),
              child: Row(children: [
                Icon(Icons.cancel_rounded, color: AppColors.absent),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'داواکەت بۆ ${rejected.toName} ڕەت کرایەوە'
                    '${rejected.decideNote == null ? '' : ': ${rejected.decideNote}'}',
                    style: const TextStyle(fontWeight: FontWeight.w800, fontSize: AppText.sm),
                  ),
                ),
              ]),
            ),
          Material(
            color: _swapPurple,
            borderRadius: BorderRadius.circular(AppRadius.xl),
            child: InkWell(
              key: const Key('swap-mine-open'),
              borderRadius: BorderRadius.circular(AppRadius.xl),
              onTap: _ask,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(14, 14, 10, 14),
                child: Row(children: [
                  Container(
                    width: 46,
                    height: 46,
                    decoration: BoxDecoration(color: AppColors.gold, borderRadius: BorderRadius.circular(AppRadius.lg)),
                    child: const Icon(Icons.car_crash_rounded, color: _swapPurple),
                  ),
                  const SizedBox(width: 12),
                  const Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text('ئۆتۆمبێلەکەم لەکار کەوتووە',
                          style: TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: AppText.lg)),
                      SizedBox(height: 2),
                      Text('ئۆتۆمبێلێکی تر بەکاربهێنە، چاودێرەکەت پەسەندی دەکات',
                          style: TextStyle(color: Colors.white70, fontSize: AppText.sm)),
                    ]),
                  ),
                  const Icon(Icons.chevron_right_rounded, color: Colors.white70),
                ]),
              ),
            ),
          ),
        ]),
      );

  Widget _statusCard(VehicleSwap s) {
    final col = swapStatusColor(s.status);
    return Container(
      key: const Key('swap-mine-status'),
      margin: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(AppRadius.xl),
        border: Border.all(color: col.withValues(alpha: .35), width: 1.5),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Container(
          color: col,
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          child: Row(children: [
            Icon(swapStatusIcon(s.status), color: Colors.white, size: 20),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                s.approved ? 'پەسەند کرا: ئەمڕۆ ${s.toName} بەکاردێنیت' : 'چاوەڕێی پەسەندکردنی چاودێرەکەتە',
                style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: AppText.md),
              ),
            ),
          ]),
        ),
        Padding(
          padding: const EdgeInsets.all(12),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            SwapRoute(from: s.fromName, to: s.toName),
            const SizedBox(height: 10),
            Wrap(spacing: 8, runSpacing: 6, children: [
              _chip(Icons.schedule_rounded, s.startAt == null ? 'کاتی ئاسایی' : 'دەرچوون: ${s.startAt}'),
              _chip(Icons.report_problem_rounded, s.reasonLabel),
              if (s.approved && s.decidedBy != null) _chip(Icons.verified_rounded, 'پەسەندی کرد: ${s.decidedBy}'),
            ]),
            if (s.pending) ...[
              const SizedBox(height: 10),
              Row(children: [
                Expanded(
                  child: OutlinedButton.icon(
                    key: const Key('swap-mine-cancel'),
                    style: OutlinedButton.styleFrom(foregroundColor: AppColors.absent, minimumSize: const Size.fromHeight(44)),
                    onPressed: _busy ? null : () => _cancel(s),
                    icon: const Icon(Icons.close_rounded),
                    label: const Text('هەڵوەشاندنەوە'),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: OutlinedButton.icon(
                    key: const Key('swap-mine-change'),
                    style: OutlinedButton.styleFrom(foregroundColor: _swapPurple, minimumSize: const Size.fromHeight(44)),
                    onPressed: _busy ? null : _ask,
                    icon: const Icon(Icons.edit_rounded),
                    label: const Text('گۆڕین'),
                  ),
                ),
              ]),
            ] else
              Align(
                alignment: AlignmentDirectional.centerEnd,
                child: TextButton.icon(
                  key: const Key('swap-mine-change'),
                  onPressed: _ask,
                  icon: const Icon(Icons.edit_rounded, size: 18),
                  label: const Text('ئۆتۆمبێلێکی تر'),
                ),
              ),
          ]),
        ),
      ]),
    );
  }
}

Widget _chip(IconData icon, String text, {Color? color}) => _chipC(icon, text, color ?? AppColors.muted);
Widget _chipC(IconData icon, String text, Color color) => Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
      decoration: BoxDecoration(color: AppColors.paper, borderRadius: BorderRadius.circular(AppRadius.md)),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        Icon(icon, size: 15, color: color),
        const SizedBox(width: 5),
        Flexible(
            child: Text(text,
                maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: AppText.sm, fontWeight: FontWeight.w800))),
      ]),
    );

// ═══════════════════════════════════════════════════════════════════
// 📝 پەنجەرەی داواکردن / تۆمارکردن
// ═══════════════════════════════════════════════════════════════════
/// [driverId] هەبێت ← چاودێر/سەرپەرشتیار بۆ شۆفێرێک تۆماری دەکات (یەکسەر پەسەندکراو)
Future<bool?> showSwapRequestSheet(BuildContext context, {int? excludeVehicle, int? driverId, String? driverName}) =>
    showAttSheet<bool>(
        context, (_) => SwapRequestSheet(excludeVehicle: excludeVehicle, driverId: driverId, driverName: driverName));

class SwapRequestSheet extends StatefulWidget {
  const SwapRequestSheet({super.key, this.excludeVehicle, this.driverId, this.driverName});

  final int? excludeVehicle;
  final int? driverId;
  final String? driverName;

  @override
  State<SwapRequestSheet> createState() => _SwapRequestSheetState();
}

class _SwapRequestSheetState extends State<SwapRequestSheet> {
  List<SwapVehicleOption>? _all;
  bool _error = false;
  String _reason = 'broken';
  String _q = '';
  int? _to;
  bool _later = false;
  TimeOfDay? _time;
  final _note = TextEditingController();
  bool _busy = false;

  bool get _onBehalf => widget.driverId != null;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() => _error = false);
    try {
      final l = await SwapApi.options();
      if (mounted) setState(() => _all = [for (final v in l) if (v.id != widget.excludeVehicle) v]);
    } catch (_) {
      if (mounted) setState(() => _error = true);
    }
  }

  Future<void> _scan() async {
    final raw = await Navigator.of(context).push<String>(MaterialPageRoute(
      builder: (_) => QrScanScreen(
        accept: (s) => vehicleIdFromQr(s) != null,
        title: 'سکانی ئۆتۆمبێل',
        hint: 'QR ـی سەر ئۆتۆمبێلەکە بخەرە ناو چوارگۆشەکە',
        wrongHint: 'ئەمە QR ـی ئۆتۆمبێل نییە',
      ),
    ));
    final id = raw == null ? null : vehicleIdFromQr(raw);
    if (id == null || !mounted) return;
    if (id == widget.excludeVehicle) {
      attSnack(context, 'ئەمە ئۆتۆمبێلی خۆتە — ئۆتۆمبێلێکی تر سکان بکە', ok: false);
    } else if (_all?.any((v) => v.id == id) ?? false) {
      setState(() {
        _to = id;
        _q = '';
      });
    } else {
      attSnack(context, 'ئەو ئۆتۆمبێلە نەدۆزرایەوە یان ناچالاکە', ok: false);
    }
  }

  Future<void> _pickTime() async {
    final t = await showTimePicker(
      context: context,
      initialTime: _time ?? const TimeOfDay(hour: 13, minute: 0),
      helpText: 'کاتی دەرچوون',
      builder: (ctx, child) => MediaQuery(
        data: MediaQuery.of(ctx).copyWith(alwaysUse24HourFormat: true),
        child: child!,
      ),
    );
    if (t != null && mounted) {
      setState(() {
        _time = t;
        _later = true;
      });
    }
  }

  String? get _timeStr =>
      !_later || _time == null ? null : '${_time!.hour.toString().padLeft(2, '0')}:${_time!.minute.toString().padLeft(2, '0')}';

  Future<void> _send() async {
    if (_to == null) return;
    setState(() => _busy = true);
    try {
      final note = _note.text.trim().isEmpty ? null : _note.text.trim();
      if (_onBehalf) {
        await SwapApi.record(driverId: widget.driverId!, toVehicle: _to!, startAt: _timeStr, reason: _reason, note: note);
      } else {
        await SwapApi.request(toVehicle: _to!, startAt: _timeStr, reason: _reason, note: note);
      }
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (mounted) {
        setState(() => _busy = false);
        attSnack(context, _swapError(e), ok: false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final all = _all;
    final shown = all == null ? const <SwapVehicleOption>[] : [for (final v in all) if (v.matches(_q)) v];
    SwapVehicleOption? picked;
    for (final v in all ?? const <SwapVehicleOption>[]) {
      if (v.id == _to) picked = v;
    }
    return AttSheetFrame(
      title: _onBehalf ? 'گۆڕینی ئۆتۆمبێل بۆ ${widget.driverName ?? 'شۆفێر'}' : 'ئۆتۆمبێلەکەم لەکار کەوتووە',
      subtitle: _onBehalf ? 'یەکسەر پەسەند دەکرێت' : 'چاودێرەکەت پەسەندی دەکات',
      accent: _swapPurple,
      icon: Icons.car_crash_rounded,
      button: attSheetButton(
        key: const Key('swap-send'),
        label: _to == null
            ? 'ئۆتۆمبێلێک هەڵبژێرە'
            : (_onBehalf ? 'تۆمارکردن' : 'ناردن بۆ چاودێر'),
        icon: _onBehalf ? Icons.check_rounded : Icons.send_rounded,
        color: _swapPurple,
        onPressed: _to == null || _busy || (_later && _time == null) ? null : _send,
      ),
      children: [
        AttSheetFrame.label('بۆچی؟'),
        Wrap(spacing: 8, runSpacing: 8, children: [
          for (final e in swapReasons.entries)
            ChoiceChip(
              key: Key('swap-reason-${e.key}'),
              label: Text(e.value),
              selected: _reason == e.key,
              onSelected: (_) => setState(() => _reason = e.key),
              selectedColor: _swapPurple.withValues(alpha: .14),
              labelStyle: TextStyle(fontWeight: FontWeight.w800, color: _reason == e.key ? _swapPurple : AppColors.ink),
            ),
        ]),
        AttSheetFrame.label(
          _onBehalf ? 'کام ئۆتۆمبێل بەکاردێنێت؟' : 'کام ئۆتۆمبێل بەکاردێنیت؟',
          trailing: TextButton.icon(
            key: const Key('swap-scan'),
            onPressed: all == null ? null : _scan,
            icon: const Icon(Icons.qr_code_scanner_rounded, size: 20),
            label: const Text('سکانی QR'),
          ),
        ),
        if (picked != null)
          _OptionTile(v: picked, selected: true, onTap: () => setState(() => _to = null))
        else ...[
          TextField(
            key: const Key('swap-search'),
            onChanged: (v) => setState(() => _q = v),
            decoration: InputDecoration(
              hintText: 'ناو، ژمارە یان کۆدی ئۆتۆمبێل (KV-0005)',
              prefixIcon: const Icon(Icons.search_rounded),
              isDense: true,
              filled: true,
              fillColor: AttSheetFrame.soft,
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(AppRadius.lg), borderSide: BorderSide.none),
            ),
          ),
          const SizedBox(height: 8),
          if (_error)
            attErrorView('ئۆتۆمبێلەکان بار نەکران', _load)
          else if (all == null)
            const Padding(padding: EdgeInsets.all(20), child: Center(child: CircularProgressIndicator()))
          else if (shown.isEmpty)
            Padding(
              padding: EdgeInsets.all(16),
              child: Text('هیچ ئۆتۆمبێلێک نەدۆزرایەوە', textAlign: TextAlign.center, style: TextStyle(color: AppColors.muted)),
            )
          else
            ConstrainedBox(
              constraints: const BoxConstraints(maxHeight: 300),
              child: ListView.separated(
                shrinkWrap: true,
                itemCount: shown.length,
                separatorBuilder: (_, _) => const SizedBox(height: 6),
                itemBuilder: (_, i) => _OptionTile(
                  v: shown[i],
                  selected: false,
                  onTap: () => setState(() => _to = shown[i].id),
                ),
              ),
            ),
        ],
        AttSheetFrame.label(_onBehalf ? 'کەی دەردەچێت؟' : 'کەی دەردەچیت؟'),
        Row(children: [
          Expanded(
            child: _TimeChoice(
              key: const Key('swap-time-now'),
              icon: Icons.bolt_rounded,
              title: 'ئێستا',
              sub: 'کاتی ئاسایی',
              selected: !_later,
              onTap: () => setState(() => _later = false),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: _TimeChoice(
              key: const Key('swap-time-later'),
              icon: Icons.schedule_rounded,
              title: _later && _time != null ? _timeStr! : 'کاتێکی تر',
              sub: 'بۆ نموونە دوای شەفتی بەیانی',
              selected: _later,
              onTap: _pickTime,
            ),
          ),
        ]),
        const SizedBox(height: 12),
        AttSheetFrame.info(
          'گەڕەکەکانی ${_onBehalf ? 'خۆی' : 'خۆت'} وەک خۆیان دەمێننەوە. کیلۆمەتری ئەمڕۆ دەچێتە سەر ئەو ئۆتۆمبێلەی بەکاری دێنێت',
          icon: Icons.route_rounded,
        ),
        const SizedBox(height: 10),
        TextField(
          key: const Key('swap-note'),
          controller: _note,
          maxLength: 300,
          minLines: 1,
          maxLines: 3,
          decoration: const InputDecoration(labelText: 'تێبینی (ئارەزوومەندانە)', hintText: 'بۆ نموونە: برێکی تێکچووە'),
        ),
      ],
    );
  }
}

class _OptionTile extends StatelessWidget {
  const _OptionTile({required this.v, required this.selected, required this.onTap});

  final SwapVehicleOption v;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Material(
        key: Key('swap-v-${v.id}'),
        color: selected ? _swapPurple.withValues(alpha: .08) : AppColors.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.lg),
          side: BorderSide(color: selected ? _swapPurple : AttSheetFrame.line, width: selected ? 1.6 : 1),
        ),
        child: InkWell(
          borderRadius: BorderRadius.circular(AppRadius.lg),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(10, 9, 10, 9),
            child: Row(children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(color: AppColors.asphalt, borderRadius: BorderRadius.circular(AppRadius.md)),
                child: const Icon(Icons.local_shipping_rounded, color: Colors.white, size: 20),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(v.label, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w900)),
                  Text(
                    [v.code, if (v.driver != null) 'شۆفێر: ${v.driver}'].join(' • '),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: AppText.sm, color: AppColors.muted),
                  ),
                ]),
              ),
              if (v.usedToday > 0)
                Container(
                  margin: const EdgeInsetsDirectional.only(start: 6),
                  padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                  decoration: BoxDecoration(color: AppColors.soft(Color(0xFFFFF3DA)), borderRadius: BorderRadius.circular(AppRadius.sm)),
                  child: const Text('ئەمڕۆ گیراوە', style: TextStyle(fontSize: AppText.xs, fontWeight: FontWeight.w800, color: _swapAmber)),
                ),
              const SizedBox(width: 6),
              Icon(selected ? Icons.check_circle_rounded : Icons.radio_button_unchecked_rounded,
                  color: selected ? _swapPurple : AppColors.outlineStrong),
            ]),
          ),
        ),
      );
}

class _TimeChoice extends StatelessWidget {
  const _TimeChoice({super.key, required this.icon, required this.title, required this.sub, required this.selected, required this.onTap});

  final IconData icon;
  final String title;
  final String sub;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Material(
        color: selected ? _swapPurple : AppColors.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.lg),
          side: BorderSide(color: selected ? _swapPurple : AttSheetFrame.line),
        ),
        child: InkWell(
          borderRadius: BorderRadius.circular(AppRadius.lg),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(10),
            child: Row(children: [
              Icon(icon, color: selected ? AppColors.gold : _swapPurple),
              const SizedBox(width: 8),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(title,
                      style: TextStyle(fontWeight: FontWeight.w900, fontSize: AppText.lg, color: selected ? Colors.white : AppColors.ink)),
                  Text(sub,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: AppText.xs, color: selected ? Colors.white70 : AppColors.muted)),
                ]),
              ),
            ]),
          ),
        ),
      );
}

// ═══════════════════════════════════════════════════════════════════
// 🛡️ چاودێر / سەرپەرشتیار: لیستی داواکان
// ═══════════════════════════════════════════════════════════════════
class VehicleSwapsScreen extends StatefulWidget {
  const VehicleSwapsScreen({super.key, this.embedded = false});

  /// لە ناو بەشی «داواکاری» ی پانێڵ: بێ شریتی سەرەوە
  final bool embedded;

  @override
  State<VehicleSwapsScreen> createState() => _VehicleSwapsScreenState();
}

enum _SwapFilter { pending, today, week, month }

class _VehicleSwapsScreenState extends State<VehicleSwapsScreen> with RefreshOn {
  @override
  void onRefreshAll() => _load();

  List<VehicleSwap>? _all;
  bool _error = false;
  _SwapFilter _f = _SwapFilter.pending;
  final _busy = <int>{};

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _error = false);
    try {
      final l = await SwapApi.list(days: 30);
      if (mounted) {
        setState(() {
          _all = l;
          if (_f == _SwapFilter.pending && !l.any((s) => s.pending)) _f = _SwapFilter.today;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _error = true);
    }
  }

  List<VehicleSwap> get _shown {
    final today = SwapApi.today();
    bool within(VehicleSwap s, int days) => !s.workDate.isBefore(today.subtract(Duration(days: days - 1)));
    return [
      for (final s in _all ?? const <VehicleSwap>[])
        if (switch (_f) {
          _SwapFilter.pending => s.pending,
          _SwapFilter.today => within(s, 1),
          _SwapFilter.week => within(s, 7),
          _SwapFilter.month => true,
        })
          s,
    ];
  }

  Future<void> _decide(VehicleSwap s, bool ok) async {
    String? note;
    if (!ok) {
      final c = TextEditingController();
      final go = await showDialog<bool>(
        context: context,
        builder: (ctx) => Directionality(
          textDirection: TextDirection.rtl,
          child: AttAlert(
            icon: const Icon(Icons.block_rounded),
            title: Text('ڕەتکردنەوەی داوای ${s.driver}'),
            content: TextField(
              key: const Key('swap-reject-note'),
              controller: c,
              maxLength: 300,
              decoration: const InputDecoration(labelText: 'هۆکار (ئارەزوومەندانە)', hintText: 'بۆ نموونە: ئۆتۆمبێلی تر بەکاربهێنە'),
            ),
            actions: [
              TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('پاشگەزبوونەوە')),
              FilledButton(
                key: const Key('swap-reject-go'),
                style: FilledButton.styleFrom(backgroundColor: AppColors.absent),
                onPressed: () => Navigator.pop(ctx, true),
                child: const Text('ڕەتکردنەوە'),
              ),
            ],
          ),
        ),
      );
      note = c.text.trim().isEmpty ? null : c.text.trim();
      if (go != true) return;
    }
    setState(() => _busy.add(s.id));
    try {
      final r = await SwapApi.decide(s.id, ok, note: note);
      if (mounted) {
        attSnack(context, r == 'ok' ? (ok ? 'پەسەند کرا ✅' : 'ڕەت کرایەوە') : (r == 'done' ? 'پێشتر بڕیاری لەسەر دراوە' : 'ڕێگەت پێنەدراوە'),
            ok: r == 'ok');
      }
    } catch (e) {
      if (mounted) attSnack(context, _swapError(e), ok: false);
    }
    if (mounted) setState(() => _busy.remove(s.id));
    await _load();
  }

  Future<void> _cancel(VehicleSwap s) async {
    if (!await _confirmCancel(context) || !mounted) return;
    setState(() => _busy.add(s.id));
    try {
      final r = await SwapApi.cancel(s.id);
      if (mounted) attSnack(context, r == 'ok' ? 'هەڵوەشێنرایەوە' : 'هەڵنەوەشێنرایەوە. دووبارە هەوڵ بدە.', ok: r == 'ok');
    } catch (e) {
      if (mounted) attSnack(context, _swapError(e), ok: false);
    }
    if (mounted) setState(() => _busy.remove(s.id));
    await _load();
  }

  Future<void> _record() async {
    final drivers = await showAttSheet<SwapVehicleOption>(context, (_) => const _DriverPicker());
    if (drivers == null || !mounted) return;
    final ok = await showSwapRequestSheet(context,
        excludeVehicle: drivers.id, driverId: drivers.driverId, driverName: drivers.driver);
    if (ok == true) {
      if (mounted) attSnack(context, 'تۆمار کرا ✅');
      await _load();
    }
  }

  @override
  Widget build(BuildContext context) {
    final all = _all;
    final pending = all?.where((s) => s.pending).length ?? 0;
    final shown = _shown;
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        backgroundColor: widget.embedded ? Colors.transparent : AppColors.paper,
        appBar: widget.embedded ? null : ProBar(
          title: const ProBarTitle('گۆڕینی ئۆتۆمبێل'),
          actions: [IconButton(tooltip: 'نوێکردنەوە', onPressed: _load, icon: const Icon(Icons.refresh_rounded))],
        ),
        floatingActionButton: FloatingActionButton.extended(
          key: const Key('swap-record'),
          heroTag: 'swap-record',
          onPressed: _record,
          icon: const Icon(Icons.add_rounded),
          label: const Text('تۆمارکردن بۆ شۆفێر', style: TextStyle(fontWeight: FontWeight.w900)),
        ),
        body: WideBody(maxWidth: 760, child: RefreshIndicator(
          onRefresh: _load,
          child: ListView(padding: const EdgeInsets.fromLTRB(14, 12, 14, 96), children: [
            Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 1100),
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  SizedBox(
                    height: 42,
                    child: ListView(scrollDirection: Axis.horizontal, children: [
                      for (final (f, label) in [
                        (_SwapFilter.pending, 'چاوەڕوان${pending > 0 ? ' ($pending)' : ''}'),
                        (_SwapFilter.today, 'ئەمڕۆ'),
                        (_SwapFilter.week, '7 ڕۆژ'),
                        (_SwapFilter.month, '30 ڕۆژ'),
                      ])
                        Padding(
                          padding: const EdgeInsetsDirectional.only(end: 8),
                          child: ChoiceChip(
                            key: Key('swap-f-${f.name}'),
                            label: Text(label),
                            selected: _f == f,
                            onSelected: (_) => setState(() => _f = f),
                            selectedColor: _swapPurple,
                            labelStyle:
                                TextStyle(fontWeight: FontWeight.w800, color: _f == f ? Colors.white : AppColors.ink),
                            showCheckmark: false,
                          ),
                        ),
                    ]),
                  ),
                  const SizedBox(height: 10),
                  if (_error)
                    attErrorView('بار نەکرا — ئینتەرنێت بپشکنە', _load)
                  else if (all == null)
                    const Padding(padding: EdgeInsets.all(40), child: Center(child: CircularProgressIndicator()))
                  else if (shown.isEmpty)
                    attEmptyView(Icons.local_shipping_outlined,
                        _f == _SwapFilter.pending ? 'هیچ داوایەکی چاوەڕوان نییە' : 'هیچ گۆڕینێکی ئۆتۆمبێل نییە')
                  else
                    attCardGrid([for (final s in shown) _card(s)], minWidth: 360),
                ]),
              ),
            ),
          ]),
        )),
      ),
    );
  }

  String _dm(DateTime d) => '${d.day}/${d.month}';

  Widget _card(VehicleSwap s) {
    final col = swapStatusColor(s.status);
    final busy = _busy.contains(s.id);
    final today = SwapApi.today();
    final isToday = s.workDate == today;
    return Container(
      key: Key('swap-card-${s.id}'),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(AppRadius.lg),
        border: Border.all(color: s.pending ? col.withValues(alpha: .6) : AppColors.line, width: s.pending ? 1.6 : 1),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 12, 12, 0),
          child: Row(children: [
            CircleAvatar(
              radius: 20,
              backgroundColor: _swapPurple.withValues(alpha: .12),
              child: Text(s.driver.isEmpty ? '?' : s.driver.characters.first,
                  style: const TextStyle(color: _swapPurple, fontWeight: FontWeight.w900)),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(s.driver, maxLines: 1, overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontWeight: FontWeight.w900, fontSize: AppText.lg)),
                Text(isToday ? 'ئەمڕۆ' : _dm(s.workDate), style: TextStyle(fontSize: AppText.sm, color: AppColors.muted)),
              ]),
            ),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              decoration: BoxDecoration(color: col.withValues(alpha: .12), borderRadius: BorderRadius.circular(AppRadius.md)),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                Icon(swapStatusIcon(s.status), size: 15, color: col),
                const SizedBox(width: 4),
                Text(s.statusLabel, style: TextStyle(color: col, fontWeight: FontWeight.w800, fontSize: AppText.sm)),
              ]),
            ),
          ]),
        ),
        Padding(
          padding: const EdgeInsets.all(12),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            SwapRoute(from: s.fromName, to: s.toName),
            const SizedBox(height: 8),
            Wrap(spacing: 6, runSpacing: 6, children: [
              _chip(Icons.schedule_rounded, s.startAt == null ? 'کاتی ئاسایی' : 'دەرچوون: ${s.startAt}',
                  color: s.startAt == null ? AppColors.muted : _swapAmber),
              _chip(Icons.report_problem_rounded, s.reasonLabel),
              if (s.toDriver != null) _chip(Icons.person_rounded, 'شۆفێری ئەو ئۆتۆمبێلە: ${s.toDriver}'),
            ]),
            if (s.note != null) ...[
              const SizedBox(height: 8),
              Text('«${s.note}»', style: const TextStyle(fontSize: AppText.sm, height: 1.4)),
            ],
            if (!s.pending && s.decidedBy != null) ...[
              const SizedBox(height: 6),
              Text(
                '${s.approved ? 'پەسەندی کرد' : (s.rejected ? 'ڕەتی کردەوە' : 'هەڵیوەشاندەوە')}: ${s.decidedBy}'
                '${s.decideNote == null ? '' : ' • ${s.decideNote}'}',
                style: TextStyle(fontSize: AppText.sm, color: AppColors.muted),
              ),
            ],
          ]),
        ),
        if (s.canDecide && s.pending)
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
            child: Row(children: [
              Expanded(
                flex: 3,
                child: FilledButton.icon(
                  key: Key('swap-ok-${s.id}'),
                  style: FilledButton.styleFrom(backgroundColor: AppColors.present, minimumSize: const Size.fromHeight(46)),
                  onPressed: busy ? null : () => _decide(s, true),
                  icon: const Icon(Icons.check_rounded),
                  label: const Text('پەسەند', style: TextStyle(fontWeight: FontWeight.w900)),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                flex: 2,
                child: OutlinedButton.icon(
                  key: Key('swap-no-${s.id}'),
                  style: OutlinedButton.styleFrom(foregroundColor: AppColors.absent, minimumSize: const Size.fromHeight(46)),
                  onPressed: busy ? null : () => _decide(s, false),
                  icon: const Icon(Icons.close_rounded),
                  label: const Text('ڕەت'),
                ),
              ),
            ]),
          )
        else if (s.canDecide && s.approved && isToday)
          Align(
            alignment: AlignmentDirectional.centerEnd,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(8, 0, 8, 6),
              child: TextButton.icon(
                key: Key('swap-cancel-${s.id}'),
                style: TextButton.styleFrom(foregroundColor: AppColors.absent),
                onPressed: busy ? null : () => _cancel(s),
                icon: const Icon(Icons.undo_rounded, size: 18),
                label: const Text('هەڵوەشاندنەوە'),
              ),
            ),
          ),
      ]),
    );
  }
}

/// هەڵبژاردنی شۆفێر (ئۆتۆمبێلەکانی کە شۆفێریان هەیە)
class _DriverPicker extends StatefulWidget {
  const _DriverPicker();

  @override
  State<_DriverPicker> createState() => _DriverPickerState();
}

class _DriverPickerState extends State<_DriverPicker> {
  List<SwapVehicleOption>? _all;
  String _q = '';

  @override
  void initState() {
    super.initState();
    SwapApi.options().then((l) {
      if (mounted) setState(() => _all = [for (final v in l) if (v.driverId != null) v]);
    }, onError: (Object _) {
      if (mounted) setState(() => _all = const []);
    });
  }

  @override
  Widget build(BuildContext context) {
    final shown = [for (final v in _all ?? const <SwapVehicleOption>[]) if (v.matches(_q)) v];
    return AttSheetFrame(
      title: 'کام شۆفێر؟',
      subtitle: 'شۆفێرێک هەڵبژێرە کە ئۆتۆمبێلەکەی لەکار کەوتووە',
      accent: _swapPurple,
      icon: Icons.person_search_rounded,
      button: attSheetButton(label: 'داخستن', icon: Icons.close_rounded, color: AppColors.muted, onPressed: () => Navigator.pop(context)),
      children: [
        TextField(
          key: const Key('swap-driver-search'),
          onChanged: (v) => setState(() => _q = v),
          decoration: InputDecoration(
            hintText: 'ناوی شۆفێر یان ئۆتۆمبێل',
            prefixIcon: const Icon(Icons.search_rounded),
            isDense: true,
            filled: true,
            fillColor: AttSheetFrame.soft,
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(AppRadius.lg), borderSide: BorderSide.none),
          ),
        ),
        const SizedBox(height: 8),
        if (_all == null)
          const Padding(padding: EdgeInsets.all(20), child: Center(child: CircularProgressIndicator()))
        else if (shown.isEmpty)
          Padding(
            padding: EdgeInsets.all(16),
            child: Text('هیچ شۆفێرێک نەدۆزرایەوە', textAlign: TextAlign.center, style: TextStyle(color: AppColors.muted)),
          )
        else
          for (final v in shown)
            Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: Material(
                type: MaterialType.transparency,
                child: ListTile(
                key: Key('swap-driver-${v.driverId}'),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppRadius.lg), side: BorderSide(color: AttSheetFrame.line)),
                leading: CircleAvatar(
                  backgroundColor: _swapPurple.withValues(alpha: .12),
                  child: const Icon(Icons.person_rounded, color: _swapPurple),
                ),
                title: Text(v.driver ?? '', style: const TextStyle(fontWeight: FontWeight.w900)),
                subtitle: Text('${v.label} • ${v.code}'),
                onTap: () => Navigator.pop(context, v),
              ),
              ),
            ),
      ],
    );
  }
}

/// 🔔 لە سەرەوەی لیستی چاودێر: «٢ داوای گۆڕینی ئۆتۆمبێل چاوەڕێی تۆیە»
class SwapPendingBanner extends StatefulWidget {
  const SwapPendingBanner({super.key});

  @override
  State<SwapPendingBanner> createState() => _SwapPendingBannerState();
}

class _SwapPendingBannerState extends State<SwapPendingBanner> {
  List<VehicleSwap> _pending = const [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final l = await SwapApi.list();
      if (mounted) setState(() => _pending = [for (final s in l) if (s.pending && s.canDecide) s]);
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    if (_pending.isEmpty) return const SizedBox.shrink();
    final first = _pending.first;
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Material(
        color: AppColors.soft(Color(0xFFFFF3DA)),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.lg),
          side: BorderSide(color: _swapAmber.withValues(alpha: .5)),
        ),
        child: InkWell(
          key: const Key('swap-banner'),
          borderRadius: BorderRadius.circular(AppRadius.lg),
          onTap: () async {
            await Navigator.of(context).push(MaterialPageRoute(builder: (_) => const VehicleSwapsScreen()));
            await _load();
          },
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Row(children: [
              const Icon(Icons.car_crash_rounded, color: _swapAmber),
              const SizedBox(width: 10),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(
                    _pending.length == 1 ? 'داوای گۆڕینی ئۆتۆمبێل چاوەڕێی تۆیە' : '${_pending.length} داوای گۆڕینی ئۆتۆمبێل چاوەڕێی تۆن',
                    style: const TextStyle(fontWeight: FontWeight.w900),
                  ),
                  Text('${first.driver}: ${first.toName}${first.startAt == null ? '' : ' • ${first.startAt}'}',
                      maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: AppText.sm, color: AppColors.muted)),
                ]),
              ),
              const Icon(Icons.chevron_right_rounded, color: _swapAmber),
            ]),
          ),
        ),
      ),
    );
  }
}
