// lib/screens/admin/auto_notices_view.dart
//
// 🔔 ئاگاداریی خۆکار بۆ کارمەندان: هەر ڕووداوێک سویچی خۆی هەیە. گۆڕانکاری یەکسەر کار دەکات.
import 'package:flutter/material.dart';

import '../../services/announcement_service.dart';
import '../../services/attendance_service.dart';
import '../../theme.dart';
import '../../widgets/pro_ui.dart';
import '../attendance_widgets.dart';

/// (جۆر، ئایکۆن، ناونیشان، کەی دەچێت، سوور؟)
typedef AutoNoticeInfo = (String, IconData, String, String, bool);

/// هەموو جۆرەکان، بە هەمان ناوی سێرڤەر (notice_settings)
const autoNoticeGroups = <(String, IconData, List<AutoNoticeInfo>)>[
  ('ئامادەبوون', Icons.fact_check_rounded, [
    ('absent', Icons.person_off_rounded, 'غیاب تۆمار کرا', 'هەر کاتێک چاودێر کەسێک وەک ئامادەنەبوو دەنێرێت', true),
    ('many_absent', Icons.event_busy_rounded, 'زۆر غیاب', 'کە لە یەک مانگدا گەیشتە ئەم ژمارەیە، یەک جار', true),
    ('idle', Icons.chair_alt_rounded, 'زۆر وەستان لە کاتی کاردا', 'کە لە یەک ڕۆژدا ئەم چەند جارە ماوەیەکی زۆر لە یەک شوێن وەستا', true),
    ('leave', Icons.beach_access_rounded, 'وەڵامی مۆڵەت', 'پەسەند کرا (سەوز) یان ڕەت کرایەوە (سوور)', false),
    ('list_late', Icons.assignment_late_rounded, 'چاودێر: لیست نەنێردراوە', 'کاتی ناردنی لیست تەواو بوو و نەینارد', true),
    ('moved', Icons.swap_horiz_rounded, 'چاودێر: کرێکارێکی چوو بۆ تیمێکی تر',
        'کە کابیسە یان تیمێکی تر کرێکارێکی بۆ ئەو ڕۆژە برد، یان گەڕاندییەوە', false),
    ('not_started', Icons.hourglass_bottom_rounded, 'چاودێر: هێشتا دەستیان پێ نەکردووە',
        'قۆناغی 2: پێش داخستنی دوگمەکە، ناوی ئەوانەی دەستیان بە کار نەکردووە', true),
    ('holds', Icons.wifi_off_rounded, 'سەرپەرشتیار: شەفتێک ڕاگیرا',
        'قۆناغی 2: کەم کەس دەستیان پێ کردبوو، لەوانەیە ئینتەرنێت یان سێرڤەر وەستابێت', true),
  ]),
  ('پارە', Icons.payments_rounded, [
    ('fine', Icons.remove_circle_outline_rounded, 'لێبڕین', 'بڕ و هۆکارەکەی', true),
    ('overtime', Icons.add_circle_outline_rounded, 'ئیزافی', 'دوای پەسەندکردن', false),
    ('salary', Icons.account_balance_wallet_rounded, 'مووچەی مانگ ئامادەیە', 'کە مانگەکە دادەخەیت، بۆ هەمووان', false),
    ('paid', Icons.verified_rounded, 'مووچە وەرگیرا', 'کە مووچەی کەسێک دەدرێت', false),
  ]),
  ('ڕۆژ و بەڵگەنامە', Icons.event_rounded, [
    ('holiday', Icons.celebration_rounded, 'سبەینێ پشووە', 'کاتژمێر 6ی ئێوارەی ڕۆژی پێشتر، بۆ هەمووان', false),
    ('document', Icons.badge_rounded, 'بەڵگەنامە بەسەر دەچێت', '30 ڕۆژ، 7 ڕۆژ و 1 ڕۆژ پێشتر', true),
  ]),
  ('ئۆتۆمبێل و کەرەستە', Icons.local_shipping_rounded, [
    ('items', Icons.inventory_2_rounded, 'کەرەستە و گاز', 'پێی درا، یان گەڕێنرایەوە بۆ مەخزەن', false),
    ('repairs', Icons.car_repair_rounded, 'چاککردنەوەی ئۆتۆمبێل', 'داواکارییەکە بینرا، قبوڵ یان ڕەت کرا', false),
    ('swaps', Icons.swap_horiz_rounded, 'گۆڕینی ئۆتۆمبێل', 'وەڵامی داواکارییەکەی شۆفێر', false),
    ('streets', Icons.signpost_rounded, 'کۆڵانە ماوەکان', 'شۆفێر: هێشتا چەند کۆڵان ماوە', true),
  ]),
];

class AutoNoticesView extends StatefulWidget {
  const AutoNoticesView({super.key, this.embedded = false});

  /// لەناو پەڕەیەکی تردا (ڕێکخستن): بێ خشۆکی خۆی و بێ پانکردنەوە
  final bool embedded;

  @override
  State<AutoNoticesView> createState() => _AutoNoticesViewState();
}

