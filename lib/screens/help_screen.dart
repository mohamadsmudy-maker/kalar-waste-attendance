// lib/screens/help_screen.dart
//
// ❓ یارمەتی: ڕێنمایی هەنگاو بە هەنگاو بۆ هەر ڕۆڵێک (کرێکار، شۆفێر، چاودێر، مەخزەندار، وەرشە، سەرپەرشتیار)
// + پرسیارە باوەکان. بێ ئینتەرنێت کار دەکات (هەمووی لە ناو ئەپەکەدایە).
import 'package:flutter/material.dart';

import '../theme.dart';
import '../widgets/app_sheet.dart';

enum HelpRole { worker, driver, supervisor, store, workshop, admin }

extension HelpRoleX on HelpRole {
  String get label => switch (this) {
        HelpRole.worker => 'کرێکار',
        HelpRole.driver => 'شۆفێر',
        HelpRole.supervisor => 'چاودێر',
        HelpRole.store => 'مەخزەن',
        HelpRole.workshop => 'وەرشە',
        HelpRole.admin => 'سەرپەرشتیار',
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
      'لۆکەیشنی مۆبایلەکەت (GPS) هەڵبکە.',
      'لەو شوێنەی بۆ ئامادەبوونی تیمەکەت دیاری کراوە، دوگمەی «دەستپێکردنی کار» دابگرە.',
      'ئەگەر داوای وێنەی کرد، وێنەیەکی ڕووخساری خۆت بگرە.',
      'لە کاتی خۆیدا دەست پێ بکە: دوا کاتەکە لە لای دوگمەکە نووسراوە. دوای ئەوە دوگمەکە دادەخرێت و بە ئامادەنەبوو دەژمێردرێیت.',
      'لە کاتی کاردا ئەپەکە دامەخە و لۆکەیشن مەکوژێنەرەوە.',
    ], tip: 'ئەگەر تیمەکەت هێشتا لە قۆناغی 1 دایە، چاودێرەکەت ئامادەبوونت تۆمار دەکات و پێویست ناکات هیچ دوگمەیەک دابگریت.'),
    HelpTopic(Icons.map_rounded, 'شوێنەکانی کارم', [
      'لە پەڕەی سەرەکیدا، لە ژێر لۆگۆکە، کارتی «شوێنەکانی کارم» هەیە.',
      'لەوێ دەبینیت لە کوێ دەست پێ دەکەیت، لە کوێ کار دەکەیت، لە کوێ کۆتایی پێ دەهێنیت و چەند لێیان دووریت.',
      'دەست لە کارتەکە بدە بۆ بینینی شوێنەکان لەسەر نەخشە.',
      'دوگمەی «ڕێگا» لە Google Maps ڕێگاکەت نیشان دەدات.',
    ], tip: 'تەنها ئەو شوێنانە دەردەکەون کە سەرپەرشتیار بۆی داناویت. ئەگەر کارتەکە دیار نەبوو، هێشتا هیچ شوێنێکت بۆ دانەنراوە.'),
    HelpTopic(Icons.stop_circle_rounded, 'کۆتایی کار', [
      'کاتێک شەفتەکەت تەواو بوو، دوگمەی «کۆتایی کار» دابگرە و بیگرە.',
      'لە پرسیارەکەدا «بەڵێ، کۆتایی» هەڵبژێرە.',
      'ئەگەر لەبیرت چوو، دوای کۆتایی شەفتەکە خۆکار دادەخرێت.',
      'پێش کۆتایی کار ناتوانیت لە ئەپەکە بچیتە دەرەوە.',
    ]),
    HelpTopic(Icons.camera_alt_rounded, 'پشکنینی لەناکاو', [
      'هەندێک جار لە کاتی کاردا پەیامی «پشکنینی لەناکاو» دێت.',
      'لە ماوەی دیاریکراودا «وێنە بگرە» دابگرە و وێنەی ڕووخسارت بگرە.',
      'ئەگەر وەڵام نەدەیتەوە، بۆ بەڕێوەبەرایەتی دەردەکەوێت.',
    ]),
    HelpTopic(Icons.receipt_long_rounded, 'مووچە و لێبڕینەکانم', [
      'لە پەڕەی سەرەکیدا دەست لە کارتی «مووچە و مانگەکەم» بدە: مووچە و ڕۆژەکانت تا ئەمڕۆ لەوێن.',
      'کارتی «ڕۆژەکانی مانگ» ڕۆژژمێرێکە: دەست لە هەر ڕۆژێک بدە بۆ هۆکارەکەی.',
      '«لێبڕین و ئیزافییەکان» هۆکار، وێنە و شوێنی هەر لێبڕینێک نیشان دەدات.',
      'بە تیرەکانی سەرەوە دەچیتە مانگەکانی پێشوو.',
    ]),
    HelpTopic(Icons.event_available_rounded, 'داوای مۆڵەت', [
      'دەست لە کارتی «مووچە و مانگەکەم» بدە و لەوێ «مۆڵەتەکانم» بکەرەوە.',
      '«داوای مۆڵەت» دابگرە، جۆر و ڕۆژەکان هەڵبژێرە و هۆکار بنووسە.',
      'داواکارییەکە دەچێت بۆ بەڕێوەبەرایەتی و دۆخەکەی لێرە دەبینیت: چاوەڕوان، پەسەند، ڕەتکراوە.',
    ]),
    HelpTopic(Icons.handyman_rounded, 'کەرەستەکانم (هێلەک، گسک، جزمە)', [
      'کارتی «کەرەستەکانم» ئەو کەرەستانە نیشان دەدات کە وەرتگرتووە و کەی.',
      'بۆ وەرگرتنی کەرەستە، QR ـی ناسنامەکەت نیشانی مەخزەندار یان چاودێرەکەت بدە.',
      'QR ـەکە بە دەستلێدان لە کۆدەکەی ژێر ناوت (KW) یان لە مێنیوی ☰ دەکرێتەوە. بێ ئینتەرنێتیش کار دەکات.',
      'کەرەستەی شکاو یان کۆن بگەڕێنەرەوە بۆ وەرگرتنی نوێ.',
    ]),
    HelpTopic(Icons.support_agent_rounded, 'پەیوەندی بە چاودێرەکەم', [
      'مێنیوی ☰ بکەرەوە و «پەیوەندی بە چاودێرەکەم» دابگرە.',
      'ژمارەی چاودێرەکەت دەردەکەوێت و دەتوانیت ڕاستەوخۆ پەیوەندی بکەیت.',
    ]),
  ],
  HelpRole.driver: [
    HelpTopic(Icons.play_circle_fill_rounded, 'دەستپێکردنی کار', [
      'لۆکەیشن هەڵبکە و «دەستپێکردنی کار» دابگرە، وەک کرێکار.',
      'مۆبایلەکەت لە ئۆتۆمبێلەکەدا بێت: ڕێڕەوەکەت لێوە تۆمار دەکرێت.',
    ]),
    HelpTopic(Icons.group_add_rounded, 'ئەپی هاوکارەکەت کار ناکات؟', [
      'لە پەڕەی سەرەکی «ئەپی هاوکارەکەت کار ناکات؟» دابگرە.',
      'ناوەکەی هەڵبژێرە و وێنەی ڕووخساری بگرە. دەستپێکردنی کارەکەی یەکسەر تۆمار دەبێت.',
      'لە شوێنی ئامادەبوون و لە کاتی خۆیدا بیکە: دوای دوا کاتی دەستپێکردن وەرناگیرێت.',
    ], tip: 'تەنها ئەوانەی تیم و شەفتی خۆت دەردەکەون کە مۆبایلیان هەیە و هێشتا دەستیان پێ نەکردووە. ئەوەی مۆبایلی نییە، چاودێرەکەی لە لیستەکەدا نیشانەی دەکات.'),
    HelpTopic(Icons.route_rounded, 'کۆڵانە ماوەکانی ئەمڕۆ', [
      'لە کارتی «ئۆتۆمبێلەکەم»، دوگمەی «کۆڵانە ماوەکان» دابگرە.',
      'گەڕەکەکانی ئۆتۆمبێلەکەت و ئەو کۆڵانانەی هێشتا پێیاندا نەڕۆیشتوویت بە سوور دەردەکەون.',
      'دەست لە کۆڵانێک بدە بۆ ئەوەی لەسەر نەخشە نیشانت بدات.',
      'هەرچەندە زیاتر بڕۆیت، سەوزتر دەبێت.',
    ], tip: 'کۆڵانێک کە ئۆتۆمبێل پێیدا ناچێت، بڵێ بە سەرپەرشتیار تا لە نەخشەکەدا وەک «تەسک» دیاری بکات.'),
    HelpTopic(Icons.car_crash_rounded, 'ئۆتۆمبێلەکەم لەکار کەوتووە', [
      'لە کارتی «ئۆتۆمبێلەکەم»، «وردەکاری» بکەرەوە و «ئۆتۆمبێلەکەم لەکار کەوتووە» دابگرە.',
      'ئۆتۆمبێل یەدەگەکە هەڵبژێرە یان QR ـی ئۆتۆمبێلەکە سکان بکە، و کاتی دەرچوون بنووسە.',
      'داواکارییەکە دەچێت بۆ چاودێر و دوای پەسەندکردن تۆمار دەکرێت.',
    ]),
    HelpTopic(Icons.local_gas_station_rounded, 'گاز و چاککردنەوە', [
      'لە کارتی «ئۆتۆمبێلەکەم»، «QR بۆ گاز» دابگرە و نیشانی بدە.',
      'لە مەخزەن، مەخزەندار سکانی دەکات و گازەکە لەسەر ئۆتۆمبێلەکە تۆمار دەکات.',
      'لە وەرشە، هەر چاککردنەوەیەک لەسەر QR ـی ئۆتۆمبێلەکە تۆمار دەکرێت.',
      'ئەگەر ئەمڕۆ ئۆتۆمبێلێکی تر بەکاردێنیت، دوای پەسەندکردن QR ـی ئەویش لە هەمان شوێندا دەردەکەوێت. بۆ گاز ئەوە نیشان بدە.',
    ], tip: 'QR ـی ناسنامەکەت تەنها بۆ کەرەستە و مووچەیە. بۆ گاز و وەرشە قبوڵ ناکرێت.'),
  ],
  HelpRole.supervisor: [
    HelpTopic(Icons.fact_check_rounded, 'ناردنی لیستی ئامادەبوون', [
      'لە پەڕەی سەرەکیدا، لە کارتی «لیستی ئەمڕۆ»، شەفتەکە دیاری بکە و «لیستەکە بکەرەوە» دابگرە.',
      'تەنها دەست لە ناوی نەهاتووەکان بدە. بۆ لابردنی نیشانەکە، دووبارە دەستی لێ بدە.',
      'ئەوانەی لە بەشی «خۆیان دەست پێ دەکەن»دان، بە دوگمەی «دەستپێکردنی کار» خۆکار ئامادە دەبن.',
      'لە کۆتاییدا دوگمەی سەوزی «ناردن» لە خوارەوە دابگرە و ناوەکان بپشکنە.',
    ], tip: 'لیستەکە تەنها یەک جار دەنێردرێت و پاشان قوفڵ دەبێت. تا ئەو کاتە نیشانەکانت لە مۆبایلەکەدا دەمێننەوە، با ئەپەکەش دابخەیت.'),
    HelpTopic(Icons.swap_horiz_rounded, 'جێگرەوە', [
      'پێش ناردن: لە ⋮ ی تەنیشت ناوی نەهاتووەکە «جێگرەوە دابنێ» دابگرە و کرێکارێکی تیمێکی تر هەڵبژێرە.',
      'نەهاتووەکە خۆکار نیشانە دەکرێت، و ناوی جێگرەوەکەی لە ژێر ناوەکەیدا دەردەکەوێت.',
      'ئەگەر کەسێک زیادە هاتووە و لە شوێنی کەس نییە: «زیادکردنی جێگرەوە لە تیمێکی تر» دابگرە و «کەس نییە، زیادەیە» هەڵبژێرە.',
      'ئەگەر نەهاتووەکە دواتر هات، دەست لە ناوەکەی بدە: دەتوانیت جێگرەوەکەی لاببەیت.',
      'با چاودێری سەر جادە لیستی خۆی ناردبێتیش، تا تۆ نەتناردووە دەتوانیت کرێکارێکی ئەو بهێنیت. ئەو ڕۆژە لە لیستی تۆدا هەژمار دەکرێت.',
      'کە کرێکارێکی تۆ دەبرێت بۆ تیمێکی تر، ئاگادارییەکت بۆ دێت و لیستەکەت خۆکار ڕاست دەبێتەوە، با ناردبێتیشت.',
    ], tip: 'نووسینی پرتەقاڵیی «بەڵام خۆی ئامادەنەبوو نییە» واتە ڕۆژەکە بۆ هەردووکیان دەژمێردرێت. پێش ناردن بیپشکنە.'),
    HelpTopic(Icons.person_add_alt_1_rounded, 'کرێکارێک مۆبایلی نییە', [
      'وێنەی ناگیرێت. ئەگەر نەهات، لە لیستەکەدا وەک ئامادەنەبوو نیشانەی بکە؛ ئەگەر هات، دەستی لێ مەدە.',
      'لە کۆتاییدا لیستەکە بنێرە: ئامادەبوونی ئەو لەگەڵ لیستەکە دەچێت.',
    ], tip: 'ئەگەر مۆبایلی هەیە بەڵام ئەپەکەی ئەمڕۆ کار ناکات، دەست لە ناوەکەی بدە و «هاتووە: بە مۆبایلی من دەستی پێ بکە» هەڵبژێرە.'),
    HelpTopic(Icons.money_off_rounded, 'لێبڕین و ئیزافی', [
      'دەست لە ⋮ ی تەنیشت ناوی کرێکارێک بدە.',
      'لێبڕین یان ئیزافی هەڵبژێرە، هۆکار دیاری بکە و ئەگەر هەیە وێنە بگرە.',
      'شوێنەکە خۆکار لەگەڵیدا تۆمار دەکرێت، و کرێکار لە ئەکاونتەکەی دەیبینێت.',
    ]),
    HelpTopic(Icons.inventory_2_rounded, 'کەرەستەی لای من (دابەشکردن)', [
      'مەخزەندار کەرەستە بە کۆمەڵ دەداتە تۆ، بۆ نموونە 40 هێلەک.',
      'لە پەڕەی سەرەکیدا «کەرەستەی لای من» دابگرە و کەرەستەکە هەڵبژێرە.',
      'QR ـی هەر کرێکارێک سکان بکە: کەرەستەکە دەچێتە سەر ئەکاونتی ئەو و لە سەر تۆ کەم دەبێتەوە.',
    ]),
    HelpTopic(Icons.car_crash_rounded, 'گۆڕینی ئۆتۆمبێل', [
      'کاتێک شۆفێرێک دەڵێت ئۆتۆمبێلەکەم لەکار کەوتووە، ژمارەیەکی سوور لەسەر «گۆڕینی ئۆتۆمبێل» لە پەڕەی سەرەکیدا دەردەکەوێت.',
      'پشکنینی بکە و پەسەندی بکە یان ڕەتی بکەرەوە.',
    ]),
    HelpTopic(Icons.print_rounded, 'لیستی مانگ بۆ چاپ', [
      'لە مێنیوی ☰ «لیستی ئەم مانگە» لیستەکە بۆ چاپ و ئیمزا دروست دەکات.',
      '«لیستی مانگی پێشوو» بۆ ئەرشیفە.',
    ]),
    HelpTopic(Icons.work_history_rounded, 'دەوامی خۆم', [
      'دەوامی خۆت لە ژێر لۆگۆکەیە: «دەستپێکردنی کار» دابگرە، وەک کرێکار.',
      'بۆ کۆتایی کار، دەست لە هەمان شوێن بدە و «کۆتایی کار» دابگرە.',
    ]),
  ],
  HelpRole.store: [
    HelpTopic(Icons.output_rounded, 'دانی کەرەستە', [
      'لە مەخزەن «دان» هەڵبژێرە.',
      'QR ـی کرێکارەکە سکان بکە. ئەگەر QR ـی نییە، بە ناو بیدۆزەرەوە.',
      'کەرەستە و بڕ هەڵبژێرە. ئەپەکە پێت دەڵێت دوایین جار کەی هەمان کەرەستەی وەرگرتووە.',
      'ئەگەر کۆنەکەی هێناوەتەوە (شکاو، ون، بەکەڵک نەماو)، هۆکارەکەی دیاری بکە.',
    ]),
    HelpTopic(Icons.local_gas_station_rounded, 'دانی گاز', [
      'لە پەڕەی گاز «گاز بدە» دابگرە.',
      'QR ـی ئۆتۆمبێلەکە سکان بکە. لای شۆفێرەکەیەتی: لە ئەپەکەی، کارتی «ئۆتۆمبێلەکەم».',
      'بڕی لیترەکە بنووسە و بینێرە. شۆفێرەکە لە ئەپەکەیدا پشتڕاستی دەکاتەوە.',
    ], tip: 'QR ـی کرێکار بۆ گاز قبوڵ ناکرێت، تەنانەت هی شۆفێرەکەش. گاز بە ناویش نادرێت.'),
    HelpTopic(Icons.input_rounded, 'هاتنی کەرەستە', [
      'کاتێک گاز یان کەرەستە دێت، «هاتن» هەڵبژێرە.',
      'کەرەستەکە و بڕەکە بنووسە. پێشبینی «ئێستا / دوای هاتن» دەردەکەوێت.',
    ]),
    HelpTopic(Icons.groups_rounded, 'دان بە کۆمەڵ بە چاودێر', [
      'بۆ 40 کرێکار، کەرەستەکە بە یەکجار بدە بە چاودێرەکەیان.',
      'چاودێر خۆی یەکە یەکە بە QR دەیخاتە سەر کرێکارەکان.',
    ]),
    HelpTopic(Icons.speed_rounded, 'کیلۆمەتری ئۆتۆمبێل', [
      'یەکجار کیلۆمەتری ئۆتۆمبێلەکە تۆمار بکە؛ دواتر ئەپەکە بەپێی ڕۆیشتنی ئۆتۆمبێلەکە خۆی زیادی دەکات.',
    ]),
    HelpTopic(Icons.bar_chart_rounded, 'ڕاپۆرت و ژماردن', [
      '«ڕاپۆرتی مەخزەن» بڕی ماوە و ڕەوتی دانی هەر کەرەستەیەک نیشان دەدات.',
      '«ژماردن» بۆ بەراوردی بڕی ڕاستەقینە لەگەڵ سیستەمە.',
    ]),
  ],
  HelpRole.workshop: [
    HelpTopic(Icons.qr_code_scanner_rounded, 'تۆمارکردنی چاککردنەوە', [
      '«سکانی ئۆتۆمبێل» دابگرە و QR ـی ئۆتۆمبێلەکە سکان بکە.',
      'جۆری کار هەڵبژێرە: چاککردنەوە، تایە، پاتری، زەیت',
      'پارچەکان، ژمارەی وەسڵ و نرخەکان بنووسە و «تۆمارکردن» دابگرە.',
    ]),
    HelpTopic(Icons.insights_rounded, 'ئامار و بەراورد', [
      'لە پەڕەی ئۆتۆمبێلەکە «ئامار و بەراورد» بکەرەوە.',
      'خەرجی مانگ و ساڵ، گاز بۆ 100 کم، و بەراورد لەگەڵ ئۆتۆمبێلەکانی تر دەبینیت.',
    ]),
  ],
  HelpRole.admin: [
    HelpTopic(Icons.dashboard_rounded, 'پەڕەی سەرەکی', [
      '«پێویستی بە کارە» ئەو شتانە نیشان دەدات کە چاوەڕێی بڕیاری تۆن.',
      'بەشەکان لە مەنیوی سەرەکی یان لای ڕاستی شاشەی کۆمپیوتەردان.',
    ]),
    HelpTopic(Icons.timer_rounded, 'دەستپێکردن و ئامادەنەبوون (قۆناغی 2)', [
      'کرێکار خۆی «دەستپێکردنی کار» دادەگرێت. دوای کاتی دیاریکراو (30 خولەک) دوگمەکە دادەخرێت و ئەوەی دەستی پێ نەکردووە ئامادەنەبووە، نەک درەنگ.',
      'ژمارەی خولەکەکان و سویچی هەموو بەشێک لە «کۆنترۆڵ»، لە بەشی «دەستپێکردن و ئامادەنەبوون»دان.',
      'ئەوەی مۆبایلی نییە وێنەی ناگیرێت: چاودێرەکەی لە لیستی ئامادەبوون نیشانەی دەکات و دەینێرێت.',
      '«ئامادەبوون خۆکار بێت» دەتوانیت بۆ هەموو تیمەکان یان تەنها بۆ یەک تیم هەڵبکەیت.',
    ], tip: 'پێش هەڵکردنی خۆکار، لە «ئامادەبوونی خستنەکار» دڵنیابە کاتی کاری هەموو شەفتەکان ڕاستە.'),
    HelpTopic(Icons.rule_rounded, 'پێداچوونەوەی هاتن', [
      'دەستپێکردنی دوور، کورت، بێ شوێن یان بێ سێلفی لێرە کۆدەبێتەوە.',
      '«باشە» هیچ ناگۆڕێت. «ئامادەنەبوو» ئەو ڕۆژە وەک نەهاتن تۆمار دەکات.',
      'لە «بڕیاردراو» دەتوانیت بڕیارێک بگەڕێنیتەوە.',
      'کارتی سوور لە سەرەوە: لە شەفتێکدا کەم کەس دەستیان پێ کردبوو، لەوانەیە ئینتەرنێت وەستابێت. «کێ هاتبوو؟» دابگرە و بۆ هەر ناوێک بڕیار بدە.',
    ]),
    HelpTopic(Icons.share_location_rounded, 'شوێنی ناردن و شوێنی کار', [
      'لە «شوێنی ناردن و کار»، تابی «ناردنی ئامادەبوون»: بۆ هەر تیم و شەفتێک شوێنێک دابنێ. چاودێر و هەموو کارمەندەکانی لەوێوە دەنێرن.',
      'سویچی «تەنها لە شوێنی خۆیەوە» هەڵبکە تا لە دەرەوەی ئەو شوێنە نەتوانن بنێرن.',
      'کەسێک لە شوێنێکی ترەوە دەنێرێت؟ لە هەمان تابدا بە ناوەکەی بگەڕێ و شوێنی تایبەتی خۆی بۆ دابنێ.',
      'تابی «کۆتایی کار»: شوێنی بۆ دانەنراوە = سیستەم خۆی لە کۆتایی شەفتدا کارەکەی کۆتایی پێدەهێنێت؛ دانراوە = تەنها لەوێوە «کۆتایی کار» دادەگرێت.',
      'شوێنی دەستپێکردن و کۆتایی کاری کەسێک لە لاپەڕەکەی خۆیشیەوە (کارمەندان ← ناوەکەی) دادەنرێت.',
      'تابی «شوێنی کارکردن» بۆ نەخشە و پێداچوونەوەیە: دیار دەبێت کێ لە شوێنی کارەکەیەتی. ڕێگری لە ناردن ناکات.',
    ]),
    HelpTopic(Icons.picture_as_pdf_rounded, 'ڕێنمایی تەواو', [
      'ڕێنمایی تەواوی سەرپەرشتیار بە وێنە لە فایلی PDF ـی «ڕێنمایی سەرپەرشتیار» دایە.',
      'لە کۆنترۆڵ / «ڕێنمایی چاپکراو (PDF)» ڕێنمایی کرێکار و چاودێر بۆ چاپ دروست دەکرێت.',
    ]),
  ],
};

