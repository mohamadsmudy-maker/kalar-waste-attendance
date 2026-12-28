// lib/screens/store/fuel_quota_screen.dart
//
// ⛽ گازی پێویستی مانگانەی هەر ئۆتۆمبێلێک: بۆ نموونە 220 ← 450 لیتر، تا دوایین ئۆتۆمبێل.
// هەموو ئۆتۆمبێلەکان لە یەک لیستدا؛ دەتوانیت یەک بڕ بۆ هەموویان دابنێیت و پاشان تاکەکان بگۆڕیت.
import 'package:flutter/material.dart';

import '../../services/digits.dart';
import '../../services/store_service.dart';
import '../../theme.dart';
import '../../widgets/pro_frame.dart';
import '../attendance_widgets.dart';
import '../../widgets/min_box.dart';

class FuelQuotaScreen extends StatefulWidget {
  const FuelQuotaScreen({super.key, required this.vehicles});
  final List<StoreVehicle> vehicles;

  @override
  State<FuelQuotaScreen> createState() => _FuelQuotaScreenState();
}

/// ڕیزبەندی بە کۆد: 201، 202 … 220 (ژمارەیی، نەک پیتی)
int _byCode(StoreVehicle a, StoreVehicle b) {
  final x = int.tryParse(a.name.trim()), y = int.tryParse(b.name.trim());
  if (x != null && y != null) return x.compareTo(y);
  if (x != null) return -1;
  if (y != null) return 1;
  return a.name.compareTo(b.name);
}

class _FuelQuotaScreenState extends State<FuelQuotaScreen> {
  late final List<StoreVehicle> _list = [...widget.vehicles]..sort(_byCode);
  static String _text(num? quota) => quota == null ? '' : numText(quota);
  late final Map<int, TextEditingController> _c = {
    for (final v in _list) v.id: TextEditingController(text: _text(v.fuelQuota)),
  };
  final _all = TextEditingController();
  bool _busy = false;

  @override
  void dispose() {
    for (final c in _c.values) {
      c.dispose();
    }
    _all.dispose();
    super.dispose();
  }

  num? _val(int id) => parseNum(_c[id]!.text);

  num get _total => _list.fold<num>(0, (a, v) => a + (_val(v.id) ?? 0));
  num get _givenMonth => _list.fold<num>(0, (a, v) => a + v.fuelMonth);

  Map<int, num?> get _changes => {
    for (final v in _list)
      if ((_val(v.id) ?? 0) != (parseNum(_text(v.fuelQuota)) ?? 0)) v.id: _val(v.id),
  };

  void _fillAll() {
    final n = parseNum(_all.text);
    if (n == null || n < 0) {
      return attSnack(context, 'بڕێکی دروست بنووسە', ok: false);
    }
    setState(() {
      for (final c in _c.values) {
        c.text = numText(n);
      }
    });
    FocusScope.of(context).unfocus();
  }

  Future<void> _save() async {
    // «12.5.0» ژمارە نییە: نابێت بەشی گازی ئۆتۆمبێلەکە بسڕێتەوە
    for (final v in _list) {
      if (_c[v.id]!.text.trim().isNotEmpty && _val(v.id) == null) {
        return attSnack(context, 'بڕی ${v.name} ژمارە نییە', ok: false);
      }
    }
    final ch = _changes;
    if (ch.isEmpty) return Navigator.of(context).pop(false);
    setState(() => _busy = true);
    try {
      final r = await StoreService.setFuelQuotas(ch);
      if (!mounted) return;
      if (int.tryParse(r) == null) {
        setState(() => _busy = false);
        return attSnack(
          context,
          r == 'forbidden' ? 'دەسەڵاتت نییە' : 'بڕەکان دروست نین',
          ok: false,
        );
      }
      attSnack(context, 'گازی پێویستی $r ئۆتۆمبێل پاشەکەوت کرا ✅');
      Navigator.of(context).pop(true);
    } catch (e) {
      if (!mounted) return;
      setState(() => _busy = false);
      attSnack(context, friendlyError(e), ok: false);
    }
  }

