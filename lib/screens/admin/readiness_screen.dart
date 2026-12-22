// لیستی ئامادەبوونی خستنەکار: چی هێشتا ئامادە نییە، و دوگمەی چاککردنی هەر یەکێک.
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../theme.dart';
import '../attendance_widgets.dart';
import '../../widgets/app_sheet.dart';

class ReadyItem {
  const ReadyItem(this.key, this.count, this.names);
  final String key;
  final int count;
  final List<String> names;

  bool get ok => count == 0;

  factory ReadyItem.fromJson(Map<String, dynamic> j) => ReadyItem(
        j['key'] as String,
        ((j['count'] ?? 0) as num).toInt(),
        [for (final n in (j['names'] as List? ?? const [])) '$n'],
      );
}

class ReadinessApi {
  ReadinessApi._();

  /// بۆ تاقیکردنەوە دەگۆڕدرێت
  static Future<List<ReadyItem>> Function() load = () async {
    final r = await Supabase.instance.client.rpc('launch_readiness') as List;
    return [for (final e in r) ReadyItem.fromJson(Map<String, dynamic>.from(e as Map))];
  };
}

/// زانیاری هەر خاڵێک: ناونیشان، ڕوونکردنەوە، دوگمە و ئەو بەشەی دەیکاتەوە
class _Meta {
  const _Meta(this.icon, this.title, this.why, this.fix, this.open, {this.important = true});
  final IconData icon;
  final String title;
  final String why;
  final String fix;
  final String open;
  final bool important;
}

const _meta = <String, _Meta>{
  'workers_no_account': _Meta(Icons.person_off_rounded, 'کرێکار و شۆفێری بێ ئەکاونت',
      'ئەمانە مۆبایلیان هەیە بەڵام ناتوانن بچنە ناو ئەپ.', 'دروستکردنی ئەکاونت', 'tab_accounts'),
  'supervisors_no_account': _Meta(Icons.supervisor_account_rounded, 'چاودێری بێ ئەکاونت',
      'چاودێر بێ ئەکاونت ناتوانێت لیستی ئامادەبوون بنێرێت.', 'بڕۆ بۆ کارمەندان', 'tab_workers'),
  'staff_no_account': _Meta(Icons.business_center_rounded, 'ستافی ئیدارەی بێ ئەکاونت',
      'ستاف بۆ مۆڵەت، مووچە و مەخزەن ئەکاونتیان پێویستە.', 'ئەکاونت بۆ ستاف', 'tab_accounts',
      important: false),
  'bad_phone': _Meta(Icons.phone_disabled_rounded, 'ژمارەی مۆبایلی هەڵە',
      'بەبێ ژمارەی دروست ئەکاونت دروست ناکرێت.', 'چاککردن لە کارمەندان', 'tab_workers'),
  'vehicles_no_driver': _Meta(Icons.no_crash_rounded, 'ئۆتۆمبێلی بێ شۆفێر',
      'ڕێڕەو و گاز بە شۆفێرەوە دەبەسترێتەوە.', 'دیاریکردنی شۆفێر', 'tab_vehicles'),
  'vehicles_no_zone': _Meta(Icons.wrong_location_rounded, 'ئۆتۆمبێلی بێ گەڕەک',
      'بەبێ گەڕەک، کۆڵانە هەڵنەگیراوەکان ناژمێردرێن.', 'دیاریکردنی گەڕەک', 'tab_vehicles',
      important: false),
  'streets_not_uploaded': _Meta(Icons.route_rounded, 'کۆڵانەکان لەسەر سێرڤەر نین',
      'سێرڤەر بەبێ ئەوان داپۆشینی ڕۆژانە ناژمێرێت. بە کردنەوەی داپۆشین خۆکار دەنێردرێن.',
      'کردنەوەی ئۆتۆمبێلەکان', 'tab_vehicles'),
  'no_store_keeper': _Meta(Icons.warehouse_rounded, 'بەرپرسی مەخزەن دانەنراوە',
      'تا کەسێک دانەنرێت، تەنها سەرپەرشتیار دەتوانێت کەرەستە بدات.', 'کردنەوەی مەخزەن', 'store',
      important: false),
  'admins_no_mfa': _Meta(Icons.shield_rounded, 'سەرپەرشتیاری بێ 2FA',
      'ئەکاونتی سەرپەرشتیار هەموو شتێکی بەدەستە. هەر سەرپەرشتیارێک لە پرۆفایلی خۆی 2FA چالاک بکات.',
      '2FA ـی ئەکاونتەکەم', 'mfa'),
};