const Map<HelpRole, List<HelpFaq>> helpFaqs = {
  HelpRole.worker: [
    HelpFaq('دوگمەی «دەستپێکردنی کار» کار ناکات، چی بکەم؟',
        'ئەگەر نووسراوە «کاتی دەستپێکردن تەواو بوو»، دوا کاتەکە تێپەڕیوە و بۆ ئەو شەفتە دەست پێ ناکرێت. '
        'ئەگەر نا، دڵنیابە لۆکەیشن هەڵکراوە و ئینتەرنێت یان داتات هەیە. ئەپەکە دابخە و بیکەرەوە. ئەگەر هێشتا نەبوو، پەیوەندی بە چاودێرەکەت بکە.'),
    HelpFaq('مۆبایلم نییە، یان پاتریی نەماوە؟',
        'لە کاتی خۆیدا بچۆ لای چاودێرەکەت یان شۆفێرەکەت: بە مۆبایلی خۆیان وێنەت دەگرن و دەستپێکردنی کارت بۆ تۆمار دەکەن.'),
    HelpFaq('ئامادەنەبوونێکی هەڵەم بۆ نووسراوە؟',
        'لە «ڕۆژەکانی مانگ» هۆکارەکەی ببینە، پاشان پەیوەندی بە چاودێرەکەت بکە تا لیستی ئەو ڕۆژە چاک بکاتەوە.'),
    HelpFaq('ئینتەرنێتم نییە، کارەکەم تۆمار دەبێت؟',
        'بەڵێ. ئەپەکە لە کاتی نەبوونی ئینتەرنێتدا کار دەکات و هەرچی تۆمار دەکەیت، کاتێک ئینتەرنێت گەڕایەوە خۆکار دەینێرێت.'),
    HelpFaq('مۆبایلەکەم گۆڕی، چۆن بچمە ژوورەوە؟',
        'ئەکاونتەکەت بە یەک مۆبایل بەستراوە. لە مۆبایلە نوێیەکە بچۆ ژوورەوە و داوای ڕێگەپێدان بنێرە، پاشان چاوەڕێی بەڕێوەبەرایەتی بکە. '
        'ئەگەر کاتی کارە، بچۆ لای چاودێرەکەت با ئامادەبوونت تۆمار بکات.'),
    HelpFaq('لۆکەیشن خۆی دەکوژێتەوە؟',
        'لە ڕێکخستنی مۆبایل، باتری بۆ ئەم ئەپە بکە بە «بێ سنوور» (Unrestricted). ڕێنمایی چاپکراوی ڕێکخستنی مۆبایل لای بەڕێوەبەرایەتی هەیە.'),
    HelpFaq('شوێنەکەم لەسەر نەخشە هەڵەیە؟',
        'لە ڕێکخستنی مۆبایل، شوێنی ورد بۆ ئەم ئەپە هەڵبکە (Permissions > Location > Use precise location). لە ناو باڵەخانەدا GPS لاوازە؛ بچۆ دەرەوە و چەند چرکەیەک چاوەڕێ بکە.'),
  ],
  HelpRole.driver: [
    HelpFaq('کۆڵانێکم ڕۆیشتووە بەڵام سوورە؟',
        'لەوانەیە GPS ـی مۆبایل لەو کاتەدا لاواز بووبێت. مۆبایلەکە لە شوێنێکی ئاشکرای ئۆتۆمبێلەکە دابنێ. ئەگەر دووبارە بوو، بە سەرپەرشتیار بڵێ.'),
    HelpFaq('ئۆتۆمبێلێکی ترم بەکارهێنا بەبێ داواکاری؟',
        'هەمیشە پێش دەرچوون «ئۆتۆمبێلەکەم لەکار کەوتووە» بنێرە، ئەگەر نا گاز و کیلۆمەتر لەسەر ئۆتۆمبێلی هەڵە تۆمار دەبن.'),
  ],
  HelpRole.supervisor: [
    HelpFaq('کرێکارێک هاتووە بەڵام «چاوەڕێی دوگمەی کار»ی لەسەرە؟',
        'واتە «دەستپێکردنی کار» ی دانەگرتووە. پێی بڵێ پێش دوا کاتەکە دایبگرێت. ئەگەر مۆبایلەکەی کار ناکات، دەست لە ناوەکەی بدە و '
        '«هاتووە: بە مۆبایلی من دەستی پێ بکە» هەڵبژێرە، یان «هاتووە، مۆبایلەکەی کار ناکات» تا داواکە بچێت بۆ سەرپەرشتیار.'),
    HelpFaq('کرێکارێک دوای دوا کات هات؟',
        'بە ئامادەنەبوو دەژمێردرێت و دەستی پێ ناکرێت. ئەگەر لە کاتی خۆیدا هاتبوو بەڵام مۆبایلەکەی کاری نەدەکرد، دەست لە ناوەکەی بدە و ئەوە هەڵبژێرە.'),
    HelpFaq('لیستەکەم بە هەڵە ناردووە؟',
        'دوای ناردن لیستەکە قوفڵە. دەست لە ناوی کەسەکە بدە و «داوای چاککردن» بنێرە؛ بەڕێوەبەر پەسەندی دەکات.'),
    HelpFaq('کرێکارێکی نوێ لە لیستەکەمدا نییە؟',
        'لە مێنیوی ☰ لە «داواکارییەکان» داوای زیادکردنی بنێرە بۆ بەڕێوەبەرایەتی.'),
    HelpFaq('ئینتەرنێت نییە، لیستەکە بنێرم؟',
        'بەڵێ، لە کاتی خۆیدا بینێرە. لیستەکە لە مۆبایلەکەت هەڵدەگیرێت و کە ئینتەرنێت هات خۆکار بە کاتی ڕاستەقینەی خۆی دەنێردرێت، تەنانەت دوای کۆتا کاتیش.'),
  ],
  HelpRole.store: [
    HelpFaq('QR سکان ناکرێت؟',
        'ڕووناکی باشتر بکە و کارتەکە ڕاست بگرە. ئەگەر نەبوو، بۆ کەرەستە کەسەکە بە ناو بدۆزەرەوە. '
        'بۆ گاز QR ـی ئۆتۆمبێلەکە هەر پێویستە.'),
    HelpFaq('بڕی کەرەستەیەک هەڵەیە؟',
        '«ژماردن» بکە و بڕی ڕاستەقینە بنووسە؛ جیاوازییەکە لە مێژووی ژماردندا تۆمار دەبێت.'),
  ],
  HelpRole.workshop: [
    HelpFaq('ئۆتۆمبێلەکە QR ـی نییە؟', 'لە لیستی ئۆتۆمبێلەکان بە ناو یان کۆد بیدۆزەرەوە، یان بە سەرپەرشتیار بڵێ کارتی QR ـی بۆ چاپ بکات.'),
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
  int? _open;

  List<HelpRole> get _roles => widget.roles ?? HelpRole.values;

  bool _match(String s) => _q.isEmpty || s.contains(_q);

  @override
  Widget build(BuildContext context) {
    final topics = (helpTopics[_role] ?? const <HelpTopic>[])
        .where((t) => _match(t.title) || t.steps.any(_match) || _match(t.tip ?? ''))
        .toList();
    final faqs = (helpFaqs[_role] ?? const <HelpFaq>[]).where((f) => _match(f.q) || _match(f.a)).toList();
    return Scaffold(
      backgroundColor: AppColors.paper,
      body: WideBody(maxWidth: 820, child: CustomScrollView(slivers: [
        SliverAppBar(
          pinned: true,
          // بە گەورەکردنی نووسین (Accessibility) سەرپەڕەکەش گەورە دەبێت
          expandedHeight: 70 + (_roles.length > 1 ? 126 : 80) * MediaQuery.textScalerOf(context).scale(1).clamp(1.0, 2.2),
          backgroundColor: AppColors.emblemDeep,
          foregroundColor: Colors.white,
          title: const Text('یارمەتی'),
          flexibleSpace: FlexibleSpaceBar(
            collapseMode: CollapseMode.pin,
            background: Container(
              decoration: const BoxDecoration(gradient: AppColors.emblemGradient),
              padding: const EdgeInsets.fromLTRB(18, 0, 18, 14),
              alignment: Alignment.bottomCenter,
              child: SafeArea(
                bottom: false,
                child: Column(mainAxisAlignment: MainAxisAlignment.end, children: [
                  Text('چۆن ئەپەکە بەکاربهێنم؟',
                      style: const TextStyle(
                          color: Colors.white, fontSize: AppText.h2, fontWeight: FontWeight.w900, height: 1.3)),
                  const SizedBox(height: 2),
                  Text('هەنگاو بە هەنگاو، بۆ ${_role.label}',
                      style: const TextStyle(color: AppColors.goldSoft, fontSize: AppText.md)),
                  if (_roles.length > 1) ...[
                    const SizedBox(height: 12),
                    _roleBar(),
                  ],
                ]),
              ),
            ),
          ),
        ),
        SliverToBoxAdapter(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 760),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(14, 14, 14, 30),
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  TextField(
                    key: const Key('help-search'),
                    decoration: const InputDecoration(
                      prefixIcon: Icon(Icons.search_rounded),
                      hintText: 'گەڕان لە یارمەتی',
                      isDense: true,
                    ),
                    onChanged: (v) => setState(() {
                      _q = v.trim();
                      _open = null;
                    }),
                  ),
                  const SizedBox(height: 14),
                  if (topics.isNotEmpty)
                    _surface([
                      for (var i = 0; i < topics.length; i++) _topic(topics[i], i, last: i == topics.length - 1),
                    ]),
                  if (faqs.isNotEmpty) ...[
                    Padding(
                      padding: EdgeInsets.fromLTRB(6, 22, 6, 8),
                      child: Text('ئەگەر ... چی بکەم؟',
                          style: TextStyle(fontWeight: FontWeight.w900, fontSize: AppText.xl, color: AppColors.deepText)),
                    ),
                    _surface([
                      for (var i = 0; i < faqs.length; i++) _faq(faqs[i], last: i == faqs.length - 1),
                    ]),
                  ],
                  if (topics.isEmpty && faqs.isEmpty)
                    Padding(
                      padding: const EdgeInsets.all(30),
                      child: Column(children: [
                        Icon(Icons.search_off_rounded, size: 40, color: AppColors.muted),
                        const SizedBox(height: 8),
                        Text('هیچ شتێک نەدۆزرایەوە', style: TextStyle(color: AppColors.muted)),
                        Text('وشەیەکی تر تاقی بکەرەوە، یان ڕۆڵێکی تر هەڵبژێرە.',
                            style: TextStyle(color: AppColors.muted, fontSize: AppText.sm)),
                      ]),
                    ),
                ]),
              ),
            ),
          ),
        ),
      ])),
    );
  }

  /// هەڵبژاردنی ڕۆڵ: یەک شریت، ئاڵتوونی بۆ هەڵبژێردراو
  Widget _roleBar() => SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(children: [
          for (final r in _roles)
            Padding(
              padding: const EdgeInsetsDirectional.only(end: 6),
              child: Material(
                color: r == _role ? AppColors.gold : Colors.white.withValues(alpha: .08),
                shape: StadiumBorder(
                    side: BorderSide(color: r == _role ? AppColors.gold : Colors.white.withValues(alpha: .25))),
                child: InkWell(
                  key: Key('help-role-${r.name}'),
                  customBorder: const StadiumBorder(),
                  onTap: () => setState(() {
                    _role = r;
                    _open = null;
                  }),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                    child: Row(mainAxisSize: MainAxisSize.min, children: [
                      Icon(r.icon, size: 18, color: r == _role ? AppColors.brandDeep : Colors.white),
                      const SizedBox(width: 6),
                      Text(r.label,
                          style: TextStyle(
                              color: r == _role ? AppColors.brandDeep : Colors.white,
                              fontWeight: FontWeight.w800)),
                    ]),
                  ),
                ),
              ),
            ),
        ]),
      );

  Widget _surface(List<Widget> children) => Material(
        color: AppColors.surface,
        clipBehavior: Clip.antiAlias,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.lg),
          side: BorderSide(color: AppColors.line),
        ),
        child: Column(children: children),
      );

  Widget _topic(HelpTopic t, int i, {required bool last}) {
    final open = _q.isNotEmpty || _open == i;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      InkWell(
        onTap: () => setState(() => _open = _open == i ? null : i),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 14, 14, 14),
          child: Row(children: [
            Container(
              width: 42,
              height: 42,
              decoration: BoxDecoration(
                color: open ? AppColors.emblemMid : AppColors.mint,
                borderRadius: BorderRadius.circular(AppRadius.md),
              ),
              child: Icon(t.icon, color: open ? Colors.white : AppColors.brand),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(t.title, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: AppText.lg)),
                Text('${t.steps.length} هەنگاو', style: TextStyle(color: AppColors.muted, fontSize: AppText.sm)),
              ]),
            ),
            AnimatedRotation(
              turns: open ? .5 : 0,
              duration: const Duration(milliseconds: 200),
              child: Icon(Icons.expand_more_rounded, color: AppColors.muted),
            ),
          ]),
        ),
      ),
      AnimatedSize(
        duration: const Duration(milliseconds: 220),
        curve: Curves.easeOutCubic,
        alignment: Alignment.topCenter,
        child: open
            ? Padding(
                padding: const EdgeInsets.fromLTRB(14, 0, 14, 16),
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  HelpRoute(steps: t.steps),
                  if (t.tip != null) _tip(t.tip!),
                ]),
              )
            : const SizedBox(width: double.infinity),
      ),
      if (!last) Divider(height: 1, indent: 14, endIndent: 14, color: AppColors.line),
    ]);
  }

  Widget _tip(String tip) => Container(
        margin: const EdgeInsets.only(top: 8),
        padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
        decoration: BoxDecoration(
          color: AppColors.soft(Color(0xFFFBF5E4)),
          border: BorderDirectional(start: BorderSide(color: AppColors.gold, width: 4)),
        ),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Icon(Icons.lightbulb_rounded, color: AppColors.fg(Color(0xFFB08A2E)), size: 20),
          const SizedBox(width: 8),
          Expanded(child: Text(tip, style: const TextStyle(height: 1.6))),
        ]),
      );

  Widget _faq(HelpFaq f, {required bool last}) => Column(children: [
        Theme(
          data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
          child: ExpansionTile(
            initiallyExpanded: _q.isNotEmpty,
            tilePadding: const EdgeInsets.symmetric(horizontal: 14),
            leading: const Icon(Icons.help_rounded, color: AppColors.gold),
            title: Text(f.q, style: const TextStyle(fontWeight: FontWeight.w700, height: 1.5)),
            childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 14),
            expandedCrossAxisAlignment: CrossAxisAlignment.start,
            children: [Text(f.a, style: TextStyle(height: 1.7, color: AppColors.ink))],
          ),
        ),
        if (!last) Divider(height: 1, indent: 14, endIndent: 14, color: AppColors.line),
      ]);
}

