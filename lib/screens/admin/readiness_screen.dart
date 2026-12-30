// لیستی ئامادەبوونی خستنەکار: چی هێشتا ئامادە نییە، و دوگمەی چاککردنی هەر یەکێک.
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../theme.dart';
import '../../widgets/pro_frame.dart';
import '../../widgets/pro_ui.dart';
import '../attendance_widgets.dart';

class ReadyItem {
  const ReadyItem(this.key, this.count, this.names, [this.ids = const []]);
  final String key;
  final int count;
  final List<String> names;

  /// کلیلی هەر ناوێک (کارمەند، ئۆتۆمبێل، «تیم/شەفت»، تیم)؛ سێرڤەری کۆن: بەتاڵ
  final List<String> ids;

  /// ئەو کلیلەی کلیک لەسەر ناوی [i] دەیکاتەوە: «ready:جۆر:کلیل»
  String? openFor(int i) => i < ids.length && ids[i].isNotEmpty ? 'ready:$key:${ids[i]}' : null;

  bool get ok => count == 0;

  factory ReadyItem.fromJson(Map<String, dynamic> j) => ReadyItem(
        j['key'] as String,
        ((j['count'] ?? 0) as num).toInt(),
        [for (final n in (j['names'] as List? ?? const [])) '$n'],
        [for (final n in (j['ids'] as List? ?? const [])) '$n'],
      );
}

/// 🛡 دۆخی پارێزگاری: دوایین یەدەگ و ژمارەی سەرپەرشتیاران
class SafetyStatus {
  const SafetyStatus({this.backup, this.admins = 0, this.now});

  final ({DateTime at, String by, String where})? backup;
  final int admins;
  final DateTime? now;

  /// یەدەگێک کە لە هەفتەیەک کۆنتر بێت وەک نەبوونی وایە
  static const maxAge = Duration(days: 7);
  bool get backupFresh => backup != null && (now ?? DateTime.now()).difference(backup!.at) <= maxAge;

  factory SafetyStatus.fromJson(Map m) {
    final b = m['backup'];
    final at = b is Map ? DateTime.tryParse('${b['at']}')?.toLocal() : null;
    return SafetyStatus(
      backup: at == null ? null : (at: at, by: '${(b as Map)['by'] ?? ''}', where: '${b['where'] ?? ''}'),
      admins: (m['admins'] as num?)?.toInt() ?? 0,
      now: DateTime.tryParse('${m['now']}')?.toLocal(),
    );
  }

  /// بۆ تاقیکردنەوە دەگۆڕدرێت
  static Future<SafetyStatus> Function() load =
      () async => SafetyStatus.fromJson(await Supabase.instance.client.rpc('safety_status') as Map);

  List<ReadyItem> get items => [
        ReadyItem('no_backup', backupFresh ? 0 : 1, [if (backup case final b?) 'دوایین: ${attAgo(b.at)}']),
        ReadyItem('one_admin', admins >= 2 ? 0 : 1, const []),
      ];
}

class ReadinessApi {
  ReadinessApi._();

  /// بۆ تاقیکردنەوە دەگۆڕدرێت
  static Future<List<ReadyItem>> Function() load = () async {
    final (r, safety) = await (
      Supabase.instance.client.rpc('launch_readiness').then((r) => r as List),
      // سێرڤەرێکی کۆن safety_status ی نییە: ئەو دوو خاڵە پیشان نادرێن
      SafetyStatus.load().then((s) => s.items).catchError((Object _) => const <ReadyItem>[]),
    ).wait;
    return [for (final e in r) ReadyItem.fromJson(Map<String, dynamic>.from(e as Map)), ...safety];
  };
}

/// زانیاری هەر خاڵێک: ناونیشان، ڕوونکردنەوە، دوگمە و ئەو بەشەی دەیکاتەوە
class _Meta {
  const _Meta(this.icon, this.title, this.okTitle, this.why, this.fix, this.open, {this.important = true});
  final IconData icon;
  final String title;