/// کارتی بچووک لە لاپەڕەی سەرەکی
class ReadinessCard extends StatefulWidget {
  const ReadinessCard({super.key, required this.onOpen});
  final ValueChanged<String> onOpen;

  @override
  State<ReadinessCard> createState() => _ReadinessCardState();
}

class _ReadinessCardState extends State<ReadinessCard> {
  List<ReadyItem>? _items;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final r = await ReadinessApi.load();
      if (mounted) setState(() => _items = r);
    } catch (e) {
      debugPrint('⚠️ readiness: $e');
    }
  }

  @override
  Widget build(BuildContext context) {
    final items = _items;
    if (items == null) return const SizedBox.shrink();
    final open = items.where((i) => !i.ok && _meta.containsKey(i.key)).toList();
    final done = open.isEmpty;
    final color = done ? attGreen : attOrange;
    return Padding(
      padding: const EdgeInsets.only(bottom: 18),
      child: Material(
        key: const Key('readiness-card'),
        color: color.withValues(alpha: 0.09),
        borderRadius: BorderRadius.circular(AppRadius.xl),
        child: InkWell(
          borderRadius: BorderRadius.circular(AppRadius.xl),
          onTap: () async {
            final key = await Navigator.of(context).push<String>(
                MaterialPageRoute(builder: (_) => ReadinessScreen(initial: items)));
            if (key != null) widget.onOpen(key);
            _load();
          },
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Row(children: [
              Container(
                width: 46,
                height: 46,
                decoration: BoxDecoration(color: color.withValues(alpha: 0.16), borderRadius: BorderRadius.circular(AppRadius.lg)),
                child: Icon(done ? Icons.verified_rounded : Icons.rocket_launch_rounded, color: color),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  const Text('ئامادەبوونی خستنەکار', style: TextStyle(fontWeight: FontWeight.w900, fontSize: AppText.lg)),
                  const SizedBox(height: 2),
                  Text(
                    done
                        ? 'هەموو شتێک ئامادەیە'
                        : '${open.length} خاڵ ماوە: ${open.take(2).map((i) => _meta[i.key]!.title).join('، ')}',
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: AppText.sm, color: color, fontWeight: FontWeight.w700),
                  ),
                ]),
              ),
              Icon(Icons.chevron_right_rounded, color: color),
            ]),
          ),
        ),
      ),
    );
  }
}

/// پەڕەی تەواو: هەموو خاڵەکان، و دوگمەی چاککردن. pop بە کلیلی بەشەکە دەگەڕێتەوە.
class ReadinessScreen extends StatefulWidget {
  const ReadinessScreen({super.key, this.initial});
  final List<ReadyItem>? initial;

  @override
  State<ReadinessScreen> createState() => _ReadinessScreenState();
}

class _ReadinessScreenState extends State<ReadinessScreen> {
  List<ReadyItem>? _items;
  Object? _error;

  @override
  void initState() {
    super.initState();
    _items = widget.initial;
    _load();
  }

