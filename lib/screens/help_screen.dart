// lib/screens/help_screen.dart
//
// ❓ یارمەتی: ڕێنمایی هەنگاو بە هەنگاو بۆ هەر ڕۆڵێک (کرێکار، شۆفێر، چاودێر، مەخزەندار، وەرشە، ئەدمین)
// + پرسیارە باوەکان. بێ ئینتەرنێت کار دەکات (هەمووی لە ناو ئەپەکەدایە).
import 'package:flutter/material.dart';

import '../theme.dart';

enum HelpRole { worker, driver, supervisor, store, workshop, admin }

extension HelpRoleX on HelpRole {
  String get label => switch (this) {
        HelpRole.worker => 'کرێکار',
        HelpRole.driver => 'شۆفێر',
        HelpRole.supervisor => 'چاودێر',
        HelpRole.store => 'مەخزەن',
        HelpRole.workshop => 'وەرشە',
        HelpRole.admin => 'ئەدمین',
      };
  IconData get icon => switch (this) {
        HelpRole.worker => Icons.engineering_rounded,
        HelpRole.driver => Icons.local_shipping_rounded,
        HelpRole.supervisor => Icons.groups_rounded,
        HelpRole.store => Icons.warehouse_rounded,
        HelpRole.workshop => Icons.car_repair_rounded,
        HelpRole.admin => Icons.admin_panel_settings_rounded,
      };
}

class HelpTopic {
  const HelpTopic(this.icon, this.title, this.steps, {this.tip});
  final IconData icon;
  final String title;
  final List<String> steps;
  final String? tip;
}

class HelpFaq {
  const HelpFaq(this.q, this.a);
  final String q;
  final String a;
}