  /// ناونیشان کاتێک چاک کراوە («یەدەگ گیراوە»، نەک «یەدەگ نەگیراوە ✓»)
  final String okTitle;
  final String why;
  final String fix;
  final String open;
  final bool important;
}

const _meta = <String, _Meta>{
  'workers_no_account': _Meta(Icons.person_off_rounded, 'کرێکار و شۆفێری بێ ئەکاونت', 'هەموو کرێکار و شۆفێرێک ئەکاونتی هەیە',
      'ئەمانە مۆبایلیان هەیە بەڵام ناتوانن بچنە ناو ئەپ.', 'دروستکردنی ئەکاونت', 'tab_accounts'),
  'workers_no_login': _Meta(Icons.phonelink_off_rounded, 'هێشتا نەچوونەتە ژوورەوەی ئەپ', 'هەموو خاوەن ئەکاونتێک چووەتە ژوورەوە',
      'ئەکاونتیان هەیە بەڵام بەکاریان نەهێناوە. تا ئەو کاتە لە لیستی چاودێردا دەمێننەوە.', 'بینینی ئەکاونتەکان', 'tab_accounts',
      important: false),
  'workers_no_photo': _Meta(Icons.no_photography_rounded, 'وێنەی سەرەکییان نییە', 'هەمووان وێنەی سەرەکییان هەیە',
      'بەبێ وێنەی سەرەکیی پەسەندکراو ناتوانن بە مۆبایل دەست بە کار بکەن.', 'بینینی وێنەکان', 'faces'),
  'shifts_no_hours': _Meta(Icons.schedule_rounded, 'شەفتی بێ کاتی کار', 'هەموو شەفتێک کاتی کاری هەیە',
      'بەبێ کاتی دەستپێک و کۆتایی، دەستپێکردنی کرێکاران تۆمار ناکرێت.', 'بڕۆ بۆ «کاتی کار»', 'hours'),
  'shifts_long': _Meta(Icons.hourglass_disabled_rounded, 'شەفتی زۆر درێژ (زیاتر لە 12 کاتژمێر)', 'درێژیی شەفتەکان ئاساییە',
      'لەوانەیە کاتی دەستپێک یان کۆتایی بە هەڵە نووسرابێت. دوا کاتی دەستپێکردن و داخستنی دەوام بەم کاتانەیە.',
      'بڕۆ بۆ «کاتی کار»', 'hours'),
  'teams_no_area': _Meta(Icons.wrong_location_rounded, 'تیمی بێ شوێن لەسەر نەخشە', 'هەموو تیمێک شوێنی لەسەر نەخشە هەیە',
      'بەبێ شوێنی ناردنی ئامادەبوون یان ناوچەی کار، ئەپەکە نازانێت کەسێک لە دوورەوە دەستی پێکردووە یان نا.',
      'دیاریکردنی شوێن', 'places',
      important: false),
  'supervisors_no_account': _Meta(Icons.supervisor_account_rounded, 'چاودێری بێ ئەکاونت', 'هەموو چاودێرێک ئەکاونتی هەیە',
      'چاودێر بێ ئەکاونت ناتوانێت لیستی ئامادەبوون بنێرێت.', 'بڕۆ بۆ کارمەندان', 'tab_workers'),
  'staff_no_account': _Meta(Icons.business_center_rounded, 'ستافی ئیدارەی بێ ئەکاونت', 'هەموو ستافێک ئەکاونتی هەیە',
      'ستاف بۆ مۆڵەت، مووچە و مەخزەن ئەکاونتیان پێویستە.', 'ئەکاونت بۆ ستاف', 'tab_accounts',
      important: false),
  'bad_phone': _Meta(Icons.phone_disabled_rounded, 'ژمارەی مۆبایلی هەڵە', 'ژمارەی مۆبایلەکان دروستن',
      'بەبێ ژمارەی دروست ئەکاونت دروست ناکرێت.', 'چاککردن لە کارمەندان', 'tab_workers'),
  'vehicles_no_driver': _Meta(Icons.no_crash_rounded, 'ئۆتۆمبێلی بێ شۆفێر', 'هەموو ئۆتۆمبێلێک شۆفێری هەیە',
      'ڕێڕەو و گاز بە شۆفێرەوە دەبەسترێتەوە.', 'دیاریکردنی شۆفێر', 'tab_vehicles'),
  'vehicles_no_zone': _Meta(Icons.wrong_location_rounded, 'ئۆتۆمبێلی بێ گەڕەک', 'هەموو ئۆتۆمبێلێک گەڕەکی هەیە',
      'بەبێ گەڕەک، کۆڵانە هەڵنەگیراوەکان ناژمێردرێن.', 'دیاریکردنی گەڕەک', 'tab_vehicles',
      important: false),
  'streets_not_uploaded': _Meta(Icons.route_rounded, 'کۆڵانەکان لەسەر سێرڤەر نین', 'کۆڵانەکان لەسەر سێرڤەرن',
      'سێرڤەر بەبێ ئەوان داپۆشینی ڕۆژانە ناژمێرێت. بە کردنەوەی داپۆشین خۆکار دەنێردرێن.',
      'کردنەوەی ئۆتۆمبێلەکان', 'tab_vehicles'),
  'no_store_keeper': _Meta(Icons.warehouse_rounded, 'بەرپرسی مەخزەن دانەنراوە', 'بەرپرسی مەخزەن دانراوە',
      'تا کەسێک دانەنرێت، تەنها سەرپەرشتیار دەتوانێت کەرەستە بدات.', 'کردنەوەی مەخزەن', 'store',
      important: false),
  'admins_no_mfa': _Meta(Icons.shield_rounded, 'سەرپەرشتیاری بێ 2FA', 'سەرپەرشتیاران 2FA ـیان هەیە',
      'ئەکاونتی سەرپەرشتیار هەموو شتێکی بەدەستە. هەر سەرپەرشتیارێک لە پرۆفایلی خۆی 2FA چالاک بکات.',
      '2FA ـی ئەکاونتەکەم', 'mfa'),
  'no_backup': _Meta(Icons.backup_rounded, 'یەدەگ نەگیراوە', 'یەدەگ گیراوە',
      'بێ یەدەگ، شتێکی بە هەڵە سڕاوە یان کێشەیەکی سێرڤەر ناگەڕێندرێتەوە. ئەپی کۆمپیوتەر ڕۆژی جارێک خۆی دەیگرێت.',
      'گرتنی یەدەگ', 'backup'),
  'one_admin': _Meta(Icons.admin_panel_settings_rounded, 'تەنها یەک سەرپەرشتیار هەیە', 'زیاتر لە یەک سەرپەرشتیار هەیە',
      'ئەگەر مۆبایلەکە ون بێت یان پاسۆردەکە لەبیر بچێت، کەسی تر ناتوانێت سیستەمەکە بەڕێوە ببات.',
      'دیاریکردنی دووەم کەس', 'tab_accounts'),
};