  Future<void> _load() async {
    try {
      final r = await ReadinessApi.load();
      if (mounted) setState(() { _items = r; _error = null; });
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  @override
  Widget build(BuildContext context) {
    final items = [for (final i in _items ?? const <ReadyItem>[]) if (_meta.containsKey(i.key)) i];
    final open = items.where((i) => !i.ok).toList()
      ..sort((a, b) => (_meta[b.key]!.important ? 1 : 0) - (_meta[a.key]!.important ? 1 : 0));
    final done = items.where((i) => i.ok).toList();
    final total = items.length;
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        appBar: AppBar(title: const Text('ئامادەبوونی خستنەکار', style: TextStyle(fontWeight: FontWeight.w900))),
        body: WideBody(maxWidth: 980, child: _items == null
            ? (_error != null
                ? Center(child: Text(friendlyError(_error!), textAlign: TextAlign.center))
                : const Center(child: CircularProgressIndicator()))
            : RefreshIndicator(
                onRefresh: _load,
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(14, 12, 14, 28),
                  children: [
                    _progress(total - open.length, total),
                    const SizedBox(height: 14),
                    if (open.isNotEmpty) ...[
                      const Padding(
                        padding: EdgeInsets.fromLTRB(4, 0, 4, 8),
                        child: Text('ماوە', style: TextStyle(fontWeight: FontWeight.w900, fontSize: AppText.lg)),
                      ),
                      attCardGrid([for (final i in open) _openTile(i)], gap: 10, minWidth: 340),
                      const SizedBox(height: 16),
                    ],
                    if (done.isNotEmpty) ...[
                      const Padding(
                        padding: EdgeInsets.fromLTRB(4, 0, 4, 8),
                        child: Text('ئامادەیە', style: TextStyle(fontWeight: FontWeight.w900, fontSize: AppText.lg)),
                      ),
                      attCardGrid([for (final i in done) _doneTile(i)], gap: 8, minWidth: 300),
                    ],
                  ],
                ),
              )),
      ),
    );
  }

  Widget _progress(int ok, int total) {
    final all = ok == total;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(gradient: AppColors.gradient, borderRadius: BorderRadius.circular(AppRadius.xl)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(all ? 'ئەپەکە ئامادەی خستنەکارە' : '$ok لە $total ئامادەیە',
            style: const TextStyle(color: Colors.white, fontSize: AppText.h2, fontWeight: FontWeight.w900)),
        const SizedBox(height: 4),
        Text(
            all
                ? 'هیچ خاڵێک نەماوە.'
                : 'سەرەتا خاڵە گرنگەکان چاک بکە. دوای هەر چاککردنێک بگەڕێوە ئێرە، خۆی نوێ دەبێتەوە.',
            style: const TextStyle(color: Color(0xDDFFFFFF), fontSize: AppText.sm)),
        const SizedBox(height: 12),
        ClipRRect(
          borderRadius: BorderRadius.circular(AppRadius.sm),
          child: LinearProgressIndicator(
            value: total == 0 ? 1 : ok / total,
            minHeight: 9,
            backgroundColor: Colors.white24,
            valueColor: const AlwaysStoppedAnimation(Colors.white),
          ),
        ),
      ]),
    );
  }

  Widget _openTile(ReadyItem i) {
    final m = _meta[i.key]!;
    final color = m.important ? attRed : attOrange;
    final list = i.key == 'streets_not_uploaded' || i.key == 'no_store_keeper';
    return Container(
      key: Key('ready-${i.key}'),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surface,
        borderRadius: BorderRadius.circular(AppRadius.lg),
        border: Border.all(color: color.withValues(alpha: 0.35)),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
        Row(children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(color: color.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(AppRadius.md)),
            child: Icon(m.icon, color: color, size: 22),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(m.title, style: const TextStyle(fontWeight: FontWeight.w900, fontSize: AppText.md)),
          ),
          if (!list)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
              decoration: BoxDecoration(color: AppColors.fill(color), borderRadius: BorderRadius.circular(AppRadius.xl)),
              child: Text('${i.count}', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w900)),
            ),
        ]),
        const SizedBox(height: 8),
        Text(m.why, style: TextStyle(fontSize: AppText.sm, color: AppColors.muted)),
        if (i.names.isNotEmpty) ...[
          const SizedBox(height: 8),
          Wrap(spacing: 6, runSpacing: 6, children: [
            for (final n in i.names)
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                decoration: BoxDecoration(color: color.withValues(alpha: 0.08), borderRadius: BorderRadius.circular(AppRadius.md)),
                child: Text(n, style: const TextStyle(fontSize: AppText.sm)),
              ),
            if (i.count > i.names.length)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Text('و ${i.count - i.names.length} ی تر',
                    style: TextStyle(fontSize: AppText.sm, color: AppColors.muted)),
              ),
          ]),
        ],
        const SizedBox(height: 12),
        SizedBox(
          width: double.infinity,
          child: FilledButton.icon(
            key: Key('ready-fix-${i.key}'),
            style: FilledButton.styleFrom(backgroundColor: color),
            onPressed: () => Navigator.of(context).pop(m.open),
            icon: const Icon(Icons.build_rounded, size: 18),
            label: Text(m.fix),
          ),
        ),
      ]),
    );
  }

  Widget _doneTile(ReadyItem i) {
    final m = _meta[i.key]!;
    return Container(
      key: Key('ready-ok-${i.key}'),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(color: attGreen.withValues(alpha: 0.07), borderRadius: BorderRadius.circular(AppRadius.lg)),
      child: Row(children: [
        Icon(Icons.check_circle_rounded, color: attGreen, size: 20),
        const SizedBox(width: 8),
        Expanded(child: Text(m.title, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: AppText.sm))),
      ]),
    );
  }
}