  InputDecoration _dec({String? hint}) => InputDecoration(
    isDense: true,
    hintText: hint,
    suffixText: 'لیتر',
    filled: true,
    fillColor: AppColors.surface,
    contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
    border: OutlineInputBorder(
      borderRadius: BorderRadius.circular(AppRadius.md),
      borderSide: BorderSide(color: AppColors.line),
    ),
    enabledBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(AppRadius.md),
      borderSide: BorderSide(color: AppColors.line),
    ),
  );

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        backgroundColor: AppColors.paper,
        appBar: ProBar(title: const ProBarTitle('گازی پێویستی مانگانە')),
        body: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 720),
            child: ListView(
              padding: const EdgeInsets.fromLTRB(14, 14, 14, 100),
              children: [
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: AppColors.mint,
                    borderRadius: BorderRadius.circular(AppRadius.lg),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'بۆ هەر ئۆتۆمبێلێک بنووسە لە مانگێکدا چەند لیتر گازی پێویستە. '
                        'لە کارتی ئۆتۆمبێلەکە دەبینیت چەندی دراوە و چەندی ماوە، '
                        'و ئەگەر زیاتر بدەیت ئاگادارت دەکاتەوە.',
                        style: TextStyle(
                          color: AppColors.brandDeep,
                          height: 1.5,
                          fontSize: AppText.sm,
                        ),
                      ),
                      const SizedBox(height: 12),
                      Row(
                        children: [
                          Expanded(
                            child: TextField(
                              key: const Key('quota-all'),
                              controller: _all,
                              keyboardType:
                                  const TextInputType.numberWithOptions(
                                    decimal: true,
                                  ),
                              inputFormatters: decimalInput,
                              decoration: _dec(hint: 'یەک بڕ بۆ هەموویان'),
                              onSubmitted: (_) => _fillAll(),
                            ),
                          ),
                          const SizedBox(width: 8),
                          FilledButton(
                            key: const Key('quota-fill'),
                            style: FilledButton.styleFrom(
                              backgroundColor: AppColors.fill(AppColors.brand),
                              minimumSize: const Size(0, 46),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(
                                  AppRadius.md,
                                ),
                              ),
                            ),
                            onPressed: _fillAll,
                            child: const Text(
                              'بۆ هەموو',
                              style: TextStyle(fontWeight: FontWeight.w800),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: _Stat(
                        label: 'کۆی پێویستی مانگانە',
                        value: '${storeQty(_total)} لیتر',
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: _Stat(
                        label: 'دراوە ئەم مانگە',
                        value: '${storeQty(_givenMonth)} لیتر',
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                for (final v in _list)
                  Container(
                    margin: const EdgeInsets.only(bottom: 8),
                    padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
                    decoration: BoxDecoration(
                      color: AppColors.surface,
                      borderRadius: BorderRadius.circular(AppRadius.lg),
                      border: Border.all(color: AppColors.line),
                    ),
                    child: Row(
                      children: [
                        Container(
                          constraints: const BoxConstraints(minWidth: 58),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 8,
                          ),
                          decoration: BoxDecoration(
                            color: AppColors.mint,
                            borderRadius: BorderRadius.circular(AppRadius.md),
                          ),
                          child: Text(
                            v.name,
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              fontWeight: FontWeight.w900,
                              fontSize: AppText.lg,
                              color: AppColors.brandDeep,
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                v.driver ?? 'شۆفێر نییە',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              Text(
                                'ئەم مانگە: ${storeQty(v.fuelMonth)} لیتر',
                                style: TextStyle(
                                  color: AppColors.muted,
                                  fontSize: AppText.xs,
                                ),
                              ),
                            ],
                          ),
                        ),
                        SizedBox(
                          width: 130,
                          child: TextField(
                            key: Key('quota-${v.id}'),
                            controller: _c[v.id],
                            textAlign: TextAlign.center,
                            keyboardType: const TextInputType.numberWithOptions(
                              decimal: true,
                            ),
                            inputFormatters: decimalInput,
                            decoration: _dec(hint: '—'),
                            onChanged: (_) => setState(() {}),
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
        ),
        bottomNavigationBar: SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(14, 8, 14, 12),
            child: MinBox(
              height: 52,
              child: FilledButton.icon(
                key: const Key('quota-save'),
                style: FilledButton.styleFrom(
                  backgroundColor: AppColors.fuel,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(AppRadius.lg),
                  ),
                ),
                onPressed: _busy ? null : _save,
                icon: _busy
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      )
                    : const Icon(Icons.save_rounded),
                label: Text(
                  _changes.isEmpty
                      ? 'هیچ گۆڕانێک نییە'
                      : 'پاشەکەوتکردن (${_changes.length} ئۆتۆمبێل)',
                  style: const TextStyle(fontWeight: FontWeight.w800),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _Stat extends StatelessWidget {
  const _Stat({required this.label, required this.value});
  final String label, value;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(12),
    decoration: BoxDecoration(
      color: AppColors.surface,
      borderRadius: BorderRadius.circular(AppRadius.lg),
      border: Border.all(color: AppColors.line),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: TextStyle(color: AppColors.muted, fontSize: AppText.xs),
        ),
        const SizedBox(height: 2),
        Text(
          value,
          style: const TextStyle(
            fontWeight: FontWeight.w900,
            fontSize: AppText.lg,
          ),
        ),
      ],
    ),
  );
}