/// 🛣️ هەنگاوەکان وەک وێستگەی سەر شەقام: هێڵی ناوەڕاستی شەقام (پچڕ پچڕ) لە نێوان ژمارەکاندا
class HelpRoute extends StatelessWidget {
  const HelpRoute({super.key, required this.steps});
  final List<String> steps;

  @override
  Widget build(BuildContext context) => Column(children: [
        for (var i = 0; i < steps.length; i++)
          IntrinsicHeight(
            child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              SizedBox(
                width: 30,
                child: Column(children: [
                  Container(
                    width: 30,
                    height: 30,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: i == steps.length - 1 ? AppColors.gold : AppColors.emblemDeep,
                      shape: BoxShape.circle,
                    ),
                    child: i == steps.length - 1 && steps.length > 1
                        ? const Icon(Icons.flag_rounded, size: 17, color: AppColors.brandDeep)
                        : Text('${i + 1}',
                            style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: AppText.sm)),
                  ),
                  if (i < steps.length - 1) const Expanded(child: _Lane()),
                ]),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Padding(
                  padding: EdgeInsets.only(top: 4, bottom: i < steps.length - 1 ? 20 : 2),
                  child: Text(steps[i], style: const TextStyle(height: 1.65, fontSize: AppText.lg)),
                ),
              ),
            ]),
          ),
      ]);
}

/// هێڵی پچڕ پچڕی ناوەڕاستی شەقام
class _Lane extends StatelessWidget {
  const _Lane();
  @override
  Widget build(BuildContext context) => const CustomPaint(painter: _LanePainter(), child: SizedBox(width: 30));
}

class _LanePainter extends CustomPainter {
  const _LanePainter();
  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()
      ..color = AppColors.gold
      ..strokeWidth = 3
      ..strokeCap = StrokeCap.round;
    final x = size.width / 2;
    for (var y = 5.0; y + 5 <= size.height - 3; y += 10) {
      canvas.drawLine(Offset(x, y), Offset(x, y + 5), p);
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter old) => false;
}