/// ناوەڕۆکی یارمەتی بۆ هەر ڕۆڵێک
const Map<HelpRole, List<HelpTopic>> helpTopics = {
  HelpRole.worker: [
    HelpTopic(Icons.play_circle_fill_rounded, 'دەستپێکردنی ڕۆژی کار', [
      'لۆکەیشن (GPS) ی مۆبایلەکەت هەڵبکە.',
      'لە شوێنی کار دوگمەی «دەستپێکردنی کار» دابگرە.',
      'ئەگەر داوای وێنەی کرد، وێنەیەکی ڕووخساری خۆت بگرە.',
      'لە کاتی کاردا ئەپەکە دامەخە و لۆکەیشن مەکوژێنەرەوە.',
    ], tip: 'ئەگەر تیمەکەت هێشتا لە قۆناغی ١ دایە، چاودێرەکەت ئامادەبوونت تۆمار دەکات و پێویست ناکات هیچ دوگمەیەک دابگریت.'),
    HelpTopic(Icons.stop_circle_rounded, 'کۆتایی کار', [
      'کاتێک شەفتەکەت تەواو بوو، دوگمەی «کۆتایی کار» دابگرە و بیگرە.',
      'لە پرسیارەکەدا «بەڵێ، کۆتایی» هەڵبژێرە.',
      'پێش کۆتایی کار ناتوانیت لە ئەپەکە بچیتە دەرەوە.',
    ]),
    HelpTopic(Icons.camera_alt_rounded, 'پشکنینی لەناکاو', [
      'هەندێک جار لە کاتی کاردا پەیامی «پشکنینی لەناکاو» دێت.',
      'لە ماوەی دیاریکراودا «وێنە بگرە» دابگرە و وێنەی ڕووخسارت بگرە.',
      'ئەگەر وەڵام نەدەیتەوە، بۆ بەڕێوەبەرایەتی دەردەکەوێت.',
    ]),
    HelpTopic(Icons.receipt_long_rounded, 'مووچە و لێبڕینەکانم', [
      'لە تابی «ئەکاونتەکەم» مووچەی مانگەکەت دەبینیت.',
      'کارتی «ڕۆژەکانی مانگ» ڕۆژژمێرێکە: دەست لە هەر ڕۆژێک بدە بۆ هۆکارەکەی.',
      '«لێبڕین و ئیزافییەکان» هۆکار، وێنە و شوێنی هەر لێبڕینێک نیشان دەدات.',
      'بە تیرەکانی سەرەوە دەچیتە مانگەکانی پێشوو.',
    ]),
    HelpTopic(Icons.event_available_rounded, 'داوای مۆڵەت', [
      'لە «ئەکاونتەکەم» کارتی «مۆڵەتەکانم» بکەرەوە.',
      '«داوای مۆڵەت» دابگرە، جۆر و ڕۆژەکان هەڵبژێرە و هۆکار بنووسە.',
      'داواکارییەکە دەچێت بۆ بەڕێوەبەرایەتی و دۆخەکەی لێرە دەبینیت: چاوەڕوان، پەسەند، ڕەتکراوە.',
    ]),
    HelpTopic(Icons.handyman_rounded, 'کەرەستەکانم (هێلەک، گسک، جزمە)', [
      'کارتی «کەرەستەکانم» ئەو کەرەستانە نیشان دەدات کە وەرتگرتووە و کەی.',
      'بۆ وەرگرتنی کەرەستە، QR ـی ناسنامەکەت نیشانی مەخزەندار یان چاودێرەکەت بدە.',
      'کەرەستەی شکاو یان کۆن بگەڕێنەرەوە بۆ وەرگرتنی نوێ.',
    ]),
    HelpTopic(Icons.support_agent_rounded, 'پەیوەندی بە چاودێرەکەم', [
      'ئایکۆنی 🎧 لە سەرەوەی شاشە دابگرە.',
      'ژمارەی چاودێرەکەت دەردەکەوێت و دەتوانیت ڕاستەوخۆ پەیوەندی بکەیت.',
    ]),
  ],
  HelpRole.driver: [
    HelpTopic(Icons.play_circle_fill_rounded, 'دەستپێکردنی کار', [
      'لۆکەیشن هەڵبکە و «دەستپێکردنی کار» دابگرە، وەک کرێکار.',
      'مۆبایلەکەت لە سەیارەکەدا بێت: ڕێڕەوەکەت لێوە تۆمار دەکرێت.',
    ]),
    HelpTopic(Icons.route_rounded, 'کۆڵانە ماوەکانی ئەمڕۆ', [
      'کارتی «کۆڵانە ماوەکانی ئەمڕۆ» بکەرەوە.',
      'گەڕەکەکانی سەیارەکەت و ئەو کۆڵانانەی هێشتا پێیاندا نەڕۆیشتوویت بە سوور دەردەکەون.',
      'دەست لە کۆڵانێک بدە بۆ ئەوەی لەسەر نەخشە نیشانت بدات.',
      'هەرچەندە زیاتر بڕۆیت، سەوزتر دەبێت.',
    ], tip: 'کۆڵانێک کە سەیارە پێیدا ناچێت، بڵێ بە ئەدمین تا لە نەخشەکەدا وەک «تەسک» دیاری بکات.'),
    HelpTopic(Icons.car_crash_rounded, 'سەیارەکەم لەکار کەوتووە', [
      'دوگمەی «سەیارەکەم لەکار کەوتووە» دابگرە.',
      'سەیارە یەدەگەکە هەڵبژێرە یان QR ـی سەیارەکە سکان بکە، و کاتی دەرچوون بنووسە.',
      'داواکارییەکە دەچێت بۆ چاودێر و دوای پەسەندکردن تۆمار دەکرێت.',
    ]),
    HelpTopic(Icons.local_gas_station_rounded, 'گاز و چاکردنەوە', [
      'لە مەخزەن، مەخزەندار QR ـی سەیارەکە سکان دەکات و گازەکە لەسەر سەیارەکە تۆمار دەکات.',
      'لە وەرشە، هەر چاکردنەوەیەک لەسەر QR ـی سەیارەکە تۆمار دەکرێت.',
    ]),
  ],
  HelpRole.supervisor: [
    HelpTopic(Icons.fact_check_rounded, 'ناردنی لیستی ئامادەبوون', [
      'لیستی تیمەکەت لە پەڕەی سەرەکیدایە. شەفت و ڕۆژ لە سەرەوە دیاری بکە.',
      'ئەوانەی مۆبایلیان هەیە کاتێک «دەستپێکردنی کار» دادەگرن خۆکار ئامادە دەبن.',
      'بۆ ئەوانەی مۆبایلیان نییە، دەست لە ناوەکە بدە بۆ گۆڕین بۆ ئامادە یان ئامادەنەبوو.',
      'لە کۆتاییدا دوگمەی سەوزی «ناردن» لە خوارەوە دابگرە.',
    ], tip: 'دوای ناردن دەتوانیت دەستکاری بکەیت و «ناردنەوە» دابگریت، تا مانگەکە دانەخرابێت.'),
    HelpTopic(Icons.money_off_rounded, 'لێبڕین و ئیزافی', [
      'دەست لە ⋮ ی تەنیشت ناوی کرێکارێک بدە.',
      'لێبڕین یان ئیزافی هەڵبژێرە، هۆکار دیاری بکە و ئەگەر هەیە وێنە بگرە.',
      'شوێنەکە خۆکار لەگەڵیدا تۆمار دەکرێت، و کرێکار لە ئەکاونتەکەی دەیبینێت.',
    ]),
    HelpTopic(Icons.inventory_2_rounded, 'کەرەستەی لای من (دابەشکردن)', [
      'مەخزەندار کەرەستە بە کۆمەڵ دەداتە تۆ، بۆ نموونە ٤٠ هێلەک.',
      'لە مەنیوی ⋮ بەشی «کەرەستەی لای من» کەرەستەکە هەڵبژێرە.',
      'QR ـی هەر کرێکارێک سکان بکە: کەرەستەکە دەچێتە سەر ئەکاونتی ئەو و لە سەر تۆ کەم دەبێتەوە.',
    ]),
    HelpTopic(Icons.car_crash_rounded, 'گۆڕینی سەیارە', [
      'کاتێک شۆفێرێک دەڵێت سەیارەکەم لەکار کەوتووە، داواکارییەکە لە مەنیوی ⋮ بەشی «گۆڕینی سەیارە» دەردەکەوێت.',
      'پشکنینی بکە و پەسەندی بکە یان ڕەتی بکەرەوە.',
    ]),
    HelpTopic(Icons.print_rounded, 'لیستی مانگ بۆ چاپ', [
      'لە مەنیوی ⋮ بەشی «ئەم مانگە» لیستی مانگەکە بۆ چاپ و ئیمزا دروست دەکرێت.',
      '«مانگی پێشوو» بۆ ئەرشیفە.',
    ]),
    HelpTopic(Icons.work_history_rounded, 'دەوامی خۆم', [
      'ئایکۆنی «دەوامی من» لە سەرەوە دابگرە بۆ دەستپێکردن و کۆتایی کاری خۆت، وەک کرێکار.',
    ]),
  ],
  HelpRole.store: [
    HelpTopic(Icons.output_rounded, 'دانی کەرەستە', [
      'لە مەخزەن «دان» هەڵبژێرە.',
      'QR ـی کرێکار، شۆفێر یان سەیارەکە سکان بکە، یان لە لیستەکە هەڵیبژێرە.',
      'کەرەستە و بڕ هەڵبژێرە. ئەپەکە پێت دەڵێت دوایین جار کەی هەمان کەرەستەی وەرگرتووە.',
      'ئەگەر کۆنەکەی هێناوەتەوە (شکاو، ون، بەکەڵک نەماو)، هۆکارەکەی دیاری بکە.',
    ]),
    HelpTopic(Icons.input_rounded, 'هاتنی کەرەستە', [
      'کاتێک گاز یان کەرەستە دێت، «هاتن» هەڵبژێرە.',
      'کەرەستەکە و بڕەکە بنووسە. پێشبینی «ئێستا / دوای هاتن» دەردەکەوێت.',
    ]),
    HelpTopic(Icons.groups_rounded, 'دان بە کۆمەڵ بە چاودێر', [
      'بۆ ٤٠ کرێکار، کەرەستەکە بە یەکجار بدە بە چاودێرەکەیان.',
      'چاودێر خۆی یەکە یەکە بە QR دەیخاتە سەر کرێکارەکان.',
    ]),
    HelpTopic(Icons.speed_rounded, 'کیلۆمەتری سەیارە', [
      'یەکجار کیلۆمەتری سەیارەکە تۆمار بکە؛ دواتر ئەپەکە بەپێی ڕۆیشتنی سەیارەکە خۆی زیادی دەکات.',
    ]),
    HelpTopic(Icons.bar_chart_rounded, 'ڕاپۆرت و ژماردن', [
      '«ڕاپۆرتی مەخزەن» بڕی ماوە و ڕەوتی دانی هەر کەرەستەیەک نیشان دەدات.',
      '«ژماردن» بۆ بەراوردی بڕی ڕاستەقینە لەگەڵ سیستەمە.',
    ]),
  ],
  HelpRole.workshop: [
    HelpTopic(Icons.qr_code_scanner_rounded, 'تۆمارکردنی چاکردنەوە', [
      '«سکانی ئۆتۆمبێل» دابگرە و QR ـی سەیارەکە سکان بکە.',
      'جۆری کار هەڵبژێرە: چاکردنەوە، تایە، پاتری، زەیت',
      'پارچەکان، ژمارەی وەسڵ و نرخەکان بنووسە و «تۆمارکردن» دابگرە.',
    ]),
    HelpTopic(Icons.insights_rounded, 'ئامار و بەراورد', [
      'لە پەڕەی سەیارەکە «ئامار و بەراورد» بکەرەوە.',
      'خەرجی مانگ و ساڵ، گاز بۆ ١٠٠ کم، و بەراورد لەگەڵ سەیارەکانی تر دەبینیت.',
    ]),
  ],
  HelpRole.admin: [
    HelpTopic(Icons.dashboard_rounded, 'پەڕەی سەرەکی', [
      '«پێویستی بە کارە» ئەو شتانە نیشان دەدات کە چاوەڕێی بڕیاری تۆن.',
      'بەشەکان لە مەنیوی سەرەکی یان لای ڕاستی شاشەی کۆمپیوتەردان.',
    ]),
    HelpTopic(Icons.picture_as_pdf_rounded, 'ڕێنمایی تەواو', [
      'ڕێنمایی تەواوی ئەدمین بە وێنە لە فایلی PDF ـی «ڕێنمایی ئەدمین» دایە.',
      'لە کۆنترۆڵ / «ڕێنمایی چاپکراو (PDF)» ڕێنمایی کرێکار و چاودێر بۆ چاپ دروست دەکرێت.',
    ]),
  ],
};