class _AutoNoticesViewState extends State<AutoNoticesView> {
  Map<String, AutoNotice>? _s;
  String? _error;
  final _busy = <String>{};

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final r = await AnnouncementService.auto();
      if (mounted) {
        setState(() {
          _s = {for (final a in r) a.type: a};
          _error = null;
        });
      }
    } catch (e) {
      debugPrint('⚠️ auto notices: $e');
      if (mounted) setState(() => _error = friendlyError(e, 'بار نەبوو'));
    }
  }

  Future<bool> _set(String type, bool on, {int? n}) async {
    final old = _s![type]!;
    setState(() {
      _busy.add(type);
      _s![type] = AutoNotice(type: type, on: on, n: n ?? old.n, sent: old.sent);
    });
    var ok = false;
    try {
      final r = await AnnouncementService.setAuto(type, on, n: n);
      ok = r == 'ok';
      if (mounted && !ok) attSnack(context, AttendanceService.message(r), ok: false);
    } catch (e) {
      if (mounted) attSnack(context, friendlyError(e, 'پاشەکەوت نەکرا'), ok: false);
    }
    if (mounted) {
      setState(() {
        _busy.remove(type);
        if (!ok) _s![type] = old;
      });
    }
    return ok;
  }

  Future<void> _all(bool on) async {
    for (final a in [..._s!.values]) {
      if (a.on != on && !await _set(a.type, on)) return;
    }
    if (mounted) attSnack(context, on ? 'هەمووی چالاک کرا' : 'هەمووی ناچالاک کرا');
  }

  @override
  Widget build(BuildContext context) {
    final s = _s;
    if (_error != null) {
      return widget.embedded ? attErrorView(_error!, _load, card: true) : ProPage(children: [attErrorView(_error!, _load, card: true)]);
    }
    if (s == null) return const Center(child: CircularProgressIndicator());
    final on = s.values.where((a) => a.on).length;
    final panels = [
      for (final (title, icon, items) in autoNoticeGroups)
        ProPanel(title: title, icon: icon, children: [
          for (final info in items)
            if (s[info.$1] != null) _row(info, s[info.$1]!),
        ]),
    ];
    Widget stack(Iterable<Widget> l, double gap) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          for (final (i, w) in l.indexed) ...[if (i > 0) SizedBox(height: gap), w],
        ]);
    return LayoutBuilder(builder: (context, c) {
      final wide = c.maxWidth >= 1000;
      Widget page(List<Widget> children) => widget.embedded
          ? Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: children)
          : ProPage(maxWidth: wide ? ProWidth.page : ProWidth.form, children: children);
      return page([
        ProCard(
          padding: const EdgeInsets.fromLTRB(16, 12, 12, 12),
          child: ProHeading('خۆیان دەنێردرێن',
              icon: Icons.auto_awesome_rounded,
              hint: '$on لە ${s.length} چالاکە • لە شریتی سەرەوەی ئەپ و مۆبایلی کەسەکەدا دەردەکەون',
              trailing: TextButton(
                key: const Key('auto-all'),
                onPressed: _busy.isEmpty ? () => _all(on < s.length) : null,
                child: Text(on < s.length ? 'هەمووی چالاک' : 'هەمووی ناچالاک', style: const TextStyle(fontWeight: FontWeight.w900)),
              )),
        ),
        SizedBox(height: wide ? 16 : 14),
        // شاشەی پان: دوو ستوون، پانێڵەکان لە ژێر یەک
        if (wide)
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            for (var col = 0; col < 2; col++) ...[
              if (col > 0) const SizedBox(width: 16),
              Expanded(child: stack([for (final (i, w) in panels.indexed) if (i % 2 == col) w], 16)),
            ],
          ])
        else
          stack(panels, 14),
      ]);
    });
  }

  Widget _row(AutoNoticeInfo info, AutoNotice a) {
    final (type, icon, title, about, red) = info;
    final color = red ? AnnounceKind.urgent.color : AnnounceKind.info.color;
    final busy = _busy.contains(type);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
      ProSwitchTile(
        key: ValueKey('auto-$type'),
        icon: icon,
        color: color,
        title: title,
        subtitle: a.sent > 0 ? '$about • ${a.sent} دانە لە 30 ڕۆژدا' : about,
        value: a.on,
        onChanged: busy ? null : (v) => _set(type, v),
      ),
      if (a.n != null && a.on)
        Padding(
          padding: const EdgeInsetsDirectional.only(start: 52, bottom: 8),
          child: Row(children: [
            Text('سنوور', style: TextStyle(fontWeight: FontWeight.w700, color: AppColors.muted)),
            const SizedBox(width: 8),
            IconButton(
                tooltip: 'کەمتر',
                onPressed: busy || a.n! <= 1 ? null : () => _set(type, true, n: a.n! - 1),
                icon: const Icon(Icons.remove_circle_outline_rounded)),
            Text(type == 'many_absent' ? '${a.n} ڕۆژ' : '${a.n} جار',
                key: ValueKey('auto-n-$type'), style: const TextStyle(fontWeight: FontWeight.w900, fontSize: AppText.lg)),
            IconButton(
                tooltip: 'زیاتر',
                onPressed: busy || a.n! >= 15 ? null : () => _set(type, true, n: a.n! + 1),
                icon: const Icon(Icons.add_circle_outline_rounded)),
          ]),
        ),
    ]);
  }
}