/// کارتی بچووک لە لاپەڕەی سەرەکی: تەنها تا خاڵێک ماوە (دواتر لە کۆنترۆڵ ← ئامرازەکان دەدۆزرێتەوە)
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
    if (open.isEmpty) return const SizedBox.shrink();
    final known = items.where((i) => _meta.containsKey(i.key)).length, done = known - open.length;
    final wide = MediaQuery.sizeOf(context).width >= 900;
    final color = AppColors.hiVisText;
    return Padding(
      padding: EdgeInsets.only(top: wide ? 16 : 12),
      child: ProCard(
        key: const Key('readiness-card'),
        accent: color,
        padding: const EdgeInsets.fromLTRB(16, 12, 12, 12),
        onTap: () async {
          final key = await Navigator.of(context).push<String>(
              MaterialPageRoute(builder: (_) => ReadinessScreen(initial: items)));
          if (key != null) widget.onOpen(key);
          _load();
        },
        child: Row(children: [
          ProIcon(Icons.rocket_launch_rounded, color: color),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const Text('ئامادەبوونی خستنەکار', style: TextStyle(fontWeight: FontWeight.w800, height: 1.4)),
              Text(
                '${open.length} خاڵ ماوە: ${open.take(wide ? 4 : 2).map((i) => _meta[i.key]!.title).join('، ')}',
                maxLines: wide ? 1 : 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: AppText.sm, height: 1.5, color: AppColors.muted),
              ),
              if (!wide) ...[
                const SizedBox(height: 8),
                ProMeter(known == 0 ? 0 : done / known, color: AppColors.present, height: 5),
              ],
            ]),
          ),
          if (wide) ...[
            const SizedBox(width: 24),
            Text('$done لە $known تەواوە', style: TextStyle(fontSize: AppText.sm, fontWeight: FontWeight.w700, color: AppColors.muted)),
            const SizedBox(width: 10),
            SizedBox(width: 150, child: ProMeter(known == 0 ? 0 : done / known, color: AppColors.present, height: 7)),
          ],
          const SizedBox(width: 8),
          Icon(Icons.chevron_right_rounded, color: AppColors.muted),
        ]),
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
        appBar: ProBar(title: const ProBarTitle('ئامادەبوونی خستنەکار')),
        body: _items == null
            ? (_error != null
                ? ProPage(children: [attErrorView(friendlyError(_error!), _load, card: true)])
                : const Center(child: CircularProgressIndicator()))
            : RefreshIndicator(
                onRefresh: _load,
                child: ProPage(children: [
                  _progress(total - open.length, total),
                  const SizedBox(height: 20),
                  if (open.isNotEmpty) ...[
                    ProHeading('ماوە', icon: Icons.build_rounded, color: attOrange, count: open.length),
                    const SizedBox(height: 10),
                    attCardGrid([for (final i in open) _openTile(i)], gap: 12, minWidth: 340),
                    const SizedBox(height: 20),
                  ],
                  if (done.isNotEmpty) ...[
                    ProHeading('ئامادەیە', icon: Icons.check_circle_rounded, count: done.length),
                    const SizedBox(height: 10),
                    attCardGrid([for (final i in done) _doneTile(i)], gap: 12, minWidth: 300),
                  ],
                ]),
              ),
      ),
    );
  }

  Widget _progress(int ok, int total) {
    final all = ok == total;
    return ProHero(
      mark: true,
      padding: const EdgeInsets.all(18),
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
    // بەڵێ/نەخێر: ژمارە مانای نییە
    final list = const {'streets_not_uploaded', 'no_store_keeper', 'no_backup', 'one_admin'}.contains(i.key);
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
            for (final (k, n) in i.names.indexed)
              _chip(n, color, i.openFor(k)),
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
            style: FilledButton.styleFrom(backgroundColor: AppColors.fill(color)),
            onPressed: () => Navigator.of(context).pop(m.open),
            icon: const Icon(Icons.build_rounded, size: 18),
            label: Text(m.fix),
          ),
        ),
      ]),
    );
  }

  /// ناوێک؛ ئەگەر کلیلی هەبێت، کلیک ڕاستەوخۆ شوێنی خۆی دەکاتەوە
  Widget _chip(String n, Color color, String? open) {
    final box = Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(AppRadius.md),
        border: open == null ? null : Border.all(color: color.withValues(alpha: 0.25)),
      ),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        Flexible(child: Text(n, style: const TextStyle(fontSize: AppText.sm))),
        if (open != null) ...[
          const SizedBox(width: 2),
          Icon(Icons.chevron_left_rounded, size: 16, color: AppColors.muted),
        ],
      ]),
    );
    if (open == null) return box;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        key: Key('ready-go-$open'),
        borderRadius: BorderRadius.circular(AppRadius.md),
        onTap: () => Navigator.of(context).pop(open),
        child: Tooltip(message: 'کردنەوە', child: box),
      ),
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
        Expanded(child: Text(m.okTitle, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: AppText.sm))),
      ]),
    );
  }
}