const Map<HelpRole, List<HelpFaq>> helpFaqs = {
  HelpRole.worker: [
    HelpFaq('دوگمەی «دەستپێکردنی کار» کار ناکات، چی بکەم؟',
        'دڵنیابە لۆکەیشن هەڵکراوە و ئینتەرنێت یان داتات هەیە. ئەپەکە دابخە و بیکەرەوە. ئەگەر هێشتا نەبوو، پەیوەندی بە چاودێرەکەت بکە.'),
    HelpFaq('ئامادەنەبوونێکی هەڵەم بۆ نووسراوە؟',
        'لە «ڕۆژەکانی مانگ» هۆکارەکەی ببینە، پاشان پەیوەندی بە چاودێرەکەت بکە تا لیستی ئەو ڕۆژە چاک بکاتەوە.'),
    HelpFaq('ئینتەرنێتم نییە، کارەکەم تۆمار دەبێت؟',
        'بەڵێ. ئەپەکە لە کاتی نەبوونی ئینتەرنێتدا کار دەکات و هەرچی تۆمار دەکەیت، کاتێک ئینتەرنێت گەڕایەوە خۆکار دەینێرێت.'),
    HelpFaq('مۆبایلەکەم گۆڕی، چۆن بچمە ژوورەوە؟',
        'ئەکاونتەکەت بە یەک مۆبایل بەستراوە. بە بەڕێوەبەرایەتی بڵێ تا مۆبایلە نوێیەکەت پێ بدات.'),
    HelpFaq('لۆکەیشن خۆی دەکوژێتەوە؟',
        'لە ڕێکخستنی مۆبایل، باتری بۆ ئەم ئەپە بکە بە «بێ سنوور» (Unrestricted). ڕێنمایی چاپکراوی ڕێکخستنی مۆبایل لای بەڕێوەبەرایەتی هەیە.'),
  ],
  HelpRole.driver: [
    HelpFaq('کۆڵانێکم ڕۆیشتووە بەڵام سوورە؟',
        'لەوانەیە GPS ـی مۆبایل لەو کاتەدا لاواز بووبێت. مۆبایلەکە لە شوێنێکی ئاشکرای سەیارەکە دابنێ. ئەگەر دووبارە بوو، بە ئەدمین بڵێ.'),
    HelpFaq('سەیارەیەکی ترم بەکارهێنا بەبێ داواکاری؟',
        'هەمیشە پێش دەرچوون «سەیارەکەم لەکار کەوتووە» بنێرە، ئەگەر نا گاز و کیلۆمەتر لەسەر سەیارەی هەڵە تۆمار دەبن.'),
  ],
  HelpRole.supervisor: [
    HelpFaq('کرێکارێک مۆبایلی هەیە بەڵام لە لیستەکەدا ئامادە نەبووە؟',
        'واتە «دەستپێکردنی کار» ی دانەگرتووە. پێی بڵێ دایبگرێت. ئەگەر مۆبایلەکەی تێکچووە، دەتوانیت خۆت ئامادەی بکەیت.'),
    HelpFaq('لیستەکەم بە هەڵە ناردووە؟',
        'دەستکاری بکە و «ناردنەوە» دابگرە. دوای داخستنی مانگ تەنها ئەدمین دەتوانێت بیگۆڕێت.'),
    HelpFaq('کرێکارێکی نوێ لە لیستەکەمدا نییە؟',
        'لە مەنیوی ⋮ بەشی «داواکارییەکان» داوای زیادکردنی بنێرە بۆ بەڕێوەبەرایەتی.'),
    HelpFaq('ئینتەرنێت نییە، لیستەکە بنێرم؟',
        'بەڵێ. لیستەکە پاشەکەوت دەبێت و کاتێک ئینتەرنێت گەڕایەوە خۆکار دەنێردرێت.'),
  ],
  HelpRole.store: [
    HelpFaq('QR سکان ناکرێت؟',
        'ڕووناکی باشتر بکە و کارتەکە ڕاست بگرە. ئەگەر نەبوو، کەسەکە بە ناو لە لیستەکەدا بگەڕێ.'),
    HelpFaq('بڕی کەرەستەیەک هەڵەیە؟',
        '«ژماردن» بکە و بڕی ڕاستەقینە بنووسە؛ جیاوازییەکە لە مێژووی ژماردندا تۆمار دەبێت.'),
  ],
  HelpRole.workshop: [
    HelpFaq('سەیارەکە QR ـی نییە؟', 'لە لیستی سەیارەکان بە ناو یان کۆد بیدۆزەرەوە، یان بە ئەدمین بڵێ کارتی QR ـی بۆ چاپ بکات.'),
  ],
  HelpRole.admin: [
    HelpFaq('کرێکارێک ناتوانێت بچێتە ژوورەوە؟',
        'لە «ئەکاونتەکان» پاسۆردەکەی بگۆڕە یان QR ـی نوێی بۆ دروست بکە. ئەگەر مۆبایلی گۆڕیوە، مۆبایلەکە ئازاد بکە.'),
    HelpFaq('مووچە لەگەڵ Excel ـەکەمان یەک ناگرێتەوە؟',
        'لە ڕاپۆرتی مانگ «بەراوردی مووچە» بەکاربهێنە؛ جیاوازییەکان ڕیز بە ڕیز نیشان دەدات و هیچ شتێک ناگۆڕێت.'),
  ],
};

class HelpScreen extends StatefulWidget {
  const HelpScreen({super.key, this.role = HelpRole.worker, this.roles});

  /// ڕۆڵی سەرەتا
  final HelpRole role;

  /// ئەو ڕۆڵانەی دەردەکەون (بە بنەڕەت هەموویان)
  final List<HelpRole>? roles;

  @override
  State<HelpScreen> createState() => _HelpScreenState();
}

class _HelpScreenState extends State<HelpScreen> {
  late HelpRole _role = widget.role;
  String _q = '';

  List<HelpRole> get _roles => widget.roles ?? HelpRole.values;

  bool _match(String s) => _q.isEmpty || s.contains(_q);

  @override
  Widget build(BuildContext context) {
    final topics = (helpTopics[_role] ?? const <HelpTopic>[])
        .where((t) => _match(t.title) || t.steps.any(_match) || _match(t.tip ?? ''))
        .toList();
    final faqs = (helpFaqs[_role] ?? const <HelpFaq>[]).where((f) => _match(f.q) || _match(f.a)).toList();
    return Scaffold(
      appBar: AppBar(title: const Text('یارمەتی'), centerTitle: true),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 820),
          child: ListView(
            padding: const EdgeInsets.fromLTRB(14, 10, 14, 30),
            children: [
              if (_roles.length > 1)
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(children: [
                    for (final r in _roles)
                      Padding(
                        padding: const EdgeInsetsDirectional.only(end: 8),
                        child: ChoiceChip(
                          key: Key('help-role-${r.name}'),
                          avatar: Icon(r.icon, size: 18),
                          label: Text(r.label),
                          selected: r == _role,
                          onSelected: (_) => setState(() => _role = r),
                        ),
                      ),
                  ]),
                ),
              const SizedBox(height: 10),
              TextField(
                key: const Key('help-search'),
                decoration: const InputDecoration(
                  prefixIcon: Icon(Icons.search_rounded),
                  hintText: 'گەڕان لە یارمەتی',
                  isDense: true,
                ),
                onChanged: (v) => setState(() => _q = v.trim()),
              ),
              const SizedBox(height: 14),
              for (final t in topics) _topicCard(t),
              if (faqs.isNotEmpty) ...[
                const SizedBox(height: 8),
                const Padding(
                  padding: EdgeInsets.symmetric(horizontal: 4, vertical: 6),
                  child: Text('پرسیارە باوەکان', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 16)),
                ),
                Card(
                  margin: EdgeInsets.zero,
                  child: Column(children: [
                    for (final f in faqs)
                      ExpansionTile(
                        leading: const Icon(Icons.help_outline_rounded, color: AppColors.brand),
                        title: Text(f.q, style: const TextStyle(fontWeight: FontWeight.w700)),
                        childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 14),
                        expandedCrossAxisAlignment: CrossAxisAlignment.start,
                        children: [Text(f.a, style: const TextStyle(height: 1.6))],
                      ),
                  ]),
                ),
              ],
              if (topics.isEmpty && faqs.isEmpty)
                const Padding(
                  padding: EdgeInsets.all(30),
                  child: Center(child: Text('هیچ شتێک نەدۆزرایەوە', style: TextStyle(color: AppColors.muted))),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _topicCard(HelpTopic t) => Card(
        margin: const EdgeInsets.only(bottom: 10),
        clipBehavior: Clip.antiAlias,
        child: ExpansionTile(
          initiallyExpanded: _q.isNotEmpty,
          leading: CircleAvatar(
            backgroundColor: AppColors.brand.withValues(alpha: .12),
            child: Icon(t.icon, color: AppColors.brand),
          ),
          title: Text(t.title, style: const TextStyle(fontWeight: FontWeight.w800)),
          childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 14),
          expandedCrossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (var i = 0; i < t.steps.length; i++)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Container(
                    width: 24,
                    height: 24,
                    alignment: Alignment.center,
                    decoration: const BoxDecoration(color: AppColors.brand, shape: BoxShape.circle),
                    child: Text('${i + 1}',
                        style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: 12)),
                  ),
                  const SizedBox(width: 10),
                  Expanded(child: Text(t.steps[i], style: const TextStyle(height: 1.6))),
                ]),
              ),
            if (t.tip != null)
              Container(
                width: double.infinity,
                margin: const EdgeInsets.only(top: 4),
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: const Color(0xFFFFF7E0),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  const Icon(Icons.lightbulb_rounded, color: Color(0xFFB7791F), size: 20),
                  const SizedBox(width: 8),
                  Expanded(child: Text(t.tip!, style: const TextStyle(height: 1.6))),
                ]),
              ),
          ],
        ),
      );
}
